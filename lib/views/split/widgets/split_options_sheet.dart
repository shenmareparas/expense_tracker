import 'package:material_ui/material_ui.dart';

import '../../../models/profile.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/avatar_colors.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/haptics.dart';
import '../../../widgets/summary_hero_card.dart';
import 'split_summary_card.dart' show SplitMode;

/// Flat M3 tonal, keyboard-safe bottom sheet for configuring all 6 split modes.
///
/// Tracks local inclusion and mode state synchronized with parent callbacks so
/// every toggle, amount edit, percentage edit, and share stepper updates live
/// inside the open modal route without waiting for the parent route to rebuild.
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

class _MemberEntry {
  final String id;
  final String name;
  final bool isMe;

  const _MemberEntry({
    required this.id,
    required this.name,
    required this.isMe,
  });
}

class _SplitOptionsSheetState extends State<SplitOptionsSheet> {
  late SplitMode _mode;
  late bool _includeMe;
  late Set<String> _includedIds;

  @override
  void initState() {
    super.initState();
    _mode = widget.splitMode;
    _includeMe = widget.includeMeInSplit;
    _includedIds = Set<String>.from(widget.includedPartnerIds);
  }

  List<_MemberEntry> get _members => [
    _MemberEntry(
      id: 'current_user',
      name: widget.currentUserName,
      isMe: true,
    ),
    ...widget.selectedPartners.map(
      (p) => _MemberEntry(id: p.id, name: p.displayName, isMe: false),
    ),
  ];

  bool _isIncluded(_MemberEntry m) =>
      m.isMe ? _includeMe : _includedIds.contains(m.id);

  int get _includedCount {
    int count = _includeMe ? 1 : 0;
    for (final p in widget.selectedPartners) {
      if (_includedIds.contains(p.id)) count++;
    }
    return count > 0 ? count : 1;
  }

  double get _livePerPersonShare {
    if (widget.totalAmount <= 0) return 0.0;
    if (_mode == SplitMode.youOweFull || _mode == SplitMode.partnerOwesFull) {
      return widget.totalAmount;
    }
    return widget.totalAmount / _includedCount;
  }

  int get _totalShares {
    int sum = 0;
    if (_includeMe) sum += widget.shares['current_user'] ?? 1;
    for (final p in widget.selectedPartners) {
      if (_includedIds.contains(p.id)) {
        sum += widget.shares[p.id] ?? 1;
      }
    }
    return sum > 0 ? sum : 1;
  }

  double _liveShareForId(String id) {
    final total = widget.totalAmount;
    if (total <= 0) return 0.0;
    final isMe = id == 'current_user';
    final included = isMe ? _includeMe : _includedIds.contains(id);

    return switch (_mode) {
      SplitMode.equally => included ? _livePerPersonShare : 0.0,
      SplitMode.exactAmounts => widget.exactAmounts[id] ?? 0.0,
      SplitMode.percentages => (total * (widget.percentages[id] ?? 0.0)) / 100.0,
      SplitMode.shares =>
        included ? (total * (widget.shares[id] ?? 1)) / _totalShares : 0.0,
      SplitMode.youOweFull => isMe ? total : 0.0,
      SplitMode.partnerOwesFull =>
        isMe
            ? 0.0
            : (widget.selectedPartners.isEmpty
                  ? 0.0
                  : total / widget.selectedPartners.length),
    };
  }

  double _calcExactRemaining() {
    double sum = 0;
    for (final m in _members) {
      if (_isIncluded(m)) {
        sum += widget.exactAmounts[m.id] ?? 0.0;
      }
    }
    return widget.totalAmount - sum;
  }

  double _calcPctRemaining() {
    double sum = 0;
    for (final m in _members) {
      if (_isIncluded(m)) {
        sum += widget.percentages[m.id] ?? 0.0;
      }
    }
    return 100.0 - sum;
  }

