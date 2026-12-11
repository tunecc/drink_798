---
change: multi-account-token
design-doc: docs/openspec/changes/multi-account-token/design.md
base-ref: 05c2ce24eeed21ef1237660bd50fbb1e8d8f436f
archived-with: 2026-12-12-multi-account-token
---

# Implementation Plan: Multi-Account and Token Import

<!-- comet-task-authority: docs/openspec/changes/multi-account-token/tasks.md -->

## Scope and constraints

Implement only the approved `account-management`, `device-selection-preferences`, and `login-page-ui` deltas. Keep the phone/SMS login flow, API signing, device operations, settlement behavior, and the existing `SharedPreferences` + GetX patterns. Do not add packages. Do not execute downloaded reference projects.

Global constraints:

- Business requests keep only `Authorization`, `VersionCode`, and `User-Agent`; import probing uses `ui/app/master` without `ApplicationType`.
- Tokens are never logged; the account list shows masked values; copy actions copy the full token.
- Existing global device keys remain as a rollback mirror; the account store is authoritative once present.
- Task checkboxes and completion state live only in `tasks.md`; this plan references task IDs and must not create a second checklist.
- Every implementation task follows TDD: write the failing test, run it and retain the real failure, implement the minimum, then run the focused test green.

## File map

Create:

- `lib/core/models/account.dart` — account, status, token candidate, probe and import result types.
- `lib/core/services/account_store.dart` — versioned JSON persistence, migration, legacy mirror.
- `lib/core/services/token_import_parser.dart` — pure line parsing.
- `lib/core/services/token_import_resolver.dart` — pure identity merge and notices.
- `lib/core/services/account_service.dart` — import/switch/re-check/expiry/delete orchestration.
- `lib/core/utils/account_prefs_keys.dart` — account-scoped preference key builder.
- `lib/core/utils/account_display.dart` — token masking helper.
- `lib/features/account/account_controller.dart` — account page state and actions.
- `lib/features/account/account_page.dart` — account list and import UI.
- `test/core/services/account_store_test.dart`
- `test/core/services/account_store_migration_test.dart`
- `test/core/services/token_import_parser_test.dart`
- `test/core/services/token_import_resolver_test.dart`
- `test/core/services/drink_api_service_probe_test.dart`
- `test/core/services/account_service_test.dart`
- `test/core/utils/account_prefs_keys_test.dart`
- `test/features/account/account_page_test.dart`
- `test/features/account/multi_account_flow_test.dart`

Modify:

- `lib/main.dart` — register `AccountService` before `AppController`.
- `lib/core/app_controller.dart` — initialize from the store, switch/delete navigation.
- `lib/core/services/drink_api_service.dart` — `probeToken`, credential injection, expiry callback, remove destructive logout.
- `lib/features/login/login_controller.dart` — batch import and risk notice acknowledgement.
- `lib/features/login/login_page.dart` — multi-line token form and notice dialog.
- `lib/features/home/home_controller.dart` — scoped preference keys and session snapshot guards.
- `lib/features/home/home_page.dart` — account management entry replaces logout.
- `test/features/login/fake_drink_api_service.dart` and `test/features/login/login_page_ui_test.dart` — fake seam updates.
- `test/features/home/home_page_ui_test.dart` — scoped preference and settings expectations.

## 1. Account model and store

<!-- comet-task-ref:a50f11a0-a5d9-4748-84ee-fcf4e599645f -->
<!-- comet-task-ref:744c262e-12cf-4920-848f-18f8f98d1619 -->

Files: `lib/core/models/account.dart`, `lib/core/services/account_store.dart`, `test/core/services/account_store_test.dart`.

Interfaces:

- `enum AccountStatus { active, expired }`
- `class Account { final String id, uid, eid, phone, name, token, appToken; final AccountStatus status; final DateTime createdAt, updatedAt; Account copyWith({...}); Map<String, dynamic> toJson(); factory Account.fromJson(Map<String, dynamic>); String get displayName; }`
- `class AccountStore { static const storeKey = 'drink_water_accounts_v1'; Future<void> load(); List<Account> get accounts; String? get currentAccountId; Account? get currentAccount; Future<bool> replaceAll(List<Account> accounts, {required String? currentId}); Future<bool> upsert(Account account, {bool makeCurrent = false}); Future<bool> delete(String id); Future<bool> setCurrent(String id); Future<bool> setStatus(String id, AccountStatus status); Future<bool> updateProfile(String id, {String? uid, String? eid, String? phone, String? name}); static String newAccountId(); }`
- Test seam: `AccountStore({@visibleForTesting Future<bool> Function(String key, String value)? setStringOverride})`.

