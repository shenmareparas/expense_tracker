# Expense Tracker Workspace Rules & Agent Guidelines

Welcome to the **Expense Tracker** project! This file serves as the workspace-level rules and guidelines for AI agents working on this codebase. These instructions are automatically discovered and loaded.

---

## Project Architecture & Tech Stack

This project is built using a clean, modern **MVVM (Model-View-ViewModel) + Service** architecture in Flutter, backed by **Supabase** and powered by the **Provider** package for state management.

### Key Directory Structure:

- `lib/app/`: Application bootstrap (`MyApp`, `MultiProvider`), routing, and `SupabaseConfig` initialization.
- `lib/models/`: Immutable domain data models with `fromJson`, `toJson`, `copyWith`, `==`, and `hashCode`.
- `lib/services/`: Singleton data/auth services (`AuthService`, `DatabaseService`) that are the **only** layer allowed to import `supabase_flutter` or make network calls.
- `lib/viewmodels/`: ViewModels implementing `ChangeNotifier`. **All business logic lives here.** Consume services; expose state + actions to the UI.
- `lib/views/`: UI Layer (Screens & Page-specific layouts). May only access ViewModels via `Provider`/`Consumer`. **Must never import `supabase_flutter`, `DatabaseService`, or `AuthService` directly.**
- `lib/widgets/`: Reusable, pure-UI components (e.g. `RoundedDismissible`, `TopToastWidget`, `MathOperationsBar`, `AppDropdownButton`).
- `lib/utils/`: Pure helpers -- formatting (`DateFormatter`, `CurrencyFormatter`), math parsing (`MathEvaluator`), split math (`SplitCalculator`), split/settlement description parsing (`SplitText`), typed exceptions (`AppException` hierarchy), haptics (`AppHaptics`).

---

## MVVM Compliance Rules (CRITICAL -- enforce on every change)

1. **Views -> ViewModels only**: Views read state via `Consumer<T>` or `context.watch<T>()` and trigger actions via `context.read<T>()`. Views must **never** call `DatabaseService`, `AuthService`, or any Supabase SDK directly.
2. **ViewModels -> Services only**: ViewModels call `DatabaseService.instance` and `AuthService.instance`. They must not import `supabase_flutter` directly. Auth identity reads (current user id, name, email) must go through `AuthService.instance.currentUser`.
3. **Services -> SDK only**: Services encapsulate all PostgREST queries, Auth calls, error mapping, and caching. They return typed domain models or throw typed `AppException` subclasses.
4. **Models are pure Dart**: No Flutter imports, no service calls, no state. Display-only computed getters (e.g., `displayName`) that derive from model fields are acceptable.

> **Fully enforced and audited as of 2026-12-23**: `split_viewmodel.dart`, `add_split_page.dart`, `auth_viewmodel.dart`, and `export_pdf_bottom_sheet.dart` have zero direct `supabase_flutter` or Service imports. `PdfExportService.viewPdf()` returns `PdfViewResult` and `sharePdf()` returns `PdfShareResult`, keeping plugin types out of ViewModels. `SplitText` and `TransactionModel` split/settlement getters remove `TransactionTile`'s static import from `SplitViewModel` and centralize `'split:'` / `'split_borrower_'` logic. `AppHaptics` is decoupled via a static `AppHaptics.enabled` flag synchronized by `ThemeViewModel`. `SplitCalculator` centralizes all 6 split modes' pure-Dart math. `AuthGate` uses a single `authStateChanges` subscription driving both auth routing and sign-out ViewModel resets (`TransactionViewModel`, `CategoryViewModel`, `SplitViewModel`). `DatabaseService` uses explicit column lists (including `_splitExpenseColumns`), a bounded 5-entry LRU transaction cache, `Completer` dedup guarded by `!forceRefresh`, `Future.wait` profile+custom-friend enrichment, `.eq('user_id', userId)` on `getCategories()`, and atomic `SECURITY INVOKER` RPCs (`reorder_categories`, `replace_split_group`). `TransactionViewModel.updateTransaction` re-sorts on date changes and invalidates analytics snapshots, while `AddTransactionPage` only invokes `splitVM.updateSplitsForTransaction` when `isPayerSplit`. `SplitViewModel` indexes payer splits by normalized description, uses batch delete in `deleteSplitsForTransaction`, parallelizes `updateSplitsForTransaction`, and inserts `newTx` directly via `insertCreatedTransaction`. `AnalyticsPage` short-circuits when `!isActive` and parallelizes refreshes via `Future.wait`. `RoundedDismissible` isolates drag progress with `ValueNotifier`. Forms scope keystroke rebuilds with `ListenableBuilder` via shared `HeroAmountInputCard`/`StickySubmitBar`.

---

## Shared Expenses & Integration Architecture

