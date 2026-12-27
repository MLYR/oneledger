import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_bookkeeping_models.dart';
import 'package:oneledger_mobile/features/auto_bookkeeping/auto_rule_engine.dart';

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
