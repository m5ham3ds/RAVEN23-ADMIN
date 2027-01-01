# Phase35 — System Health monitoring

**Date:** 1 January 2027  
**Repositories:** `m5ham3ds/RAVEN23-BACKEND` and `m5ham3ds/RAVEN23-ADMIN`.  
**Primary RAVEN23 app:** read-only; no app code changed.  
**Status:** Source + automated CI accepted.

## Objective

Give administrators a protected health view based on measured checks, while clearly labelling services that do not yet have a heartbeat/probe contract. Avoid aggressive polling or exposing credentials, tokens, SQL or private-key material.

## Backend implementation

On Backend implementation SHA `496a00f62105bfe18784602584495f402b7b3ea7`:

- Added `GET /api/v1/admin/system-health` under the separate ADMIN authentication middleware.
- Added the dedicated `system.health.read` permission. `dashboard.read` is not a substitute. The capability is included in the backend allow-list and client permission editor.
- Measures current API request availability, database readiness, required schema, a temporary cache write/read/cleanup probe, supported queue depth/staleness/failure state, notification outbox counts and FCM configuration readiness.
- For database queue, reports pending/failed jobs and marks the queue degraded when failed jobs exist or the oldest available pending job is at least 15 minutes old. Queue depth is not treated as proof that a worker is online.
- Queue worker is `not_applicable` for the sync queue; for worker-based drivers it remains `unmeasured` until a heartbeat exists.
- Scheduler and external Scraper/TMDB/subtitle integrations remain `unmeasured` because no approved server-side heartbeat/probe contract exists.
- Push is `disabled` under the safe disabled configuration, `healthy` only when enabled and configuration-ready, or `degraded` when enabled but incomplete. Safe readiness codes only are returned.
- Overall status precedence is `critical > degraded > unmeasured > healthy`; unmeasured dependencies cannot result in a blanket healthy status.
- Response uses `Cache-Control: no-store`; the endpoint does not run a polling loop.

## ADMIN implementation

On ADMIN main `96ed150e52cfe3a3eed264c30307f9b1b80186a5`:

- Added the **System Health / صحة النظام** destination.
- Displays overall status, per-check cards, safe metrics, descriptions and generation timestamp.
- Supports Arabic/English status labels and an explicit manual refresh.
- Does not auto-poll or keep background connections open.
- Adds `system.health.read` to both the controller permission allow-list and administrator grant editor.

## Tests

Backend tests in `tests/Feature/AdminOperationsTest.php` verify:
1. Measured checks and unmeasured worker/scheduler/external states.
2. Explicit disabled Push status and absence of service-account JSON/private-key fields.
3. A principal with only `dashboard.read` receives 403.
4. A principal with `system.health.read` can read the endpoint.

ADMIN widget tests verify the destination, returned status labels, manual refresh request and visibility of lower checks after scrolling a 320px phone ListView.

## CI acceptance

### ADMIN

- [Android CI #180](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53164536818) — SUCCESS on `96ed150e52cfe3a3eed264c30307f9b1b80186a5`.
- Formatting, Flutter analysis, unit/widget tests, ARM64 APK, package/ABI and signer checks all passed.
- Artifact `RAVEN23-ADMIN-arm64-v8a-apk`, ID `18411736939`, size 10,526,338 bytes.

### BACKEND

Implementation SHA `496a00f62105bfe18784602584495f402b7b3ea7`:

- [Docker Validation #1108](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53164362353) — SUCCESS. SQLite, PostgreSQL, S3Mock, queue-worker safety, Neon PostgreSQL 18 synthetic migration rehearsal, backup/restore, non-root/readiness checks, isolated traffic rollback, production image provenance/SBOM and trusted release evidence passed.
- [Authentication Regression #730](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53164362369) — SUCCESS.
- [Pint #852](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53164362370) — SUCCESS.
- [Security Scan #854](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53164362325) — SUCCESS.

## Failure diagnosis and repair

- Backend Pint #849/#850 identified fully-qualified exception references. They were changed to imported exception symbols; Pint #851/#852 and Docker #1108's Pint step passed.
- ADMIN CI #178 failed a widget assertion because the FCM card was below the lazy phone-list viewport; the test now scrolls to the card.
- ADMIN CI #179 found a refresh callback returning a Future from `setState`; this was changed to a synchronous block assignment. ADMIN CI #180 passed.
- No CI gate was weakened or skipped.

## Acceptance boundaries

This is source and automated-CI acceptance only. No production deployment, live Render/Neon health call, secret change, notification campaign, device mutation, release publication or wallet mutation occurred. Safe Push defaults remain disabled; Push readiness is not confirmation that a handset received a notification. Worker, scheduler and external provider states remain unmeasured until instrumentation exists.

## Next phase

**Phase36 — Billing & Finance.** Start with read-only financial overview, wallets, immutable transactions, top-up settlement states and Plus entitlements. Any future balance adjustment needs an audited ledger-backed API, its own permission and explicit owner approval.
