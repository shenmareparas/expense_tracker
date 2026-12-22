import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/supabase_config.dart';
import '../models/transaction.dart';
import '../models/category.dart';
import '../models/profile.dart';
import '../models/split_expense.dart';
import '../utils/connectivity_checker.dart';
import '../utils/exceptions.dart';

/// Singleton database service with in-memory caching.
///
/// All **read** methods use a differentiated TTL cache to avoid redundant
/// Supabase round-trips on tab switches and widget rebuilds.
/// All **write** methods use [_executeMutation], which performs a pre-flight
/// connectivity check so a [NetworkException] is surfaced immediately when
/// the device is offline instead of waiting for a TCP timeout (~30 s).
class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  final _supabase = SupabaseConfig.client;

  Exception _mapError(Object error) {
    if (error is SocketException) {
      return const NetworkException(
        'Check your internet connection and try again.',
      );
    }
    if (error is PostgrestException) {
      return DataException('Database error: ${error.message}');
    }
    if (error is AuthException) {
      return const AppAuthException('Session expired. Please sign in again.');
    }
    if (error is AppException) {
      return error;
    }
    return const DataException('Something went wrong. Please try again.');
  }

  /// Executes [action] and maps any thrown exception to a typed [AppException].
  Future<T> _execute<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (e) {
      throw _mapError(e);
    }
  }

  /// Like [_execute] but performs a pre-flight connectivity check first.
  ///
  /// Used for all write operations so a [NetworkException] is thrown
  /// immediately when the device is offline, without waiting for a TCP timeout.
  Future<T> _executeMutation<T>(Future<T> Function() action) async {
    if (!await ConnectivityChecker.isConnected()) {
      throw const NetworkException(
        'No internet connection. Please check your connection and try again.',
      );
    }
    return _execute(action);
  }

  // ── Cache Configuration ──────────────────────────────────────────────

  /// Transactions and split expenses change frequently; use a short TTL.
  static const _transactionCacheTtl = Duration(minutes: 2);

  /// Categories rarely change; a longer TTL avoids redundant fetches.
  static const _categoryCacheTtl = Duration(minutes: 15);

  /// Profiles almost never change; a long TTL is safe.
  static const _profilesCacheTtl = Duration(minutes: 10);

  /// Custom friends change infrequently; share the profiles TTL.
  static const _customFriendsCacheTtl = Duration(minutes: 10);

  /// Split expenses can change via settle-up; keep TTL moderate.
  static const _splitCacheTtl = Duration(minutes: 2);

  static const int _maxTransactionCacheEntries = 5;

  /// Bounded LRU cache of transaction lists keyed by query filter key.
  /// Preserves Home all-time, Analytics ranges, and PDF exports concurrently.
  final Map<String, ({List<TransactionModel> items, DateTime fetchedAt})>
  _transactionCache = {};

  /// In-flight request deduplicators keyed by query filter so concurrent
  /// callers with different filters (e.g. Home all-time vs Analytics 7D) never
  /// hijack each other's Future.
  final Map<String, Completer<List<TransactionModel>>>
  _ongoingTransactionFetches = {};

  List<CategoryModel>? _cachedCategories;
  DateTime? _categoriesFetchedAt;
  Completer<List<CategoryModel>>? _ongoingCategoriesFetch;

  List<SplitExpenseModel>? _cachedSplitExpenses;
  DateTime? _splitExpensesFetchedAt;
  Completer<List<SplitExpenseModel>>? _ongoingSplitFetch;

  List<ProfileModel>? _cachedProfiles;
  DateTime? _profilesFetchedAt;
  Completer<List<ProfileModel>>? _ongoingProfilesFetch;

  List<ProfileModel>? _cachedCustomFriends;
  DateTime? _customFriendsFetchedAt;
  Completer<List<ProfileModel>>? _ongoingCustomFriendsFetch;

  bool _isCacheValid(DateTime? fetchedAt, Duration ttl) {
    if (fetchedAt == null) return false;
    return DateTime.now().difference(fetchedAt) < ttl;
  }

  void _invalidateSplitCache() {
    _cachedSplitExpenses = null;
    _splitExpensesFetchedAt = null;
  }

  // ── Transactions ─────────────────────────────────────────────────────

  static const _transactionColumns =
      'id, user_id, amount, type, category, description, payment_method, transaction_date, created_at';

  /// Clears all in-memory caches. Call on sign-out to prevent cross-user leakage.
  void clearCache() {
    _transactionCache.clear();
    _cachedCategories = null;
    _categoriesFetchedAt = null;
    _cachedSplitExpenses = null;
    _splitExpensesFetchedAt = null;
    _cachedProfiles = null;
    _profilesFetchedAt = null;
    _cachedCustomFriends = null;
    _customFriendsFetchedAt = null;
  }

  void _invalidateCustomFriendsCache() {
    _cachedCustomFriends = null;
    _customFriendsFetchedAt = null;
  }

  void _putTransactionCache(String filterKey, List<TransactionModel> items) {
    _transactionCache.remove(filterKey);
    _transactionCache[filterKey] = (
      items: List<TransactionModel>.unmodifiable(items),
      fetchedAt: DateTime.now(),
    );
    while (_transactionCache.length > _maxTransactionCacheEntries) {
      _transactionCache.remove(_transactionCache.keys.first);
    }
  }

  Future<List<TransactionModel>> getTransactions({
    bool forceRefresh = false,
    String? type,
    List<String>? categories,
    String? paymentMethod,
    DateTime? startDate,
    DateTime? endDate,
    int? limit,
    int? offset,
  }) async {
    final filterKey = [
      type ?? '',
      (categories ?? []).join(','),
      paymentMethod ?? '',
      startDate?.toIso8601String() ?? '',
      endDate?.toIso8601String() ?? '',
      limit?.toString() ?? '',
      offset?.toString() ?? '',
    ].join('|');

    if (!forceRefresh) {
      final cached = _transactionCache[filterKey];
      if (cached != null &&
          _isCacheValid(cached.fetchedAt, _transactionCacheTtl)) {
        // Refresh recency order for LRU eviction.
        _transactionCache.remove(filterKey);
        _transactionCache[filterKey] = cached;
        return cached.items;
      }
    }

    Completer<List<TransactionModel>>? completer;

    if (!forceRefresh) {
      final ongoing = _ongoingTransactionFetches[filterKey];
      if (ongoing != null) {
        return ongoing.future;
      }
      completer = Completer<List<TransactionModel>>();
      _ongoingTransactionFetches[filterKey] = completer;
    }

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();

      var query = _supabase
          .from('transactions')
          .select(_transactionColumns)
          .eq('user_id', userId);

      if (type != null) {
        if (type == 'split' || type == 'you_owe') {
          query = query.ilike('description', 'split:%');
        } else {
          query = query.eq('type', type);
        }
      }
      if (categories != null && categories.isNotEmpty) {
        query = query.inFilter('category', categories);
      }
      if (paymentMethod != null) {
        query = query.eq('payment_method', paymentMethod);
      }
      if (startDate != null) {
        query = query.gte(
          'transaction_date',
          startDate.toUtc().toIso8601String(),
        );
      }
      if (endDate != null) {
        query = query.lte(
          'transaction_date',
          endDate.toUtc().toIso8601String(),
        );
      }

      var orderedQuery = query.order('transaction_date', ascending: false);
      if (offset != null && limit != null) {
        orderedQuery = orderedQuery.range(offset, offset + limit - 1);
      } else if (limit != null) {
        orderedQuery = orderedQuery.limit(limit);
      }

      final response = await orderedQuery;

      final transactions = (response as List<dynamic>)
          .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>))
          .toList();

      _putTransactionCache(filterKey, transactions);
      final result = List<TransactionModel>.unmodifiable(transactions);
      completer?.complete(result);
      return result;
    } catch (e) {
      final mapped = _mapError(e);
      completer?.completeError(mapped);
      throw mapped;
    } finally {
      if (completer != null &&
          _ongoingTransactionFetches[filterKey] == completer) {
        _ongoingTransactionFetches.remove(filterKey);
      }
    }
  }

  Future<TransactionModel> addTransaction({
    required double amount,
    required String type,
    required String category,
    String? description,
    String paymentMethod = 'upi',
    required DateTime transactionDate,
  }) async {
    return _executeMutation(() async {
      final user = _supabase.auth.currentUser;
      if (user == null) throw const UnauthenticatedException();

      final response = await _supabase
          .from('transactions')
          .insert({
            'user_id': user.id,
            'amount': amount,
            'type': type,
            'category': category,
            'description': description,
            'payment_method': paymentMethod,
            'transaction_date': transactionDate.toUtc().toIso8601String(),
          })
          .select(_transactionColumns)
          .single();

      _invalidateTransactionCache();
      return TransactionModel.fromJson(response);
    });
  }

  Future<void> deleteTransaction(String id) async {
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();
      await _supabase
          .from('transactions')
          .delete()
          .eq('id', id)
          .eq(
            'user_id',
            userId,
          ); // defense-in-depth: ensures user owns this row
      _invalidateTransactionCache();
    });
  }

  Future<void> updateTransaction({
    required String id,
    required double amount,
    required String type,
    required String category,
    String? description,
    String paymentMethod = 'upi',
    required DateTime transactionDate,
  }) async {
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();
      await _supabase
          .from('transactions')
          .update({
            'amount': amount,
            'type': type,
            'category': category,
            'description': description,
            'payment_method': paymentMethod,
            'transaction_date': transactionDate.toUtc().toIso8601String(),
          })
          .eq('id', id)
          .eq(
            'user_id',
            userId,
          ); // defense-in-depth: ensures user owns this row

      _invalidateTransactionCache();
    });
  }

  void _invalidateTransactionCache() {
    _transactionCache.clear();
  }

  // ── Categories ───────────────────────────────────────────────────────

  static const _categoryColumns =
      'id, user_id, name, type, order_index, created_at';

  Future<List<CategoryModel>> getCategories({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedCategories != null &&
        _isCacheValid(_categoriesFetchedAt, _categoryCacheTtl)) {
      return List.unmodifiable(_cachedCategories!);
    }

    if (!forceRefresh && _ongoingCategoriesFetch != null) {
      return _ongoingCategoriesFetch!.future;
    }

    final completer = !forceRefresh ? Completer<List<CategoryModel>>() : null;
    if (completer != null) {
      _ongoingCategoriesFetch = completer;
    }

    try {
      final categories = await _execute(() async {
        final userId = _supabase.auth.currentUser?.id;
        if (userId == null) throw const UnauthenticatedException();

        final response = await _supabase
            .from('categories')
            .select(_categoryColumns)
            .eq('user_id', userId)
            .order('order_index', ascending: true);

        return (response as List<dynamic>)
            .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
            .toList();
      });

      _cachedCategories = categories;
      _categoriesFetchedAt = DateTime.now();
      final result = List<CategoryModel>.unmodifiable(categories);
      completer?.complete(result);
      return result;
    } catch (e) {
      completer?.completeError(e);
      rethrow;
    } finally {
      if (completer != null && _ongoingCategoriesFetch == completer) {
        _ongoingCategoriesFetch = null;
      }
    }
  }

  Future<void> addCategory({
    required String name,
    required String type,
    int orderIndex = 0,
  }) async {
    return _executeMutation(() async {
      final user = _supabase.auth.currentUser;
      if (user == null) throw const UnauthenticatedException();

      await _supabase.from('categories').insert({
        'user_id': user.id,
        'name': name,
        'type': type,
        'order_index': orderIndex,
      });

      _invalidateCategoryCache();
    });
  }

  /// Batch-inserts multiple categories in a single round-trip.
  Future<void> addCategories(List<Map<String, dynamic>> categories) async {
    return _executeMutation(() async {
      final user = _supabase.auth.currentUser;
      if (user == null) throw const UnauthenticatedException();

      final rows = categories
          .map((cat) => {'user_id': user.id, ...cat})
          .toList();

      await _supabase.from('categories').insert(rows);
      _invalidateCategoryCache();
    });
  }

  Future<void> updateCategory({
    required String id,
    required String name,
    required String type,
    int? orderIndex,
    String? oldName,
  }) async {
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();
      final Map<String, dynamic> data = {'name': name, 'type': type};
      if (orderIndex != null) {
        data['order_index'] = orderIndex;
      }
      await _supabase
          .from('categories')
          .update(data)
          .eq('id', id)
          .eq(
            'user_id',
            userId,
          ); // defense-in-depth: ensures user owns this row

      if (oldName != null && oldName != name) {
        await _supabase
            .from('transactions')
            .update({'category': name})
            .eq('category', oldName)
            .eq('type', type)
            .eq('user_id', userId);

        _invalidateTransactionCache();
      }

      _invalidateCategoryCache();
    });
  }

  /// Batch-updates [order_index] for the given categories atomically via RPC.
  Future<void> reorderCategories(List<CategoryModel> categories) async {
    return _executeMutation(() async {
      final ids = [for (final c in categories) c.id];
      await _supabase.rpc('reorder_categories', params: {'p_ids': ids});
      _invalidateCategoryCache();
    });
  }

  Future<void> deleteCategory(String id) async {
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();
      await _supabase
          .from('categories')
          .delete()
          .eq('id', id)
          .eq(
            'user_id',
            userId,
          ); // defense-in-depth: ensures user owns this row
      _invalidateCategoryCache();
    });
  }

  void _invalidateCategoryCache() {
    _cachedCategories = null;
    _categoriesFetchedAt = null;
  }

  // ── Profiles & Split Expenses ───────────────────────────────────────

  Future<List<ProfileModel>> getProfiles({bool forceRefresh = false}) async {
    final canUseCache =
        !forceRefresh &&
        _cachedProfiles != null &&
        _isCacheValid(_profilesFetchedAt, _profilesCacheTtl);

    if (canUseCache) {
      return List.unmodifiable(_cachedProfiles!);
    }

    if (!forceRefresh && _ongoingProfilesFetch != null) {
      return _ongoingProfilesFetch!.future;
    }

    final completer = !forceRefresh ? Completer<List<ProfileModel>>() : null;
    if (completer != null) {
      _ongoingProfilesFetch = completer;
    }

    try {
      final list = await _execute(() async {
        final currentUserId = _supabase.auth.currentUser?.id;
        final response = await _supabase
            .from('profiles')
            .select('id, email, name')
            .order('name', ascending: true);

        final parsed = (response as List<dynamic>)
            .map((e) => ProfileModel.fromJson(e as Map<String, dynamic>))
            .where(
              (p) => p.id != currentUserId,
            ) // Exclude current logged in user
            .toList();

        return parsed;
      });

      _cachedProfiles = list;
      _profilesFetchedAt = DateTime.now();
      final result = List<ProfileModel>.unmodifiable(list);
      completer?.complete(result);
      return result;
    } catch (e) {
      completer?.completeError(e);
      rethrow;
    } finally {
      if (completer != null && _ongoingProfilesFetch == completer) {
        _ongoingProfilesFetch = null;
      }
    }
  }

  // ── Custom Friends (Cloud-Synced) ───────────────────────────────────

  static const _customFriendColumns = 'id, name, email';

  Future<List<ProfileModel>> getCustomFriends({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedCustomFriends != null &&
        _isCacheValid(_customFriendsFetchedAt, _customFriendsCacheTtl)) {
      return List.unmodifiable(_cachedCustomFriends!);
    }

    if (!forceRefresh && _ongoingCustomFriendsFetch != null) {
      return _ongoingCustomFriendsFetch!.future;
    }

    final completer = !forceRefresh ? Completer<List<ProfileModel>>() : null;
    if (completer != null) {
      _ongoingCustomFriendsFetch = completer;
    }

    try {
      final list = await _execute(() async {
        final userId = _supabase.auth.currentUser?.id;
        if (userId == null) throw const UnauthenticatedException();

        final response = await _supabase
            .from('custom_friends')
            .select(_customFriendColumns)
            .eq('user_id', userId)
            .order('name', ascending: true);

        return (response as List<dynamic>)
            .map((e) => ProfileModel.fromJson(e as Map<String, dynamic>))
            .toList();
      });

      _cachedCustomFriends = list;
      _customFriendsFetchedAt = DateTime.now();
      final result = List<ProfileModel>.unmodifiable(list);
      completer?.complete(result);
      return result;
    } catch (e) {
      completer?.completeError(e);
      rethrow;
    } finally {
      if (completer != null && _ongoingCustomFriendsFetch == completer) {
        _ongoingCustomFriendsFetch = null;
      }
    }
  }

  Future<ProfileModel> addCustomFriend(ProfileModel profile) async {
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();

      final response = await _supabase
          .from('custom_friends')
          .insert({
            'id': profile.id,
            'user_id': userId,
            'name': profile.name,
            'email': profile.email,
          })
          .select(_customFriendColumns)
          .single();

      _invalidateCustomFriendsCache();
      return ProfileModel.fromJson(response);
    });
  }

  /// Idempotently migrates local custom friends to Supabase.
  /// Uses `ignoreDuplicates: true` so existing cloud records are never overwritten.
  Future<void> upsertCustomFriends(List<ProfileModel> profiles) async {
    if (profiles.isEmpty) return;
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();

      final rows = profiles
          .map(
            (p) => {
              'id': p.id,
              'user_id': userId,
              'name': p.name ?? p.displayName,
              'email': p.email,
            },
          )
          .toList();

      await _supabase
          .from('custom_friends')
          .upsert(rows, onConflict: 'id', ignoreDuplicates: true);

      _invalidateCustomFriendsCache();
    });
  }

  Future<void> updateCustomFriend({
    required String id,
    required String name,
  }) async {
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();

      await _supabase
          .from('custom_friends')
          .update({'name': name})
          .eq('id', id)
          .eq('user_id', userId);

      _invalidateCustomFriendsCache();
    });
  }

  Future<void> deleteCustomFriend(String id) async {
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();

      await _supabase
          .from('custom_friends')
          .delete()
          .eq('id', id)
          .eq('user_id', userId);

      _invalidateCustomFriendsCache();
    });
  }

  static const _splitExpenseColumns =
      'id, payer_id, borrower_id, amount, total_amount, description, category, status, expense_date, created_at';

  Future<List<SplitExpenseModel>> _enrichSplitsWithProfiles(
    List<dynamic> rawRows,
  ) async {
    final results = await Future.wait([
      getProfiles(forceRefresh: false),
      getCustomFriends(forceRefresh: false)
          .catchError((_) => const <ProfileModel>[]),
    ]);
    final profileList = results[0];
    final customFriends = results[1];
    final profilesMap = <String, Map<String, dynamic>>{
      for (final p in profileList) p.id: p.toJson(),
      for (final c in customFriends) c.id: c.toJson(),
    };

    return rawRows.map((e) {
      final map = Map<String, dynamic>.from(e as Map<String, dynamic>);
      final payerId = map['payer_id'] as String?;
      final borrowerId = map['borrower_id'] as String?;
      if (payerId != null && profilesMap.containsKey(payerId)) {
        map['payer_profile'] = profilesMap[payerId];
      }
      if (borrowerId != null && profilesMap.containsKey(borrowerId)) {
        map['borrower_profile'] = profilesMap[borrowerId];
      }
      return SplitExpenseModel.fromJson(map);
    }).toList();
  }

  Future<List<SplitExpenseModel>> getSplitExpenses({
    bool forceRefresh = false,
  }) async {
    final canUseCache =
        !forceRefresh &&
        _cachedSplitExpenses != null &&
        _isCacheValid(_splitExpensesFetchedAt, _splitCacheTtl);

    if (canUseCache) {
      return List.unmodifiable(_cachedSplitExpenses!);
    }

    if (!forceRefresh && _ongoingSplitFetch != null) {
      return _ongoingSplitFetch!.future;
    }

    final completer = !forceRefresh
        ? Completer<List<SplitExpenseModel>>()
        : null;
    if (completer != null) {
      _ongoingSplitFetch = completer;
    }

    try {
      final splits = await _execute(() async {
        final userId = _supabase.auth.currentUser?.id;
        if (userId == null) throw const UnauthenticatedException();

        final response = await _supabase
            .from('split_expenses')
            .select(_splitExpenseColumns)
            .or('payer_id.eq.$userId,borrower_id.eq.$userId')
            .order('expense_date', ascending: false);

        return _enrichSplitsWithProfiles(response as List<dynamic>);
      });

      _cachedSplitExpenses = splits;
      _splitExpensesFetchedAt = DateTime.now();
      final result = List<SplitExpenseModel>.unmodifiable(splits);
      completer?.complete(result);
      return result;
    } catch (e) {
      completer?.completeError(e);
      rethrow;
    } finally {
      if (completer != null && _ongoingSplitFetch == completer) {
        _ongoingSplitFetch = null;
      }
    }
  }

  Future<List<SplitExpenseModel>> addCustomMultipleSplitExpenses({
    required List<Map<String, dynamic>>
    borrowerSplits, // [{ 'borrower_id': '...', 'amount': 123.45 }]
    required double totalAmount,
    required String description,
    String category = 'General',
    required DateTime expenseDate,
    bool isPayer = true,
    String? payerId,
  }) async {
    return _executeMutation(() async {
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) throw const UnauthenticatedException();

      final actualPayerId = isPayer
          ? currentUserId
          : (payerId ?? currentUserId);

      final rows = <Map<String, dynamic>>[];
      for (final split in borrowerSplits) {
        final bId = split['borrower_id'] as String;
        final amount = (split['amount'] as num).toDouble();
        if (bId == actualPayerId || amount <= 0) continue;
        rows.add({
          'payer_id': actualPayerId,
          'borrower_id': bId,
          'amount': amount,
          'total_amount': totalAmount,
          'description': description,
          'category': category,
          'status': 'pending',
          'expense_date': expenseDate.toUtc().toIso8601String(),
        });
      }

      if (rows.isEmpty) return [];

      final response = await _supabase
          .from('split_expenses')
          .insert(rows)
          .select(_splitExpenseColumns);

      final list = await _enrichSplitsWithProfiles(response as List<dynamic>);

      _invalidateSplitCache();
      return list;
    });
  }

  /// Atomically replaces a split group via the `replace_split_group` RPC,
  /// preserving `'settled'` status for unchanged participant shares.
  Future<List<SplitExpenseModel>> replaceSplitExpenseGroup({
    required List<String> oldSplitIds,
    required List<Map<String, dynamic>> borrowerSplits,
    required double totalAmount,
    required String description,
    String category = 'General',
    required DateTime expenseDate,
    bool isPayer = true,
    String? payerId,
  }) async {
    return _executeMutation(() async {
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) throw const UnauthenticatedException();

      final actualPayerId = isPayer
          ? currentUserId
          : (payerId ?? currentUserId);

      final rows = <Map<String, dynamic>>[];
      for (final split in borrowerSplits) {
        final bId = split['borrower_id'] as String;
        final amount = (split['amount'] as num).toDouble();
        if (bId == actualPayerId || amount <= 0) continue;
        rows.add({
          'payer_id': actualPayerId,
          'borrower_id': bId,
          'amount': amount,
          'total_amount': totalAmount,
          'description': description,
          'category': category,
          'status': 'pending',
          'expense_date': expenseDate.toUtc().toIso8601String(),
        });
      }

      final response = await _supabase.rpc(
        'replace_split_group',
        params: {'p_old_ids': oldSplitIds, 'p_rows': rows},
      );

      final list = await _enrichSplitsWithProfiles(response as List<dynamic>);
      _invalidateSplitCache();
      return list;
    });
  }

  Future<SplitExpenseModel> updateSplitExpense({
    required String id,
    required String borrowerId,
    required double amount,
    required double totalAmount,
    required String description,
    String category = 'General',
    required DateTime expenseDate,
    bool isPayer = true,
    String? payerId,
  }) async {
    return _executeMutation(() async {
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) throw const UnauthenticatedException();

      final actualPayerId = isPayer
          ? currentUserId
          : (payerId ?? currentUserId);
      final actualBorrowerId = isPayer ? borrowerId : currentUserId;

      final response = await _supabase
          .from('split_expenses')
          .update({
            'payer_id': actualPayerId,
            'borrower_id': actualBorrowerId,
            'amount': amount,
            'total_amount': totalAmount,
            'description': description,
            'category': category,
            'expense_date': expenseDate.toUtc().toIso8601String(),
          })
          .eq('id', id)
          .or('payer_id.eq.$currentUserId,borrower_id.eq.$currentUserId')
          .select(_splitExpenseColumns)
          .single();

      final enriched = await _enrichSplitsWithProfiles([response]);
      _invalidateSplitCache();
      return enriched.first;
    });
  }

  Future<void> updateSplitExpenseStatus({
    required String id,
    required String status,
  }) async {
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();

      await _supabase
          .from('split_expenses')
          .update({'status': status})
          .eq('id', id)
          .or('payer_id.eq.$userId,borrower_id.eq.$userId');

      _invalidateSplitCache();
    });
  }

  Future<void> deleteSplitExpense(String id) async {
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();

      final response = await _supabase
          .from('split_expenses')
          .delete()
          .eq('id', id)
          .or('payer_id.eq.$userId,borrower_id.eq.$userId')
          .select();

      if ((response as List).isEmpty) {
        throw const DataException(
          'Failed to delete split expense: record not found or permission denied.',
        );
      }

      _invalidateSplitCache();
    });
  }

  /// Batch-deletes multiple split expenses in a single round-trip.
  /// Used when editing a split group to replace old records atomically.
  Future<void> deleteSplitExpenses(List<String> ids) async {
    if (ids.isEmpty) return;
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();

      await _supabase
          .from('split_expenses')
          .delete()
          .inFilter('id', ids)
          .or('payer_id.eq.$userId,borrower_id.eq.$userId');

      _invalidateSplitCache();
    });
  }

  /// Batch-updates the status of multiple split expenses in a single round-trip.
  /// Used by settle-up flows to avoid N sequential API calls.
  Future<void> updateSplitExpenseStatusBatch({
    required List<String> ids,
    required String status,
  }) async {
    if (ids.isEmpty) return;
    return _executeMutation(() async {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw const UnauthenticatedException();

      await _supabase
          .from('split_expenses')
          .update({'status': status})
          .inFilter('id', ids)
          .or('payer_id.eq.$userId,borrower_id.eq.$userId');

      _invalidateSplitCache();
    });
  }
}
