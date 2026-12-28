import 'dart:ui' show ImageFilter;

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/features/accounts/account_models.dart';
import 'package:oneledger_mobile/features/shared/cross_month_calendar.dart';
import 'package:oneledger_mobile/ui/surfaces/optical_surface_card.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';

void main() {
  test('AccountCalibrationItem parses Decimal fields and source labels', () {
    final manual = AccountCalibrationItem.fromJson({
      'id': 'cal_1',
      'account_id': 'acc_1',
      'previous_balance': '1000.00',
      'new_balance': '920.55',
      'delta': '-79.45',
      'currency': 'cny',
      'source': 'manual',
      'note': '核对遗漏餐费',
      'calibrated_at': '2026-12-28T08:00:00Z',
    });
    expect(manual.currency, 'CNY');
    expect(manual.previousBalance, Decimal.parse('1000.00'));
    expect(manual.newBalance, Decimal.parse('920.55'));
    expect(manual.delta, Decimal.parse('-79.45'));
    expect(manual.sourceLabel, '手动校准');
    expect(manual.note, '核对遗漏餐费');

    final autoFix = AccountCalibrationItem.fromJson({
      'id': 'cal_2',
      'account_id': 'acc_1',
      'previous_balance': '500.00',
      'new_balance': '510.00',
      'delta': '10.00',
      'currency': 'CNY',
      'source': 'reconcile_fix',
      'calibrated_at': '2026-12-28T09:00:00Z',
    });
    expect(autoFix.sourceLabel, '对账修正');
  });

  testWidgets('OpticalSurfaceCard renders frosted opaque BackdropFilter inside overlay', (tester) async {
    final themeData = OpticalThemeData.lightDefault();
    await tester.pumpWidget(
      MaterialApp(
        home: OpticalTheme(
          data: themeData,
          isOverlay: true,
          child: const Scaffold(
            body: OpticalSurfaceCard(
              child: Text('弹窗测试内容'),
            ),
          ),
        ),
      ),
    );
    expect(find.text('弹窗测试内容'), findsOneWidget);
    final blur = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    expect(blur.filter, isA<ImageFilter>());
  });

  testWidgets('CrossMonthCalendar animates smoothly with loading bar', (tester) async {
    final themeData = OpticalThemeData.lightDefault();
    Widget buildCal(int month, {bool isLoading = false}) => MaterialApp(
          home: OpticalTheme(
            data: themeData,
            child: Scaffold(
              body: CrossMonthCalendar(
                year: 2026,
                month: month,
                cells: const {},
                isLoading: isLoading,
                today: DateTime(2026, 12, 28),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildCal(12, isLoading: true));
    expect(find.text('2026年12月'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    await tester.pumpWidget(buildCal(11, isLoading: false));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('2026年11月'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('2026年11月'), findsOneWidget);
  });
}
