import 'package:expense_tracker/utils/currency_formatter.dart';
import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:expense_tracker/views/settings/activity_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('history updates both amounts when privacy mode changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'privacy_mode': true});
    await PrivacyMode.load();
    expect(
      CurrencyFormatter.formatSigned(1234, isIncome: true),
      CurrencyFormatter.masked,
    );
    expect(CurrencyFormatter.formatCompact(100000), CurrencyFormatter.masked);
    await tester.pumpWidget(
      PrivacyMode(
        child: const MaterialApp(
          home: Scaffold(
            body: ActivityEntry(
              currentUser: 'b',
              event: {
                'actor': 'a',
                'actor_name': 'Sam',
                'action': 'edited',
                'kind': 'split',
                'happened_at': '2026-01-01T12:00:00Z',
                'before_data': {
                  'amount': 35,
                  'total_amount': 70,
                  'description': 'Lunch',
                },
                'after_data': {
                  'amount': 45,
                  'total_amount': 90,
                  'description': 'Lunch',
                },
              },
            ),
          ),
        ),
      ),
    );
    expect(find.text('Sam edited a split'), findsOneWidget);
    expect(find.textContaining('₹ •••••• → ₹ ••••••'), findsNWidgets(2));
    expect(find.textContaining('35'), findsNothing);
    await PrivacyMode.change(false);
    await tester.pump();
    expect(find.textContaining('₹35.00 → ₹45.00'), findsOneWidget);
    expect(find.textContaining('₹70.00 → ₹90.00'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getBool('privacy_mode'),
      isFalse,
    );
  });
}
