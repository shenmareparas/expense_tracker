import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../models/split_expense.dart';
import '../../theme/app_tokens.dart';
import '../../utils/avatar_colors.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/haptics.dart';
import '../../utils/math_evaluator.dart';
import '../../viewmodels/category_viewmodel.dart';
import '../../viewmodels/split_viewmodel.dart';
import '../../viewmodels/transaction_viewmodel.dart';
import '../../widgets/category_chip_picker.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/math_operations_bar.dart';
import '../../widgets/quick_date_time_row.dart';
import 'widgets/split_options_sheet.dart';
import 'widgets/split_partner_picker_sheet.dart';
import 'widgets/split_payer_picker_sheet.dart';
import 'widgets/split_summary_card.dart';

export 'widgets/split_summary_card.dart' show SplitMode;

class AddSplitPage extends StatefulWidget {
  final ProfileModel? initialPartner;
  final SplitExpenseModel? splitExpense;
  final String? initialAmount;
  final String? initialDescription;
  final String? initialCategory;
  final String? initialPaymentMethod;
  final DateTime? initialDate;
  final TimeOfDay? initialTime;

  const AddSplitPage({
    super.key,
    this.initialPartner,
    this.splitExpense,
    this.initialAmount,
    this.initialDescription,
    this.initialCategory,
    this.initialPaymentMethod,
    this.initialDate,
    this.initialTime,
  });

  @override
  State<AddSplitPage> createState() => _AddSplitPageState();
}

class _AddSplitPageState extends State<AddSplitPage> {
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _amountFocusNode = FocusNode();

  String? _category;
  String _paymentMethod = 'upi';
  final List<ProfileModel> _selectedPartners = [];
  bool _iPaid = true;
  ProfileModel? _payerPartner;
  SplitMode _splitMode = SplitMode.equally;

  bool _includeMeInSplit = true;
  final Set<String> _includedPartnerIds = {};

  final Map<String, double> _exactAmounts = {};
  final Map<String, double> _percentages = {};
  final Map<String, int> _shares = {};
  final Map<String, TextEditingController> _exactAmountControllers = {};
  final Map<String, TextEditingController> _percentageControllers = {};

  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();
  List<String>? _initialSisterSplitIds;

