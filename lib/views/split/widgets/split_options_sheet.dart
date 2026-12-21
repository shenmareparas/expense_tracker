import 'package:material_ui/material_ui.dart';

import '../../../models/profile.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/avatar_colors.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/haptics.dart';
import 'split_summary_card.dart' show SplitMode;

/// Keyboard-safe bottom sheet for configuring all 6 split modes.
class SplitOptionsSheet extends StatefulWidget {
  final List<ProfileModel> selectedPartners;
  final String currentUserName;
  final double totalAmount;
  final SplitMode splitMode;
  final bool includeMeInSplit;
  final Set<String> includedPartnerIds;
  final int includedMembersCount;
  final double perPersonShare;
  final Map<String, double> exactAmounts;
  final Map<String, double> percentages;
  final Map<String, int> shares;
  final Map<String, TextEditingController> exactAmountControllers;
  final Map<String, TextEditingController> percentageControllers;
  final double exactAmountsRemaining;
  final double percentagesRemaining;
  final double Function(String id) getShareAmountForId;
  final void Function(SplitMode mode) onModeChanged;
  final void Function(bool includeMe) onToggleMe;
  final void Function(String partnerId, bool included) onTogglePartner;
  final void Function(String id, double amount) onExactAmountChanged;
  final void Function(String id, double pct) onPercentageChanged;
  final void Function(String id, int newShares) onSharesChanged;

  const SplitOptionsSheet({
    super.key,
    required this.selectedPartners,
    required this.currentUserName,
    required this.totalAmount,
    required this.splitMode,
    required this.includeMeInSplit,
    required this.includedPartnerIds,
    required this.includedMembersCount,
    required this.perPersonShare,
    required this.exactAmounts,
    required this.percentages,
    required this.shares,
    required this.exactAmountControllers,
    required this.percentageControllers,
    required this.exactAmountsRemaining,
    required this.percentagesRemaining,
    required this.getShareAmountForId,
    required this.onModeChanged,
    required this.onToggleMe,
    required this.onTogglePartner,
    required this.onExactAmountChanged,
    required this.onPercentageChanged,
    required this.onSharesChanged,
  });

  @override
  State<SplitOptionsSheet> createState() => _SplitOptionsSheetState();
}

class _SplitOptionsSheetState extends State<SplitOptionsSheet> {
  // Live getters reading updated parent state via callbacks + setState.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final semantics = AppSemanticColors.of(context);
    final partnerName = widget.selectedPartners.isNotEmpty
        ? widget.selectedPartners.first.displayName
        : 'partner';
    final amountFormatted = CurrencyFormatter.format(
      widget.totalAmount > 0 ? widget.totalAmount : 0,
    );

