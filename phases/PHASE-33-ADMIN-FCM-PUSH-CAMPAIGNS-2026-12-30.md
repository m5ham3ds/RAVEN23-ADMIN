# Phase33 — ADMIN FCM Push campaigns

**Date:** 30 December 2026  
**Repository:** `m5ham3ds/RAVEN23-ADMIN`  
**Scope:** ADMIN client and its protected Backend send contract. The primary RAVEN23 client is not modified in this phase.

## ADMIN implementation

- The Notifications page now keeps in-app inbox announcements separate from device Push.
- A new `notifications.push` permission controls the FCM campaign composer; it is distinct from `notifications.publish`.
- An authorized administrator can target all FCM subscriptions or one existing account by email.
- The UI shows FCM readiness and subscription count. After submission it reports queue counts and explicitly avoids claiming confirmed delivery.
- Permission delegation includes the new Push permission.
- Tests cover denial before network dispatch and the targeted campaign UI/request payload.

## Backend contract

- `POST /api/v1/admin/notifications/push` is guarded by the admin session, `notifications.push`, input validation and a rate limit.
- Firebase service-account OAuth and the FCM HTTP v1 sender use secrets from backend environment only.
- Campaign delivery is scheduled through the encrypted notification outbox and push queue. Device tokens are not returned to ADMIN.
- Config publish/restore invokes a generic refresh-push enqueue hook when the FCM backend reports ready.

## Runtime and acceptance boundaries

- The safe default remains `RAVEN23_PUSH_ENABLED=false` and `RAVEN23_PUSH_PROVIDER=none`.
- Production activation requires the Firebase service-account JSON in a backend secret environment variable, the FCM project, and deliberate owner-controlled enablement.
- A successful API response means only that outbox jobs were queued. It is not confirmation that Firebase accepted them or that a handset displayed the notification.
- RAVEN23 background/terminated receive handling and physical-device tests are not part of this ADMIN commit and are not claimed complete.
- No Render/Neon changes, real campaign sends, production key uploads or primary-app changes are made here.


## Cumulative CI acceptance — 1 January 2027

The current ADMIN main `090f6052f37ebcd113aa976dea5808eaf6730404` passed Android CI #175, including formatting, Flutter analysis/tests, ARM64 APK build, package/ABI/signer checks and artifact upload. Current Backend main `693efbc9097d52ed544d5a6f8a9990d81c5851e5` passed Docker #1104, Authentication #726, Pint #848 and Security #850.

- [ADMIN Android CI #175](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52847179475)
- [Backend Docker Validation #1104](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633195)
- [Backend Authentication Regression #726](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633413)

These are source/API/automated-build acceptances only. The safe provider defaults remain disabled. No campaign was sent by this documentation reconciliation, and it does not claim handset receipt or FCM production activation.
