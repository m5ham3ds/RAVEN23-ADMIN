# Repository synchronization and current-main readiness — 1 January 2027

## Scope

This report reconciles the RAVEN23-ADMIN repository documentation and `phases/` history against the current `main` heads of ADMIN, RAVEN23-BACKEND and the primary RAVEN23 app. The primary app was inspected read-only. No production Render/Neon settings, schemas, accounts, devices, notifications, wallets or releases were changed.

## Current source snapshots

| Repository | Main SHA | Current findings |
|---|---|---|
| ADMIN | `090f6052f37ebcd113aa976dea5808eaf6730404` | Direct System settings navigation, confirmed device deletion, Phases 19–33 surfaces and tests are present. |
| BACKEND | `693efbc9097d52ed544d5a6f8a9990d81c5851e5` | Separate admin session/MFA and permission middleware; device identity grouping/delete contract; public app config revisions; release policy/bootstrap; FCM campaign outbox. |
| RAVEN23 | `dae3bb3b3c66d6bea575954e7b3a68496a95d723` | Stable device identity registration is present. Latest Android build fails at analyzer test-double overrides; Laravel integration on same SHA passes. |

## CI state reconciled

### ADMIN

Android CI #175 passed on ADMIN SHA `090f6052f37ebcd113aa976dea5808eaf6730404`. The run includes format, Flutter analyze, Flutter tests, ARM64 release APK, package/ABI verification, signer verification and artifact upload.

### BACKEND

The latest inspected same-main runs all passed on `693efbc9097d52ed544d5a6f8a9990d81c5851e5`:

- Docker Validation #1104.
- Authentication Regression #726.
- Pint #848.
- Security Scan #850.

### Primary RAVEN23 app (read-only)

- Laravel HTTP Integration #289 passed on `dae3bb3b3c66d6bea575954e7b3a68496a95d723`.
- Android APK workflow #693 failed at Flutter analyzer; no Flutter tests or APK build ran.
- The two build-stopping errors are invalid overrides in `test/provider_health_session_controller_test.dart:198` and `test/screens/common/source_health_probe_service_test.dart:1331`: test doubles omit the optional `SourceHealthCancellationToken? cancellationToken` argument added to the source-health API. The analyzer reported 102 issues in total, with those invalid overrides being the blocking errors. This was not repaired here because the main app remained read-only under the ADMIN repository boundary.

## Documentation reconciliation

1. Updated the root README's implementation status to include the direct settings destination, safe device deletion, stable identity grouping, versioned config and FCM boundaries.
2. Updated `phases/README.md` with current source SHAs, latest CI evidence, supersession notes and current phase dispositions; the original 25 December audit and chronological failure records remain as historical evidence.
3. Reconciled Phase22's old More navigation snapshot with the Phase34 navigation change.
4. Corrected Phase23's historical statement that the main app does not consume published releases; current Backend ReleasePolicy/config bootstrap feeds the app update gate.
5. Recorded the Phase33 campaign contract separately from in-app announcements and preserved the production-disabled Push boundary.
6. Updated Phase32/33 CI acceptances and added Phase34 navigation/device-deletion acceptance.
7. Added this report as the central audit trail for the sync.

## Phase disposition and next step

- Phases 28–31 are source/CI accepted and retained as documented.
- Phase32 versioned app configuration is source/CI accepted; live publication is not claimed.
- Phase33 FCM campaign composition/queue API is source/CI accepted; production Push remains disabled and physical receipt is unverified.
- Phase34 direct system settings navigation and safe device deletion is source/CI accepted.
- Phase35 is next: implement a protected System Health endpoint and dedicated ADMIN dashboard. Health states must distinguish healthy/degraded/critical from disabled/unmeasured; queue worker/scheduler/third-party health must not be asserted without a reliable heartbeat or bounded probe.

## Evidence links

- [ADMIN Android CI #175](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52847179475)
- [Backend Docker Validation #1104](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633195)
- [Backend Authentication Regression #726](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633413)
- [Backend Pint #848](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633205)
- [Backend Security Scan #850](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633184)
- [RAVEN23 Android APK #693](https://github.com/m5ham3ds/RAVEN23/actions/runs/53158987855)
- [RAVEN23 Laravel HTTP Integration #289](https://github.com/m5ham3ds/RAVEN23/actions/runs/53158987697)

## Operational boundary

This synchronization is documentation/source-history maintenance only. No production data deletion, device block/restore, release publication, public app-config publication, notification campaign, credential change or infrastructure setting change was executed.
