# Phase39 — User-Submitted Support Tickets & ADMIN Support Inbox

- **Status:** OPEN — product/API contract and implementation planning.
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
