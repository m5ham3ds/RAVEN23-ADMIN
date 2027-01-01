# Phase22 — ADMIN navigation, interaction and management UX — 26 December 2026

## Scope and repository boundaries

- Repository: `m5ham3ds/RAVEN23-ADMIN`.
- Work is committed directly to `main`; no additional branch was created.
- `m5ham3ds/RAVEN23` was not modified.
- The existing Laravel admin API was inspected before wiring new UI actions.

## Verified frontend defects corrected

1. Mobile navigation now uses a Material bottom navigation bar with Overview, Users, Notifications and More. More opens the remaining permission-visible destinations (Releases, Runtime settings, Administrators, Audit log and Settings). Wide layouts retain the navigation rail.
2. Added a dedicated Settings page for administrator identity, language preference, session information and sign-out.
3. Removed immediate sign-out from the app bar. Sign-out is only available in Settings and requires an explicit confirmation dialog before the server session/token and Google sign-in state are cleared.
4. The overview page now has a purpose-built control-centre header, spaced KPI sections and an explicit description of its read-only metric scope.
5. Generic records now have vertical spacing, a tappable surface and a details bottom sheet. User, notification, release, administrator and audit data show their available fields rather than being dead list rows.
6. Administrator details now expose a permission editor for eligible non-owner memberships. The editor uses the existing protected `PATCH /api/v1/admin/administrators/{id}/permissions` endpoint, verifies the local permission before sending, and relies on the server's existing `admins.update_permissions` authorization and delegation checks.
7. Release draft validation now requires an HTTPS URL with a host and no embedded user-info. Publish, block and restore each require confirmation before the corresponding server request.
8. Added client tests for the protected PATCH method/path and for rejecting paths outside the admin API namespace.

## Backend contract verification and deliberately unavailable actions

These are confirmed repository/API gaps, not completed features:

- User list/read is currently available, but the backend has no administrator user-detail route or authorized suspend/restore/ban, warning, subscription-management, session-revocation or permanent-deletion route. The client therefore does not expose fake action buttons. A real suspend/ban feature must be enforced by backend middleware across authenticated user requests, not merely by hiding the user in this admin UI. Subscription changes must follow the existing entitlement/event ledger rather than editing projections directly.
- Notifications are currently an outbox diagnostic/read view. There is no admin compose/publish/delete endpoint or persisted announcement source of truth. Phase15 explicitly remains blocked pending an owner-approved publication model. D-050/D-051 also keep external Push provider selection and live Push delivery disabled/deferred. No send/delete control has been represented as operational.
- Runtime configuration currently exposes non-secret diagnostics only. No server-authorized configuration mutation contract exists. The page remains read-only; secrets/environment variables are not exposed or editable from the APK.
- Administrators list/grant/revoke and permissions update exist server-side. The app now adds permission editing, while server-side owner/delegation protections remain authoritative.
- Releases support draft/create, publish, block and restore in the backend. These are admin-managed release records and are not yet evidence that the main RAVEN23 app consumes this catalog in its update flow.

## Google sign-in — outstanding external OAuth requirement

- The code uses `google_sign_in` 7.x, initializes the plugin with the server/Web client ID, obtains a Google ID token and submits it to `POST /api/v1/admin/auth/google`.
- Backend verification uses the Web client ID; this does not replace the Android OAuth client.
- ADMIN's Android application ID is `com.m5ham3ds.raven23admin`. Google Cloud must contain an Android OAuth client for this exact package name and the SHA-1 of the certificate that signs the installed APK. The main RAVEN23 app's Android OAuth client cannot be reused as the ADMIN Android client.
- Phase20 records a persistent ADMIN CI development signer SHA-1. That fingerprint is only appropriate for an APK signed with that CI development key; a differently signed distributed APK requires its actual signer SHA-1 to be registered. A production signer must be stable and separately verified.
- Repository code/CI cannot create or verify the Google Cloud OAuth client or prove a successful sign-in on the user's device. Google sign-in remains UNVERIFIED until the Android OAuth client matches the installed APK signer and a real-device flow reaches the backend and establishes an ADMIN session.
- No production Google credentials, signing keys or OAuth secrets were added to the repository.

