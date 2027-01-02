import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:expense_tracker/viewmodels/split_viewmodel.dart';
import 'package:expense_tracker/models/profile.dart';
import 'package:expense_tracker/models/split_expense.dart';
import 'package:expense_tracker/models/transaction.dart';

class _FakeCustomFriendsDb implements DatabaseService {
  final List<ProfileModel> stored = [];
  int upsertCalls = 0;

  @override
  Future<List<ProfileModel>> getCustomFriends({
    bool forceRefresh = false,
  }) async {
    return List.unmodifiable(stored);
  }

  @override
  Future<void> upsertCustomFriends(List<ProfileModel> profiles) async {
    upsertCalls++;
    for (final p in profiles) {
      if (!stored.any((existing) => existing.id == p.id)) {
        stored.add(p);
      }
    }
  }

  @override
  Future<void> updateCustomFriend({
    required String id,
    required String name,
  }) async {
    final idx = stored.indexWhere((p) => p.id == id);
    if (idx != -1) {
      final existing = stored[idx];
      stored[idx] = ProfileModel(
        id: existing.id,
        email: existing.email,
        name: name,
      );
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('only the payer settles and only the creator edits', () async {
    final split = SplitExpenseModel(
      id: 'bill',
      createdBy: 'a',
      payerId: 'b',
      borrowerId: 'a',
      amount: 12,
      totalAmount: 24,
      description: 'Lunch',
      expenseDate: DateTime.now(),
      createdAt: DateTime.now(),
    );
    final saved = SplitExpenseModel.fromJson(split.toJson()).copyWith();
    expect(saved.canManage('a'), isTrue);
    expect(saved.canManage('b'), isFalse);
    expect(saved.canManage(null), isFalse);
    final vm = SplitViewModel()
      ..setMockData(mockUserId: 'b', splitExpenses: [saved]);
    var changes = 0;
    vm.addListener(() => changes++);
    expect(saved.canSettle('b'), isTrue);
    expect(saved.canSettle('a'), isFalse);
    expect(saved.canSettle(null), isFalse);
    await vm.deleteSplitExpense(saved.id);
    await vm.deleteSplitExpenseGroup([saved.id]);
    expect(
      await vm.updateSplitExpenseGroup(
        oldSplitIds: [saved.id],
        borrowerSplits: [],
        totalAmount: 10,
        description: 'Edit',
        expenseDate: saved.expenseDate,
      ),
      isFalse,
    );
    vm.setMockData(mockUserId: 'a');
    changes = 0;
    await vm.settleUpWithPartner('b');
    await vm.toggleSettled(saved);
    expect(changes, 0);
    expect(vm.splitExpenses.single.status, 'pending');
    vm.dispose();
  });

  test(
    'net creditor can settle up mixed-direction splits while net debtor cannot',
    () async {
      final now = DateTime.now();
      final aLent = SplitExpenseModel(
        id: 'a-lent',
        createdBy: 'a',
        payerId: 'a',
        borrowerId: 'b',
        amount: 500,
        totalAmount: 1000,
        description: 'Dinner',
        expenseDate: now,
        createdAt: now,
      );
      final bLent = SplitExpenseModel(
        id: 'b-lent',
        createdBy: 'b',
        payerId: 'b',
        borrowerId: 'a',
        amount: 200,
        totalAmount: 400,
        description: 'Snacks',
        expenseDate: now,
        createdAt: now,
      );

      final vm = SplitViewModel()
        ..setMockData(mockUserId: 'a', splitExpenses: [aLent, bLent]);
      expect(vm.canSettleUpWithPartner('b'), isTrue);
      expect(aLent.canSettle('a'), isTrue);
      expect(bLent.canSettle('a'), isFalse);

      // Net debtor (b) cannot settle up mixed-direction splits
      vm.setMockData(mockUserId: 'b', splitExpenses: [aLent, bLent]);
      var changes = 0;
      vm.addListener(() => changes++);
      expect(vm.canSettleUpWithPartner('a'), isFalse);
      await vm.settleUpWithPartner('a');
      expect(changes, 0);
      expect(vm.splitExpenses.every((s) => s.status == 'pending'), isTrue);

      // Exact tie cannot settle up either direction
      final tiedB = bLent.copyWith(amount: 500);
      vm.setMockData(mockUserId: 'a', splitExpenses: [aLent, tiedB]);
      expect(vm.canSettleUpWithPartner('b'), isFalse);
      vm.dispose();
    },
  );

  test(
    'net creditor can settle up mixed-direction splits while net debtor cannot',
    () async {
      final now = DateTime.now();
      final aLent = SplitExpenseModel(
        id: 'a-lent',
        createdBy: 'a',
        payerId: 'a',
        borrowerId: 'b',
        amount: 500,
        totalAmount: 1000,
        description: 'Dinner',
        expenseDate: now,
        createdAt: now,
      );
      final bLent = SplitExpenseModel(
        id: 'b-lent',
        createdBy: 'b',
        payerId: 'b',
        borrowerId: 'a',
        amount: 200,
        totalAmount: 400,
        description: 'Snacks',
        expenseDate: now,
        createdAt: now,
      );

      final vm = SplitViewModel()
        ..setMockData(mockUserId: 'a', splitExpenses: [aLent, bLent]);
      expect(vm.canSettleUpWithPartner('b'), isTrue);
      expect(aLent.canSettle('a'), isTrue);
      expect(bLent.canSettle('a'), isFalse);

      // Net debtor (b) cannot settle up mixed-direction splits
      vm.setMockData(mockUserId: 'b', splitExpenses: [aLent, bLent]);
      var changes = 0;
      vm.addListener(() => changes++);
      expect(vm.canSettleUpWithPartner('a'), isFalse);
      await vm.settleUpWithPartner('a');
      expect(changes, 0);
      expect(vm.splitExpenses.every((s) => s.status == 'pending'), isTrue);

      // Exact tie cannot settle up either direction
      final tiedB = bLent.copyWith(amount: 500);
      vm.setMockData(mockUserId: 'a', splitExpenses: [aLent, tiedB]);
      expect(vm.canSettleUpWithPartner('b'), isFalse);
      vm.dispose();
    },
  );

  group('SplitViewModel.extractSplitDescription', () {
    test(
      'extracts description from standard split transaction description',
      () {
        expect(
          SplitViewModel.extractSplitDescription('Split: Dinner (Alice, Bob)'),
          'Dinner',
        );
        expect(
          SplitViewModel.extractSplitDescription('Split: Team Lunch (Charlie)'),
          'Team Lunch',
        );
        expect(
          SplitViewModel.extractSplitDescription('Split: Grocery'),
          'Grocery',
        );
        expect(
          SplitViewModel.extractSplitDescription('split: Movie tickets (Dave)'),
          'Movie tickets',
        );
      },
    );

    test('handles descriptions without Split prefix or partner suffixes', () {
      expect(
        SplitViewModel.extractSplitDescription('Dinner with friends'),
        'Dinner with friends',
      );
      expect(SplitViewModel.extractSplitDescription(''), '');
    });
  });

  group('SplitViewModel Analytics Calculations', () {
    late SplitViewModel viewModel;
    const currentUserId = 'user-123';
    const friendId = 'friend-456';
    const friendId2 = 'friend-789';
    final now = DateTime(2026, 11, 1, 14, 0);

    setUp(() {
      viewModel = SplitViewModel();
    });

    test(
      'calculates user share when user paid and split 50/50 with friend',
      () {
        final split = SplitExpenseModel(
          id: 'split-1',
          payerId: currentUserId,
          borrowerId: friendId,
          amount: 500.0,
          totalAmount: 1000.0,
          description: 'Dinner',
          category: 'Food',
          expenseDate: now,
          createdAt: now,
        );

        viewModel.setMockData(
          splitExpenses: [split],
          mockUserId: currentUserId,
        );

        final tx = TransactionModel(
          id: 'tx-1',
          userId: currentUserId,
          amount: 1000.0,
          type: 'expense',
          category: 'Food',
          description: 'Split: Dinner (Friend)',
          paymentMethod: 'upi',
          transactionDate: now,
          createdAt: now,
        );

        final share = viewModel.getUserShareForSplitTransaction(tx);
        expect(share, 500.0);
      },
    );

    test('calculates user share in multi-person split (3 people, unequal)', () {
      final split1 = SplitExpenseModel(
        id: 'split-1',
        payerId: currentUserId,
        borrowerId: friendId,
        amount: 400.0,
        totalAmount: 1200.0,
        description: 'Team Lunch',
        category: 'Food',
        expenseDate: now,
        createdAt: now,
      );
      final split2 = SplitExpenseModel(
        id: 'split-2',
        payerId: currentUserId,
        borrowerId: friendId2,
        amount: 500.0,
        totalAmount: 1200.0,
        description: 'Team Lunch',
        category: 'Food',
        expenseDate: now,
        createdAt: now,
      );

      viewModel.setMockData(
        splitExpenses: [split1, split2],
        mockUserId: currentUserId,
      );

      final tx = TransactionModel(
        id: 'tx-2',
        userId: currentUserId,
        amount: 1200.0,
        type: 'expense',
        category: 'Food',
        description: 'Split: Team Lunch (Alice, Bob)',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );

      final share = viewModel.getUserShareForSplitTransaction(tx);
      expect(share, 300.0);
    });

    test('returns 0 when partner owes full (user share is 0)', () {
      final split = SplitExpenseModel(
        id: 'split-full',
        payerId: currentUserId,
        borrowerId: friendId,
        amount: 500.0,
        totalAmount: 500.0,
        description: 'Movie ticket',
        category: 'Entertainment',
        expenseDate: now,
        createdAt: now,
      );

      viewModel.setMockData(splitExpenses: [split], mockUserId: currentUserId);

      final tx = TransactionModel(
        id: 'tx-full',
        userId: currentUserId,
        amount: 500.0,
        type: 'expense',
        category: 'Entertainment',
        description: 'Split: Movie ticket (Friend)',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );

      final share = viewModel.getUserShareForSplitTransaction(tx);
      expect(share, 0.0);
    });

    test('transformTransactionsForAnalytics adjusts split amounts and filters settlement income', () {
      final split = SplitExpenseModel(
        id: 'split-1',
        payerId: currentUserId,
        borrowerId: friendId,
        amount: 200.0,
        totalAmount: 600.0,
        description: 'Uber Ride',
        category: 'Transport',
        expenseDate: now,
        createdAt: now,
      );

      viewModel.setMockData(splitExpenses: [split], mockUserId: currentUserId);

      final splitTx = TransactionModel(
        id: 'tx-split',
        userId: currentUserId,
        amount: 600.0,
        type: 'expense',
        category: 'Transport',
        description: 'Split: Uber Ride (Bob)',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );

      final regularTx = TransactionModel(
        id: 'tx-normal',
        userId: currentUserId,
        amount: 50.0,
        type: 'expense',
        category: 'Food',
        description: 'Coffee',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );

      final settlementIncomeTx = TransactionModel(
        id: 'tx-settle-income',
        userId: currentUserId,
        amount: 200.0,
        type: 'income',
        category: 'General',
        description: 'Settlement from Bob',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );

      final regularIncomeTx = TransactionModel(
        id: 'tx-salary',
        userId: currentUserId,
        amount: 50000.0,
        type: 'income',
        category: 'Salary',
        description: 'Monthly Salary',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );

      final transformed = viewModel.transformTransactionsForAnalytics([
        splitTx,
        regularTx,
        settlementIncomeTx,
        regularIncomeTx,
      ]);

      final transformedSplit = transformed.firstWhere(
        (t) => t.id == 'tx-split',
      );
      expect(transformedSplit.amount, 400.0);

      final transformedRegular = transformed.firstWhere(
        (t) => t.id == 'tx-normal',
      );
      expect(transformedRegular.amount, 50.0);

      expect(transformed.any((t) => t.id == 'tx-settle-income'), false);
      expect(transformed.any((t) => t.id == 'tx-salary'), true);
    });

    test('includes other users split of food in analytics where current user is borrower', () {
      final borrowerSplit = SplitExpenseModel(
        id: 'split-alice-1',
        payerId: friendId,
        borrowerId: currentUserId,
        amount: 350.0,
        totalAmount: 700.0,
        description: 'Italian Dinner',
        category: 'Food',
        expenseDate: now,
        createdAt: now,
      );

      viewModel.setMockData(
        splitExpenses: [borrowerSplit],
        mockUserId: currentUserId,
      );

      final myOwnTx = TransactionModel(
        id: 'my-tx-1',
        userId: currentUserId,
        amount: 150.0,
        type: 'expense',
        category: 'Food',
        description: 'Lunch',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );

      final transformed = viewModel.transformTransactionsForAnalytics([
        myOwnTx,
      ]);

      final includedSplit = transformed.firstWhere(
        (t) => t.id == 'split_borrower_split-alice-1',
      );
      expect(includedSplit.amount, 350.0);
      expect(includedSplit.category, 'Food');
      expect(includedSplit.type, 'expense');
    });

    test('excludes settlement to friend expense to avoid double counting with borrower split', () {
      final borrowerSplit = SplitExpenseModel(
        id: 'split-alice-1',
        payerId: friendId,
        borrowerId: currentUserId,
        amount: 350.0,
        totalAmount: 700.0,
        description: 'Italian Dinner',
        category: 'Food',
        expenseDate: now,
        createdAt: now,
      );

      viewModel.setMockData(
        splitExpenses: [borrowerSplit],
        mockUserId: currentUserId,
      );

      final settlementExpenseTx = TransactionModel(
        id: 'tx-settle-expense',
        userId: currentUserId,
        amount: 350.0,
        type: 'expense',
        category: 'General',
        description: 'Settlement to Alice',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );

      final transformed = viewModel.transformTransactionsForAnalytics([
        settlementExpenseTx,
      ]);

      expect(transformed.any((t) => t.id == 'tx-settle-expense'), false);
      expect(
        transformed.any((t) => t.id == 'split_borrower_split-alice-1'),
        true,
      );
    });

    test(
      'respects date boundaries when including other users split expenses',
      () {
        final oldSplit = SplitExpenseModel(
          id: 'split-old',
          payerId: friendId,
          borrowerId: currentUserId,
          amount: 200.0,
          totalAmount: 400.0,
          description: 'Old Dinner',
          category: 'Food',
          expenseDate: DateTime(2026, 10, 1),
          createdAt: DateTime(2026, 10, 1),
        );

        final recentSplit = SplitExpenseModel(
          id: 'split-recent',
          payerId: friendId,
          borrowerId: currentUserId,
          amount: 300.0,
          totalAmount: 600.0,
          description: 'Recent Dinner',
          category: 'Food',
          expenseDate: DateTime(2026, 11, 2),
          createdAt: DateTime(2026, 11, 2),
        );

        viewModel.setMockData(
          splitExpenses: [oldSplit, recentSplit],
          mockUserId: currentUserId,
        );

        final transformed = viewModel.transformTransactionsForAnalytics(
          [],
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 30, 23, 59, 59),
        );

        expect(
          transformed.any((t) => t.id == 'split_borrower_split-recent'),
          true,
        );
        expect(
          transformed.any((t) => t.id == 'split_borrower_split-old'),
          false,
        );
      },
    );
  });

  group('SplitViewModel.getBorrowerSplitTransactions', () {
    late SplitViewModel viewModel;
    const currentUserId = 'user-123';
    const friendId = 'friend-456';
    final now = DateTime(2026, 11, 1, 14, 0);

    setUp(() {
      viewModel = SplitViewModel();
    });

    test('returns synthesized transactions for split expenses where user is borrower without payer name in title', () {
      final split = SplitExpenseModel(
        id: 'split-101',
        payerId: friendId,
        borrowerId: currentUserId,
        amount: 250.0,
        totalAmount: 500.0,
        description: 'Groceries',
        category: 'Shopping',
        expenseDate: now,
        createdAt: now,
        payerName: 'Bob',
      );

      viewModel.setMockData(splitExpenses: [split], mockUserId: currentUserId);

      final txs = viewModel.getBorrowerSplitTransactions();
      expect(txs.length, 1);
      final t = txs.first;
      expect(t.id, 'split_borrower_split-101');
      expect(t.userId, currentUserId);
      expect(t.amount, 250.0);
      expect(t.type, 'expense');
      expect(t.category, 'Shopping');
      expect(t.description, 'Split: Groceries');
      expect(t.transactionDate, now);
    });

    test(
      'filters by category, payment method, date boundaries, and search query',
      () {
        final split1 = SplitExpenseModel(
          id: 'split-food',
          payerId: friendId,
          borrowerId: currentUserId,
          amount: 300.0,
          totalAmount: 600.0,
          description: 'Pizza',
          category: 'Food',
          expenseDate: DateTime(2026, 11, 2),
          createdAt: DateTime(2026, 11, 2),
          payerName: 'Bob',
        );
        final split2 = SplitExpenseModel(
          id: 'split-travel',
          payerId: friendId,
          borrowerId: currentUserId,
          amount: 150.0,
          totalAmount: 300.0,
          description: 'Metro pass',
          category: 'Travel',
          expenseDate: DateTime(2026, 11, 5),
          createdAt: DateTime(2026, 11, 5),
          payerName: 'Bob',
        );

        viewModel.setMockData(
          splitExpenses: [split1, split2],
          mockUserId: currentUserId,
        );

        final foodTxs = viewModel.getBorrowerSplitTransactions(
          categories: ['Food'],
        );
        expect(foodTxs.length, 1);
        expect(foodTxs.first.id, 'split_borrower_split-food');

        final searchTxs = viewModel.getBorrowerSplitTransactions(
          searchQuery: 'metro',
        );
        expect(searchTxs.length, 1);
        expect(searchTxs.first.id, 'split_borrower_split-travel');

        final payerSearchTxs = viewModel.getBorrowerSplitTransactions(
          searchQuery: 'bob',
        );
        expect(payerSearchTxs.length, 2);

        final incomeTxs = viewModel.getBorrowerSplitTransactions(
          type: 'income',
        );
        expect(incomeTxs.isEmpty, true);

        final expenseTxs = viewModel.getBorrowerSplitTransactions(
          type: 'expense',
        );
        expect(expenseTxs.isEmpty, true);

        final splitTxs = viewModel.getBorrowerSplitTransactions(type: 'split');
        expect(splitTxs.length, 2);

        final cashTxs = viewModel.getBorrowerSplitTransactions(
          paymentMethod: 'cash',
        );
        expect(cashTxs.isEmpty, true);
      },
    );

    test(
      'ignores split expenses if already present in existing transactions list',
      () {
        final split = SplitExpenseModel(
          id: 'split-food-1',
          payerId: friendId,
          borrowerId: currentUserId,
          amount: 200.0,
          totalAmount: 400.0,
          description: 'Snacks',
          category: 'Food',
          expenseDate: now,
          createdAt: now,
          payerName: 'Bob',
        );

        viewModel.setMockData(
          splitExpenses: [split],
          mockUserId: currentUserId,
        );

        final existingTx = TransactionModel(
          id: 'tx-existing',
          userId: currentUserId,
          amount: 200.0,
          type: 'expense',
          category: 'Food',
          description: 'Split: Snacks',
          paymentMethod: 'upi',
          transactionDate: now,
          createdAt: now,
        );

        final txs = viewModel.getBorrowerSplitTransactions(
          existingTransactions: [existingTx],
        );
        expect(txs.isEmpty, true);
      },
    );

    test('keeps borrower split when personal expense has same name/amount or nearby date', () {
      final split = SplitExpenseModel(
        id: 'split-biryani',
        payerId: friendId,
        borrowerId: currentUserId,
        amount: 200.0,
        totalAmount: 400.0,
        description: 'Biryani',
        category: 'Food',
        expenseDate: now,
        createdAt: now,
        payerName: 'Anshul',
      );

      viewModel.setMockData(splitExpenses: [split], mockUserId: currentUserId);

      final personalSameAmount = TransactionModel(
        id: 'tx-personal-old',
        userId: currentUserId,
        amount: 200.0,
        type: 'expense',
        category: 'Food',
        description: 'Biryani',
        paymentMethod: 'upi',
        transactionDate: now.subtract(const Duration(days: 5)),
        createdAt: now.subtract(const Duration(days: 5)),
      );

      final personalNearbyTime = TransactionModel(
        id: 'tx-personal-nearby',
        userId: currentUserId,
        amount: 150.0,
        type: 'expense',
        category: 'Food',
        description: 'Biryani',
        paymentMethod: 'upi',
        transactionDate: now.add(const Duration(minutes: 30)),
        createdAt: now.add(const Duration(minutes: 30)),
      );

      final otherSplitPrefix = TransactionModel(
        id: 'tx-other-split',
        userId: currentUserId,
        amount: 200.0,
        type: 'expense',
        category: 'Food',
        description: 'Split: Biryani & Coke (Rahul)',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );

      final payerSplitDiffAmount = TransactionModel(
        id: 'tx-payer-split',
        userId: currentUserId,
        amount: 400.0,
        type: 'expense',
        category: 'Food',
        description: 'Split: Biryani (Rahul)',
        paymentMethod: 'upi',
        transactionDate: now.add(const Duration(minutes: 15)),
        createdAt: now.add(const Duration(minutes: 15)),
      );

      final txs = viewModel.getBorrowerSplitTransactions(
        existingTransactions: [
          personalSameAmount,
          personalNearbyTime,
          otherSplitPrefix,
          payerSplitDiffAmount,
        ],
      );

      expect(txs.length, 1);
      expect(txs.first.id, 'split_borrower_split-biryani');
    });
  });

  group('SplitViewModel.orderedPartnerProfiles', () {
    test('places partners with split expenses above others and excludes current user', () {
      final viewModel = SplitViewModel();
      const currentUserId = 'user-me';
      final now = DateTime(2026, 11, 1, 14, 0);

      final profiles = [
        ProfileModel(id: currentUserId, email: 'me@example.com', name: 'Me'),
        ProfileModel(id: 'u-no-split-1', email: 'a@example.com', name: 'Alice'),
        ProfileModel(id: 'u-with-split-1', email: 'b@example.com', name: 'Bob'),
        ProfileModel(
          id: 'u-no-split-2',
          email: 'c@example.com',
          name: 'Charlie',
        ),
        ProfileModel(
          id: 'u-with-split-2',
          email: 'd@example.com',
          name: 'Dave',
        ),
      ];

      final splits = [
        SplitExpenseModel(
          id: 's1',
          payerId: currentUserId,
          borrowerId: 'u-with-split-1',
          amount: 100,
          totalAmount: 200,
          description: 'Lunch',
          status: 'pending',
          expenseDate: now,
          createdAt: now,
        ),
        SplitExpenseModel(
          id: 's2',
          payerId: 'u-with-split-2',
          borrowerId: currentUserId,
          amount: 50,
          totalAmount: 100,
          description: 'Coffee',
          status: 'settled',
          expenseDate: now,
          createdAt: now,
        ),
      ];

      viewModel.setMockData(
        profiles: profiles,
        splitExpenses: splits,
        mockUserId: currentUserId,
      );

      final orderedIds = viewModel.orderedPartnerProfiles
          .map((p) => p.id)
          .toList();
      expect(orderedIds, [
        'u-with-split-1',
        'u-with-split-2',
        'u-no-split-1',
        'u-no-split-2',
      ]);
    });
  });

  group('SplitViewModel.orderedPartnerProfiles', () {
    test('places partners with split expenses above others and excludes current user', () {
      final viewModel = SplitViewModel();
      const currentUserId = 'user-me';
      final now = DateTime(2026, 11, 1, 14, 0);

      final profiles = [
        ProfileModel(id: currentUserId, email: 'me@example.com', name: 'Me'),
        ProfileModel(id: 'u-no-split-1', email: 'a@example.com', name: 'Alice'),
        ProfileModel(id: 'u-with-split-1', email: 'b@example.com', name: 'Bob'),
        ProfileModel(
          id: 'u-no-split-2',
          email: 'c@example.com',
          name: 'Charlie',
        ),
        ProfileModel(
          id: 'u-with-split-2',
          email: 'd@example.com',
          name: 'Dave',
        ),
      ];

      final splits = [
        SplitExpenseModel(
          id: 's1',
          payerId: currentUserId,
          borrowerId: 'u-with-split-1',
          amount: 100,
          totalAmount: 200,
          description: 'Lunch',
          status: 'pending',
          expenseDate: now,
          createdAt: now,
        ),
        SplitExpenseModel(
          id: 's2',
          payerId: 'u-with-split-2',
          borrowerId: currentUserId,
          amount: 50,
          totalAmount: 100,
          description: 'Coffee',
          status: 'settled',
          expenseDate: now,
          createdAt: now,
        ),
      ];

      viewModel.setMockData(
        profiles: profiles,
        splitExpenses: splits,
        mockUserId: currentUserId,
      );

      final orderedIds = viewModel.orderedPartnerProfiles
          .map((p) => p.id)
          .toList();
      expect(orderedIds, [
        'u-with-split-1',
        'u-with-split-2',
        'u-no-split-1',
        'u-no-split-2',
      ]);
    });
  });

  group('SplitViewModel.updateCustomProfile', () {
    test('updates custom friend name and cached split display names', () async {
      final fakeDb = _FakeCustomFriendsDb();
      const currentUserId = 'user-me';
      const customId = 'custom-1';
      final now = DateTime(2026, 11, 1, 14, 0);
      final initialProfile = ProfileModel(
        id: customId,
        email: 'alex@friend.local',
        name: 'Alex',
      );
      fakeDb.stored.add(initialProfile);

      final viewModel = SplitViewModel(databaseService: fakeDb);
      viewModel.setMockData(
        customProfiles: [initialProfile],
        splitExpenses: [
          SplitExpenseModel(
            id: 's1',
            payerId: currentUserId,
            borrowerId: customId,
            amount: 150,
            totalAmount: 300,
            description: 'Dinner',
            status: 'pending',
            expenseDate: now,
            createdAt: now,
            borrowerName: 'Alex',
          ),
        ],
        mockUserId: currentUserId,
      );

      final updated = await viewModel.updateCustomProfile(
        id: customId,
        name: 'Alex Johnson',
      );

      expect(updated, isTrue);
      expect(viewModel.profiles.first.displayName, 'Alex Johnson');
      expect(viewModel.splitExpenses.first.displayBorrower, 'Alex Johnson');
      expect(fakeDb.stored.first.displayName, 'Alex Johnson');
    });
  });

  group('SplitViewModel cloud migration', () {
    test(
      'migrates legacy and scoped local friends once and clears local keys',
      () async {
        const uid = 'user-me';
        final legacyFriend = ProfileModel(
          id: 'legacy-1',
          email: 'rohan@friend.local',
          name: 'Rohan',
        );
        final scopedFriend = ProfileModel(
          id: 'scoped-1',
          email: 'neha@friend.local',
          name: 'Neha',
        );
        SharedPreferences.setMockInitialValues({
          'custom_friend_profiles': [jsonEncode(legacyFriend.toJson())],
          'custom_friend_profiles_$uid': [jsonEncode(scopedFriend.toJson())],
        });

        final fakeDb = _FakeCustomFriendsDb();
        final viewModel = SplitViewModel(databaseService: fakeDb);
        viewModel.setMockData(mockUserId: uid);

        await viewModel.loadCustomProfiles();
        expect(fakeDb.upsertCalls, 1);
        expect(viewModel.profiles.map((p) => p.id).toSet(), {
          'legacy-1',
          'scoped-1',
        });

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('custom_friends_migrated_$uid'), isTrue);
        expect(prefs.getStringList('custom_friend_profiles'), isNull);
        expect(prefs.getStringList('custom_friend_profiles_$uid'), isNull);

        // Second load must not re-run migration upsert.
        await viewModel.loadCustomProfiles();
        expect(fakeDb.upsertCalls, 1);
      },
    );
  });

