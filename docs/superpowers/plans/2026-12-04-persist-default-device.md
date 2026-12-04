---
change: persist-default-device
design-doc: docs/openspec/changes/persist-default-device/design.md
base-ref: 577711fe8e400e1e1c813e720bef45312079ec88
archived-with: 2026-12-04-persist-default-device
---

# Implementation Plan: Persist Default Device

<!-- comet-task-authority: docs/openspec/changes/persist-default-device/tasks.md -->

## Scope and constraints

Implement only the approved `device-selection-preferences` capability. Keep the current device-order, note, scan, delete, and drinking API behavior. Use the existing `SharedPreferences` dependency and `HomeController` as the preference boundary. Existing unrelated worktree changes in `.gitignore`, `pubspec.lock`, `.comet/`, `AGENTS.md`, and `CLAUDE.md` remain untouched.

## 1. Preference persistence and ID-based resolution

<!-- comet-task-ref:695a944b-e504-4e99-8a76-00eb5b7834cf -->
<!-- comet-task-ref:b4edb43f-0889-4531-b747-6672a31e0a33 -->

- Add controller tests using the existing fake API service and mock `SharedPreferences` values. Cover explicit default precedence, last-selected fallback, first ordered device fallback, empty-list preservation, invalid-ID cleanup, and persistence when selecting a device.
- Run the focused home controller/UI test target before implementation and retain the real failure as the TDD RED evidence.
- Add two independent preference keys and controller helpers for reading, writing, clearing, and resolving by device ID after notes and saved order are applied.
- Update ordinary selection to persist the selected device ID while preserving the active-session guard.
- Verify the focused preference tests and `test/core/utils/device_order_test.dart` pass before moving to UI work.

## 2. Device-management default actions

<!-- comet-task-ref:859ddda3-ba67-4456-ba00-ae4739d2e0bb -->
<!-- comet-task-ref:a44e44e3-6de3-464b-9c4c-3b23ed52426c -->

- Add home UI tests for opening the management sheet, setting a non-selected device as default, changing the default, cancelling it, and observing the default marker.
- Run the focused UI tests before implementation and retain the real missing-action failure as TDD RED evidence.
- Add row-level set-default/cancel-default controls and an explicit local default marker in the existing management sheet.
- Route actions through the controller so the chosen device is selected immediately and the row list refreshes without changing delete/add behavior.
- Verify the focused UI tests in the existing theme coverage and preserve current management entry and delete confirmation behavior.

## 3. Deletion and refresh integration

<!-- comet-task-ref:ed003170-6de2-49b3-9dbf-173e3b0f1399 -->
<!-- comet-task-ref:eed627fb-a122-4533-ac30-6b3a3d4e9927 -->

- Add regression tests for deleting the selected/default device, clearing matching preference keys, selecting the first remaining ordered device, and preserving preferences when a load is empty.
- Run the regression tests before implementation and retain the real cleanup failure as TDD RED evidence.
- Integrate preference cleanup into confirmed deletion and ensure reload resolution remains ID-based across order changes and ordinary refreshes.
- Verify the full `test/features/home` suite and confirm add, note, reorder, scan, login-expiry, and drinking guards remain green.

## 4. Final integration verification

<!-- comet-task-ref:d6e90fc0-431b-40f1-afca-cef17b16cb9d -->

- Run `fvm flutter analyze lib/features/home test/features/home`.
- Run `fvm flutter test`.
- Inspect the final diff and status to ensure only approved implementation, tests, and change artifacts were added; preserve unrelated pre-existing worktree changes.
- Perform the Build standard review before submitting the real checks and completed task state to Comet.