## CI and acceptance

- Commit `bee6e3c221617beee3f39f51a317bf6be5741f83` added the UI changes. Its first Android CI run #22 stopped at Flutter analysis because of three lint infos in the new UI; tests and APK build were skipped.
- Commit `d06256569a09555f16a20880f19bd49360f75fb3` corrected the BuildContext async-gap and interpolation lints.
- Commit `dabcf8b059206be529257b3c66760c3d160d5c9a` added PATCH transport/security regression tests.
- Final acceptance must be taken from the CI run attached to the latest commit. A green analysis/test stage alone is not an APK acceptance; the release APK package, ARM64-only native libraries, signer and uploaded artifact must all pass.
- No claim is made that WhatsApp notifications, real Google OAuth, live Push delivery or the missing user-lifecycle actions have been validated.

## Disposition

**Completed in the ADMIN client:** mobile navigation, Settings, confirmed sign-out, dashboard layout, spacing/tappable record details, administrator permission editing, release action confirmations and URL validation.

**Still blocked or incomplete:** Google Android OAuth external registration/device verification; backend user lifecycle controls; notification campaign/announcement publishing and deletion; mutable runtime settings; live Push provider selection. These require backend work and/or an explicit owner decision before a functional UI is exposed.


## Phase22 follow-up — restore the full navigation sidebar

The bottom navigation was intended as a mobile shortcut, not a replacement for the original ADMIN navigation drawer. Commit `7e7ec6c6c2bd6c67d6b069d99c47008c5e97f2c8` restores both navigation patterns:

- On phones, the app bar has an explicit menu button that opens a 304px side drawer.
- The drawer shows the RAVEN23 ADMIN brand, the signed-in administrator's name/email/role, every permission-visible destination, selected-page highlighting and a protected-session footer.
- The bottom navigation remains available; selecting a drawer item changes the active page and closes the drawer.
- On wide layouts, the former narrow NavigationRail is replaced with a full 276px persistent sidebar using the same panel and active-state styling.
- Settings remains a normal destination in the side menu. Sign-out remains in Settings and still requires confirmation.
- The mobile More sheet no longer duplicates Releases, which already has its own bottom-navigation destination.

CI run #34 is attached to this commit. Its final Flutter analysis, tests, APK packaging, ABI and signing results are recorded after the run completes.

## Superseding status — Phase23 implementation, 26 December 2026

The original Phase22 backend-gap paragraph is a historical snapshot and is superseded by Phase23. The backend now exposes user lifecycle, announcement create/delete, and runtime maintenance mutation routes. ADMIN has now wired these operations into actual user details, notification announcements and runtime settings. Phase23 also adds protected announcement editing and draft-release editing, with backend feature coverage. See `PHASE-23-ADMIN-ACTIONABLE-OPERATIONS-2026-12-26.md` for current functional boundaries and outstanding acceptance.

The Phase22 claim that user lifecycle controls, announcement authoring/deletion and mutable runtime settings are unavailable should no longer be used as the current status. Live Push delivery, arbitrary wallet adjustments, user profile/credential changes and mutation of published release records remain outside the available approved contracts.


## Current navigation supersession — Phase34, 1 January 2027

The earlier **More** navigation and the earlier mobile navigation snapshot are historical. Phase34 removed the More destination and placed **إعدادات النظام** directly in the mobile primary navigation, linked to the protected `admin/runtime-config` resource. The dedicated local Settings destination remains in the drawer. The existing wide-screen sidebar/drawer behavior is retained. See `PHASE-34-DIRECT-SYSTEM-SETTINGS-AND-SAFE-DEVICE-DELETION-2027-01-01.md` and ADMIN Android CI #175.
