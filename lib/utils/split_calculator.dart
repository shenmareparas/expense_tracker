/// Pure-Dart calculator for all six shared-expense split modes.
///
/// Centralizes math previously duplicated between `AddSplitPage` and
/// `SplitOptionsSheet` so calculations are consistent and directly unit-testable.
abstract final class SplitCalculator {
  /// Returns the equal share per included member.
  static double equalShare({
    required double totalAmount,
    required int includedCount,
  }) {
    if (totalAmount <= 0) return 0.0;
    final count = includedCount > 0 ? includedCount : 1;
    return totalAmount / count;
  }

  /// Sums exact amounts for all included [memberIds].
  static double totalExactAllocated({
    required Iterable<String> includedMemberIds,
    required Map<String, double> exactAmounts,
  }) {
    double sum = 0.0;
    for (final id in includedMemberIds) {
      sum += exactAmounts[id] ?? 0.0;
    }
    return sum;
  }

  /// Sums percentage values for all included [memberIds].
  static double totalPercentageAllocated({
    required Iterable<String> includedMemberIds,
    required Map<String, double> percentages,
  }) {
    double sum = 0.0;
    for (final id in includedMemberIds) {
      sum += percentages[id] ?? 0.0;
    }
    return sum;
  }

  /// Sums integer share weights for all included [memberIds] (minimum 1).
  static int totalSharesAllocated({
    required Iterable<String> includedMemberIds,
    required Map<String, int> shares,
  }) {
    int sum = 0;
    for (final id in includedMemberIds) {
      sum += shares[id] ?? 1;
    }
    return sum > 0 ? sum : 1;
  }

  /// Returns the monetary share for one member given integer share weights.
  static double shareAmount({
    required double totalAmount,
    required int memberShares,
    required int totalShares,
  }) {
    if (totalAmount <= 0 || totalShares <= 0) return 0.0;
    return (totalAmount * memberShares) / totalShares;
  }

  /// Distributes [totalAmount] evenly across [includedIds] to the nearest
  /// paisa/cent, assigning remainder cents to the earliest members so the sum
  /// always matches [totalAmount] exactly.
  static Map<String, double> distributeExactEvenly({
    required double totalAmount,
    required List<String> includedIds,
  }) {
    if (totalAmount <= 0 || includedIds.isEmpty) return const {};
    final totalCents = (totalAmount * 100).round();
    final baseCents = totalCents ~/ includedIds.length;
    int remainder = totalCents - (baseCents * includedIds.length);

    final result = <String, double>{};
    for (final id in includedIds) {
      final cents = baseCents + (remainder > 0 ? 1 : 0);
      if (remainder > 0) remainder--;
      result[id] = cents / 100.0;
    }
    return result;
  }

  /// Distributes `100.0%` evenly across [includedIds] to the nearest `0.1%`,
  /// assigning remainder tenths to the earliest members so the sum is `100.0`.
  static Map<String, double> distributePercentagesEvenly({
    required List<String> includedIds,
  }) {
    if (includedIds.isEmpty) return const {};
    const totalTenths = 1000;
    final baseTenths = totalTenths ~/ includedIds.length;
    int remainder = totalTenths - (baseTenths * includedIds.length);

    final result = <String, double>{};
    for (final id in includedIds) {
      final tenths = baseTenths + (remainder > 0 ? 1 : 0);
      if (remainder > 0) remainder--;
      result[id] = tenths / 10.0;
    }
    return result;
  }
}
