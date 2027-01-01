# RAVEN23-ADMIN

The dedicated Flutter administration client for the RAVEN23 ecosystem.

## Repository rules

- Work directly on `main`; do not create feature branches.
- Keep all plans, decisions, audits, and CI evidence under `phases/`.
- Keep the primary `m5ham3ds/RAVEN23` app read-only. Backend changes are allowed only within the owner's explicit cross-repository authorization and must be documented in both repositories.
- Keep the RAVEN23 visual identity: red `#FF0000`, dark surfaces, Figtree typography, and Phosphor icon dependency.
- Do not copy playback/download plugins, Firebase configuration, media permissions, or app signing material from the main media application.
- Never commit owner credentials, admin tokens, invitations, signing keys, or backend secrets.

## Security boundary

This app has no public registration or separate administrator password. It authenticates the existing canonical RAVEN23 user with that user's same email/password or linked verified Google identity. A separate active `admin_memberships` grant is still mandatory. A server-issued TOTP challenge must be completed before a separate, revocable ADMIN session is issued; ordinary RAVEN23 Sanctum tokens are never accepted by admin endpoints.

The server must validate every administrator request and permission independently. Client-side role/permission checks only control presentation. The app fails closed if the admin API is missing, rejects the session, or cannot revalidate it.

**Backend implementation status:** the backend now includes email/password and Google admin authentication, TOTP enrollment/verification, separate admin sessions, server permission middleware, owner bootstrap, administrator membership management, user lifecycle operations, in-app announcements, release lifecycle/draft editing, and supported runtime maintenance controls. These routes have corresponding backend feature coverage and have passed the current-main CI gates recorded in the Phase25 report. Passing repository CI does not by itself prove that a particular production deployment, migration, owner bootstrap, or live device flow has been completed; those operational checks must be verified separately before declaring live acceptance.

This GitHub repository is currently public. Assume source code and APKs can be inspected or copied. Do not rely on app secrecy: server-side authorization is the effective access boundary. Repository visibility can be changed in GitHub settings if private source distribution is desired.

## Build

Install Flutter 3.35.7 or a compatible stable release with Dart 3.9+.

Generate the isolated Android host project (the Android directory is generated rather than copied from RAVEN23, avoiding inherited player, downloader, Firebase, and TV permissions):

```bash
flutter create --platforms=android --org com.m5ham3ds --project-name raven23admin .
flutter pub get
python3 tool/configure_android_abi.py --abi arm64-v8a
dart format lib test
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 \
  -Pdisable-abi-filtering=true \
  --dart-define=RAVEN23_ADMIN_API_URL=https://your-backend-host.example/api/v1
```

Supported single-ABI builds are `arm64-v8a` (`android-arm64`), `armeabi-v7a` (`android-arm`), and `x86_64` (`android-x64`). The `-Pdisable-abi-filtering=true` property disables Flutter 3.35.7's automatic build-type ABI filters; the selected singleton ABI is then applied specifically to `buildTypes.release.ndk.abiFilters`, which constrains prebuilt dependency JNI libraries in the release APK.

## GitHub Actions builds

A push to `main` automatically builds **`arm64-v8a`**. To build another architecture, open **Actions → RAVEN23 ADMIN Android CI → Run workflow**, choose `armeabi-v7a`, `arm64-v8a`, or `x86_64` in the **Android architecture** input, and start the run. Each accepted run uploads a separate artifact named `RAVEN23-ADMIN-<abi>-apk` for 14 days.

The APK gate rejects any native library outside the selected ABI and verifies that the selected ABI contains both `libapp.so` and `libflutter.so`. A failed verification uploads a diagnostic artifact only; it is not published as a successful build.

The generated Android application ID is `com.m5ham3ds.raven23admin`. The API URL is configuration, not a credential. Do not embed secrets with `--dart-define`.

## Current implementation status

The client currently includes bilingual Arabic/English UI, mobile bottom navigation and drawer, a persistent wide-screen sidebar, dashboard, user search/filter/pagination and lifecycle actions, in-app announcement create/edit/delete, confirmed device block/restore/delete, stable-device identity awareness, direct access to Runtime/System settings, **System Health monitoring**, read-only Billing & Finance, versioned public app configuration, Android/Android TV release lifecycle controls, FCM campaign composition, **Support & Playback Diagnostics aggregate analytics**, administrator grant/permission/revoke management, audit views, secure ADMIN sessions, and server-authoritative operation permissions.

