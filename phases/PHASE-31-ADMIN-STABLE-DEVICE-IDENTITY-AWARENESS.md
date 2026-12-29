# Phase 31 — ADMIN stable device identity awareness

**Date:** 29 December 2026  
**Repository:** `m5ham3ds/RAVEN23-ADMIN` — `main`  
**Backend contract:** `stable_identity_available` from Backend Phase22.  
**Status:** Source + CI accepted on ADMIN main `f82d2bf`; physical-device acceptance pending.

## What changed

- Device list now distinguishes an Android device with a stored stable fingerprint from a legacy install that only has its transient UUID.
- Before blocking a device with stable identity, the confirmation dialog explains that the block follows that identity across account switches and ordinary reinstalls, subject to Android ID stability.
- For older clients without the fingerprint, the dialog explicitly warns that the block only covers the current installation UUID and may not survive clearing app data or reinstalling; it recommends updating the app first.
- The warning does not prevent an administrator from applying a UUID-only block, but it removes the misleading impression that all device records have reinstall-resistant identity.

## Tests

- Widget test verifies the stable identity label and confirmation text.
- Widget test verifies the UUID-only label and reinstall warning, and confirms cancelling the dialog makes no POST request.

## Acceptance

Flutter format, analyze, widget tests, ARM64 APK build, package/ABI and signer verification must pass. No production device was blocked or restored by these changes.


## CI acceptance — 29 December 2026

The cumulative ADMIN main head `f82d2bf5d37ba29af7c442094d43dc1c1f3cb1c7` passed Android CI run [#52414180169](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52414180169). Formatting, Flutter analysis, unit/widget tests, ARM64 release APK build, package/ABI audit and signer verification all completed successfully. Uploaded artifact: `RAVEN23-ADMIN-arm64-v8a-apk` (artifact `18100740171`), 10,497,623 bytes.

This accepts the automated source/build gates for Phases 28–31. It does not claim live backend deployment, release publication, or a real device block/restore. No production account or device was blocked or restored.
