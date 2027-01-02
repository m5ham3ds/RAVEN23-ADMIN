# Phase40 — Push-independent support reply notices in RAVEN23

- **Status:** COMPLETE — source, exact-head CI and Backend deployment accepted. Real-device popup/read-receipt verification remains a field check.
- **Opened:** 2 January 2027.
- **Repositories:** `m5ham3ds/RAVEN23-BACKEND`, `m5ham3ds/RAVEN23`, and this ADMIN repository for phase governance.
- **Dependency:** Phase39 support tickets — source/CI accepted, migration deployed and schema verified.
- **Product constraint:** Display user-facing support updates inside RAVEN23. Do not add FCM, OneSignal, email delivery, a persistent worker or a new Cron service.

## Verified starting state

The app already has a first-party in-app presentation pipeline independent of device Push:

- `AppRuntime.publicAnnouncementsEnabled` defaults to true.
- `AnnouncementRepository` reads the authenticated Laravel `GET /api/v1/user/announcements` contract and posts a read receipt to `POST /api/v1/user/announcements/{id}/read`.
- `InAppMessageController` queues notices by account owner, deduplicates identities, displays the modal presentation and marks the notice read when it opens.
- `NotificationController.boot/onResume` is wired into app startup and lifecycle handling.
- Laravel's `UserAnnouncementController` limits targeted announcements to the current account and exposes global announcements separately.
- The stale code comment that described public polling as disabled has been corrected. This phase does not implement the separate deferred public `/messages/active` or Push-message resolver contracts from Backend Phase15.

## Objective

When an authorized ADMIN staff member replies to a support ticket, the ticket owner receives a generic, private in-app announcement using the existing Laravel announcement feed. The popup must point the owner to the Support page without copying the staff message, diagnostics, account data or device identifiers into the notice.

## Delivery scope

### Backend

1. Create the support-ticket message, transition the ticket to `waiting_user`, append the existing privacy-safe audit event and create a published `admin_announcements` row **inside the same database transaction**.
2. Set `user_id` to the ticket's actual owner and `created_by_membership_id` to the authorized replying membership.
3. Use a fixed bilingual title and a generic body containing only the public ticket reference and directions to open Contact Support. Never copy the private support message into the announcement.
4. Keep the announcement on the existing authenticated `user/announcements` feed and read-receipt route. Do not add a separate read API or migration if the existing announcement schema suffices.

### RAVEN23

1. Use the existing authenticated announcement repository and modal queue; do not introduce an inbox page, a second notification service or a Push SDK.
2. Display a reply notice only for the account returned by Laravel, then acknowledge the corresponding announcement through the existing read receipt.
3. Preserve account-owner isolation, local deduplication, offline/retry behavior and the existing boot/resume polling cadence.
4. The current delivery guarantee is best-effort on app boot, app resume or account change. It is **not real-time while the app remains continuously foregrounded**; adding frequent polling or background wake-ups is not part of this phase.

### ADMIN

- Keep the existing Support Tickets composer/reply UI and permission model. No new client-side authority is added; Backend remains the source of authorization.
- A successful reply must continue to display a saved conversation response. The resulting in-app user notice is created server-side.

## Security and operational boundaries

- Only the ticket owner receives the notice; a second account must get no announcement row in its feed.
- Notification content must not contain the support reply body, user email, account ID, device fingerprint, stream/subtitle URL, raw error or diagnostic event.
- The row is inserted atomically with the support reply and audit record. A failed reply must not leave a notice behind.
- Read-receipt ownership remains enforced by the existing `UserAnnouncementController`.
- Do not call the notification outbox, FCM, OneSignal, email, external services or provider adapters.
- Do not add a polling timer, queue worker, scheduler entry, Render Cron service or background app task.

## Acceptance gates

- [x] Backend feature test proves the notice is published for the exact ticket owner and absent from another user's feed.
- [x] Backend tests prove the private staff reply body is not copied into the announcement body or audit metadata.
- [x] Ticket message, status, announcement and audit writes are in one DB transaction; a rejected reply to a closed ticket returns 409 and does not add an announcement.
- [x] RAVEN23 test proves the existing announcement controller presents the notice once, with the normal modal type, then posts the authenticated read receipt.
- [x] RAVEN23 test proves the notice path does not request `/push/messages/*`.
- [x] Backend Authentication, Pint, Docker and Security pass on the exact final Backend SHA.
- [x] RAVEN23 Laravel HTTP Integration, Flutter analysis/tests, ABI/offline gate and ARM64 APK/package/signature audit pass on the exact final app SHA.
- [x] ADMIN Phase39 reply/status UI remains CI accepted; Phase40 did not change ADMIN application code.
- [x] Render deployment of the final Backend SHA is LIVE. No production announcement was inserted as a deployment probe.
- [ ] Physical-device popup/acknowledgement remains a field check; CI does not claim that a real owner's device received it.