The current mobile navigation has no **More** destination. **إعدادات النظام** opens protected Runtime settings directly; local Settings remains accessible from the drawer. The System Health page presents an overall status and per-check measurements from the protected Backend endpoint. It uses manual refresh and distinguishes healthy, degraded, critical, disabled, not-applicable and unmeasured states. Queue worker, scheduler and external providers remain unmeasured until their own heartbeat/probe contracts exist; missing measurements are never inferred to be healthy.

Device deletion requires explicit confirmation. Stable-fingerprint groups delete their associated install UUID aliases, sessions, push subscriptions and device access-control rows; UUID-only legacy entries are scoped to the selected install ID. A blocked device group must be restored before it can be deleted.

The release workflow is integrated with the primary RAVEN23 update path: the Backend's release policy feeds the public bootstrap contract consumed by the main app. Drafts remain editable; published releases are immutable and changes require a new release record. App configuration publishing uses a separate validated public schema and revision history, distinct from maintenance settings.

FCM campaign composition is implemented with a separate `notifications.push` permission and encrypted backend outbox. Safe production defaults remain `RAVEN23_PUSH_ENABLED=false` and `RAVEN23_PUSH_PROVIDER=none`; queueing is not delivery confirmation. Physical receipt and production enablement remain separate owner-controlled acceptance steps.

**Latest repository snapshot (2 January 2027):** ADMIN main `81c23d8fdfffaf874198825e4d084f4b8151755c` opens the Phase39 support-ticket scope; CI #201 is running after #200 passed on its parent docs head. Backend main `ea7e3b63ab3a2458d171cf67c649cb5a9924874e` adds an explicit UTC schedule and frozen-clock regression test; Authentication #754 and Pint #876 passed, while Docker #1132 and Security #878 are still running. Render deploy `dep-dcs2uhjncjis73cbdo7g` is live and release migrations completed successfully. RAVEN23 main `c57b53e4be9db82f6eba8285dbc0091ef8d04777` passed Laravel Integration #306 while Android #710 builds the ARM64 APK. Neon migrations 000037/000038 are applied. Natural scheduled-log observation and physical-device consent/revocation remain field checks, not blockers for source development. See `phases/README.md` and the Phase38 progress report.

**Current phase:** Phase39 — User-Submitted Support Tickets & ADMIN Support Inbox. Phase38 exact-head CI/deployment revalidation is separate from its natural scheduled-log and owner-device field follow-up; the latter no longer gates the start of source development.

Phase25 adds request-contract tests for positive operations, invalid input and pre-network permission denial. Phase26 covers responsive layouts from 320px phones through 1024px wide layouts. Phase27 adds mocked operational workflows. Phase34 covers navigation and device deletion. Phase35 covers health API permissions and the dashboard. Mocked tests do not replace physical-device acceptance or live backend verification.

### Reproducible CI signing

The Android CI job caches its development keystore and explicitly configures the generated release Gradle build to use that keystore when present. The workflow extracts the SHA-1 from the built APK and compares it with the cached key before uploading the artifact. This CI key is for repeatable development/testing APKs only; it is not the production distribution signing key. Register the package `com.m5ham3ds.raven23admin` and the verified signer SHA-1 as a separate Android OAuth client in the existing Google Cloud project.


## Login / Google sign-in repair

The ADMIN build uses the RAVEN23 backend API URL, persistent CI development signing and the configured Web OAuth server client ID. The stable ADMIN CI signer fingerprint is `3c9edb8672aaddff3d3dcb653803580fc3ba2d6a` (SHA-1). CI verifies that the produced APK is signed by this certificate; successful CI signing is not proof of Google sign-in on a physical device. Real-device Google acceptance must use the Android OAuth client for package `com.m5ham3ds.raven23admin` and this exact signer, then complete an actual sign-in test. See `phases/PHASE-20-ADMIN-LOGIN-REPAIR-2026-12-25.md`.
