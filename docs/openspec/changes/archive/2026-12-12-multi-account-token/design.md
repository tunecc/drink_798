---
comet_change: multi-account-token
role: technical-design
canonical_spec: openspec
archived-with: 2026-12-12-multi-account-token
status: final
---

# Design

## Context

See `proposal.md` for motivation and `specs/` for the behavior contract. The current implementation keeps one token map under the `drink_water_app_token` preference, mirrors a boolean under `drink_water_app_is_login`, and treats the token as the only session. `DrinkApiService.loginWithToken` validates against `ui/app/master` and then saves `{uid: "", eid: "", token}` — the server-returned identity is discarded. `getDeviceList` calls `logout()` whenever `data.account` is null, which deletes the only token.

Device preferences are global keys (`last_selected_device_id`, `default_device_id`, `device_note_<id>`, `device_order`, `device_list_layout`), read directly from `SharedPreferences` in `HomeController`. The settlement session is in-memory (`_sessionStartedAt`). Login state is a single `RxBool` in `AppController`; home settings expose a destructive logout action.

Constraints:

- No new packages. Storage is `shared_preferences`; state/DI is GetX.
- Business requests may only send `Authorization`, `VersionCode`, `User-Agent` (see `specs/drink-api-signing`); import probing must reuse `ui/app/master` without `ApplicationType`.
- Existing tests inject fake `DrinkApiService` instances and seed global preference keys, so the change must preserve those seams where practical.

## Goals / Non-Goals

**Goals:**

- One source of truth for accounts with a stable local ID, atomic persistence, and idempotent migration.
- Import pipeline split into pure parsing/resolution and a thin network probe, so merge and dedupe rules are unit-testable.
- Account switching that leaves no previous-account data visible, including late async responses.
- Per-account device preferences without rewriting the home page's preference logic.
- Non-destructive handling of `-99`.

**Non-Goals:**

- Platform auto-detection through points-channel probes (`acc/score/mission-lst` with `ApplicationType`); this would contradict the current header contract and is unnecessary because the qlife input format names the slots.
- Token refresh, encrypted storage, clipboard hardening, cloud backup, and multi-account widgets.
- Changing the SMS login protocol or the API signing rules.

## Decisions

### 1. Account store as a single versioned JSON document

New `AccountStore` persists one JSON object under `drink_water_accounts_v1`:

```json
{
  "version": 1,
  "currentAccountId": "m3k2...",
  "accounts": [
    {
      "id": "m3k2...",
      "uid": "123",
      "eid": "",
      "phone": "13800138000",
      "name": "昵称",
      "token": "main-token",
      "appToken": "app-token",
      "status": "active",
      "createdAt": "2026-12-12T...",
      "updatedAt": "2026-12-12T..."
    }
  ]
}
```

- `accountId` is generated locally (`microsecondsSinceEpoch` in base 36 plus a short random suffix). It is never derived from a token or uid, because both can be missing or change.
- `status` is `active` or `expired`.
- Mutations run through a serialized write queue: build the next document from the in-memory snapshot, persist it, and only then commit the snapshot. This avoids lost updates when a probe callback and a user action overlap.
- Alternatives considered: one preference key per account (many partial writes, hard to keep `currentAccountId` consistent), and a database (unnecessary dependency for a handful of records).

### 2. Legacy values stay as a compatibility mirror

`AccountStore.load()` runs migration once:

1. If `drink_water_accounts_v1` exists and parses, use it.
2. Otherwise read `drink_water_app_token`; if it holds a non-empty token, create one account with that token and any stored uid/eid, set it current, and write the store.
3. Copy global device preferences into that account's namespaced keys.
4. Keep the legacy token key and global device keys in place, mirroring the current account's token into `drink_water_app_token` and keeping `drink_water_app_is_login` true.

Keeping the mirror means a downgrade to the previous app version still finds a usable token, and a failed store write leaves the old session intact. The store remains authoritative: when it exists, legacy values are never read as state. The mirror is updated on import and on account switch.

If the store write fails, migration is not marked complete, the legacy keys are untouched, and the app continues on the legacy token path for that launch.