  void _selectMode(SplitMode mode) {
    if (_mode == mode) return;
    AppHaptics.selectionClick(context);
    widget.onModeChanged(mode);
    setState(() {
      _mode = mode;
      // Ensure every member has a controller & entry when entering custom modes.
      for (final m in _members) {
        if (mode == SplitMode.exactAmounts) {
          final amt = widget.exactAmounts[m.id] ?? 0.0;
          final ctrl = widget.exactAmountControllers.putIfAbsent(
            m.id,
            () => TextEditingController(
              text: amt > 0 ? amt.toStringAsFixed(2) : '',
            ),
          );
          if (ctrl.text.isEmpty && amt > 0) {
            ctrl.text = amt.toStringAsFixed(2);
          }
        } else if (mode == SplitMode.percentages) {
          final pct = widget.percentages[m.id] ?? 0.0;
          final ctrl = widget.percentageControllers.putIfAbsent(
            m.id,
            () => TextEditingController(
              text: pct > 0 ? pct.toStringAsFixed(1) : '',
            ),
          );
          if (ctrl.text.isEmpty && pct > 0) {
            ctrl.text = pct.toStringAsFixed(1);
          }
        } else if (mode == SplitMode.shares) {
          widget.shares.putIfAbsent(m.id, () => 1);
        }
      }
    });
  }

  void _toggleMember(_MemberEntry member, bool nextIncluded) {
    if (!nextIncluded && _includedCount <= 1) return;
    AppHaptics.selectionClick(context);
    if (member.isMe) {
      widget.onToggleMe(nextIncluded);
      setState(() => _includeMe = nextIncluded);
    } else {
      widget.onTogglePartner(member.id, nextIncluded);
      setState(() {
        if (nextIncluded) {
          _includedIds.add(member.id);
        } else {
          _includedIds.remove(member.id);
        }
      });
    }
  }

  void _ensureIncludedForInput(_MemberEntry member, double value) {
    if (value <= 0 || _isIncluded(member)) return;
    if (member.isMe) {
      _includeMe = true;
      widget.onToggleMe(true);
    } else {
      _includedIds.add(member.id);
      widget.onTogglePartner(member.id, true);
    }
  }

  void _fillExactEvenly() {
    if (widget.totalAmount <= 0) return;
    AppHaptics.selectionClick(context);
    final included = _members.where(_isIncluded).toList();
    if (included.isEmpty) return;

    final totalCents = (widget.totalAmount * 100).round();
    final baseCents = totalCents ~/ included.length;
    int remainder = totalCents - (baseCents * included.length);

    setState(() {
      for (final m in _members) {
        final ctrl = widget.exactAmountControllers.putIfAbsent(
          m.id,
          () => TextEditingController(),
        );
        if (!_isIncluded(m)) {
          widget.onExactAmountChanged(m.id, 0.0);
          ctrl.text = '';
          continue;
        }
        final cents = baseCents + (remainder > 0 ? 1 : 0);
        if (remainder > 0) remainder--;
        final amount = cents / 100.0;
        widget.onExactAmountChanged(m.id, amount);
        ctrl.text = amount.toStringAsFixed(2);
      }
    });
  }

  void _fillPercentagesEvenly() {
    AppHaptics.selectionClick(context);
    final included = _members.where(_isIncluded).toList();
    if (included.isEmpty) return;

    final totalTenths = 1000;
    final baseTenths = totalTenths ~/ included.length;
    int remainder = totalTenths - (baseTenths * included.length);

    setState(() {
      for (final m in _members) {
        final ctrl = widget.percentageControllers.putIfAbsent(
          m.id,
          () => TextEditingController(),
        );
        if (!_isIncluded(m)) {
          widget.onPercentageChanged(m.id, 0.0);
          ctrl.text = '';
          continue;
        }
        final tenths = baseTenths + (remainder > 0 ? 1 : 0);
        if (remainder > 0) remainder--;
        final pct = tenths / 10.0;
        widget.onPercentageChanged(m.id, pct);
        ctrl.text = pct.toStringAsFixed(1);
      }
    });
  }

  bool get _hasMultiplePartners => widget.selectedPartners.length > 1;