## Current implementation commits

- Backend reply notice + owner-isolation feature test: controller commit `7cceba1ddd55584ede3a5a940a22708f635bbb28`, test commit `8a98ad404d77aee47dd82a002d8e3cd459125130`; security assertions for audit redaction and no notice after a closed-ticket reply: test commit `17c9dc4fb6276ba931ba99c1534b8356c46fd0df`.
- RAVEN23 stale polling comment correction: `d7e2b38ae04ba4380d07733a1d2cc72dc24844da`.
- RAVEN23 in-app announcement/controller test: `de2f88cc9a6c85463bb9359eba44597c8383ada8`; source-health nullable URL guard and support dropdown deprecation repair: final app SHA `55e7f8fd4e642a59a28f1e443c71236faeaa3a60`.

## Final acceptance — 2 January 2027

### Exact source heads and CI

- **Backend:** `17c9dc4fb6276ba931ba99c1534b8356c46fd0df`.
  - [Authentication #766](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53239120271) — SUCCESS.
  - [Pint #888](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53239120299) — SUCCESS.
  - [Docker Validation #1144](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53239120332) — SUCCESS (32/32 runtime/build/validation steps and 17/17 trusted release-signing/evidence steps).
  - [Security #890](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53239120253) — SUCCESS after retrying a transient Docker Hub 502 while pulling Trivy. Gitleaks reported no leaks; the successful retry completed the image scan.
  - Render deploy `dep-dcs6gcu7bikc73fdvphg` is **LIVE** on this exact SHA.
  - Signed release bundle artifact: `18441822567` (`raven23-release-bundle-17c9dc4fb6276ba931ba99c1534b8356c46fd0df`).
- **RAVEN23:** `55e7f8fd4e642a59a28f1e443c71236faeaa3a60`.
  - [Laravel HTTP Integration #331](https://github.com/m5ham3ds/RAVEN23/actions/runs/53238274550) — SUCCESS.
  - [Android APK #735](https://github.com/m5ham3ds/RAVEN23/actions/runs/53238274590) — SUCCESS (35/35 steps), including analysis, focused Flutter tests, Gradle 8.14 wrapper generation, Android ABI/offline-download tests, ARM64 APK build, package/ABI audit and artifact uploads.
  - APK artifact `18442101776`, `RAVEN23-apk`, **45,281,798 bytes**.
  - The final analyzer fix promotes a validated direct stream URL before adding it to the deduplication/sample lists; the Phase86 Stremio direct-candidate change remains intact.
- **ADMIN:** application source `bb35f2f059eef29ab1d9df485871630b93869c1a`; Phase40 governance/specification head `29894839a366f8e8bcd43d84ba30a5adfab1c1b9`.
  - [Android CI #211](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53230271432) — SUCCESS for the Phase39 support inbox, reply and status transition UI.
  - [Android CI #213](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53237801087) — SUCCESS (29/29) on the Phase40 specification commit. Phase40 required no ADMIN UI-code change.

### Production and privacy verification

- Phase39 migration `2027_01_02_000039_create_support_ticket_tables` remains present in Neon production, batch 17. Phase40 adds no schema migration.
- Read-only Neon counts after the final Render deployment: support tickets **0**, support messages **0**, support-reply announcement rows **0**. No synthetic users, test tickets, replies or announcements were inserted into production.
- The support reply notice is a generic targeted Laravel announcement. It includes the public ticket reference but never copies the private staff reply or audit text. It is shown through the existing app popup and acknowledged through the existing authenticated read receipt.
- Delivery remains best-effort on app boot, app resume or account change; no real-time claim is made while the app stays continuously foregrounded. No FCM, OneSignal, email, worker, new Cron or background polling was added.
- Physical-device verification that the owner's app displays the popup and posts its read receipt remains a separate field check.

**Phase40 disposition:** source, CI, production deployment and database/privacy checks accepted. The only outstanding acceptance is physical-device observation; it is not a blocker for the next source-development phase.