### 3. Layering: store, pure resolver, orchestrating service, network service

- `AccountStore` — persistence only (load/save, list, upsert, remove, set current, expiry, migration).
- `TokenImportParser` — pure parsing of raw input into candidates:
  - blank lines ignored;
  - one segment = bare main token;
  - three segments = `phone#mainToken#appToken` (empty third segment means no app token);
  - two or more than three segments = malformed line with its own error.
- `TokenImportResolver` — pure merge rules: identity matching by uid first then phone, duplicate collapse within a batch, notices for merged/discarded values.
- `AccountService` — orchestration: parse, probe, resolve, persist, switch, re-check, delete.
- `DrinkApiService` — network only: `probeToken(token)` plus existing business calls.

Dependency direction is `AccountService → AccountStore`, `AccountService → DrinkApiService`, with no reverse dependency. `DrinkApiService` keeps the active credentials map but receives it from `AccountService.setActiveAccount(account)`. This avoids a circular dependency and keeps the existing request tests usable.

Alternative considered: put import logic inside `DrinkApiService`. It would mix persistence and networking, and make merge rules hard to test without HTTP.

### 4. Probe contract

`probeToken` sends `GET ui/app/master` with `Authorization: <token>` and the normal headers, never using the current session's options. Outcomes:

- `code == 0` and `data.account` is an object → valid; read `id` as uid, `eid`, `pn` as phone, `name`.
- `code == 0` and `data.account == null` → rejected.
- non-zero `code` → rejected with the server message; `-99` is reported as expired, `-98` as rate limited.
- transport error → unreachable, distinct from rejected.

Import rule: a line with a main token fails if the main probe fails. A line with both tokens succeeds with the main token even if the app-token probe fails; the app token is dropped and a notice is added. Only validated values are written; the batch is persisted in one store write. Probes run sequentially, and a `-98` stops further probes while already validated candidates are still saved.

Duplicate handling: an import whose main token already exists on an account skips the network probe and is reported as already present. Within a batch, candidates resolving to the same uid (or phone when uid is empty) collapse to one, last non-empty token wins.

### 5. Switching resets controllers, not just tokens

`AccountService.switchTo(id)`:

1. Persist the new `currentAccountId`.
2. Push the account credentials into `DrinkApiService`.
3. Update the legacy mirror.
4. Increment an in-memory `sessionEpoch`.

`AppController.switchAccount(id)` then deletes `HomeController` and any account page controller and navigates to a fresh `HomePage`, mirroring the existing logout navigation pattern. The new `HomeController` reads the new account's scoped keys and reloads balances, devices, and settlement state, so no manual reset of every observable is needed.

Stale-result guard: `HomeController` captures `sessionEpoch` and the current account ID before an async load and compares both after the await before writing to observables. `DrinkApiService` captures the token used by each request; an auth failure marks an account expired only when that token still matches the stored current account. This prevents a late `-99` from a previous account from expiring the new one.

Alternative considered: keeping one `HomeController` and resetting each field. It is easier to miss a field (note sheet, reorder state, settlement attempt counter), and controllers already survive route changes unless deleted.

### 6. Device preference key namespacing

Add `AccountPrefsKeys` with `scope(accountId)`:

- no current account → return the existing global keys (keeps widget tests and logged-out behavior working);
- current account → prefix every key with `account:<id>:` (for example `account:m3k2:last_selected_device_id`, `account:m3k2:device_note:101`).

`HomeController` routes every preference read/write through this helper. Device notes are enumerated by prefix so migration and account deletion can find them. Migration copies global values into the migrated account's namespace but does not delete the globals, preserving rollback. The settlement session is in-memory and resets naturally when the controller is recreated.

Alternative considered: storing all account preferences inside the account JSON. It would make one document even larger and couple device UI to the account store; namespaced keys keep the existing read/write flow.

### 7. Non-destructive expiry

