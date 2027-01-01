# Phase34 — Direct system-settings navigation and safe device deletion

**Date:** 1 January 2027  
**Repositories:** `m5ham3ds/RAVEN23-ADMIN` and its protected `RAVEN23-BACKEND` device API contract.  
**Main app:** read-only during this phase; its existing stable identity registration contract was verified.  
**Status:** Source + cumulative CI accepted.

## Scope and implemented behavior

- Removed the mobile **More** destination and added a direct primary-navigation destination labelled **إعدادات النظام**, opening the protected Runtime settings resource (`admin/runtime-config`). The separate local Settings destination remains available in the navigation drawer.
- Added administrator device deletion with a confirmation step. The UI distinguishes stable-fingerprint identity groups from legacy UUID-only installations and explains the deletion scope before the irreversible request.
- A stable-fingerprint identity deletion removes all installation UUID aliases associated with that fingerprint across accounts; the backend also revokes associated ordinary user sessions, push subscriptions and access-control rows and records an audit event.
- A legacy device without a stable fingerprint is deleted by exact installation UUID only. Device name/model is never used as proof to merge separate devices.
- The backend refuses deletion while any member of the stable identity group is blocked; an administrator must restore it first.
- The `devices.delete` permission is independently checked by the client for presentation and by the backend route middleware. The permission is delegatable through the administrator permissions editor.
- The confirmation dialog can scroll on compact phone layouts and offers cancel/confirm paths.

## Tests and CI

- Widget tests assert that More is absent, direct System settings exists, and it opens the runtime settings resource.
- Device deletion widget tests verify cancel performs no DELETE, confirm performs the exact DELETE request and the record is refreshed/removed in the deterministic adapter.
- Backend feature tests cover stable identity grouping, blocked-group deletion rejection, restore-then-delete, revocation of matching sessions/subscriptions/control records and audit recording.
- ADMIN main `090f6052f37ebcd113aa976dea5808eaf6730404` passed Android CI #175: formatting, Flutter analysis, unit/widget tests, ARM64 release APK, package/ABI verification, signer verification and artifact upload.
- Backend main `693efbc9097d52ed544d5a6f8a9990d81c5851e5` passed Docker Validation #1104, Authentication Regression #726, Pint #848 and Security Scan #850.

## Acceptance boundaries

- CI confirms source contracts and mocked UI interactions; production device deletion is an explicit destructive operation and was not invoked during this repository/documentation sync.
- Legacy UUID-only records cannot be automatically merged with same-model devices. The UI/backend preserve them as separate installations until an operator can safely identify the correct record.
- Physical-device confirmation that the settings navigation and deletion workflow fit the installed APK remains separate from the automated widget/CI gates.

## Evidence

- [ADMIN Android CI #175](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52847179475)
- [Backend Docker Validation #1104](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633195)
- [Backend Authentication Regression #726](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633413)
- [Backend Pint #848](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633205)
- [Backend Security Scan #850](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633184)
