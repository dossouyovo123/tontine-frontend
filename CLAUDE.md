# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Flutter app (Dart package `tontine`, displayed as "J-solution") for administering a tontine: members, weekly contributions, distributions, sanctions, motorcycle top-ups, expenses and yearly profits. It is the client of a separate Laravel REST API. The UI and domain vocabulary are in French.

## Commands

```bash
flutter pub get
flutter run                                   # admin app, lib/main.dart
flutter analyze
flutter test
flutter test test/widget_test.dart            # one file
flutter test --plain-name "test name"         # one test
flutter build apk --release                   # needs android/app/my-release-key.jks, not in git
dart run flutter_launcher_icons               # regenerate icons from assets/images/logo.jpeg
```

`test/widget_test.dart` is still the default counter template: it never pumps the app, so it fails. There is no real test coverage yet.

## Architecture

**`lib/Core/Tontine_store.dart` is the whole data layer**: business constants (`kSeuilEligibilite`, `kSanctionRetard`, ...), models (`TontineModel`, `Membre`), the HTTP client (`ApiService`), `ApiException` and the global state (`TontineStore`).

- `ApiService()` and `TontineStore()` are factory singletons, called directly from pages. `main.dart` also registers the store with `provider`, but no page reads it that way: reactive pages wrap their body in `ListenableBuilder(listenable: TontineStore(), ...)`.
- `ApiService.req()` handles JSON calls and the bearer token (stored in `SharedPreferences` under `api_token`). Expense creation and update use multipart requests instead, and the member PDF export uses a raw GET. `ApiService.baseUrl` reads `--dart-define=API_URL=...` and defaults to production; the "Local" VS Code launch config points it to `127.0.0.1:8000`.
- The store only holds members, tontines and contribution statuses (`membreId -> semaine -> statut`). Distributions, sanctions, expenses, profits and top-ups are fetched by each page into its own `State`, mostly as raw `Map<String, dynamic>`.
- Contribution mutations call the API first, then mirror the result locally with `encaisserLocal` / `annulerLocal`, which also recompute the member's totals and eligibility. Cancelling needs the server id, kept through `saveCotisationId` / `getCotisationId`.
- Pages catch `ApiException` and display `e.firstError ?? e.message` (Laravel validation errors). Only `DashboardPage` handles a 401 by redirecting to login.

**Navigation**: `/login` and `/main` are the only named routes; everything else uses `MaterialPageRoute`. `MainNavigation` keeps its five tabs alive in an `IndexedStack`, so a tab's `initState` runs once per session and does not reload data on tab change. `main.dart` also contains the "Plus" menu, the distribution and sanction history pages and the admin profile page.

**Session order matters**: on logout, call `ApiService().logout()`, then `TontineStore().reset()`, then navigate. Do not load members from `LoginPage`: `MainNavigation` does it after the first frame, and doing both previously caused a race that produced 401s.

**Unwired code**: the member-facing app (`lib/main_member.dart` and `lib/Member/`) is a mockup with hardcoded data, no `main()` and no API calls. `RegisterPage` and `admin/NotificationsPage` are not reachable from the running app either.

## Domain rules

- A year has 52 weeks. Week 1 starts on the first Saturday of January, and Saturday is the contribution day. This calculation lives in `TontineStore` and is duplicated in `DashboardPage`; change both.
- The weekly amount is specific to each member (`Membre.montantCotisation`, falling back to the member's tontine). `kMontantHebdo` is only a last-resort fallback; do not use it for calculations or display.
- A member becomes eligible for a motorcycle after 12 contributed weeks, and loses their money if they leave with less than 50,000 CFA contributed.

## Gotchas

- File name casing is inconsistent across `lib/` (`Complementspage.dart`, `DepensesPage.dart`, `Tontine_store.dart`). Imports must match the file on disk exactly, or they break on case-sensitive filesystems (Linux, CI).
- The Android application id and namespace are still `com.example.untitled3`.
