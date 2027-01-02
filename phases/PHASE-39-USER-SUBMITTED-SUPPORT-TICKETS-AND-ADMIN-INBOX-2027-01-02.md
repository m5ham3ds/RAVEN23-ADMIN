# Phase39 — User-Submitted Support Tickets & ADMIN Support Inbox

- **Status:** COMPLETE — source/CI accepted across all three repositories; production migration and deployed Backend verified. Physical-device acceptance remains a separate field check.
- **Opened:** 2 January 2027.
- **Repositories:** `m5ham3ds/RAVEN23`, `m5ham3ds/RAVEN23-BACKEND`, and `m5ham3ds/RAVEN23-ADMIN`.
- **Origin:** Phase37 explicitly deferred support tickets to a separate phase with a user-submitted case workflow. Playback diagnostics remain a separate optional privacy feature.

## Objective

Provide a genuine support workflow in which an authenticated RAVEN23 user deliberately creates a case, exchanges messages with authorized ADMIN staff, and tracks its status. The ADMIN client receives a proper ticket inbox and case-detail flow backed by server-authorized APIs. This must not become a raw playback-event viewer.

## Scope

### RAVEN23 user experience

- Add a clear Contact Support entry point without changing the primary player/navigation experience.
- Allow an authenticated, non-guest user to create a ticket with a category, concise subject and plain-text description.
- Show only that account's tickets, current status, timestamps and message thread.
- Allow the owner to reply while the ticket is open or waiting for the user.
- Explain that passwords, access tokens, payment credentials and stream URLs must not be submitted.
- Do not automatically attach playback diagnostics, account/device internals, screenshots or content identifiers. Any future diagnostic attachment requires a separate explicit-consent design.

### Backend API and data model

- Add durable ticket and message records with foreign keys, indexes and timestamps. Define a retention/deletion policy before applying the migration; do not silently retain tickets forever.
- Define a controlled state machine: `open`, `in_progress`, `waiting_user`, `resolved`, and `closed`.
- Provide authenticated user endpoints to create, list and view tickets and post replies. Enforce strict ownership on every read/write; guests cannot create or access tickets.
- Provide separate ADMIN endpoints for listing/filtering, viewing, replying and permitted status changes.
- Enforce request size, subject/body limits, rate limits, safe plain-text storage and pagination. Never trust client-supplied owner ID, staff identity, role or status.
- Audit staff replies and privileged state transitions without copying message bodies or secrets into audit metadata.

### ADMIN workflow

- Add a dedicated Support Tickets destination separate from Support & Playback Diagnostics.
- Add non-inheriting, server-enforced permissions: `support.tickets.read`, `support.tickets.reply`, and `support.tickets.manage`.
- Provide inbox filters for status/category and a case view with chronological user/staff messages.
- Allow authorized staff to reply and apply only valid status transitions. The UI must distinguish a saved Backend response from a pending or failed request.
- Preserve the existing mobile bottom-navigation layout; use the drawer/sidebar for the new destination.

## Security and privacy boundaries

- The ordinary user API authenticates the canonical RAVEN23 account; users can only access their own tickets.
- ADMIN calls require the separate MFA-protected ADMIN session. Each ticket permission is checked by Backend middleware on every endpoint; client-side hiding is not authorization.
- No public ADMIN registration, client-selected staff ID, unrestricted user search, raw diagnostics or account/device identity disclosure is added.
- Version 1 has no file attachments, no external ticketing SaaS, no automatic FCM/email delivery and no automatic diagnostic upload.
- Ticket messages are user-generated text and must be rendered as text, not trusted HTML.
- Retention/deletion semantics must be decided before production migration.

## Delivery slices

1. **39.1 — Contract:** finalize fields, status transitions, permissions, rate limits, retention policy and negative authorization matrix.
2. **39.2 — Backend:** migrations, models, policies/middleware, user and ADMIN endpoints, audit events and feature tests.
3. **39.3 — RAVEN23:** create/list/detail/reply screens, validation, loading/error states and ownership tests.
4. **39.4 — ADMIN:** protected inbox, detail/thread, reply and status transitions with permission-denial widget tests.
5. **39.5 — Cross-repository acceptance:** Flutter-to-Laravel contract tests plus Backend Docker/Auth/Pint/Security and ADMIN Android Analyze/tests/ARM64 gates on exact SHAs.

