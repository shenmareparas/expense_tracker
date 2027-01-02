import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/profile.dart';
import '../models/split_expense.dart';
import '../models/transaction.dart';
import '../services/auth_service.dart';
import '../services/database_service.dart';
import '../utils/exceptions.dart';
import '../utils/split_text.dart';
import 'transaction_viewmodel.dart';

/// Pre-aggregated balance summary between the current user and one partner.
class PartnerBalanceSummary {
  final double owedToUser;
  final double userOwes;
  final int splitCount;
  final DateTime? latestExpenseDate;

  const PartnerBalanceSummary({
    this.owedToUser = 0.0,
    this.userOwes = 0.0,
    this.splitCount = 0,
    this.latestExpenseDate,
  });

  double get net => owedToUser - userOwes;
}

/// ViewModel managing Split Expenses and user profiles.
class SplitViewModel extends ChangeNotifier {
  final DatabaseService? _dbService;
  final AuthService? _authServiceInstance;

  DatabaseService get _databaseService =>
      _dbService ?? DatabaseService.instance;
  AuthService get _authService => _authServiceInstance ?? AuthService.instance;

  SplitViewModel({DatabaseService? databaseService, AuthService? authService})
    : _dbService = databaseService,
      _authServiceInstance = authService;

  /// Cached SharedPreferences instance — avoids repeated `getInstance()` calls.
  SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  List<ProfileModel> _remoteProfiles = [];
  List<ProfileModel> _customProfiles = [];
  List<ProfileModel>? _combinedProfilesCache;

  void _invalidateProfilesCache() {
    _combinedProfilesCache = null;
  }

  List<ProfileModel> get profiles {
    if (_combinedProfilesCache != null) return _combinedProfilesCache!;
    // Combine remote and custom profiles without duplicates
    final seenIds = <String>{};
    final combined = <ProfileModel>[];
    for (final p in _remoteProfiles) {
      if (seenIds.add(p.id)) combined.add(p);
    }
    for (final custom in _customProfiles) {
      if (seenIds.add(custom.id)) combined.add(custom);
    }
    _combinedProfilesCache = List<ProfileModel>.unmodifiable(combined);
    return _combinedProfilesCache!;
  }

  List<SplitExpenseModel> _splitExpenses = [];
  List<SplitExpenseModel> get splitExpenses => _splitExpenses;

  Set<String> _hiddenFriendIds = {};
  Set<String> get hiddenFriendIds => _hiddenFriendIds;

  bool isFriendHidden(String friendId) => _hiddenFriendIds.contains(friendId);
  bool isCustomFriend(String friendId) =>
      _customProfiles.any((p) => p.id == friendId);

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isSaving = false;
  bool get isSaving => _isSaving;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _mockUserId;
  String? get currentUserId => _mockUserId ?? _authService.currentUser?.id;

  int _stateVersion = 0;

  /// Monotonic counter incremented on every [notifyListeners] call so
  /// downstream memoization caches detect in-place mutations reliably.
  int get stateVersion => _stateVersion;

  /// Clears all in-memory state on sign-out to prevent cross-user leakage.
  void reset() {
    _remoteProfiles = [];
    _customProfiles = [];
    _combinedProfilesCache = null;
    _splitExpenses = [];
    _hiddenFriendIds = {};
    _lastSettlementByPartner.clear();
    _partnerBalanceCache = null;
    _partnerBalanceCacheUserId = null;
    _payerSplitsByDescCache = null;
    _cachedTotalOwedToUser = 0.0;
    _cachedTotalUserOwes = 0.0;
    _isLoading = false;
    _isSaving = false;
    _errorMessage = null;
    notifyListeners();
  }

  String _scopedPrefsKey(String base) {
    final uid = currentUserId;
    return uid != null ? '${base}_$uid' : base;
  }

  @visibleForTesting
  void setMockData({
    List<SplitExpenseModel>? splitExpenses,
    List<ProfileModel>? profiles,
    List<ProfileModel>? customProfiles,
    String? mockUserId,
  }) {
    if (splitExpenses != null) _splitExpenses = splitExpenses;
    if (profiles != null) _remoteProfiles = profiles;
    if (customProfiles != null) _customProfiles = customProfiles;
    if (mockUserId != null) _mockUserId = mockUserId;
    _invalidateProfilesCache();
    _partnerBalanceCache = null;
    _partnerBalanceCacheUserId = null;
    _payerSplitsByDescCache = null;
  }

  /// Display name of the currently signed-in user (name from metadata, or email prefix, or 'You').
  String get currentUserDisplayName {
    final user = _authService.currentUser;
    final name = user?.userMetadata?['name'] as String?;
    if (name != null && name.trim().isNotEmpty) return name.trim();
    final email = user?.email ?? '';
    return email.isNotEmpty ? email.split('@').first : 'You';
  }

  // ── Computed Balances & Lookup Indexes ─────────────────────────────

  Map<String, PartnerBalanceSummary>? _partnerBalanceCache;
  Map<String, List<SplitExpenseModel>>? _payerSplitsByDescCache;
  String? _partnerBalanceCacheUserId;
  double _cachedTotalOwedToUser = 0.0;
  double _cachedTotalUserOwes = 0.0;

  @override
  void notifyListeners() {
    _stateVersion++;
    _partnerBalanceCache = null;
    _partnerBalanceCacheUserId = null;
    _payerSplitsByDescCache = null;
    super.notifyListeners();
  }

  Map<String, List<SplitExpenseModel>> _ensurePayerSplitsIndex() {
    final cached = _payerSplitsByDescCache;
    if (cached != null) return cached;
    final index = <String, List<SplitExpenseModel>>{};
    for (final s in _splitExpenses) {
      final key = '${s.payerId}:${s.description.trim().toLowerCase()}';
      index.putIfAbsent(key, () => <SplitExpenseModel>[]).add(s);
    }
    _payerSplitsByDescCache = index;
    return index;
  }

