# Spec Delta

## ADDED Requirements

### Requirement: Scope device preferences to the current account

The system SHALL keep the most recently selected device, the explicit default device, device notes, device order, device-list layout, and the settlement session separately for each account. Switching accounts SHALL load the preferences belonging to the new current account, and one account's preferences MUST NOT change another account's selection.

#### Scenario: Each account restores its own default

- **WHEN** account A has device `X` as its explicit default and account B has device `Y` as its explicit default
- **THEN** after switching to account A, device `X` is selected
- **AND** after switching to account B, device `Y` is selected

#### Scenario: A new account does not inherit another account's selection

- **WHEN** a newly imported account becomes current for the first time
- **THEN** it has no saved default or last-selected device
- **AND** selection follows the existing fallback rules within that account's ordered device list

#### Scenario: Notes and order stay isolated

- **WHEN** the user edits a device note or reorders devices under account A and then switches to account B
- **THEN** account B shows its own notes and order
- **AND** switching back to account A restores the edits made there

#### Scenario: Layout and settlement session stay isolated

- **WHEN** the user changes the device-list layout or completes a settlement under one account
- **THEN** the other accounts keep their own layout and settlement session state

#### Scenario: Deleting an account removes only its preferences

- **WHEN** an account is deleted
- **THEN** its device preferences are removed
- **AND** every remaining account keeps its own preferences

### Requirement: Legacy device preferences follow the migrated account

When the legacy single token is migrated into the first account, the system SHALL assign the existing global device preferences (last-selected device, explicit default, notes, order, layout, and settlement session) to that migrated account, so the upgrade does not change the user's selection.

#### Scenario: Upgrade keeps the selected device

- **WHEN** the app migrates a legacy token and a global last-selected or default device exists
- **THEN** the migrated account starts with that same device preference
- **AND** the home page selects the same device it selected before the upgrade

#### Scenario: A second account does not share legacy preferences

- **WHEN** a second account is imported after migration
- **THEN** it starts without the migrated account's device preferences
