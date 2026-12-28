# Phase 30 — Android TV release creation in ADMIN

**Date:** 28 December 2026  
**Repository:** `m5ham3ds/RAVEN23-ADMIN` — `main`  
**Backend contract:** release store accepts `android` and `android_tv`; public bootstrap selects each platform's stable release independently.  
**Status:** Source committed; CI acceptance pending.

## Gap closed

The Backend already stored and served separate Android and Android TV release policies. The ADMIN draft-creation path nevertheless hardcoded `platform=android`, meaning Android TV release publication was possible only through a non-UI API client.

## Implemented

- Adds an explicit platform selector to the release draft composer.
- Android remains the default to preserve existing workflows and old tests.
- Android TV selection changes the localized form title and is forwarded unchanged to `POST /api/v1/admin/releases`.
- Successful creation resets the form platform to Android and clears the existing version/build/grace/URL fields as before.
- The controller rejects any platform outside `android` and `android_tv` before making a network request.

## Tests

- Controller request tests assert the default Android payload and a separate Android TV payload.
- Invalid platform values are rejected before network dispatch.
- Widget test changes the platform selector to Android TV, completes the draft form and asserts the exact `platform=android_tv` request.

## Acceptance boundary

This does not publish a real APK or modify release rows on Render. It adds the missing ADMIN creation path; live publishing must still be done deliberately after uploading the appropriate signed APK and confirming its build number/download URL.
