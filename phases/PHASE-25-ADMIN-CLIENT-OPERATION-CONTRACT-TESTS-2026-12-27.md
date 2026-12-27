# Phase25 — ADMIN client operation contracts and permission-gating tests

**Date:** 2026-12-27  
**Repository:** `m5ham3ds/RAVEN23-ADMIN`  
**Branch:** `main`  
**Implementation SHA:** `d689cebe0862351487d6273f41d7a26c66c6e4ad`  
**Android CI:** [Run #56 — SUCCESS](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52043888345)

## Objective

Verify that every ADMIN operation method sends the intended HTTP method, protected API path, request payload and independent administrator bearer token. Verify that the client refuses mutations and protected reads before any network request when the signed-in administrator lacks the exact permission. Exercise the same production controller and API client used by the ADMIN app, with an isolated Dio HTTP adapter and no external network.

## Test coverage

Added `test/admin_operations_test.dart` with six tests:

1. **User lifecycle:** suspend, restore, revoke user sessions, grant entitlement, delete with email/wallet confirmation, and send a warning. The test checks methods, routes, trimming and payload fields.
2. **Announcements and runtime configuration:** create/update/delete in-app announcements and PUT supported maintenance settings. Returned maintenance settings are also checked.
3. **Administrators and releases:** grant an administrator, update permissions, revoke membership, create a release, edit a draft and publish/block/restore it.
4. **Read-only resource access:** checks the GET route, query parameters and administrator bearer token.
5. **Negative permission matrix:** attempts all 18 mutation variants plus a protected audit read using a restricted `users.read` principal. Every operation must throw `AdminApiException`, and the recording adapter must receive zero requests.
6. **Invalid input:** invalid entitlement actions/durations, announcement category, administrator permission, release build constraints/HTTP URL and release transition must be rejected before network dispatch.

Every positive request is checked for its exact HTTP verb and URI path under `/api/v1/admin/*`, plus `Authorization: Bearer ...`. The tests do not connect to Render, Neon, Google or any production service.

## Failure diagnosis and correction

- First Phase25 run #55 ([workflow run](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52043704398)) stopped at Flutter analysis. The sole finding was `unused_element_parameter`: the recording adapter exposed an optional `responseBody` parameter that the tests never supplied.
- The adapter now owns a fixed response fixture instead of exposing the unused parameter. This was a test-only correction; no app behavior, API route, permission, build setting, key or environment value changed.
- The rerun #56 on SHA `d689cebe0862351487d6273f41d7a26c66c6e4ad` passed every CI step.

## Acceptance evidence

| Gate | Result |
|---|---|
| Python Android ABI configuration tests | 21 passed |
| ADMIN build/OAuth configuration tests | 4 passed |
| Dart formatting | SUCCESS |
| `flutter analyze --fatal-infos` | SUCCESS |
| Flutter unit tests | All 15 passed, including all six Phase25 tests |
| ARM64 release APK build | SUCCESS |
| APK package / ABI verification | `com.m5ham3ds.raven23admin`; `arm64-v8a` only, with `libapp.so` and `libflutter.so` |
| APK signer verification | SUCCESS; SHA-1 `3c9edb8672aaddff3d3dcb653803580fc3ba2d6a` |
| APK artifact upload | SUCCESS; artifact `17949438788`, `RAVEN23-ADMIN-arm64-v8a-apk` |

CI run #56: https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52043888345

## Backend Phase24 prerequisite — accepted

Before Phase25 began, the backend exact-permission negative matrix and all required CI gates were accepted on `m5ham3ds/RAVEN23-BACKEND` SHA `5c8bf72f77cd4e609a07a0c6fced282adea291dd`:

- [Docker #1026](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52042505151) — SUCCESS, including 289 SQLite feature tests / 3,006 assertions, restricted-role PostgreSQL integration, migration rehearsal, S3Mock, encrypted/full-schema backup and restore, non-root HTTP smoke checks, isolated rollback and trusted release signing.
- [Security](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52042505089) — SUCCESS; all 12 steps, including production-image scanning and fixable HIGH/CRITICAL enforcement.
- [Authentication Regression](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52042505156) — SUCCESS; PostgreSQL auth/media integration reported 45 passed / 773 assertions, with two optional skips.
- [Pint](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52042505080) — SUCCESS.
- Trusted-main release-evidence signing — SUCCESS: current/rollback SLSA provenance and SBOM attestations, immutable manifest signature and evidence upload.

The final backend style repair removed one duplicate blank line before the permission-test helper. The earlier Pint finding in `PublicSubtitleController.php` was also corrected before the final SHA. No permission-test logic was weakened.

## Boundaries and remaining external acceptance

- Client permission checks are usability controls only. The Backend repeats authorization for every administrative route; Phase24's negative server-side tests remain the security authority.
- The test adapter is local and deterministic. Passing these tests does not establish real-device connectivity or a live request against the deployed API.
- Physical-device acceptance of the user, announcement, runtime and release workflows remains separate.
- ADMIN Google Android sign-in still requires successful owner-device verification with the exact package and signer. CI signer verification is not proof of a real Google sign-in.
- No production deployment, Render configuration, Neon production database, secret, signing credential or main RAVEN23 application source was changed in Phase25.

## Disposition

**Phase24 Backend authorization matrix: CI ACCEPTED.**  
**Phase25 ADMIN client operation contracts: CI ACCEPTED.**  
The ADMIN source and tests are on `main`; no branch was created.

## Backend mainline revalidation after Phase24 — 27 December 2026

The Backend main branch advanced beyond the original Phase24 acceptance SHA as follow-up formatting and Pint-baseline commits were added around `PublicSubtitleController.php`. The final current Backend head is now `a94eefb1ccaf70022717a7954d8fb1e0cf76d372`. Comparing the Phase24 acceptance SHA `5c8bf72f77cd4e609a07a0c6fced282adea291dd` with this head shows only two touched paths: `app/Http/Controllers/Api/PublicSubtitleController.php` and the new `pint.json`. The follow-up fixes did not change admin authorization routes or the Phase24 permission matrix.

All four Backend gates passed on this exact current head:

- [Docker Validation](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52047198964) — SUCCESS; build/test job 32/32 and trusted release-evidence signing job 17/17.
- [Security Scans](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52047198943) — SUCCESS; 12/12.
- [Authentication Regression](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52047198968) — SUCCESS; 12/12.
- [Laravel Pint](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52047198940) — SUCCESS; 7/7.

Docker evidence on `a94eefb`: SQLite feature suite 289 passed / 3,006 assertions; PostgreSQL auth/media integration 45 passed / 773 assertions with two optional skips; secondary SQLite feature suite 188 passed / 2,070 assertions; S3Mock integration 2 passed / 13 assertions. The PostgreSQL 18 migration rehearsal preserved synthetic account/session/cache/queue data, and encrypted plus full-schema backup/restore checks passed. The isolated rollback rehearsal and SHA-bound provenance/SBOM packaging also passed.

The trusted signer job completed successfully and uploaded:
- Release bundle artifact [`raven23-release-bundle-a94eefb`](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52047198964/artifacts/17951143202) — 569,545,432 bytes.
- Release inputs [`raven23-release-inputs-a94eefb`](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52047198964/artifacts/17951177808).
- Synthetic backup/restore evidence [`raven23-phase12-synthetic-restore-a94eefb`](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52047198964/artifacts/17950813974).

The interim Pint failures were diagnosed and corrected without disabling any rule: ordered imports, blank-line-before-return, and Laravel `phpdoc_align` spacing (the preset requires two spaces after `@param` and between the type and variable). The final Pint gate is green on `a94eefb`.

**Current Backend main CI status: ACCEPTED on `a94eefb`.** No production deployment or Render/Neon configuration change was made.
