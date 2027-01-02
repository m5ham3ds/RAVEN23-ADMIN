# Phase40 — Push-independent support reply notices in RAVEN23

- **Status:** IMPLEMENTATION + EXACT-HEAD CI VALIDATION IN PROGRESS.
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

- [ ] Backend feature test proves the notice is published for the exact ticket owner and absent from another user's feed.
- [ ] Backend test proves the private staff reply body is not copied into the announcement body or audit metadata.
- [ ] Backend transaction semantics prove failed reply operations do not leave orphan notices.
- [ ] RAVEN23 test proves the existing announcement controller presents the notice once, with the normal modal type, then posts the authenticated read receipt.
- [ ] RAVEN23 test proves the notice path does not request `/push/messages/*`.
- [ ] Backend Authentication, Pint, Docker and Security pass on the exact final Backend SHA.
- [ ] RAVEN23 Laravel HTTP Integration, Flutter analysis/tests, ABI/offline gate and ARM64 APK/package/signature audit pass on the exact final app SHA.
- [ ] ADMIN Phase39 reply/status UI remains CI accepted; any changes to ADMIN source require a new exact-head Android CI run.
- [ ] Render deployment of the final Backend SHA is verified separately. No production announcement is inserted as a deployment probe.
- [ ] Physical-device popup/acknowledgement remains a field check; CI does not claim that a real owner's device received it.

## Current implementation commits

- Backend reply notice + owner-isolation feature test: controller commit `7cceba1ddd55584ede3a5a940a22708f635bbb28`, test commit `8a98ad404d77aee47dd82a002d8e3cd459125130`.
- RAVEN23 stale polling comment correction: `d7e2b38ae04ba4380d07733a1d2cc72dc24844da`.
- RAVEN23 in-app announcement/controller test: `de2f88cc9a6c85463bb9359eba44597c8383ada8`. The current app main may contain later source-health work; acceptance must use the final current `main` head, not these intermediate commits.

## Current CI snapshot — 2 January 2027

- Backend SHA `8a98ad404d77aee47dd82a002d8e3cd459125130`: Authentication #? SUCCESS; Pint #887, Docker #1143 and Security #889 are running.
- RAVEN23 SHA `ccd2af463b2dfbfc7b5d1011abc87e38c14058ab`: Laravel HTTP Integration #330 and Android APK #734 are running. This head also includes the independent Phase86 Stremio stream-candidate change; its test results must be preserved.
- ADMIN SHA `bb35f2f059eef29ab1d9df485ef40e1f4df6c5e6`: Android CI #211 SUCCESS; Phase40 makes no ADMIN UI code change.
- Phase40 is not accepted until all exact-head checks above and the final Render deployment check are complete.
