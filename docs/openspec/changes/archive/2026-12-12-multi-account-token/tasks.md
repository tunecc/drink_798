# Tasks

## 1. Account model and store

- [x] 1.1 Add failing unit tests for the account store covering JSON round trip, corrupted-store fallback, upsert merge by uid then phone, deleting the current account, and a failed persistence leaving the previous snapshot intact; verify the RED run fails because the store does not exist yet. <!-- comet-task:a50f11a0-a5d9-4748-84ee-fcf4e599645f -->
- [x] 1.2 Implement `AccountModel`, `AccountStatus`, and `AccountStore` with a stable local ID, one versioned JSON document under `drink_water_accounts_v1`, a serialized write queue, and commit-after-persist semantics; verify the focused store tests pass. <!-- comet-task:744c262e-12cf-4920-848f-18f8f98d1619 -->
- [x] 1.3 Add failing migration tests covering legacy token to first account, idempotent repeated load, first install with no token, legacy token mirror updates, and global device-preference copy into the migrated account namespace; verify the RED run fails because migration is missing. <!-- comet-task:3e5225bf-14e6-415b-8eed-b712937ba875 -->
- [x] 1.4 Implement startup migration, the legacy token/login mirror, and device-preference copy while keeping legacy values on write failure; verify the migration tests pass and a second load creates no extra account. <!-- comet-task:8e768b57-0491-4138-801c-6794edaa44fa -->

## 2. Token import parsing and resolution

- [x] 2.1 Add failing parser tests for one bare token, a qlife `phone#mainToken#appToken` line, an empty third segment, blank lines, a two-segment malformed line, more than three segments, and input with no token; verify the RED run fails because parsing is missing. <!-- comet-task:8e1f205e-3f8b-4198-bab8-9d54b42fcc63 -->
- [x] 2.2 Implement `TokenImportParser` returning candidates and per-line errors without aborting the batch; verify the parser tests pass, including that one malformed line does not discard valid lines. <!-- comet-task:1d2dc667-32ed-48d2-8843-2a6eddffcfb9 -->
- [x] 2.3 Add failing resolver tests for uid match, phone fallback when uid is empty, different identity creating a new account, duplicate lines in one batch, last non-empty token winning, merge notices, and dropping an invalid app token while keeping a valid main token; verify the RED run fails because resolution is missing. <!-- comet-task:ecbef970-2068-4b14-8c89-e4868e89548a -->
- [x] 2.4 Implement `TokenImportResolver` as pure merge rules over existing accounts and probe results; verify the resolver tests pass and no duplicate account is produced for the same identity. <!-- comet-task:ebf0724b-748c-4157-8316-e35af63b3a2c -->

## 3. Probe and account service

- [x] 3.1 Add failing `DrinkApiService.probeToken` tests using the injectable HTTP adapter for accepted, rejected, `data.account == null`, `-99`, `-98`, and transport-error responses; verify the RED run fails because the probe method is missing. <!-- comet-task:7b86dc2b-88e3-48d6-b9fd-acf651c87d3b -->
- [x] 3.2 Implement `probeToken` against `ui/app/master` with an explicit token, returning distinct valid/rejected/expired/rate-limited/unreachable outcomes, and remove the identity-dropping save path from the old single-token login; verify the probe tests and the existing request/signing tests pass. <!-- comet-task:b3d6e863-0b9b-4a6e-848e-34b0f84b6b7b -->
- [x] 3.3 Add failing `AccountService` tests covering single import, partially valid batch with one store write, skipping an already stored token, switching the current account, marking expired only when the failing token matches, `-98`/network leaving status intact, re-check transitions, and deleting the current account with fallback selection; verify the RED run fails because the service is missing. <!-- comet-task:2a4d2764-9a96-4f1a-a7fc-dade00925b1d -->
- [x] 3.4 Implement `AccountService` orchestration for import, switch, re-check, expiry, delete, and the active-credentials/epoch handoff to `DrinkApiService`; verify the service tests pass and the store is written once per batch. <!-- comet-task:f17347ac-82dc-4338-8e9a-3c05fde6c0f0 -->

## 4. Login and application wiring

