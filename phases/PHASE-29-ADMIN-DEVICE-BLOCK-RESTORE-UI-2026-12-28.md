# Phase 29 — ADMIN global device access interface

**Date:** 28 December 2026  
**Repository:** `m5ham3ds/RAVEN23-ADMIN` — `main`  
**Backend contract:** `RAVEN23-BACKEND` Phase 21.  
**Status:** Rebuilt from the last green ADMIN baseline; CI acceptance pending.

## Implemented

- Adds a Devices section backed by `GET /api/v1/admin/devices`.
- Shows device name/ID, platform, linked account count, access status and last-seen timestamp.
- The separate `devices.block` permission exposes a block action and requires a reason of 2–500 characters.
- The separate `devices.restore` permission exposes a restore action after confirmation.
- All writes use the ADMIN API client and backend permissions; production UI state is never simulated.
- After a successful action the list refreshes and a result message is shown.

## Recovery

The previous source commit failed Flutter formatting because the earlier file-edit operation expanded a regular-expression end-anchor as a replacement token, duplicating the rest of the source file inside a method. The file is now restored from the immediately preceding green CI baseline, and the feature has been reapplied through exact source-slice insertions. The release grace-period UI is preserved.

## Acceptance

The existing widget test exercises the complete list → block with reason → restore interaction using a deterministic adapter. CI must pass formatting, analysis, unit/widget tests and the ARM64 release APK build before this phase is closed.


## CI repair — 28 December 2026

The first repaired-source run passed source formatting and reached Flutter analysis. Analysis found five `prefer_interpolation_to_compose_strings` infos in the new device title/subtitle. Replaced all concatenations with interpolation before rerunning the full CI; unit tests and APK build were skipped on that run because analysis is a required gate.


## CI failure repair — confirmation button visibility

The current Android CI passed format and Flutter analysis, then the device widget test failed because no block POST had been recorded after a tap on the confirmation label in a 320 px layout. The test now asserts the entered reason, verifies the `FilledButton` is enabled, scrolls the button into view, waits for the dialog route to close, and then verifies the recorded POST and payload. This catches a real narrow-screen interaction regression rather than assuming the tap was delivered.


The next run showed the test was checking the block button before the `StatefulBuilder` had processed the `TextField.onChanged` callback. The entered text was already correct; the test now pumps one frame before asserting that the button is enabled and tapping it. No production UI or API logic changed in this timing-only repair.
