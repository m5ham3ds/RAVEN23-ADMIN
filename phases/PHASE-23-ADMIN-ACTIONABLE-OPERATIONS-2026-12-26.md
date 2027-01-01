# Phase23 — Actionable ADMIN operations and management controls — 26 December 2026

## Scope and boundaries

- ADMIN repository: `m5ham3ds/RAVEN23-ADMIN`, branch `main`.
- Backend repository: `m5ham3ds/RAVEN23-BACKEND`, branch `main`.
- The main application repository `m5ham3ds/RAVEN23` was not modified.
- Existing admin-authentication, membership, permission and audit contracts remain authoritative. Client-side permission checks only control visibility; the backend repeats authorization for every mutation.
- No public administrator registration was added.

## Why this phase was required

The Phase22 snapshot described several management APIs as unavailable. The backend had since implemented those contracts and added feature tests, but the ADMIN interface had not caught up: user detail actions were absent, notifications discarded the announcements collection, runtime settings showed diagnostics only, and old read-only notices incorrectly stated that the routes did not exist.

This phase closes that frontend/backend wiring gap and adds two audited update operations for editable records.

## Functional controls now wired

### Users

- Search by name, email or username.
- Filter by all, active, suspended, verified, unverified or guest status.
- Server pagination with previous/next page controls.
- Selecting a user fetches `GET /api/v1/admin/users/{id}` and displays the complete admin detail response, including account/access state, suspension reason, device and push-subscription counts, entitlement ledger projection and wallet summary.
- Permission-gated actions invoke the existing API contracts:
  - Suspend with reason; backend invalidates Sanctum sessions and blocks suspended accounts through the platform's active-user enforcement.
  - Restore a suspended account.
  - Revoke all ordinary user sessions.
  - Grant or revoke the ad-free entitlement through the subscription event ledger; the UI never edits entitlement projections directly.
  - Send a warning into the user's in-app announcement inbox.
  - Permanently delete an ordinary user account, requiring exact-email confirmation. If a positive wallet balance exists, an explicit acknowledgement is also required. Administrator/owner accounts are protected and must be managed in the Administrators section.
- After successful actions the detail sheet closes and the list reloads, avoiding stale status/actions.

### Notifications

- The outbox/Push delivery queue remains a diagnostic read view; encrypted payloads and provider tokens are not exposed.
- Added an in-app announcement composer for title, body and category.
- Announcement records returned by the backend are now displayed separately from outbox records.
- Existing announcements can be edited (title, body, category) and deleted. Each operation is recorded in the admin audit log.
- These announcements are displayed in the RAVEN23 in-app inbox and remain distinct from device Push. Phase33 later added a separately permissioned FCM campaign composer and protected queued-delivery contract; production Push remains disabled under the default environment settings until explicitly enabled and physically verified.

### Runtime settings

- Added a real editor for the supported mutable runtime fields: maintenance mode and the public maintenance message.
- Save uses the protected `PUT /api/v1/admin/runtime-config` route and records the update in the audit log.
- `config.write` is required by both the interface and backend route.
- Runtime diagnostics remain visible but read-only. Secrets, environment variables, API keys and provider credentials are deliberately not editable or exposed in the APK.

### Releases

- Existing flow remains: create draft, publish, block and restore.
- Drafts can now be edited through a new protected `PUT /api/v1/admin/releases/{id}` contract.
- Editable draft fields include platform, channel, version, build number, minimum supported build, HTTPS download URL, release notes and mandatory-update flag.
- The backend rejects editing a non-draft release. A published release is immutable; changes after publication must be made as a new release to preserve release history and avoid mutating metadata for an already distributed build.
- Every update and lifecycle transition is audited.
- The release catalogue still manages metadata only. This phase does not claim that the main RAVEN23 client consumes the catalogue in its update flow.

### Administrators

- Grant ADMIN access to an existing RAVEN23 account (no account creation or public registration).
- Edit permissions for eligible non-owner memberships.
- Revoke non-owner administrator memberships and sessions.
- Owner protections and permission/delegation checks remain server-side.

### Intentionally read-only sections

- Overview metrics and audit history are read-only by design.
- Runtime environment diagnostics and notification outbox delivery details are read-only.
- Wallet balance, wallet status and entitlement details are visible in user records, but no arbitrary wallet credit/debit/refund interface was added because no approved admin wallet-adjustment API was found.
- User profile identity fields (name, email, username, password/provider identity) are not editable from ADMIN in this phase; there is no dedicated admin-safe profile mutation contract in the inspected API. The app does not call ordinary self-service profile endpoints using an administrator session.

## Backend routes and tests

New protected routes added in this phase:

- `PATCH /api/v1/admin/notifications/announcements/{announcement}` — update a live in-app announcement; requires `notifications.publish`, validates fields and appends an audit event.
- `PUT /api/v1/admin/releases/{release}` — edit a draft release; requires `releases.publish`, validates release metadata, rejects non-drafts and appends an audit event.

Backend feature tests added:

- Announcement updates become visible through the user's in-app announcement read endpoint.
- Release drafts can be updated, but editing after publication returns HTTP 409.
- Existing user lifecycle, session invalidation, entitlement ledger, announcement create/delete, maintenance-mode and protected account deletion tests remain part of the same AdminOperations feature suite.

## Security and operational safeguards

- No action bypasses the `admin.auth` middleware or route-level `admin.permission` checks.
- Owner and administrator accounts cannot be suspended or deleted through ordinary user lifecycle actions.
- No administrator registration endpoint or public privilege escalation path was introduced.
- Sensitive deletion and release lifecycle operations require explicit confirmation in the UI.
- Push tokens, encrypted notification payloads, API secrets and signing credentials remain server-side.
- Backend and client are committed to `main`; no branch was created, and the main application repo was not touched.

## Acceptance still required

- Record the final backend CI result for the latest backend main SHA after the announcement/release update routes and tests complete.
- Record the final ADMIN Android CI result for the latest ADMIN main SHA, including Flutter formatting/analyzer/tests, ARM64 APK build, native ABI verification, package identity, signing fingerprint and artifact upload.
- Real Google sign-in remains subject to the separately configured Android OAuth client for package `com.m5ham3ds.raven23admin`, the installed APK's actual signer SHA-1 and successful physical-device verification.
- Physical-device testing is still required for each new user-management, announcement, runtime-setting and release-edit flow against the deployed backend. Passing CI does not prove deployment or device acceptance.

## Disposition

**Implemented in ADMIN:** user search/filter/pagination/details and lifecycle actions; in-app announcement create/edit/delete; runtime maintenance controls; release draft editing and existing release lifecycle actions; administrator grant/permission/revoke management.

**Still intentionally unavailable:** live Push delivery, secret/environment mutation, arbitrary wallet adjustments, profile/credential edits, audit-log mutation, and edits to already-published releases.


## Current-main reconciliation — 1 January 2027

Phase23's implemented user, announcement, runtime and release-draft operations remain in the current code. Its historical release-catalogue limitation is superseded by the current release-policy/bootstrap path; its Push deferral is superseded by the Phase33 campaign API/composer, while the production provider remains disabled. Current ADMIN/backend CI evidence is recorded in `phases/README.md`.
