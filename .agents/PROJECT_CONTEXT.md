# Expense Tracker Project Context

This document provides a high-level overview of the **Expense Tracker** Flutter codebase, its state, integration, and setup instructions.

---

## Project Overview

The Expense Tracker is a Flutter mobile application designed for personal finance tracking. It supports:

- **Authentication**: Email/Password signup, login, password resetting (request link / 6-digit OTP code verification), and secure updates powered by Supabase Auth. Auth state persistence is handled via stream subscription in `AuthViewModel`.
- **Transactions**: Full CRUD tracking of expenses and income, supporting payment methods (UPI or Cash), customizable date/time, category details, search (by amount or description), multi-filter support (transaction type with All/Income/Expense/Split, categories, payment method, date range), and inline math evaluation in the amount field (with interactive operator toolbar and live preview). Unpaid borrower split obligations appear directly in the feed styled distinctly with amber/orange split icons and a `[ You Owe ]` badge without minus signs so they are not mistaken for paid expenses, while payer split expenses display the split icon (`Icons.call_split_rounded`) in red like other paid expenses. Swipe gestures use `RoundedDismissible` with drag-progress icon animations and threshold haptic feedback: swipe left to delete (with confirmation dialog), swipe right on regular transactions to duplicate for today (with confirmation dialog and `UNDO` snackbar), and swipe right on splits you paid for in the friend timeline to toggle settled/pending (with confirmation dialog). Swipe gestures can be toggled on or off under **Settings → Preferences → Swipe Gestures** (default on, persisted via `ThemeViewModel`).
- **Split Expenses**:
  - **Overall Balance Hero Card**: Features an adaptive brand gradient harmonized with the theme's active primary color (`Color.alphaBlend` over deep obsidian in dark mode, primary indigo in light mode), rolling amount counter animation (`TweenAnimationBuilder`), dynamic visual split balance ratio bar (green vs red proportion segments), and frosted breakdown sub-cards for "You are owed" and "You owe".
  - User-wise grouped Friends list with balance indicators ("owes you ₹X", "you owe ₹Y", "settled up"). People with split expenses (prioritizing active unsettled balances and most recent split activity) are ordered above people without split expenses via `SplitViewModel.orderedPartnerProfiles`, both on `SplitPage` and in `AddSplitPage`'s partner picker.
  - Dedicated Friend Detail Page (`UserSplitDetailPage`) showing shared expense timeline, net friend balance, unified Settle Up confirmation modal, custom friend rename and deletion, and pull-to-refresh.
  - Only the creator can edit or delete a share. Individual share settle/reopen remains payer-only. For partner-level **Settle Up** (including mixed-direction balances), the **net creditor** (`netBalance > 0.005`) can settle up all pending shares for that pair atomically and undo that exact batch via `tracker_private.set_split_status`. The **Settle Up** button is hidden from the other side / settled up / exact tie.
  - Add, rename (`SplitViewModel.updateCustomProfile`), and delete custom (unregistered) friends stored in Supabase (`public.custom_friends`, per-user RLS), with automatic one-time migration from legacy local `SharedPreferences` keys (`custom_friend_profiles` / `custom_friend_profiles_<uid>`) on app update.
  - Hide / Unhide friend option with `SharedPreferences` persistence and low-profile expand/collapse toggle at the bottom of the split list.
  - Excludes hidden friends from the `AddSplitPage` partner selection.
  - Interactive multi-select friend picker bottom sheet with search, checkmark indicators, and batch toggles.
  - Responsive keyboard handling across bottom sheets (`SplitOptionsSheet`, `SplitPartnerPickerSheet`, `SplitPayerPickerSheet`) with pinned headers/actions and flexible scrollable bodies. `SplitPartnerPickerSheet` uses a lazy `CustomScrollView` + `SliverList.separated`, keeps its **Done** button anchored at the bottom behind the keyboard, and adds keyboard bottom inset as a trailing sliver only when `ModalRoute.of(context)?.isCurrent ?? true`.
  - Six split modes with live calculation & validation pills: `equally` (`=`), `youOweFull`, `partnerOwesFull`, `exactAmounts` (`1.23`), `percentages` (`%`), and `shares` (`===`). Exact amounts and percentage text fields include `scrollPadding` and `TextInputAction.next` for keyboard visibility.
  - Creators edit existing split expenses with full multi-person group resolution (`_initialSisterSplitIds`, `settled` status preservation when payer and shares are unchanged, `_paymentMethod` restoration from the linked personal transaction, and `previousTransaction` matching when editing linked personal transactions), pre-filling all sharing participants, exact amounts/percentages, and who paid.
  - Two-section `AddSplitPage` form layout ("Transaction Details" and "Split Details") with strict form validation and inline math evaluation in the amount field.
  - Automatic integration with personal Transactions and Analytics (out-of-pocket shares logged as transactions with strict date/description matching in `getUserShareForSplitTransaction` so unrelated personal expenses are never misclassified as splits, daily header totals in `TransactionListView` computed via `SplitViewModel.calculateNetAmountForTransactions()` so each day reflects only the user's personal share while excluding settlements, borrower split obligations surfaced directly in the transaction feed with amber/orange styling and `[ You Owe ]` badge without minus signs, and settlements logged as income/expense).
  - Dedicated Split transaction type filter chip in `filter_bottom_sheet.dart` and PDF export sheet, isolating all shared obligations and payer split records while keeping `Expense` clean of unpaid splits.
  - Seamless bidirectional editing & deletion sync: updating or deleting a split expense automatically updates or deletes the corresponding personal transaction, and vice versa.
  - Tapping a split transaction from the personal feed directly opens the full Split editor with partner and split mode pre-configured.
  - Unified solid AppBar styling across all sub-screens (`AddTransactionPage`, `AddSplitPage`, `UserSplitDetailPage`).
- **Categories**: Dynamic category management including custom names/types and drag-and-drop reordering. Protects built-in "Other" category from rename/delete/reorder.
- **Analytics & Insights**: Interactive FL Chart dashboards (pie breakdown + daily trend bar chart), date-range filtering (`7days`, `30days`, `month`, `year`, `custom`), category filtering, and per-tab income/expense/net selection. Adaptive summary hero card gradient harmonizes with dynamic theme colors. Automatically synchronized with split expenses and personal transactions.
- **PDF Statements & Export**: Export transaction statements as formatted PDF documents accessible from **Settings → Data & Export → Export Statement (PDF)**. Features custom date ranges (presets & custom picker), transaction type, payment method, category multi-filters, and live matching metrics. Allows instant **View PDF** (via `open_file`), **Share PDF** (direct system share sheet via `share_plus`), or **Save to Device Storage**. Includes safe-area top overlay status toasts (`_TopToastWidget`) and pagination support up to 200+ pages (`pw.TableHelper.fromTextArray`).
- **Settings**: Theme (system/light/dark), dynamic system color matching (`Dynamic Colors` toggle via `dynamic_color` on Android), haptic feedback toggle, swipe gestures toggle, push notifications toggle (`NotificationViewModel`), check for updates (`UpdateViewModel`, GitHub Releases), default analytics tab, custom analytics tab order, manage categories, export statements (PDF), and clear cache. All persisted via `SharedPreferences`.
- **Push Notifications (FCM + Supabase Edge Function)**: Split `created`, `settled`, and `reopened` events in `public.activity_events` dispatch via `pg_net` (`tracker_private.notify_split_activity`) using Vault secrets (`push_webhook_url`, `push_webhook_secret`) to the `send-push` Edge Function, which delivers FCM HTTP v1 pushes to `public.device_tokens` (owner-only non-anonymous RLS) on Android/iOS channel `splits_updates`. Foreground pushes and update alerts use `flutter_local_notifications`.
- **In-App Updater (GitHub Releases)**: Checks `shenmareparas/expense_tracker/releases/latest` on launch (6h throttle, skippable) and manually from Settings. On Android, downloads `app-release.apk` with progress, verifies its SHA-256 `digest`, and launches the package installer via `open_file`. On iOS/non-Android, opens the GitHub release page via `url_launcher`.
- **Aesthetics & Haptics**: Sleek, customized dark and light modes with bundled Roboto font, dynamic wallpaper & accent extraction on supported devices, rounded press highlights (`Clip.antiAlias`), and conditional haptic feedback via `AppHaptics`.

---

## Security and privacy

Build `1.4.0+8` adds the [net-creditor settle-up migration](../supabase/migrations/20270102150612_net_creditor_settle_up.sql) and [push notifications migration](../supabase/migrations/20270102153028_device_tokens_and_push.sql). The visible Settings version is read dynamically via `package_info_plus` (fallback `1.4.0`).

| Signed-in participant | Expense details | Settlement on friend timeline |
| --- | --- | --- |
| Creator who paid | Edit and delete | Settle or reopen |
| Creator who owes | Edit and delete | View status |
| Other participant who paid | View only | Settle or reopen |
| Other participant who owes | View only | View status |

The read-only branch of `AddSplitPage` uses the recorded share, participant names and bill total. It keeps history accessible and omits input fields, payment method selection and submission controls. `test/split_view_only_test.dart` covers both viewer roles.

- **Ownership** — Supabase assigns `created_by` from the signed-in account. The legacy migration assigned 48 custom-friend shares to the account owner and 372 other shares to the payer. New expenses can be created by either participant.
- **Discovery** — Existing partners and custom friends are filtered locally. The split picker calls `find_split_partner` for an exact verified email. New partners trigger a profile refresh after saving.
- **Privacy mode** — `main.dart` loads the device preference `privacy_mode` before the first frame. The Transactions eye and Settings switch update the same `PrivacyMode` notifier. Currency labels, inputs and history respond immediately. PDF export is unavailable while masking is active. Charts still show proportions.
- **Activity** — Settings → Security & Privacy opens `ActivityPage`. It loads 40 events at a time in descending ID order. `HistoryButton` opens the same page for one transaction or split. Database triggers record changes from deployment onward. Events persist after deletion. Only the account owner sees account events. Privacy toggles are logged on a best-effort basis.
- **Continuity** — Group edits preserve the row ID for a participant pair even when payer and borrower switch. A replacement partner starts a new history. Settlement reversal uses the generated transaction ID. Legacy counterpart transactions without a mapping are left in place.
- **Rolling limits** — Each account can create 10 shares per minute, including 5 with one partner, edit 20 shares and make 30 remote lookups. Status-only changes are exempt from the edit quota.

The [database migrations](../supabase/migrations/) assume the original Expense Tracker schema. Apply missing migrations in order.

## Environment Setup & Running the App

### 1. Supabase Credentials

The application resolves Supabase credentials at **compile time** via `--dart-define`. Development fallback defaults are baked into `supabase_config.dart` for convenience but should be overridden for production.

Pass these keys during the run/build phase:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=your-anon-key
```

Or use a file:

```bash
flutter run --dart-define-from-file=.env.json
```

### 2. Dependencies

```bash
flutter pub get
```

---

## Core Architecture Map

```
lib/
├── app/         # MyApp: MultiProvider setup + MaterialApp theming (light + dark, AppSemanticColors)
│   ├── app.dart
│   └── supabase_config.dart # SupabaseConfig singleton (compile-time credentials, client accessor)
├── theme/       # Design system tokens
│   └── app_tokens.dart # Static const AppRadii, AppSpacing.fabClearance, AppSemanticColors ThemeExtension, appHeroSurfaceDecoration
├── models/      # Immutable domain models -- no Flutter imports, no logic
│   ├── app_release.dart # AppRelease: GitHub Release model, semver comparison, APK digest extraction
│   ├── category.dart   # CategoryModel: CRUD fields, sortWithOtherLast static helper
│   ├── profile.dart    # ProfileModel: id, email, name, displayName getter
│   ├── split_expense.dart # SplitExpenseModel: createdBy, canManage and participant display helpers
│   └── transaction.dart # TransactionModel: full record with copyWith and split/settlement getters
├── services/    # Singleton data/auth services -- only layer touching Supabase/Firebase/HTTP SDKs
│   ├── auth_service.dart # AuthService: sign in/up/out, OTP, retry with exponential back-off
│   ├── database_service.dart # DatabaseService: bounded LRU tx cache, TTL caches, !forceRefresh Completer dedup, explicit columns, RPCs
│   ├── notification_service.dart # NotificationService: FCM + local notification channels, device_tokens sync/removal, tap stream
│   ├── pdf_export_service.dart # PdfExportService: Generates A4 PDF reports, PdfViewResult, PdfShareResult, viewing, sharing & saving
│   └── update_service.dart # UpdateService: GitHub Releases API check, APK download with SHA-256 verification, installer handoff
├── viewmodels/  # ChangeNotifier state machines -- all business logic lives here
│   ├── auth_viewmodel.dart # Auth state, loading/error flags, recovery mode, currentUserName/currentUserEmail
│   ├── category_viewmodel.dart # Category CRUD, drag reorder, seeding, computed name lists, reset()
│   ├── notification_viewmodel.dart # Push notification preference, OS permission, token lifecycle, reset()
│   ├── split_viewmodel.dart # Feed, cached profiles/balances, stateVersion, settle up (net-creditor), batch group delete, scoped hidden/custom friends, reset()
│   ├── theme_viewmodel.dart # Theme mode, dynamic color, haptics (syncs AppHaptics.enabled), analytics tab defaults/order (SharedPreferences)
│   ├── transaction_viewmodel.dart # Transaction feed, filters, search, duplicateTransactionForToday, analytics snapshot, stateVersion, PDF export, reset()
│   └── update_viewmodel.dart # GitHub release checks (6h throttle, skip version), download progress, install handoff
├── views/       # UI screens -- consume ViewModels only, no direct SDK access
│   ├── analytics/
│   │   ├── analytics_page.dart # Memoized Analytics coordinator, isActive lazy loading, period selector
│   │   └── widgets/
│   │       ├── analytics_category_breakdown.dart # Category breakdown list with mapped icons & clear filter
│   │       ├── analytics_charts.dart # AnalyticsPieChart (Total + legend) & AnalyticsBarChart (hoisted DateFormats, nice Y-axis intervals)
│   │       ├── analytics_hero_card.dart # Expressive hero card with customizable tabs
│   │       └── analytics_insights_grid.dart # Daily avg, highest day, top category, savings rate / payment mix
│   ├── auth/
│   │   ├── auth_gate.dart   # Routes to LoginPage / HomePage / UpdatePasswordPage; resets ViewModels on sign-out
│   │   ├── forgot_password_page.dart # Two-step OTP recovery flow with inline validation
│   │   ├── login_page.dart  # Login + signup form with AutofillGroup & inline validation
│   │   ├── update_password_page.dart # Post-recovery password update
│   │   └── widgets/
│   │       └── auth_card_shell.dart # Shared responsive M3 Expressive auth shell
│   ├── home/
│   │   ├── home_page.dart   # Persistent IndexedStack shell, centralized initial loading, search, labeled FAB
│   │   └── widgets/
│   │       ├── active_filter_chips.dart # Dismissible active filter chips strip
│   │       ├── export_pdf_bottom_sheet.dart # PDF Statement export filter sheet (includes borrower splits) & TopToastWidget feedback
│   │       ├── filter_bottom_sheet.dart # Keyboard-safe filter modal (pinned header/footer)
│   │       ├── transaction_list.dart # Date-grouped feed, stateVersion memoization, RoundedDismissible actions
│   │       └── transaction_tile.dart # Category icon row card with optional margin, cleaned split title & micro-badges
│   ├── settings/
│   │   ├── manage_categories_page.dart # Add/edit/delete/reorder categories with mapped icons
│   │   ├── activity_page.dart   # Activity log, per-item history and change display
│   │   ├── settings_page.dart   # Profile header card, 1-tap theme SegmentedButton, preferences, notifications, updates, export, sign out
│   │   └── widgets/
│   │       └── update_dialog.dart # GitHub Release update dialog with release notes, progress bar, skip/later/update actions
│   ├── split/
│   │   ├── add_split_page.dart # 6 split modes (via SplitCalculator), prefill handoff from AddTransactionPage, sticky CTA
│   │   ├── split_page.dart   # Friends overview, interactive balance filter cards, search, Active/Settled groups
│   │   ├── user_split_detail_page.dart # Per-friend timeline, All/Pending/Settled filters, Settle Up, swipe actions
│   │   └── widgets/
│   │       ├── split_options_sheet.dart # Extracted keyboard-safe 6-mode split options sheet (via SplitCalculator)
│   │       ├── split_partner_picker_sheet.dart # Extracted multi-select friend picker sheet
│   │       ├── split_payer_picker_sheet.dart # Extracted Choose Payer modal bottom sheet
│   │       └── split_summary_card.dart # Interactive sentence card + live net impact summary
│   └── transaction/
│       └── add_transaction_page.dart # Hero ₹ amount header, CategoryChipPicker, QuickDateTimeRow, split handoff
├── widgets/
│   ├── app_dialog.dart    # Shared AppDialogShell (cookie9Sided halo), AppDialogButtons, appDialogInputDecoration, showAppTextInputDialog
│   ├── app_dropdown.dart    # AppDropdownButton<T> styled wrapper
│   ├── category_chip_picker.dart # Horizontal icon category chip strip + More sheet
│   ├── confirm_dialog.dart  # Shared showAppConfirmDialog modal
│   ├── empty_state_view.dart # Shared EmptyStateView with MaterialShapes.softBurst halo & optional CTA
│   ├── expressive_refresh_indicator.dart # M3E pull-to-refresh using LoadingIndicator.contained and Springs
│   ├── form_primitives.dart # Shared FormSectionLabel, HeroAmountInputCard (ListenableBuilder), StickySubmitBar
│   ├── math_operations_bar.dart # Interactive math toolbar (+, −, ×, ÷, C) + live calculation preview pill
│   ├── quick_date_time_row.dart # Today / Yesterday / Pick date + time pills
│   ├── rounded_dismissible.dart # Rounded bidirectional swipe wrapper (ValueNotifier drag state) with haptics
│   ├── summary_hero_card.dart # Shared adaptive gradient hero container
│   ├── top_toast.dart       # Reusable spring-animated top overlay toast banner
│   └── transaction_filter_controls.dart # Shared FilterSectionLabel, SheetDragHandle, segmented controls, CategoryChoiceChipBar
└── utils/
    ├── avatar_colors.dart   # Deterministic M3-harmonized avatar tint pairs
    ├── category_icons.dart  # Category-to-icon and accent color mapping
    ├── privacy_mode.dart # Device preference and inherited notifier
    ├── currency_formatter.dart # Indian numbering (en_IN), compact units (k/L/Cr), nice chart axis intervals
    ├── date_formatter.dart # DateFormatter: relative dates (Today/Yesterday)
    ├── exceptions.dart   # Typed exception hierarchy: AppException -> Data/Auth/Network/Unauth
    ├── haptics.dart      # AppHaptics: conditional haptic helpers decoupled via static enabled flag
    ├── math_evaluator.dart # Pure Dart arithmetic evaluator supporting operators, precedence & formatting
    ├── split_calculator.dart # Pure Dart calculator for equal, exact, percentage, and share distributions
    └── split_text.dart   # Pure Dart split/settlement description parsing helpers
```

---

## Integration Details

| Concern | Implementation |
| --- | --- |
| Backend Database | Supabase (PostgREST API via `supabase_flutter`) |
| Authentication | Supabase Auth (stream-based session detection in `AuthViewModel`) |
| State Management | `Provider` package (`ChangeNotifier` + `Consumer<T>`) |
| Local Persistence | `SharedPreferences` (settings, analytics tab order, hidden friend IDs, privacy mode) |
| In-Memory Caching | Differentiated TTL cache + bounded LRU (5 filter keys) for transactions in `DatabaseService`: transactions & splits 2min, profiles 10min, categories 15min; `forceRefresh: true` writes back |
| Batch API | Settlement uses the atomic `set_split_status` RPC. Creator-only deletion uses `inFilter`. |
| Connectivity Guard | `connectivity_plus` + `ConnectivityChecker` -- pre-flight check in `_executeMutation()` for DatabaseService mutations |
| Concurrency Guard | `Completer`-based deduplication for concurrent transaction, category, split, and profile fetches |
| Android Build Optimization | R8 full-mode shrinking, obfuscation, resource shrinking, and custom ProGuard rules |
| Font Loading | Bundled local Roboto font (`assets/fonts/Roboto-Regular.ttf`) |
| Charts | `fl_chart` package (pie charts + bar charts in `AnalyticsPage`) |
| UI Component Library | `material_ui: ^1.14.0` (official decoupled Material UI with Material 3 Expressive) |
| Batch & Atomic RPCs | `updateSplitExpenseStatusBatch`, `deleteSplitExpenses`, `reorder_categories`, `replace_split_group` |
| Direct client calls | `ActivityPage`, `SplitPartnerPickerSheet` and `PrivacyMode` currently access `SupabaseConfig.client` directly. See [architecture guidance](AGENTS.md). |

---

## Key Architectural Decisions

1. **Singleton services** (`DatabaseService.instance`, `AuthService.instance`) -- one shared cache, one shared auth state.
2. **Optimistic UI updates** with rollback in `TransactionViewModel` and `SplitViewModel` -- instant perceived performance.
3. **Analytics snapshot pattern** -- `TransactionViewModel.loadAnalyticsSnapshot()` loads a separate, date-filtered transaction list without clobbering the main transaction feed.
4. **`SplitViewModel` cross-VM delegation** -- `toggleSettled` and `settleUpWithPartner` accept `TransactionViewModel?` to record settlement transactions. Fallback to `DatabaseService` directly if ViewModel is unavailable.
5. **Defense-in-depth security** -- all DB mutations include `.eq('user_id', userId)` guards even though Supabase RLS handles server-side enforcement.
6. **Differentiated TTL caching** -- `transactions` and `split_expenses` use a 2-minute TTL, `profiles` 10 minutes, and `categories` 15 minutes. Each type's TTL is sized to how frequently it changes, reducing unnecessary Supabase round-trips on the free tier.
7. **Profiles cache reuse** -- `getSplitExpenses()` and `updateSplitExpense()` call `getProfiles(forceRefresh: false)` to build profile display maps, eliminating a hidden second `SELECT *` that previously fired on every split load.
8. **Batch split operations** — `settleUpWithPartner` requires the caller to be the payer on every pending share. Undo checks the original share IDs, payer, borrower and status before attempting the same RPC.
9. **SharedPreferences singleton** -- `SplitViewModel` caches the `SharedPreferences` instance in `_prefs` (lazy `??=` via `_getPrefs()`), avoiding repeated `getInstance()` overhead on every custom-friend or hidden-friend write.
10. **Connectivity pre-check on mutations** -- `DatabaseService._executeMutation()` wraps `_execute()` with a `ConnectivityChecker.isConnected()` call before any INSERT/UPDATE/DELETE. If offline, `NetworkException` is thrown immediately. Read methods stay on `_execute()` since the TTL cache usually satisfies them without touching the network.
11. **Date range boundary normalization** -- To prevent same-day transactions from being excluded by PostgREST `.lte` filters (which compare against exact timestamps), all date queries and filter setters (`loadAnalyticsSnapshot`, `setFilters`, `AnalyticsPage`) normalize `endDate` to the last millisecond of the day (`23:59:59.999`) and `startDate` to midnight (`00:00:00.000`). Bar chart date intervals also prioritize `analyticsStartDate`/`analyticsEndDate` before falling back to `filterStartDate`/`filterEndDate`, and `AnalyticsPage` converts `t.transactionDate.toLocal()` before bucketing by day or month so local-midnight-crossing transactions land on the correct local date.
12. **Split transaction type filtering & borrower split presentation** -- In the database, transactions only store `expense` or `income`. When filtering by `type == 'split'`, `DatabaseService.getTransactions()` queries personal splits using `description.ilike('split:%')`, while `SplitViewModel.getBorrowerSplitTransactions()` returns shared borrower split debts. When filtering by `type == 'expense'`, borrower splits are omitted because the money was not paid out-of-pocket yet.
13. **Decoupled Auth & ViewModel boundaries** -- `AuthService` exposes domain-level `AuthLifecycleEvent` (`onAuthLifecycleEvent`), completely removing `supabase_flutter` from `AuthViewModel`. ViewModels exclusively import `flutter/foundation.dart`.
14. **PDF Export MVVM compliance** -- `TransactionViewModel.exportTransactionsPdf(...)` orchestrates PDF statement generation, view, share, and save routines, keeping UI views (`ExportPdfBottomSheet`) 100% decoupled from `AuthService` and `PdfExportService`.
15. **Partner balance pre-aggregation & Feed memoization** -- `SplitViewModel.getPartnerBalance(id)` calculates `PartnerBalanceSummary` in a single `O(splits)` pass and invalidates upon `notifyListeners()`, eliminating `O(N*M)` scans in friend feeds. `TransactionListView` memoizes merged and sorted transaction feeds across rebuilds and computes each day's header subtotal via `SplitViewModel.calculateNetAmountForTransactions()`.
16. **Partner priority ordering in Split tab** -- `SplitViewModel.orderedPartnerProfiles` partitions partner profiles so individuals with existing split history (`splitCount > 0`) appear above partners with no split history, preserving MVVM encapsulation without placing business sorting logic in the View layer.
17. **Android R8 optimization** -- Release builds use `isMinifyEnabled = true`, `isShrinkResources = true`, `android.enableR8.fullMode=true`, and custom `proguard-rules.pro` tailored for Flutter runtime, engine entry points, coroutines, and plugin native bindings.
