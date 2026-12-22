import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/models/split_expense.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/utils/avatar_colors.dart';
import 'package:expense_tracker/utils/category_icons.dart';
import 'package:expense_tracker/utils/currency_formatter.dart';
import 'package:expense_tracker/views/home/widgets/transaction_tile.dart';

void main() {
  group('CurrencyFormatter', () {
    test('formats Indian numbering with decimals and signs', () {
      expect(CurrencyFormatter.format(0), '₹0.00');
      expect(CurrencyFormatter.format(250), '₹250.00');
      expect(CurrencyFormatter.format(2742.5), '₹2,742.50');
      expect(CurrencyFormatter.format(125000), '₹1,25,000.00');
      expect(
        CurrencyFormatter.format(125000, trimZeroDecimals: true),
        '₹1,25,000',
      );
      expect(
        CurrencyFormatter.format(250.5, trimZeroDecimals: true),
        '₹250.50',
      );
      expect(CurrencyFormatter.format(500, showSign: true), '+₹500.00');
      expect(CurrencyFormatter.format(-500), '-₹500.00');
      expect(CurrencyFormatter.formatSigned(120, isIncome: false), '-₹120.00');
      expect(CurrencyFormatter.formatSigned(120, isIncome: true), '+₹120.00');
    });

    test('formats compact Indian values cleanly', () {
      expect(CurrencyFormatter.formatCompact(0, includeSymbol: false), '0');
      expect(CurrencyFormatter.formatCompact(450, includeSymbol: false), '450');
      expect(CurrencyFormatter.formatCompact(1000, includeSymbol: false), '1k');
      expect(
        CurrencyFormatter.formatCompact(1500, includeSymbol: false),
        '1.5k',
      );
      expect(
        CurrencyFormatter.formatCompact(125000, includeSymbol: false),
        '1.3L',
      );
      expect(CurrencyFormatter.formatCompact(20000000), '₹2Cr');
    });

    test(
      'computes nice chart axis intervals without duplicate compact labels',
      () {
        final interval = CurrencyFormatter.computeNiceInterval(
          1000,
          targetTicks: 4,
        );
        expect(interval, 250);

        final labels = <String>{};
        for (double v = interval; v <= 1000; v += interval) {
          labels.add(CurrencyFormatter.formatCompact(v, includeSymbol: false));
        }
        // Every tick label should be unique
        expect(labels.length, 4);

        final largeInterval = CurrencyFormatter.computeNiceInterval(
          2742,
          targetTicks: 4,
        );
        expect(largeInterval, 1000);
      },
    );
  });

  group('CategoryIcons', () {
    test('maps common categories and falls back cleanly', () {
      final food = CategoryIcons.forCategory('Food & Dining');
      final salary = CategoryIcons.forCategory(
        'Monthly Salary',
        isIncome: true,
      );
      final unknown = CategoryIcons.forCategory('Mystery Bucket');

      expect(food.icon, isNotNull);
      expect(salary.icon, isNotNull);
      expect(unknown.icon, isNotNull);
      expect(food.color, isNot(equals(salary.color)));
    });
  });

  group('AvatarColors', () {
    test('returns deterministic high-contrast color pairs', () {
      final a1 = AvatarColors.forKey('user-abc', isDark: false);
      final a2 = AvatarColors.forKey('user-abc', isDark: false);
      expect(a1.background, a2.background);
      expect(a1.foreground, a2.foreground);

      final d1 = AvatarColors.forKey('user-abc', isDark: true);
      expect(d1.background, isNotNull);
      expect(d1.foreground, isNotNull);
    });
  });

  group('TransactionTile display helpers', () {
    final now = DateTime(2026, 12, 21, 12, 0);

    test('cleans raw Split prefix and partner suffix from title', () {
      final tx = TransactionModel(
        id: 'tx-1',
        userId: 'u1',
        amount: 50,
        type: 'expense',
        category: 'Food',
        description: 'Split: Coffee (Adheesh, Anshul Choudhari)',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );
      expect(TransactionTile.cleanDisplayTitle(tx), 'Coffee');
      expect(
        TransactionTile.extractPartnerLabel(tx.description),
        'Adheesh, Anshul Choudhari',
      );
    });

    test('cleans borrower split title with SplitExpenseModel description', () {
      final tx = TransactionModel(
        id: 'split_borrower_s1',
        userId: 'u1',
        amount: 250,
        type: 'expense',
        category: 'Food',
        description: 'Split: Dinner',
        paymentMethod: 'upi',
        transactionDate: now,
        createdAt: now,
      );
      final split = SplitExpenseModel(
        id: 's1',
        payerId: 'u2',
        borrowerId: 'u1',
        amount: 250,
        totalAmount: 500,
        description: 'Dinner',
        category: 'Food',
        expenseDate: now,
        createdAt: now,
      );
      expect(
        TransactionTile.cleanDisplayTitle(tx, borrowerSplit: split),
        'Dinner',
      );
    });
  });
}
