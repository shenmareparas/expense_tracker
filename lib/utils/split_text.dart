/// Pure-Dart helpers for interpreting and formatting split/settlement descriptions.
abstract final class SplitText {
  static const String borrowerPrefix = 'split_borrower_';

  static bool isBorrowerSplitId(String id) => id.startsWith(borrowerPrefix);

  static String? extractBorrowerSplitId(String id) =>
      isBorrowerSplitId(id) ? id.substring(borrowerPrefix.length) : null;

  static bool isExplicitSplitDescription(String? description) {
    if (description == null) return false;
    return description.trim().toLowerCase().startsWith('split:');
  }

  static bool isSettlementIncomeDescription(String? description) {
    final lower = (description ?? '').trim().toLowerCase();
    return lower.startsWith('settlement from') ||
        lower.startsWith('split settlement from');
  }

  static bool isSettlementExpenseDescription(String? description) {
    final lower = (description ?? '').trim().toLowerCase();
    return lower.startsWith('settlement to') ||
        lower.startsWith('split settlement to');
  }

  /// Extracts the base description from `Split: Dinner (Alice, Bob)` -> `Dinner`.
  static String extractDescription(String txDesc) {
    var desc = txDesc.trim();
    if (desc.toLowerCase().startsWith('split:')) {
      desc = desc.substring(6).trim();
    }
    final parenIndex = desc.lastIndexOf(' (');
    if (parenIndex != -1 && desc.endsWith(')')) {
      desc = desc.substring(0, parenIndex).trim();
    }
    return desc;
  }

  /// Extracts partner names from `Split: Dinner (Alice, Bob)` -> `Alice, Bob`.
  static String? extractPartnerLabel(String? rawDescription) {
    if (!isExplicitSplitDescription(rawDescription)) return null;
    final trimmed = rawDescription!.trim();
    final start = trimmed.lastIndexOf('(');
    final end = trimmed.lastIndexOf(')');
    if (start != -1 && end > start + 1) {
      final inner = trimmed.substring(start + 1, end).trim();
      return inner.isNotEmpty ? inner : null;
    }
    return null;
  }
}
