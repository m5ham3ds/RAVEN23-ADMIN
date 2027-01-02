# Phase41 — Push-independent ADMIN support status-change notices

- Status: COMPLETE — exact-head source/CI, Render deployment and production privacy checks accepted. Physical-device popup/read-receipt remains a separate field check.
- Opened: 2 January 2027.
- Repositories: RAVEN23-BACKEND, RAVEN23, and this ADMIN repository for phase governance.
- Dependency: Phase39 ticket workflow and Phase40 reply notifications — source/CI/deployment accepted.

## Gap

Phase40 publishes a private in-app notice when ADMIN sends a reply. The existing ADMIN inbox also supports valid status-only transitions, but those transitions update the ticket and audit log without telling the ticket owner. A user can therefore return to the app and still see an old state until they open the support page.

## Objective

When an authorized ADMIN member successfully changes a ticket status, publish a generic, targeted in-app announcement for the ticket owner using the existing Laravel announcements feed and existing RAVEN23 popup/read-receipt pipeline.

## Scope

### Backend

1. Create the status announcement in the same DB transaction as the ticket status update and existing admin.support.ticket.status_changed audit event.
2. Notify only the immutable ticket owner from support_tickets.user_id; never accept an owner ID from the request.
3. Notify only after a valid state transition. An invalid transition must not create an announcement.
4. Include the public ticket reference and a safe status label only: in_progress, waiting_user, resolved, or closed.
5. Do not include email, username, message text, staff note, device identifier, diagnostic payload or content URL.
6. Keep the existing support.tickets.manage middleware and admin session authorization; no new route or permission is added.

### RAVEN23

- Use the existing authenticated user/announcements feed and modal queue.
- Present the status notice through the existing popup and acknowledge it with the existing read receipt.
- Preserve owner isolation, deduplication and boot/resume/account-change refresh cadence.
- Do not add Push, email, external provider calls, background polling, timers or workers.

### ADMIN

- Keep the existing status selector and support inbox unchanged.
- The server remains the authority. A status notice is generated only after the backend accepts a valid transition.
- No additional ADMIN UI or client-side permission logic is required.

## Acceptance gates

- [x] A valid ADMIN status transition creates one published announcement for the exact ticket owner inside the same transaction as ticket update and audit.
- [x] A second account sees no notice for that ticket.
- [x] An invalid status transition creates no announcement and does not change ticket state.
- [x] Announcement title/body contain only a safe status label and public ticket reference; no account PII, staff message or diagnostic data.
- [x] The existing RAVEN23 modal presents and acknowledges the status notice through the authenticated read receipt; no /push/messages/* endpoint is requested.
- [x] Backend Authentication, Pint, Docker and Security pass on the exact final Backend SHA.
- [x] RAVEN23 Laravel HTTP Integration, Flutter analysis/tests, ABI/offline gate and ARM64 APK/package/signature audit pass on the exact final app SHA.
- [x] ADMIN Phase40 app code remains CI accepted; this phase does not modify the ADMIN app. ADMIN documentation CI #215 also passed on the final Phase41 governance commit.
- [x] Render deploy of the final Backend SHA is LIVE. No production ticket/status/announcement is inserted as a deployment probe.
- [ ] Physical-device popup/read-receipt verification remains a field check.

## Current implementation commits

- Backend status-change announcement: 9dee55d80124588ca72f87879fc39966762cd03a.
- Backend owner/isolation/invalid-transition feature coverage: 214a9bf783c4114440300686fe95537494415cb3.
- RAVEN23 status-notice presentation test: f5fb0fb601094f349d8b9bbbda41ead2a5699da6.
- ADMIN application code is unchanged. Phase41 source/CI acceptance must use the final current heads, not these intermediate commits.

## Final acceptance — 2 January 2027

### Exact source heads and CI evidence

- **Backend:** `214a9bf783c4114440300686fe95537494415cb3`.
  - [Authentication #768](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53241830700) — SUCCESS.
  - [Pint #890](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53241830699) — SUCCESS.
  - [Docker #1146](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53241830714) — SUCCESS; runtime/build/validation 32/32 and trusted release-signing/evidence 17/17.
  - [Security #892](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53241830672) — SUCCESS.
  - Signed release bundle: artifact `18443198126` (`raven23-release-bundle-214a9bf783c4114440300686fe95537494415cb3`, 569,631,310 bytes).
- **RAVEN23:** `f5fb0fb601094f349d8b9bbbda41ead2a5699da6`.
  - [Laravel HTTP Integration #333](https://github.com/m5ham3ds/RAVEN23/actions/runs/53241958019) — SUCCESS, 18/18 steps.
  - [Android APK #737](https://github.com/m5ham3ds/RAVEN23/actions/runs/53241958006) — SUCCESS, 35/35 steps, including Flutter analyze/tests, Gradle 8.14 wrapper, ABI/offline-download gate, ARM64 APK, package/ABI audit and artifact uploads.
  - APK artifact `18443542948` (`RAVEN23-apk`, **45,281,469 bytes**); build report/diagnostics artifact `18443842046` (203,429 bytes).
- **ADMIN:** application code `bb35f2f059eef29ab1d9df485871630b93869c1a`; Phase41 governance head `836c7edb2303e6689ca80c3154f580838bfab714`.
  - [Android CI #215](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53242130999) — SUCCESS, 29/29 steps.
  - ADMIN APK artifact `18443616269` (`RAVEN23-ADMIN-arm64-v8a-apk`, **10,619,961 bytes**). ADMIN UI source was not modified by Phase41.

### Render and production database/privacy evidence

- Render deployment `dep-dcs6sbo473hc73fk7h6g` is **LIVE** on Backend SHA `214a9bf783c4114440300686fe95537494415cb3`. The preceding deploy for intermediate implementation commit `9dee55d8` was automatically canceled by the newer test commit; the final deployment completed successfully.
- Neon production still records Phase39 migration `2027_01_02_000039_create_support_ticket_tables` in batch 17. Phase41 adds no schema migration.
- Read-only production counts: support tickets **0**, support messages **0**, support reply/status announcement rows **0**. No synthetic support case, reply, status change or announcement was inserted as a deployment probe.
- Status notices are generic and owner-targeted; they contain only public ticket reference and safe status label. Ticket status, audit record and announcement are written in the same transaction.
- Delivery is best-effort on app boot, app resume or account change; no realtime claim is made while the app remains continuously foregrounded. No FCM/OneSignal/email, worker, new Cron or background timer was introduced.
- Physical-device popup/read-receipt verification remains a field check and has not been claimed as completed.

**Disposition:** Phase41 is source/CI/deployment accepted. The only outstanding check is physical-device observation, which does not block the next source-development phase.
