import 'package:expense_tracker/utils/split_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SplitCalculator', () {
    test('equalShare handles zero amounts and guards zero count', () {
      expect(SplitCalculator.equalShare(totalAmount: 0, includedCount: 3), 0.0);
      expect(
        SplitCalculator.equalShare(totalAmount: 300, includedCount: 0),
        300.0,
      );
      expect(
        SplitCalculator.equalShare(totalAmount: 300, includedCount: 3),
        100.0,
      );
    });

    test('distributeExactEvenly preserves total with remainder cents', () {
      final result = SplitCalculator.distributeExactEvenly(
        totalAmount: 100.0,
        includedIds: ['a', 'b', 'c'],
      );
      expect(result['a'], 33.34);
      expect(result['b'], 33.33);
      expect(result['c'], 33.33);
      final sum = result.values.fold<double>(0.0, (s, v) => s + v);
      expect(sum, closeTo(100.0, 0.0001));
    });

    test('distributePercentagesEvenly sums to exactly 100.0', () {
      final result = SplitCalculator.distributePercentagesEvenly(
        includedIds: ['a', 'b', 'c'],
      );
      expect(result['a'], 33.4);
      expect(result['b'], 33.3);
      expect(result['c'], 33.3);
      final sum = result.values.fold<double>(0.0, (s, v) => s + v);
      expect(sum, closeTo(100.0, 0.0001));
    });

    test('shareAmount calculates proportional share weights', () {
      final totalShares = SplitCalculator.totalSharesAllocated(
        includedMemberIds: ['a', 'b'],
        shares: {'a': 1, 'b': 3},
      );
      expect(totalShares, 4);
      expect(
        SplitCalculator.shareAmount(
          totalAmount: 400,
          memberShares: 3,
          totalShares: totalShares,
        ),
        300.0,
      );
    });
  });
}
