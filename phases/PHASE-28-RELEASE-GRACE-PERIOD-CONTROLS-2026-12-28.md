# Phase 28 — Release grace-period controls in ADMIN

**Date:** 28 December 2026  
**Repository:** `m5ham3ds/RAVEN23-ADMIN` — `main`  
**Backend contract:** `RAVEN23-BACKEND` Phase 20.  
**Status:** Source + CI accepted on ADMIN main `f82d2bf`; live publication/device acceptance pending.

## Implemented

- New draft creation accepts an optional minimum supported build.
- Administrators can set a grace period between 0 and 2160 hours; blank values default to 168 hours (7 days).
- Draft editing loads and persists the configured minimum build and grace period.
- The immediate mandatory-update checkbox remains an emergency override, separate from the delayed grace deadline.
- Client-side validation rejects an invalid minimum build or grace value before sending a request; Backend repeats the validation.
- The Flutter widget/API contract tests verify the default and request payload.

## Acceptance boundary

These UI tests use the deterministic in-memory API adapter. They do not prove a live ADMIN request, production migration, deployed bootstrap response, or phone acceptance. CI is required before accepting this phase.


## CI acceptance — 29 December 2026

The cumulative ADMIN main head `f82d2bf5d37ba29af7c442094d43dc1c1f3cb1c7` passed Android CI run [#52414180169](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52414180169). Formatting, Flutter analysis, unit/widget tests, ARM64 release APK build, package/ABI audit and signer verification all completed successfully. Uploaded artifact: `RAVEN23-ADMIN-arm64-v8a-apk` (artifact `18100740171`), 10,497,623 bytes.

This accepts the automated source/build gates for Phases 28–31. It does not claim live backend deployment, release publication, or a real device block/restore. No production account or device was blocked or restored.