  group('SplitViewModel.getSisterSplits', () {
    test('returns all sister splits belonging to the same bill', () {
      final viewModel = SplitViewModel();
      const currentUserId = 'user-me';
      final now = DateTime(2026, 11, 1, 14, 0);

      final s1 = SplitExpenseModel(
        id: 's1',
        payerId: currentUserId,
        borrowerId: 'friend-1',
        amount: 100,
        totalAmount: 300,
        description: 'Dinner',
        expenseDate: now,
        createdAt: now,
      );
      final s2 = SplitExpenseModel(
        id: 's2',
        payerId: currentUserId,
        borrowerId: 'friend-2',
        amount: 100,
        totalAmount: 300,
        description: 'Dinner',
        expenseDate: now,
        createdAt: now,
      );
      final unrelated = SplitExpenseModel(
        id: 's3',
        payerId: currentUserId,
        borrowerId: 'friend-3',
        amount: 50,
        totalAmount: 100,
        description: 'Coffee',
        expenseDate: now,
        createdAt: now,
      );

      viewModel.setMockData(
        splitExpenses: [s1, s2, unrelated],
        mockUserId: currentUserId,
      );

      final sisters = viewModel.getSisterSplits(s1);
      expect(sisters.map((s) => s.id).toList(), ['s1', 's2']);
    });
  });