    final exactRemaining = _calcExactRemaining();
    final pctRemaining = _calcPctRemaining();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0A0A0A) : theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.hero),
        ),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(
            alpha: isDark ? 0.15 : 0.08,
          ),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Pinned header
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer.withValues(
                      alpha: isDark ? 0.3 : 0.6,
                    ),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(AppRadii.hero),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.call_split_rounded,
                            color: theme.colorScheme.primary,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Choose Split Options',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: theme.colorScheme.onSurface,
                        ),
                        onPressed: () => Navigator.pop(context),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),

                // Scrollable middle
                Flexible(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 16),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _presetButton(
                                label: 'Split the expense',
                                isSelected: _mode == SplitMode.equally,
                                onTap: () => _selectMode(SplitMode.equally),
                              ),
                              const SizedBox(height: 8),
                              _presetButton(
                                label: 'You owe $partnerName $amountFormatted',
                                isSelected: _mode == SplitMode.youOweFull,
                                onTap: () => _selectMode(SplitMode.youOweFull),
                              ),
                              const SizedBox(height: 8),
                              _presetButton(
                                label: '$partnerName owes you $amountFormatted',
                                isSelected: _mode == SplitMode.partnerOwesFull,
                                onTap: () =>
                                    _selectMode(SplitMode.partnerOwesFull),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Divider(
                          height: 1,
                          color: theme.colorScheme.outline.withValues(
                            alpha: 0.1,
                          ),
                        ),

                        // Split mode tabs
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : theme.colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.5),
                              borderRadius: AppRadii.mdBorder,
                            ),
                            child: Row(
                              children: [
                                _modeTab('=', SplitMode.equally),
                                _modeTab('1.23', SplitMode.exactAmounts),
                                _modeTab('%', SplitMode.percentages),
                                _modeTab('1:2', SplitMode.shares),
                              ],
                            ),
                          ),
                        ),

                        // Section title + remaining pill
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                switch (_mode) {
                                  SplitMode.equally => 'Split equally',
                                  SplitMode.exactAmounts => 'Exact amounts',
                                  SplitMode.percentages => 'By percentages',
                                  SplitMode.shares => 'By shares',
                                  _ => 'Split expense',
                                },
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (_mode == SplitMode.exactAmounts)
                                _statusPill(
                                  text: exactRemaining.abs() <= 0.05
                                      ? 'Balanced'
                                      : exactRemaining > 0
                                      ? '${CurrencyFormatter.format(exactRemaining)} left'
                                      : '${CurrencyFormatter.format(-exactRemaining)} over',
                                  color: exactRemaining.abs() <= 0.05
                                      ? semantics.income
                                      : semantics.warning,
                                )
                              else if (_mode == SplitMode.percentages)
                                _statusPill(
                                  text: pctRemaining.abs() <= 0.5
                                      ? '100% allocated'
                                      : pctRemaining > 0
                                      ? '${pctRemaining.toStringAsFixed(1)}% left'
                                      : '${(-pctRemaining).toStringAsFixed(1)}% over',
                                  color: pctRemaining.abs() <= 0.5
                                      ? semantics.income
                                      : semantics.warning,
                                ),
                            ],
                          ),
                        ),

                        if (_mode == SplitMode.equally) ...[
                          ...widget.selectedPartners.map(
                            (p) => _equalRow(
                              id: p.id,
                              name: p.displayName,
                              isMe: false,
                            ),
                          ),
                          _equalRow(
                            id: 'current_user',
                            name: '${widget.currentUserName} (You)',
                            isMe: true,
                          ),
                        ] else if (_mode == SplitMode.exactAmounts) ...[
                          ...widget.selectedPartners.map(
                            (p) => _exactRow(
                              id: p.id,
                              name: p.displayName,
                              isMe: false,
                            ),
                          ),
                          _exactRow(
                            id: 'current_user',
                            name: '${widget.currentUserName} (You)',
                            isMe: true,
                          ),
                        ] else if (_mode == SplitMode.percentages) ...[
                          ...widget.selectedPartners.map(
                            (p) => _percentageRow(
                              id: p.id,
                              name: p.displayName,
                              isMe: false,
                            ),
                          ),
                          _percentageRow(
                            id: 'current_user',
                            name: '${widget.currentUserName} (You)',
                            isMe: true,
                          ),
                        ] else if (_mode == SplitMode.shares) ...[
                          ...widget.selectedPartners.map(
                            (p) => _sharesRow(
                              id: p.id,
                              name: p.displayName,
                              isMe: false,
                            ),
                          ),
                          _sharesRow(
                            id: 'current_user',
                            name: '${widget.currentUserName} (You)',
                            isMe: true,
                          ),
                        ],
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),

                // Pinned Done bar
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0A0A0A)
                        : theme.colorScheme.surface,
                    border: Border(
                      top: BorderSide(
                        color: theme.colorScheme.outline.withValues(
                          alpha: isDark ? 0.15 : 0.08,
                        ),
                      ),
                    ),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: () {
                        AppHaptics.lightImpact(context);
                        Navigator.pop(context);
                      },
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadii.mdBorder,
                        ),
                      ),
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  SplitMode _modeOverride = SplitMode.equally;
  bool _initialized = false;

  SplitMode get _mode => _initialized ? _modeOverride : widget.splitMode;

  @override
  void initState() {
    super.initState();
    _modeOverride = widget.splitMode;
    _initialized = true;
  }

  void _selectMode(SplitMode mode) {
    AppHaptics.selectionClick(context);
    widget.onModeChanged(mode);
    setState(() => _modeOverride = mode);
  }

  double _calcExactRemaining() {
    double sum = 0;
    if (widget.includeMeInSplit) {
      sum += widget.exactAmounts['current_user'] ?? 0;
    }
    for (final p in widget.selectedPartners) {
      if (widget.includedPartnerIds.contains(p.id)) {
        sum += widget.exactAmounts[p.id] ?? 0;
      }
    }
    return widget.totalAmount - sum;
  }

  double _calcPctRemaining() {
    double sum = 0;
    if (widget.includeMeInSplit) {
      sum += widget.percentages['current_user'] ?? 0;
    }
    for (final p in widget.selectedPartners) {
      if (widget.includedPartnerIds.contains(p.id)) {
        sum += widget.percentages[p.id] ?? 0;
      }
    }
    return 100.0 - sum;
  }

  Widget _avatar(String id, String name) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = AvatarColors.forKey(id, isDark: isDark);
    return CircleAvatar(
      radius: 18,
      backgroundColor: colors.background,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: TextStyle(
          color: colors.foreground,
          fontWeight: FontWeight.bold,
          fontSize: 15,
        ),
      ),
    );
  }

  Widget _statusPill({required String text, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: AppRadii.pillBorder,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _presetButton({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: isSelected
          ? theme.colorScheme.primary
          : (isDark
                ? Colors.white.withValues(alpha: 0.06)
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  )),
      borderRadius: AppRadii.mdBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.mdBorder,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: isSelected
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurface,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeTab(String label, SplitMode mode) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isSelected = _mode == mode;
    return Expanded(
      child: InkWell(
        onTap: () => _selectMode(mode),
        borderRadius: AppRadii.smBorder,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? const Color(0xFF1E1E24) : Colors.white)
                : Colors.transparent,
            borderRadius: AppRadii.smBorder,
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _equalRow({
    required String id,
    required String name,
    required bool isMe,
  }) {
    final isIncluded = isMe
        ? widget.includeMeInSplit
        : widget.includedPartnerIds.contains(id);
    final share = isIncluded ? widget.perPersonShare : 0.0;
    return CheckboxListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      value: isIncluded,
      onChanged: (val) {
        AppHaptics.selectionClick(context);
        if (isMe) {
          widget.onToggleMe(val == true);
        } else {
          widget.onTogglePartner(id, val == true);
        }
        setState(() {});
      },
      secondary: _avatar(id, name),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        CurrencyFormatter.format(share),
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: isIncluded
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _exactRow({
    required String id,
    required String name,
    required bool isMe,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final val = widget.exactAmounts[id] ?? 0.0;
    final controller = widget.exactAmountControllers.putIfAbsent(
      id,
      () => TextEditingController(text: val > 0 ? val.toStringAsFixed(2) : ''),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Row(
        children: [
          _avatar(id, name),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: 112,
            height: 42,
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              scrollPadding: const EdgeInsets.only(bottom: 80),
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              decoration: InputDecoration(
                prefixText: '₹ ',
                prefixStyle: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
                hintText: '0.00',
                filled: true,
                fillColor: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.4,
                      ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: AppRadii.smBorder,
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (raw) {
                widget.onExactAmountChanged(id, double.tryParse(raw) ?? 0.0);
                setState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _percentageRow({
    required String id,
    required String name,
    required bool isMe,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final val = widget.percentages[id] ?? 0.0;
    final computed = (widget.totalAmount * val) / 100.0;
    final controller = widget.percentageControllers.putIfAbsent(
      id,
      () => TextEditingController(text: val > 0 ? val.toStringAsFixed(1) : ''),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Row(
        children: [
          _avatar(id, name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  CurrencyFormatter.format(computed),
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 92,
            height: 42,
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              scrollPadding: const EdgeInsets.only(bottom: 80),
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              decoration: InputDecoration(
                suffixText: ' %',
                suffixStyle: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
                hintText: '0',
                filled: true,
                fillColor: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.4,
                      ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: AppRadii.smBorder,
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (raw) {
                widget.onPercentageChanged(id, double.tryParse(raw) ?? 0.0);
                setState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _sharesRow({
    required String id,
    required String name,
    required bool isMe,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final count = widget.shares[id] ?? 1;
    final amt = widget.getShareAmountForId(id);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Row(
        children: [
          _avatar(id, name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  CurrencyFormatter.format(amt),
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.4,
                    ),
              borderRadius: AppRadii.smBorder,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove_rounded, size: 18),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  onPressed: () {
                    if (count > 0) {
                      AppHaptics.selectionClick(context);
                      widget.onSharesChanged(id, count - 1);
                      setState(() {});
                    }
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    '$count',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  onPressed: () {
                    AppHaptics.selectionClick(context);
                    widget.onSharesChanged(id, count + 1);
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