- **Friends Feed**: Main Split screen (`SplitPage`) displays:
  - **Overall Balance Hero Card**: Styled with an adaptive brand gradient that harmonizes with the theme's active primary color (`Color.alphaBlend` over deep obsidian in dark mode, primary indigo in light mode, `28px` corner radius), top header with frosted status pill, 500ms rolling number animation (`TweenAnimationBuilder<double>` with `FontFeature.tabularFigures()`), dynamic live visual split balance ratio bar (green vs red proportion segments), and frosted breakdown sub-cards for "You are owed" and "You owe".
  - User-wise grouped Friends list with balance indicators ("owes you ₹X", "you owe ₹Y", "settled up").
  - **Priority Ordering**: Partners with active or settled split expenses appear above people without split expenses via `SplitViewModel.orderedPartnerProfiles` (prioritizing active unsettled balances and most recent split activity), used in `AddSplitPage` (`SplitPartnerPickerSheet`) and `SplitPage`. Inside `SplitPage`'s `ACTIVE BALANCES` group, partners are additionally sorted by net balance descending (`owes you` most at the top down to `you owe` most at the bottom, breaking ties by most recent expense date then name).
  - **Transactions AppBar**: PDF statement export lives exclusively in **Settings → Data & Export → Export Statement (PDF)** (removed from the Transactions AppBar for a cleaner header). The Cashflow summary card has been removed from the Transactions screen to keep the feed focused.
- **Custom Friends Support (Cloud-Synced)**: Users can add unregistered friends via "Add new person" modal on `SplitPage` and `AddSplitPage`.
  - Custom friends are assigned client-generated UUIDs and stored in Supabase `public.custom_friends` (per-user RLS via `(SELECT auth.uid()) = user_id`, no FK from `id` to `auth.users(id)` so client UUIDs and existing `split_expenses` references remain intact).
  - Automatically migrates legacy local friends (`custom_friend_profiles` and `custom_friend_profiles_<uid>`) to the cloud once per user via `SplitViewModel._migrateLocalCustomFriendsIfNeeded()`, clearing local keys and setting `custom_friends_migrated_<uid>` only after upsert succeeds.
  - Merged seamlessly into `SplitViewModel.profiles` (cached `_combinedProfilesCache`) alongside remote Supabase profiles, and enriched into split records inside `DatabaseService._enrichSplitsWithProfiles()`.
  - Can be renamed (`SplitViewModel.updateCustomProfile`, which also refreshes cached split display names) or deleted directly from `UserSplitDetailPage` via the top-right `AppBar` actions.
  - Foreign key constraints on `split_expenses.borrower_id` and `payer_id` to `auth.users(id)` were dropped on Supabase to allow custom friend UUIDs.
