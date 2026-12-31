import 'package:expense_tracker/models/split_expense.dart';
import 'package:expense_tracker/viewmodels/split_viewmodel.dart';
import 'package:expense_tracker/views/split/add_split_page.dart';
import 'package:expense_tracker/widgets/form_primitives.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  for (final payer in [true, false]) {
    testWidgets(
      'Read-only details with viewer as ${payer ? 'payer' : 'borrower'}',
      (tester) async {
        final split = SplitExpenseModel(
          id: 's',
          createdBy: 'friend',
          payerId: payer ? 'me' : 'friend',
          borrowerId: payer ? 'friend' : 'me',
          payerName: 'Alex',
          borrowerName: 'Alex',
          amount: 35,
          totalAmount: 100,
          description: 'Dinner',
          category: 'Food',
          expenseDate: DateTime(2026, 12, 30),
          createdAt: DateTime(2026, 12, 30),
        );
        final vm = SplitViewModel()
          ..setMockData(mockUserId: 'me', splitExpenses: [split]);
        addTearDown(vm.dispose);
        await tester.binding.setSurfaceSize(const Size(340, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: vm,
            child: MaterialApp(
              theme: payer ? ThemeData.light() : ThemeData.dark(),
              home: AddSplitPage(splitExpense: split),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('View only'), findsOneWidget);
        expect(find.text('₹100.00'), findsOneWidget);
        expect(find.text('₹35.00'), findsOneWidget);
        expect(
          find.text(payer ? 'Alex’s share' : 'Your share'),
          findsOneWidget,
        );
        expect(
          find.text(payer ? 'Paid by you' : 'Paid by Alex'),
          findsOneWidget,
        );
        expect(find.byTooltip('Edit history'), findsOneWidget);
        expect(find.byTooltip('Delete split expense'), findsNothing);
        expect(find.byType(EditableText), findsNothing);
        expect(find.byType(StickySubmitBar), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