  void _ensurePartnerBalanceCache() {
    final uid = currentUserId;
    if (uid == null) {
      _partnerBalanceCache = const {};
      _partnerBalanceCacheUserId = null;
      _cachedTotalOwedToUser = 0.0;
      _cachedTotalUserOwes = 0.0;
      return;
    }
    if (_partnerBalanceCache != null && _partnerBalanceCacheUserId == uid) {
      return;
    }

    final map =
        <
          String,
          ({double owed, double owes, int count, DateTime latestDate})
        >{};
    double totalOwed = 0.0;
    double totalOwes = 0.0;

    for (final s in _splitExpenses) {
      final isPending = s.status == 'pending';
      if (s.payerId == uid && isPending) totalOwed += s.amount;
      if (s.borrowerId == uid && isPending) totalOwes += s.amount;

      if (s.payerId == uid && s.borrowerId != uid) {
        final prev = map[s.borrowerId];
        map[s.borrowerId] = (
          owed: (prev?.owed ?? 0.0) + (isPending ? s.amount : 0.0),
          owes: prev?.owes ?? 0.0,
          count: (prev?.count ?? 0) + 1,
          latestDate: prev == null || s.expenseDate.isAfter(prev.latestDate)
              ? s.expenseDate
              : prev.latestDate,
        );
      } else if (s.borrowerId == uid && s.payerId != uid) {
        final prev = map[s.payerId];
        map[s.payerId] = (
          owed: prev?.owed ?? 0.0,
          owes: (prev?.owes ?? 0.0) + (isPending ? s.amount : 0.0),
          count: (prev?.count ?? 0) + 1,
          latestDate: prev == null || s.expenseDate.isAfter(prev.latestDate)
              ? s.expenseDate
              : prev.latestDate,
        );
      }
    }

    _cachedTotalOwedToUser = totalOwed;
    _cachedTotalUserOwes = totalOwes;
    _partnerBalanceCache = map.map(
      (key, v) => MapEntry(
        key,
        PartnerBalanceSummary(
          owedToUser: v.owed,
          userOwes: v.owes,
          splitCount: v.count,
          latestExpenseDate: v.latestDate,
        ),
      ),
    );
    _partnerBalanceCacheUserId = uid;
  }

  /// Amount others owe the current user (where status == 'pending' and payer == currentUser)
  double get totalOwedToUser {
    _ensurePartnerBalanceCache();
    return _cachedTotalOwedToUser;
  }

  /// Amount current user owes others (where status == 'pending' and borrower == currentUser)
  double get totalUserOwes {
    _ensurePartnerBalanceCache();
    return _cachedTotalUserOwes;
  }

  /// Returns the pre-aggregated balance summary for [partnerId] in O(1) after
  /// a single O(splits) pass per state update.
  PartnerBalanceSummary getPartnerBalance(String partnerId) {
    _ensurePartnerBalanceCache();
    return _partnerBalanceCache![partnerId] ?? const PartnerBalanceSummary();
  }

  /// Returns partner profiles (excluding the current user) ordered so people
  /// with split expenses appear above people without any split expenses,
  /// prioritizing active unsettled balances and most recent split activity.
  List<ProfileModel> get orderedPartnerProfiles {
    final uid = currentUserId;
    final withSplits = <ProfileModel>[];
    final withoutSplits = <ProfileModel>[];
    for (final profile in profiles) {
      if (profile.id == uid) continue;
      if (getPartnerBalance(profile.id).splitCount > 0) {
        withSplits.add(profile);
      } else {
        withoutSplits.add(profile);
      }
    }

    withSplits.sort((a, b) {
      final summaryA = getPartnerBalance(a.id);
      final summaryB = getPartnerBalance(b.id);
      final hasActiveA = summaryA.net.abs() > 0.005;
      final hasActiveB = summaryB.net.abs() > 0.005;
      if (hasActiveA != hasActiveB) {
        return hasActiveA ? -1 : 1;
      }
      final dateA = summaryA.latestExpenseDate;
      final dateB = summaryB.latestExpenseDate;
      if (dateA != null && dateB != null) {
        final cmp = dateB.compareTo(dateA);
        if (cmp != 0) return cmp;
      }
      return 0;
    });

    return [...withSplits, ...withoutSplits];
  }

  /// Net balance (positive = you are owed money, negative = you owe money)
  double get netBalance => totalOwedToUser - totalUserOwes;

  // ── Actions ─────────────────────────────────────────────────────────

  Future<void> loadProfiles({bool forceRefresh = false}) async {
    try {
      _remoteProfiles = await _databaseService.getProfiles(
        forceRefresh: forceRefresh,
      );
      _invalidateProfilesCache();
    } catch (e) {
      _errorMessage = _mapError(e);
    }
    await loadCustomProfiles(forceRefresh: forceRefresh);
    notifyListeners();
  }

  /// Automatically migrates any legacy local custom friends from
  /// `SharedPreferences` into the Supabase `custom_friends` table once per
  /// user. Local keys are only cleared after cloud upsert succeeds so offline
  /// users never lose data on app update.
  Future<void> _migrateLocalCustomFriendsIfNeeded(
    SharedPreferences prefs,
  ) async {
    final uid = currentUserId;
    if (uid == null) return;

    final migratedKey = _scopedPrefsKey('custom_friends_migrated');
    if (prefs.getBool(migratedKey) == true) return;

    final scopedKey = _scopedPrefsKey('custom_friend_profiles');
    final legacyKey = 'custom_friend_profiles';
    final scopedList = prefs.getStringList(scopedKey) ?? const <String>[];
    final legacyList = prefs.getStringList(legacyKey) ?? const <String>[];

    final deduped = <String, ProfileModel>{};
    for (final raw in [...legacyList, ...scopedList]) {
      try {
        final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
        final profile = ProfileModel.fromJson(jsonMap);
        deduped[profile.id] = profile;
      } catch (_) {}
    }

    if (deduped.isEmpty) {
      await prefs.setBool(migratedKey, true);
      return;
    }

    try {
      await _databaseService.upsertCustomFriends(deduped.values.toList());
      await prefs.setBool(migratedKey, true);
      await prefs.remove(scopedKey);
      await prefs.remove(legacyKey);
    } catch (_) {
      // Leave local data intact so the next online launch retries migration.
    }
  }