## Acceptance criteria

- A user cannot enumerate, read, reply to or change another user's ticket, including by substituting a ticket ID.
- Guest sessions cannot create or read support tickets.
- An ordinary Sanctum token cannot call ADMIN ticket endpoints.
- Each ADMIN permission is isolated; read-only users cannot reply or change status.
- Invalid status transitions, over-limit messages, pagination and rate limits are covered by tests.
- User and ADMIN clients cover authorized, empty, loading, error and denied states without fabricated data.
- CI proves the cross-repository HTTP contract. Production rollout and physical-device checks are recorded separately and do not depend on waiting for unrelated once-daily jobs.
- No playback diagnostic is attached or ingested unless a separate explicit consent contract is approved.

## Current decision

Phase39 is opened from the deferred Phase37 support workflow. Implementation begins with 39.1 contract and retention-policy decisions, then proceeds Backend → RAVEN23 → ADMIN, with a cross-repository integration test after each slice. This specification commit does not change production schema or user-facing behavior.


## Final acceptance — 2 January 2027

**Disposition:** Phase39 is accepted for source, CI and production schema/deployment. It is not a claim that a real user has submitted a production ticket or that a physical-device conversation was exercised.

### Accepted source and CI heads

- Backend Phase39 API SHA: `553054c4396b844dea66ff4db1f61e17935c0e7f`. Docker [#1141](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53226547584), Authentication [#763](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53226547593), Pint [#885](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53226547581), and Security [#887](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53226547475) all completed SUCCESS on this SHA.
- ADMIN SHA: `bb35f2f059eef29ab1d9df485ef40e1f4df6c5e6`. Android CI [#211](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53230271432) passed analysis, unit/widget tests, selected-ABI APK build, native-library layout, package/ABI and persistent signer verification. Artifact: `18437719218` (`RAVEN23-ADMIN-arm64-v8a-apk`, 10,619,953 bytes). The support inbox test includes read, reply and a valid status transition on a 320px phone layout.
- RAVEN23 SHA accepted for the ticket workflow: `8e9457eb1585e2c2c7dd4e1d0b441ba0d788f020`. Android [#730](https://github.com/m5ham3ds/RAVEN23/actions/runs/53235385892) and Laravel HTTP Integration [#326](https://github.com/m5ham3ds/RAVEN23/actions/runs/53235385938) passed on this exact head. ARM64 APK artifact `18441135773` (45,281,388 bytes).
- The dedicated Flutter-to-Laravel support-ticket HTTP contract was introduced on app SHA `53533e1511bf136ca1e65620d9f2710610b3301a`, fixed to keep the generated second-account username within Laravel's 30-character limit on `e1c0beef7fead3214ecfa14f410648bb538f632b`, and passed in Laravel HTTP Integration [#321](https://github.com/m5ham3ds/RAVEN23/actions/runs/53230121703). It then remained present on the later accepted RAVEN23 head above.

### Production deployment and database evidence

- Render deploy `dep-dcs4ofjncjis73cddeb0` is LIVE on Backend SHA `553054c4396b844dea66ff4db1f61e17935c0e7f`. Its build and deploy events completed successfully; the startup migration hook reported `Nothing to migrate` and `Release migrations completed successfully`.
- Neon production records migration `2027_01_02_000039_create_support_ticket_tables` in batch 17. Both `support_tickets` and `support_ticket_messages` exist with their foreign keys and indexes.
- A read-only production count returned zero ticket rows and zero message rows. No synthetic ticket, test account, test reply, notification or production record was created.

### Boundaries that remain separate

- No real owner-device support conversation was performed as part of this source/CI acceptance.
- No FCM/email delivery, file attachments, diagnostic attachment or external support service was introduced.
- The 180-day retention policy and deterministic scheduler tests remove the need to wait for a daily cycle during CI; a natural production prune log is operational follow-up, not a development gate.
- Playback diagnostics remain independent and opt-in. Support tickets do not ingest or attach diagnostic events.

---
