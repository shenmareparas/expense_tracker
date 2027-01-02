import 'package:expense_tracker/viewmodels/theme_viewmodel.dart';
import 'package:expense_tracker/widgets/rounded_dismissible.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ThemeViewModel swipe gestures preference', () {
    test('defaults to true', () async {
      SharedPreferences.setMockInitialValues({});
      final vm = ThemeViewModel();
      await Future<void>.delayed(Duration.zero);

      expect(vm.swipeGesturesEnabled, isTrue);
    });

    test('persists false and notifies listeners', () async {
      SharedPreferences.setMockInitialValues({});
      final vm = ThemeViewModel();
      await Future<void>.delayed(Duration.zero);

      var notifyCount = 0;
      vm.addListener(() => notifyCount++);

      await vm.setSwipeGesturesEnabled(false);

      expect(vm.swipeGesturesEnabled, isFalse);
      expect(notifyCount, 1);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('swipe_gestures_enabled'), isFalse);

      // Fresh instance loads persisted value
      final reloaded = ThemeViewModel();
      await Future<void>.delayed(Duration.zero);
      expect(reloaded.swipeGesturesEnabled, isFalse);
    });
  });

  group('RoundedDismissible enabled flag', () {
    testWidgets('wraps child in Dismissible when enabled is true', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: RoundedDismissible(
              itemKey: Key('item_1'),
              backgroundColor: Colors.red,
              child: Text('Swipeable Item'),
            ),
          ),
        ),
      );

      expect(find.byType(Dismissible), findsOneWidget);
      expect(find.text('Swipeable Item'), findsOneWidget);
    });

    testWidgets(
      'omits Dismissible, keeps margin, and ignores swipe when enabled is false',
      (tester) async {
        var dismissed = false;
        var swipedRight = false;
        const testMargin = EdgeInsets.symmetric(vertical: 8, horizontal: 12);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RoundedDismissible(
                itemKey: const Key('item_2'),
                enabled: false,
                margin: testMargin,
                backgroundColor: Colors.red,
                onDismissed: (_) => dismissed = true,
                onSwipeRight: () async => swipedRight = true,
                child: const Text('Static Item'),
              ),
            ),
          ),
        );

        expect(find.byType(Dismissible), findsNothing);
        expect(find.text('Static Item'), findsOneWidget);

        final paddingWidget = tester.widget<Padding>(
          find.byType(Padding).first,
        );
        expect(paddingWidget.padding, testMargin);

        await tester.drag(find.text('Static Item'), const Offset(-400, 0));
        await tester.pumpAndSettle();
        await tester.drag(find.text('Static Item'), const Offset(400, 0));
        await tester.pumpAndSettle();

        expect(dismissed, isFalse);
        expect(swipedRight, isFalse);
        expect(find.text('Static Item'), findsOneWidget);
      },
    );
  });
}