Write failing tests first:

- `round trips accounts and the current id through the versioned JSON document`
- `falls back to an empty store when the stored document is corrupt`
- `upserts by uid and merges only non-empty fields while keeping the account id`
- `upserts by phone when the stored uid is empty`
- `deletes the current account and selects the first remaining account`
- `keeps the previous snapshot when persistence returns false`

Run `fvm flutter test test/core/services/account_store_test.dart` and retain the missing-class failure as RED.

Implement:

- One JSON object `{version: 1, currentAccountId, accounts: [...]}`; `Account.toJson` stores `status` as `active|expired` and ISO-8601 timestamps.
- `AccountStore.newAccountId()` uses `DateTime.now().microsecondsSinceEpoch.toRadixString(36)` plus a 4-character random base-36 suffix; never derive it from token or uid.
- Serialize mutations through a `Future` tail. Build the candidate document, call `prefs.setString` (or the test override), and commit the in-memory snapshot only when it returns true. A failed write returns false and leaves the old snapshot.
- `delete(current)` selects the first remaining account by list order; deleting the last sets `currentAccountId` to null.
- Corrupt or non-object JSON is treated as an empty store; do not throw.

Verify the focused test file passes.

## 2. Legacy migration and compatibility mirror

<!-- comet-task-ref:3e5225bf-14e6-415b-8eed-b712937ba875 -->
<!-- comet-task-ref:8e768b57-0491-4138-801c-6794edaa44fa -->

Files: `lib/core/services/account_store.dart`, `test/core/services/account_store_migration_test.dart`.

Interfaces: `AccountStore.load()` owns migration; no separate public API.

Write failing tests:

- `migrates a legacy token into the first account and selects it`
- `does not create a second account when the store already exists`
- `starts empty when neither the store nor a legacy token exists`
- `mirrors the current token and login flag into the legacy keys`
- `copies global device preferences into the migrated account namespace`
- `keeps the legacy keys when the store write fails`

Seed `SharedPreferences.setMockInitialValues` with `drink_water_app_token` (`{uid, eid, token}` JSON), `drink_water_app_is_login`, `last_selected_device_id`, `default_device_id`, `device_order`, `device_list_layout`, and `device_note_101`.

Implement in `load()`:

- If `storeKey` exists and parses, use it and mirror the current account.
- Otherwise read the legacy token map. When its token is non-empty, create one `Account` with `newAccountId()`, legacy uid/eid, status active, and current pointer; persist. If persistence fails, keep that account in memory for this launch but retry migration next launch.
- Copy legacy device values to `AccountPrefsKeys(accountId)` names: `last_selected_device_id`, `default_device_id`, `device_order`, `device_list_layout`, and every existing `device_note_<id>` key. Do not delete the global keys.
- Mirror the current account into `drink_water_app_token` as `{uid, eid, token}` and set `drink_water_app_is_login` true; when no current account exists set the flag false and remove the legacy token key.
- `setCurrent`, `upsert`, and `delete` update the mirror after a successful store write.

Verify the migration test file passes and a second `load()` creates no extra account.

## 3. Token import parser

<!-- comet-task-ref:8e1f205e-3f8b-4198-bab8-9d54b42fcc63 -->
<!-- comet-task-ref:1d2dc667-32ed-48d2-8843-2a6eddffcfb9 -->

Files: `lib/core/services/token_import_parser.dart`, `test/core/services/token_import_parser_test.dart`.

Interfaces:

- `class TokenCandidate { final int lineNumber; final String raw, phone, mainToken, appToken; }`
- `class ImportLineError { final int lineNumber; final String raw, message; }`
- `class ParsedTokenInput { final List<TokenCandidate> candidates; final List<ImportLineError> errors; }`
- `class TokenImportParser { static ParsedTokenInput parse(String raw); }`

Write failing tests:

- `parses a bare token as a main token`
- `parses a qlife line into phone, main, and app tokens`
- `treats an empty third segment as no app token`
- `ignores blank lines and surrounding whitespace`
- `reports a two-segment line and still parses the valid lines`
- `reports more than three segments`
- `reports empty input as no token`

