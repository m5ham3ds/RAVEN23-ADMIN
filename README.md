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

**The backend API code now includes** email/password and Google admin authentication, TOTP enrollment/verification, separate admin sessions, server permission middleware, owner bootstrap, and administrator membership grant/list/update/revoke routes. These changes are not yet deployed to the live backend: first deploy and apply the additive migration, then run the owner bootstrap command. Other product-management endpoints (users, releases, announcements and runtime configuration) remain separate future work.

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

## Initial implementation status

The current foundation includes bilingual Arabic/English UI, responsive navigation, RAVEN23 theme and typography, secure token storage, strict admin-only request paths, same-account email/password and Google sign-in, first-use TOTP enrollment, session revalidation, permission-aware sections, focused unit tests, and selectable single-ABI Android CI builds. Google Android sign-in for distributed ADMIN APKs additionally requires the ADMIN package's Android OAuth client and the SHA-1 of a stable signing certificate.

User management, announcements, release policy, runtime settings, administrator invitations, and audit records are represented by the client/API contract. Their live data and write operations remain unavailable until matching backend endpoints exist.


The Administrators section includes a permission-scoped grant form for existing verified RAVEN23 accounts and a revoke action for non-owner memberships. Granting access does not create a user or send a password; the recipient signs in with their existing RAVEN23 email/password or linked Google identity and enrolls their own authenticator before receiving an ADMIN session.


### Reproducible CI signing

The Android CI job caches its development keystore and explicitly configures the generated release Gradle build to use that keystore when present. The workflow extracts the SHA-1 from the built APK and compares it with the cached key before uploading the artifact. This CI key is for repeatable development/testing APKs only; it is not the production distribution signing key. Register the package `com.m5ham3ds.raven23admin` and the verified signer SHA-1 as a separate Android OAuth client in the existing Google Cloud project.


## Login / Google sign-in repair

The ADMIN build now uses the live RAVEN23 backend URL, persistent CI signing and the existing Web OAuth server client ID. The current verified ARM64 artifact is documented in `phases/PHASE-20-ADMIN-LOGIN-REPAIR-2026-12-25.md`. Google Android OAuth still requires registering package `com.m5ham3ds.raven23admin` with its verified signer SHA-1 in Google Cloud.
