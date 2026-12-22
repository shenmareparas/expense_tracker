import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../models/transaction.dart';
import '../services/auth_service.dart';
import '../services/database_service.dart';
import '../services/pdf_export_service.dart';
import '../utils/exceptions.dart';
import 'split_viewmodel.dart';

/// Outcome returned by [TransactionViewModel.exportTransactionsPdf].
class PdfExportOutcome {
  final bool isEmpty;
  final String? viewErrorMessage;
  final String? savedPath;

  const PdfExportOutcome({
    this.isEmpty = false,
    this.viewErrorMessage,
    this.savedPath,
  });
}

/// ViewModel for transaction state management.
///
/// Supports server-side filtering and pagination. Computed aggregates
/// are cached and only recalculated when the underlying transaction
/// list changes.
class TransactionViewModel extends ChangeNotifier {
  final DatabaseService _databaseService;
  final AuthService _authService;
  final PdfExportService _pdfExportService;

  TransactionViewModel({
    DatabaseService? databaseService,
    AuthService? authService,
    PdfExportService? pdfExportService,
  }) : _databaseService = databaseService ?? DatabaseService.instance,
       _authService = authService ?? AuthService.instance,
       _pdfExportService = pdfExportService ?? PdfExportService.instance;

  int _stateVersion = 0;

  /// Monotonic counter incremented on every [notifyListeners] call so
  /// downstream memoization caches reliably detect in-place mutations.
  int get stateVersion => _stateVersion;

  @override
  void notifyListeners() {
    _stateVersion++;
    super.notifyListeners();
  }

  /// Clears all in-memory state on sign-out to prevent cross-user leakage.
  void reset() {
    _transactions = [];
    _filteredTransactions = [];
    _analyticsTransactions = [];
    _hasAnalyticsSnapshot = false;
    _isLoadingAnalytics = false;
    _analyticsRequestId++;
    _searchQuery = '';
    _filterType = null;
    _filterCategories = [];
    _filterPaymentMethod = null;
    _filterStartDate = null;
    _filterEndDate = null;
    _analyticsStartDate = null;
    _analyticsEndDate = null;
    _isLoading = false;
    _isSaving = false;
    _errorMessage = null;
    notifyListeners();
  }

  List<TransactionModel> _transactions = [];
  List<TransactionModel> get transactions => _transactions;

  /// Returns the active date-scoped analytics snapshot when loaded, falling
  /// back to [_transactions] only before the first snapshot resolves.
  List<TransactionModel> get analyticsTransactions =>
      _hasAnalyticsSnapshot ? _analyticsTransactions : _transactions;

  /// Returns transactions filtered by local search query.
  /// Server-side filters (type, category, date) are already applied.
  List<TransactionModel> _filteredTransactions = [];
  List<TransactionModel> get filteredTransactions => _filteredTransactions;

  List<TransactionModel> _analyticsTransactions = [];
  bool _hasAnalyticsSnapshot = false;
  bool get hasAnalyticsSnapshot => _hasAnalyticsSnapshot;
  bool _isLoadingAnalytics = false;
  bool get isLoadingAnalytics => _isLoadingAnalytics;
  int _analyticsRequestId = 0;

  // ── Filter & Search State ─────────────────────────────────────────────

  String _searchQuery = '';
  String get searchQuery => _searchQuery;

  String? _filterType;
  String? get filterType => _filterType;

  List<String> _filterCategories = [];
  List<String> get filterCategories => _filterCategories;

  String? _filterPaymentMethod;
  String? get filterPaymentMethod => _filterPaymentMethod;

  DateTime? _filterStartDate;
  DateTime? get filterStartDate => _filterStartDate;

  DateTime? _filterEndDate;
  DateTime? get filterEndDate => _filterEndDate;

  DateTime? _analyticsStartDate;
  DateTime? get analyticsStartDate => _analyticsStartDate;

  DateTime? _analyticsEndDate;
  DateTime? get analyticsEndDate => _analyticsEndDate;

  void setFilters({
    String? type,
    List<String>? categories,
    String? paymentMethod,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    _filterType = type;
    _filterCategories = categories ?? [];
    _filterPaymentMethod = paymentMethod;
    _filterStartDate = startDate != null
        ? DateTime(startDate.year, startDate.month, startDate.day)
        : null;
    _filterEndDate = endDate != null
        ? DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59, 999)
        : null;
    _hasAnalyticsSnapshot = false;
    _analyticsTransactions = [];
    _analyticsStartDate = null;
    _analyticsEndDate = null;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    _recomputeFiltered();
    notifyListeners();
  }

