# RAVEN23-ADMIN phases and mandatory contract

**Date:** 2027-01-02 (Phase38 production rollout reconciliation)  
**Initial base:** `main` @ `d4e62ff7b36ccdb29956664290b79adb76fa9559`

## Working rules

1. Use `main` only; do not create branches.
2. Before every continuation, inspect this file, latest phase docs, current main, and CI.
3. Record meaningful implementation, audit, decision, failure, repair, and acceptance details under `phases/`.
4. Do not modify RAVEN23 or RAVEN23-BACKEND from this repository without explicit cross-repository authorization.
5. Do not copy the media app's Android permissions, Firebase configuration, playback/download plugins, or signing material.
6. Never commit credentials, static master passwords, invitations, API tokens, private keys, or production secrets.
7. Client-side permission gating is presentation only. Every administrative route/action must authorize on the server.
8. Do not call a feature operational until the backend endpoint exists and positive and negative authorization tests pass.
9. Provider choices remain deferred under Backend D-050/D-051; no external push, mail, hosting, or payment provider is selected here.
10. Validate formatting, analysis, focused tests, the selected single-ABI APK build, package/ABI identity, and CI before closing phases.


## Current repository snapshot — 2 January 2027 (Phase39–41 source/CI/deployment accepted; physical-device checks tracked separately)

This section is authoritative for the current state. Older dated audit entries remain historical evidence and are not the current implementation snapshot.

| Repository | Latest verified source / documentation head | Verified implementation / CI |
|---|---|---|
| `m5ham3ds/RAVEN23-ADMIN` | App code `bb35f2f059eef29ab1d9df485871630b93869c1a`; governance/docs current through Phase41 acceptance report commit. | Android CI #211 accepted Phase39 ticket UI; Phase40 and Phase41 documentation CI #214/#215 both SUCCESS (29/29 steps each). ADMIN UI source is unchanged by Phase40/41. |
| `m5ham3ds/RAVEN23-BACKEND` | `214a9bf783c4114440300686fe95537494415cb3`. | Authentication #768, Pint #890, Docker #1146 and Security #892 all SUCCESS. Render `dep-dcs6sbo473hc73fk7h6g` LIVE; signed release bundle `18443198126` generated. |
| `m5ham3ds/RAVEN23` | `f5fb0fb601094f349d8b9bbbda41ead2a5699da6`. | Laravel Integration #333 and ARM64 Android APK #737 both SUCCESS; APK artifact `18443542948` (45,281,469 bytes), diagnostics artifact `18443842046`. Phase86 Stremio source and Phase40/41 in-app support notices are included. |

### Verified current contracts

- ADMIN authenticates the canonical RAVEN23 user through a separate MFA-protected ADMIN session. Ordinary user Sanctum tokens do not authorize ADMIN routes.
- The client includes user lifecycle actions, protected announcements, release lifecycle/grace-period controls, device block/restore/deletion, stable-device identity awareness, versioned app configuration, FCM campaign composition, System Health, read-only Billing & Finance and the Phase37 Support & Playback Diagnostics aggregate page.
- Phase37 is **source/CI accepted** across all three repositories. Client consent is explicit, installation-local and OFF by default; Backend ingest is authenticated, allow-listed, rate-limited, idempotent and retained for 30 days; ADMIN reads aggregates only under `support.playback.read`.
- Phase37 does not add support tickets, raw event browsing, account/device lookup or content-level diagnostics.
- Phase35 System Health uses a dedicated `system.health.read` permission and reports unmeasured worker/scheduler/provider states honestly. Refresh is manual.
- Phase36 Billing & Finance uses a dedicated `billing.read` permission and five read-only Backend resources. It does not mutate balances or settle payments.
- Neon production records both migrations 000037 and 000038 in batch 16; the diagnostic tables and expected indexes exist. Consent and event row counts were zero during the audit, consistent with default-OFF consent.
- Phase38 has verified the deployed Render revision and migration state. The Backend now emits a privacy-safe completion log for the daily diagnostics prune command. The next scheduled-prune log and real-device opt-in/ingest/revocation acceptance remain open.

### Failure diagnosis and repairs

- ADMIN CI #178 failed because the FCM status card was below the lazy phone-list viewport; the test now scrolls to the card before asserting its status.
- ADMIN CI #179 exposed a refresh callback returning a Future from `setState`; the callback now uses a synchronous block closure. ADMIN CI #180 passed.
- Backend Pint #849/#850 flagged fully-qualified exception references. They were normalized to imported symbols; Pint #851/#852 passed and Docker #1108 reran Pint successfully.

### Phase36 — Billing & Finance (COMPLETE / CI-ACCEPTED)