  @override
  void initState() {
    super.initState();

    _amountFocusNode.addListener(() {
      if (!_amountFocusNode.hasFocus) {
        _evaluateAmount();
      }
      if (mounted) setState(() {});
    });

    if (widget.splitExpense != null) {
      final s = widget.splitExpense!;
      _amountController.text = MathEvaluator.format(s.totalAmount);
      _descriptionController.text = s.description;
      _category = s.category;
      _selectedDate = s.expenseDate.toLocal();
      _selectedTime = TimeOfDay.fromDateTime(s.expenseDate.toLocal());
    } else {
      if (widget.initialAmount != null) {
        _amountController.text = widget.initialAmount!;
      }
      if (widget.initialDescription != null) {
        _descriptionController.text = widget.initialDescription!;
      }
      if (widget.initialCategory != null) {
        _category = widget.initialCategory;
      }
      if (widget.initialPaymentMethod != null) {
        _paymentMethod = widget.initialPaymentMethod!;
      }
      if (widget.initialDate != null) {
        _selectedDate = widget.initialDate!;
      }
      if (widget.initialTime != null) {
        _selectedTime = widget.initialTime!;
      }
    }

    if (widget.initialPartner != null) {
      _selectedPartners.add(widget.initialPartner!);
      _payerPartner = widget.initialPartner;
      _includedPartnerIds.add(widget.initialPartner!.id);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final categoryVM = Provider.of<CategoryViewModel>(context, listen: false);
      if (categoryVM.categories.isEmpty) {
        categoryVM.loadCategories();
      }

      final splitVM = Provider.of<SplitViewModel>(context, listen: false);
      splitVM.loadHiddenFriends();
      if (splitVM.profiles.isEmpty) {
        await splitVM.loadProfiles();
      }

      if (widget.splitExpense != null && splitVM.splitExpenses.isEmpty) {
        await splitVM.loadSplitExpenses();
      }
      if (!mounted) return;

      final transactionVM = Provider.of<TransactionViewModel>(
        context,
        listen: false,
      );
      if (widget.splitExpense != null && transactionVM.transactions.isEmpty) {
        await transactionVM.loadTransactions();
      }
      if (!mounted) return;

      if (widget.splitExpense != null) {
        _hydrateFromExistingSplit(splitVM, transactionVM);
      }

      if (_category == null && categoryVM.expenseCategories.isNotEmpty) {
        setState(() {
          _category = categoryVM.expenseCategories.contains('Food')
              ? 'Food'
              : categoryVM.expenseCategories.first;
        });
      }
    });
  }

  void _hydrateFromExistingSplit(
    SplitViewModel splitVM,
    TransactionViewModel transactionVM,
  ) {
    final s = widget.splitExpense!;
    final matchingTx = transactionVM.findMatchingSplitTransaction(
      description: s.description,
      expenseDate: s.expenseDate,
      totalAmount: s.totalAmount,
    );
    if (matchingTx != null) {
      _paymentMethod = matchingTx.paymentMethod;
    }

    final sisterSplits = splitVM.getSisterSplits(s);
    _initialSisterSplitIds = sisterSplits.map((sp) => sp.id).toList();
    final currentUserId = splitVM.currentUserId;
    final isUserPayer = s.payerId == currentUserId;

    _iPaid = isUserPayer;
    _selectedPartners.clear();
    _includedPartnerIds.clear();

    for (final split in sisterSplits) {
      final partnerId = isUserPayer ? split.borrowerId : split.payerId;
      final partner = splitVM.resolvePartnerProfile(
        partnerId,
        fallbackName: isUserPayer ? split.borrowerName : split.payerName,
        fallbackEmail: isUserPayer ? split.borrowerEmail : split.payerEmail,
      );

      if (!_selectedPartners.any((p) => p.id == partner.id)) {
        _selectedPartners.add(partner);
      }
      _includedPartnerIds.add(partner.id);

      _exactAmounts[partnerId] = split.amount;
      _exactAmountControllers[partnerId] = TextEditingController(
        text: MathEvaluator.format(split.amount),
      );

      final pct = split.totalAmount > 0
          ? (split.amount / split.totalAmount) * 100.0
          : 0.0;
      _percentages[partnerId] = pct;
      _percentageControllers[partnerId] = TextEditingController(
        text: pct.toStringAsFixed(1),
      );

      _shares[partnerId] = 1;
    }

    if (!isUserPayer && _selectedPartners.isNotEmpty) {
      _payerPartner = _selectedPartners.first;
    } else {
      _payerPartner = null;
    }

    final totalBorrowersShare = sisterSplits.fold<double>(
      0.0,
      (sum, sp) => sum + sp.amount,
    );
    final userRetainedShare = s.totalAmount - totalBorrowersShare;

    if (userRetainedShare > 0.01) {
      _includeMeInSplit = true;
      _exactAmounts['current_user'] = userRetainedShare;
      _exactAmountControllers['current_user'] = TextEditingController(
        text: MathEvaluator.format(userRetainedShare),
      );
      final userPct = s.totalAmount > 0
          ? (userRetainedShare / s.totalAmount) * 100.0
          : 0.0;
      _percentages['current_user'] = userPct;
      _percentageControllers['current_user'] = TextEditingController(
        text: userPct.toStringAsFixed(1),
      );
      _shares['current_user'] = 1;
    } else {
      _includeMeInSplit = false;
    }

    if (sisterSplits.length == 1 && (s.amount - s.totalAmount).abs() < 0.05) {
      _splitMode = isUserPayer
          ? SplitMode.partnerOwesFull
          : SplitMode.youOweFull;
    } else {
      final totalMembers =
          _includedPartnerIds.length + (_includeMeInSplit ? 1 : 0);
      final equalShare = totalMembers > 0 ? (s.totalAmount / totalMembers) : 0.0;
      final allEqual = sisterSplits.every(
        (sp) => (sp.amount - equalShare).abs() < 0.05,
      );
      _splitMode = allEqual ? SplitMode.equally : SplitMode.exactAmounts;
    }

    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _amountFocusNode.dispose();
    _amountController.dispose();
    _descriptionController.dispose();
    for (final c in _exactAmountControllers.values) {
      c.dispose();
    }
    for (final c in _percentageControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _evaluateAmount() {
    final text = _amountController.text.trim();
    if (text.isEmpty) return;
    final result = MathEvaluator.evaluate(text);
    if (result != null && result > 0) {
      final formatted = MathEvaluator.format(result);
      if (_amountController.text != formatted) {
        _amountController.text = formatted;
        _amountController.selection = TextSelection.fromPosition(
          TextPosition(offset: formatted.length),
        );
        if (mounted) setState(() {});
      }
    }
  }

  void _onDateChanged(DateTime picked) {
    final now = DateTime.now();
    setState(() {
      _selectedDate = picked;
      if (DateUtils.isSameDay(_selectedDate, now)) {
        final chosen = DateTime(
          _selectedDate.year,
          _selectedDate.month,
          _selectedDate.day,
          _selectedTime.hour,
          _selectedTime.minute,
        );
        if (chosen.isAfter(now)) {
          _selectedTime = TimeOfDay.fromDateTime(now);
        }
      }
    });
  }

  double get _totalAmount =>
      MathEvaluator.evaluate(_amountController.text) ??
      double.tryParse(_amountController.text) ??
      0.0;

  int get _includedMembersCount {
    int count = _includeMeInSplit ? 1 : 0;
    count += _selectedPartners
        .where((p) => _includedPartnerIds.contains(p.id))
        .length;
    return count > 0 ? count : 1;
  }

  double get _perPersonShare {
    if (_totalAmount <= 0) return 0.0;
    if (_splitMode == SplitMode.youOweFull ||
        _splitMode == SplitMode.partnerOwesFull) {
      return _totalAmount;
    }
    return _totalAmount / _includedMembersCount;
  }

  double get _totalExactAmountsAllocated {
    double sum = 0;
    if (_includeMeInSplit) sum += _exactAmounts['current_user'] ?? 0.0;
    for (final p in _selectedPartners) {
      if (_includedPartnerIds.contains(p.id)) {
        sum += _exactAmounts[p.id] ?? 0.0;
      }
    }
    return sum;
  }

  double get _exactAmountsRemaining =>
      _totalAmount - _totalExactAmountsAllocated;

  double get _totalPercentagesAllocated {
    double sum = 0;
    if (_includeMeInSplit) sum += _percentages['current_user'] ?? 0.0;
    for (final p in _selectedPartners) {
      if (_includedPartnerIds.contains(p.id)) {
        sum += _percentages[p.id] ?? 0.0;
      }
    }
    return sum;
  }

  double get _percentagesRemaining => 100.0 - _totalPercentagesAllocated;

  int get _totalSharesAllocated {
    int sum = 0;
    if (_includeMeInSplit) sum += _shares['current_user'] ?? 1;
    for (final p in _selectedPartners) {
      if (_includedPartnerIds.contains(p.id)) {
        sum += _shares[p.id] ?? 1;
      }
    }
    return sum > 0 ? sum : 1;
  }

  double _getShareAmountForId(String id) {
    if (_totalAmount <= 0) return 0.0;
    return (_totalAmount * (_shares[id] ?? 1)) / _totalSharesAllocated;
  }

  double _getComputedShareForMember(String id) {
    switch (_splitMode) {
      case SplitMode.equally:
        final isIncluded = id == 'current_user'
            ? _includeMeInSplit
            : _includedPartnerIds.contains(id);
        return isIncluded ? _perPersonShare : 0.0;
      case SplitMode.exactAmounts:
        return _exactAmounts[id] ?? 0.0;
      case SplitMode.percentages:
        return (_totalAmount * (_percentages[id] ?? 0.0)) / 100.0;
      case SplitMode.shares:
        return _getShareAmountForId(id);
      case SplitMode.youOweFull:
      case SplitMode.partnerOwesFull:
        return _perPersonShare;
    }
  }

  void _initializeCustomSplitState() {
    final count = _includedMembersCount;
    final defaultEqualAmount = count > 0 ? _totalAmount / count : 0.0;
    final defaultEqualPct = count > 0 ? 100.0 / count : 0.0;
    final allMemberIds = [
      'current_user',
      ..._selectedPartners.map((p) => p.id),
    ];

    final exactEmpty = _exactAmounts.isEmpty;
    final pctEmpty = _percentages.isEmpty;
    for (final id in allMemberIds) {
      if (exactEmpty) {
        _exactAmounts[id] = defaultEqualAmount;
      } else {
        _exactAmounts.putIfAbsent(id, () => 0.0);
      }
      final amt = _exactAmounts[id] ?? 0.0;
      _exactAmountControllers.putIfAbsent(
        id,
        () => TextEditingController(
          text: amt > 0 ? amt.toStringAsFixed(2) : '',
        ),
      );

      if (pctEmpty) {
        _percentages[id] = defaultEqualPct;
      } else {
        _percentages.putIfAbsent(id, () => 0.0);
      }
      final pct = _percentages[id] ?? 0.0;
      _percentageControllers.putIfAbsent(
        id,
        () => TextEditingController(
          text: pct > 0 ? pct.toStringAsFixed(1) : '',
        ),
      );

      _shares.putIfAbsent(id, () => 1);
    }
  }

  String get _payerDisplayName =>
      _iPaid ? 'you' : (_payerPartner?.displayName ?? 'partner');

  String get _splitModeSummary {
    final firstPartner = _selectedPartners.isNotEmpty
        ? _selectedPartners.first.displayName
        : 'partner';
    return switch (_splitMode) {
      SplitMode.equally => 'equally',
      SplitMode.youOweFull => 'you owe $firstPartner full',
      SplitMode.partnerOwesFull => '$firstPartner owes you full',
      SplitMode.exactAmounts => 'by exact amounts',
      SplitMode.percentages => 'by %',
      SplitMode.shares => 'by shares',
    };
  }

  String get _splitCalculationSubtext {
    if (_totalAmount <= 0) return 'Enter amount to see split';
    final firstPartner = _selectedPartners.isNotEmpty
        ? _selectedPartners.first.displayName
        : 'partner';
    return switch (_splitMode) {
      SplitMode.youOweFull =>
        'Full bill owed to $firstPartner (${CurrencyFormatter.format(_totalAmount)})',
      SplitMode.partnerOwesFull =>
        'Full bill owed by $firstPartner (${CurrencyFormatter.format(_totalAmount)})',
      SplitMode.exactAmounts =>
        '${CurrencyFormatter.format(_totalExactAmountsAllocated)} of ${CurrencyFormatter.format(_totalAmount)} allocated',
      SplitMode.percentages =>
        '${_totalPercentagesAllocated.toStringAsFixed(1)}% of 100% allocated',
      SplitMode.shares =>
        '$_totalSharesAllocated ${_totalSharesAllocated == 1 ? 'share' : 'shares'} total',
      SplitMode.equally =>
        '${CurrencyFormatter.format(_perPersonShare)} / person',
    };
  }

  bool get _isFormValid {
    if (_totalAmount <= 0) return false;
    if (_descriptionController.text.trim().isEmpty) return false;
    if (_category == null || _category!.trim().isEmpty) return false;
    if (_selectedPartners.isEmpty) return false;
    if (!_iPaid && _payerPartner == null) return false;
    if (_splitMode == SplitMode.exactAmounts &&
        _exactAmountsRemaining.abs() > 0.05) {
      return false;
    }
    if (_splitMode == SplitMode.percentages &&
        _percentagesRemaining.abs() > 0.5) {
      return false;
    }
    return true;
  }

  Widget _buildAvatar({
    required BuildContext context,
    required String name,
    double radius = 14,
    bool isCurrentUser = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = AvatarColors.forKey(
      isCurrentUser ? 'current_user_me' : name,
      isDark: isDark,
    );
    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.background,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: TextStyle(
          color: colors.foreground,
          fontSize: radius * 0.9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  void _showAddPartnerSheet(SplitViewModel splitVM) {
    AppHaptics.selectionClick(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SplitPartnerPickerSheet(
        splitVM: splitVM,
        selectedPartners: _selectedPartners,
        onTogglePartner: (partner) {
          setState(() {
            final exists = _selectedPartners.any((p) => p.id == partner.id);
            if (exists) {
              _selectedPartners.removeWhere((p) => p.id == partner.id);
              _includedPartnerIds.remove(partner.id);
              if (_payerPartner?.id == partner.id) {
                _payerPartner = _selectedPartners.isNotEmpty
                    ? _selectedPartners.first
                    : null;
              }
            } else {
              _selectedPartners.add(partner);
              _includedPartnerIds.add(partner.id);
              if (!_iPaid && _payerPartner == null) {
                _payerPartner = partner;
              }
            }
          });
        },
        onAddNewPerson: (onAdded) =>
            _showAddNewPersonDialog(splitVM, onAdded: onAdded),
      ),
    );
  }

  void _showAddNewPersonDialog(
    SplitViewModel splitVM, {
    VoidCallback? onAdded,
  }) {
    final nameController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: AppRadii.heroBorder),
          icon: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.person_add_rounded,
              color: theme.colorScheme.primary,
              size: 28,
            ),
          ),
          title: Text(
            'Add Person',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Enter the name of the person you want to split expenses with.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: nameController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Person Name',
                    hintText: 'e.g. Rohan Verma',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                    filled: true,
                    fillColor: theme.colorScheme.onSurface.withValues(
                      alpha: 0.05,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: AppRadii.mdBorder,
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter a name';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (formKey.currentState?.validate() ?? false) {
                  AppHaptics.mediumImpact(context);
                  final name = nameController.text.trim();
                  final newProfile = await splitVM.addCustomProfile(name: name);
                  if (mounted) {
                    setState(() {
                      if (!_selectedPartners.any(
                        (p) => p.id == newProfile.id,
                      )) {
                        _selectedPartners.add(newProfile);
                      }
                      _includedPartnerIds.add(newProfile.id);
                      if (!_iPaid && _payerPartner == null) {
                        _payerPartner = newProfile;
                      }
                    });
                    onAdded?.call();
                  }
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
                  }
                }
              },
              child: const Text('Add & Select'),
            ),
          ],
        );
      },
    );
  }

  void _showChoosePayerSheet() {
    AppHaptics.selectionClick(context);
    final currentUserName = context
        .read<SplitViewModel>()
        .currentUserDisplayName;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => SplitPayerPickerSheet(
        selectedPartners: _selectedPartners,
        currentUserName: currentUserName,
        iPaid: _iPaid,
        payerPartner: _payerPartner,
        avatarBuilder: _buildAvatar,
        onSelectPayer: (iPaid, payerPartner) {
          setState(() {
            _iPaid = iPaid;
            _payerPartner = payerPartner;
          });
        },
      ),
    );
  }

  void _showChooseSplitOptionsSheet() {
    AppHaptics.selectionClick(context);
    final currentUserName = context
        .read<SplitViewModel>()
        .currentUserDisplayName;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => SplitOptionsSheet(
        selectedPartners: _selectedPartners,
        currentUserName: currentUserName,
        totalAmount: _totalAmount,
        splitMode: _splitMode,
        includeMeInSplit: _includeMeInSplit,
        includedPartnerIds: _includedPartnerIds,
        includedMembersCount: _includedMembersCount,
        perPersonShare: _perPersonShare,
        exactAmounts: _exactAmounts,
        percentages: _percentages,
        shares: _shares,
        exactAmountControllers: _exactAmountControllers,
        percentageControllers: _percentageControllers,
        exactAmountsRemaining: _exactAmountsRemaining,
        percentagesRemaining: _percentagesRemaining,
        getShareAmountForId: _getShareAmountForId,
        onModeChanged: (mode) {
          setState(() {
            _splitMode = mode;
            if (mode == SplitMode.youOweFull) {
              _iPaid = false;
              if (_selectedPartners.isNotEmpty) {
                _payerPartner = _selectedPartners.first;
              }
            } else if (mode == SplitMode.partnerOwesFull) {
              _iPaid = true;
            } else if (mode == SplitMode.exactAmounts ||
                mode == SplitMode.percentages ||
                mode == SplitMode.shares) {
              _initializeCustomSplitState();
            }
          });
        },
        onToggleMe: (includeMe) {
          setState(() {
            if (includeMe || _includedMembersCount > 1) {
              _includeMeInSplit = includeMe;
            }
          });
        },
        onTogglePartner: (partnerId, included) {
          setState(() {
            if (included) {
              _includedPartnerIds.add(partnerId);
            } else if (_includedMembersCount > 1) {
              _includedPartnerIds.remove(partnerId);
            }
          });
        },
        onExactAmountChanged: (id, amount) {
          setState(() => _exactAmounts[id] = amount);
        },
        onPercentageChanged: (id, pct) {
          setState(() => _percentages[id] = pct);
        },
        onSharesChanged: (id, newShares) {
          setState(() => _shares[id] = newShares);
        },
      ),
    );
  }

  Future<void> _saveEntry() async {
    _evaluateAmount();
    if (!_isFormValid) return;

    AppHaptics.mediumImpact(context);
    final splitVM = Provider.of<SplitViewModel>(context, listen: false);
    final transactionVM = Provider.of<TransactionViewModel>(
      context,
      listen: false,
    );

    try {
      final amount = _totalAmount;
      final description = _descriptionController.text.trim().isEmpty
          ? 'Split Expense'
          : _descriptionController.text.trim();

      final entryDateTime = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

      if (entryDateTime.isAfter(DateTime.now())) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot add an entry in the future.')),
        );
        return;
      }

      final currentUserId = splitVM.currentUserId;
      final List<String> borrowerIds;
      final String? explicitPayerId;

      if (_splitMode == SplitMode.youOweFull) {
        explicitPayerId = _payerPartner?.id;
        borrowerIds = currentUserId != null ? [currentUserId] : [];
      } else if (_splitMode == SplitMode.partnerOwesFull) {
        explicitPayerId = currentUserId;
        borrowerIds = _selectedPartners.map((p) => p.id).toList();
      } else if (_iPaid) {
        explicitPayerId = currentUserId;
        borrowerIds = _selectedPartners
            .where((p) => _includedPartnerIds.contains(p.id))
            .map((p) => p.id)
            .toList();
      } else {
        explicitPayerId = _payerPartner?.id;
        final list = <String>[];
        if (_includeMeInSplit && currentUserId != null) {
          list.add(currentUserId);
        }
        for (final p in _selectedPartners) {
          if (p.id != explicitPayerId && _includedPartnerIds.contains(p.id)) {
            list.add(p.id);
          }
        }
        borrowerIds = list;
      }

      final isEditing = widget.splitExpense != null;
      final splitsList = <Map<String, dynamic>>[];
      if (_splitMode == SplitMode.exactAmounts ||
          _splitMode == SplitMode.percentages ||
          _splitMode == SplitMode.shares) {
        for (final bId in borrowerIds) {
          final share = _getComputedShareForMember(bId);
          if (share > 0) {
            splitsList.add({'borrower_id': bId, 'amount': share});
          }
        }
      } else {
        for (final bId in borrowerIds) {
          splitsList.add({'borrower_id': bId, 'amount': _perPersonShare});
        }
      }

      final bool splitSuccess;
      if (isEditing) {
        final oldIds =
            _initialSisterSplitIds ??
            splitVM
                .getSisterSplits(widget.splitExpense!)
                .map((s) => s.id)
                .toList();

        splitSuccess = await splitVM.updateSplitExpenseGroup(
          oldSplitIds: oldIds,
          borrowerSplits: splitsList,
          totalAmount: amount,
          description: description,
          category: _category ?? 'General',
          expenseDate: entryDateTime,
          isPayer: _iPaid,
          payerId: explicitPayerId,
        );
      } else {
        splitSuccess = await splitVM.addCustomMultipleSplitExpenses(
          borrowerSplits: splitsList,
          totalAmount: amount,
          description: description,
          category: _category ?? 'General',
          expenseDate: entryDateTime,
          isPayer: _iPaid,
          payerId: explicitPayerId,
        );
      }

      if (!splitSuccess) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                splitVM.errorMessage ?? 'Failed to save split expense.',
              ),
            ),
          );
        }
        return;
      }

      final partnerNames = _selectedPartners
          .map((p) => p.displayName)
          .join(', ');
      final txDescription = 'Split: $description ($partnerNames)';

      if (isEditing) {
        final origSplit = widget.splitExpense!;
        final existingTx = transactionVM.findMatchingSplitTransaction(
          description: origSplit.description,
          expenseDate: origSplit.expenseDate,
          totalAmount: origSplit.totalAmount,
        );

        if (_iPaid && _totalAmount > 0) {
          if (existingTx != null) {
            await transactionVM.updateTransaction(
              id: existingTx.id,
              amount: _totalAmount,
              type: 'expense',
              category: _category ?? 'General',
              description: txDescription,
              paymentMethod: _paymentMethod,
              transactionDate: entryDateTime,
            );
          } else {
            await transactionVM.addTransaction(
              amount: _totalAmount,
              type: 'expense',
              category: _category ?? 'General',
              description: txDescription,
              paymentMethod: _paymentMethod,
              transactionDate: entryDateTime,
            );
          }
        } else if (existingTx != null) {
          await transactionVM.deleteTransaction(existingTx.id);
        }
      } else if (_iPaid && _totalAmount > 0) {
        await transactionVM.addTransaction(
          amount: _totalAmount,
          type: 'expense',
          category: _category ?? 'General',
          description: txDescription,
          paymentMethod: _paymentMethod,
          transactionDate: entryDateTime,
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to save entry: $e')));
      }
    }
  }

  Future<void> _confirmDelete() async {
    final splitVM = context.read<SplitViewModel>();
    final transactionVM = context.read<TransactionViewModel>();
    final nav = Navigator.of(context);

    final confirm = await showAppConfirmDialog(
      context: context,
      title: 'Delete Split Expense',
      message:
          'Are you sure you want to delete this split expense? This will also remove the corresponding personal transaction.',
      icon: Icons.delete_forever_rounded,
      confirmLabel: 'Delete',
      isDestructive: true,
    );

    if (confirm && mounted) {
      final oldIds =
          _initialSisterSplitIds ??
          splitVM
              .getSisterSplits(widget.splitExpense!)
              .map((s) => s.id)
              .toList();
      for (final splitId in oldIds) {
        await splitVM.deleteSplitExpense(
          splitId,
          transactionVM: transactionVM,
        );
      }
      if (mounted) nav.pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isEditing = widget.splitExpense != null;
    final accentColor = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? 'Edit Split Expense' : 'Split Expense',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (isEditing)
            IconButton(
              icon: Icon(
                Icons.delete_outline_rounded,
                color: semantics.expense,
              ),
              tooltip: 'Delete split expense',
              onPressed: _confirmDelete,
            ),
        ],
      ),
      body: Consumer2<CategoryViewModel, SplitViewModel>(
        builder: (context, categoryVM, splitVM, child) {
          final isSaving = splitVM.isSaving;
          final categories = categoryVM.expenseCategories;
          final impact = computeSplitImpactSummary(
            totalAmount: _totalAmount,
            iPaid: _iPaid,
            includeMeInSplit: _includeMeInSplit,
            currentUserName: splitVM.currentUserDisplayName,
            selectedPartners: _selectedPartners,
            payerPartner: _payerPartner,
            shareForMember: _getComputedShareForMember,
            mode: _splitMode,
          );

          return Column(
            children: [
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    // 1. Participants Bar ("With you and:")
                    _buildParticipantsBar(context, splitVM),
                    const SizedBox(height: 16),

                    // 2. Hero always-visible ₹ Amount Card
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(
                          alpha: isDark ? 0.10 : 0.05,
                        ),
                        borderRadius: AppRadii.xlBorder,
                        border: Border.all(
                          color: _amountFocusNode.hasFocus
                              ? accentColor.withValues(alpha: 0.45)
                              : accentColor.withValues(alpha: 0.16),
                          width: _amountFocusNode.hasFocus ? 1.6 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '₹',
                                style: TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w700,
                                  color: accentColor.withValues(alpha: 0.85),
                                ),
                              ),
                              const SizedBox(width: 6),
                              IntrinsicWidth(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: 90,
                                    maxWidth: 260,
                                  ),
                                  child: TextField(
                                    controller: _amountController,
                                    focusNode: _amountFocusNode,
                                    textInputAction: TextInputAction.done,
                                    textAlign: TextAlign.center,
                                    onSubmitted: (_) => _evaluateAmount(),
                                    onTapOutside: (_) {
                                      _evaluateAmount();
                                      FocusScope.of(context).unfocus();
                                    },
                                    onChanged: (_) => setState(() {}),
                                    style: TextStyle(
                                      fontSize: 42,
                                      fontWeight: FontWeight.w800,
                                      color: accentColor,
                                      letterSpacing: -0.8,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                    decoration: InputDecoration(
                                      hintText: '0',
                                      hintStyle: TextStyle(
                                        fontSize: 42,
                                        fontWeight: FontWeight.w700,
                                        color: accentColor.withValues(
                                          alpha: 0.28,
                                        ),
                                      ),
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp(r'[0-9+\-*/÷×−().\s]'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            child: _amountFocusNode.hasFocus
                                ? MathOperationsBar(
                                    controller: _amountController,
                                    focusNode: _amountFocusNode,
                                    onOperationApplied: () {
                                      if (mounted) setState(() {});
                                    },
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 3. Interactive Split Sentence + Net Impact Summary
                    SplitSummaryCard(
                      payerDisplayName: _payerDisplayName,
                      splitModeSummary: _splitModeSummary,
                      calculationSubtext: _splitCalculationSubtext,
                      netImpactLabel: impact?.label,
                      netImpactPositive: impact?.positive,
                      onChoosePayer: _showChoosePayerSheet,
                      onChooseSplitOptions: _showChooseSplitOptionsSheet,
                    ),
                    const SizedBox(height: 20),

                    // 4. Description
                    _buildSectionLabel('DESCRIPTION'),
                    TextField(
                      controller: _descriptionController,
                      onChanged: (_) => setState(() {}),
                      maxLength: 200,
                      maxLengthEnforcement: MaxLengthEnforcement.enforced,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'What was this bill for?',
                        prefixIcon: Icon(
                          Icons.notes_rounded,
                          color: accentColor,
                        ),
                        counterText: '',
                        filled: true,
                        fillColor: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.4),
                        border: OutlineInputBorder(
                          borderRadius: AppRadii.mdBorder,
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: AppRadii.mdBorder,
                          borderSide: BorderSide(
                            color: accentColor.withValues(alpha: 0.5),
                            width: 1.6,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // 5. Category chip picker
                    _buildSectionLabel('CATEGORY'),
                    CategoryChipPicker(
                      categories: categories,
                      selectedCategory: _category,
                      onSelected: (cat) => setState(() => _category = cat),
                    ),
                    const SizedBox(height: 20),

                    // 6. Payment Method
                    _buildSectionLabel('PAYMENT METHOD'),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'upi',
                          label: Text('UPI'),
                          icon: Icon(Icons.qr_code_2_rounded, size: 18),
                        ),
                        ButtonSegment(
                          value: 'cash',
                          label: Text('Cash'),
                          icon: Icon(Icons.payments_outlined, size: 18),
                        ),
                      ],
                      selected: {_paymentMethod},
                      onSelectionChanged: (Set<String> newSelection) {
                        AppHaptics.selectionClick(context);
                        setState(() => _paymentMethod = newSelection.first);
                      },
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor:
                            (_paymentMethod == 'cash'
                                    ? semantics.cash
                                    : semantics.upi)
                                .withValues(alpha: isDark ? 0.22 : 0.14),
                        selectedForegroundColor: _paymentMethod == 'cash'
                            ? semantics.cash
                            : semantics.upi,
                        side: BorderSide(color: semantics.cardBorder),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // 7. Quick Date & Time row
                    _buildSectionLabel('DATE & TIME'),
                    QuickDateTimeRow(
                      selectedDate: _selectedDate,
                      selectedTime: _selectedTime,
                      onDateChanged: _onDateChanged,
                      onTimeChanged: (t) => setState(() => _selectedTime = t),
                    ),
                  ],
                ),
              ),

              // Sticky Bottom Save Bar
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  border: Border(top: BorderSide(color: semantics.cardBorder)),
                ),
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton.icon(
                      onPressed: (_isFormValid && !isSaving) ? _saveEntry : null,
                      style: FilledButton.styleFrom(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadii.lgBorder,
                        ),
                      ),
                      icon: isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              isEditing
                                  ? Icons.check_rounded
                                  : Icons.call_split_rounded,
                              size: 20,
                            ),
                      label: Text(
                        isSaving
                            ? (isEditing ? 'Updating...' : 'Saving...')
                            : (isEditing
                                  ? 'Update Split Expense'
                                  : 'Save Split Expense'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildParticipantsBar(BuildContext context, SplitViewModel splitVM) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: AppRadii.lgBorder,
        border: Border.all(color: semantics.cardBorder),
      ),
      child: Row(
        children: [
          RichText(
            text: TextSpan(
              style: TextStyle(
                fontSize: 14,
                color: theme.colorScheme.onSurface,
              ),
              children: const [
                TextSpan(text: 'With '),
                TextSpan(
                  text: 'you',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                TextSpan(text: ' & '),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  ..._selectedPartners.map((partner) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(4, 3, 6, 3),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.5),
                          borderRadius: AppRadii.pillBorder,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildAvatar(
                              context: context,
                              name: partner.displayName,
                              radius: 10,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              partner.displayName,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () {
                                AppHaptics.selectionClick(context);
                                setState(() {
                                  _selectedPartners.remove(partner);
                                  _includedPartnerIds.remove(partner.id);
                                  if (_payerPartner == partner) {
                                    _payerPartner = _selectedPartners.isNotEmpty
                                        ? _selectedPartners.first
                                        : null;
                                  }
                                });
                              },
                              child: Icon(
                                Icons.close_rounded,
                                size: 14,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  InkWell(
                    onTap: () => _showAddPartnerSheet(splitVM),
                    borderRadius: AppRadii.pillBorder,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.12,
                        ),
                        borderRadius: AppRadii.pillBorder,
                        border: Border.all(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.3,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            size: 15,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            _selectedPartners.isEmpty ? 'Add friend' : 'Add',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