  void clearFilters() {
    _filterType = null;
    _filterCategories = [];
    _filterPaymentMethod = null;
    _filterStartDate = null;
    _filterEndDate = null;
    _searchQuery = '';
    _hasAnalyticsSnapshot = false;
    _analyticsTransactions = [];
    _analyticsStartDate = null;
    _analyticsEndDate = null;
    notifyListeners();
  }

  /// Recomputes the locally search-filtered transaction list.
  void _recomputeFiltered() {
    _filteredTransactions = _applySearch(_transactions);
  }

  List<TransactionModel> _applySearch(List<TransactionModel> input) {
    if (_searchQuery.isEmpty) return input;

    final query = _searchQuery.toLowerCase();
    return input.where((t) {
      final matchesDescription =
          t.description?.toLowerCase().contains(query) ?? false;
      final matchesCategory = t.category.toLowerCase().contains(query);
      final matchesAmount = t.amount.toString().contains(query);
      return matchesDescription || matchesCategory || matchesAmount;
    }).toList();
  }

  // ── Loading / Error State ─────────────────────────────────────────────

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isSaving = false;
  bool get isSaving => _isSaving;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  // ── Data Operations ───────────────────────────────────────────────────

  Future<void> loadTransactions({bool forceRefresh = false}) async {
    _isLoading = true;
    _errorMessage = null;
    _hasAnalyticsSnapshot = false;
    _analyticsTransactions = [];
    notifyListeners();
    try {
      final result = await _databaseService.getTransactions(
        forceRefresh: forceRefresh,
        limit: null,
        offset: null,
        type: _filterType,
        categories: _filterCategories,
        paymentMethod: _filterPaymentMethod,
        startDate: _filterStartDate,
        endDate: _filterEndDate,
      );
      _transactions = List.from(result);
      _recomputeFiltered();
    } catch (e) {
      _errorMessage = _mapError(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> addTransaction({
    required double amount,
    required String type,
    required String category,
    String? description,
    String paymentMethod = 'upi',
    required DateTime transactionDate,
  }) async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final newTransaction = await _databaseService.addTransaction(
        amount: amount,
        type: type,
        category: category,
        description: description,
        paymentMethod: paymentMethod,
        transactionDate: transactionDate,
      );

      // Optimistic insert: add the returned model to the list and re-sort.
      // This prevents the heavy full-refresh network call.
      insertCreatedTransaction(newTransaction);
      return true;
    } catch (e) {
      _errorMessage = _mapError(e);
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Inserts an already-persisted transaction into local state without a
  /// redundant network round-trip.
  void insertCreatedTransaction(TransactionModel transaction) {
    if (_transactions.any((t) => t.id == transaction.id)) return;
    _transactions.add(transaction);
    _transactions.sort(
      (a, b) => b.transactionDate.compareTo(a.transactionDate),
    );
    _hasAnalyticsSnapshot = false;
    _analyticsTransactions = [];
    _recomputeFiltered();
    notifyListeners();
  }

  /// Duplicates [source] with the current timestamp and returns the newly
  /// created record so callers can offer an immediate undo action.
  Future<TransactionModel?> duplicateTransactionForToday(
    TransactionModel source,
  ) async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final created = await _databaseService.addTransaction(
        amount: source.amount,
        type: source.type,
        category: source.category,
        description: source.description,
        paymentMethod: source.paymentMethod,
        transactionDate: DateTime.now(),
      );

      _transactions.add(created);
      _transactions.sort(
        (a, b) => b.transactionDate.compareTo(a.transactionDate),
      );
      _hasAnalyticsSnapshot = false;
      _analyticsTransactions = [];
      _recomputeFiltered();
      return created;
    } catch (e) {
      _errorMessage = _mapError(e);
      return null;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  TransactionModel? findMatchingSplitTransaction({
    required String description,
    required DateTime expenseDate,
    double? totalAmount,
  }) {
    final cleanDesc = description.trim().toLowerCase();
    for (final t in _transactions) {
      if (t.type != 'expense') continue;
      final tDesc = (t.description ?? '').trim().toLowerCase();
      final matchesDesc =
          tDesc == 'split: $cleanDesc' ||
          tDesc.startsWith('split: $cleanDesc') ||
          tDesc == cleanDesc;
      if (!matchesDesc) continue;
      final dateDiff = t.transactionDate
          .difference(expenseDate)
          .inMinutes
          .abs();
      final amountMatch =
          totalAmount == null || (t.amount - totalAmount).abs() < 0.05;
      if (dateDiff < 120 || amountMatch) {
        return t;
      }
    }
    return null;
  }

  Future<void> deleteTransaction(String id, {SplitViewModel? splitVM}) async {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1) return;

    final backup = _transactions[index];
    _transactions.removeAt(index);
    _hasAnalyticsSnapshot = false;
    _analyticsTransactions = [];

    _recomputeFiltered();
    notifyListeners();

    try {
      if (splitVM != null &&
          backup.description != null &&
          backup.description!.toLowerCase().startsWith('split:')) {
        await splitVM.deleteSplitsForTransaction(backup);
      }
      await _databaseService.deleteTransaction(id);
    } catch (e) {
      _transactions.insert(index, backup);
      _recomputeFiltered();
      _errorMessage = 'Failed to delete transaction';
      notifyListeners();
    }
  }

  Future<bool> updateTransaction({
    required String id,
    required double amount,
    required String type,
    required String category,
    String? description,
    String paymentMethod = 'upi',
    required DateTime transactionDate,
  }) async {
    _isSaving = true;
    _errorMessage = null;

    final index = _transactions.indexWhere((t) => t.id == id);
    TransactionModel? backup;

    if (index != -1) {
      backup = _transactions[index];
      final updated = backup.copyWith(
        amount: amount,
        type: type,
        category: category,
        description: description,
        paymentMethod: paymentMethod,
        transactionDate: transactionDate,
      );
      _transactions[index] = updated;
      if (backup.transactionDate != transactionDate) {
        _transactions.sort(
          (a, b) => b.transactionDate.compareTo(a.transactionDate),
        );
      }
      _hasAnalyticsSnapshot = false;
      _analyticsTransactions = [];
      _recomputeFiltered();
    }
    notifyListeners();

    try {
      await _databaseService.updateTransaction(
        id: id,
        amount: amount,
        type: type,
        category: category,
        description: description,
        paymentMethod: paymentMethod,
        transactionDate: transactionDate,
      );
      // Optimistic update already applied above. DatabaseService.updateTransaction()
      // already calls _invalidateTransactionCache() internally — no extra action needed.
      return true;
    } catch (e) {
      if (backup != null) {
        final revertIndex = _transactions.indexWhere((t) => t.id == id);
        if (revertIndex != -1) {
          _transactions[revertIndex] = backup;
          _transactions.sort(
            (a, b) => b.transactionDate.compareTo(a.transactionDate),
          );
        }
        _hasAnalyticsSnapshot = false;
        _analyticsTransactions = [];
        _recomputeFiltered();
      }
      _errorMessage = _mapError(e);
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<void> clearCacheAndRefresh() async {
    _databaseService.clearCache();
    await loadTransactions(forceRefresh: true);
  }

  Future<void> loadAnalyticsSnapshot({
    DateTime? startDate,
    DateTime? endDate,
    bool forceRefresh = false,
  }) async {
    final requestId = ++_analyticsRequestId;
    _isLoadingAnalytics = true;
    _errorMessage = null;
    _analyticsStartDate = startDate != null
        ? DateTime(startDate.year, startDate.month, startDate.day)
        : null;
    _analyticsEndDate = endDate != null
        ? DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59, 999)
        : null;
    notifyListeners();
    try {
      final result = await _databaseService.getTransactions(
        forceRefresh: forceRefresh,
        limit: null,
        offset: null,
        type: null,
        categories: null,
        startDate: _analyticsStartDate,
        endDate: _analyticsEndDate,
      );
      if (requestId != _analyticsRequestId) return;
      _analyticsTransactions = List.from(result);
      _hasAnalyticsSnapshot = true;
    } catch (e) {
      if (requestId != _analyticsRequestId) return;
      _errorMessage = _mapError(e);
    } finally {
      if (requestId == _analyticsRequestId) {
        _isLoadingAnalytics = false;
        notifyListeners();
      }
    }
  }

  /// Fetches transactions matching export criteria without altering current screen pagination or filters.
  Future<List<TransactionModel>> fetchTransactionsForExport({
    String? type,
    List<String>? categories,
    String? paymentMethod,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final normalizedStart = startDate != null
          ? DateTime(startDate.year, startDate.month, startDate.day)
          : null;
      final normalizedEnd = endDate != null
          ? DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59, 999)
          : null;

      final results = await _databaseService.getTransactions(
        forceRefresh: false,
        limit: null,
        offset: null,
        type: type,
        categories: categories,
        paymentMethod: paymentMethod,
        startDate: normalizedStart,
        endDate: normalizedEnd,
      );
      return results;
    } catch (e) {
      _errorMessage = _mapError(e);
      return [];
    }
  }

  /// Filters currently loaded transactions in memory for export preview counts.
  List<TransactionModel> filterTransactionsInMemory({
    String? type,
    Set<String> categories = const {},
    String? paymentMethod,
    DateTime? startDate,
    DateTime? endDate,
    List<TransactionModel> extraBorrowerSplits = const [],
  }) {
    final base = _transactions.where((tx) {
      if (startDate != null && tx.transactionDate.isBefore(startDate)) {
        return false;
      }
      if (endDate != null && tx.transactionDate.isAfter(endDate)) {
        return false;
      }
      if (type != null) {
        if (type == 'split') {
          final isSplit =
              tx.description?.toLowerCase().startsWith('split:') ?? false;
          if (!isSplit) return false;
        } else if (tx.type != type) {
          return false;
        }
      }
      if (paymentMethod != null &&
          tx.paymentMethod.toLowerCase() != paymentMethod.toLowerCase()) {
        return false;
      }
      if (categories.isNotEmpty && !categories.contains(tx.category)) {
        return false;
      }
      return true;
    });

    if (extraBorrowerSplits.isEmpty) {
      return base.toList();
    }
    return [...base, ...extraBorrowerSplits]
      ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));
  }