- [x] 4.1 Add failing login widget tests for the multi-line token form, a successful single import reaching home, a partially valid batch preserving accepted accounts, a rejected token staying on the form with its message, and the first-import risk notice; verify the RED run fails on the current single-line form. <!-- comet-task:ca079782-8dcb-4bb6-8d8f-4e4ed1fc22d6 -->
- [x] 4.2 Update `LoginController` and `LoginPage` to use the account import service, show the one-time risk notice, and render batch input while keeping the phone/SMS flow and token form back navigation unchanged; verify the login tests and the existing phone-flow tests pass. <!-- comet-task:64cd5a8e-668f-44d5-bdad-cea5bcf58caf -->
- [x] 4.3 Add failing startup and navigation tests for restoring the current account, reading a migrated legacy token, deleting the last account returning to login, and switching accounts replacing the home controller; verify the RED run fails because startup still uses the single token flag. <!-- comet-task:008f137d-1ff8-419c-9948-166826901a71 -->
- [x] 4.4 Wire `AppController` and `DrinkApiService` initialization to the account store, update test fakes/seams for the new import path, and make `getDeviceList` report expiry without deleting the account; verify the startup/navigation tests and the full login test directory pass. <!-- comet-task:0a0f25de-ec99-4b5d-82b7-f97a44d62286 -->

## 5. Per-account device preferences

- [x] 5.1 Add failing tests for `AccountPrefsKeys` scoped and unscoped forms and for `HomeController` loading a different default, last-selected device, order, notes, and layout per account; verify the RED run fails because the keys are still global. <!-- comet-task:4e7c9283-16cc-4ea9-9f5a-025492c0d8a6 -->
- [x] 5.2 Implement `AccountPrefsKeys` and route every `HomeController` preference read/write and note enumeration through it, keeping the unscoped fallback when no account exists; verify the new scoped tests pass and the existing home preference tests remain green. <!-- comet-task:74e8eac5-021c-481c-aff5-a5d886aeedfd -->
- [x] 5.3 Add a failing late-response test where a device or balance load started under account A completes after switching to account B and must not change B's visible state; verify the RED run fails because no account snapshot guard exists. <!-- comet-task:7e46e310-842b-4ed6-8b69-87cfee4c5b6a -->
- [x] 5.4 Add account/session snapshot guards to `HomeController` async loads and reset account-scoped state when the controller is recreated after a switch; verify the late-response test and the home test directory pass. <!-- comet-task:92d0010e-e0bc-4d87-9e59-81dc83807977 -->

## 6. Account management interface

- [x] 6.1 Add failing account page widget tests for the account list, current marker, active/expired status, masked token display, copying the full token, rename, re-check, delete confirmation, deleting the current account with fallback selection, and deleting the last account returning to login; verify the RED run fails because the page does not exist. <!-- comet-task:f2064e31-e6c5-4d25-b5da-c75bb37a5573 -->
- [x] 6.2 Implement the account page/controller and the token import entry, then add the account management entry to the home settings sheet in place of the old logout action; verify the account page tests and the home settings/UI tests pass. <!-- comet-task:3725c49e-4231-4501-a5fa-f4b50d919820 -->
- [x] 6.3 Add a failing regression test that the old destructive logout path is no longer triggered by an unresolved account response, while an explicit account deletion still clears the session; verify the RED run fails on the current `getDeviceList` logout call. <!-- comet-task:f2337f54-21a8-45d0-92a5-ee96e82dcadc -->
- [x] 6.4 Remove the destructive logout call, surface the expired state in the account page and home error path, and verify the regression test, the login flow, and the full widget test suite pass. <!-- comet-task:64b4750f-00b4-4380-9d36-8f9c80959fcc -->

## 7. Integration verification

- [x] 7.1 Run `fvm flutter analyze` and `fvm flutter test`; verify there are no analyzer errors and no failing tests, and confirm the Git diff contains only this change plus pre-existing worktree changes. <!-- comet-task:f9da4c02-886c-4c08-a66c-866b569b7430 -->
- [x] 7.2 Walk the spec scenarios with seeded legacy preferences: migration keeps the same account and device, batch import merges duplicates, switching isolates device preferences and balances, `-99` keeps the account, and deleting the last account returns to login; record the observed results as verification evidence. <!-- comet-task:c4ff7358-1401-4cdd-841e-5de105a14853 -->

## Workflow follow-up

- Complete the Classic Design, Build, Verify, and Archive phases after the Open artifacts are approved.