- `DrinkApiService` exposes a hook or result metadata for auth failures. `getDeviceList` no longer calls `logout()`; when `data.account` is null it returns the existing `"登录已过期"` sentinel so the current UI path keeps working, and asks `AccountService.markExpiredIfCurrent(token)`.
- `markExpiredIfCurrent` only changes status when the token matches the stored account's main token. It never deletes tokens or preferences.
- `-98` rate limiting and network errors leave status untouched.
- Re-checking an account probes its main token: valid → `active` and profile refresh; rejected → `expired`; unreachable → unchanged plus a message.
- Re-importing a valid token for an expired account sets it back to `active` and keeps the same `accountId`.

Alternative considered: deleting expired accounts automatically. It loses device notes and makes recovery from a transient server bug impossible.

### 8. UI placement and logout semantics

- Login page: the token entry opens a multi-line token form (one token or batch). Submit calls `AccountService.importInput`. On success, navigate to home. The risk notice is a one-time dialog keyed by `account_risk_notice_shown`.
- Account management: new page opened from home settings. It lists accounts with current marker, name/phone, status, masked token, and actions: select, re-check, rename, copy full token, delete.
- Delete confirms; deleting the current account selects the first remaining account or, when none remain, clears the active session and returns to login.
- The old home logout action is replaced by the account management entry and account deletion. A token-based account cannot be "logged out" without either keeping a hidden session or deleting the account, so account deletion is the explicit operation. This is the one intentional removal from the existing settings sheet and will be called out in the Open summary.

### 9. Masking and risk notice

`maskToken(String)` returns the first four and last four characters with `****` between, or a fixed mask for short values. The account list and token form preview use it. Copy actions always copy the full token and never log it. The risk notice text explains local storage and self-owned accounts only.

### 10. Testing strategy

Test-first units (no Flutter widgets):

- account store: JSON round trip, corrupted store fallback, queued writes, upsert merge, delete-current fallback, migration idempotence, legacy mirror update;
- import parser: bare token, qlife line, empty app segment, blank lines, malformed line isolation, empty input;
- resolver: uid match, phone fallback, different identity, duplicate lines, last-token-wins, notices;
- preference keys: scoped and unscoped forms, note prefix enumeration;
- probe/expiry: valid, rejected, network failure, `-99` marks only the matching account, `-98` and network leave status unchanged;
- switch: current pointer, credentials mirror, epoch increment, stale completion ignored.

Widget tests:

- login token form: single import success, partially valid batch, rejected token message, first-use risk notice;
- account page: list, current marker, masked token, copy, re-check states, delete current/non-current/last;
- home settings: account management entry and switch navigation.

Existing tests that seed global device keys keep working through the unscoped fallback; tests that assert token login calling `DrinkApiService.loginWithToken` are updated to the account service seam.

## Risks / Trade-offs

- [Shared preferences are plaintext] → Same exposure as today; tokens are masked in UI, never logged, and the risk notice sets expectations. Encrypted storage is deferred.
- [Migration writes can fail or be interrupted] → Store write precedes legacy mirror changes; on failure the legacy path remains usable and migration retries next launch. Tests cover partial and repeated runs.
- [Keeping legacy keys duplicates tokens] → Deliberate rollback compatibility; the store is authoritative and the mirror is only one account.
- [Deleting the current account loses its device notes] → Deletion is confirmed and explicit; expired accounts are retained so accidental data loss requires a deliberate delete.
- [Batch probing is slow for large lists] → Probes are sequential and skip already stored tokens; a rate-limit response stops the remaining probes and saves validated entries.
- [Removing the logout action changes an existing interaction] → Account deletion covers the same intent; the account page states what will be removed.
- [Global preference fallback for logged-out/test contexts] → Production always has a current account after migration, so scoping applies; the fallback exists to keep the behavior defined before login.

## Migration Plan

1. Add the store, parser, resolver, and service without changing existing call sites.
2. Switch `DrinkApiService` init and `AppController` login checks to the store, with legacy fallback.
3. Migrate global device preferences when the first account is created; keep globals for rollback.
4. Replace the token form and add the account page; remove the old logout action.
5. Rollback: the previous app version still reads `drink_water_app_token` and the global device keys, which remain populated.

## Open Questions

None.