  group('SplitViewModel.getUserShareForSplitTransaction non-split safety', () {
    test('does not match non-split personal expense to an older split with same amount and substring description', () {
      final viewModel = SplitViewModel();
      const currentUserId = 'user-me';
      final oldDate = DateTime(2026, 9, 21, 5, 38);
      final today = DateTime(2026, 11, 28, 5, 39);

      final oldSplit1 = SplitExpenseModel(
        id: 'old-1',
        payerId: currentUserId,
        borrowerId: 'friend-1',
        amount: 16.67,
        totalAmount: 50.0,
        description: 'Coffee',
        status: 'settled',
        expenseDate: oldDate,
        createdAt: oldDate,
      );
      final oldSplit2 = SplitExpenseModel(
        id: 'old-2',
        payerId: currentUserId,
        borrowerId: 'friend-2',
        amount: 16.67,
        totalAmount: 50.0,
        description: 'Coffee',
        status: 'settled',
        expenseDate: oldDate,
        createdAt: oldDate,
      );

      viewModel.setMockData(
        splitExpenses: [oldSplit1, oldSplit2],
        mockUserId: currentUserId,
      );

      final personalTx = TransactionModel(
        id: 'tx-today',
        userId: currentUserId,
        amount: 50.0,
        type: 'expense',
        category: 'Food',
        description: 'Coffee + Poha',
        paymentMethod: 'upi',
        transactionDate: today,
        createdAt: today,
      );

      expect(viewModel.getUserShareForSplitTransaction(personalTx), isNull);
      final analyticsTxs = viewModel.transformTransactionsForAnalytics(
        [personalTx],
        startDate: DateTime(2026, 11, 28),
        endDate: DateTime(2026, 11, 28, 23, 59, 59, 999),
      );
      expect(analyticsTxs.length, 1);
      expect(analyticsTxs.first.amount, 50.0);
    });
  });

