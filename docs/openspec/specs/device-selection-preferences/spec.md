# device-selection-preferences Specification

## Purpose
The device-selection preferences capability keeps a user's preferred water device stable across app restarts while providing an explicit default choice. It defines deterministic precedence and safe fallback behavior when saved device IDs are no longer available.

## Requirements

### Requirement: Remember the most recently selected device

The app SHALL persist the ID of the device selected by the user and SHALL update that value whenever the user selects a different device.

#### Scenario: Selection is remembered

- **WHEN** the user selects device `B`
- **THEN** the app persists `B` as the most recently selected device ID
- **AND** the current session uses device `B` for subsequent actions

#### Scenario: Selection preference does not change when another device is set as default

- **WHEN** the user sets device `C` as the explicit default
- **THEN** the app persists `C` as the explicit default device
- **AND** the previously remembered selection remains unchanged unless the user separately selects another device

### Requirement: Restore a preferred device after loading

After loading the device list and applying the user's saved device order, the app SHALL select one device using this priority: a present explicit default device, then a present most recently selected device, then the first device in the current ordered list.

#### Scenario: Explicit default wins

- **WHEN** the device list contains the explicit default device and a different most recently selected device
- **THEN** the explicit default device is selected

#### Scenario: Last selection is used when no explicit default exists

- **WHEN** no explicit default is saved and the device list contains the most recently selected device
- **THEN** the most recently selected device is selected

#### Scenario: First ordered device is the initial fallback

- **WHEN** no saved preferred device is present and the ordered device list is not empty
- **THEN** the first device in that ordered list is selected

### Requirement: Manage an explicit default device

The device-management interface SHALL allow the user to set one available device as the explicit default and SHALL allow the user to cancel that explicit default.

#### Scenario: Set a default device

- **WHEN** the user chooses "set as default" for device `B`
- **THEN** the app persists `B` as the explicit default device
- **AND** device `B` becomes the current selection immediately
- **AND** the management interface identifies `B` as the default device

#### Scenario: Change the default device

- **WHEN** an explicit default already exists and the user chooses "set as default" for device `C`
- **THEN** the app replaces the saved default ID with `C`
- **AND** device `C` becomes the current selection immediately
- **AND** `B` is no longer identified as the default

#### Scenario: Cancel the explicit default

- **WHEN** the user cancels the explicit default for device `B`
- **THEN** the app removes the explicit default preference
- **AND** subsequent reloads use the most recently selected device when it is available

### Requirement: Recover from unavailable saved devices

When a saved preferred device ID is absent from the loaded device list, the app SHALL clear that invalid preference and SHALL select the first device in the current ordered list when one exists.

#### Scenario: Default device was removed

- **WHEN** the saved explicit default ID is absent from the loaded device list
- **THEN** the app clears the explicit default preference
- **AND** it evaluates the most recently selected device as the next preference
- **AND** if that device is also absent, it selects the first ordered device

#### Scenario: Last selected device was removed

- **WHEN** there is no valid explicit default and the saved last-selected ID is absent from the loaded device list
- **THEN** the app clears the last-selected preference
- **AND** it selects the first ordered device when the list is not empty

#### Scenario: No devices are available

- **WHEN** the loaded device list is empty
- **THEN** the app selects no device
- **AND** the saved preferences remain available for a later load unless their IDs are explicitly proven unavailable by a non-empty list

### Requirement: Preserve selection preferences across ordinary refreshes

Refreshing or reloading the device list SHALL preserve the current selected device by its ID when that device remains available, subject to the explicit default and saved preference rules, and SHALL NOT alter the device-order or note preferences.

#### Scenario: Refresh keeps the selected device

- **WHEN** the user refreshes the device list and the current device remains available
- **THEN** the same device remains selected after the list is reordered and loaded
- **AND** the saved device order and notes remain unchanged

#### Scenario: Deleting a selected device uses fallback selection

- **WHEN** the user confirms deletion of the currently selected device
- **THEN** the deleted device is removed from the device list
- **AND** any matching last-selected or explicit-default preference is cleared
- **AND** the first remaining ordered device is selected, or no device is selected when none remain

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