  /// Fetches matching transactions, builds a PDF statement, and executes [action].
  Future<PdfExportOutcome> exportTransactionsPdf({
    required String action,
    required String title,
    required String fileName,
    String? type,
    List<String>? categories,
    String? paymentMethod,
    DateTime? startDate,
    DateTime? endDate,
    Rect? sharePositionOrigin,
    List<TransactionModel> extraBorrowerSplits = const [],
  }) async {
    final fetched = await fetchTransactionsForExport(
      type: type,
      categories: categories,
      paymentMethod: paymentMethod,
      startDate: startDate,
      endDate: endDate,
    );

    final matching = extraBorrowerSplits.isEmpty
        ? fetched
        : ([...fetched, ...extraBorrowerSplits]
            ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate)));

    if (matching.isEmpty) {
      return const PdfExportOutcome(isEmpty: true);
    }

    final user = _authService.currentUser;
    final userName =
        user?.userMetadata?['name'] as String? ??
        user?.userMetadata?['full_name'] as String? ??
        '';
    final userEmail = user?.email ?? '';

    final pdfBytes = await _pdfExportService.generateTransactionPdf(
      transactions: matching,
      title: title,
      userName: userName,
      userEmail: userEmail,
      startDate: startDate,
      endDate: endDate,
      filterType: type,
      filterPaymentMethod: paymentMethod,
    );

    if (action == 'view') {
      final result = await _pdfExportService.viewPdf(
        bytes: pdfBytes,
        fileName: fileName,
      );
      if (!result.success) {
        return PdfExportOutcome(viewErrorMessage: result.message);
      }
      return const PdfExportOutcome();
    } else if (action == 'share') {
      await _pdfExportService.sharePdf(
        bytes: pdfBytes,
        fileName: fileName,
        subject: 'Expense Tracker Statement ($title)',
        sharePositionOrigin: sharePositionOrigin,
      );
      return const PdfExportOutcome();
    } else {
      final path = await _pdfExportService.savePdfToStorage(
        bytes: pdfBytes,
        fileName: fileName,
      );
      return PdfExportOutcome(savedPath: path);
    }
  }

  /// Maps raw exceptions to user-friendly, non-leaky messages.
  String _mapError(Object error) {
    if (error is AppException) {
      return error.message;
    }
    return 'Something went wrong. Please try again.';
  }
}
