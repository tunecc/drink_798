# account-management Specification

## Purpose
Maintains multiple token-based water accounts locally: importing and validating tokens, keeping account identity and status, switching the active account, and isolating each account's session data.

## Requirements

### Requirement: Persist multiple accounts with stable local identity

The system SHALL store every imported account with a locally generated account identifier that never changes, together with the optional uid, eid, phone number, display name, main token, optional app token, status, and creation/update timestamps. The system SHALL persist exactly one current account at a time.

#### Scenario: A new token creates an account

- **WHEN** the user imports a token that is not yet stored
- **THEN** the system creates one account entry, stores the token, and makes it the current account
- **AND** the account receives a local identifier that is not derived from the token

#### Scenario: Accounts survive a restart

- **WHEN** the app restarts with stored accounts
- **THEN** the account list, their tokens, and the current account are restored
- **AND** the app opens as a logged-in session for the current account

#### Scenario: Token refresh keeps the account identity

- **WHEN** an existing account receives a new token
- **THEN** the account keeps its previous local identifier and preferences
- **AND** only its token values and update timestamp change

### Requirement: Migrate the legacy single token

On startup, when a legacy single token exists and no account store has been initialized, the system SHALL migrate that token into one account, mark it as current, and preserve the existing logged-in session. Migration SHALL be idempotent and SHALL NOT delete the legacy value until the account store has been written successfully.

#### Scenario: Existing user upgrades

- **WHEN** the app starts with a previously saved single token and no accounts
- **THEN** one account is created from that token and selected as current
- **AND** the user lands in the logged-in experience without re-entering the token

#### Scenario: Migration runs again

- **WHEN** the app restarts after a successful migration
- **THEN** no additional account is created
- **AND** the current account remains the migrated one

#### Scenario: First install

- **WHEN** the app starts with neither a legacy token nor stored accounts
- **THEN** no account is created and the login page is shown

### Requirement: Import a single token or a batch

The system SHALL accept one token per input, or multiple lines in one of two forms: a bare token, or the qlife form `phone#mainToken#appToken`. Blank lines and surrounding whitespace SHALL be ignored. A malformed line SHALL be reported individually and MUST NOT prevent other valid lines in the same batch from being imported.

#### Scenario: Import a single token

- **WHEN** the user submits one bare token
- **THEN** the system processes exactly one candidate account

#### Scenario: Import qlife batch lines

- **WHEN** the user submits `13800138000#main-token#app-token`
- **THEN** the system reads the phone number, main token, and app token from their positions
- **AND** treats a missing third segment as an absent app token

#### Scenario: One malformed line in a batch

- **WHEN** a batch contains a line without any token and another valid line
- **THEN** the system reports the invalid line
- **AND** the valid line is still imported

#### Scenario: Empty input

- **WHEN** the user submits input that contains no non-blank line
- **THEN** the system rejects the import and reports that no token was provided

### Requirement: Validate tokens before saving

Before saving an imported token, the system SHALL probe it against the account information endpoint. A token accepted by the server SHALL be stored; a rejected token MUST NOT be stored. When a batch provides both a main token and an app token, the system SHALL store each in the slot given by the import format and SHALL use the main token for account identity.

#### Scenario: Valid token is saved

- **WHEN** the probe resolves the token to an account
- **THEN** the account is saved with the returned uid, phone number, and display name
- **AND** the imported token becomes usable for that account

#### Scenario: Rejected token is not saved

- **WHEN** the probe rejects the token as invalid
- **THEN** the system reports the failure for that token
- **AND** no account is created or modified by it

#### Scenario: Probe is unreachable

- **WHEN** the probe fails because of a network or server error
- **THEN** the system reports the token as unchecked rather than invalid
- **AND** the token is not stored

#### Scenario: Main and app tokens are stored separately

- **WHEN** an imported line contains both a main token and an app token
- **THEN** the main token is stored in the main-token slot and the app token in the app-token slot
- **AND** the account identity comes from the main token