Implement: split lines; trim; ignore empty; split on `#`; one segment -> main token; three segments -> phone (digits only, must be non-empty), main token (required), app token (optional); every other count -> error. Never abort the batch for one bad line.

Verify the focused parser test passes.

## 4. Import resolution and merge rules

<!-- comet-task-ref:ecbef970-2068-4b14-8c89-e4868e89548a -->
<!-- comet-task-ref:ebf0724b-748c-4157-8316-e35af63b3a2c -->

Files: `lib/core/services/token_import_resolver.dart`, `test/core/services/token_import_resolver_test.dart`.

Interfaces:

- `class ProbedToken { final TokenCandidate candidate; final TokenProbeResult main; final TokenProbeResult? app; }`
- `class ResolvedImport { final List<Account> accounts; final String? currentId; final int savedCount; final List<String> errors; final List<String> notices; }`
- `class TokenImportResolver { static ResolvedImport resolve({required ParsedTokenInput parsed, required List<Account> existing, required List<ProbedToken> probed, required String? currentId, required DateTime now}); }`

Write failing tests:

- `merges a valid import into the account with the same uid and keeps its id`
- `matches by phone when the stored account has no uid`
- `creates a new account for a different uid and phone`
- `collapses duplicate lines in one batch and lets the later non-empty token win`
- `skips an exact token that is already stored and adds a notice`
- `drops an invalid app token from a valid main-token line and adds a notice`
- `excludes a line whose main probe is invalid and reports its message`

Implement sequentially over `probed`:

- Main probe invalid -> error; continue.
- Exact main/app token already present on an account -> notice, no new account.
- Identity key: non-empty uid first; otherwise non-empty phone. Match existing or the working list. Update non-empty uid/eid/phone/name, main token, and app token (when the app probe is valid and non-empty); keep `id`, `createdAt`, preferences; set status active; update `updatedAt`.
- No match -> append a new account with `AccountStore.newAccountId()`.
- Empty app probe means keep the existing app token; invalid app probe means drop it and add `App token rejected; only the main token was saved`.
- Keep the existing current account when one exists; otherwise set the first saved account as current.

Verify the focused resolver test passes and no duplicate account appears for the same identity.

## 5. Probe and temporary single-token identity fix

<!-- comet-task-ref:7b86dc2b-88e3-48d6-b9fd-acf651c87d3b -->
<!-- comet-task-ref:b3d6e863-0b9b-4a6e-848e-34b0f84b6b7b -->

Files: `lib/core/models/account.dart`, `lib/core/services/drink_api_service.dart`, `test/core/services/drink_api_service_probe_test.dart`.

Interfaces:

- `enum TokenProbeFailure { rejected, expired, rateLimited, unreachable }`
- `class TokenProbeResult { final bool valid; final String uid, eid, phone, name; final TokenProbeFailure? failure; final String? message; final int? code; const TokenProbeResult.valid({...}); const TokenProbeResult.failure(...); }`
- `Future<TokenProbeResult> DrinkApiService.probeToken(String token)`

Write failing tests with the existing capturing/throwing adapters:

- `probes an accepted token and returns uid, phone, and name`
- `rejects a code-0 response with a null account`
- `maps -99 to the expired failure`
- `maps -98 to the rate-limited failure`
- `maps transport errors to unreachable`
- `sends the imported token instead of the current session token`

Implement:

- `probeToken` calls `GET $_baseUrl/ui/app/master` with `Options(headers: {'Authorization': token})`; it must not use `_authOptions()`.
- Parse `data.account`: `id` -> uid, `eid`, `pn` -> phone, `name` -> name. Non-zero codes map to expired (`-99`), rate limited (`-98`), or rejected with `msg`. `code == 0` with no account is rejected. Dio errors are unreachable.
- Change the temporary `loginWithToken` body to probe first and save `{uid, eid, token}` from the probe result, so the old path no longer discards identity. The method is removed when the login controller switches to account import.

Verify the probe tests pass and the existing request/signing tests remain green.

## 6. Account service orchestration

<!-- comet-task-ref:2a4d2764-9a96-4f1a-a7fc-dade00925b1d -->
<!-- comet-task-ref:f17347ac-82dc-4338-8e9a-3c05fde6c0f0 -->

Files: `lib/core/services/account_service.dart`, `lib/core/services/account_store.dart`, `test/core/services/account_service_test.dart`.

Interfaces:

- `class AccountImportOutcome { final int savedCount; final List<String> errors; final List<String> notices; bool get success; }`
- `class AccountRecheckResult { final bool valid; final String message; }`
- `class AccountService { AccountService({AccountStore? store, DrinkApiService? apiService}); static AccountService get to; Future<void> initialize(); List<Account> get accounts; Account? get current; String? get currentAccountId; int get sessionEpoch; Future<AccountImportOutcome> importInput(String raw); Future<bool> switchTo(String id); Future<AccountRecheckResult> recheck(String id); Future<bool> rename(String id, String name); Future<bool> delete(String id); Future<void> markExpiredIfCurrent(String token); Future<bool> isRiskNoticeAccepted(); Future<void> acceptRiskNotice(); }`

Write failing tests with an in-memory `AccountStore`, a `FakeProbeApiService extends DrinkApiService.test()` overriding `probeToken`, and mock preferences:

- `imports one accepted token and makes it current`
- `saves only accepted lines from a mixed batch in one store write`
- `skips a token already stored without probing`
- `switching updates the current id, credentials, and session epoch`
- `marks an account expired only when the failing token matches`
- `keeps status for rate-limited and unreachable results`
- `recheck moves valid to active and rejected to expired`
- `deletes the current account and falls back to the first remaining`
- `deleting the last account clears the session and legacy mirror`

Implement:

- `initialize` loads the store once, binds credentials via a new `DrinkApiService.applyCredentials({uid, eid, token})`, assigns `api.onSessionExpired = markExpiredIfCurrent`, and is idempotent.
- `importInput` parses; if there are no candidates return errors; skip candidates whose main token already exists; probe remaining main tokens sequentially; probe app tokens only when present; stop probing after `-98` but keep already probed candidates; resolve; persist `replaceAll` once; on success apply the current account and increment epoch.
- `switchTo` persists the pointer first, then applies credentials, mirrors legacy, and increments `sessionEpoch` only on success.
- `markExpiredIfCurrent` compares the failing token with the stored current account's main token before `setStatus(expired)`; never deletes.
- `delete` persists removal, applies the next current account (or clears credentials), and mirrors legacy.
- Risk notice uses `SharedPreferences` key `account_risk_notice_shown`.

Verify the focused service tests pass.

## 7. Login page batch import and risk notice

<!-- comet-task-ref:ca079782-8dcb-4bb6-8d8f-4e4ed1fc22d6 -->
<!-- comet-task-ref:64cd5a8e-668f-44d5-bdad-cea5bcf58caf -->

Files: `lib/features/login/login_controller.dart`, `lib/features/login/login_page.dart`, `test/features/login/login_page_ui_test.dart`, `test/features/login/fake_drink_api_service.dart`.

Interfaces:

- `LoginController({DrinkApiService? apiService, AccountService? accountService})`
- `Future<void> LoginController.loginWithToken()` uses `AccountService.importInput`.
- `Future<bool> ensureRiskNoticeAccepted()`; `Future<void> acceptRiskNotice()`.

Write failing widget tests:

- `token form accepts multiple lines`
- `a successful single import reaches home`
- `a partially valid batch saves accepted accounts and reports rejected lines`
- `a rejected token stays on the form with the service message`
- `the first token entry shows the risk notice and acknowledgement persists`

Implement:

- Add the optional `AccountService` dependency; production resolves `Get.find<AccountService>()`.
- On submit, call `importInput(tokenController.text)`. If `savedCount == 0`, show the first error as the failure snackbar and stay on the form. If saved, show success, optionally list notices/errors, and `Get.offAll(() => const HomePage())`.
- Change the token field to `maxLines: 5`, label it as accepting one token per line or `phone#mainToken#appToken`, and keep the existing `Key('tokenField')` and back navigation.
- On tapping the token entry, check the notice; if not accepted, show an AlertDialog with the local-storage/self-owned-account text and an acknowledgement action; only then switch to the token form. Persist the acknowledgement through `AccountService`.
- Remove `FakeDrinkApiService.tokenLoginCalls` expectations that depend on the old method; use a fake `AccountService` for token import tests.

Verify the focused login tests and the existing phone/SMS tests pass.

## 8. Application wiring and startup

<!-- comet-task-ref:008f137d-1ff8-419c-9948-166826901a71 -->
<!-- comet-task-ref:0a0f25de-ec99-4b5d-82b7-f97a44d62286 -->

Files: `lib/main.dart`, `lib/core/app_controller.dart`, `lib/core/services/drink_api_service.dart`, `test/core/app_controller_account_test.dart`, login fakes.