- **Edit Split Expense & Multi-Person Group Resolution**: `AddSplitPage` supports editing existing splits (`widget.splitExpense != null`), loading splits and transactions if needed, initializing `_paymentMethod` from the linked personal transaction (`TransactionViewModel.findMatchingSplitTransaction`), capturing `_initialSisterSplitIds` on load, and resolving all sister splits (`SplitViewModel.getSisterSplits`) for the bill to load all sharing participants, their custom amounts/percentages/shares, and who paid. Saving edits updates the entire split group via `SplitViewModel.updateSplitExpenseGroup` (preserving `settled` status when a participant's share amount is unchanged) and syncs with the personal transaction. When editing a linked transaction from `AddTransactionPage`, `previousTransaction` is passed to `SplitViewModel.updateSplitsForTransaction` so all linked splits stay matched and updated even when description, amount, or date change.
- **Friend Detail Screen (`UserSplitDetailPage`)**: Dedicated view for shared expenses timeline with a friend, resolving `currentPartner` dynamically from `SplitViewModel.profiles`, net friend balance summary, custom friend rename and deletion, pull-to-refresh (`forceRefresh: true`), and a unified **Settle Up** confirmation modal.
- **Settle Up Logic**: Both lenders (payers) and debtors (borrowers) can settle up. Settling up resolves all pending split shares between friends:
  - Lender receives money: logs `income` settlement transaction ("Settlement from Friend").
  - Debtor pays back: logs `expense` settlement transaction ("Settlement to Friend").
  - **Cross-User Backend Sync Trigger (`trg_split_expense_settlement`)**: Attached to `split_expenses.status`. Whenever a user settles a shared expense on their device, the `SECURITY DEFINER` trigger automatically generates the counterpart settlement transaction (`income` for the lender, or `expense` for the borrower) under the counterpart user's `user_id` with their profile display name. On status reversal (`pending`), the trigger cleanly removes the generated settlement transaction.
- **Hide / Unhide Friends**: Hide friends via the top-right `AppBar` action on the friend detail screen.
  - Persisted locally via `SharedPreferences` (`hidden_friend_ids_<uid>`, with fallback read from legacy `hidden_friend_ids`).
  - Hidden friends are excluded from the `AddSplitPage` partner dropdown list.
  - Accessible on the main Split screen via a discreet, low-profile `"Show hidden friends (N)"` expand/collapse toggle.
- **Multi-Select Friend Picker Sheet**: `AddSplitPage` features an interactive multi-select bottom sheet with search, checkmark indicators, real-time batch toggling, and a sticky "Done (N selected)" action bar, allowing users to select or deselect multiple friends in a single interaction without the sheet closing on each tap.
- **Keyboard-Responsive Modal Bottom Sheet Architecture**: Modal bottom sheets (`SplitOptionsSheet`, `SplitPartnerPickerSheet`, and `SplitPayerPickerSheet`) follow a responsive layout pattern:
  - Root container specifies `constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88)` (or `0.84` / `0.82`).
  - Top headers and bottom action buttons are pinned outside the scrollable body in a `Column(mainAxisSize: MainAxisSize.min)`.
  - `SplitPartnerPickerSheet` uses a lazy `CustomScrollView` + `SliverList.separated`, keeps its **Done** button anchored at the bottom behind the keyboard, and applies keyboard bottom inset (`MediaQuery.viewInsetsOf(context).bottom`) as a trailing `SliverToBoxAdapter` spacer **only** when `ModalRoute.of(context)?.isCurrent ?? true` (so opening the **Add Person** dialog above the sheet never lifts the sheet or **Done** button).
  - `SplitOptionsSheet` wraps its body with `viewInsets.bottom` padding and text fields include `scrollPadding: const EdgeInsets.only(bottom: 88)` and `textInputAction: TextInputAction.next`.
- **Two-Section Split Form**: `AddSplitPage` divides inputs into **Transaction Details** (Amount, Description, Category, Date & Time) and **Split Details** (Split With, Who Paid, Split Mode). Saving is disabled until all required fields are valid.
- **Overhauled Split Options Sheet (`SplitOptionsSheet`) & Six Split Modes**: Flat M3 tonal chrome with drag handle, total bill header, live `AvatarColors` multi-segment allocation bar, compact side-by-side quick preset cards (`You owe full`, `They owe full`), unified 4-mode segmented control (`Equal`, `Exact`, `Percent`, `Shares`), live local inclusion/mode state sync (prevents stale displays when toggling inside `showModalBottomSheet`), rounded member card rows with last-member guard, and pinned footer allocation warning:
  - `equally` (`=`): Member checkboxes with live per-person share and percentage preview.
  - `youOweFull`: Partner paid full bill; user owes entire amount (displays summary card).
  - `partnerOwesFull`: User paid full bill; partner(s) owe entire amount (displays summary card).
  - `exactAmounts` (`₹`): Persistent numeric text fields per member with `HeroStatusPill` and `Fill evenly` quick action.
  - `percentages` (`%`): Persistent percentage text fields per member with computed monetary preview, `HeroStatusPill`, and `Split 100%` quick action.
  - `shares` (`1:2`): Tactile `+` and `−` pill steppers with live ratio fraction and monetary preview.
- **Transactions & Analytics Integration**: Split expenses in Analytics are processed via `SplitViewModel.transformTransactionsForAnalytics()`, calculating strictly the current user's individual financial share for the category (e.g. Food) rather than the whole bill amount, automatically including splits created by other users where the current user is a borrower, omitting 0-share partner-only splits, and excluding split settlement repayments from earned income. `getUserShareForSplitTransaction()` guards non-`Split:` personal expenses with exact description, total amount, and 24-hour/same-day matching (and requires 24-hour/same-day or 7-day amount proximity for explicit `Split:` entries) so unrelated personal expenses are never adjusted by older splits. On the Transactions feed (`TransactionListView`), daily header subtotals use `SplitViewModel.calculateNetAmountForTransactions()` so each day shows only the current user's personal share (using `getUserShareForSplitTransaction()` for payer splits, including borrower split shares, and excluding `Settlement from`/`Settlement to` entries to prevent double-counting); individual transaction row tiles continue to show the out-of-pocket amount paid.
- **Borrower Split Feed Integration & Shared Obligation Styling**: Borrower split records (where another user paid and the current user owes money) are displayed in `TransactionListView` via `Consumer2<TransactionViewModel, SplitViewModel>` and `SplitViewModel.getBorrowerSplitTransactions()`. Because the money was not paid out-of-pocket yet, these items are styled distinctly from standard paid expenses:
  - Borrower splits render the amber/orange `Icons.call_split_rounded` split icon in an amber/orange tinted container (or grey `Icons.check_circle_outline_rounded` when settled). Payer split expenses (`Split: ...`) also render the `Icons.call_split_rounded` split icon but in red like standard expenses since the money was paid out-of-pocket.
  - Trailing column displaying a `[ You Owe ]` badge (or `[ Settled ]`) without a minus sign (`-`), rendered in amber/orange (`₹XX.XX`).
  - Subtitle format: `${category} • ${payer} paid ₹${totalAmount}` to clearly state who paid the bill (the title omits the partner name to avoid redundancy with the subtitle).
  - Tapping opens `AddSplitPage` in edit mode; swiping provides a confirmation dialog ("Delete Split Expense") and calls `SplitViewModel.deleteSplitExpense`.
- **Swipe Gestures (`RoundedDismissible`)**: All swipeable transaction and split cards use `lib/widgets/rounded_dismissible.dart` (`ClipRRect` + `Stack` + `Positioned.fill` 1px-inset backdrop) to eliminate white corner wedges and border bleed, with drag-progress icon fade/slide/scale animations and a threshold haptic tick (`AppHaptics.selectionClick`):
  - **Settings Toggle**: Users can enable or disable swipe gestures under **Settings → Preferences → Swipe Gestures** (default `true`, persisted via `ThemeViewModel.swipeGesturesEnabled` / `SharedPreferences` key `'swipe_gestures_enabled'`). `RoundedDismissible` exposes an `enabled` boolean parameter (default `true`) that omits the `Dismissible` wrapper and returns the padded child when `false`, keeping the widget pure-UI; both `TransactionListView` and `UserSplitDetailPage` pass `context.select<ThemeViewModel, bool>((vm) => vm.swipeGesturesEnabled)`.
  - **Swipe Left (`endToStart`)**: Delete with `showAppConfirmDialog` confirmation.
  - **Swipe Right (`startToEnd`) on regular personal transactions**: Duplicate for Today (`TransactionViewModel.duplicateTransactionForToday`) with confirmation dialog and `UNDO` snackbar. Disabled on payer `Split:` personal transactions to avoid orphaned headers.
  - **Swipe Right (`startToEnd`) on borrower split tiles (`TransactionListView`) & split tiles (`UserSplitDetailPage`)**: Mark as Settled / Mark as Pending (`SplitViewModel.toggleSettled`) with confirmation dialog (green check when pending, amber undo when settled).
- **Transaction Type Filter - Split & Unified Filter/Export Sheets**: `filter_bottom_sheet.dart` and `export_pdf_bottom_sheet.dart` share a unified Material 3 layout matching `AddTransactionPage`:
  - `primaryContainer` icon badge header with `Divider(height: 20)` and uppercase micro-labels (`TRANSACTION TYPE`, `PAYMENT METHOD`, `CATEGORY`, `DATE RANGE`).
  - `SegmentedButton` controls for **Transaction Type** (`All`, `Expense`, `Income`, `Split`) and **Payment Method** (`All`, `UPI`, `Cash`) styled with `AppSemanticColors` (`semantics.expense`, `semantics.income`, `semantics.upi`, `semantics.cash`, `semantics.cardBorder`).
  - Compact single-row horizontal `SingleChildScrollView` of stadium `ChoiceChip`s (`visualDensity: VisualDensity.compact`, `showCheckmark: false`) for **Category** with an `All` chip and `Clear (N)` action.
  - Shared `DateRangeSelector` and `buildDateRangePickerField` widgets (exported from `filter_bottom_sheet.dart`) placed at the bottom of both sheets; `export_pdf_bottom_sheet.dart` defaults to **Last 7 Days** (`today - 6 days` through `today 23:59:59`).
  - Filtering by `Expense` excludes unpaid borrower split obligations.
  - Filtering by `Split` displays expense categories, queries `DatabaseService.getTransactions()` using `description ILIKE 'split:%'` for payer split transactions, and combines them with borrower split obligations (`getBorrowerSplitTransactions()`).
  - Supported identically in `export_pdf_bottom_sheet.dart` for PDF statement exports (including borrower splits via `extraBorrowerSplits`).
- **Keyboard-Stable FABs**: Both `Scaffold`s hosting a `floatingActionButton` (`HomePage` and `ManageCategoriesPage`) set `resizeToAvoidBottomInset: false` so FABs remain anchored at the bottom behind dialogs and keyboards instead of jumping up when a dialog opens the soft keyboard.
- **Bidirectional Split & Personal Transaction Sync**:
  - Editing or deleting a split expense from `AddSplitPage` or `UserSplitDetailPage` automatically updates or deletes the corresponding personal transaction.
  - Editing or deleting a split transaction from `AddTransactionPage` or `TransactionListView` automatically updates or deletes the corresponding split expense in `SplitViewModel`.
  - Tapping a split transaction from the personal transactions list automatically navigates to `AddSplitPage` in edit mode for seamless management.
  - Both `AddSplitPage` and `AddTransactionPage` provide a top-bar Delete action with confirmation when editing existing records.
- **Unified Screen AppBar Styling**: Clean solid AppBar backgrounds (matching `ThemeData.appBarTheme` and scaffold background) across `AddTransactionPage`, `AddSplitPage`, and `UserSplitDetailPage` without `extendBodyBehindAppBar` gradients.
- **Amount Field Focus (`AddTransactionPage`)**: The amount `TextField` uses `autofocus: false` so opening the Add Transaction screen does not auto-open the keyboard; users tap the amount area (`_amountFocusNode.requestFocus()`) to enter an amount.
- **App Version**: `pubspec.yaml` (`version: 1.2.0+4`) and `SettingsPage` (`'Expense Tracker v1.2.0'`) are kept in sync at `1.2.0`.

---

## Caching & Concurrency Strategy (`DatabaseService`)

- **Differentiated TTL Configuration**: Each cache type uses a TTL sized to how often it changes:
  - `_transactionCacheTtl = Duration(minutes: 2)` -- transactions mutate frequently
  - `_splitCacheTtl = Duration(minutes: 2)` -- splits change with settle-ups
  - `_profilesCacheTtl = Duration(minutes: 10)` -- profiles rarely change
  - `_categoryCacheTtl = Duration(minutes: 15)` -- categories almost never change
- **Bounded LRU Transaction Cache**: The transaction cache holds up to 5 filter keys (`_maxTransactionCacheEntries = 5`) in a recency-ordered map keyed by query filters (`type`, `categories` list, `paymentMethod`, `startDate`, `endDate`, `limit`, `offset`) so Home all-time, Analytics ranges, and PDF exports do not evict each other. Force refreshes (`forceRefresh: true`) always write fresh results back into the cache.
- **Invalidation**: All mutation operations (add, edit, delete, reorder, settle up) explicitly call `_invalidateTransactionCache()`, `_invalidateCategoryCache()`, or `_invalidateSplitCache()` to guarantee immediate data updates in the UI.
- **Profiles Cache Reuse**: `getSplitExpenses()`, `addCustomMultipleSplitExpenses()`, and `updateSplitExpense()` share `_enrichSplitsWithProfiles()`, which calls `getProfiles(forceRefresh: false)` to enrich split records, eliminating redundant `SELECT *` round-trips.
- **Batch API Calls**: Two methods reduce N sequential round-trips to a single `inFilter` call:
  - `updateSplitExpenseStatusBatch(ids, status)` -- used by `settleUpWithPartner()` and `undoLastSettleUp()` to update pending/settled splits in one shot.
  - `deleteSplitExpenses(ids)` -- used by `updateSplitExpenseGroup()` and `SplitViewModel.deleteSplitExpenseGroup()` (including `AddSplitPage._confirmDelete`) to delete split records in one shot.
- **Request Deduplication**: Concurrency guards using `_ongoingTransactionFetches` (keyed by `filterKey`), `_ongoingCategoriesFetch`, `_ongoingSplitFetch`, and `_ongoingProfilesFetch` (via the `Completer` pattern) prevent concurrent callers from spawning duplicate identical network requests.
- **Pull-to-Refresh Force Bypass**: Pulling down to refresh on the home feed, split feed (`SplitPage`), or friend detail page (`UserSplitDetailPage`) passes `forceRefresh: true` to bypass TTL caches and pull fresh data from Supabase.
- **Connectivity Pre-Check on Writes**: All write operations in `DatabaseService` call `_executeMutation()` instead of `_execute()`. `_executeMutation` first calls `ConnectivityChecker.isConnected()` (via `connectivity_plus`) and throws `NetworkException` immediately if no interface is active. Read operations use `_execute()` directly since the in-memory cache usually satisfies them without hitting the network.
- **`clearCache()` & ViewModel `reset()`**: `AuthViewModel.signOut()` calls `DatabaseService.clearCache()`, and `AuthGate` listens for signed-in -> signed-out transitions to call `reset()` on `TransactionViewModel`, `CategoryViewModel`, and `SplitViewModel`, preventing cross-user data leakage.
- **SharedPreferences Caching in `SplitViewModel`**: A `_prefs` field is resolved once via `_getPrefs()` (lazy `??=`) and reused across all `SharedPreferences` operations (custom friends, hidden friends), mirroring the pattern already used in `ThemeViewModel`.

---

## Exception Handling & Reliability

To prevent leaking raw database and HTTP network errors directly to the UI, the app enforces a typed exception structure defined in `lib/utils/exceptions.dart`:

- `AppException` (Base exception)
- `UnauthenticatedException` (Thrown when user session is missing or invalid)
- `DataException` (PostgREST or general database issues)
- `AppAuthException` (Authentication credentials/session failure)
- `NetworkException` (Transient SocketExceptions/connectivity failures)

**Rules:**

1. **Service Error Mapping**: `DatabaseService` wraps operations inside a `_execute` helper, utilizing `_mapError` to map exceptions. `AuthService` maps errors using `_throwMappedError` (remapping invalid credential/email messages for sign-in vs invalid verification codes for OTP/recovery flows).
2. **Auth Retries**: The `AuthService` automatically retries operations up to `3` times (`_maxAttempts`) using exponential back-off delays when detecting network-level connectivity failures.
3. **ViewModel Error Display**: ViewModels expose `String? errorMessage`. Views display this via `ScaffoldMessenger` snackbars or inline error widgets. Never display raw exception objects.

---

## Database Schema & PostgREST Operations

All data columns map strictly between remote database fields and Flutter immutable domain models. To ensure data privacy, the Service layer incorporates **defense-in-depth security** by including `user_id` checks on all operations modifying or deleting data.

### 1. `transactions` Table

- `id`: UUID (Primary Key)
- `user_id`: UUID (Foreign Key) - reference to Supabase Auth User ID. Always validate in queries!
- `amount`: Numeric (Decimal transaction value)
- `type`: Text (`'expense'` or `'income'`)
- `category`: Text (Associated category name)
- `description`: Text (Optional)
- `payment_method`: Text (`'upi'` or `'cash'`, default `'upi'`)
- `transaction_date`: Timestamptz (Customized date/time when transaction occurred)
- `created_at`: Timestamptz (Server-side record creation timestamp)

### 2. `categories` Table

- `id`: UUID (Primary Key)
- `user_id`: UUID (Foreign Key)
- `name`: Text (Display label of the category)
- `type`: Text (`'expense'` or `'income'`)
- `order_index`: Integer (Order ranking for reorderable list views)
- `created_at`: Timestamptz

### 3. `split_expenses` Table

- `id`: UUID (Primary Key)
- `payer_id`: UUID (Foreign Key to `profiles.id`)
- `borrower_id`: UUID (Foreign Key to `profiles.id`)
- `amount`: Numeric (Per-person share amount)
- `total_amount`: Numeric (Total bill amount)
- `description`: Text
- `category`: Text (Default `'General'`)
- `status`: Text (`'pending'` or `'settled'`)
- `expense_date`: Timestamptz
- `created_at`: Timestamptz

### 4. `profiles` Table

- `id`: UUID (Primary Key - maps to Supabase Auth User ID)
- `email`: Text
- `name`: Text (Optional display name)
- `created_at`: Timestamptz

### 5. Indexes, RLS, Constraints, RPCs & Trigger Hardening

- **Indexes**: `transactions` on `(user_id, transaction_date DESC)` (`idx_transactions_user_date`), `split_expenses` on `(payer_id, expense_date DESC)` (`idx_split_expenses_payer_date`) and `(borrower_id, expense_date DESC)` (`idx_split_expenses_borrower_date`), `custom_friends` on `(user_id, name)` (`idx_custom_friends_user_name`), and `categories` on `(user_id, order_index)` (`idx_categories_user_order`).
- **RLS Optimization & Security**: All `profiles`, `transactions`, `categories`, `custom_friends`, and `split_expenses` policies wrap `auth.uid()` and `auth.jwt()` in `(SELECT ...)` for single-initplan evaluation, exclude anonymous JWTs (`COALESCE(((SELECT auth.jwt())->>'is_anonymous')::boolean, false) = false`), and include `WITH CHECK` on all `UPDATE` policies. All table grants are revoked from `anon`, and `TRUNCATE, TRIGGER, REFERENCES` are revoked from `authenticated`.
- **Integrity Constraints**: `transactions` enforces `amount > 0` and `payment_method IN ('upi', 'cash')`; `split_expenses` enforces `status IN ('pending', 'settled')`, `amount > 0 AND total_amount > 0 AND amount <= total_amount`, and `payer_id <> borrower_id`; `categories.user_id`, `order_index`, and `created_at` are `NOT NULL`.
- **Atomic RPCs (`SECURITY INVOKER`, `search_path = ''`)**: `public.reorder_categories(uuid[])` updates category sort order safely for the signed-in user; `public.replace_split_group(uuid[], jsonb)` atomically replaces sister splits and preserves `'settled'` status for unchanged shares in a single transaction.
- **Function Security**: Both `handle_new_user()` and `handle_split_expense_settlement()` run with `SET search_path TO ''` and `public.` schema qualifiers, and `EXECUTE` on both is revoked from `PUBLIC`, `anon`, and `authenticated`.

---

## UI & UX Principles

1. **Material 3 Expressive (`material_ui: ^1.14.0`)**: Opts all 6 button/FAB themes (`FilledButton`, `OutlinedButton`, `TextButton`, `ElevatedButton`, `IconButton`, `FloatingActionButton`) into `StyleVariant.material3Expressive` in `app.dart`, configures `Typography.material2025` (with `*Emphasized` `TextTheme` styles), `loadingIndicatorTheme`, `progressIndicatorTheme` (`year2023: false`, pill radius, track gap), and shared `inputDecorationTheme`. Pull-to-refresh across all 4 scrollable screens uses `ExpressiveRefreshIndicator` (`LoadingIndicator.contained`), spatial/effects motion uses `Springs` tokens, and focal icon halos (`EmptyStateView`, `AppDialogShell`, `AuthCardShell`) use `MaterialShapes` / `MaterialShapeBorder`.
2. **Dynamic Theming & System Colors**: Support light/dark mode seamlessly via `ThemeViewModel`. Dark mode uses `#000000` scaffold background and `#0A0A0A` surface/card colors. Seed colors default to `Color(0xFF4F46E5)` for light and `Color(0xFF818CF8)` for dark. Optionally extract system wallpaper & palette accents via `dynamic_color` (`DynamicColorBuilder`) when `ThemeViewModel.useDynamicColor` is toggled on (hidden on iOS where wallpaper color extraction is unsupported).
3. **Typography**: High-contrast text using bundled Roboto font with `Typography.material2025` emphasized styles where appropriate.
4. **Scroll-to-Top Gesture**: Tapping the active navigation item or the `AppBar` title smoothly scrolls scrollable lists back to the top (`ScrollController.animateTo(0)`).
5. **Tactile Haptic Feedback**: Use `AppHaptics` in `lib/utils/haptics.dart` rather than calling standard `HapticFeedback` directly. `AppHaptics.enabled` is synchronized automatically by `ThemeViewModel`.
6. **Card Clipping & Rounded Highlights**: Always set `clipBehavior: Clip.antiAlias` on `Card` and matching `shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(...))` on `ListTile` (and wrap `InkWell` in `Material` inside decorated containers like `CategoryChipPicker`) so press/hold highlights conform perfectly to rounded corners.
7. **Persistent Tab Navigation (`IndexedStack`)**: `HomePage` uses `IndexedStack` across Transactions, Split, Analytics, and Settings so scroll positions, search queries, and Analytics timeframe state persist when switching tabs. `AnalyticsPage` skips heavy rebuilds/transforms while `!isActive`.
8. **Semantic Design Tokens (`AppSemanticColors`)**: Use `AppSemanticColors.of(context)`, `static const` `AppRadii.*Border`, `AppSpacing.fabClearance`, and `appHeroSurfaceDecoration(context, accentColor: ...)` from `lib/theme/app_tokens.dart` for flat M3 tonal hero surfaces, borders, and status colors (avoid hardcoded hex colors or unused tokens).
9. **Formatting & Visual Helpers**: Format all currency with `CurrencyFormatter` (`en_IN`, tabular figures), map category badges via `CategoryIcons.forCategory()`, parse split/settlement text via `SplitText`, and color friend/user avatars via `AvatarColors.forKey()`.
10. **Shared UI Primitives**: Reuse `SummaryHeroCard`, `HeroStatusPill`, `HeroMetricTile`, `HeroRatioBar`, `EmptyStateView`, `ExpressiveRefreshIndicator`, `RoundedDismissible`, `TopToastWidget`, `AppDialogShell`, `AppDialogButtons`, `showAppTextInputDialog`, `showAppConfirmDialog`, `CategoryChipPicker`, `QuickDateTimeRow`, `FormSectionLabel`, `HeroAmountInputCard`, `StickySubmitBar`, `FilterSectionLabel`, `SheetDragHandle`, `TransactionTypeSegmented`, `PaymentMethodSegmented`, and `CategoryChoiceChipBar` from `lib/widgets/`. All modal dialogs use `AppDialogTokens` (`maxWidth: 360`, shared padding/inset/constraints) via `app.dart`'s `dialogTheme`.

---

## Code Conventions & Best Practices

1. **State Management & Optimistic Updates**:
   - Always expose business logic and UI states through `ChangeNotifier` in `viewmodels/`.
   - Use `Consumer<T>` or `context.watch<T>()` in the UI to react to changes. Use `context.read<T>()` inside callbacks to trigger actions without rebuilding.
   - Use **Optimistic UI Updates** to update lists immediately when a transaction or split is added, updated, or deleted, recalculating aggregates and syncing in the background.
   - On failure, always **roll back** the optimistic change and set `_errorMessage`.
2. **Imports**: Use relative imports (e.g. `import '../../models/transaction.dart'`) for internal packages within the project.
3. **Lint Rules**: Follow all rules defined in `analysis_options.yaml`.
4. **Singleton Services**: Access `DatabaseService` and `AuthService` via `.instance` -- never construct them directly.
5. **Analytics Memoization & Snapshot Isolation**: `AnalyticsPage` maintains its own memoized derived state (totals, daily data) to prevent full re-aggregation on chart touch interactions, reads `TransactionViewModel.analyticsTransactions` (separate from `transactions`), tracks `isLoadingAnalytics`, and guards `loadAnalyticsSnapshot()` with a request ID counter against out-of-order responses.
6. **`SplitViewModel` cross-VM calls**: `toggleSettled` and `settleUpWithPartner` accept `TransactionViewModel?` to record settlement transactions. Always pass the live `TransactionViewModel` from the build context when calling these.
7. **`SplitViewModel` current user getters**: Use `SplitViewModel.currentUserId` and `SplitViewModel.currentUserDisplayName` to get the signed-in user's identity in split-related Views. Do not call `AuthService` or `Supabase` SDK from the View layer.
8. **Amount Input & Math Operations**: Always route mathematical evaluations through `MathEvaluator.evaluate` and format calculated results with `MathEvaluator.format`. Wrap the hero `₹` amount container in `GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _amountFocusNode.requestFocus())` so tapping anywhere inside the box focuses the input. Render `MathOperationsBar` **outside** (directly below) the amount box, centered with `MainAxisAlignment.center` + `Flexible`, and maintain `_amountFocusNode` listeners to auto-calculate expressions upon field unfocus and before submission.
9. **Batch DB Operations**: When settling up or editing a split group, always use `DatabaseService.updateSplitExpenseStatusBatch()` and `DatabaseService.deleteSplitExpenses()` respectively. Never loop over individual `updateSplitExpenseStatus()` or `deleteSplitExpense()` calls for bulk operations.
10. **SharedPreferences**: Always cache the `SharedPreferences` instance in a private field (e.g. `_prefs`) resolved lazily via `??=`. Never call `SharedPreferences.getInstance()` on every method invocation -- see `ThemeViewModel` and `SplitViewModel` as reference implementations.
11. **Write operations**: Always use `_executeMutation()` in `DatabaseService` for any method that modifies data (INSERT, UPDATE, DELETE). Reserve `_execute()` for read-only operations. This ensures offline users get an immediate `NetworkException` instead of a TCP timeout.
12. **Date Range Boundaries & End-of-Day Normalization**: Whenever constructing or applying end dates (`endDate`) for database queries (`.lte`) or date-range filtering (in `AnalyticsPage`, `TransactionViewModel.loadAnalyticsSnapshot`, and `TransactionViewModel.setFilters`), always normalize `endDate` to include the full day (`23:59:59.999`) and `startDate` to start-of-day (`00:00:00.000`). Truncating `endDate` to midnight cut off transactions created during the current/selected day. In `_BarChartWidget`, always resolve start/end dates from `analyticsStartDate`/`analyticsEndDate` before falling back to `filterStartDate`/`filterEndDate`. When bucketing transactions by day or month in `AnalyticsPage`, always convert `t.transactionDate.toLocal()` first so late-night/early-morning local transactions are not shifted into the previous UTC day.
13. **PDF Export & Statement Architecture**:
    - **Service & Generation**: Handled via `PdfExportService.instance` using `pdf` (`^3.13.1`), `open_file` (`^4.0.0`), `share_plus` (`^13.3.1`), and `path_provider` (`^2.1.6`).
    - **MultiPage Pagination Safeguard**: `pw.MultiPage` must always configure `maxPages: 200` (or higher) to prevent the default 20-page safety limit exception during exports of large transaction histories.
    - **Table Auto-Wrap**: Always use `pw.TableHelper.fromTextArray` for transactions tabular reporting to support clean automated row splitting across page breaks.
    - **iOS Share Sheet Anchor**: When calling `SharePlus.instance.share`, always provide `sharePositionOrigin` calculated from the modal's `RenderBox` bounds (`box.localToGlobal(Offset.zero) & box.size`) to prevent crash/unresponsive popovers on iPad and iOS sheets.
    - **Top Overlay Notification Toasts**: Display all export feedback via root `OverlayEntry` animations (`TopToastWidget` in `lib/widgets/top_toast.dart`) anchored below the top `AppBar` rather than pushing `SnackBar` upward with large margins, avoiding `Floating SnackBar presented off screen` rendering exceptions.
    - **MVVM Data Retrieval**: Views must query transactions for export through `TransactionViewModel.fetchTransactionsForExport()` without mutating current page filters, pagination offsets, or UI list state.

---

## Releasing & Builds

To release a new version of the app on GitHub:

1. Build the release APK:
   ```bash
   flutter build apk
   ```
   _Note: Android release builds automatically run with R8 Full Mode (`android.enableR8.fullMode=true`), code minification, and resource shrinking using rules in `android/app/proguard-rules.pro`._
2. Recreate the release and upload the new APK using the provided script:
   ```bash
   bun scripts/recreate_release.js
   ```
   _Note: The script automatically handles deleting the old release, creating the new release, and uploading the newly generated APK. The git tag `v1.0.0` should be recreated/pushed to match the latest release commit before running._
