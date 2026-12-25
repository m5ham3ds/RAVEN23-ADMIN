# Phase19 implementation report — RAVEN23-ADMIN — 25 December 2026

## Base and scope

- ADMIN base SHA: `1b5d9b83041eb043c7d22bb1891330365bd36b28`.
- Backend implementation SHA: `d1f5ec65ce9f19bb84fd30b2c6067abc2cfccbd1`.
- Main app `m5ham3ds/RAVEN23` was not changed.

## Implemented client changes

- Added pinned `google_sign_in: 7.1.1`.
- Added `lib/admin_google_sign_in.dart`, using the existing Web OAuth client ID as server audience and sending only a Google ID token to Laravel.
- Added Google sign-in to the ADMIN login screen, posting to the separate `admin/auth/google` endpoint.
- Updated email/password sign-in to accept the same RAVEN23 account and parse the backend MFA challenge.
- Added first-enrollment TOTP key display and six-digit code entry. The client never stores the enrollment key as a session credential.
- Improved server validation error display and updated product/security docs to match the canonical identity decision.

## External gates / not claimed

- The backend commit has its own CI runs; client CI starts only after ADMIN commit is pushed.
- Neither repository has been deployed to the production service in this change.
- No production migration, owner bootstrap, or live database mutation was performed.
- ADMIN Android Google sign-in remains gated on registering package `com.m5ham3ds.raven23admin` + stable signing SHA-1 in Google Cloud. Current CI signing is generated/debug and is not a stable production OAuth identity.
- No stable release signing key was added or disclosed.

## Security boundary

Normal RAVEN23 Sanctum tokens do not authorize ADMIN. A correct password or verified Google identity is only the first factor; active admin membership and verified TOTP are still required. No credentials or signing material were committed.
