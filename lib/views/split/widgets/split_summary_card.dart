import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/profile.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/currency_formatter.dart';

enum SplitMode {
  equally,
  youOweFull,
  partnerOwesFull,
  exactAmounts,
  percentages,
  shares,
}

/// Interactive sentence selector card showing who paid, split mode, and live
/// per-person / net impact summary.
class SplitSummaryCard extends StatelessWidget {
  final String payerDisplayName;
  final String splitModeSummary;
  final String calculationSubtext;
  final String? netImpactLabel;
  final bool? netImpactPositive;
  final VoidCallback onChoosePayer;
  final VoidCallback onChooseSplitOptions;

  const SplitSummaryCard({
    super.key,
    required this.payerDisplayName,
    required this.splitModeSummary,
    required this.calculationSubtext,
    this.netImpactLabel,
    this.netImpactPositive,
    required this.onChoosePayer,
    required this.onChooseSplitOptions,
  });

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.xlBorder,
        side: BorderSide(color: semantics.cardBorder),
      ),
      color: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Column(
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 10,
              children: [
                Text(
                  'Paid by',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                _InlinePill(text: payerDisplayName, onTap: onChoosePayer),
                Text(
                  'and split',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                _InlinePill(
                  text: splitModeSummary,
                  onTap: onChooseSplitOptions,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(
                  alpha: isDark ? 0.16 : 0.08,
                ),
                borderRadius: AppRadii.pillBorder,
                border: Border.all(
                  color: theme.colorScheme.primary.withValues(alpha: 0.22),
                ),
              ),
              child: Text(
                calculationSubtext,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (netImpactLabel != null) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    netImpactPositive == true
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 14,
                    color: netImpactPositive == true
                        ? semantics.income
                        : semantics.warning,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      netImpactLabel!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: netImpactPositive == true
                            ? semantics.income
                            : semantics.warning,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InlinePill extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _InlinePill({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.2 : 0.1),
      borderRadius: AppRadii.pillBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.pillBorder,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: AppRadii.pillBorder,
            border: Border.all(
              color: theme.colorScheme.primary.withValues(
                alpha: isDark ? 0.55 : 0.4,
              ),
              width: 1.4,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: theme.colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Helper to build a live net impact summary line for `SplitSummaryCard`.
({String label, bool positive})? computeSplitImpactSummary({
  required double totalAmount,
  required bool iPaid,
  required bool includeMeInSplit,
  required String currentUserName,
  required List<ProfileModel> selectedPartners,
  required ProfileModel? payerPartner,
  required double Function(String id) shareForMember,
  required SplitMode mode,
}) {
  if (totalAmount <= 0 || selectedPartners.isEmpty) return null;

  if (mode == SplitMode.youOweFull) {
    final name =
        payerPartner?.displayName ?? selectedPartners.first.displayName;
    return (
      label: 'You owe $name ${CurrencyFormatter.format(totalAmount)}',
      positive: false,
    );
  }
  if (mode == SplitMode.partnerOwesFull) {
    return (
      label: 'Friends owe you ${CurrencyFormatter.format(totalAmount)}',
      positive: true,
    );
  }

  final myShare = includeMeInSplit ? shareForMember('current_user') : 0.0;
  if (iPaid) {
    final othersOwe = (totalAmount - myShare).clamp(0.0, totalAmount);
    if (othersOwe <= 0.01) return null;
    return (
      label:
          'Your share ${CurrencyFormatter.format(myShare, trimZeroDecimals: true)} · Friends owe you ${CurrencyFormatter.format(othersOwe, trimZeroDecimals: true)}',
      positive: true,
    );
  }
  final payerName =
      payerPartner?.displayName ?? selectedPartners.first.displayName;
  if (myShare <= 0.01) return null;
  return (
    label: 'You owe $payerName ${CurrencyFormatter.format(myShare)}',
    positive: false,
  );
}
