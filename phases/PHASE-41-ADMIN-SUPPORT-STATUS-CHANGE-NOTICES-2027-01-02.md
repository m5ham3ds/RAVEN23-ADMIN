# Phase41 — Push-independent ADMIN support status-change notices

- Status: IMPLEMENTATION + EXACT-HEAD CI VALIDATION IN PROGRESS.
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

- [ ] A valid ADMIN status transition creates one published announcement for the exact ticket owner inside the same transaction as ticket update and audit.
- [ ] A second account sees no notice for that ticket.
- [ ] An invalid status transition creates no announcement and does not change ticket state.
- [ ] Announcement title/body contain only a safe status label and public ticket reference; no account PII, staff message or diagnostic data.
- [ ] The existing RAVEN23 modal presents and acknowledges the status notice through the authenticated read receipt; no /push/messages/* endpoint is requested.
- [ ] Backend Authentication, Pint, Docker and Security pass on the exact final Backend SHA.
- [ ] RAVEN23 Laravel HTTP Integration, Flutter analysis/tests, ABI/offline gate and ARM64 APK/package/signature audit pass on the exact final app SHA.
- [ ] ADMIN Phase40 app code remains CI accepted; this phase does not modify the ADMIN app.
- [ ] Render deploy of the final Backend SHA is LIVE. No production ticket/status/announcement is inserted as a deployment probe.
- [ ] Physical-device popup/read-receipt verification remains a field check.

## Current implementation commits

- Backend status-change announcement: 9dee55d80124588ca72f87879fc39966762cd03a.
- Backend owner/isolation/invalid-transition feature coverage: 214a9bf783c4114440300686fe95537494415cb3.
- RAVEN23 status-notice presentation test: f5fb0fb601094f349d8b9bbbda41ead2a5699da6.
- ADMIN application code is unchanged. Phase41 source/CI acceptance must use the final current heads, not these intermediate commits.

## Current CI snapshot — 2 January 2027

- Backend current implementation/test head: 214a9bf783c4114440300686fe95537494415cb3. Authentication #768 SUCCESS; Pint #890, Docker #1146 and Security #892 are running.
- RAVEN23 current test head: f5fb0fb601094f349d8b9bbbda41ead2a5699da6. Laravel HTTP Integration #333 and Android APK #737 are running.
- ADMIN application source remains bb35f2f059eef29ab1d9df485871630b93869c1a; Phase40 governance/docs head is 5f5c666440ad883da6b0805a8b0de7e8434fe6bf, with Android CI #214 SUCCESS (29/29 steps).
- Phase41 is not accepted until exact-head checks and final Render deployment pass.