- ADMIN UI implementation is on `a8e7e04975e4e11eb8328f5f4e4ab963114020c4`; [ADMIN Android CI #188](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53169625725) passed, including the focused widget test, unit suite, ARM64 APK, package/ABI checks, signer verification and artifact upload.
- Backend read-only finance API is on `1a34742360bb04821ff103e2a3a027a8553867a8`. Docker #1114, Auth #736, Pint #858 and Security #860 all finished **SUCCESS** on the exact same Backend SHA. Docker also passed SQLite (188/2,070), PostgreSQL (45/773; two optional skips), Neon PostgreSQL 18 migration rehearsal, synthetic backup/restore, non-root runtime, isolated rollback traffic switch, SLSA/SBOM attestations and signed immutable release manifest.
- Finance permissions are non-inheriting: `dashboard.read` alone cannot access the finance routes. The backend tests cover the dedicated capability and redaction of ledger internals.
- CI failures #184–#187 were traced to UI-test assumptions (lazy offscreen list items, text embedded in a multiline widget, and targeting an offscreen tab). The test now scrolls to the notice, asserts the standalone wallet title and uses a Tab-specific finder with `ensureVisible`; #188 passed.
- Payment-provider selection, top-up endpoints, settlement, coupons, refunds and automatic wallet renewal remain out of scope under the current Phase09/D-050/D-051 decisions. No balance-adjustment action was added.

See [Phase36 scope](PHASE-36-BILLING-AND-FINANCE-ADMIN-CONSOLE-2027-01-01.md) and [Phase36 progress report](reports/PHASE-36-ADMIN-FINANCE-CONSOLE-PROGRESS-2027-01-01.md).

### Phase37 — Support & Playback Diagnostics (COMPLETE / CI-ACCEPTED; production acceptance tracked in Phase38)

- RAVEN23 includes a separate installation-local diagnostics preference, default OFF, persisted across restarts and independent from Mixpanel and account-state cloud sync. Revocation closes the upload gate immediately.
- The client uses typed, bounded, allow-listed diagnostic events. Content identifiers, channel IDs, stream/subtitle URLs, account/device identities, raw exception text and Mixpanel property maps are excluded.
- Backend includes authenticated consent and ingest routes, UUID idempotency, strict enum/size/time/rate validation, HMAC pseudonymization, 30-day event retention and minimum-cohort suppression.
- ADMIN includes a dedicated **Support & Playback Diagnostics** page protected by `support.playback.read`. It reads only aggregate metrics, supports 7/30-day windows and hides all metrics and groups for suppressed cohorts.
- Phase37 does not add support tickets, raw event browsing, account/device lookup or content-level diagnostics.
- Source/CI acceptance is recorded in [ADMIN Phase37](PHASE-37-SUPPORT-AND-PLAYBACK-DIAGNOSTICS-2027-01-01.md), [Backend Phase37](https://github.com/m5ham3ds/RAVEN23-BACKEND/blob/main/phases/PHASE-37-PLAYBACK-DIAGNOSTICS-INGEST-AND-ADMIN-AGGREGATES-2027-01-01.md), and [RAVEN23 client Phase37](https://github.com/m5ham3ds/RAVEN23/blob/main/phases/PHASE-37-PLAYBACK-DIAGNOSTICS-CLIENT-CONSENT-AND-REPORTING-2027-01-01.md).
- Phase37 source/CI acceptance does not prove deployment or physical-device behavior. Production rollout and live end-to-end acceptance are separate in Phase38.

### Current phase disposition

| Phase | Disposition | Notes |
|---|---|---|
| 00–01 | Accepted historical foundation | Current package/build gates remain green. |
| 19–21 | Implemented; automated gates accepted | Separate admin identity/session and MFA; physical Google OAuth remains a separate acceptance check. |
| 22–23 | Superseded/extended | Current navigation, lifecycle operations and release/bootstrap integration supersede older snapshots. |
| 25–27 | CI accepted | API contract, responsive layout and operational widget tests. |
| 28–31 | CI accepted | Release grace period, device operations, Android TV releases and stable identity. |
| 32 | CI accepted | Versioned app config draft/publish/restore; no live publication claimed. |
| 33 | CI accepted | FCM campaign composer; production Push remains disabled pending owner configuration and physical receipt checks. |
| 34 | CI accepted | Direct System settings navigation and confirmed device deletion. |
| 35 | CI accepted | System Health API/dashboard and honest unmeasured states. |
| 36 | COMPLETE / CI-ACCEPTED | Read-only finance UI/API accepted. |
| 37 | COMPLETE / CI-ACCEPTED | Explicit consent, privacy-safe Backend ingest/retention, cohort suppression and permission-gated ADMIN aggregates. |
| 38 | ENGINEERING / DEPLOYMENT REVALIDATION | Frozen-clock test removes daily wait from CI; exact-head Backend and RAVEN23 workflows are still running. Natural scheduled log and real-device checks remain post-deploy field follow-up, not development blockers. |
| 39 | COMPLETE / SOURCE-CI-PRODUCTION ACCEPTED | User-submitted tickets, owner isolation, permission-gated ADMIN inbox/replies/status, Phase39 migration deployed, and production tables verified empty. Physical-device support conversation remains a field check. |
| 40 | COMPLETE / SOURCE-CI-DEPLOYMENT ACCEPTED | ADMIN support replies create private, generic in-app announcements through the existing RAVEN23 popup/read-receipt pipeline; no Push, email, Cron or worker. Physical-device popup/read-receipt remains a field check. |
| 41 | COMPLETE / SOURCE-CI-DEPLOYMENT ACCEPTED | Valid ADMIN ticket status transitions publish generic owner-only announcements in the existing RAVEN23 popup/read-receipt pipeline. Backend, app, ADMIN docs CI and Render are green; physical-device popup/read-receipt remains a field check. |

Phase39 specification: [User-Submitted Support Tickets & ADMIN Support Inbox](PHASE-39-USER-SUBMITTED-SUPPORT-TICKETS-AND-ADMIN-INBOX-2027-01-02.md).

Phase40 specification and final acceptance: [Push-independent Support Reply Notices](PHASE-40-SUPPORT-TICKET-IN-APP-REPLY-NOTIFICATIONS-2027-01-02.md).

Phase41 specification: [Push-independent Support Status Notices](PHASE-41-ADMIN-SUPPORT-STATUS-CHANGE-NOTICES-2027-01-02.md).

Phase38 must not be called fully field-accepted until the natural scheduled log and owner-device consent/revocation check are observed. Those field checks do not block independent source development after exact-head CI and deployment gates pass.

### Latest acceptance links

- [ADMIN Android CI #180](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53164536818)
- [Backend Docker Validation #1108](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53164362353)
- [Backend Authentication Regression #730](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53164362369)
- [Backend Pint #852](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53164362370)
- [Backend Security Scan #854](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53164362325)
- [Documentation synchronization — ADMIN CI #176](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53162215009)
- [RAVEN23 Android APK #693 — analyzer failure](https://github.com/m5ham3ds/RAVEN23/actions/runs/53158987855)
- [RAVEN23 Laravel HTTP Integration #289](https://github.com/m5ham3ds/RAVEN23/actions/runs/53158987697)
- [ADMIN Android CI #188 — Phase36 UI accepted](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53169625725)
- [Backend Docker Validation #1114 — Phase36 API accepted](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182009)
- [Backend Authentication Regression #736](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182016)
- [Backend Pint #858](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182057)
- [Backend Security Scan #860](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182048)
- [RAVEN23 Android APK #694 — Phase80 implementation accepted](https://github.com/m5ham3ds/RAVEN23/actions/runs/53167745907)
- [RAVEN23 Laravel HTTP Integration #290](https://github.com/m5ham3ds/RAVEN23/actions/runs/53167745891)

CI acceptance does not prove deployment, live Render/Neon API verification, release publication or physical-device Google/Push flows. No production data, devices, secrets or infrastructure resources were changed during Phase35.

### Phase38 final source/CI evidence — 2 January 2027

- [ADMIN Android CI #199](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53210254001) — SUCCESS; APK artifact `18428939374` (`RAVEN23-ADMIN-arm64-v8a-apk`, 10,597,237 bytes).
- [Backend Docker Validation #1131](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53209831899) — SUCCESS on `680bac34`.
- [Backend Authentication #753](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53209831922) — SUCCESS.
- [Backend Pint #875](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53209831936) — SUCCESS.
- [Backend Security #877](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53209832060) — SUCCESS.
- Render deploy `dep-dcs2iljncjis73cavrlg` is live on Backend SHA `680bac34a567e3b7136067e34ffbc90bd1a15c1c`.
- Backend release bundle artifact: `18429727410`; synthetic backup/restore evidence artifact: `18430190310`.

## Historical read-only repository audit — 25 December 2026

### RAVEN23

- Audited main SHA: `22598e60fd7bb0a4d071627b1d2747fc3c80a073` (25 Dec 2026).
- Flutter, Dart `>=3.9.0 <4.0.0`.
- Design primitives: `lib/design/app_palette.dart`, `lib/design/app_tokens.dart`.
- Brand accent `#FF0000`, dark surfaces, Figtree typography.
- Dependencies include Dio 5.9, flutter_secure_storage 9.2, Provider 6.1, Phosphor Flutter 2.1.
- Main Android ID `com.m5ham3ds.raven23`; ADMIN uses separate ID `com.m5ham3ds.raven23admin`.
- Playback, download, Firebase, and media-specific native components are deliberately not copied.

### RAVEN23-BACKEND

- Audited main SHA: `0fa7964c6a6eb62322b69807431fa7df571694de` (25 Dec 2026).
- Laravel API v1, Sanctum, ordinary `App\Models\User`.
- Current routes have normal register/login/Google/guest auth and `auth:sanctum` user routes; no separate admin route group.
- No AdminIdentity model/provider/guard, administrator invitation flow, MFA-enforced admin session, or owner bootstrap command found.
- Ordinary user token issuance is part of the current app auth flow. Those bearer tokens must never authorize ADMIN.
- Backend Phase 14 (runtime config/bootstrap) is proposed/entry-blocked.
- Backend Phase 15 (announcements) is proposed/entry-blocked; active announcement API and publication UI/workflow are absent.
- Push provider is disabled/deferred under D-050/D-051. No Filament/admin-panel dependency was found.

## Security and API contract

Namespace: `/api/v1/admin/*`. Laravel is the sole authorization authority.

### Unified canonical identity

The owner-approved design uses the existing `users` row as the single canonical RAVEN23 identity. ADMIN membership is a separate `admin_memberships` record referencing `users.id`; it stores role, server permissions, activation state and encrypted TOTP secret. Email/password checks the existing user password hash, and Google verifies the existing ID token contract then resolves the same user by stable Google subject or safe verified-email linking. This must never create a second user/password identity.

An ordinary Sanctum user token must fail at every admin route, even when its account has an active admin membership. ADMIN uses its own challenge flow, MFA confirmation, token hash store and revocable session middleware.

### Owner and enrollment

- No public admin registration.
- Create the first owner using a one-time, audited server-side CLI/operations bootstrap invoked out-of-band. Never embed a bootstrap secret in Flutter, GitHub Actions, or source control.
- Provide a separate controlled owner recovery procedure; no universal master password.
- Only the owner or a delegated `admins.invite` principal can issue additional administrators' invitations.
- Invitations must be high entropy, single-use, short-lived, bound to intended email and scoped permissions, displayed once, and hashed at rest.

### Authentication/session contract

- `POST /admin/auth/login`: validate admin credentials and return only a short-lived MFA challenge. Do not issue a bearer token at this step.
- `POST /admin/auth/mfa/verify`: verify challenge and TOTP or stronger owner-approved factor; only then issue admin token/session and DTO.
- `GET /admin/auth/me`: revalidate active identity, MFA state, current permissions, expiry, and revocation.
- `POST /admin/auth/logout`: revoke current admin session.
- All routes require separate admin guard and per-request server-side permission checks, rate limits, short TTL, rotation/revocation and redacted audit.
- On local logout, clear secure storage even if network logout fails.

### Permission catalogue

- `dashboard.read`
- `users.read`, `users.suspend`, `users.restore`, `users.sessions.revoke`
- `notifications.read`, `notifications.publish`
- `releases.read`, `releases.publish`, `releases.block`, `releases.restore`
- `config.read`, `config.write`, `system.maintenance`
- `admins.read`, `admins.invite`, `admins.update_permissions`, `admins.revoke`
- `audit.read`

Owner status and permissions are server-defined. The client only hides UI for usability and cannot grant backend rights.

### Proposed admin data endpoints

Reads: `GET /admin/overview`, `/admin/users`, `/admin/users/{id}`, `/admin/users/{id}/sessions`, `/admin/notifications`, `/admin/releases`, `/admin/runtime-config`, `/admin/administrators`, `/admin/audit-logs`.

Writes: `PATCH /admin/users/{id}/status`; `DELETE /admin/users/{id}/sessions/{sessionId}`; `POST /admin/notifications`; `POST /admin/releases`; `POST /admin/releases/{id}/block` and `restore`; `PUT /admin/runtime-config`; `POST /admin/administrators/invitations`; `PATCH /admin/administrators/{id}/permissions`; `DELETE /admin/administrators/{id}`.

### Update and remote block safety

An old application build can be denied online API access by a server-enforced minimum-version/build policy. A UI banner alone is insufficient. A server cannot remotely uninstall or literally destroy an already-installed offline APK; do not claim remote destruction. A block must be scoped, audited, reversible, and protect user data.

### Required negative security tests

- Normal RAVEN23 user token rejected on all admin endpoints.
- No public admin registration endpoint.
- MFA cannot be bypassed to issue a session.
- Expired/replayed invitation rejected.
- Revoked admin and revoked token rejected immediately.
- Missing permission rejected on direct API request (not just hidden UI).
- Owner-only operations reject non-owner admins.
- Audit records redact credentials, OTPs, tokens, and invitation secrets.

## Phase status — historical entries reconciled on 1 January 2027

The detailed current state and CI evidence are recorded in **Current repository snapshot — 1 January 2027** above. The original 25 December audit and chronological CI failure records below remain as historical evidence; earlier statements that later phases were pending or that backend endpoints did not exist are superseded by the current snapshot and phase reports.

- Phase 19 — unified identity and separate ADMIN authentication: implemented; current backend authentication regression CI passes. Production bootstrap and real-device OAuth verification are tracked separately.
- Phase 20 — ADMIN Google sign-in repair: client/backend flow implemented; Android OAuth registration must match the installed APK package and signing certificate. Physical-device sign-in remains a separate check.
- Phase 21 — MFA and protected admin operations: implemented and covered by backend tests.
- Phase 22 — navigation and operational UX: superseded by Phase 23 and Phase 34 for the latest navigation contract.
- Phase 23 — user lifecycle, in-app announcements, runtime maintenance and release draft operations: implemented; protected backend contracts exist. Its release-catalogue caveat is superseded by Phase 28/30 and current ReleasePolicy/bootstrap integration.
- Phase 25 — client API operation-contract tests: implemented.
- Phase 26 — responsive layout: implemented.
- Phase 27 — operational surface widget tests: implemented.
- Phase 28 — release grace period and minimum supported build: implemented and CI accepted.
- Phase 29 — device listing, block and restore: implemented and CI accepted.
- Phase 30 — Android TV release creation: implemented and CI accepted.
- Phase 31 — stable identity awareness: implemented and CI accepted.
- Phase 32 — versioned app configuration publisher: implemented and CI accepted; production publication remains unclaimed.
- Phase 33 — FCM Push campaigns: implemented and CI accepted; production FCM defaults remain disabled until owner configuration and physical-device receipt are verified.
- Phase 34 — direct system-settings navigation and confirmed device deletion: implemented on ADMIN main and accepted by Android CI #175.
- Phase 35 — System Health monitoring: implemented and CI accepted; see `PHASE-35-SYSTEM-HEALTH-MONITORING-2027-01-01.md` and `phases/reports/PHASE-35-SYSTEM-HEALTH-ACCEPTANCE-2027-01-01.md`.
- Phase 36 — Billing & Finance: next phase.

## Security acceptance

- Ordinary RAVEN23 accounts and bearer tokens cannot enter ADMIN.
- Admin membership references the same canonical RAVEN23 user; only the membership and ADMIN session are separate.
- MFA completes before an admin access token/session is issued.
- Owner bootstrap is one-time and server-side; no public registration.
- Only existing verified RAVEN23 accounts can be granted membership by a sufficiently privileged administrator; no public registration or second password exists.
- Server permissions protect every read/write route and are revocable.
- No locally cached role opens an app session offline.


## CI repair record — initial run #51809870546

- Run URL: https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/51809870546
- Checkout, Java, Flutter setup, isolated Android host generation, dependency resolution, and Dart formatting succeeded.
- Flutter analysis then failed on two string-interpolation style infos and the default `test/widget_test.dart` created by `flutter create`. That generated test referenced the template package `raven23admin` and the template class `MyApp`, neither of which belongs to this application.
- Repairs: use normal Dart interpolation in the API URL and bearer header; remove only the exact Flutter-generated template widget test after host generation. Repository-owned security tests remain.
- APK build and package/ABI gates were not reached in this failed run. Re-run required before acceptance.


## CI repair record — second run #51810084312

- Run URL: https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/51810084312
- The generated template test was removed successfully; dependency resolution and formatting passed.
- Analysis found one remaining Dart style info: unnecessary interpolation braces in the authorization header. It is corrected in the following commit.
- In the same correction, replace the temporary text-only mark with the exact RAVEN23 SVG mark sourced from the main app and add the existing Flutter SVG renderer dependency. Main app repository remains read-only.
- Unit, APK, and package/ABI gates were not reached in this run. Another complete CI run is required.


## CI failure diagnosis and ABI remediation — run #51810290142

- Commit under test: `2c703d1653b00a7f70b956ef445c39026ae6d964`.
- Formatting, `flutter analyze --fatal-infos`, all five security contract tests, and `assembleRelease` succeeded. APK was produced at 19.1 MB.
- The sole failing step was `Verify APK package and ABI`: it found shared native libraries in at least one ABI directory other than `arm64-v8a`.
- The generated Flutter 3.35.7 Kotlin Gradle template has no `defaultConfig.ndk.abiFilters` allow-list. Passing `--target-platform android-arm64` limits Flutter engine output but did not sufficiently constrain native libraries contributed by dependency AARs.
- Repair: add an explicit `ndk { abiFilters += listOf("arm64-v8a") }` to the generated Kotlin Gradle `defaultConfig` (Groovy equivalent supported as a guarded fallback); fail the bootstrap if the expected app Gradle file or known structure is absent.
- CI now confirms the generated Gradle allow-list, prints every packaged `.so` path before verification, explicitly names any unexpected ABI entries, and uploads a short-lived diagnostic artifact if a post-build gate fails.
- The check is not relaxed: only `lib/arm64-v8a/*.so` is accepted.
- Main app and backend repositories remain unchanged; this is an ADMIN-only build configuration repair.
- The next CI run must pass analysis, tests, APK build, package identity and ARM64-only ABI verification before an APK is accepted.


## ABI patcher verification hardening

- The initial ABI-fix commit exposed an escaping error in the patcher source before CI acceptance: the generated Python pattern/newline literals were over-escaped.
- Corrected the patcher to use literal regex/newline escapes and made its root directory injectable for deterministic tests.
- Added six Python unit tests: Kotlin DSL insertion, Groovy insertion, idempotence, rejection of unexpected existing filters, refusal of unknown Gradle layouts, and duplicate/missing Gradle file detection.
- CI now runs these tests before Flutter dependency resolution and Android build.
- No APK is accepted until all shared-library paths are enumerated and every native library is under `lib/arm64-v8a/`.



## CI diagnosis and corrected ABI filtering — run #51812047318

- Run URL: https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/51812047318
- The Gradle/Flutter build succeeded and produced a 19.1 MB release APK. Formatting, Flutter analysis, all five Flutter security contract tests, and all six Python patcher tests passed.
- The package/ABI gate correctly rejected two extra native entries: `lib/armeabi-v7a/libdartjni.so` and `lib/x86_64/libdartjni.so`. The ARM64 app/engine entries were present. The extra libraries came from Flutter's default ABI filter configuration, not from a defect in the app package ID or Flutter compilation.
- Root cause: the previous patcher appended `arm64-v8a` to filters without clearing Flutter 3.35's automatically configured ABI set. As a result, the non-ARM64 dependency native libraries remained eligible for packaging.
- Verified against Flutter's official migration guidance (page last updated 22 Dec 2026): for one APK with a custom architecture allow-list, clear the automatic filters then add the required ABI inside `defaultConfig.ndk`. The Flutter Gradle plugin's defaults and the effect of the target-platform flag are documented there.
- Repair: Kotlin DSL now uses `abiFilters.clear()` followed by `abiFilters.addAll(listOf("arm64-v8a"))`; Groovy fallback uses the equivalent `clear()` and `addAll(['arm64-v8a'])`. The patcher upgrades only the exact legacy rule it previously wrote and fails closed for unknown/custom filters.
- Added tests for Kotlin/Groovy insertion, idempotence, migration from the old rule in both DSLs, unexpected filters, unknown Gradle structures, and ambiguous/missing Gradle files. Local result: 8/8 passed.
- CI's Gradle verification now checks both the clear operation and the exact one-ABI allow-list. The APK gate remains strict and continues to inspect every packaged `.so`; no non-ARM64 entries are exempted.
- Phase 01 remains open until a complete CI run verifies the generated APK's package ID and confirms all native libraries are under `lib/arm64-v8a/`.
- Scope: ADMIN repository only. `RAVEN23` and `RAVEN23-BACKEND` remain unchanged.


## CI failure diagnosis and manual ABI selection — run #51817964660

- Run URL: https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/51817964660
- The run failed only at `Verify APK package and ABI`. The release APK built and the app package identity was accepted, but it still contained `lib/armeabi-v7a/libdartjni.so` and `lib/x86_64/libdartjni.so` alongside ARM64 entries.
- Root cause verified against Flutter upstream commit `c8da073fe8afd05ee8883ad394827c2a956c902b` (16 Dec 2026): Flutter 3.35's Gradle plugin applies all three supported ABI filters for dependency JNI libraries even when `--target-platform` builds Flutter engine libraries for only a subset. The upstream change corrects this by deriving default ABI filters from the target-platform argument. The pinned CI Flutter 3.35.7 predates that fix.
- CI workaround: pass `-Pdisable-abi-filtering=true` to prevent Flutter 3.35.7 from injecting its all-three-ABI defaults, while preserving the explicit single-ABI Gradle filter generated for the selected build. The APK contents are still independently inspected; no non-selected ABI is permitted.
- Replaced the ARM64-only tool with `tool/configure_android_abi.py`, which supports exactly `arm64-v8a`, `armeabi-v7a`, and `x86_64`. It replaces only configuration previously generated by this tool or the previous ADMIN patcher; unknown custom Gradle filters fail closed.
- The Android bootstrap accepts an ABI argument and defaults to `arm64-v8a`.
- Automatic `push` builds on `main` always use `arm64-v8a`. Manual `workflow_dispatch` exposes a required choice named **Android architecture**, with `arm64-v8a`, `armeabi-v7a`, and `x86_64`. Flutter targets are mapped to `android-arm64`, `android-arm`, and `android-x64`, respectively.
- The verifier rejects every `.so` outside the selected ABI directory and requires both `libapp.so` and `libflutter.so` inside it. Successful artifacts are named `RAVEN23-ADMIN-<abi>-apk` and retained for 14 days.
- Python unit tests now cover all three options, Kotlin/Groovy generation, changing the selected ABI, idempotence, legacy ARM64 rule migration, invalid architecture rejection, unknown Gradle layouts, and duplicate Gradle files. Local result: 10/10 passed.
- Phase 01 remains open until CI verifies the automatic ARM64 APK. Each manual ABI choice must also pass the same APK verification before its artifact is treated as accepted.
- Only `RAVEN23-ADMIN` is changed; the main RAVEN23 app and RAVEN23-BACKEND remain untouched.


## CI test repair — run #51819651670

- Run URL: https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/51819651670
- The automatic push workflow correctly selected `arm64-v8a`; ABI validation, Android bootstrap, and the generated Gradle single-ABI check all passed.
- The focused Python suite stopped the pipeline before dependency resolution/build due to a test-only typo: `other_abis` was referenced instead of the loop variable `other_abi` in the test that checks the other ABI options are absent from the generated Gradle allow-list.
- Corrected the test variable reference. This does not change runtime or Gradle configuration. The three-ABI options, single-selection configuration, Flutter plugin filter-disable property, and strict APK verifier remain unchanged.
- The following automatic `main` push run must pass the Python suite, build the ARM64 APK, and prove the APK contains no libraries outside `lib/arm64-v8a/` before the default build can be accepted.


## Correction to ABI packaging diagnosis — run #51819913506, retry attempt

- Run URL: https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/51819913506
- The first attempt stopped during Gradle dependency resolution because Maven Central returned HTTP 429 for Kotlin artifacts. A retry of the same job passed dependency resolution, Dart analysis, and all unit tests.
- The retry built the ARM64 APK successfully but the strict APK gate still found `lib/armeabi-v7a/libdartjni.so` and `lib/x86_64/libdartjni.so`. No successful APK was uploaded.
- Root cause refined using the exact pinned Flutter 3.35.7 source (`packages/flutter_tools/gradle/src/main/kotlin/FlutterPlugin.kt`, `configureAbiWithoutSplits`): that release populates `buildTypes[*].ndk.abiFilters`, not only `defaultConfig.ndk.abiFilters`. The prior ADMIN generator placed the selected allow-list in `defaultConfig`, so it did not override the build-type filters.
- The `-Pdisable-abi-filtering=true` property correctly disables Flutter's injected build-type defaults, but it must be paired with an explicit selected filter in `buildTypes.release.ndk.abiFilters`. Merely adding the filter under `defaultConfig` does not constrain this pinned Flutter release as required.
- Corrective change: the ABI generator now migrates its previous ADMIN-managed filters out of `defaultConfig` and writes the exact singleton filter into `buildTypes.release`. It rejects custom/unknown filters in either location, supports the three configured ABIs in Kotlin and Groovy DSLs, and adds a read-only `--verify` mode that CI runs before dependency/build steps.
- CI keeps `-Pdisable-abi-filtering=true`; the APK verifier remains unchanged and rejects every `.so` outside the selected ABI, while requiring `libapp.so` and `libflutter.so` under that ABI.
- New tests cover Kotlin/Groovy release-block generation, all three choices, switching, idempotence, migration from the previous defaultConfig filter pair and legacy filter, unknown custom filters, invalid ABI, absent release filter, and Gradle layout/file ambiguity.
- This correction affects only `RAVEN23-ADMIN`. The main app and backend remain unchanged. Phase 01 acceptance remains blocked until the next automatic ARM64 run produces an APK that passes the strict final ABI verifier.


## Phase19 — Unified RAVEN23 identity and ADMIN authentication — 25 December 2026

The owner explicitly approved the cross-repository implementation on 25 December. ADMIN now uses the existing RAVEN23 user email/password or its linked verified Google identity. Access still requires an explicit server-side membership. A TOTP challenge must complete before an independent, revocable admin session is issued; normal Sanctum tokens are rejected.

Backend implementation: `RAVEN23-BACKEND` commit `d1f5ec65ce9f19bb84fd30b2c6067abc2cfccbd1`. ADMIN Flutter source changes add `google_sign_in 7.1.1`, the separate Google ID-token client, Google sign-in UI, and first-login authenticator setup. The ADMIN app ID remains `com.m5ham3ds.raven23admin`.

CI acceptance is complete: Backend SHA `8d3f6faffba124b17dcbe897dbff3b852349c5e4` and ADMIN SHA `1ce5541388af1c0d6fd46583a4eb44143f6a781a` passed their relevant backend and Android workflows; ADMIN's ARM64 APK package/ABI was verified and uploaded. Live access is still gated on separately deploying the backend, applying the migration, bootstrapping the owner from the server CLI, and registering Google Android OAuth for ADMIN's stable signing SHA-1. The primary `RAVEN23` app repository remains unchanged.


### Phase19 UI completion — scoped administrator grants

The ADMIN client now provides a grant form in the Administrators section for an existing verified RAVEN23 email, a selectable server-defined permission set, and an explicit revoke confirmation for non-owner memberships. It sends membership changes to the protected `POST/DELETE /api/v1/admin/administrators` endpoints. No new account/password is created. User must use their existing RAVEN23 identity and set up their own TOTP before the first admin session. This UI addition is part of the latest ADMIN commit; CI acceptance is pending.



## Phase20 — Login connectivity and Google Android OAuth repair — 25 December 2026

The ADMIN CI placeholder API URL `.invalid` was the direct cause of the generic email/password transport error; it is now replaced by the real Render API URL. The backend production migration and owner grant are complete. ADMIN CI run #51844860323 passed on SHA `9753d89dd3225685ea7748477d63aabc6b232178`; APK package/ABI and signing certificate were verified. The stable SHA-1 is `3c9edb8672aaddff3d3dcb653803580fc3ba2d6a`. Create the separate Android OAuth client for `com.m5ham3ds.raven23admin` using this SHA-1. See `PHASE-20-ADMIN-LOGIN-REPAIR-2026-12-25.md`.


## Phase21 — Optional MFA and functional ADMIN surfaces — 26 December 2026

The ADMIN client now accepts either a direct server-issued session (MFA disabled) or an MFA challenge (only when the account has explicitly enabled MFA). On explicit app logout the client also clears the Google Credential Manager sign-in state. New UI controls include user and audit search, overview/notification metrics, runtime diagnostics, and an Android release draft + publish/block/restore workflow. The backend implements the corresponding server-authorized routes. See the ADMIN Phase21 report and backend Phase21 report. Google Android OAuth still needs to be verified against the exact installed signer before device sign-in can be declared successful.


## Phase22 — ADMIN navigation, interaction and management UX — 26 December 2026

Mobile bottom navigation, dedicated Settings, confirmed sign-out, redesigned overview, spaced/tappable detail cards, administrator permission editing and release confirmation/HTTPS validation are implemented in ADMIN. Read the Phase22 report for verified boundaries: backend user lifecycle actions, campaign authoring/deletion and mutable runtime configuration are not currently API-backed; Google Android OAuth still needs the ADMIN package + installed APK signer SHA-1 and real-device verification.


**Phase22 navigation follow-up:** commit `7e7ec6c6c2bd6c67d6b069d99c47008c5e97f2c8` restores the mobile side drawer and replaces the desktop NavigationRail with a full persistent sidebar, while retaining the bottom navigation. See the Phase22 report for details.

## Phase23 — Actionable ADMIN operations and management controls — 26 December 2026

ADMIN now exposes real permission-gated user lifecycle actions, full user details, search/filter/pagination, in-app announcement create/edit/delete, supported runtime maintenance controls, draft release editing, and the existing administrator and release management workflows. Backend routes and feature tests were added for announcement and draft-release updates. Overview, audit history, diagnostics, Push outbox, wallet adjustments and profile identity changes remain read-only or unsupported where no approved mutation contract exists. See `PHASE-23-ADMIN-ACTIONABLE-OPERATIONS-2026-12-26.md` for route mapping, restrictions and acceptance gates.

## Backend Phase24 — exact operation permissions and CI acceptance — 27 December 2026

The Backend permission-denial matrix is accepted on SHA `5c8bf72f77cd4e609a07a0c6fced282adea291dd`. Docker #1026, Security, Authentication Regression and Pint all completed successfully on that exact SHA. Docker included 289 SQLite feature tests / 3,006 assertions, restricted-role PostgreSQL integration, backup/restore and an isolated 200 → 502 → 200 rollback rehearsal. Trusted-main SLSA provenance, SBOM attestations and the immutable signed release manifest were generated and uploaded. No deployment was performed. Run evidence: [Docker](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52042505151), [Security](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52042505089), [Authentication](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52042505156), [Pint](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/52042505080).

## Phase25 — ADMIN client operation contract tests — 27 December 2026

Phase25 is **CI ACCEPTED** on ADMIN SHA `d689cebe0862351487d6273f41d7a26c66c6e4ad`; Android CI #56 succeeded. Six new tests cover user lifecycle, announcements/runtime settings, administrator/release operations, protected reads, exact permission denial before network dispatch, and invalid-input rejection. All 15 Flutter unit tests passed; formatting and fatal-info analysis passed; the ARM64 APK was built and verified as package `com.m5ham3ds.raven23admin`, ARM64-only, with signer SHA-1 `3c9edb8672aaddff3d3dcb653803580fc3ba2d6a`. Artifact `17949438788` (`RAVEN23-ADMIN-arm64-v8a-apk`) was uploaded. The initial run #55 failed only on an unused optional parameter in the test adapter; commit `d689cebe` removed that parameter and rerun #56 passed. See [Phase25 report](PHASE-25-ADMIN-CLIENT-OPERATION-CONTRACT-TESTS-2026-12-27.md) and [Android CI #56](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52043888345).

Physical-device checks and real Google Android sign-in remain separate owner-device acceptance. No Backend production deployment or main RAVEN23 app source change was made.

## Phase26 — Responsive layout and spacing regression coverage — 27 December 2026

**Disposition: CI ACCEPTED.** The spacing repair and responsive QA suite are accepted on ADMIN main SHA `7746938fe72782a164db23d44e2026f94dc8f0e1`. Android CI #65 completed successfully: [run 52175543448](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52175543448).

The UI spacing repair uses a non-zero vertical card margin, larger list-tile and text-field content padding, consistent text/control gaps, larger detail-row and navigation-item spacing, and explicit spacing between user-management actions and permission chips. The changes retain the existing dark RAVEN23 palette, red accent, typography, navigation patterns and business logic.

A reusable `RavenAdminApp(controller: ...)` view was separated from the secure-storage bootstrap to allow widget tests to exercise the real application with an isolated test controller and mock HTTP adapter. New `test/admin_layout_test.dart` coverage checks the theme contract and renders the dashboard at 320, 360, 412, 899, 900 and 1024 logical pixels; it renders Settings at 320, 360, 900 and 1024 pixels and checks the Arabic-to-English locale change. Pumps are bounded and do not wait indefinitely on progress indicators.

The first complete responsive test exposed two real compact-phone overflows at 320 pixels: the AppBar brand title and the Dashboard Scope heading. These were not suppressed in the test. The brand title now uses flexible, one-line ellipsis layout; the dashboard heading uses an expanded, wrapping text region. The repaired test suite passes at all configured widths.

Acceptance evidence on run #65:
- Python Android ABI configuration suite: 21 passed.
- Python ADMIN build/OAuth configuration suite: 4 passed.
- `dart format lib test`: success.
- `flutter analyze --fatal-infos`: no issues.
- Flutter unit/widget suite: 17 passed.
- Release APK: built successfully (20.5 MB).
- Package: `com.m5ham3ds.raven23admin`.
- ABI: `arm64-v8a` only; `libapp.so` and `libflutter.so` verified.
- Signer SHA-1: `3c9edb8672aaddff3d3dcb653803580fc3ba2d6a`.
- Artifact: `RAVEN23-ADMIN-arm64-v8a-apk`, ID `18000909674`, size 10,484,577 bytes, SHA-256 `29916fd52ebd8f2d7fa524122fe355cf89280b9570927a47441ab3c12289a39b`, retained until 10 January 2027.

The initial failed run #64 was useful regression evidence: its only failure was the new layout test detecting the two overflows; format, analysis and prior tests had succeeded. Both layout defects were corrected and the full run #65 passed. No CI gate was relaxed.

See [Phase26 implementation](https://github.com/m5ham3ds/RAVEN23-ADMIN/commit/7746938fe72782a164db23d44e2026f94dc8f0e1), [Android CI #65](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52175543448), and [ARM64 APK artifact](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52175543448/artifacts/18000909674).

Physical-device acceptance remains separate, including actual Google Android sign-in and real-device verification of privileged user, notification, release and runtime workflows. CI widget tests do not establish live production behavior. Only `RAVEN23-ADMIN` was changed; `RAVEN23` and `RAVEN23-BACKEND` were untouched.

## Phase27 — ADMIN operational surface interaction tests — 27 December 2026

**Disposition: CI ACCEPTED.** The new operational-surface widget tests are accepted on ADMIN main SHA `bfd8ad84100db126e386faf9a80b6263fad7239c`. Android CI #70 succeeded: [run 52177604119](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52177604119).

### Coverage added

Added `test/admin_surfaces_test.dart`, which mounts the real `RavenAdminApp` with an isolated in-memory admin session and a deterministic Dio HTTP adapter. The adapter records request method, API path, query parameters and payload, and returns fixture data locally; these tests do not reach Render, Neon, Google, or any production service.

Four end-to-end widget flows are covered:

1. **Users:** search by name/email/username, verify that the search query is sent to `GET admin/users`, open a returned user, fetch `GET admin/users/{id}`, and inspect the account-action surface.
2. **In-app announcements:** complete the title/body form and verify the `POST admin/notifications/announcements` payload and default category.
3. **Release drafts:** enter a version, build number, HTTPS URL and notes, then verify the `POST admin/releases` request and Android/stable metadata.
4. **Runtime settings:** open the navigation drawer, change maintenance mode and the public maintenance message, then verify the `PUT admin/runtime-config` payload.

Every flow runs at a compact 320 logical-pixel phone width. The earlier Phase26 responsive tests remain present and continue to verify dashboard/settings across compact, intermediate and wide widths.

### Failure diagnosis and repairs

- **Run #67** stopped at analysis. The new TextField finder dereferenced nullable `InputDecoration` properties, and an earlier documentation tree had omitted `RavenAdminApp` plus `admin_layout_test.dart`. The source and accepted Phase26 layout test were restored from the known-good Phase26 commit; finders now use null-aware access.
- **Run #68** passed formatting and analysis but exposed two interaction-test problems: the user action section is lower in a scrollable detail sheet, and the release save button can sit behind the bottom navigation while the keyboard is open.
- **Run #69** confirmed that trying to drag a generic Scrollable while the keyboard remained open selected a scroll area outside the visible test viewport. The test was corrected to dismiss the keyboard after text entry, then interact with the page/detail ListView that actually owns the target content. The user test also explicitly verifies the detail endpoint request before checking the action panel.
- **Run #70** passed the full suite. No CI gate was disabled and no test was converted into a superficial static assertion.

### Acceptance evidence — run #70

- Python Android ABI configuration suite: 21 passed.
- Python ADMIN build/OAuth configuration suite: 4 passed.
- Dart formatting: success.
- `flutter analyze --fatal-infos`: no issues.
- Flutter unit/widget suite: **21 passed**.
- Release APK: built successfully (20.5 MB).
- Package: `com.m5ham3ds.raven23admin`.
- ABI: `arm64-v8a` only; APK inventory includes `libapp.so`, `libdartjni.so`, and `libflutter.so` under the selected ABI.
- Signer SHA-1: `3c9edb8672aaddff3d3dcb653803580fc3ba2d6a`.
- Artifact: `RAVEN23-ADMIN-arm64-v8a-apk`, ID `18003336124`, size 10,484,589 bytes, SHA-256 `e3b6824d45160298655b83f2582855cc4eb84937b585825e2a213827965101c9`, expires 10 January 2027.

See [Android CI #70](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52177604119) and [ARM64 APK artifact](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52177604119/artifacts/18003336124).

### Acceptance boundaries

The four widget workflows validate client navigation, form behavior and the exact API contract against a mock adapter. They do not represent a live Render call, a Neon mutation, Push delivery, a deployed maintenance-mode change, a published release or real-device acceptance. Physical-device verification is still required for Google Android sign-in and privileged workflows against the deployed backend. The CI development keystore remains for repeatable test builds only, not production distribution.

Only `RAVEN23-ADMIN` was changed. The main `RAVEN23` app and `RAVEN23-BACKEND` were untouched.

### Backend current-main revalidation — 27 December 2026

After Phase24, the Backend mainline advanced to `a94eefb1ccaf70022717a7954d8fb1e0cf76d372`. Its current tree was revalidated: Docker (32/32) plus trusted signer (17/17), Security (12/12), Authentication (12/12), and Pint (7/7) all succeeded on that same SHA. Docker reported 289 SQLite feature tests / 3,006 assertions, 45 PostgreSQL auth/media tests / 773 assertions (two optional skips), 188 secondary SQLite tests / 2,070 assertions, and S3Mock 2 / 13 assertions. Backup/restore, PostgreSQL migration rehearsal, and isolated rollback passed; the trusted release bundle and attestations were uploaded. The formatting issues found during this follow-up were corrected; no authorization behavior was changed and no production deployment was performed. See the [Phase25 report](PHASE-25-ADMIN-CLIENT-OPERATION-CONTRACT-TESTS-2026-12-27.md) for the exact CI runs and artifact links.


- Phase 29 — global device list, block and restore UI: source repaired from the last green CI baseline and wired to Backend Phase 21; CI acceptance pending.


## Phase30 — Android TV release publishing support — 28 December 2026

The release-creation form now supports both Android and Android TV. Android remains the default, while the selected platform is sent to the Laravel release API and is reset to Android after a successful draft. The API controller rejects unsupported platform values before sending a request. Unit and widget tests cover both platform payloads and the Android TV creation interaction. CI acceptance pending.


- Phase 31 — ADMIN awareness of stable Android device identity: the device list and block confirmation now distinguish stable fingerprint coverage from legacy installation-UUID-only coverage; CI acceptance pending.


## Phase32 — versioned app configuration publishing — 29 December 2026

The ADMIN client now has a dedicated app-configuration editor for validated drafts, publication and immutable historical restore. The new `config.publish` permission is separately delegatable and does not imply maintenance `config.write`. The source includes API contract tests for permission separation and all four write operations. CI acceptance is pending. See [Phase32](PHASE-32-VERSIONED-APP-CONFIG-PUBLISHER-2026-12-29.md).


## Phase33 — ADMIN FCM push campaigns — 30 December 2026

The ADMIN Notifications page now distinguishes in-app announcements from device Push. A dedicated `notifications.push` permission controls a new FCM composer for all registered devices or one existing account selected by email. The composer reports queue counts, explicitly distinguishes queueing from confirmed delivery, and shows backend readiness/configuration state. API and widget tests cover permission denial and the targeted campaign request. FCM is not enabled in production; Firebase credentials must remain in the backend secret environment. See [Phase33](PHASE-33-ADMIN-FCM-PUSH-CAMPAIGNS-2026-12-30.md).
