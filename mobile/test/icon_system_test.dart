import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/features/ledger/ledger_models.dart';
import 'package:oneledger_mobile/ui/brand/oneledger_brand_mark.dart';
import 'package:oneledger_mobile/ui/core/dock_items.dart';
import 'package:oneledger_mobile/ui/icons/account_channel_badge.dart';
import 'package:oneledger_mobile/ui/icons/oneledger_category_icon.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:oneledger_mobile/ui/theme/theme_controller.dart';

Widget _wrapWithTheme(Widget child, {bool isDark = false}) {
  final theme = const ThemeSettings().resolve(
    isDark ? Brightness.dark : Brightness.light,
  );
  return MaterialApp(
    home: OpticalTheme(
      data: theme,
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  test('categoryIconData 覆盖 18 项分类键与收支转账兜底', () {
    const keys = <String>[
      'fork-spoon',
      'subway',
      'shopping',
      'home',
      'game-ps',
      'hospital',
      'book-open',
      'gift',
      'wallet',
      'briefcase',
      'chart-line',
      'coins',
      'coffee',
      'car',
      'shirt',
      'smartphone',
      'paw',
      'plane',
    ];
    for (final k in keys) {
      expect(categoryIconData(k), isNot(LucideIcons.receiptText));
    }
    expect(categoryIconData('unknown'), LucideIcons.receiptText);
    expect(
      categoryIconData('unknown', txType: 'income'),
      LucideIcons.arrowDownLeft,
    );
    expect(
      categoryIconData('fork-spoon', txType: 'transfer'),
      LucideIcons.arrowLeftRight,
    );
  });

  test('CategoryNode.findIcon 支持父类直取与子类继承', () {
    const roots = <CategoryNode>[
      CategoryNode(
        id: 'root-food',
        name: '餐饮美食',
        flowType: 'expense',
        icon: 'fork-spoon',
        children: [
          CategoryNode(
            id: 'child-coffee',
            parentId: 'root-food',
            name: '咖啡饮品',
            flowType: 'expense',
            icon: 'coffee',
          ),
          CategoryNode(
            id: 'child-meal',
            parentId: 'root-food',
            name: '正餐',
            flowType: 'expense',
          ),
        ],
      ),
    ];
    expect(CategoryNode.findIcon(roots, 'root-food'), 'fork-spoon');
    expect(CategoryNode.findIcon(roots, 'child-coffee'), 'coffee');
    expect(CategoryNode.findIcon(roots, 'child-meal'), 'fork-spoon');
    expect(CategoryNode.findIcon(roots, null), isNull);
  });

  testWidgets('全套品牌标识、7 类账户渠道徽标与分类徽标在亮暗双模式下稳定渲染', (tester) async {
    const accountTypes = <String>[
      'alipay',
      'wechat',
      'bank',
      'cash',
      'brokerage_cash',
      'exchange_cash',
      'credit_card',
      'other',
    ];

    for (final isDark in [false, true]) {
      await tester.pumpWidget(
        _wrapWithTheme(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              const OneLedgerBrandMark(size: 36),
              const OneLedgerBrandMark(size: 56),
              for (final type in accountTypes)
                AccountChannelBadge(accountType: type),
              const CategoryIconBadge(iconKey: 'fork-spoon'),
              const CategoryIconBadge(iconKey: 'wallet', txType: 'income'),
              const CategoryIconBadge(txType: 'transfer'),
            ],
          ),
          isDark: isDark,
        ),
      );
      expect(find.byType(OneLedgerBrandMark), findsNWidgets(2));
      expect(find.byType(AccountChannelBadge), findsNWidgets(accountTypes.length));
      expect(find.byType(CategoryIconBadge), findsNWidgets(3));
    }
  });

  test('底栏配置全部采用 LucideIcons 兜底且保持 5 槽位结构', () {
    expect(kOneLedgerDockItems.length, 5);
    expect(kOneLedgerDockItems[2].isAction, isTrue);
    expect(kOneLedgerDockItems[0].fallbackIcon, LucideIcons.chartColumn);
    expect(kOneLedgerDockItems[4].fallbackIcon, LucideIcons.slidersHorizontal);
  });
}
