import 'package:expense_tracker/theme/app_tokens.dart';
import 'package:expense_tracker/viewmodels/theme_viewmodel.dart';
import 'package:expense_tracker/widgets/category_chip_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'haptic_enabled': false});
  });

  testWidgets(
    'CategoryChipPicker auto-scrolls selected off-screen category into view',
    (tester) async {
      const categories = [
        'Food',
        'Transport',
        'Shopping',
        'Bills',
        'Entertainment',
        'Health',
        'Education',
        'Rent',
      ];

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => ThemeViewModel(),
          child: MaterialApp(
            theme: ThemeData(
              useMaterial3: true,
              extensions: const [AppSemanticColors.light],
            ),
            home: Scaffold(
              body: SizedBox(
                width: 320,
                child: CategoryChipPicker(
                  categories: categories,
                  selectedCategory: 'Rent',
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      // Post-frame ensureVisible runs after first layout frame.
      await tester.pumpAndSettle();

      final rentRect = tester.getRect(find.text('Rent'));
      expect(rentRect.left, greaterThanOrEqualTo(0));
      expect(rentRect.right, lessThanOrEqualTo(320));
    },
  );
}
