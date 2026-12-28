import 'dart:convert';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/core/database/app_database.dart';
import 'package:oneledger_mobile/core/network/api_client.dart';
import 'package:oneledger_mobile/core/providers/core_providers.dart';
import 'package:oneledger_mobile/core/security/token_storage.dart';
import 'package:oneledger_mobile/features/accounts/account_detail_screen.dart';
import 'package:oneledger_mobile/features/accounts/account_models.dart';
import 'package:oneledger_mobile/features/accounts/account_providers.dart';
import 'package:oneledger_mobile/features/accounts/widgets/account_detail_hero.dart';
import 'package:oneledger_mobile/features/ledger/ledger_models.dart';
import 'package:oneledger_mobile/features/ledger/ledger_providers.dart';
import 'package:oneledger_mobile/features/shared/cross_month_calendar.dart';
import 'package:oneledger_mobile/features/shared/date_range_state.dart';
import 'package:oneledger_mobile/features/shared/stats_date_range_bar.dart';
import 'package:oneledger_mobile/features/shell/quick_entry_sheet.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:oneledger_mobile/ui/theme/theme_controller.dart';

class _CapturingAdapter implements HttpClientAdapter {
  Map<String, dynamic>? lastPostBody;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method.toUpperCase() == 'POST' && options.path == '/transactions') {
      lastPostBody = options.data is Map<String, dynamic>
          ? options.data as Map<String, dynamic>
          : jsonDecode(options.data.toString()) as Map<String, dynamic>;
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'tx_1',
          'tx_type': lastPostBody!['tx_type'],
          'account_id': lastPostBody!['account_id'],
          'category_id': lastPostBody!['category_id'],
          'amount': lastPostBody!['amount'],
          'currency': lastPostBody!['currency'],
          'occurred_at': lastPostBody!['occurred_at'],
          'source': 'manual',
          'created_at': '2026-12-28T08:00:00Z',
        }),
        201,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode({}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _wrapNarrowHost(Widget child, {List<Override> overrides = const []}) {
  final theme = OpticalThemeData.lightDefault();
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: theme.toMaterialTheme(),
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 800),
          textScaler: TextScaler.linear(1.3),
        ),
        child: OpticalTheme(
          data: theme,
          reduceMotion: true,
          child: Scaffold(body: child),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('StatsDateRangeBar opens sheet and picks week/month/year/custom/all cleanly', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final today = DateTime(2026, 12, 28);
    DateRangeFilter current = DateRangeFilter.forCurrentMonth(today);

    await tester.pumpWidget(
      _wrapNarrowHost(
        StatefulBuilder(
          builder: (ctx, setState) => Padding(
            padding: const EdgeInsets.all(16),
            child: StatsDateRangeBar(
              filter: current,
              firstDate: DateTime(2024, 1, 1),
              lastDate: today,
              onChanged: (next) => setState(() => current = next),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2026.12.01-2026.12.28'), findsOneWidget);
    expect(find.byKey(const ValueKey('stats_date_clock_btn')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 1. 按周
    await tester.tap(find.byKey(const ValueKey('stats_date_range_bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('range_tab_week')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('week_row_2026-12-14')));
    await tester.pumpAndSettle();
    expect(current.preset, DateRangePreset.week);
    expect(current.fullRangeLabel, '2026.12.14-2026.12.20');

    // 2. 按月
    await tester.tap(find.byKey(const ValueKey('stats_date_clock_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('range_tab_month')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('month_cell_2026_11')));
    await tester.pumpAndSettle();
    expect(current.isSingleFullMonth, isTrue);
    expect(current.fullRangeLabel, '2026.11.01-2026.11.30');

    // 3. 按年
    await tester.tap(find.byKey(const ValueKey('stats_date_range_bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('range_tab_year')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('year_cell_2025')));
    await tester.pumpAndSettle();
    expect(current.preset, DateRangePreset.year);
    expect(current.fullRangeLabel, '2025.01.01-2025.12.31');

    // 4. 自定义
    await tester.tap(find.byKey(const ValueKey('stats_date_range_bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('range_tab_custom')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('custom_range_end_tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('custom_range_confirm_btn')));
    await tester.pumpAndSettle();
    expect(current.preset, DateRangePreset.custom);

    // 5. 全部历史
    await tester.tap(find.byKey(const ValueKey('stats_date_range_bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('range_all_history_btn')));
    await tester.pumpAndSettle();
    expect(current.isAll, isTrue);
    expect(find.text('全部历史'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QuickEntrySheet drills into subcategories, supports back, date picker, account picker, and transfer', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _CapturingAdapter();
    final accounts = [
      AccountOption(
        id: 'acc_1',
        name: '招商银行',
        accountType: 'bank',
        currency: 'CNY',
        initialBalance: Decimal.fromInt(10000),
        currentBalance: Decimal.fromInt(10000),
        createdAt: DateTime(2026, 1, 1),
      ),
      AccountOption(
        id: 'acc_2',
        name: '支付宝',
        accountType: 'alipay',
        currency: 'CNY',
        initialBalance: Decimal.fromInt(2000),
        currentBalance: Decimal.fromInt(2000),
        createdAt: DateTime(2026, 1, 1),
      ),
    ];
    final categories = [
      const CategoryNode(
        id: 'cat_food',
        name: '餐饮',
        flowType: 'expense',
        icon: 'fork-spoon',
        children: [
          CategoryNode(
            id: 'cat_coffee',
            parentId: 'cat_food',
            name: '咖啡饮品',
            flowType: 'expense',
            icon: 'coffee',
          ),
        ],
      ),
      const CategoryNode(
        id: 'cat_shop',
        name: '购物',
        flowType: 'expense',
        icon: 'shopping',
      ),
    ];

    await tester.pumpWidget(
      _wrapNarrowHost(
        const QuickEntrySheet(),
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(
            createApiDio(
              tokenStorage: InMemoryTokenStorage(
                accessToken: 'tok',
                refreshToken: 'rt',
              ),
              baseUrl: 'https://test.local/api/v1',
              httpClientAdapter: adapter,
            ),
          ),
          accountsListProvider.overrideWith((_) async => accounts),
          categoriesTreeProvider.overrideWith((_) async => categories),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 一级分类渲染并下钻二级分类
    expect(find.text('餐饮'), findsOneWidget);
    expect(find.text('购物'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quick_entry_cat_cat_food')));
    await tester.pumpAndSettle();
    expect(find.text('不细分'), findsOneWidget);
    expect(find.text('咖啡饮品'), findsOneWidget);

    // 返回一级分类
    await tester.tap(find.byKey(const ValueKey('quick_entry_category_back')));
    await tester.pumpAndSettle();
    expect(find.text('购物'), findsOneWidget);

    // 再次下钻并选中二级分类「咖啡饮品」
    await tester.tap(find.byKey(const ValueKey('quick_entry_cat_cat_food')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick_entry_subcat_cat_coffee')));
    await tester.pumpAndSettle();

    // 切换账户选择器
    await tester.tap(find.byKey(const ValueKey('quick_entry_account_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick_account_acc_2')));
    await tester.pumpAndSettle();

    // 呼出日期选择器并取消
    await tester.tap(find.byKey(const ValueKey('keypad_date_btn')));
    await tester.pumpAndSettle();
    expect(find.text('选择记账日期'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    // 切换至「转账」校验双户面板，再切回「支出」提交
    await tester.tap(find.text('转账'));
    await tester.pumpAndSettle();
    expect(find.text('转出账户'), findsOneWidget);
    expect(find.text('转入账户'), findsOneWidget);

    await tester.tap(find.text('支出'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick_entry_cat_cat_food')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick_entry_subcat_cat_coffee')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('keypad_key_3')));
    await tester.tap(find.byKey(const ValueKey('keypad_key_8')));
    await tester.tap(find.byKey(const ValueKey('keypad_save')));
    await tester.pumpAndSettle();

    expect(adapter.lastPostBody, isNotNull);
    expect(adapter.lastPostBody!['category_id'], 'cat_coffee');
    expect(adapter.lastPostBody!['account_id'], 'acc_2');
    expect(adapter.lastPostBody!['amount'], '38');
    expect(tester.takeException(), isNull);
  });

  testWidgets('CrossMonthCalendar colors positive/negative cells by CN and Global PnL semantics even at intensity 0', (tester) async {
    Future<List<Color>> captureBgColors(PnlColorScheme scheme) async {
      final theme = ThemeSettings(pnlScheme: scheme).resolve(Brightness.light);
      final cells = {
        '2026-12-10': CalendarCellData(
          date: DateTime(2026, 12, 10),
          primaryText: '+100',
          valueTone: CalendarValueTone.up,
          backgroundIntensity: 0,
        ),
        '2026-12-11': CalendarCellData(
          date: DateTime(2026, 12, 11),
          primaryText: '-50',
          valueTone: CalendarValueTone.down,
          backgroundIntensity: 0,
        ),
      };
      await tester.pumpWidget(
        MaterialApp(
          theme: theme.toMaterialTheme(),
          home: OpticalTheme(
            data: theme,
            reduceMotion: true,
            child: Scaffold(
              body: CrossMonthCalendar(
                year: 2026,
                month: 12,
                today: DateTime(2026, 12, 28),
                cells: cells,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Color tileBg(String label) {
        final container = tester
            .widgetList<Container>(
              find.ancestor(of: find.text(label), matching: find.byType(Container)),
            )
            .firstWhere((c) => c.decoration is BoxDecoration);
        return (container.decoration! as BoxDecoration).color!;
      }

      return [tileBg('+100'), tileBg('-50')];
    }

    // CN 模式：正红负绿
    final cnTheme = const ThemeSettings(pnlScheme: PnlColorScheme.cn).resolve(Brightness.light);
    final cnColors = await captureBgColors(PnlColorScheme.cn);
    expect(cnColors[0].toARGB32(), cnTheme.finance.pnlUp.withValues(alpha: 0.11).toARGB32());
    expect(cnColors[1].toARGB32(), cnTheme.finance.pnlDown.withValues(alpha: 0.11).toARGB32());

    // Global 模式：正绿负红
    final glTheme = const ThemeSettings(pnlScheme: PnlColorScheme.global).resolve(Brightness.light);
    final glColors = await captureBgColors(PnlColorScheme.global);
    expect(glColors[0].toARGB32(), glTheme.finance.pnlUp.withValues(alpha: 0.11).toARGB32());
    expect(glColors[1].toARGB32(), glTheme.finance.pnlDown.withValues(alpha: 0.11).toARGB32());
    expect(cnColors[0].r > cnColors[0].g, isTrue);
    expect(glColors[0].g > glColors[0].r, isTrue);
  });

  testWidgets('AccountDetailScreen places StatsDateRangeBar above Hero and clamps daily-history span to <= 366 days', (tester) async {
    final acc = AccountSummaryItem(
      id: 'acc_1',
      name: '招商银行',
      accountType: 'bank',
      group: 'cash',
      currency: 'CNY',
      initialBalance: Decimal.fromInt(10000),
      currentBalance: Decimal.fromInt(10000),
      isArchived: false,
      sortOrder: 0,
      fxRateToBase: Decimal.one,
      cashBalanceBase: Decimal.fromInt(10000),
      investMarketValueBase: Decimal.zero,
      totalAssetBase: Decimal.fromInt(10000),
      todayPnlBase: Decimal.zero,
      unrealizedPnlBase: Decimal.zero,
      positionCount: 0,
      monthExpenseBase: Decimal.zero,
      monthIncomeBase: Decimal.zero,
      monthTxCount: 0,
    );
    final summary = AccountsSummaryResponse(
      baseCurrency: 'CNY',
      totalCashBase: Decimal.fromInt(10000),
      totalInvestBase: Decimal.zero,
      totalLiabilityBase: Decimal.zero,
      netWorthBase: Decimal.fromInt(10000),
      totalTodayPnlBase: Decimal.zero,
      items: [acc],
    );
    final queriedSpans = <int>[];
    final today = DateRangeFilter.dateOnly(DateTime.now());

    await tester.pumpWidget(
      _wrapNarrowHost(
        const AccountDetailScreen(accountId: 'acc_1'),
        overrides: [
          accountsSummaryProvider.overrideWith((_) async => summary),
          accountCalibrationsProvider.overrideWith((_, _) async => const []),
          accountDetailTxProvider.overrideWith(
            (_, q) async => const AccountTxPage(
              items: [],
              total: 0,
              baseCurrency: 'CNY',
            ),
          ),
          accountDailyHistoryProvider.overrideWith((_, q) async {
            queriedSpans.add(q.end.difference(q.start).inDays + 1);
            return AccountDailyHistoryData(
              accountId: q.accountId,
              accountName: '招商银行',
              accountType: 'bank',
              group: 'cash',
              currency: 'CNY',
              baseCurrency: 'CNY',
              startDate: q.start,
              endDate: q.end,
              currentBalance: Decimal.fromInt(10000),
              totalInflow: Decimal.zero,
              totalOutflow: Decimal.zero,
              netChange: Decimal.zero,
              points: const [],
            );
          }),
          accountDetailRangeProvider.overrideWith(
            (ref) => DateRangeFilter.forCurrentMonth(today).withPreset(
              DateRangePreset.all,
              now: today,
            ),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    final barTop = tester.getTopLeft(find.byKey(const ValueKey('stats_date_range_bar'))).dy;
    final heroTop = tester.getTopLeft(find.byType(AccountDetailHeroCard)).dy;
    expect(barTop, lessThan(heroTop));
    expect(queriedSpans, isNotEmpty);
    expect(queriedSpans.every((span) => span <= 366), isTrue);

    // 切到曲线统计（全部历史跨多年），请求区间仍须被钳制在 <= 366 天防后端 400。
    await tester.tap(find.text('曲线统计'));
    await tester.pumpAndSettle();
    expect(queriedSpans.every((span) => span <= 366), isTrue);
    expect(tester.takeException(), isNull);
  });
}
