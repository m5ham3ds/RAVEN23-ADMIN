# Phase20 — Repair ADMIN login connectivity and Android Google OAuth — 25 December 2026

## Root cause confirmed

1. ADMIN's CI workflow passed a deliberate placeholder URL:
   `https://admin-api-not-configured.invalid/api/v1`.
   Therefore email/password requests never reached Render; Dio collapsed the connection error into the generic "The administrator service could not complete the request" message.
2. The primary app and ADMIN have different Android package IDs:
   - Main app: `com.m5ham3ds.raven23`
   - ADMIN: `com.m5ham3ds.raven23admin`
   The main app's Android OAuth client is not valid for ADMIN. Google Credential Manager's `[16] Account reauth failed` can be returned as a cancellation when package/signing SHA-1/serverClientId configuration is incomplete.
3. The backend migration had not yet been deployed when the user first reported the failure; the ADMIN authentication tables were missing from production at diagnosis time.

## Implemented fixes

- ADMIN's default API root now points to `https://raven23-backend.onrender.com/api/v1`, and CI explicitly passes the same URL.
- Dio errors distinguish backend HTTP errors, connection failures, timeouts, TLS failures and cancellation rather than collapsing all transport failures into one generic message.
- ADMIN Google sign-in explicitly sets the existing RAVEN23 Web OAuth client ID as the server audience and clears stale in-app Google sign-in state before a new authenticate attempt.
- CI persists a development signing keystore in GitHub Actions Cache and configures generated Gradle release signing to use that key when present; local builds fall back to Gradle's normal debug signing.
- The CI workflow verifies the APK's actual signing SHA-1 against the cached key before publishing.
- Added automated tests for API root, Web client ID, signer cache, APK signer verification, Kotlin/Groovy Gradle configuration and idempotence.

## Verified CI result

- ADMIN source SHA: `9753d89dd3225685ea7748477d63aabc6b232178`.
- Android CI run #51844860323 — SUCCESS.
- Flutter format, analyze and unit tests — SUCCESS.
- Android ABI setup and release APK build — SUCCESS.
- APK package verified: `com.m5ham3ds.raven23admin`.
- Native ABI verified: `arm64-v8a` only.
- Native libraries: `lib/arm64-v8a/libapp.so`, `lib/arm64-v8a/libdartjni.so`, `lib/arm64-v8a/libflutter.so`.
- Stable CI signer SHA-1 and actual APK signer SHA-1 both equal:
  `3c9edb8672aaddff3d3dcb653803580fc3ba2d6a`.
- Actions Cache saved the key successfully for subsequent ADMIN CI builds.

## Artifact

- Artifact name: `RAVEN23-ADMIN-arm64-v8a-apk`
- Artifact ID: `17871716321`
- Size: `10,278,535` bytes.
- SHA-256 of artifact ZIP: `e8caf48f832afe6d6c74aba9d1ccf5433f698bbe9d108f571b5cbec60c7f3114`.
- Run/artifact URL: <https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/51844860323/artifacts/17871716321>
- Expires: 8 January 2027.

## Production backend and owner state

The backend's Phase19 additive migration was deployed to Render and completed successfully. Neon production now has all five admin tables. The existing verified, non-guest account `msalah564s@gmail.com` is the sole active owner (user ID 249, membership ID 1). The owner grant is audited. MFA remains disabled and no admin session exists until first successful sign-in and TOTP enrollment.

The temporary migration URL and one-off migration flag were cleared in Render after successful migration. The cleanup deployment is live.

## External Google Cloud action still required

Create one Android OAuth client in the existing Google Cloud project:
- Application type: Android
- Package: `com.m5ham3ds.raven23admin`
- SHA-1: `3C:9E:DB:86:72:AA:DD:FF:3D:3D:CB:65:38:03:58:0F:C3:BA:2D:6A`

Keep the existing Web OAuth client ID as the `serverClientId`:
`1021333219041-pvcdfbbia4qm8auut13usj6sf329ebb3.apps.googleusercontent.com`.

Do not substitute the Android OAuth client ID for the Web client ID. This integration uses Google ID tokens and the Laravel verifier; it does not require Firebase Auth or a new Web OAuth client.

Before installing the new artifact, uninstall an older ADMIN APK signed by the prior ephemeral runner key. Android rejects updates that switch signing certificates. This does not uninstall or affect the main RAVEN23 app.

## Acceptance boundary

- Email/password connectivity defect: corrected in source and live backend schema/membership is ready. Physical-device login remains to be re-tested with the fresh APK.
- Google OAuth code/client: implemented; actual Google login remains blocked until the Android OAuth client above is registered in Google Cloud and then tested on device.
- ADMIN MFA: owner will enroll TOTP during first successful login.
- Main `RAVEN23` app repository: untouched.


## Phase21 — Optional MFA, operational pages and Google repeat-login cleanup — 26 December 2026

- The backend now issues a direct admin session when the membership has MFA disabled; it does not create a challenge or return a TOTP seed. Enabled MFA memberships continue to require verification.
- Flutter accepts the direct `token + admin` response, stores the token in secure storage, and opens the admin shell immediately. The TOTP view is shown only when the server explicitly returns an enabled-MFA challenge.
- App logout now signs out from Google's Credential Manager as well as revoking the independent ADMIN session. The pre-auth stale-state cleanup is retained.
- The UI now has permission-aware user/audit search, dashboard/notification metrics, read-only runtime health details, and a real Android release draft/publish/block/restore workflow.
- Backend Phase21 operational endpoints: overview, user search, notification outbox summaries, runtime diagnostics, audit logs and release catalog. Push delivery remains disabled under D-050/D-051. Release catalog entries are not consumed by the primary app yet; the primary app repository remains untouched.
- ADMIN CI and on-device Google OAuth remain separate acceptance gates. The Android OAuth registration must match package `com.m5ham3ds.raven23admin` and the actual installed APK signing SHA-1.
