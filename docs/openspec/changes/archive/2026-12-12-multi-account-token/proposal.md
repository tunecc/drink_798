# Proposal

## Why

The app stores exactly one token-based identity under a single key, drops its uid/eid/phone on import, and keeps device preferences global. A user who operates more than one water account must paste tokens back and forth, loses the account identity after import, and risks a destructive logout when the server cannot resolve the account. Multi-account support is the highest-value gap against the reference implementations (life-798, ilife798) and the foundation for the usage and pricing work that follows.

## What Changes

- Add a local account store: a list of accounts, each with a stable local `accountId`, optional `uid`/`eid`, phone number, display name, main token, optional app token, status, and timestamps; plus a pointer to the current account.
- Migrate the existing single token into the first account without losing the current login session.
- Add token import from the login page and account management page:
  - single-token input (existing behavior, now persisted with identity when resolvable);
  - batch import in the qlife format `phone#mainToken#appToken`, plus plain one-token-per-line input.
- Probe imported tokens against the account-info endpoint before saving, keep the qlife main/app slot positions, verify ownership against an existing account (uid first, then phone), dedupe, and merge missing fields into an existing account instead of creating duplicates.
- Add account switching: choose the current account, reset account-scoped caches, and discard in-flight responses that belong to a previous account/token.
- Scope device selection state to the current account: last selected device, explicit default device, device notes, device order, device-list layout, and the settlement session.
- Classify token failures: `-99` marks the account expired without deleting it; transient network failures preserve the account and its tokens.
- Add an account management UI: account list with current marker and status, masked token copy, re-check, delete, and rename.
- Show a one-time risk notice explaining that tokens are stored locally and that imported tokens belong to the user's own accounts.

Non-goals:

- Score-earning tasks, recharge/refund, points exchange, desktop widgets, cloud backup, and separate token slots for points.
- The P1 work (points-as-money display, usage history, price/rate display, in-app update).
- Server-side account management or token refresh.

## Capabilities

### New Capabilities

- `account-management`: local multi-account model, token import and validation, account switching and isolation, and account lifecycle/status handling.

### Modified Capabilities

- `device-selection-preferences`: device selection preferences become scoped to the current account instead of being global to the app.
- `login-page-ui`: the token entry imports into the multi-account store and accepts batch input; the token login contract changes from single-session login to account creation, merge, and switch.

## Impact

- `lib/core/services/drink_api_service.dart`: token persistence, login, logout, and account-info probing.
- New account storage/service layer under `lib/core/` (model, store, import resolver).
- `lib/features/login/`: login controller and page (account entry, batch import).
- New account management page/controller.
- `lib/core/app_controller.dart`: startup restore, current-account change, logout behavior.
- `lib/features/home/home_controller.dart`: account-scoped preference keys and cache reset on switch.
- Shared preferences: new account keys, migration from the existing token key, namespaced device keys.
- No new package dependencies; uses existing `shared_preferences`, `dio`, `get`.
