import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_bookkeeping_models.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_catalog_sync.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_rule_engine.dart';
import 'package:oneledger_mobile/features/ledger/ledger_models.dart';
import 'package:oneledger_mobile/ui/theme/theme_settings.dart';

void main() {
  group('AutoRuleEngine', () {
    test('extracts amounts, direction, and merchants using Decimal', () {
      expect(AutoRuleEngine.extractAmount('微信支付实付 ¥38.50'), Decimal.parse('38.50'));
      expect(AutoRuleEngine.extractAmount('银行卡消费 1,234.56元'), Decimal.parse('1234.56'));
      expect(AutoRuleEngine.extractAmount('无金额文本'), isNull);

      expect(AutoRuleEngine.detectDirection('支付宝收款到账 ¥200.00'), AutoTxDirection.income);
      expect(AutoRuleEngine.detectDirection('微信支付向瑞幸付款 ¥18.00'), AutoTxDirection.expense);
      expect(AutoRuleEngine.extractMerchant('你已向星巴克咖啡付款 ¥38.50'), '星巴克咖啡');
    });

    test('matches wechat/alipay across all channels and ocr capture', () {
      final rules = AutoRuleEngine.defaultRules(now: DateTime(2026, 12, 26));

      final wechatAcc = AutoCaptureEvent(
        id: 'evt_wx_acc',
        channel: AutoCaptureChannel.accessibility,
        sourceApp: 'wechat',
        packageName: 'com.tencent.mm',
        title: '微信支付',
        rawText: '支付成功 ¥28.00',
        txTypeHint: AutoTxDirection.expense,
        timestamp: DateTime(2026, 12, 26),
      );
      expect(AutoRuleEngine.matchEvent(wechatAcc, rules)?.ruleId, 'preset_wechat_pay');

      final alipayNotif = AutoCaptureEvent(
        id: 'evt_ali_notif',
        channel: AutoCaptureChannel.notification,
        sourceApp: 'alipay',
        packageName: 'com.eg.android.AlipayGphone',
        title: '支付宝',
        rawText: '收款到账 ¥66.00',
        txTypeHint: AutoTxDirection.income,
        timestamp: DateTime(2026, 12, 26),
      );
      final aliMatch = AutoRuleEngine.matchEvent(alipayNotif, rules);
      expect(aliMatch?.ruleId, 'preset_alipay_page');
      expect(aliMatch?.txType, AutoTxDirection.income);

      final ocrEvt = AutoCaptureEvent(
        id: 'evt_ocr',
        channel: AutoCaptureChannel.ocr,
        sourceApp: 'other',
        packageName: '',
        title: '截屏识别',
        rawText: '小票金额 ¥15.00',
        txTypeHint: AutoTxDirection.expense,
        timestamp: DateTime(2026, 12, 26),
      );
      final ocrMatch = AutoRuleEngine.matchEvent(ocrEvt, rules);
      expect(ocrMatch?.ruleId, 'preset_ocr_capture');
      expect(ocrMatch?.source, 'auto_ocr');
    });

    test('migrates legacy single-channel presets idempotently', () {
      final ts = DateTime(2026, 12, 26);
      final legacy = <AutoRule>[
        AutoRule(
          ruleId: 'preset_wechat_pay',
          name: '微信支付扣款通知',
          channelFilter: 'notification',
          sourceAppFilter: 'wechat',
          keywords: const ['付款'],
          txType: AutoTxDirection.expense,
          action: AutoRuleAction.confirmOverlay,
          enabled: true,
          updatedAt: ts,
        ),
        AutoRule(
          ruleId: 'preset_alipay_page',
          name: '支付宝动账页面识别',
          channelFilter: 'accessibility',
          sourceAppFilter: 'alipay',
          keywords: const ['支付成功'],
          txType: AutoTxDirection.expense,
          action: AutoRuleAction.confirmOverlay,
          enabled: true,
          updatedAt: ts,
        ),
        AutoRule(
          ruleId: 'user_custom_1',
          name: '自定义规则',
          channelFilter: 'notification',
          sourceAppFilter: 'bank',
          keywords: const ['物业'],
          txType: AutoTxDirection.expense,
          action: AutoRuleAction.recordOnly,
          enabled: true,
          updatedAt: ts,
        ),
      ];

      final first = AutoRuleEngine.migrateLegacyPresets(legacy, now: ts);
      expect(first.changed, isTrue);
      expect(first.rules.firstWhere((r) => r.ruleId == 'preset_wechat_pay').channelFilter, 'any');
      expect(first.rules.firstWhere((r) => r.ruleId == 'preset_wechat_pay').keywords, isEmpty);
      expect(first.rules.firstWhere((r) => r.ruleId == 'preset_alipay_page').channelFilter, 'any');
      expect(first.rules.firstWhere((r) => r.ruleId == 'preset_alipay_page').keywords, isEmpty);
      expect(first.rules.firstWhere((r) => r.ruleId == 'user_custom_1').channelFilter, 'notification');
      expect(first.rules.any((r) => r.ruleId == 'preset_ecommerce_pay'), isTrue);
      expect(first.rules.any((r) => r.ruleId == 'preset_ocr_capture'), isTrue);

      final second = AutoRuleEngine.migrateLegacyPresets(first.rules, now: ts);
      expect(second.changed, isFalse);

      // 老版全通道泛化银行规则迁移回仅监听 notification，避免劫持无障碍账单页。
      final bankAny = <AutoRule>[
        AutoRule(
          ruleId: 'preset_bank_unionpay',
          name: '招行/云闪付/银行通知',
          channelFilter: 'any',
          sourceAppFilter: 'any',
          keywords: const ['建设银行'],
          txType: AutoTxDirection.expense,
          action: AutoRuleAction.confirmOverlay,
          enabled: true,
          updatedAt: ts,
        ),
      ];
      final bankMigrated = AutoRuleEngine.migrateLegacyPresets(bankAny, now: ts);
      expect(bankMigrated.changed, isTrue);
      expect(
        bankMigrated.rules.firstWhere((r) => r.ruleId == 'preset_bank_unionpay').channelFilter,
        'notification',
      );
      expect(AutoRuleEngine.migrateLegacyPresets(bankMigrated.rules, now: ts).changed, isFalse);
    });

    test('prefers specific sourceApp rule over generic bank rule even when bank rule is first', () {
      final ts = DateTime(2026, 12, 30);
      final ordered = <AutoRule>[
        AutoRule(
          ruleId: 'preset_bank_unionpay',
          name: '招行/云闪付/银行通知',
          channelFilter: 'any',
          sourceAppFilter: 'any',
          keywords: const ['建设银行'],
          txType: AutoTxDirection.expense,
          action: AutoRuleAction.confirmOverlay,
          enabled: true,
          updatedAt: ts,
        ),
        AutoRule(
          ruleId: 'preset_alipay_page',
          name: '支付宝全通道识别',
          channelFilter: 'any',
          sourceAppFilter: 'alipay',
          keywords: const [],
          txType: AutoTxDirection.expense,
          action: AutoRuleAction.confirmOverlay,
          enabled: true,
          updatedAt: ts,
        ),
      ];
      final alipayBill = AutoCaptureEvent(
        id: 'evt_ali_bill',
        channel: AutoCaptureChannel.accessibility,
        sourceApp: 'alipay',
        packageName: 'com.eg.android.AlipayGphone',
        title: '支付宝账单',
        rawText: '付款方式 建设银行储蓄卡(4732) -14.90',
        txTypeHint: AutoTxDirection.expense,
        timestamp: ts,
      );
      expect(AutoRuleEngine.matchEvent(alipayBill, ordered)?.ruleId, 'preset_alipay_page');
    });

    test('matches preset rules and respects whitelist maxAmount', () {
      final rules = AutoRuleEngine.defaultRules(now: DateTime(2026, 12, 26));
      final wechat = AutoRuleEngine.buildSimulatedWechatEvent(now: DateTime(2026, 12, 26));
      final matched = AutoRuleEngine.matchEvent(wechat, rules);
      expect(matched, isNotNull);
      expect(matched!.amount, Decimal.parse('38.50'));
      expect(matched.action, AutoRuleAction.confirmOverlay);

      final enabledWhitelist = rules
          .map((r) => r.ruleId == 'preset_meituan_whitelist' ? r.copyWith(enabled: true) : r)
          .toList(growable: false);
      final smallMeituan = AutoCaptureEvent(
        id: 'evt_1',
        channel: AutoCaptureChannel.notification,
        sourceApp: 'wechat',
        packageName: 'com.tencent.mm',
        title: '微信支付',
        rawText: '在美团外卖消费 ¥29.90',
        txTypeHint: AutoTxDirection.expense,
        timestamp: DateTime(2026, 12, 26),
      );
      final whitelistMatch = AutoRuleEngine.matchEvent(smallMeituan, enabledWhitelist);
      expect(whitelistMatch?.ruleId, 'preset_meituan_whitelist');
      expect(whitelistMatch?.action, AutoRuleAction.silentAutoSave);

      final largeMeituan = AutoCaptureEvent(
        id: 'evt_2',
        channel: AutoCaptureChannel.notification,
        sourceApp: 'wechat',
        packageName: 'com.tencent.mm',
        title: '微信支付',
        rawText: '在美团外卖消费 ¥88.00',
        txTypeHint: AutoTxDirection.expense,
        timestamp: DateTime(2026, 12, 26),
      );
      final fallbackMatch = AutoRuleEngine.matchEvent(largeMeituan, enabledWhitelist);
      expect(fallbackMatch?.ruleId, 'preset_wechat_pay');
    });

    test('flattens categories and normalizes merchant keys consistently', () {
      const roots = <CategoryNode>[
        CategoryNode(
          id: 'p1',
          name: '餐饮美食',
          flowType: 'expense',
          icon: 'fork-spoon',
          children: <CategoryNode>[
            CategoryNode(id: 'c1', parentId: 'p1', name: '咖啡', flowType: 'expense'),
          ],
        ),
      ];
      final flat = AutoCatalogSync.flattenCategories(roots);
      expect(flat.length, 2);
      expect(flat.first['icon'], 'fork-spoon');
      expect(flat.last['displayName'], '餐饮美食 / 咖啡');
      // 子类缺失图标时继承父分类图标
      expect(flat.last['icon'], 'fork-spoon');
      expect(AutoCatalogSync.normalizeMerchantKey('星巴克(万象城店)'), '星巴克');
      expect(AutoCatalogSync.extractMerchantHintFromNote('微信支付 · 星巴克咖啡'), '星巴克咖啡');
      expect(
        AutoCatalogSync.normalizePaymentMethodKey('建设银行储蓄卡(4732) >'),
        AutoCatalogSync.normalizePaymentMethodKey('建行储蓄卡(4732)'),
      );
    });

    test('builds overlay theme payload with both light and dark ARGB palettes', () {
      const settings = ThemeSettings(
        themeMode: ThemeMode.dark,
        cornerRadiusDp: 20,
        privacyMode: true,
      );
      final payload = AutoCatalogSync.buildOverlayThemePayload(settings);
      expect(payload['themeMode'], 'dark');
      expect(payload['cornerRadiusDp'], 20);
      expect(payload['privacyMode'], isTrue);
      final light = payload['light'] as Map<String, int>;
      final dark = payload['dark'] as Map<String, int>;
      for (final key in const <String>[
        'surface',
        'surfaceRaised',
        'surfaceFloating',
        'primary',
        'primaryContainer',
        'onPrimary',
        'primaryOnSurface',
        'text',
        'textDim',
        'rimBorder',
        'income',
        'warning',
      ]) {
        expect(light[key], isA<int>());
        expect(dark[key], isA<int>());
      }
      expect(light['surface'], isNot(equals(dark['surface'])));
    });

    test('serializes and restores rules via JSON without precision loss', () {
      final original = AutoRuleEngine.defaultRules(now: DateTime(2026, 12, 26));
      final raw = AutoRuleEngine.exportRulesJson(original);
      final restored = AutoRuleEngine.importRulesJson(raw);
      expect(restored.length, original.length);
      expect(restored.first.ruleId, original.first.ruleId);
      expect(restored.first.maxAmount, Decimal.parse('50.00'));
    });
  });
}
