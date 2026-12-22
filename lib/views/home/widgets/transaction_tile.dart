import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/split_expense.dart';
import '../../../models/transaction.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/category_icons.dart';
import '../../../utils/currency_formatter.dart';
import '../../../viewmodels/split_viewmodel.dart';

/// Polished transaction row card with category icon, clean split display,
/// payment method badge, and tabular Indian currency formatting.
class TransactionTile extends StatelessWidget {
  final TransactionModel transaction;
  final SplitExpenseModel? borrowerSplit;
  final VoidCallback onTap;
  final EdgeInsetsGeometry margin;

  const TransactionTile({
    super.key,
    required this.transaction,
    this.borrowerSplit,
    required this.onTap,
    this.margin = const EdgeInsets.symmetric(vertical: 4),
  });

  static final DateFormat _timeFormat = DateFormat.jm();

  /// Produces a clean human-readable title, stripping internal `Split: ` prefix
  /// and trailing `(Partner1, Partner2)` metadata.
  static String cleanDisplayTitle(
    TransactionModel t, {
    SplitExpenseModel? borrowerSplit,
  }) {
    final isBorrowerSplit = t.id.startsWith('split_borrower_');
    final raw = isBorrowerSplit
        ? (borrowerSplit?.description ?? t.description ?? '')
        : (t.description ?? '');
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return t.category;

    if (isBorrowerSplit || trimmed.toLowerCase().startsWith('split:')) {
      final extracted = SplitViewModel.extractSplitDescription(trimmed);
      if (extracted.isNotEmpty) return extracted;
    }
    return trimmed;
  }

  /// Extracts partner names from `Split: Desc (Alice, Bob)` when present.
  static String? extractPartnerLabel(String? rawDescription) {
    if (rawDescription == null) return null;
    final trimmed = rawDescription.trim();
    if (!trimmed.toLowerCase().startsWith('split:')) return null;
    final start = trimmed.lastIndexOf('(');
    final end = trimmed.lastIndexOf(')');
    if (start != -1 && end > start + 1) {
      final inner = trimmed.substring(start + 1, end).trim();
      return inner.isNotEmpty ? inner : null;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final t = transaction;
    final isIncome = t.type == 'income';
    final isBorrowerSplit = t.id.startsWith('split_borrower_');
    final isPayerSplit =
        !isBorrowerSplit &&
        ((t.description != null &&
                t.description!.toLowerCase().startsWith('split:')) ||
            t.paymentMethod == 'split');
    final isSplit = isBorrowerSplit || isPayerSplit;
    final isSettled = isBorrowerSplit && borrowerSplit?.status == 'settled';

    final categoryVisual = CategoryIcons.forCategory(
      isBorrowerSplit ? (borrowerSplit?.category ?? t.category) : t.category,
      isIncome: isIncome,
    );

    final Color iconBg;
    final Color iconFg;
    final IconData iconData;
    if (isBorrowerSplit) {
      if (isSettled) {
        iconBg = theme.colorScheme.outline.withValues(alpha: 0.14);
        iconFg = semantics.mutedText;
        iconData = Icons.check_circle_outline_rounded;
      } else {
        iconBg = semantics.warning.withValues(alpha: isDark ? 0.2 : 0.12);
        iconFg = semantics.warning;
        iconData = Icons.call_split_rounded;
      }
    } else if (isPayerSplit) {
      iconBg = categoryVisual.color.withValues(alpha: isDark ? 0.2 : 0.12);
      iconFg = categoryVisual.color;
      iconData = Icons.call_split_rounded;
    } else {
      iconBg = categoryVisual.color.withValues(alpha: isDark ? 0.2 : 0.12);
      iconFg = categoryVisual.color;
      iconData = categoryVisual.icon;
    }

    final title = cleanDisplayTitle(t, borrowerSplit: borrowerSplit);
    final partnerLabel = isBorrowerSplit
        ? (borrowerSplit != null
              ? (isSettled
                    ? 'Settled with ${borrowerSplit!.displayPayer}'
                    : '${borrowerSplit!.displayPayer} paid ${CurrencyFormatter.format(borrowerSplit!.totalAmount, trimZeroDecimals: true)}')
              : 'Shared expense')
        : extractPartnerLabel(t.description);

    final subtitleText = partnerLabel != null
        ? '${t.category} · $partnerLabel'
        : t.category;

    final timeLabel = _timeFormat.format(t.transactionDate.toLocal());

    return Card(
      elevation: 0,
      margin: margin,
      clipBehavior: Clip.antiAlias,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.lgBorder,
        side: BorderSide(color: semantics.cardBorder),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.lgBorder,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // Category / Split icon badge
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: AppRadii.mdBorder,
                ),
                alignment: Alignment.center,
                child: Icon(iconData, color: iconFg, size: 22),
              ),
              const SizedBox(width: 12),

              // Title & compact metadata
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        decoration: isSettled
                            ? TextDecoration.lineThrough
                            : null,
                        color: isSettled ? semantics.mutedText : null,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            subtitleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Text(
                          timeLabel,
                          style: TextStyle(
                            fontSize: 11,
                            color: semantics.mutedText,
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (!isBorrowerSplit)
                          _MicroBadge(
                            label: t.paymentMethod.toUpperCase() == 'CASH'
                                ? 'Cash'
                                : 'UPI',
                            color: t.paymentMethod.toUpperCase() == 'CASH'
                                ? semantics.cash
                                : semantics.upi,
                          ),
                        if (isSplit) ...[
                          if (!isBorrowerSplit) const SizedBox(width: 4),
                          _MicroBadge(
                            label: isSettled ? 'Settled' : 'Split',
                            color: isSettled
                                ? semantics.mutedText
                                : (isBorrowerSplit
                                      ? semantics.warning
                                      : theme.colorScheme.primary),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // Trailing Amount
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isBorrowerSplit) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isSettled
                            ? theme.colorScheme.outline.withValues(alpha: 0.14)
                            : semantics.warning.withValues(
                                alpha: isDark ? 0.2 : 0.12,
                              ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isSettled ? 'Settled' : 'You owe',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isSettled
                              ? semantics.mutedText
                              : semantics.warning,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      CurrencyFormatter.format(t.amount),
                      style: TextStyle(
                        color: isSettled
                            ? semantics.mutedText
                            : semantics.warning,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ] else ...[
                    Text(
                      CurrencyFormatter.formatSigned(
                        t.amount,
                        isIncome: isIncome,
                      ),
                      style: TextStyle(
                        color: isIncome ? semantics.income : semantics.expense,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MicroBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _MicroBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