  String get _partnerShortLabel {
    if (_hasMultiplePartners) return 'Friends';
    if (widget.selectedPartners.isNotEmpty) {
      return widget.selectedPartners.first.displayName;
    }
    return 'Partner';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final semantics = AppSemanticColors.of(context);
    final hasAmount = widget.totalAmount > 0;
    final exactRemaining = _calcExactRemaining();
    final pctRemaining = _calcPctRemaining();

    final isExactUnbalanced =
        _mode == SplitMode.exactAmounts &&
        hasAmount &&
        exactRemaining.abs() > 0.05;
    final isPctUnbalanced =
        _mode == SplitMode.percentages && pctRemaining.abs() > 0.5;
    final showFooterWarning = isExactUnbalanced || isPctUnbalanced;

    final footerWarningText = isExactUnbalanced
        ? (exactRemaining > 0
              ? '${CurrencyFormatter.format(exactRemaining)} left to allocate'
              : '${CurrencyFormatter.format(-exactRemaining)} over the bill total')
        : (pctRemaining > 0
              ? '${pctRemaining.toStringAsFixed(1)}% left to allocate'
              : '${(-pctRemaining).toStringAsFixed(1)}% over 100%');

    final sheetBg = isDark ? const Color(0xFF0A0A0A) : theme.colorScheme.surface;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.hero),
        ),
        border: Border.all(color: semantics.cardBorder),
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
                // Drag handle + clean flat M3 header
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.28,
                      ),
                      borderRadius: AppRadii.pillBorder,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: isDark ? 0.16 : 0.10,
                          ),
                          borderRadius: AppRadii.smBorder,
                        ),
                        child: Icon(
                          Icons.call_split_rounded,
                          color: theme.colorScheme.primary,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Split Options',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${_members.length} people · ${hasAmount ? CurrencyFormatter.format(widget.totalAmount, trimZeroDecimals: true) : 'No amount set'}',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: semantics.cardBorder),

                // Scrollable body
                Flexible(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (hasAmount) ...[
                          _buildAllocationBar(context),
                          const SizedBox(height: 16),
                        ],

                        // Quick full-owe presets
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 8),
                          child: Text(
                            'QUICK PRESETS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: _presetCard(
                                title: 'You owe full',
                                subtitle: hasAmount
                                    ? 'You owe $_partnerShortLabel ${CurrencyFormatter.format(widget.totalAmount, trimZeroDecimals: true)}'
                                    : '$_partnerShortLabel paid the bill',
                                icon: Icons.arrow_upward_rounded,
                                accentColor: semantics.warning,
                                isSelected: _mode == SplitMode.youOweFull,
                                onTap: () => _selectMode(SplitMode.youOweFull),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _presetCard(
                                title: _hasMultiplePartners
                                    ? 'They owe full'
                                    : '$_partnerShortLabel owes full',
                                subtitle: hasAmount
                                    ? '${_hasMultiplePartners ? 'Friends owe' : 'Owes'} you ${CurrencyFormatter.format(widget.totalAmount, trimZeroDecimals: true)}'
                                    : 'Split 100% to ${_hasMultiplePartners ? 'friends' : _partnerShortLabel}',
                                icon: Icons.arrow_downward_rounded,
                                accentColor: semantics.income,
                                isSelected: _mode == SplitMode.partnerOwesFull,
                                onTap: () =>
                                    _selectMode(SplitMode.partnerOwesFull),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Unified 4-mode segmented control
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 8),
                          child: Text(
                            'SPLIT BY',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : theme.colorScheme.surfaceContainerHighest
                                      .withValues(alpha: 0.45),
                            borderRadius: AppRadii.mdBorder,
                            border: Border.all(color: semantics.cardBorder),
                          ),
                          child: Row(
                            children: [
                              _modeTab('=', 'Equal', SplitMode.equally),
                              _modeTab('₹', 'Exact', SplitMode.exactAmounts),
                              _modeTab('%', 'Percent', SplitMode.percentages),
                              _modeTab('1:2', 'Shares', SplitMode.shares),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Mode section header + status pill + quick helper
                        _buildModeHeader(
                          context,
                          exactRemaining: exactRemaining,
                          pctRemaining: pctRemaining,
                          hasAmount: hasAmount,
                        ),
                        const SizedBox(height: 10),

                        // Mode body
                        if (_mode == SplitMode.youOweFull ||
                            _mode == SplitMode.partnerOwesFull)
                          _buildFullOweSummaryCard(context)
                        else
                          ..._members.map((m) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: switch (_mode) {
                                SplitMode.equally => _equalCard(m),
                                SplitMode.exactAmounts => _exactCard(m),
                                SplitMode.percentages => _percentageCard(m),
                                SplitMode.shares => _sharesCard(m),
                                _ => const SizedBox.shrink(),
                              },
                            );
                          }),
                      ],
                    ),
                  ),
                ),

                // Pinned footer bar
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                  decoration: BoxDecoration(
                    color: sheetBg,
                    border: Border(top: BorderSide(color: semantics.cardBorder)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showFooterWarning) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 15,
                                color: semantics.warning,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  footerWarningText,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: semantics.warning,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      SizedBox(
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
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAllocationBar(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final segments = <({double amount, Color color})>[];

    for (final m in _members) {
      final share = _liveShareForId(m.id);
      if (share > 0.005) {
        final colors = AvatarColors.forKey(m.id, isDark: isDark);
        segments.add((amount: share, color: colors.foreground));
      }
    }

    final totalAllocated = segments.fold<double>(0.0, (s, e) => s + e.amount);
    final trackTotal = totalAllocated > widget.totalAmount
        ? totalAllocated
        : widget.totalAmount;
    if (trackTotal <= 0) return const SizedBox.shrink();

    final unallocated = (trackTotal - totalAllocated).clamp(0.0, trackTotal);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: AppRadii.pillBorder,
          child: Container(
            height: 7,
            width: double.infinity,
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : theme.colorScheme.outline.withValues(alpha: 0.12),
            child: Row(
              children: [
                for (int i = 0; i < segments.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: ((segments[i].amount / trackTotal) * 1000)
                        .round()
                        .clamp(1, 1000),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      color: segments[i].color,
                    ),
                  ),
                ],
                if (unallocated > 0.05) ...[
                  if (segments.isNotEmpty) const SizedBox(width: 2),
                  Expanded(
                    flex: ((unallocated / trackTotal) * 1000)
                        .round()
                        .clamp(1, 1000),
                    child: const SizedBox.expand(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModeHeader(
    BuildContext context, {
    required double exactRemaining,
    required double pctRemaining,
    required bool hasAmount,
  }) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    final title = switch (_mode) {
      SplitMode.equally => 'Split equally',
      SplitMode.exactAmounts => 'Exact amounts',
      SplitMode.percentages => 'By percentage',
      SplitMode.shares => 'By shares',
      SplitMode.youOweFull => 'Full amount owed by you',
      SplitMode.partnerOwesFull =>
        _hasMultiplePartners
            ? 'Full amount owed by friends'
            : 'Full amount owed by $_partnerShortLabel',
    };

    Widget? trailing;
    if (_mode == SplitMode.equally) {
      trailing = HeroStatusPill(
        label: hasAmount
            ? '${CurrencyFormatter.format(_livePerPersonShare, trimZeroDecimals: true)} / each'
            : '$_includedCount included',
        color: theme.colorScheme.primary,
      );
    } else if (_mode == SplitMode.exactAmounts) {
      final isBalanced = !hasAmount || exactRemaining.abs() <= 0.05;
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isBalanced && hasAmount) ...[
            TextButton(
              onPressed: _fillExactEvenly,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'Fill evenly',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 6),
          ],
          HeroStatusPill(
            label: isBalanced
                ? 'Balanced'
                : exactRemaining > 0
                ? '${CurrencyFormatter.format(exactRemaining, trimZeroDecimals: true)} left'
                : '${CurrencyFormatter.format(-exactRemaining, trimZeroDecimals: true)} over',
            color: isBalanced ? semantics.income : semantics.warning,
          ),
        ],
      );
    } else if (_mode == SplitMode.percentages) {
      final isBalanced = pctRemaining.abs() <= 0.5;
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isBalanced) ...[
            TextButton(
              onPressed: _fillPercentagesEvenly,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'Split 100%',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 6),
          ],
          HeroStatusPill(
            label: isBalanced
                ? '100%'
                : pctRemaining > 0
                ? '${pctRemaining.toStringAsFixed(1)}% left'
                : '${(-pctRemaining).toStringAsFixed(1)}% over',
            color: isBalanced ? semantics.income : semantics.warning,
          ),
        ],
      );
    } else if (_mode == SplitMode.shares) {
      trailing = HeroStatusPill(
        label: '$_totalShares ${_totalShares == 1 ? 'share' : 'shares'}',
        color: theme.colorScheme.primary,
      );
    }

    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ],
    );
  }

  Widget _buildFullOweSummaryCard(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isYouOwe = _mode == SplitMode.youOweFull;
    final accent = isYouOwe ? semantics.warning : semantics.income;
    final amountText = CurrencyFormatter.format(
      widget.totalAmount > 0 ? widget.totalAmount : 0,
      trimZeroDecimals: true,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: accent.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.12 : 0.08,
        ),
        borderRadius: AppRadii.lgBorder,
        border: Border.all(color: accent.withValues(alpha: 0.24)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isYouOwe
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              color: accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isYouOwe
                      ? 'You owe $_partnerShortLabel $amountText'
                      : '${_hasMultiplePartners ? 'Friends owe you' : '$_partnerShortLabel owes you'} $amountText',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: theme.colorScheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isYouOwe
                      ? '$_partnerShortLabel paid the entire bill on your behalf.'
                      : _hasMultiplePartners
                      ? 'The full bill is split evenly among your friends (your share is ₹0).'
                      : 'You paid the entire bill on $_partnerShortLabel\'s behalf.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _presetCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: isSelected
          ? accentColor.withValues(alpha: isDark ? 0.18 : 0.11)
          : (isDark
                ? Colors.white.withValues(alpha: 0.04)
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.35,
                  )),
      borderRadius: AppRadii.mdBorder,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.mdBorder,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: AppRadii.mdBorder,
            border: Border.all(
              color: isSelected
                  ? accentColor.withValues(alpha: isDark ? 0.65 : 0.55)
                  : semantics.cardBorder,
              width: isSelected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.20 : 0.13),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 15, color: accentColor),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeTab(String symbol, String label, SplitMode mode) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isSelected = _mode == mode;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _selectMode(mode),
          borderRadius: AppRadii.smBorder,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
              color: isSelected
                  ? theme.colorScheme.primary.withValues(
                      alpha: isDark ? 0.22 : 0.12,
                    )
                  : Colors.transparent,
              borderRadius: AppRadii.smBorder,
              border: Border.all(
                color: isSelected
                    ? theme.colorScheme.primary.withValues(
                        alpha: isDark ? 0.50 : 0.35,
                      )
                    : Colors.transparent,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  symbol,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _memberCardShell({
    required bool isActive,
    required Widget child,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isActive
            ? (isDark
                  ? theme.colorScheme.primary.withValues(alpha: 0.08)
                  : theme.colorScheme.primary.withValues(alpha: 0.045))
            : (isDark
                  ? Colors.white.withValues(alpha: 0.025)
                  : theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.25,
                    )),
        borderRadius: AppRadii.mdBorder,
        border: Border.all(
          color: isActive
              ? theme.colorScheme.primary.withValues(alpha: isDark ? 0.30 : 0.22)
              : semantics.cardBorder,
        ),
      ),
      child: child,
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      borderRadius: AppRadii.mdBorder,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.mdBorder,
        child: card,
      ),
    );
  }

  Widget _memberIdentity(_MemberEntry m, {required String subtitle}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = AvatarColors.forKey(m.id, isDark: isDark);
    final included = _isIncluded(m);

    return Expanded(
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: colors.background,
            child: Text(
              m.name.isNotEmpty ? m.name[0].toUpperCase() : '?',
              style: TextStyle(
                color: colors.foreground,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        m.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14.5,
                          color: included
                              ? theme.colorScheme.onSurface
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (m.isMe) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: isDark ? 0.22 : 0.12,
                          ),
                          borderRadius: AppRadii.pillBorder,
                        ),
                        child: Text(
                          'You',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: included
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _equalCard(_MemberEntry m) {
    final isIncluded = _isIncluded(m);
    final isLastRemaining = isIncluded && _includedCount <= 1;
    final share = _liveShareForId(m.id);
    final pct = widget.totalAmount > 0
        ? (share / widget.totalAmount) * 100
        : 0.0;
    final subtitle = isIncluded
        ? (widget.totalAmount > 0
              ? '${CurrencyFormatter.format(share)} · ${pct.toStringAsFixed(0)}%'
              : 'Included')
        : 'Excluded';

    return _memberCardShell(
      isActive: isIncluded,
      onTap: isLastRemaining ? null : () => _toggleMember(m, !isIncluded),
      child: Row(
        children: [
          _memberIdentity(m, subtitle: subtitle),
          const SizedBox(width: 8),
          Checkbox(
            value: isIncluded,
            onChanged: isLastRemaining
                ? null
                : (val) => _toggleMember(m, val == true),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _exactCard(_MemberEntry m) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final val = widget.exactAmounts[m.id] ?? 0.0;
    final controller = widget.exactAmountControllers.putIfAbsent(
      m.id,
      () => TextEditingController(text: val > 0 ? val.toStringAsFixed(2) : ''),
    );
    final pct = widget.totalAmount > 0 ? (val / widget.totalAmount) * 100 : 0.0;

    return _memberCardShell(
      isActive: _isIncluded(m) && val > 0,
      child: Row(
        children: [
          _memberIdentity(
            m,
            subtitle: widget.totalAmount > 0
                ? '${pct.toStringAsFixed(1)}% of total'
                : 'Enter exact amount',
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 112,
            height: 40,
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              scrollPadding: const EdgeInsets.only(bottom: 88),
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              decoration: _inputDecoration(
                theme: theme,
                isDark: isDark,
                prefixText: '₹ ',
                hintText: '0.00',
              ),
              onChanged: (raw) {
                final parsed = double.tryParse(raw.trim()) ?? 0.0;
                _ensureIncludedForInput(m, parsed);
                widget.onExactAmountChanged(m.id, parsed);
                setState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _percentageCard(_MemberEntry m) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final val = widget.percentages[m.id] ?? 0.0;
    final computed = (widget.totalAmount * val) / 100.0;
    final controller = widget.percentageControllers.putIfAbsent(
      m.id,
      () => TextEditingController(text: val > 0 ? val.toStringAsFixed(1) : ''),
    );

    return _memberCardShell(
      isActive: _isIncluded(m) && val > 0,
      child: Row(
        children: [
          _memberIdentity(
            m,
            subtitle: CurrencyFormatter.format(computed),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            height: 40,
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              scrollPadding: const EdgeInsets.only(bottom: 88),
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              decoration: _inputDecoration(
                theme: theme,
                isDark: isDark,
                suffixText: ' %',
                hintText: '0',
              ),
              onChanged: (raw) {
                final parsed = double.tryParse(raw.trim()) ?? 0.0;
                _ensureIncludedForInput(m, parsed);
                widget.onPercentageChanged(m.id, parsed);
                setState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _sharesCard(_MemberEntry m) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final count = widget.shares[m.id] ?? 1;
    final amt = _liveShareForId(m.id);
    final ratioLabel = '$count/$_totalShares · ${CurrencyFormatter.format(amt)}';

    return _memberCardShell(
      isActive: _isIncluded(m) && count > 0,
      child: Row(
        children: [
          _memberIdentity(m, subtitle: ratioLabel),
          const SizedBox(width: 10),
          Container(
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
              borderRadius: AppRadii.pillBorder,
              border: Border.all(color: semantics.cardBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove_rounded, size: 17),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  onPressed: count > 0
                      ? () {
                          AppHaptics.selectionClick(context);
                          widget.onSharesChanged(m.id, count - 1);
                          setState(() {});
                        }
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    '$count',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_rounded, size: 17),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  onPressed: () {
                    AppHaptics.selectionClick(context);
                    _ensureIncludedForInput(m, (count + 1).toDouble());
                    widget.onSharesChanged(m.id, count + 1);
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

  InputDecoration _inputDecoration({
    required ThemeData theme,
    required bool isDark,
    String? prefixText,
    String? suffixText,
    required String hintText,
  }) {
    final semantics = AppSemanticColors.of(context);
    return InputDecoration(
      prefixText: prefixText,
      prefixStyle: TextStyle(
        color: theme.colorScheme.primary,
        fontWeight: FontWeight.w700,
      ),
      suffixText: suffixText,
      suffixStyle: TextStyle(
        color: theme.colorScheme.primary,
        fontWeight: FontWeight.w700,
      ),
      hintText: hintText,
      filled: true,
      fillColor: isDark
          ? Colors.white.withValues(alpha: 0.05)
          : theme.colorScheme.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadii.smBorder,
        borderSide: BorderSide(color: semantics.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadii.smBorder,
        borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.4),
      ),
    );
  }
}