  group('SplitViewModel.calculateNetAmountForTransactions', () {
    test('uses only the user share for payer splits, includes borrower splits, and excludes settlements', () {
      final viewModel = SplitViewModel();
      const currentUserId = 'user-me';
      final day = DateTime(2026, 12, 22, 21, 8);

      final payerSplit = SplitExpenseModel(
        id: 'split-payer-1',
        payerId: currentUserId,
        borrowerId: 'friend-1',
        amount: 180.0,
        totalAmount: 360.0,
        description: 'Chicken Thali x2',
        category: 'Food',
        status: 'pending',
        expenseDate: day,
        createdAt: day,
      );

      final partnerPaidFullSplit = SplitExpenseModel(
        id: 'split-payer-full-1',
        payerId: currentUserId,
        borrowerId: 'friend-1',
        amount: 100.0,
        totalAmount: 100.0,
        description: 'Friend Cab',
        category: 'Transport',
        status: 'pending',
        expenseDate: day,
        createdAt: day,
      );

      viewModel.setMockData(
        splitExpenses: [payerSplit, partnerPaidFullSplit],
        mockUserId: currentUserId,
      );

      final txs = [
        TransactionModel(
          id: 'tx-popcorn',
          userId: currentUserId,
          amount: 30.0,
          type: 'expense',
          category: 'Food',
          description: 'Popcorn',
          paymentMethod: 'upi',
          transactionDate: day,
          createdAt: day,
        ),
        TransactionModel(
          id: 'tx-chicken',
          userId: currentUserId,
          amount: 360.0,
          type: 'expense',
          category: 'Food',
          description: 'Split: Chicken Thali x2 (Anshul Choudhari)',
          paymentMethod: 'upi',
          transactionDate: day,
          createdAt: day,
        ),
        TransactionModel(
          id: 'tx-friend-cab',
          userId: currentUserId,
          amount: 100.0,
          type: 'expense',
          category: 'Transport',
          description: 'Split: Friend Cab (Anshul Choudhari)',
          paymentMethod: 'upi',
          transactionDate: day,
          createdAt: day,
        ),
        TransactionModel(
          id: 'split_borrower_b1',
          userId: currentUserId,
          amount: 50.0,
          type: 'expense',
          category: 'Food',
          description: 'Split: Tea',
          paymentMethod: 'upi',
          transactionDate: day,
          createdAt: day,
        ),
        TransactionModel(
          id: 'tx-settlement-from',
          userId: currentUserId,
          amount: 200.0,
          type: 'income',
          category: 'Settlement',
          description: 'Settlement from Anshul Choudhari',
          paymentMethod: 'upi',
          transactionDate: day,
          createdAt: day,
        ),
        TransactionModel(
          id: 'tx-settlement-to',
          userId: currentUserId,
          amount: 75.0,
          type: 'expense',
          category: 'Settlement',
          description: 'Settlement to Anshul Choudhari',
          paymentMethod: 'upi',
          transactionDate: day,
          createdAt: day,
        ),
      ];

      // -(30 + 180 + 0 + 50) = -260 (settlements excluded)
      expect(
        viewModel.calculateNetAmountForTransactions(txs),
        closeTo(-260.0, 0.001),
      );
    });
  });
}
