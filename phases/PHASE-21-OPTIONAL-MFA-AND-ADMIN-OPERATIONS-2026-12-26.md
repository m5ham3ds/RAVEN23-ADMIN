# Phase 21 — Optional MFA and functional ADMIN surfaces — 26 December 2026

## Authentication UX
- The client accepts a direct `token + admin` session response when backend MFA is disabled.
- Secure token storage is used before the app changes to the authenticated admin shell.
- The authenticator page is reached only for a server-issued TOTP challenge; no local UI forces enrollment.
- Explicit app logout clears both the ADMIN session and Google's Credential Manager app sign-in state.
- The Web OAuth client ID is unchanged and remains the server audience.

## New usable pages
- Dashboard: actual backend metrics.
- Users: searchable, paginated list with verification, provider, device count and last-seen metadata.
- Notifications: queue status and delivery metadata. Payloads and provider tokens are never displayed; sending remains unavailable while D-050/D-051 defer provider selection.
- Runtime settings: non-secret runtime/database/queue/cache health details. Secrets and environment values are not exposed.
- Audit: searchable action history with actor and subject.
- Releases: Android stable release drafts and audited publish/block/restore controls.
- Administrators: existing grant/revoke functionality retained.

## Acceptance boundary
- Backend API and DB changes must pass backend CI and Render deployment/migration checks.
- Flutter formatting, analyzer, tests, APK build, package/ABI and signing checks must pass.
- Real Google sign-in remains device/OAuth-configuration gated. An Android OAuth client must match package `com.m5ham3ds.raven23admin` and the installed build's SHA-1. CI cannot simulate Google Credential Manager on the user's device.
- The release catalog manages metadata only; it is not yet consumed by the primary RAVEN23 app. The primary app repo was not edited.


## CI repair — first Phase21 validation

- The first Android run (#51861130983) stopped at Flutter analysis because snack-bar success text was localized from a BuildContext after asynchronous release operations.
- The success strings are now captured before awaiting; the UI checks its own State mounted flag before showing results.
- No unit-test or APK stage was accepted from that failed attempt.