Interfaces:

- `AppController({AccountService? accountService})`
- `Future<void> AppController.switchAccount(String id)`
- `Future<void> AppController.logout()` remains the "no account" exit and navigates to login.
- `DrinkApiService.applyCredentials({required String uid, required String eid, required String token})`, `void clearCredentials()`, `String get activeToken`, `void Function(String token)? onSessionExpired`.

Write failing tests:

- `startup restores the current account from the store`
- `startup reads a migrated legacy token as the current account`
- `switching accounts deletes HomeController and navigates to a fresh HomePage`
- `deleting the last account clears credentials and returns to login`

Implement:

- `main()` registers `Get.put(AccountService())` before `Get.put(AppController())`.
- `AppController.checkAndGetLoginStatus` awaits `accountService.initialize()` and reports `current != null`.
- `switchAccount` awaits `switchTo`, deletes `HomeController`, deletes `AccountController` if registered, and `Get.offAll(() => const HomePage())`.
- `logout` clears credentials/store current through the service, sets `isLoggedIn` false, deletes `LoginController`, and navigates to `LoginPage`.
- `DrinkApiService._initToken` keeps the legacy parse as the construction-time fallback. `AccountService.initialize` then applies the stored current account through `applyCredentials`, so the store becomes authoritative before any authenticated request.
- Add `onSessionExpired`; `getDeviceList` calls it when `data.account == null` or the body code is `-99`, returns the existing `{"id": "error", "name": "登录已过期"}` sentinel, and never calls `logout()`.
- Change the home sentinel branch to show the expiry prompt and stay on the home page instead of deleting `LoginController` and navigating to login, so the expired account remains reachable through settings → account management.
- Remove `loginWithToken` from `DrinkApiService` and update the fake service/tests to the account import path.

Verify the startup/navigation tests, the full `test/features/login` directory, and the request tests pass.

## 9. Per-account device preferences

<!-- comet-task-ref:4e7c9283-16cc-4ea9-9f5a-025492c0d8a6 -->
<!-- comet-task-ref:74e8eac5-021c-481c-aff5-a5d886aeedfd -->

Files: `lib/core/utils/account_prefs_keys.dart`, `lib/features/home/home_controller.dart`, `test/core/utils/account_prefs_keys_test.dart`, `test/features/home/home_page_ui_test.dart`.

Interfaces:

- `class AccountPrefsKeys { const AccountPrefsKeys(this.accountId); final String? accountId; String key(String name); String note(String deviceId); String get notePrefix; }`
- `String maskToken(String token)` in `lib/core/utils/account_display.dart` returns the first four and last four characters with `****` between, or a fixed mask for values shorter than eight characters.
- `HomeController({DrinkApiService? apiService, AccountService? accountService})`; when `accountService` is omitted, use a registered `AccountService` if present, otherwise the unscoped fallback.
- `AccountPrefsKeys get _keys => AccountPrefsKeys(_accountService?.currentAccountId);`

Write failing tests:

- `unscoped keys equal the legacy names`
- `scoped keys use account:<id>:<name>`
- `device notes use the scoped device_note prefix`
- `a controller with account A loads A's default, last selection, order, notes, and layout`
- `a controller with account B does not see A's preferences`

Implement:

- Route every `_prefs` read/write through `_keys.key(...)` or `_keys.note(...)`: layout, note load/save, order load/save, default/last selection read/write/remove, and note enumeration.
- Keep `_setPreference`/`_removePreference` test seams working by passing the scoped key to them.
- When no `accountService` is supplied or no current account exists, use the legacy global names so existing tests and logged-out contexts keep working.

Verify the new key tests and the existing `test/features/home` preference tests pass.

## 10. Session snapshot guard for home loads

<!-- comet-task-ref:7e46e310-842b-4ed6-8b69-87cfee4c5b6a -->
<!-- comet-task-ref:92d0010e-e0bc-4d87-9e59-81dc83807977 -->

Files: `lib/features/home/home_controller.dart`, `test/features/home/home_page_ui_test.dart` (or a focused `test/features/home/home_account_switch_test.dart`).

Write a failing test:

- `a device list started under account A does not update the page after switching to account B`

Use a fake API with a `Completer` for `getDeviceList`, a real `AccountService` with two accounts, and `switchTo` between the request start and completion.

Implement:

- In `loadDevices` and `_loadBalances`, capture `sessionEpoch` and `currentAccountId` before the await. After the await, return without writing observables when either changed or the controller is closed.
- Do the same guard around settlement report callbacks that write account-scoped state.
- Rely on controller recreation for preference caches; do not add a manual field-by-field reset.

Verify the late-response test and the full home test directory pass.

## 11. Account management page

<!-- comet-task-ref:f2064e31-e6c5-4d25-b5da-c75bb37a5573 -->
<!-- comet-task-ref:3725c49e-4231-4501-a5fa-f4b50d919820 -->

Files: `lib/features/account/account_controller.dart`, `lib/features/account/account_page.dart`, `lib/features/home/home_page.dart`, `test/features/account/account_page_test.dart`.

Interfaces:

- `AccountController({AccountService? accountService})` with `RxList<Account> accounts`, `Future<void> importTokens(String raw)`, `Future<void> select(String id)`, `Future<void> recheck(String id)`, `Future<void> rename(String id, String name)`, `Future<void> remove(String id)`, `void copyToken(Account account)`.
- Page keys: `accountPageKey`, `accountImportButtonKey`, `accountTileKey(String id)`, `accountCopyKey(String id)`, `accountRecheckKey(String id)`, `accountDeleteKey(String id)`.

Write failing widget tests:

- `lists accounts with the current marker and active/expired status`
- `shows masked tokens and copies the full token`
- `renames an account`
- `rechecks and reflects active/expired transitions`
- `deletes a non-current account without changing the current one`
- `deletes the current account and selects the first remaining`
- `deletes the last account and returns to login`

Implement:

- Account page lists `service.accounts`; current row gets a marker; token text uses `maskToken` (first 4 + `****` + last 4, fixed mask for short values).
- Actions call the service and refresh the list. Delete uses a confirmation dialog. Copy uses `Clipboard.setData` with the full token.
- Import entry opens a multi-line dialog/page and calls `importTokens`; surface per-line errors and notices.
- Add `ListTile('账号管理')` to the home settings sheet and remove the logout tile and its confirm dialog. Tapping pushes `AccountPage`.
- `select` delegates to `AppController.switchAccount` so navigation resets the home controller.

Verify the account page tests and the home settings/UI tests pass.

## 12. Non-destructive expiry regression

<!-- comet-task-ref:f2337f54-21a8-45d0-92a5-ee96e82dcadc -->
<!-- comet-task-ref:64b4750f-00b4-4380-9d36-8f9c80959fcc -->

Files: `lib/core/services/drink_api_service.dart`, `lib/core/services/account_service.dart`, `lib/features/home/home_controller.dart`, `test/core/services/drink_api_service_probe_test.dart`, `test/features/account/multi_account_flow_test.dart`.

Write failing regressions:

- `an account-null master response keeps the stored token and reports expiry`
- `a -99 response marks only the matching current account expired`
- `an expired current account keeps the home page reachable instead of navigating to login`
- `an explicit delete still clears the session and legacy mirror`

Implement:

- Ensure `getDeviceList` never calls `logout()`; it emits the sentinel, invokes `onSessionExpired(activeToken)`, and returns.
- Ensure `markExpiredIfCurrent` checks the token before changing status; no network/`-98` path calls it.
- Keep the home expiry prompt without navigating to login, so expired accounts remain selectable in the account page.

Verify the regressions, the account page suite, and the login flow pass.

## 13. Integration verification

<!-- comet-task-ref:f9da4c02-886c-4c08-a66c-866b569b7430 -->
<!-- comet-task-ref:c4ff7358-1401-4cdd-841e-5de105a14853 -->

Files: `test/features/account/multi_account_flow_test.dart`.

Add one end-to-end test with seeded preferences:

- Seed a legacy token and global device keys; initialize the service; assert one migrated account, the same device selection, and the legacy mirror.
- Import a batch with a duplicate uid and one invalid line; assert merge, notices, and one store write.
- Switch accounts and assert independent device defaults and balances.
- Simulate `-99`; assert the account remains with expired status and notes.
- Delete the last account; assert the session is cleared and login is the destination.

Run:

- `fvm flutter analyze`
- `fvm flutter test`
- `git status` and `git diff --stat`; confirm only this change plus pre-existing worktree files are present.

Then run the Build standard review, fix CRITICAL/IMPORTANT findings, record the real commands and results, check off the completed tasks in `tasks.md`, and submit Build evidence through Comet.
