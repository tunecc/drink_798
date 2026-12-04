# Proposal

## Why

The home page currently selects the first device after every device-list load, while a user's manual selection exists only in memory. After restarting the app, users must select their preferred device again, and there is no explicit way to mark a device as the default. Persisting selection preferences will make the home page return to the device the user intended to use while still allowing an explicit default choice.

## What Changes

- Remember the most recently selected device ID in local app storage.
- Restore the remembered selection after the device list and saved device order are loaded.
- Add an explicit default-device preference that users can set from device management.
- Make the explicit default take precedence over the remembered last selection when both exist.
- If a remembered or explicit device is no longer present, fall back to the first device in the current ordered list and clear the invalid preference.
- Preserve the existing device-order, note, add, delete, and drinking interactions.

## Capabilities

### New Capabilities

- `device-selection-preferences`: Persist, restore, and manage the user's remembered and explicit default device selection across app restarts.

### Modified Capabilities

- None.

## Impact

- Affected implementation: `HomeController`, the home page device-management UI, and home feature tests.
- Affected local persistence: new `SharedPreferences` keys for the last selected device and explicit default device; no server API or account data changes.
- Affected startup behavior: device selection is resolved after API loading and local device ordering, with a deterministic first-device fallback.
- No new dependency and no breaking API change.
