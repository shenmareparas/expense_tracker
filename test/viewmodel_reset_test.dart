import 'package:expense_tracker/models/profile.dart';
import 'package:expense_tracker/models/split_expense.dart';
import 'package:expense_tracker/viewmodels/split_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SplitViewModel stateVersion and reset', () {
    test('increments stateVersion on notifyListeners and clears all state on reset', () {
      final now = DateTime(2026, 12, 22, 12, 0);
      final vm = SplitViewModel();
      vm.setMockData(
        mockUserId: 'u1',
        profiles: [ProfileModel(id: 'u2', email: 'b@example.com', name: 'Bob')],
        splitExpenses: [
          SplitExpenseModel(
            id: 's1',
            payerId: 'u1',
            borrowerId: 'u2',
            amount: 150,
            totalAmount: 300,
            description: 'Dinner',
            expenseDate: now,
            createdAt: now,
          ),
        ],
      );

      expect(vm.totalOwedToUser, 150.0);
      expect(vm.profiles.length, 1);

      final beforeVersion = vm.stateVersion;
      vm.reset();

      expect(vm.stateVersion, greaterThan(beforeVersion));
      expect(vm.profiles, isEmpty);
      expect(vm.splitExpenses, isEmpty);
      expect(vm.hiddenFriendIds, isEmpty);
      expect(vm.totalOwedToUser, 0.0);
      expect(vm.totalUserOwes, 0.0);
      expect(vm.errorMessage, isNull);
    });
  });
}
