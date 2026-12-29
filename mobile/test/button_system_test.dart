// 统一光学按钮体系回归测试：覆盖全变体/全尺寸、透明默认 IconButton 与 360dp×1.3x 防溢出防重叠。
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/core/network/api_client.dart';
import 'package:oneledger_mobile/core/providers/core_providers.dart';
import 'package:oneledger_mobile/core/security/token_storage.dart';
import 'package:oneledger_mobile/features/auth/login_screen.dart';
import 'package:oneledger_mobile/features/investments/investment_models.dart';
import 'package:oneledger_mobile/features/investments/widgets/investment_summary_header.dart';
import 'package:oneledger_mobile/features/ledger/ledger_models.dart';
import 'package:oneledger_mobile/features/ledger/ledger_providers.dart';
import 'package:oneledger_mobile/features/ledger/views/ledger_budgets_view.dart';
import 'package:oneledger_mobile/features/ledger/views/ledger_recurring_view.dart';
import 'package:oneledger_mobile/features/ledger/widgets/quick_entry_sections.dart';
import 'package:oneledger_mobile/features/settings/settings_models.dart';
import 'package:oneledger_mobile/features/settings/widgets/exchange_connection_card.dart';
import 'package:oneledger_mobile/features/update/app_update_channel.dart';
import 'package:oneledger_mobile/features/update/app_update_controller.dart';
import 'package:oneledger_mobile/features/update/app_update_downloader.dart';
import 'package:oneledger_mobile/features/update/app_update_models.dart';
import 'package:oneledger_mobile/features/update/app_update_screen.dart';
import 'package:oneledger_mobile/ui/buttons/optical_button.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:oneledger_mobile/ui/theme/theme_controller.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

class _FakeUpdatePlatform implements AppUpdatePlatform {
  @override
  bool get isAndroidSupported => true;

  @override
  Future<LocalAppVersion> getAppVersion() async =>
      const LocalAppVersion(versionName: '0.1.7', versionCode: 9);

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<bool> openInstallPermissionSettings() async => true;

  @override
  Future<ApkInstallOutcome> installApk({
    required String filePath,
    required String expectedSha256,
  }) async =>
      ApkInstallOutcome.launched;
}

