import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oneledger_mobile/core/money/money_utils.dart';

void main() {
  group('MoneyUtils', () {
    test('parses strings with commas and rejects invalid input cleanly', () {
      expect(MoneyUtils.parse('12,345.6789'), Decimal.parse('12345.6789'));
      expect(MoneyUtils.parse(null), Decimal.zero);
      expect(MoneyUtils.tryParse('abc'), isNull);
      expect(MoneyUtils.tryParse(' 1,000.50 '), Decimal.parse('1000.50'));
    });

    test('performs exact decimal arithmetic and half-up rounding without double drift', () {
      final sum = MoneyUtils.parse('0.1') + MoneyUtils.parse('0.2');
      expect(MoneyUtils.toApiString(sum), '0.3');

      expect(MoneyUtils.roundHalfUp(Decimal.parse('1.005'), 2), Decimal.parse('1.01'));
      expect(MoneyUtils.roundHalfUp(Decimal.parse('-1.005'), 2), Decimal.parse('-1.01'));
      expect(MoneyUtils.safeDivide(Decimal.parse('10'), Decimal.zero), Decimal.zero);
      expect(
        MoneyUtils.percentOf(Decimal.parse('15'), Decimal.parse('200')),
        Decimal.parse('7.5'),
      );
    });

    test('formats currency, signed amounts, percentages, and privacy masking', () {
      expect(
        MoneyUtils.formatCurrency(Decimal.parse('1234567.89'), currency: 'CNY'),
        '¥1,234,567.89',
      );
      expect(
        MoneyUtils.formatCurrency(
          Decimal.parse('-42.5'),
          currency: 'USD',
        ),
        r'−$42.50',
      );
      expect(
        MoneyUtils.formatCurrency(
          Decimal.parse('88.8'),
          currency: 'HKD',
          showPlus: true,
        ),
        r'+HK$88.80',
      );
      expect(
        MoneyUtils.formatCurrency(
          Decimal.parse('9999.99'),
          currency: 'CNY',
          privacyMode: true,
        ),
        '¥****',
      );
      expect(
        MoneyUtils.formatPercent(Decimal.parse('3.456')),
        '+3.46%',
      );
      expect(
        MoneyUtils.formatPercent(Decimal.parse('-0.1234'), isAlreadyPercent: false),
        '−12.34%',
      );
    });
  });
}
