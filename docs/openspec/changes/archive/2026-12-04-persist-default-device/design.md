---
comet_change: persist-default-device
role: technical-design
canonical_spec: openspec
archived-with: 2026-12-04-persist-default-device
status: final
---

# Design

## Context

The home controller currently stores the selected device as an in-memory list index. Device order is already persisted locally and applied after each API load, while device notes use per-device local keys. The current load path then selects index `0` when no selection exists, so a restart loses the user's last choice. The home page already exposes a device-management sheet where per-device actions can be added without changing server APIs.

See `proposal.md` for the motivation and `specs/device-selection-preferences/spec.md` for the observable behavior contract.

## Goals / Non-Goals

**Goals:**

- Persist the last selected device ID and one explicit default device ID locally.
- Resolve startup and reload selection by stable device ID after saved ordering has been applied.
- Provide set-default and cancel-default actions in the existing device-management sheet.
- Keep selection, preference cleanup, and fallback behavior deterministic and testable.

**Non-Goals:**

- No server-side default-device setting or API changes.
- No account synchronization across multiple phones or installations.
- No change to the existing device ordering, note persistence, scanning, deletion, or drinking API contracts.
- No new package dependency.

## Decisions

### 1. Use two independent SharedPreferences keys

Add separate string keys for the last selection and the explicit default, for example `last_selected_device_id` and `default_device_id`. A missing key represents no preference; clearing a preference removes its key rather than storing an empty device ID. Keeping the values separate preserves the user's last selection when they set or cancel an explicit default.

Alternative considered: store one preference with a mode and ID. That couples two independent user actions and makes cancellation lose useful last-selection state, so it is rejected.

### 2. Resolve preferences only after API data and saved order are ready

Keep the existing load sequence: fetch devices, load notes, apply `device_order`, then resolve selection. Capture the current device ID before replacing or reordering the list so ordinary refreshes can retain the current selection when it remains valid. The resolver checks the current explicit default first, then the last-selected ID, then the first ordered device.

If a saved ID is not found in a non-empty response, remove that preference immediately. If the list is empty, leave saved IDs untouched because an empty result does not distinguish “no devices” from a transient or unauthenticated response; the existing login-expiry handling remains authoritative.

Alternative considered: resolve by stored index or always select the first item. Indexes become invalid when the server list changes or the user reorders devices, and always selecting the first item defeats the feature.

### 3. Treat selection changes as one controller operation

`selectDevice(index)` will continue to guard against selecting during an active drinking session, then update the selected index and persist the selected device ID. Setting an explicit default will use the same ID-based selection path: persist the default ID, select that device immediately, and refresh the observable list so the UI reflects the default marker. Cancelling the default removes only the default key and leaves the last-selected key intact.

The controller owns preference reads and writes so UI widgets remain presentation-only and tests can exercise the behavior without a second persistence abstraction.

### 4. Add default actions to existing management rows

Each device row in the existing management bottom sheet will show whether it is the default and expose a set-default or cancel-default action. The existing delete action remains available and still requires confirmation. The row action updates the controller and closes or refreshes only the relevant UI state; it does not call a new backend endpoint.

Alternative considered: add a separate settings page. That hides a device-specific action behind another navigation step and expands the change without improving the core flow, so the existing management sheet is preferred.

### 5. Clean up preferences when a device is removed

After a confirmed deletion succeeds, clear the last-selected and default keys when they match the deleted ID, then select the first remaining ordered device if available. Also persist the cleaned device order as the current implementation already does. This prevents a future reload from selecting an ID that the user intentionally removed.

## Risks / Trade-offs

- [Risk] A non-empty API response may omit a saved ID because a device was removed or temporarily unavailable → clear the missing matching preference and use the specified deterministic fallback.
- [Risk] A refresh can replace list indexes while an old index still points at another device → capture and restore by device ID around list replacement and ordering.
- [Risk] A user may interpret “default” as a server-wide preference → label the UI as a local app preference and keep the behavior local; no server data is changed.
- [Risk] Existing tests that assume the first device is selected may become order-dependent when mock preferences contain saved IDs → reset mock SharedPreferences in test setup and add explicit preference scenarios.

## Migration Plan

The new keys are optional and absent on upgrade. Existing users therefore retain current first-device behavior until they select a device or set a default. Rollback is a code revert; unknown preference keys can remain harmlessly in local storage because older code ignores them.

## Verification Strategy

Implementation follows the project's test-first convention. Controller tests will use mock `SharedPreferences` values and a fake API service to exercise preference precedence, stable ID restoration after ordering, invalid-ID cleanup, empty-list preservation, and selection persistence. Home UI tests will open the existing management sheet and verify set-default, change-default, cancel-default, and default-marker behavior without removing delete or add actions. Deletion and refresh regression tests will verify matching preference cleanup and first-device fallback. The final checks are `fvm flutter analyze lib/features/home test/features/home` followed by `fvm flutter test`; failures are treated as implementation issues and returned to Build before Verify.