  Future<void> loadCustomProfiles({bool forceRefresh = false}) async {
    SharedPreferences? prefs;
    try {
      prefs = await _getPrefs();
      await _migrateLocalCustomFriendsIfNeeded(prefs);
    } catch (_) {}

    try {
      final cloudFriends = await _databaseService.getCustomFriends(
        forceRefresh: forceRefresh,
      );
      _customProfiles = List<ProfileModel>.from(cloudFriends);
      _invalidateProfilesCache();
      return;
    } catch (e) {
      _errorMessage = _mapError(e);
    }

    // Offline fallback: read any unmigrated local friends if cloud fetch failed.
    if (prefs != null) {
      try {
        final scopedKey = _scopedPrefsKey('custom_friend_profiles');
        final list =
            prefs.getStringList(scopedKey) ??
            prefs.getStringList('custom_friend_profiles') ??
            const <String>[];
        if (list.isNotEmpty) {
          _customProfiles = list.map((item) {
            final jsonMap = jsonDecode(item) as Map<String, dynamic>;
            return ProfileModel.fromJson(jsonMap);
          }).toList();
          _invalidateProfilesCache();
        }
      } catch (_) {}
    }
  }

  String _generateLocalUuid() {
    // Use Random.secure() to ensure cryptographically random UUIDs.
    final random = Random.secure();
    String hex(int length) => List.generate(
      length,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    return '${hex(8)}-${hex(4)}-4${hex(3)}-${(random.nextInt(4) + 8).toRadixString(16)}${hex(3)}-${hex(12)}';
  }

  Future<ProfileModel> addCustomProfile({
    required String name,
    String? email,
  }) async {
    final trimmedName = name.trim();
    final trimmedEmail = (email != null && email.trim().isNotEmpty)
        ? email.trim()
        : '${trimmedName.toLowerCase().replaceAll(RegExp(r'\s+'), '')}@friend.local';

    final newProfile = ProfileModel(
      id: _generateLocalUuid(),
      name: trimmedName,
      email: trimmedEmail,
    );

    _customProfiles.add(newProfile);
    _invalidateProfilesCache();
    notifyListeners();

    try {
      final saved = await _databaseService.addCustomFriend(newProfile);
      final idx = _customProfiles.indexWhere((p) => p.id == newProfile.id);
      if (idx != -1) {
        _customProfiles[idx] = saved;
        _invalidateProfilesCache();
        notifyListeners();
      }
      return saved;
    } catch (e) {
      _customProfiles.removeWhere((p) => p.id == newProfile.id);
      _invalidateProfilesCache();
      _errorMessage = _mapError(e);
      notifyListeners();
      rethrow;
    }
  }

  Future<bool> updateCustomProfile({
    required String id,
    required String name,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return false;

    final index = _customProfiles.indexWhere((p) => p.id == id);
    if (index == -1) return false;

    final existing = _customProfiles[index];
    final backupSplits = List<SplitExpenseModel>.from(_splitExpenses);
    _customProfiles[index] = ProfileModel(
      id: existing.id,
      email: existing.email,
      name: trimmedName,
    );
    _invalidateProfilesCache();

    // Update cached split expense display names immediately.
    for (var i = 0; i < _splitExpenses.length; i++) {
      final s = _splitExpenses[i];
      if (s.payerId == id || s.borrowerId == id) {
        _splitExpenses[i] = s.copyWith(
          payerName: s.payerId == id ? trimmedName : s.payerName,
          borrowerName: s.borrowerId == id ? trimmedName : s.borrowerName,
        );
      }
    }
    notifyListeners();

    try {
      await _databaseService.updateCustomFriend(id: id, name: trimmedName);
      return true;
    } catch (e) {
      _customProfiles[index] = existing;
      _splitExpenses = backupSplits;
      _invalidateProfilesCache();
      _errorMessage = _mapError(e);
      notifyListeners();
      return false;
    }
  }

  Future<void> deleteCustomProfile(String profileId) async {
    final index = _customProfiles.indexWhere((p) => p.id == profileId);
    if (index == -1) return;

    final backup = _customProfiles[index];
    _customProfiles.removeAt(index);
    _invalidateProfilesCache();
    notifyListeners();

    try {
      await _databaseService.deleteCustomFriend(profileId);
    } catch (e) {
      _customProfiles.insert(index, backup);
      _invalidateProfilesCache();
      _errorMessage = _mapError(e);
      notifyListeners();
    }
  }

  Future<void> loadSplitExpenses({bool forceRefresh = false}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _splitExpenses = List<SplitExpenseModel>.from(
        await _databaseService.getSplitExpenses(forceRefresh: forceRefresh),
      );
    } catch (e) {
      _errorMessage = _mapError(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Resolves a partner profile by [partnerId] from loaded profiles, or builds
  /// a lightweight fallback [ProfileModel] if the profile is not in cache.
  ProfileModel resolvePartnerProfile(
    String partnerId, {
    String? fallbackName,
    String? fallbackEmail,
  }) {
    for (final p in profiles) {
      if (p.id == partnerId) return p;
    }
    return ProfileModel(
      id: partnerId,
      email: fallbackEmail ?? '',
      name: fallbackName,
    );
  }

  Future<bool> addCustomMultipleSplitExpenses({
    required List<Map<String, dynamic>> borrowerSplits,
    required double totalAmount,
    required String description,
    String category = 'General',
    required DateTime expenseDate,
    bool isPayer = true,
    String? payerId,
  }) async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final newSplits = await _databaseService.addCustomMultipleSplitExpenses(
        borrowerSplits: borrowerSplits,
        totalAmount: totalAmount,
        description: description,
        category: category,
        expenseDate: expenseDate,
        isPayer: isPayer,
        payerId: payerId,
      );

      _splitExpenses.insertAll(0, newSplits);
      await _refreshNewPartners(newSplits);
      return true;
    } catch (e) {
      _errorMessage = _mapError(e);
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Returns all sister split expenses belonging to the same overall bill/event.
  List<SplitExpenseModel> getSisterSplits(SplitExpenseModel split) {
    final key = '${split.payerId}:${split.description.trim().toLowerCase()}';
    final candidates = _ensurePayerSplitsIndex()[key] ?? const [];
    final list = candidates.where((s) {
      final sameTotal = (s.totalAmount - split.totalAmount).abs() < 0.05;
      final sameDate =
          s.expenseDate.difference(split.expenseDate).inMinutes.abs() < 5;
      return s.createdBy == split.createdBy && sameTotal && sameDate;
    }).toList();

    if (list.isEmpty || !list.any((s) => s.id == split.id)) {
      return [split];
    }
    return list;
  }

  Future<void> _refreshNewPartners(List<SplitExpenseModel> rows) async {
    final known = {currentUserId, for (final profile in profiles) profile.id};
    if (rows.any(
      (s) => !known.contains(s.payerId) || !known.contains(s.borrowerId),
    )) {
      await loadProfiles(forceRefresh: true);
    }
  }

  bool _ownsAll(List<String> ids) {
    final remaining = ids.toSet();
    if (remaining.isEmpty) return false;
    for (final split in _splitExpenses) {
      if (split.canManage(currentUserId)) remaining.remove(split.id);
    }
    return remaining.isEmpty;
  }

  Future<bool> updateSplitExpenseGroup({
    required List<String> oldSplitIds,
    required List<Map<String, dynamic>> borrowerSplits,
    required double totalAmount,
    required String description,
    String category = 'General',
    required DateTime expenseDate,
    bool isPayer = true,
    String? payerId,
  }) async {
    if (!_ownsAll(oldSplitIds)) return false;
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final oldIdSet = oldSplitIds.toSet();
      final resolvedNewSplits = await _databaseService.replaceSplitExpenseGroup(
        oldSplitIds: oldSplitIds,
        borrowerSplits: borrowerSplits,
        totalAmount: totalAmount,
        description: description,
        category: category,
        expenseDate: expenseDate,
        isPayer: isPayer,
        payerId: payerId,
      );

      _splitExpenses.removeWhere((s) => oldIdSet.contains(s.id));
      _splitExpenses.insertAll(0, resolvedNewSplits);
      await _refreshNewPartners(resolvedNewSplits);
      return true;
    } catch (e) {
      await loadSplitExpenses();
      _errorMessage = _mapError(e);
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<bool> updateSplitExpense({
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
    if (!_ownsAll([id])) return false;
    _isSaving = true;
    _errorMessage = null;

    final index = _splitExpenses.indexWhere((s) => s.id == id);
    SplitExpenseModel? backup;
    if (index != -1) {
      backup = _splitExpenses[index];
      final currentUserId = this.currentUserId;
      final actualPayerId = isPayer
          ? (currentUserId ?? backup.payerId)
          : (payerId ?? currentUserId ?? backup.payerId);
      final actualBorrowerId = isPayer
          ? borrowerId
          : (currentUserId ?? backup.borrowerId);

      _splitExpenses[index] = backup.copyWith(
        payerId: actualPayerId,
        borrowerId: actualBorrowerId,
        amount: amount,
        totalAmount: totalAmount,
        description: description,
        category: category,
        expenseDate: expenseDate,
      );
    }
    notifyListeners();

    try {
      final updatedSplit = await _databaseService.updateSplitExpense(
        id: id,
        borrowerId: borrowerId,
        amount: amount,
        totalAmount: totalAmount,
        description: description,
        category: category,
        expenseDate: expenseDate,
        isPayer: isPayer,
        payerId: payerId,
      );

      if (index != -1) {
        _splitExpenses[index] = updatedSplit;
      }
      return true;
    } catch (e) {
      if (index != -1 && backup != null) {
        _splitExpenses[index] = backup;
      }
      _errorMessage = _mapError(e);
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<void> toggleSettled(
    SplitExpenseModel split, {
    TransactionViewModel? transactionVM,
  }) async {
    final uid = currentUserId;
    final index = _splitExpenses.indexWhere((s) => s.id == split.id);
    if (uid == null || index == -1) return;
    final backup = _splitExpenses[index];
    if (!backup.canSettle(uid) || backup.status != split.status) return;
    split = backup;
    final newStatus = split.status == 'pending' ? 'settled' : 'pending';
    _splitExpenses[index] = split.copyWith(status: newStatus);
    notifyListeners();

    try {
      await _databaseService.updateSplitExpenseStatus(
        id: split.id,
        status: newStatus,
      );

      if (newStatus == 'settled') {
        final isPayer = split.payerId == uid;
        final partnerName = isPayer
            ? split.displayBorrower
            : split.displayPayer;
        final description = isPayer
            ? 'Settlement from $partnerName for ${split.description}'
            : 'Settlement to $partnerName for ${split.description}';

        if (transactionVM != null) {
          await transactionVM.addTransaction(
            amount: split.amount,
            type: isPayer ? 'income' : 'expense',
            category: 'Other',
            description: description,
            paymentMethod: 'upi',
            transactionDate: DateTime.now(),
          );
        } else {
          await _databaseService.addTransaction(
            amount: split.amount,
            type: isPayer ? 'income' : 'expense',
            category: 'Other',
            description: description,
            paymentMethod: 'upi',
            transactionDate: DateTime.now(),
          );
        }
      } else if (newStatus == 'pending' && transactionVM != null) {
        // If split is reverted back to pending, look for and clean up any single settlement transaction
        final isPayer = split.payerId == uid;
        final partnerName = isPayer
            ? split.displayBorrower
            : split.displayPayer;
        final descToMatch = isPayer
            ? 'settlement from $partnerName for ${split.description}'
                  .toLowerCase()
            : 'settlement to $partnerName for ${split.description}'
                  .toLowerCase();

        final matchingTx = transactionVM.transactions
            .cast<TransactionModel?>()
            .firstWhere(
              (t) =>
                  t != null &&
                  (t.description?.toLowerCase() == descToMatch) &&
                  (t.amount - split.amount).abs() < 0.05,
              orElse: () => null,
            );

        if (matchingTx != null) {
          await transactionVM.deleteTransaction(matchingTx.id);
        }
      }
    } catch (e) {
      _splitExpenses[index] = backup;
      _errorMessage = _mapError(e);
      notifyListeners();
    }
  }

  static String extractSplitDescription(String txDesc) =>
      SplitText.extractDescription(txDesc);

  /// Returns the current user's individual financial share for a split expense transaction,
  /// or null if the transaction is not recognized as a split expense.
  double? getUserShareForSplitTransaction(TransactionModel t) {
    final uid = currentUserId;
    if (uid == null) return null;

    final desc = t.description?.trim() ?? '';
    final isExplicitSplit = SplitText.isExplicitSplitDescription(desc);
    final cleanDesc = SplitText.extractDescription(desc).toLowerCase();

    // Fast path via indexed exact-description bucket before falling back.
    final index = _ensurePayerSplitsIndex();
    final exactCandidates = !isExplicitSplit
        ? (index['$uid:$cleanDesc'] ?? const <SplitExpenseModel>[])
        : _splitExpenses;

    // Match candidate splits where the current user was the payer
    final matchingSplits = exactCandidates.where((s) {
      if (s.payerId != uid) return false;
      final sDesc = s.description.trim().toLowerCase();
      final dateDiff = s.expenseDate
          .difference(t.transactionDate)
          .inMinutes
          .abs();
      final amountMatch = (s.totalAmount - t.amount).abs() < 0.05;
      final sameDay =
          s.expenseDate.year == t.transactionDate.year &&
          s.expenseDate.month == t.transactionDate.month &&
          s.expenseDate.day == t.transactionDate.day;

      if (!isExplicitSplit) {
        // Non-split personal expenses must not be matched loosely by substring
        // or across unrelated dates.
        return sDesc == cleanDesc &&
            amountMatch &&
            (dateDiff < 1440 || sameDay);
      }

      final descMatch =
          sDesc == cleanDesc ||
          (cleanDesc.isNotEmpty && sDesc.contains(cleanDesc)) ||
          (desc.isNotEmpty && desc.toLowerCase().contains(sDesc));
      if (!descMatch) return false;

      return (dateDiff < 1440 || sameDay) || (amountMatch && dateDiff < 10080);
    }).toList();

    if (matchingSplits.isEmpty) {
      return isExplicitSplit ? t.amount : null;
    }

    // Sort candidates to pick the one closest in amount and time
    matchingSplits.sort((a, b) {
      final amountDiffA = (a.totalAmount - t.amount).abs();
      final amountDiffB = (b.totalAmount - t.amount).abs();
      if ((amountDiffA - amountDiffB).abs() > 0.05) {
        return amountDiffA.compareTo(amountDiffB);
      }
      final dateDiffA = a.expenseDate
          .difference(t.transactionDate)
          .inMinutes
          .abs();
      final dateDiffB = b.expenseDate
          .difference(t.transactionDate)
          .inMinutes
          .abs();
      return dateDiffA.compareTo(dateDiffB);
    });

    final targetSplit = matchingSplits.first;
    final sisterSplits = getSisterSplits(targetSplit);

    // Sum all portions owed by other participants
    final othersShare = sisterSplits
        .where((s) => s.borrowerId != uid)
        .fold(0.0, (sum, s) => sum + s.amount);

    final rawMyShare = targetSplit.totalAmount - othersShare;
    final myShare = rawMyShare < 0.0
        ? 0.0
        : (rawMyShare > targetSplit.totalAmount
              ? targetSplit.totalAmount
              : rawMyShare);

    return double.parse(myShare.toStringAsFixed(2));
  }

  /// Returns synthetic transaction models for shared expenses where other users were the payer
  /// and the current user is the borrower, matching the given filter criteria.
  List<TransactionModel> getBorrowerSplitTransactions({
    String? type,
    List<String>? categories,
    String? paymentMethod,
    DateTime? startDate,
    DateTime? endDate,
    String? searchQuery,
    List<TransactionModel>? existingTransactions,
  }) {
    final uid = currentUserId;
    if (uid == null) return [];

    // Borrower splits are split obligations ("You Owe"), not direct paid expenses or income.
    // They are only included when viewing all transactions (type == null) or filtering by 'split' / 'you_owe'.
    if (type != null &&
        type.toLowerCase() != 'split' &&
        type.toLowerCase() != 'you_owe') {
      return [];
    }

    final query = (searchQuery ?? '').trim().toLowerCase();
    final results = <TransactionModel>[];

    for (final s in _splitExpenses) {
      if (s.borrowerId != uid || s.payerId == uid || s.amount <= 0) {
        continue;
      }

      // Check date boundaries
      if (startDate != null && s.expenseDate.isBefore(startDate)) continue;
      if (endDate != null && s.expenseDate.isAfter(endDate)) continue;

      // Check category filters
      if (categories != null && categories.isNotEmpty) {
        final matchesCat = categories.any(
          (c) => c.trim().toLowerCase() == s.category.trim().toLowerCase(),
        );
        if (!matchesCat) continue;
      }

      // Check payment method
      if (paymentMethod != null &&
          paymentMethod.isNotEmpty &&
          paymentMethod != 'upi' &&
          paymentMethod != 'split') {
        continue;
      }

      String payerName = s.displayPayer;
      if (payerName == 'User') {
        final profile = profiles.cast<ProfileModel?>().firstWhere(
          (p) => p != null && p.id == s.payerId,
          orElse: () => null,
        );
        if (profile != null && profile.displayName.isNotEmpty) {
          payerName = profile.displayName;
        }
      }
      final cleanDesc = s.description.trim();
      final txDesc = cleanDesc.toLowerCase().startsWith('split:')
          ? cleanDesc
          : 'Split: $cleanDesc';

      // Check search query
      if (query.isNotEmpty) {
        final matchesDesc = txDesc.toLowerCase().contains(query);
        final matchesPayer = payerName.toLowerCase().contains(query);
        final matchesCat = s.category.toLowerCase().contains(query);
        final matchesAmount = s.amount.toString().contains(query);
        if (!matchesDesc && !matchesPayer && !matchesCat && !matchesAmount) {
          continue;
        }
      }

      // Check if already represented in personal transactions (defensive safeguard)
      if (existingTransactions != null) {
        final sDesc = SplitText.extractDescription(s.description).toLowerCase();
        final alreadyExists = existingTransactions.any((t) {
          if (t.type != 'expense') return false;
          final rawDesc = (t.description ?? '').trim();
          final descLower = rawDesc.toLowerCase();
          if (descLower.startsWith('settlement') ||
              descLower.startsWith('split settlement')) {
            return false;
          }
          if (!SplitText.isExplicitSplitDescription(rawDesc)) {
            return false;
          }
          final tDesc = SplitText.extractDescription(rawDesc).toLowerCase();
          final matchesDesc = tDesc == sDesc;
          final matchesAmount = (t.amount - s.amount).abs() < 0.05;
          final matchesDate =
              s.expenseDate.difference(t.transactionDate).inMinutes.abs() < 120;
          return matchesDesc && matchesAmount && matchesDate;
        });
        if (alreadyExists) continue;
      }

      results.add(
        TransactionModel(
          id: 'split_borrower_${s.id}',
          userId: uid,
          amount: s.amount,
          type: 'expense',
          category: s.category.trim().isEmpty ? 'General' : s.category,
          description: txDesc,
          paymentMethod: 'upi',
          transactionDate: s.expenseDate,
          createdAt: s.createdAt,
        ),
      );
    }

    return results;
  }

  /// Transforms raw transactions for personal spending analytics:
  /// 1. Split expenses where the user was the payer are adjusted to reflect only the user's out-of-pocket share (total - borrowers' shares).
  /// 2. If the user's share is 0 (e.g. paid on behalf of a partner), it is omitted from expense calculations.
  /// 3. Split expenses added by other users where the current user is a borrower are included under their category (e.g. 'Food').
  /// 4. Settlement reimbursements received from friends ('Settlement from ...') are excluded from income.
  /// 5. Settlements paid to friends ('Settlement to ...') are excluded from expenses to prevent double-counting with borrower split expenses.
  List<TransactionModel> transformTransactionsForAnalytics(
    List<TransactionModel> transactions, {
    DateTime? startDate,
    DateTime? endDate,
  }) {
    final adjusted = <TransactionModel>[];

    for (final t in transactions) {
      final descLower = (t.description ?? '').trim().toLowerCase();

      // 1. Settlement reimbursements from friends are debt repayments, not earned income
      if (t.type == 'income' &&
          (descLower.startsWith('settlement from') ||
              descLower.startsWith('split settlement from'))) {
        continue;
      }

      // 2. Settlements paid to friends are debt payments for shared expenses.
      // Since the underlying borrower split expense is directly included with its true category and date below,
      // settlement payment transactions must be omitted to prevent double-counting.
      if (t.type == 'expense' &&
          (descLower.startsWith('settlement to') ||
              descLower.startsWith('split settlement to'))) {
        continue;
      }

      // 3. Split expenses where user was the payer
      if (t.type == 'expense') {
        final userShare = getUserShareForSplitTransaction(t);
        if (userShare != null) {
          if (userShare > 0) {
            adjusted.add(t.copyWith(amount: userShare));
          }
          // If userShare == 0, omit from personal spending analytics.
          continue;
        }
      }

      // 4. Regular personal transaction
      adjusted.add(t);
    }

    // 5. Include shared expenses where other users were the payer and current user is the borrower
    final borrowerSplits = getBorrowerSplitTransactions(
      startDate: startDate,
      endDate: endDate,
      existingTransactions: transactions,
    );
    adjusted.addAll(borrowerSplits);

    return adjusted;
  }

  /// Calculates the net amount for a pre-filtered list of transactions (such as
  /// a single day's feed group) using only the current user's individual share:
  /// - Payer split expenses use [getUserShareForSplitTransaction] instead of the full bill.
  /// - Borrower split obligations (`split_borrower_*`) count as the user's expense share.
  /// - Settlement reimbursements/repayments are excluded to avoid double-counting.
  double calculateNetAmountForTransactions(
    List<TransactionModel> transactions,
  ) {
    double net = 0;

    for (final t in transactions) {
      final descLower = (t.description ?? '').trim().toLowerCase();

      if (t.type == 'income') {
        if (descLower.startsWith('settlement from') ||
            descLower.startsWith('split settlement from')) {
          continue;
        }
        net += t.amount;
      } else if (t.id.startsWith('split_borrower_')) {
        net -= t.amount;
      } else {
        if (descLower.startsWith('settlement to') ||
            descLower.startsWith('split settlement to')) {
          continue;
        }
        final userShare = getUserShareForSplitTransaction(t);
        net -= userShare ?? t.amount;
      }
    }

    return net;
  }

  Future<void> deleteSplitExpense(
    String id, {
    TransactionViewModel? transactionVM,
  }) async {
    if (!_ownsAll([id])) return;
    final index = _splitExpenses.indexWhere((s) => s.id == id);
    if (index == -1) return;

    final backup = _splitExpenses[index];
    _splitExpenses.removeAt(index);
    notifyListeners();

    try {
      await _databaseService.deleteSplitExpense(id);

      final uid = currentUserId;
      if (uid != null && backup.payerId == uid && transactionVM != null) {
        // Check if other splits with the same description and date still exist
        final otherSplitsExist = _splitExpenses.any(
          (s) =>
              s.payerId == uid &&
              s.description.toLowerCase() == backup.description.toLowerCase() &&
              s.expenseDate.difference(backup.expenseDate).inMinutes.abs() < 5,
        );

        if (!otherSplitsExist) {
          final txList = transactionVM.transactions;
          final cleanDesc = backup.description.trim().toLowerCase();
          final matchingTx = txList.cast<TransactionModel?>().firstWhere(
            (t) =>
                t != null &&
                t.type == 'expense' &&
                ((t.description?.trim().toLowerCase() == 'split: $cleanDesc') ||
                    (t.description?.trim().toLowerCase().startsWith(
                          'split: $cleanDesc',
                        ) ??
                        false) ||
                    (t.description?.trim().toLowerCase() == cleanDesc)) &&
                (t.transactionDate
                            .difference(backup.expenseDate)
                            .inMinutes
                            .abs() <
                        120 ||
                    (t.amount - backup.totalAmount).abs() < 0.05),
            orElse: () => null,
          );

          if (matchingTx != null) {
            await transactionVM.deleteTransaction(matchingTx.id);
          }
        }
      }
    } catch (e) {
      _splitExpenses.insert(index, backup);
      _errorMessage = _mapError(e);
      notifyListeners();
    }
  }

  /// Batch-deletes multiple sister split expenses in a single round-trip and
  /// removes the matching personal transaction when the user was the payer.
  Future<void> deleteSplitExpenseGroup(
    List<String> ids, {
    TransactionViewModel? transactionVM,
  }) async {
    if (!_ownsAll(ids)) return;
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    final backupList = _splitExpenses
        .where((s) => idSet.contains(s.id))
        .toList();
    if (backupList.isEmpty) return;

    _splitExpenses.removeWhere((s) => idSet.contains(s.id));
    notifyListeners();

    try {
      await _databaseService.deleteSplitExpenses(ids);

      final uid = currentUserId;
      final sample = backupList.first;
      if (uid != null && sample.payerId == uid && transactionVM != null) {
        final otherSplitsExist = _splitExpenses.any(
          (s) =>
              s.payerId == uid &&
              s.description.toLowerCase() == sample.description.toLowerCase() &&
              s.expenseDate.difference(sample.expenseDate).inMinutes.abs() < 5,
        );
        if (!otherSplitsExist) {
          final matchingTx = transactionVM.findMatchingSplitTransaction(
            description: sample.description,
            expenseDate: sample.expenseDate,
            totalAmount: sample.totalAmount,
          );
          if (matchingTx != null) {
            await transactionVM.deleteTransaction(matchingTx.id);
          }
        }
      }
    } catch (e) {
      _splitExpenses.insertAll(0, backupList);
      _errorMessage = _mapError(e);
      notifyListeners();
    }
  }

  Future<void> deleteSplitsForTransaction(TransactionModel transaction) async {
    final uid = currentUserId;
    if (uid == null) return;
    final splitDesc = extractSplitDescription(transaction.description ?? '');
    if (splitDesc.isEmpty) return;

    final matchingSplits = _splitExpenses.where((s) {
      if (!s.canManage(uid)) return false;
      final matchesUser = s.payerId == uid || s.borrowerId == uid;
      final matchesDesc =
          s.description.trim().toLowerCase() == splitDesc.toLowerCase() ||
          (transaction.description?.toLowerCase().contains(
                s.description.toLowerCase(),
              ) ??
              false);
      final matchesDate =
          s.expenseDate
              .difference(transaction.transactionDate)
              .inMinutes
              .abs() <
          120;
      final matchesAmount = (s.totalAmount - transaction.amount).abs() < 0.05;
      return matchesUser && matchesDesc && (matchesDate || matchesAmount);
    }).toList();

    if (matchingSplits.isNotEmpty) {
      await deleteSplitExpenseGroup(matchingSplits.map((s) => s.id).toList());
    }
  }

  Future<void> updateSplitsForTransaction(
    TransactionModel transaction, {
    TransactionModel? previousTransaction,
  }) async {
    final uid = currentUserId;
    if (uid == null) return;
    final matchSource = previousTransaction ?? transaction;
    final matchSplitDesc = extractSplitDescription(
      matchSource.description ?? '',
    );
    if (matchSplitDesc.isEmpty) return;

    final updatedSplitDesc = extractSplitDescription(
      transaction.description ?? '',
    );

    final matchingSplits = _splitExpenses.where((s) {
      if (!s.canManage(uid)) return false;
      final matchesUser = s.payerId == uid;
      final matchesDesc =
          s.description.trim().toLowerCase() == matchSplitDesc.toLowerCase() ||
          (matchSource.description?.toLowerCase().contains(
                s.description.toLowerCase(),
              ) ??
              false);
      final matchesDate =
          s.expenseDate
              .difference(matchSource.transactionDate)
              .inMinutes
              .abs() <
          120;
      final matchesAmount = (s.totalAmount - matchSource.amount).abs() < 0.05;
      return matchesUser && matchesDesc && (matchesDate || matchesAmount);
    }).toList();

    if (matchingSplits.isEmpty) return;
    await Future.wait(
      matchingSplits.map((s) {
        final double newAmount;
        if (s.totalAmount > 0 && s.amount > 0) {
          final ratio = s.amount / s.totalAmount;
          newAmount = double.parse(
            (transaction.amount * ratio).toStringAsFixed(2),
          );
        } else {
          newAmount = s.amount;
        }

        return updateSplitExpense(
          id: s.id,
          borrowerId: s.borrowerId,
          amount: newAmount,
          totalAmount: transaction.amount,
          description: updatedSplitDesc.isNotEmpty
              ? updatedSplitDesc
              : s.description,
          category: transaction.category,
          expenseDate: transaction.transactionDate,
          isPayer: true,
          payerId: s.payerId,
        );
      }),
    );
  }

  /// Tracks the most recent settlement batch per partner so we can undo specifically those expenses.
  final Map<String, _LastSettlementRecord> _lastSettlementByPartner = {};

  List<SplitExpenseModel> _pendingSplitsWithPartner(String partnerId) {
    final uid = currentUserId;
    if (uid == null) return const [];
    return _splitExpenses.where((s) {
      return s.status == 'pending' &&
          ((s.payerId == uid && s.borrowerId == partnerId) ||
              (s.borrowerId == uid && s.payerId == partnerId));
    }).toList();
  }

  double _netBalanceForSplits(Iterable<SplitExpenseModel> splits, String uid) {
    return splits.fold<double>(
      0,
      (sum, s) => s.payerId == uid ? sum + s.amount : sum - s.amount,
    );
  }

  /// True when there are pending shares with [partnerId] and the current user
  /// is strictly owed money (net balance > 0), including mixed-direction pairs.
  bool canSettleUpWithPartner(String partnerId) {
    final uid = currentUserId;
    if (uid == null) return false;
    final pendingSplits = _pendingSplitsWithPartner(partnerId);
    if (pendingSplits.isEmpty) return false;
    return _netBalanceForSplits(pendingSplits, uid) > 0.005;
  }

  bool canUndoSettleUp(String partnerId) {
    final uid = currentUserId;
    final ids = _lastSettlementByPartner[partnerId]?.settledSplitIds.toSet();
    if (uid == null || ids == null || ids.isEmpty) return false;
    final matching = _splitExpenses
        .where(
          (s) =>
              ids.contains(s.id) &&
              s.status == 'settled' &&
              ((s.payerId == uid && s.borrowerId == partnerId) ||
                  (s.borrowerId == uid && s.payerId == partnerId)),
        )
        .toList();
    if (matching.length != ids.length) return false;
    return matching.every((s) => s.canSettle(uid)) ||
        _netBalanceForSplits(matching, uid) > 0.005;
  }

  Future<void> settleUpWithPartner(
    String partnerId, {
    String? partnerName,
    TransactionViewModel? transactionVM,
  }) async {
    final uid = currentUserId;
    if (uid == null) return;

    final pendingSplits = _pendingSplitsWithPartner(partnerId);
    if (pendingSplits.isEmpty) return;

    final netBalance = _netBalanceForSplits(pendingSplits, uid);
    // Only the person who has to take money (net creditor) can settle up.
    if (netBalance <= 0.005) return;

    final pendingSplitIds = pendingSplits.map((s) => s.id).toList();

    // Optimistically update status
    for (final s in pendingSplits) {
      final index = _splitExpenses.indexWhere((item) => item.id == s.id);
      if (index != -1) {
        _splitExpenses[index] = s.copyWith(status: 'settled');
      }
    }
    notifyListeners();

    try {
      // Batch-update all pending splits in a single round-trip instead of N sequential calls.
      await _databaseService.updateSplitExpenseStatusBatch(
        ids: pendingSplitIds,
        status: 'settled',
      );

      String? createdTxId;
      // Record a single consolidated personal settlement transaction
      if (netBalance > 0.005) {
        final isIncome = netBalance > 0;
        final amount = netBalance.abs();
        final name = partnerName ?? 'Friend';
        final description = isIncome
            ? 'Settlement from $name'
            : 'Settlement to $name';

        final newTx = await _databaseService.addTransaction(
          amount: amount,
          type: isIncome ? 'income' : 'expense',
          category: 'Other',
          description: description,
          paymentMethod: 'upi',
          transactionDate: DateTime.now(),
        );
        createdTxId = newTx.id;

        if (transactionVM != null) {
          transactionVM.insertCreatedTransaction(newTx);
        }
      }

      // Store record to allow targeted undo of only these settled expenses
      _lastSettlementByPartner[partnerId] = _LastSettlementRecord(
        settledSplitIds: pendingSplitIds,
        createdTransactionId: createdTxId,
      );
      notifyListeners();
    } catch (e) {
      _errorMessage = _mapError(e);
      await loadSplitExpenses();
    }
  }

  Future<void> undoLastSettleUp(
    String partnerId, {
    TransactionViewModel? transactionVM,
  }) async {
    final record = _lastSettlementByPartner[partnerId];
    if (record == null || !canUndoSettleUp(partnerId)) return;

    final targetIds = record.settledSplitIds.toSet();

    // Optimistically revert only the split expenses from this specific settlement
    for (var i = 0; i < _splitExpenses.length; i++) {
      if (targetIds.contains(_splitExpenses[i].id)) {
        _splitExpenses[i] = _splitExpenses[i].copyWith(status: 'pending');
      }
    }
    notifyListeners();

    try {
      await _databaseService.updateSplitExpenseStatusBatch(
        ids: record.settledSplitIds,
        status: 'pending',
      );

      // Clean up the created personal settlement transaction
      if (record.createdTransactionId != null) {
        if (transactionVM != null) {
          await transactionVM.deleteTransaction(record.createdTransactionId!);
        } else {
          await _databaseService.deleteTransaction(
            record.createdTransactionId!,
          );
        }
      }

      _lastSettlementByPartner.remove(partnerId);
      notifyListeners();
    } catch (e) {
      _errorMessage = _mapError(e);
      await loadSplitExpenses();
    }
  }

  Future<void> loadHiddenFriends() async {
    try {
      final prefs = await _getPrefs();
      final key = _scopedPrefsKey('hidden_friend_ids');
      final list =
          prefs.getStringList(key) ??
          prefs.getStringList('hidden_friend_ids') ??
          [];
      _hiddenFriendIds = list.toSet();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> toggleHideFriend(String friendId) async {
    if (_hiddenFriendIds.contains(friendId)) {
      _hiddenFriendIds.remove(friendId);
    } else {
      _hiddenFriendIds.add(friendId);
    }
    notifyListeners();

    try {
      final prefs = await _getPrefs();
      await prefs.setStringList(
        _scopedPrefsKey('hidden_friend_ids'),
        _hiddenFriendIds.toList(),
      );
    } catch (_) {}
  }

  String _mapError(Object error) {
    if (error is AppException) {
      return error.message;
    }
    return 'Something went wrong. Please try again.';
  }
}

/// Internal helper model to track the most recent settlement for a partner to enable targeted undo.
class _LastSettlementRecord {
  final List<String> settledSplitIds;
  final String? createdTransactionId;

  _LastSettlementRecord({
    required this.settledSplitIds,
    this.createdTransactionId,
  });
}