Widget _wrapNarrow(
  Widget child, {
  required OpticalThemeData theme,
  bool artwork = false,
  List<Override> overrides = const [],
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: theme.toMaterialTheme(reduceMotion: true),
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 800),
          textScaler: TextScaler.linear(1.3),
        ),
        child: OpticalTheme(
          data: theme,
          reduceMotion: true,
          artworkVisible: artwork,
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('OpticalButton and OpticalIconAction cover variants, sizes, and states', (tester) async {
    var taps = 0;
    final theme = OpticalThemeData.lightDefault();

    await tester.pumpWidget(
      _wrapNarrow(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                OpticalButton(label: '主钮', variant: OpticalButtonVariant.primary, size: OpticalButtonSize.lg, onPressed: () => taps++),
                OpticalButton(label: '轻调', variant: OpticalButtonVariant.tonal, size: OpticalButtonSize.md, onPressed: () => taps++),
                OpticalButton(label: '次级', variant: OpticalButtonVariant.secondary, size: OpticalButtonSize.sm, pill: true, onPressed: () => taps++),
                OpticalButton(label: '幽灵', variant: OpticalButtonVariant.ghost, size: OpticalButtonSize.xs, muted: true, onPressed: () => taps++),
                OpticalButton(label: '危险', variant: OpticalButtonVariant.danger, size: OpticalButtonSize.md, onPressed: () => taps++),
                OpticalButton(label: '实危', variant: OpticalButtonVariant.danger, size: OpticalButtonSize.md, solidDanger: true, onPressed: () => taps++),
                const OpticalButton(label: '禁用', variant: OpticalButtonVariant.primary, onPressed: null),
                OpticalButton(label: '加载中', variant: OpticalButtonVariant.primary, loading: true, onPressed: () => taps++),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OpticalIconAction(key: const ValueKey('ia_sm'), icon: LucideIcons.pencil, tooltip: '编辑', variant: OpticalIconActionVariant.ghost, size: OpticalIconActionSize.sm, onPressed: () => taps++),
                OpticalIconAction(key: const ValueKey('ia_md'), icon: LucideIcons.chevronLeft, tooltip: '上月', variant: OpticalIconActionVariant.surface, size: OpticalIconActionSize.md, onPressed: () => taps++),
                OpticalIconAction(key: const ValueKey('ia_tonal'), icon: LucideIcons.plus, tooltip: '新建', variant: OpticalIconActionVariant.tonal, size: OpticalIconActionSize.md, circular: true, onPressed: () => taps++),
                OpticalIconAction(key: const ValueKey('ia_danger'), icon: LucideIcons.trash2, tooltip: '删除', variant: OpticalIconActionVariant.danger, size: OpticalIconActionSize.sm, onPressed: () => taps++),
                OpticalIconAction.close(key: const ValueKey('ia_close'), onPressed: () => taps++),
                IconButton(key: const ValueKey('native_icon'), tooltip: '原生图标', onPressed: () => taps++, icon: const Icon(LucideIcons.eye, size: 18)),
              ],
            ),
          ],
        ),
        theme: theme,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    // 尺寸门禁：sm <= 36dp、md <= 40dp、默认 IconButton 不得膨胀为 48x48 实心方块。
    expect(tester.getSize(find.byKey(const ValueKey('ia_sm'))).width, lessThanOrEqualTo(36));
    expect(tester.getSize(find.byKey(const ValueKey('ia_md'))).width, lessThanOrEqualTo(40));
    expect(tester.getSize(find.byKey(const ValueKey('native_icon'))).width, lessThanOrEqualTo(40));

    final iconBg = theme.toMaterialTheme().iconButtonTheme.style?.backgroundColor?.resolve({});
    expect(iconBg, Colors.transparent);

    await tester.tap(find.text('主钮'));
    await tester.tap(find.text('禁用'));
    await tester.tap(find.text('加载中'));
    await tester.tap(find.byKey(const ValueKey('ia_sm')));
    expect(taps, 2);
  });

  for (final isDark in [false, true]) {
    final modeLabel = isDark ? 'dark+25%wallpaper' : 'light';
    testWidgets('Key dense rows avoid overflow and overlap at 360dp x 1.3x ($modeLabel)', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final tempDir = Directory.systemTemp.createTempSync('ol_btn_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final releaseMap = {
        'platform': 'android',
        'version_name': '0.1.8',
        'version_code': 10,
        'file_name': 'oneledger-android-0.1.8+10.apk',
        'file_size': 100,
        'sha256': 'a' * 64,
        'changelog': '按钮体系重构',
        'force_update': false,
        'published_at': '2026-12-28T10:00:00Z',
        'download_path': '/app/releases/download',
      };
      final paths = AppUpdateDownloader.resolvePaths(
        tempDir,
        MobileReleaseInfo.fromJson(releaseMap),
      );
      paths.updatesDir.createSync(recursive: true);
      paths.partFile.writeAsBytesSync(List<int>.filled(40, 1));

      final dio = createApiDio(
        tokenStorage: InMemoryTokenStorage(accessToken: 'tok', refreshToken: 'rt'),
        baseUrl: 'https://test.local/api/v1',
        httpClientAdapter: _StubAdapter((_) async {
          return ResponseBody.fromString(
            jsonEncode(releaseMap),
            200,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
          );
        }),
      );

      final theme = ThemeSettings(
        surfaceOpacityPercent: isDark ? 25 : 88,
      ).resolve(isDark ? Brightness.dark : Brightness.light);

      final posResp = PositionsResponse(
        summary: PositionsSummary(
          baseCurrency: 'CNY',
          totalMarketValue: Decimal.parse('1234567.89'),
          totalCostBasis: Decimal.parse('1000000.00'),
          totalUnrealizedPnl: Decimal.parse('234567.89'),
          totalAssetPnl: Decimal.parse('234567.89'),
          totalFxPnl: Decimal.zero,
          totalTodayPnl: Decimal.parse('5678.90'),
          totalRealizedPnl: Decimal.zero,
          totalDividend: Decimal.zero,
          futuresEquityBase: Decimal.zero,
          futuresUnrealizedPnlBase: Decimal.zero,
          futuresTodayPnlBase: Decimal.zero,
          futuresPositionCount: 0,
          hasEstimated: true,
        ),
        items: const [],
        fetchedAt: DateTime(2026, 12, 28),
      );

      final budget = BudgetItem(
        id: 'b_1',
        yearMonth: '2026-12',
        categoryId: 'cat_food',
        categoryName: '餐饮美食与下午茶咖啡聚餐支出',
        amountLimit: Decimal.fromInt(3000),
        currency: 'CNY',
        spentAmount: Decimal.fromInt(2400),
        remainingAmount: Decimal.fromInt(600),
        usageRatio: Decimal.parse('0.8'),
      );

      final rule = RecurringRuleItem(
        id: 'r_1',
        name: '市中心公寓月度房租物业',
        txType: 'expense',
        accountId: 'acc_1',
        amount: Decimal.parse('12500.00'),
        currency: 'CNY',
        cronExpr: '0 9 1 * *',
        nextRunAt: DateTime(2027, 1, 1, 9),
        isActive: true,
        createdAt: DateTime(2026, 1, 1),
      );

      final conn = ExchangeConnectionData(
        id: 'conn_1',
        exchange: 'binance',
        label: '币安主账户只读同步',
        accountMode: 'portfolio_margin',
        spotAccountId: 'acc_spot',
        spotAccountName: '币安资金户',
        apiKeyMasked: 'abcd****wxyz',
        syncSpot: true,
        syncEarn: true,
        syncFunding: true,
        syncFuturesUm: true,
        syncFuturesCm: false,
        autoSyncEnabled: true,
        dustThresholdUsd: Decimal.one,
        lastSyncStatus: 'ok',
        actualEquityUsd: Decimal.parse('1234.56'),
        accountEquityUsd: Decimal.parse('1234.56'),
        futuresUnrealizedUsd: Decimal.zero,
        securityWarnings: const [],
      );

      await tester.pumpWidget(
        _wrapNarrow(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              QuickEntryTopBar(txTypeIndex: 0, onTypeChanged: (_) {}),
              const SizedBox(height: 10),
              InvestmentSummaryHeader(
                response: posResp,
                privacyMode: false,
                onRefreshQuotes: () {},
              ),
              const SizedBox(height: 10),
              const LedgerBudgetsView(),
              const SizedBox(height: 10),
              const LedgerRecurringView(),
              const SizedBox(height: 10),
              ExchangeConnectionCard(
                conn: conn,
                busy: false,
                onTest: () {},
                onSync: () {},
                onEdit: () {},
                onDelete: () {},
              ),
              const SizedBox(height: 10),
              const SizedBox(height: 520, child: LoginScreen()),
              const SizedBox(height: 10),
              const SizedBox(height: 520, child: AppUpdateScreen()),
            ],
          ),
          theme: theme,
          artwork: isDark,
          overrides: [
            apiDioProvider.overrideWithValue(dio),
            appUpdatePlatformProvider.overrideWithValue(_FakeUpdatePlatform()),
            appUpdateTempDirProvider.overrideWithValue(() async => tempDir),
            ledgerBudgetsProvider.overrideWith((_, _) async => [budget]),
            ledgerRecurringProvider.overrideWith((_) async => [rule]),
            accountsListProvider.overrideWith(
              (_) async => [
                AccountOption(
                  id: 'acc_1',
                  name: '招行储蓄卡',
                  accountType: 'bank',
                  currency: 'CNY',
                  initialBalance: Decimal.fromInt(50000),
                  currentBalance: Decimal.fromInt(50000),
                  createdAt: DateTime(2026, 1, 1),
                ),
              ],
            ),
            categoriesTreeProvider.overrideWith((_) async => const []),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 校验同排相邻按钮/控件矩形不发生重叠。
      final editBudget = tester.getRect(find.byTooltip('编辑预算'));
      final delBudget = tester.getRect(find.byTooltip('删除预算'));
      expect(editBudget.overlaps(delBudget), isFalse);

      final testConn = tester.getRect(find.text('测试'));
      final syncConn = tester.getRect(find.text('立即同步'));
      expect(testConn.overlaps(syncConn), isFalse);

      final resumeBtn = tester.getRect(find.text('继续下载'));
      final restartBtn = tester.getRect(find.text('重新下载'));
      expect(resumeBtn.overlaps(restartBtn), isFalse);
    });
  }
}
