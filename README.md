# RAVEN23-ADMIN

The dedicated Flutter administration client for the RAVEN23 ecosystem.

## Repository rules

- Work directly on `main`; do not create feature branches.
- Keep all plans, decisions, audits, and CI evidence under `phases/`.
- Do not modify `m5ham3ds/RAVEN23` or `m5ham3ds/RAVEN23-BACKEND` from this repository.
- Keep the RAVEN23 visual identity: red `#FF0000`, dark surfaces, Figtree typography, and Phosphor icon dependency.
- Do not copy playback/download plugins, Firebase configuration, media permissions, or app signing material from the main media application.
- Never commit owner credentials, admin tokens, invitations, signing keys, or backend secrets.

## Security boundary

This app has no public registration and does not use RAVEN23 user login, Google user login, guest sessions, or ordinary user Sanctum tokens. Authentication is designed around a distinct administrator identity, a server-issued MFA challenge, and a separate administrator session.

The server must validate every administrator request and permission independently. Client-side role/permission checks only control presentation. The app fails closed if the admin API is missing, rejects the session, or cannot revalidate it.

**The backend admin API does not exist yet.** The foundation and proposed API/security contract are recorded in `phases/`. Successful administrator authentication and live management actions remain unavailable until the separate backend identity, MFA, session, permission, and management endpoints are implemented and security-tested.

This GitHub repository is currently public. Assume source code and APKs can be inspected or copied. Do not rely on app secrecy: server-side authorization is the effective access boundary. Repository visibility can be changed in GitHub settings if private source distribution is desired.

## Build

Install Flutter 3.35.7 or a compatible stable release with Dart 3.9+.

Generate the isolated Android host project (the Android directory is generated rather than copied from RAVEN23, avoiding inherited player, downloader, Firebase, and TV permissions):

```bash
flutter create --platforms=android --org com.m5ham3ds --project-name raven23admin .
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 \
  --dart-define=RAVEN23_ADMIN_API_URL=https://your-backend-host.example/api/v1
```

The generated Android application ID is `com.m5ham3ds.raven23admin`. The API URL is configuration, not a credential. Do not embed secrets with `--dart-define`.

## Initial implementation status

The first foundation includes bilingual Arabic/English UI, responsive navigation, RAVEN23 theme and typography, secure token storage, strict admin-only request paths, MFA-first sign-in, session revalidation, permission-aware sections, focused unit tests, and an ARM64 Android CI build.

User management, announcements, release policy, runtime settings, administrator invitations, and audit records are represented by the client/API contract. Their live data and write operations remain unavailable until matching backend endpoints exist.
