import '../settings/activity_page.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/transaction.dart';
import '../../theme/app_tokens.dart';
import '../../utils/haptics.dart';
import '../../utils/math_evaluator.dart';
import '../../viewmodels/category_viewmodel.dart';
import '../../viewmodels/split_viewmodel.dart';
import '../../viewmodels/transaction_viewmodel.dart';
import '../../widgets/category_chip_picker.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/form_primitives.dart';
import '../../widgets/quick_date_time_row.dart';
import '../split/add_split_page.dart';

class AddTransactionPage extends StatefulWidget {
  final TransactionModel? transaction;

  const AddTransactionPage({super.key, this.transaction});

  @override
  State<AddTransactionPage> createState() => _AddTransactionPageState();
}

class _AddTransactionPageState extends State<AddTransactionPage> {
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _amountFocusNode = FocusNode();

  String _type = 'expense';
  String _paymentMethod = 'upi';
  String? _category;
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();

  @override
  void initState() {
    super.initState();

    _amountFocusNode.addListener(() {
      if (!_amountFocusNode.hasFocus) {
        _evaluateAmount();
      }
    });

    if (widget.transaction != null) {
      _amountController.text = MathEvaluator.format(widget.transaction!.amount);
      _descriptionController.text = widget.transaction!.description ?? '';
      _type = widget.transaction!.type;
      _paymentMethod = widget.transaction!.paymentMethod;
      _category = widget.transaction!.category;
      _selectedDate = widget.transaction!.transactionDate.toLocal();
      _selectedTime = TimeOfDay.fromDateTime(
        widget.transaction!.transactionDate.toLocal(),
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final categoryViewModel = Provider.of<CategoryViewModel>(
        context,
        listen: false,
      );
      if (categoryViewModel.categories.isEmpty) {
        categoryViewModel.loadCategories();
      }

      if (widget.transaction == null && _category == null) {
        final categories = _type == 'income'
            ? categoryViewModel.incomeCategories
            : categoryViewModel.expenseCategories;
        if (categories.isNotEmpty) {
          setState(() {
            _category = categories.first;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _amountFocusNode.dispose();
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _onDateChanged(DateTime picked) {
    final now = DateTime.now();
    setState(() {
      _selectedDate = picked;
      if (DateUtils.isSameDay(_selectedDate, now)) {
        final chosenDateTime = DateTime(
          _selectedDate.year,
          _selectedDate.month,
          _selectedDate.day,
          _selectedTime.hour,
          _selectedTime.minute,
        );
        if (chosenDateTime.isAfter(now)) {
          _selectedTime = TimeOfDay.fromDateTime(now);
        }
      }
    });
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

  Future<void> _openSplitHandoff() async {
    _evaluateAmount();
    AppHaptics.selectionClick(context);
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddSplitPage(
          initialAmount: _amountController.text.trim().isEmpty
              ? null
              : _amountController.text.trim(),
          initialDescription: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
          initialCategory: _category,
          initialPaymentMethod: _paymentMethod,
          initialDate: _selectedDate,
          initialTime: _selectedTime,
        ),
      ),
    );
    if (result == true && mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _saveTransaction() async {
    _evaluateAmount();

    if (_amountController.text.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please enter an amount')));
      return;
    }

    final amount = double.tryParse(_amountController.text);
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid positive amount')),
      );
      return;
    }

    if (_descriptionController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a description')),
      );
      return;
    }

    if (_category == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please select a category')));
      return;
    }

    AppHaptics.mediumImpact(context);
    final viewModel = Provider.of<TransactionViewModel>(context, listen: false);

    try {
      final transactionDateTime = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

      if (transactionDateTime.isAfter(DateTime.now())) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cannot add a transaction in the future.'),
          ),
        );
        return;
      }

      final success = widget.transaction == null
          ? await viewModel.addTransaction(
              amount: amount,
              type: _type,
              category: _category!,
              description: _descriptionController.text.trim(),
              paymentMethod: _paymentMethod,
              transactionDate: transactionDateTime,
            )
          : await viewModel.updateTransaction(
              id: widget.transaction!.id,
              amount: amount,
              type: _type,
              category: _category!,
              description: _descriptionController.text.trim().isEmpty
                  ? null
                  : _descriptionController.text.trim(),
              paymentMethod: _paymentMethod,
              transactionDate: transactionDateTime,
            );

      if (success &&
          widget.transaction != null &&
          widget.transaction!.isPayerSplit &&
          mounted) {
        final splitVM = context.read<SplitViewModel>();
        final updatedTx = widget.transaction!.copyWith(
          amount: amount,
          type: _type,
          category: _category!,
          description: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
          paymentMethod: _paymentMethod,
          transactionDate: transactionDateTime,
        );
        await splitVM.updateSplitsForTransaction(
          updatedTx,
          previousTransaction: widget.transaction,
        );
      }

      if (success && mounted) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to save transaction. Please try again.'),
          ),
        );
      }
    }
  }

  Future<void> _confirmDelete() async {
    final viewModel = context.read<TransactionViewModel>();
    final splitVM = context.read<SplitViewModel>();
    final nav = Navigator.of(context);
    final isSplit =
        widget.transaction!.description != null &&
        widget.transaction!.description!.toLowerCase().startsWith('split:');

    final confirm = await showAppConfirmDialog(
      context: context,
      title: 'Delete Transaction',
      message: isSplit
          ? 'Are you sure you want to delete this transaction? This will also remove the corresponding split expense.'
          : 'Are you sure you want to delete this transaction? This action cannot be undone.',
      icon: Icons.delete_forever_rounded,
      confirmLabel: 'Delete',
      isDestructive: true,
    );

    if (confirm && mounted) {
      await viewModel.deleteTransaction(
        widget.transaction!.id,
        splitVM: splitVM,
      );
      if (mounted) {
        nav.pop(true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isEditing = widget.transaction != null;
    final isExpense = _type == 'expense';
    final accentColor = isExpense ? semantics.expense : semantics.income;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? 'Edit Transaction' : 'Add Transaction',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (isEditing)
            HistoryButton(kind: 'transaction', id: widget.transaction!.id),
          if (isEditing)
            IconButton(
              icon: Icon(
                Icons.delete_outline_rounded,
                color: semantics.expense,
              ),
              tooltip: 'Delete transaction',
              onPressed: _confirmDelete,
            ),
        ],
      ),
      body: Consumer<CategoryViewModel>(
        builder: (context, categoryViewModel, child) {
          final categories = isExpense
              ? categoryViewModel.expenseCategories
              : categoryViewModel.incomeCategories;

          return Selector<
            TransactionViewModel,
            ({bool isSaving, bool isLoading})
          >(
            selector: (_, vm) =>
                (isSaving: vm.isSaving, isLoading: vm.isLoading),
            builder: (context, state, _) {
              if (state.isLoading && !state.isSaving) {
                return const Center(child: LoadingIndicator());
              }

              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      children: [
                        // Compact Type Switcher
                        Center(
                          child: SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                value: 'expense',
                                label: Text('Expense'),
                                icon: Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 18,
                                ),
                              ),
                              ButtonSegment(
                                value: 'income',
                                label: Text('Income'),
                                icon: Icon(
                                  Icons.arrow_downward_rounded,
                                  size: 18,
                                ),
                              ),
                            ],
                            selected: {_type},
                            onSelectionChanged: (Set<String> newSelection) {
                              AppHaptics.selectionClick(context);
                              setState(() {
                                _type = newSelection.first;
                                final newCategories = _type == 'income'
                                    ? categoryViewModel.incomeCategories
                                    : categoryViewModel.expenseCategories;
                                _category = newCategories.isNotEmpty
                                    ? newCategories.first
                                    : null;
                              });
                            },
                            style: SegmentedButton.styleFrom(
                              selectedBackgroundColor: accentColor.withValues(
                                alpha: isDark ? 0.22 : 0.14,
                              ),
                              selectedForegroundColor: accentColor,
                              side: BorderSide(color: semantics.cardBorder),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Hero always-visible ₹ Amount Input
                        HeroAmountInputCard(
                          controller: _amountController,
                          focusNode: _amountFocusNode,
                          accentColor: accentColor,
                          onEvaluate: _evaluateAmount,
                        ),
                        const SizedBox(height: 22),

                        // Description
                        const FormSectionLabel('DESCRIPTION'),
                        TextField(
                          controller: _descriptionController,
                          maxLength: 200,
                          maxLengthEnforcement: MaxLengthEnforcement.enforced,
                          textInputAction: TextInputAction.done,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            hintText: 'What was this for?',
                            prefixIcon: Icon(
                              Icons.notes_rounded,
                              color: theme.colorScheme.primary,
                            ),
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 22),

                        // Category chip picker
                        const FormSectionLabel('CATEGORY'),
                        CategoryChipPicker(
                          categories: categories,
                          selectedCategory: _category,
                          isIncome: !isExpense,
                          onSelected: (cat) => setState(() => _category = cat),
                        ),
                        const SizedBox(height: 22),

                        // Payment Method
                        const FormSectionLabel('PAYMENT METHOD'),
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
                        const SizedBox(height: 22),

                        // Quick Date & Time row
                        const FormSectionLabel('DATE & TIME'),
                        QuickDateTimeRow(
                          selectedDate: _selectedDate,
                          selectedTime: _selectedTime,
                          onDateChanged: _onDateChanged,
                          onTimeChanged: (t) =>
                              setState(() => _selectedTime = t),
                        ),

                        // Split handoff card (only for new expenses)
                        if (!isEditing && isExpense) ...[
                          const SizedBox(height: 22),
                          Card(
                            elevation: 0,
                            clipBehavior: Clip.antiAlias,
                            color: theme.colorScheme.primary.withValues(
                              alpha: isDark ? 0.10 : 0.06,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadii.lgBorder,
                              side: BorderSide(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.2,
                                ),
                              ),
                            ),
                            child: ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: AppRadii.lgBorder,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              leading: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: AppRadii.smBorder,
                                ),
                                child: Icon(
                                  Icons.call_split_rounded,
                                  color: theme.colorScheme.primary,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                'Split with friends?',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              subtitle: const Text(
                                'Continue to Split with these details filled in',
                                style: TextStyle(fontSize: 12),
                              ),
                              trailing: Icon(
                                Icons.arrow_forward_rounded,
                                color: theme.colorScheme.primary,
                                size: 20,
                              ),
                              onTap: _openSplitHandoff,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Sticky Bottom Save Bar
                  StickySubmitBar(
                    onPressed: _saveTransaction,
                    isSaving: state.isSaving,
                    backgroundColor: accentColor,
                    foregroundColor: Colors.white,
                    icon: isEditing
                        ? Icons.check_rounded
                        : Icons.add_task_rounded,
                    label: state.isSaving
                        ? (isEditing ? 'Updating...' : 'Saving...')
                        : (isEditing
                              ? 'Update Transaction'
                              : (isExpense ? 'Save Expense' : 'Save Income')),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
