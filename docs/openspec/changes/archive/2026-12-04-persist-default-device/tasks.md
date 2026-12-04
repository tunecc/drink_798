# Tasks

## 1. Persist and resolve device preferences

- [x] 1.1 Add failing controller tests for `last_selected_device_id` and `default_device_id`, covering explicit-default precedence, last-selection fallback, first-ordered-device fallback, empty lists, and clearing IDs that are absent from a non-empty device response; verify the RED run fails because the preference behavior is missing. <!-- comet-task:695a944b-e504-4e99-8a76-00eb5b7834cf -->
- [x] 1.2 Implement local preference loading, ID-based selection resolution after saved device ordering, persistence from ordinary device selection, and cleanup of invalid saved IDs; verify the focused controller tests pass and existing device-order tests remain green. <!-- comet-task:b4edb43f-0889-4531-b747-6672a31e0a33 -->

## 2. Add explicit default actions to device management

- [x] 2.1 Add failing home UI tests that open device management, set a non-selected device as default, observe its default marker, change the default, and cancel it; verify the RED run fails because the management rows have no default action. <!-- comet-task:859ddda3-ba67-4456-ba00-ae4739d2e0bb -->
- [x] 2.2 Add set-default and cancel-default actions to the existing device-management rows, immediately select the chosen device, and refresh the row state without changing add/delete behavior; verify the focused home UI tests pass in both light and dark test themes. <!-- comet-task:a44e44e3-6de3-464b-9c4c-3b23ed52426c -->

## 3. Handle deletion and refresh integration

- [x] 3.1 Add failing regression tests for deleting the selected/default device, clearing matching preferences, selecting the first remaining ordered device, and retaining saved preferences when a load returns an empty list; verify the RED run fails before the cleanup path exists. <!-- comet-task:ed003170-6de2-49b3-9dbf-173e3b0f1399 -->
- [x] 3.2 Integrate preference cleanup with confirmed deletion and ordinary refreshes while preserving device order, notes, scanning, and drinking guards; verify the regression tests and the complete `test/features/home` suite pass. <!-- comet-task:eed627fb-a122-4533-ac30-6b3a3d4e9927 -->

## 4. Final verification

- [x] 4.1 Run `fvm flutter analyze lib/features/home test/features/home` and `fvm flutter test`; verify there are no new analyzer errors or test failures and that the final Git diff contains only the approved change plus pre-existing unrelated worktree changes. <!-- comet-task:d6e90fc0-431b-40f1-afca-cef17b16cb9d -->

## Workflow follow-up

- Complete the Classic Design, Build, Verify, and Archive phases after the Open artifacts are approved.
