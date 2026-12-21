import 'package:expense_tracker/models/profile.dart';
import 'package:expense_tracker/models/split_expense.dart';
import 'package:expense_tracker/theme/app_tokens.dart';
import 'package:expense_tracker/viewmodels/split_viewmodel.dart';
import 'package:expense_tracker/viewmodels/theme_viewmodel.dart';
import 'package:expense_tracker/views/split/split_page.dart';
import 'package:expense_tracker/views/split/widgets/split_options_sheet.dart';
import 'package:expense_tracker/views/split/widgets/split_summary_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(
  Widget child, {
  Brightness brightness = Brightness.light,
  SplitViewModel? splitVM,
}) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5),
    brightness: brightness,
    surface: isDark ? const Color(0xFF0A0A0A) : null,
  );
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ThemeViewModel()),
      if (splitVM != null) ChangeNotifierProvider.value(value: splitVM),
    ],
    child: MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: isDark ? Colors.black : null,
        extensions: [isDark ? AppSemanticColors.dark : AppSemanticColors.light],
      ),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'haptic_enabled': false});
  });

  final partners = [
    ProfileModel(id: 'p1', email: 'alice@example.com', name: 'Alice'),
    ProfileModel(id: 'p2', email: 'bob@example.com', name: 'Bob'),
  ];

  group('SplitOptionsSheet', () {
    testWidgets(
      'updates live per-person share immediately when toggling member in Equal mode',
      (tester) async {
        bool includeMe = true;
        final includedIds = <String>{'p1', 'p2'};
        final exactAmounts = <String, double>{};
        final percentages = <String, double>{};
        final shares = <String, int>{};
        final exactCtrls = <String, TextEditingController>{};
        final pctCtrls = <String, TextEditingController>{};

        await tester.pumpWidget(
          _wrap(
            SplitOptionsSheet(
              selectedPartners: partners,
              currentUserName: 'Paras',
              totalAmount: 300,
              splitMode: SplitMode.equally,
              includeMeInSplit: includeMe,
              includedPartnerIds: includedIds,
              includedMembersCount: 3,
              perPersonShare: 100,
              exactAmounts: exactAmounts,
              percentages: percentages,
              shares: shares,
              exactAmountControllers: exactCtrls,
              percentageControllers: pctCtrls,
              exactAmountsRemaining: 300,
              percentagesRemaining: 100,
              getShareAmountForId: (_) => 100,
              onModeChanged: (_) {},
              onToggleMe: (val) => includeMe = val,
              onTogglePartner: (id, val) {
                if (val) {
                  includedIds.add(id);
                } else {
                  includedIds.remove(id);
                }
              },
              onExactAmountChanged: (id, val) => exactAmounts[id] = val,
              onPercentageChanged: (id, val) => percentages[id] = val,
              onSharesChanged: (id, val) => shares[id] = val,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('₹100 / each'), findsOneWidget);

        // Toggle Paras (current user) off -> remaining 2 members pay ₹150 each.
        await tester.tap(find.text('Paras'));
        await tester.pumpAndSettle();

        expect(includeMe, isFalse);
        expect(find.text('₹150 / each'), findsOneWidget);
        expect(find.text('Excluded'), findsOneWidget);
      },
    );

    testWidgets(
      'supports switching modes and quick Fill evenly / Split 100% actions in dark mode',
      (tester) async {
        final includedIds = <String>{'p1', 'p2'};
        final exactAmounts = <String, double>{
          'current_user': 100,
          'p1': 50,
          'p2': 0,
        };
        final percentages = <String, double>{
          'current_user': 20,
          'p1': 30,
          'p2': 0,
        };
        final shares = <String, int>{'current_user': 1, 'p1': 1, 'p2': 1};
        final exactCtrls = <String, TextEditingController>{};
        final pctCtrls = <String, TextEditingController>{};
        SplitMode mode = SplitMode.equally;

        await tester.pumpWidget(
          _wrap(
            SplitOptionsSheet(
              selectedPartners: partners,
              currentUserName: 'Paras',
              totalAmount: 300,
              splitMode: mode,
              includeMeInSplit: true,
              includedPartnerIds: includedIds,
              includedMembersCount: 3,
              perPersonShare: 100,
              exactAmounts: exactAmounts,
              percentages: percentages,
              shares: shares,
              exactAmountControllers: exactCtrls,
              percentageControllers: pctCtrls,
              exactAmountsRemaining: 150,
              percentagesRemaining: 50,
              getShareAmountForId: (_) => 100,
              onModeChanged: (m) => mode = m,
              onToggleMe: (_) {},
              onTogglePartner: (_, _) {},
              onExactAmountChanged: (id, val) => exactAmounts[id] = val,
              onPercentageChanged: (id, val) => percentages[id] = val,
              onSharesChanged: (id, val) => shares[id] = val,
            ),
            brightness: Brightness.dark,
          ),
        );
        await tester.pumpAndSettle();

        // Exact mode -> Fill evenly
        await tester.tap(find.text('Exact'));
        await tester.pumpAndSettle();
        expect(find.text('Fill evenly'), findsOneWidget);
        await tester.tap(find.text('Fill evenly'));
        await tester.pumpAndSettle();
        expect(find.text('Balanced'), findsOneWidget);
        expect(exactAmounts['current_user'], 100);
        expect(exactAmounts['p1'], 100);
        expect(exactAmounts['p2'], 100);

        // Percent mode -> Split 100%
        await tester.tap(find.text('Percent'));
        await tester.pumpAndSettle();
        expect(find.text('Split 100%'), findsOneWidget);
        await tester.tap(find.text('Split 100%'));
        await tester.pumpAndSettle();
        expect(find.text('100%'), findsOneWidget);

        // Shares mode
        await tester.tap(find.text('Shares'));
        await tester.pumpAndSettle();
        expect(find.text('3 shares'), findsOneWidget);

        // Quick preset -> You owe full
        await tester.tap(find.text('You owe full'));
        await tester.pumpAndSettle();
        expect(find.text('Full amount owed by you'), findsOneWidget);

        // Quick preset -> They owe full
        await tester.tap(find.text('They owe full'));
        await tester.pumpAndSettle();
        expect(find.text('Full amount owed by friends'), findsOneWidget);

        for (final c in [...exactCtrls.values, ...pctCtrls.values]) {
          c.dispose();
        }
      },
    );
  });

  group('SplitPage Active Balances ordering', () {
    testWidgets(
      'shows highest owed-to-you at top and highest you-owe at bottom',
      (tester) async {
        final now = DateTime(2026, 12, 21, 12, 0);
        const uid = 'me';
        final vm = SplitViewModel();
        vm.setMockData(
          mockUserId: uid,
          profiles: [
            ProfileModel(id: uid, email: 'me@example.com', name: 'Me'),
            ProfileModel(id: 'u-charlie', email: 'c@example.com', name: 'Charlie'),
            ProfileModel(id: 'u-dave', email: 'd@example.com', name: 'Dave'),
            ProfileModel(id: 'u-bob', email: 'b@example.com', name: 'Bob'),
            ProfileModel(id: 'u-alice', email: 'a@example.com', name: 'Alice'),
          ],
          splitExpenses: [
            // Charlie: you owe ₹80 (net -80)
            SplitExpenseModel(
              id: 's1',
              payerId: 'u-charlie',
              borrowerId: uid,
              amount: 80,
              totalAmount: 160,
              description: 'Tea',
              status: 'pending',
              expenseDate: now,
              createdAt: now,
            ),
            // Dave: you owe ₹400 (net -400)
            SplitExpenseModel(
              id: 's2',
              payerId: 'u-dave',
              borrowerId: uid,
              amount: 400,
              totalAmount: 800,
              description: 'Dinner',
              status: 'pending',
              expenseDate: now.subtract(const Duration(minutes: 10)),
              createdAt: now,
            ),
            // Bob: owes you ₹120 (net +120)
            SplitExpenseModel(
              id: 's3',
              payerId: uid,
              borrowerId: 'u-bob',
              amount: 120,
              totalAmount: 240,
              description: 'Cab',
              status: 'pending',
              expenseDate: now.subtract(const Duration(minutes: 20)),
              createdAt: now,
            ),
            // Alice: owes you ₹500 (net +500)
            SplitExpenseModel(
              id: 's4',
              payerId: uid,
              borrowerId: 'u-alice',
              amount: 500,
              totalAmount: 1000,
              description: 'Flight',
              status: 'pending',
              expenseDate: now.subtract(const Duration(minutes: 30)),
              createdAt: now,
            ),
          ],
        );

        await tester.pumpWidget(_wrap(const SplitPage(), splitVM: vm));
        await tester.pumpAndSettle();

        final aliceY = tester.getTopLeft(find.text('Alice')).dy;
        final bobY = tester.getTopLeft(find.text('Bob')).dy;
        final charlieY = tester.getTopLeft(find.text('Charlie')).dy;
        final daveY = tester.getTopLeft(find.text('Dave')).dy;

        expect(aliceY, lessThan(bobY));
        expect(bobY, lessThan(charlieY));
        expect(charlieY, lessThan(daveY));
      },
    );
  });
}
