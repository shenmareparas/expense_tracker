import 'package:flutter/foundation.dart';

import '../models/category.dart';
import '../services/database_service.dart';
import '../utils/exceptions.dart';

/// ViewModel for category management.
///
/// Category name lists are cached and only recalculated when the
/// underlying category list changes.
class CategoryViewModel extends ChangeNotifier {
  final DatabaseService _databaseService;

  CategoryViewModel({DatabaseService? databaseService})
    : _databaseService = databaseService ?? DatabaseService.instance;

  List<CategoryModel> _categories = [];
  List<CategoryModel> get categories => _categories;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  // ── Cached Category Name Lists ────────────────────────────────────────

  List<String> _expenseCategories = [];
  List<String> _incomeCategories = [];

  /// Sorted expense category names, with "Other" always last.
  List<String> get expenseCategories => _expenseCategories;

  /// Sorted income category names, with "Other" always last.
  List<String> get incomeCategories => _incomeCategories;

  /// Recalculates the cached name lists from [_categories].
  void _recomputeCategoryLists() {
    _expenseCategories = _buildSortedNames('expense');
    _incomeCategories = _buildSortedNames('income');
  }

  List<String> _buildSortedNames(String type) {
    final filtered = _categories.where((c) => c.type == type).toList()
      ..sort(CategoryModel.sortWithOtherLast);

    final names = filtered.map((c) => c.name).toList();
    if (!names.contains('Other')) names.add('Other');
    return names;
  }

  /// Clears all in-memory state on sign-out to prevent cross-user leakage.
  void reset() {
    _categories = [];
    _expenseCategories = [];
    _incomeCategories = [];
    _isLoading = false;
    _errorMessage = null;
    notifyListeners();
  }

  // ── Data Operations ───────────────────────────────────────────────────

  Future<void> _fetchCategories({bool forceRefresh = false}) async {
    _categories = List.from(
      await _databaseService.getCategories(forceRefresh: forceRefresh),
    );
    _recomputeCategoryLists();
  }

  Future<void> loadCategories({bool forceRefresh = false}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _fetchCategories(forceRefresh: forceRefresh);
    } catch (e) {
      _errorMessage = _mapError(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> addCategory({required String name, required String type}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final orderIndex = _categories.where((c) => c.type == type).length;
      await _databaseService.addCategory(
        name: name,
        type: type,
        orderIndex: orderIndex,
      );
      await _fetchCategories(forceRefresh: true);
      return true;
    } catch (e) {
      _errorMessage = _mapError(e);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> updateCategory({
    required String id,
    required String name,
    required String type,
  }) async {
    if (name.toLowerCase() == 'other') return false; // Protect "Other"

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Use firstWhereOrNull to avoid StateError if category is not in local list
      final oldName = _categories
          .where((c) => c.id == id)
          .map((c) => c.name)
          .firstOrNull;

      await _databaseService.updateCategory(
        id: id,
        name: name,
        type: type,
        oldName: oldName,
      );

      await _fetchCategories(forceRefresh: true);
      return true;
    } catch (e) {
      _errorMessage = _mapError(e);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> reorderCategories(
    String type,
    int oldIndex,
    int newIndex,
  ) async {
    final filtered = _categories.where((c) => c.type == type).toList()
      ..sort(CategoryModel.sortWithOtherLast);

    if (oldIndex >= filtered.length) return;
    if (filtered[oldIndex].name.toLowerCase() == 'other') {
      return; // Cannot move "Other"
    }

    // Prevent dragging beyond custom items
    final customItemsCount = filtered
        .where((c) => c.name.toLowerCase() != 'other')
        .length;
    if (newIndex >= customItemsCount) {
      newIndex = customItemsCount > 0 ? customItemsCount - 1 : 0;
    }

    final items = filtered
        .where((c) => c.name.toLowerCase() != 'other')
        .toList();
    if (oldIndex >= items.length || newIndex >= items.length) return;

    final item = items.removeAt(oldIndex);
    items.insert(newIndex, item);

    // Optimistic update locally
    for (int i = 0; i < items.length; i++) {
      final indexInMain = _categories.indexWhere((c) => c.id == items[i].id);
      if (indexInMain != -1) {
        _categories[indexInMain] = items[i].copyWith(orderIndex: i);
      }
    }

    _recomputeCategoryLists();
    notifyListeners();

    try {
      await _databaseService.reorderCategories(items);
      await _fetchCategories(forceRefresh: true);
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Failed to reorder categories';
      try {
        await _fetchCategories(forceRefresh: true); // revert optimistic update
      } catch (_) {}
      notifyListeners();
    }
  }

  Future<void> deleteCategory(String id) async {
    // Use firstWhereOrNull to safely guard against stale local state
    final cat = _categories.where((c) => c.id == id).firstOrNull;
    if (cat == null || cat.name.toLowerCase() == 'other') return;

    _isLoading = true;
    notifyListeners();
    try {
      await _databaseService.deleteCategory(id);
      await _fetchCategories(forceRefresh: true);
    } catch (e) {
      _errorMessage = _mapError(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> seedDefaultCategories() async {
    _isLoading = true;
    notifyListeners();

    try {
      final defaults = [
        {'name': 'Food', 'type': 'expense', 'order_index': 0},
        {'name': 'Transport', 'type': 'expense', 'order_index': 1},
        {'name': 'Bills', 'type': 'expense', 'order_index': 2},
        {'name': 'Entertainment', 'type': 'expense', 'order_index': 3},
        {'name': 'Other', 'type': 'expense', 'order_index': 4},
        {'name': 'Salary', 'type': 'income', 'order_index': 5},
        {'name': 'Freelance', 'type': 'income', 'order_index': 6},
        {'name': 'Investments', 'type': 'income', 'order_index': 7},
        {'name': 'Other', 'type': 'income', 'order_index': 8},
      ];

      // Filter out categories that already exist
      final toInsert = defaults.where((cat) {
        return !_categories.any(
          (c) =>
              c.name.toLowerCase() == (cat['name'] as String).toLowerCase() &&
              c.type == cat['type'],
        );
      }).toList();

      if (toInsert.isNotEmpty) {
        await _databaseService.addCategories(toInsert);
      }
      await _fetchCategories(forceRefresh: true);
    } catch (e) {
      _errorMessage = _mapError(e);
    } finally {
      _isLoading = false;
      notifyListeners();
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
