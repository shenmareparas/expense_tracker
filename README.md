# <img src="screenshots/ic_launcher-playstore.png" width="72" height="72" align="center"> Expense Tracker

A personal finance and shared expense tracking app built with Flutter and Supabase, using Provider and an MVVM architecture.

**Current version** — [v1.4.0, Android build 8](https://github.com/shenmareparas/expense_tracker/releases/tag/v1.4.0)

---

## Features

- **Authentication**: Sign in, sign up, password reset, and OTP recovery via Supabase Auth.
- **Transactions & Filtering**: Log income and expenses with categories, payment methods (UPI or Cash), notes, and custom dates. Search by amount or description, and filter by type (including Split), categories, payment method, or date range. Supports swipe gestures to delete or duplicate transactions for today with confirmation dialogs and undo.
- **Inline Math Input**: Enter arithmetic expressions (`+`, `-`, `*`, `/`) directly in amount fields with a centered operations bar below the input and live calculation preview.
- **Shared Split Expenses**: Split bills with friends using 6 modes (equal, full debt/credit, exact amounts, percentages, or shares), add cloud-synced custom friends (with automatic one-time migration of legacy local friends), hide/unhide friends, and settle up when owed money.
- **Push Notifications**: Background and foreground Firebase Cloud Messaging (FCM) notifications for shared split additions, settlements, and reopenings dispatched via a Supabase Edge Function (`send-push`) triggered from `activity_events`. Toggleable per device in **Settings**.
- **In-App Updates (GitHub Releases)**: Automatically checks `shenmareparas/expense_tracker` GitHub Releases (throttled to every 6 hours, skippable) and supports manual checks in **Settings**. On Android, downloads `app-release.apk` with live progress, verifies its SHA-256 digest, and launches the system installer. On iOS, opens the release page.
- **Analytics & Charts**: Interactive category breakdowns and cash flow charts with customizable date ranges, synchronized with your personal and split expenses.
- **Custom Categories**: Create, edit, delete, and reorder income and expense categories.
- **PDF Statement Export**: Export filtered transaction statements as PDFs (defaulting to the last 7 days) using the same Material 3 filter sheet layout as **Filter Transactions**, to view, share, or save locally.
- **Theming & Preferences**: Light, dark, and system themes using Material 3 Expressive (`material_ui` `^1.14.0`, `Typography.material2025`, `Springs`, `LoadingIndicator.contained` pull-to-refresh, and `MaterialShapes`), dynamic colors on Android, and configurable haptic feedback.

---

## Security and privacy

- **Shared expenses** — Only the creator can edit or delete a split. Individual shares can be settled or reopened only by the recorded payer. Other participants can view shared details and history.
- **View-only details** — Open a split someone else created to see the bill total, payer, share, status, description, category, date and history. The screen follows the editor layout without editable fields or save and delete actions.
- **Mixed balances & Settle Up** — When you and a friend have unpaid shares in opposite directions, the person owed money overall (`netBalance > 0`) can tap **Settle Up** to settle all pending shares for that pair in one atomic step (and undo that exact batch). The **Settle Up** button is hidden from the other side, when settled up, or on an exact tie. Individual shares can still be settled or reopened by their respective payer from the friend timeline.
- **Finding friends** — Search existing friends by name or email. To add a registered partner, enter their full verified email in the split picker and tap **Find account by email**.
- **Privacy mode** — Tap the eye on Transactions or go to **Settings → Security & Privacy**. The app remembers this device setting, masks amounts as `₹ ••••••`, obscures amount inputs and blocks PDF export. Chart shapes, percentages, notes and previously exported files remain visible.
- **Edit history** — Tap the history icon on a transaction or split to see who changed it, when, and the previous and new values. Recording began when the activity migration was installed. Deleting an expense leaves its history in the activity log.
- **Activity log** — Open **Settings → Security & Privacy → Activity log** to filter account events, transactions and splits. Account events include sign-ins, password and email changes, and privacy toggles when the device can reach the server.

Supabase limits each account to 10 new split shares per rolling minute, including at most 5 with the same partner, 20 split content edits and 30 remote email lookups. Each share in a group counts separately. Local friend searches and status-only changes do not consume those quotas.

---

## Screenshots

| Screen                 |                                    Light Mode                                     |                                    Dark Mode                                     |
| :--------------------- | :-------------------------------------------------------------------------------: | :------------------------------------------------------------------------------: |
| **Authentication**     |        <img src="screenshots/1a.webp" width="320" alt="Auth - Light Mode">        |        <img src="screenshots/1b.webp" width="320" alt="Auth - Dark Mode">        |
| **Transactions**       |    <img src="screenshots/2a.webp" width="320" alt="Transactions - Light Mode">    |    <img src="screenshots/2b.webp" width="320" alt="Transactions - Dark Mode">    |
| **Add Transaction**    |  <img src="screenshots/3a.webp" width="320" alt="Add Transaction - Light Mode">   |  <img src="screenshots/3b.webp" width="320" alt="Add Transaction - Dark Mode">   |
| **Split Expenses**     |  <img src="screenshots/4a.webp" width="320" alt="Split Dashboard - Light Mode">   |  <img src="screenshots/4b.webp" width="320" alt="Split Dashboard - Dark Mode">   |
| **Add / Edit Split**   |     <img src="screenshots/5a.webp" width="320" alt="Add Split - Light Mode">      |     <img src="screenshots/5b.webp" width="320" alt="Add Split - Dark Mode">      |
| **Analytics Overview** |     <img src="screenshots/6a.webp" width="320" alt="Analytics - Light Mode">      |     <img src="screenshots/6b.webp" width="320" alt="Analytics - Dark Mode">      |
| **Category Breakdown** | <img src="screenshots/7a.webp" width="320" alt="Category Breakdown - Light Mode"> | <img src="screenshots/7b.webp" width="320" alt="Category Breakdown - Dark Mode"> |
| **Settings**           |      <img src="screenshots/8a.webp" width="320" alt="Settings - Light Mode">      |      <img src="screenshots/8b.webp" width="320" alt="Settings - Dark Mode">      |
| **Manage Categories**  | <img src="screenshots/9a.webp" width="320" alt="Manage Categories - Light Mode">  | <img src="screenshots/9b.webp" width="320" alt="Manage Categories - Dark Mode">  |

---

## Tech Stack

- **Framework**: Flutter (Dart) with `material_ui` (`^1.14.0`, Material 3 Expressive)
- **Backend & Auth**: Supabase (`supabase_flutter`, hardened RLS, CHECK constraints, atomic Postgres RPCs, `pg_net` trigger, Edge Function `send-push`)
- **Notifications**: Firebase Cloud Messaging (`firebase_core`, `firebase_messaging`) & `flutter_local_notifications`
- **In-App Updates**: GitHub Releases API (`http`, `crypto`, `package_info_plus`, `open_file`, `url_launcher`)
- **State Management**: Provider (MVVM + Service architecture)
- **Charts**: `fl_chart`
- **PDF Export**: `pdf`, `open_file`, `share_plus`
- **Local Preferences**: `shared_preferences`

---

## Project Structure

```text
lib/
├── app/         # App configuration, theme setup, and Provider bindings
├── models/      # Domain data models
├── services/    # Supabase auth, database, and PDF export services
├── theme/       # Design tokens, spacing, radii, and semantic colors
├── viewmodels/  # State management and business logic
├── views/       # UI screens and page-specific widgets
├── widgets/     # Reusable UI components (dialogs, swipe cards, expressive refresh, form/filter controls, toasts)
└── utils/       # Formatting, math, split calculation/text parsing, haptics, and exceptions
```

---

## Getting Started

### Prerequisites

- [Flutter SDK](https://flutter.dev/docs/get-started/install) (`>= 3.47.0`, Dart `>= 3.13.0`)
- A configured [Supabase](https://supabase.com) project
- An Android/iOS emulator or physical device

### Setup

1. Clone the repository:

   ```bash
   git clone <repository_url>
   cd expense_tracker
   ```

2. Install dependencies:

   ```bash
   flutter pub get
   ```

3. Check the database schema. The [migrations](supabase/migrations/) upgrade an existing Expense Tracker database with the original tables, policies and settlement trigger. They cannot initialize an empty project. Apply any missing migrations in timestamp order (`split_creator_permissions`, `activity_and_privacy`, `payer_only_settlement`, `net_creditor_settle_up`, and `device_tokens_and_push`). Skip migrations already recorded in the target project.

4. Run the app with your project URL and client key. Never put a service-role key in the app.

   ```bash
   flutter run \
     --dart-define=SUPABASE_URL=https://your-project.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=your-anon-key
   ```

   Alternatively, put the same two values in an untracked `.env.json` file.

   ```bash
   flutter run --dart-define-from-file=.env.json
   ```

---

## Verification

Run the analyzer and Flutter tests from the project root.

```bash
flutter analyze
flutter test
```

The Flutter suite covers split ownership and privacy masking. Verify database policies separately with two test accounts in a development project. Have one account create a split paid by the other, then confirm that both can see its history. Check that only the creator can edit or delete it and only the payer can settle or reopen it.

---

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
