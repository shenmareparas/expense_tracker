import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/theme/app_tokens.dart';
import 'package:expense_tracker/viewmodels/theme_viewmodel.dart';
import 'package:expense_tracker/views/analytics/widgets/analytics_hero_card.dart';
import 'package:expense_tracker/views/home/widgets/home_summary_card.dart';
import 'package:expense_tracker/widgets/summary_hero_card.dart';

Widget _wrap(Widget child, {Brightness brightness = Brightness.light}) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5),
    brightness: brightness,
    surface: isDark ? const Color(0xFF0A0A0A) : null,
  );
  return ChangeNotifierProvider(
    create: (_) => ThemeViewModel(),
    child: MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: isDark ? Colors.black : null,
        extensions: [isDark ? AppSemanticColors.dark : AppSemanticColors.light],
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'haptic_enabled': false});
  });

  final now = DateTime(2026, 12, 21, 14, 0);
  final sampleTxs = [
    TransactionModel(
      id: 't1',
      userId: 'u1',
      amount: 1200,
      type: 'income',
      category: 'Salary',
      paymentMethod: 'upi',
      transactionDate: now,
      createdAt: now,
    ),
    TransactionModel(
      id: 't2',
      userId: 'u1',
      amount: 450,
      type: 'expense',
      category: 'Food',
      paymentMethod: 'cash',
      transactionDate: now,
      createdAt: now,
    ),
  ];

  group('Flat M3 Hero Cards', () {
    testWidgets('HomeSummaryCard renders cleanly in light and dark modes', (
      tester,
    ) async {
      for (final b in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(
          _wrap(
            HomeSummaryCard(
              income: 1200,
              expense: 450,
              transactionCount: 2,
              periodLabel: 'Cashflow · This Month',
              pendingSplitOwedToUser: 200,
              pendingSplitUserOwes: 50,
              onOpenSplitTab: () {},
            ),
            brightness: b,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cashflow · This Month'), findsOneWidget);
        expect(find.text('2 entries'), findsOneWidget);
        expect(find.text('Income'), findsOneWidget);
        expect(find.text('Spent'), findsOneWidget);
        expect(find.byType(HeroRatioBar), findsOneWidget);
        expect(find.byType(HeroMetricTile), findsNWidgets(2));
        expect(find.textContaining('friends owe you'), findsOneWidget);
      }
    });

    testWidgets('AnalyticsHeroCard renders cleanly and switches tabs', (
      tester,
    ) async {
      String? tapped;
      await tester.pumpWidget(
        _wrap(
          AnalyticsHeroCard(
            selectedCardView: 'expense',
            tabOrder: const ['expense', 'income', 'net'],
            income: 1200,
            expense: 450,
            balance: 750,
            transactions: sampleTxs,
            onTabSelected: (tab) => tapped = tab,
          ),
          brightness: Brightness.dark,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Total Spending'), findsOneWidget);
      expect(find.text('Spent across 1 transaction'), findsOneWidget);

      await tester.tap(find.text('Income'));
      await tester.pump();
      expect(tapped, 'income');
    });

    testWidgets('HeroMetricTile triggers onTap when interactive', (
      tester,
    ) async {
      bool tapped = false;
      await tester.pumpWidget(
        _wrap(
          HeroMetricTile(
            label: 'You are owed',
            amount: 350,
            icon: Icons.arrow_downward_rounded,
            accentColor: AppSemanticColors.light.income,
            isSelected: true,
            onTap: () => tapped = true,
          ),
        ),
      );
      await tester.tap(find.text('You are owed'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets(
      'HomeSummaryCard toggles between expanded and minimized states',
      (tester) async {
        bool minimized = false;
        await tester.pumpWidget(
          _wrap(
            StatefulBuilder(
              builder: (context, setState) => HomeSummaryCard(
                income: 1200,
                expense: 450,
                transactionCount: 2,
                periodLabel: 'Cashflow · This Month',
                pendingSplitOwedToUser: 200,
                isMinimized: minimized,
                onToggleMinimized: () => setState(() => minimized = !minimized),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip('Minimize cashflow'), findsOneWidget);
        await tester.tap(find.byTooltip('Minimize cashflow'));
        await tester.pumpAndSettle();

        expect(minimized, isTrue);
        expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);

        await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
        await tester.pumpAndSettle();
        expect(minimized, isFalse);
      },
    );

    test('ThemeViewModel persists cashflow_card_minimized preference', () async {
      SharedPreferences.setMockInitialValues({
        'cashflow_card_minimized': true,
      });
      final vm = ThemeViewModel();
      await Future<void>.delayed(Duration.zero);
      expect(vm.isCashflowCardMinimized, isTrue);

      await vm.setCashflowCardMinimized(false);
      expect(vm.isCashflowCardMinimized, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('cashflow_card_minimized'), isFalse);
    });
  });
}
