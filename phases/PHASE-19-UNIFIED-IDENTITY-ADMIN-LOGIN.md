# Phase19 — Unified RAVEN23 identity and ADMIN authentication

**Date:** 25 December 2026  
**Scope:** `RAVEN23-BACKEND` and `RAVEN23-ADMIN`; the primary `RAVEN23` app remains read-only.

## Product decision

One canonical RAVEN23 `users` record is used by the primary app and ADMIN. Use the same password or linked verified Google identity. A separate active `admin_memberships` record grants the role and permissions; authentication alone never grants admin access. There is no public admin registration and no second administrator password.

## Security design

- Active membership is required after primary credentials / Google identity have been verified.
- TOTP is required before an admin session is issued. The first verified login reveals an enrollment secret; the app prompts the user to save it in an authenticator and enter the six-digit code.
- TOTP secret is encrypted at rest. Challenge expires in five minutes, is single-use, and is limited to five wrong attempts.
- Admin session tokens are independent of Sanctum. Only SHA-256 hashes are stored. Sessions expire and are revoked at logout or membership revocation.
- All protected requests re-check active membership, verified user status, MFA confirmation, expiry and revocation.
- Ordinary RAVEN23 Sanctum tokens cannot access any admin route.
- Owner identity is bound to a single registry row; owner bootstrap is a server-only guarded command.
- Membership management accepts only existing verified non-guest RAVEN23 users. The owner or delegated permissions can grant scoped rights, update rights or revoke access.
- Audit records exclude passwords, Google ID tokens, TOTP seed/code and bearer tokens.

## Current API

- `POST /api/v1/admin/auth/login`
- `POST /api/v1/admin/auth/google`
- `POST /api/v1/admin/auth/mfa/verify`
- `GET /api/v1/admin/auth/me`
- `POST /api/v1/admin/auth/logout`
- `GET /api/v1/admin/administrators`
- `POST /api/v1/admin/administrators`
- `PATCH /api/v1/admin/administrators/{id}/permissions`
- `DELETE /api/v1/admin/administrators/{id}`

No public `/admin/auth/register` route exists.

## Owner bootstrap

Only after the backend release and additive migration are deployed, run from the server shell:

```bash
php artisan raven23:admin:bootstrap-owner verified-user@example.com
```

The target must already exist as a verified, non-guest RAVEN23 user. A different registered owner cannot be replaced. No live command has been run in Phase19.

## Google Android integration

ADMIN package is `com.m5ham3ds.raven23admin`. It needs its own Android OAuth client and the SHA-1 fingerprint of the stable APK signing certificate. The existing Web client ID is used as the backend token audience. Current CI signing is ephemeral/debug; configure a stable release keystore through GitHub Actions secrets and register its SHA-1 before treating Google sign-in on distributed APKs as operational. Never commit signing material.

## Acceptance gates

1. Password and Google authentication resolve the same RAVEN23 user row.
2. Membership is mandatory; no admin account is created by Google sign-in.
3. Correct TOTP is required before issuing a session.
4. Normal Sanctum token is rejected.
5. Expiry, logout, revoked membership and missing permissions are enforced server-side.
6. No public registration route.
7. Backend and ADMIN CI pass on exact current SHAs.
8. Production deployment, migration, owner bootstrap and real Android Google OAuth are independently verified before declaring the feature live.


## CI result

ADMIN CI #51836758962 passed on `1ce5541388af1c0d6fd46583a4eb44143f6a781a`. The APK package and single-ABI layout were verified. The artifact is published at <https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/51836758962/artifacts/17867663853>.

The implementation/CI slice is accepted, but Google Android client registration, stable production signing SHA-1, backend deployment/migration and first-owner bootstrap are not complete and are not claimed complete.