### Requirement: Merge imports into existing accounts by identity

The system SHALL match an imported token to an existing account by uid first, and by phone number when the imported uid is unavailable. A matched import SHALL update that account's non-empty fields and tokens, keep its local identifier and preferences, and MUST NOT create a duplicate. Imports that match neither uid nor phone SHALL create a new account.

#### Scenario: Same uid imports a new token

- **WHEN** an imported token resolves to a uid that already exists
- **THEN** the existing account receives the new token and any newly resolved profile fields
- **AND** no second account is created

#### Scenario: Same phone without uid

- **WHEN** an imported token has no uid and its phone number matches an existing account
- **THEN** the import is merged into that account

#### Scenario: Duplicate lines in one batch

- **WHEN** a batch contains two lines that resolve to the same account
- **THEN** the system reports one imported account, not two
- **AND** the later non-empty token value wins

#### Scenario: Different identity creates a separate account

- **WHEN** the imported token resolves to a uid and phone that match no existing account
- **THEN** a new account is created and added to the list

### Requirement: Switch the current account without leaking previous data

The system SHALL let the user make any stored account current. Switching SHALL activate that account's tokens, clear account-scoped caches such as device list, balances, and the settlement session, and reload the home data for the new account. The system SHALL discard any response that belongs to a previously current account or token.

#### Scenario: Switch to another account

- **WHEN** the user selects a different account
- **THEN** that account becomes current
- **AND** the device list and balances shown are reloaded from that account

#### Scenario: Late response from the previous account

- **WHEN** a request issued for account A completes after the user has switched to account B
- **THEN** its result does not change account B's visible state

#### Scenario: Selecting the already-current account

- **WHEN** the user selects the account that is already current
- **THEN** the current account and visible data stay unchanged

### Requirement: Account status changes are non-destructive

When the server explicitly reports that an account token is expired (`-99`), the system SHALL mark that account as expired, keep its tokens and preferences, and present it as requiring re-import. A network or temporary server failure MUST NOT mark an account expired or remove it.

#### Scenario: Token reported expired

- **WHEN** an account request returns the expiry code `-99`
- **THEN** the account is marked expired and remains in the account list
- **AND** its device preferences and notes are preserved

#### Scenario: Temporary failure

- **WHEN** an account request fails because of a network error
- **THEN** the account status is unchanged
- **AND** the account and its tokens remain stored

#### Scenario: Expired account is refreshed

- **WHEN** the user imports a valid token for an expired account
- **THEN** the account returns to the active status and remains the same account entry

### Requirement: Manage accounts from the account interface

The account interface SHALL list stored accounts, identify the current account, display each account's status and a masked token value, and provide actions to select, re-check, rename, copy the full token, and delete an account.

#### Scenario: Copy a token

- **WHEN** the user copies an account's token
- **THEN** the clipboard receives the full usable token
- **AND** the displayed value stays masked

#### Scenario: Delete a non-current account

- **WHEN** the user confirms deletion of an account that is not current
- **THEN** the account is removed and the current account is unchanged

#### Scenario: Delete the current account

- **WHEN** the user confirms deletion of the current account while other accounts exist
- **THEN** another stored account becomes current and its data is loaded

#### Scenario: Delete the last account

- **WHEN** the user confirms deletion of the only stored account
- **THEN** the account store becomes empty and the app returns to the login page

### Requirement: Tokens remain local and are introduced to the user

The system SHALL store tokens only in local preferences, SHALL mask them in the account interface, and SHALL present a risk notice before the first import explaining that tokens stay on this device and must belong to the user's own accounts.

#### Scenario: First import shows the notice

- **WHEN** the user opens token import for the first time
- **THEN** the risk notice is shown before any token is accepted
- **AND** acknowledging it allows the import to proceed

#### Scenario: Token is never shown in plain text in the list

- **WHEN** the account list renders
- **THEN** each token appears masked rather than in full
