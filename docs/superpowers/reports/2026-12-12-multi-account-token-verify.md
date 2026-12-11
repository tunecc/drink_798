# Verification Report: multi-account-token

- date: 2026-12-12
- verifier: current Claude Code session, Comet Classic Verify
- review_mode: standard
- scope: the approved multi-account-token change; 35 working-tree entries all belong to this change
- base: `05c2ce24eeed21ef1237660bd50fbb1e8d8f436f` on branch `comet/multi-account-token`

## Acceptance coverage

### account-management

| Requirement | Result | Evidence |
| --- | --- | --- |
| Persist multiple accounts with stable local identity | passed | `account_store_test.dart`: upsert by uid/phone keeps the id, corrupt document falls back empty, failed persistence keeps the previous snapshot; `account_store_migration_test.dart`: restart-style reload creates no second account |
| Migrate the legacy single token | passed | `account_store_migration_test.dart`: migrates legacy token and selects it, idempotent second load, first install stays empty, legacy mirror updated, legacy keys kept when the store write fails; `multi_account_flow_test.dart`: `migration keeps the legacy account and its device preferences` |
| Import a single token or a batch | passed | `token_import_parser_test.dart` covers bare token, qlife `phone#mainToken#appToken`, missing third segment, blank lines, two/three-plus segment malformed lines and empty input; `login_page_ui_test.dart`: multi-line batch field, rejected line does not discard accepted lines |
| Validate tokens before saving | passed | `drink_api_service_probe_test.dart` covers accepted, rejected, `data.account == null`, `-99`, `-98`, transport error and string-typed codes; `token_import_resolver_test.dart`: invalid main line excluded, invalid app token dropped while the main token is saved; `login_page_ui_test.dart`: rejected token stays on the form and is not persisted |
| Merge imports into existing accounts by identity | passed | `token_import_resolver_test.dart`: uid match keeps id, phone fallback when uid is empty, different identity creates a new account, duplicate batch lines collapse with the later token winning, exact duplicate skipped with a notice; `account_service_test.dart`: duplicate token skipped without probing |
| Switch the current account without leaking previous data | passed | `multi_account_flow_test.dart`: `switching accounts isolates device preferences and balances`; `app_controller_account_test.dart`: switching deletes `HomeController` and opens a fresh `HomePage`; `home_account_prefs_test.dart`: a device list started under account A does not update after switching; `account_service_test.dart`: epoch increments and already-current switch stays unchanged |
| Account status changes are non-destructive | passed | `multi_account_flow_test.dart`: `-99 keeps the account and only marks it expired`; `drink_api_service_session_test.dart`: 5xx and malformed responses do not report expiry; `account_service_test.dart`: expiry only for the failing token, `-98`/unreachable leave status intact, re-check moves status both ways; resolver revives an expired account in place on a matched import |
| Manage accounts from the account interface | passed | `account_page_test.dart`: list with current marker and status, masked token with full-token copy, rename, re-check transitions, duplicate-import notice, delete non-current, delete current with fallback, delete last returns to login |
| Tokens remain local and are introduced to the user | passed | `login_page_ui_test.dart`: `the first token entry shows the risk notice once`; `account_page_test.dart`: `shows masked tokens and copies the full token`; `account_display_test.dart`: short tokens are fully masked |

### login-page-ui

| Requirement | Result | Evidence |
| --- | --- | --- |
| Token login entry stays reachable | passed | `login_page_ui_test.dart`: quiet link switches to the token panel and back, successful single import reaches home, partially valid batch keeps accepted accounts, rejected token reported, first-entry notice; phone/SMS scenarios remain green |

### device-selection-preferences

| Requirement | Result | Evidence |
| --- | --- | --- |
| Scope device preferences to the current account | passed | `home_account_prefs_test.dart`: account A/B see only their own preferences, legacy global keys still apply without an account; `home_account_prefs_test.dart` and existing home preference tests cover default, last-selected, notes, order, layout and settlement session; `account_store_test.dart`: `deleting an account removes only its scoped preferences` |
| Legacy device preferences follow the migrated account | passed | `account_store_migration_test.dart`: global device preferences copied into the migrated account namespace; `multi_account_flow_test.dart`: migration keeps the same account and device; a newly imported second account starts without the migrated preferences (`home_account_prefs_test.dart`) |

## Checks performed

| Check | Result | Evidence |
| --- | --- | --- |
| `fvm flutter analyze` | passed | no errors or warnings; only the pre-existing `constant_identifier_names` info on `LOGIN_SALT` in `lib/core/services/drink_api_signer.dart`, untouched by this change |
| `fvm flutter test` | passed | 292 tests passed, 0 failed |
| `git diff --check` | passed | no whitespace errors |
| OpenSpec artifact check | passed | `comet classic openspec --agent-json -- status --change multi-account-token --json`: `artifactRequirements.problems: []`, all four artifacts `done`, tasks 26/26 checked |
| Scope check | passed | 35 working-tree entries, all under this change; no unrelated edits introduced |

## Independent review disposition

A fresh reviewer on standard mode reviewed the complete working diff and reported ten findings. Build addressed all of them:

1. SMS login now persists its credentials into the account store instead of letting the next startup restore the previous account.
2. `logout()` deletes the old `HomeController`, so the next login cannot reuse a stale home state.
3. Migration skips wrong-typed device notes instead of dropping the migrated account.
4. A rate-limited batch reports every unprocessed line instead of silently discarding it.
5. A duplicate import is reported as already present instead of invalid.
6. An app token that was not verified because of rate limiting is no longer reported as rejected.
7. Re-check surfaces its result in the account page.
8. Tokens of eight characters or fewer are fully masked.
9. Probe accepts string-typed `-99`/`-98`/`0` codes.
10. `getDeviceList` no longer marks an account expired for 5xx or malformed responses.

A second incremental review confirmed all ten resolved and raised one new low-severity finding: `adoptActiveSession` read the SMS credentials after `initialize()` had already applied the stored current account, so a lazy initialization could overwrite the fresh login and discard it. Build now captures the credentials before `initialize()`. A regression test was added and verified red (fails on the previous code) then green. No other findings remain.

## Accepted deviations

None. The only known analyzer output is the pre-existing `LOGIN_SALT` naming info, which is outside this change.

## Not executed

No real-device run or live server verification was required: all acceptance scenarios are covered by the Flutter test suite with fake HTTP and preference stores, and the change adds no server API or remote state. Manual UI verification on a device was not performed.

<!-- comet-check-results -->

| Check | Result | Notes |
| --- | --- | --- |
| fvm flutter analyze | passed | No errors or warnings. The only info is the pre-existing constant_identifier_names on LOGIN_SALT in lib/core/services/drink_api_signer.dart, untouched by this change. |
| fvm flutter test | passed | Full suite: 292 tests passed, 0 failed. |
| git diff --check | passed | No whitespace errors. |
| OpenSpec artifact check | passed | comet classic openspec status reports artifactRequirements.problems: []; proposal, specs, design and tasks are done; tasks 26/26 checked. |
| independent code review (standard) | passed | First review reported 10 findings, all fixed. Second incremental review confirmed them and raised one low-severity finding in adoptActiveSession, fixed by capturing SMS credentials before initialize(); regression test verified red then green. |

<!-- /comet-check-results -->

## Conclusion

All approved acceptance scenarios are implemented and verified locally. Result: verify passed.
