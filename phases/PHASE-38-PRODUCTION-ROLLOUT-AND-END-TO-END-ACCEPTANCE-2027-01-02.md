# Phase38 — Production Rollout & End-to-End Acceptance

- **Status:** ENGINEERING / DEPLOYMENT ACCEPTANCE — exact-head CI is being revalidated; scheduled-log and physical-device field checks remain open but do not block subsequent engineering work.
- **Opened:** 2 January 2027.
- **Repositories:** `m5ham3ds/RAVEN23-ADMIN`, `m5ham3ds/RAVEN23-BACKEND`, and `m5ham3ds/RAVEN23`.
- **Previous phase:** Phase37 — Support & Playback Diagnostics (source/CI accepted).

## Objective

Close the gap between source/CI acceptance and production operation of Phase37. Verify the live Backend deployment, database migrations, pseudonymous-hash configuration, scheduled retention, explicit client consent, real report ingestion, revocation and the permission-gated ADMIN aggregate page.

## Verified starting baseline

- ADMIN audited source head: `c998c9b0efcd7bcdd0062d21c1a57c8b435976d7`; Android CI #198 passed.
- RAVEN23 audited source head: `92a9e1ec30c82c75339274f0dd70c4ba710f14ed`; Android #708 and Laravel Integration #304 passed.
- Phase37 accepted implementation SHAs and CI evidence are recorded in the companion Phase37 reports: ADMIN `229e01ebd3a6f8404b35f768c5ab8a6c3bab348d` / CI #194, Backend `cd2c09b5f6dd7fe2d7ef4fe4123456045ecea253` / Docker #1124/Auth #746/Pint #868/Security #870, and RAVEN23 `245fb48eecbe1324116713c256f70a77360a520b` / Android #700 and Integration #296.
- Neon production records both `2027_01_01_000037_create_playback_diagnostics_tables` and `2027_01_01_000038_add_occurred_at_to_playback_diagnostic_events` in the `migrations` table (batch 16). Both diagnostic tables and their indexes exist.
- Production counts at audit time were zero consent rows and zero diagnostic events. This is expected while consent remains OFF; it is not a reason to fabricate events or enable reporting globally.
- Render's Backend service is linked to GitHub `main` with auto-deploy enabled. `APP_KEY` exists in the service environment; `PLAYBACK_DIAGNOSTICS_HASH_KEY` is not separately defined, so the current config fallback to `APP_KEY` is used. Secret values were not read.
- Render deploy `dep-dcs2iljncjis73cavrlg` for Backend SHA `680bac34a567e3b7136067e34ffbc90bd1a15c1c` reached **live**. Render reported the build and deploy succeeded, then startup logs reported `Nothing to migrate` and `Release migrations completed successfully`.
- The signed internal scheduler route returned HTTP 200 and its controller logged that scheduler execution completed. That alone does not prove the specific diagnostics-prune command ran.

## Execution slices

### 38.1 — Production deployment and schema

- Confirm the Render production service tracks the exact Backend `main` commit and ends in `live`.
- Confirm migrations 000037/000038 and the `occurred_at` column exist on Neon production.
- Confirm the release migration hook succeeds and the web process does not receive the privileged migration URL.
- Confirm the diagnostics hash key resolves to a stable non-empty value without printing or logging the value.

### 38.2 — Scheduled retention observability

- Keep the daily `playback-diagnostics:prune` schedule at 04:20 UTC.
- Log only safe execution metadata: number of deleted event rows and configured retention days. Never log event IDs, user hashes, user IDs, event payloads or content details.
- Add and pass a focused regression test for the safe completion log.
- After deployment, verify a scheduled invocation emits the dedicated retention-completed record in Render logs. A generic scheduler HTTP 200 is not sufficient.

### 38.3 — Real client consent and ingestion

- Install a CI-verified APK on a real Android device (Android TV may be checked separately).
- Confirm diagnostics sharing is visibly OFF by default and remains independent from Mixpanel and account cloud sync.
- Explicitly opt in on the test installation and verify the authenticated non-guest consent endpoint accepts it.
- Generate a real, non-sensitive playback diagnostic through an eligible player path; verify only allow-listed fields are persisted and the response is safe.
- Revoke consent and verify later events are rejected. Do not enable reporting for other users.

### 38.4 — ADMIN aggregate acceptance

- Sign in through the separate MFA-protected ADMIN session.
- Verify `support.playback.read` controls both navigation and direct API access.
- Verify the 7/30-day overview displays only Backend aggregates.
- Verify low-volume cohorts expose no counts or group dimensions. Use a non-production test environment or real, explicitly consenting accounts; never seed production telemetry.
- Confirm there is no raw event, account/device lookup, title, channel, URL, credential, stack-trace or free-text surface.

## Safety boundaries

- User consent stays OFF by default. Never enable it remotely or infer consent from login, Mixpanel or analytics preferences.
- Do not alter production consent records, create synthetic diagnostic events or insert dummy users/events.
- Do not modify production schema manually; use committed migrations and the verified release migration path only.
- Do not read or echo secret values. The current `APP_KEY` fallback remains acceptable unless a separately approved key rotation is planned.
- Reporting remains best-effort and must not block playback, downloads, navigation or authentication.
- No support-ticket workflow is introduced in this phase.

## Engineering gates and post-deploy field follow-up

### Blocking gates for source development

- [x] Phase37 source contracts passed the dedicated Backend, ADMIN and RAVEN23 CI suites.
- [x] Neon production records migrations 000037/000038 and contains the diagnostics tables and indexes.
- [x] The previous Phase38 Backend revision deployed successfully to Render; startup migration logs confirmed no pending migration.
- [x] The prune command writes a privacy-safe completion log containing only deleted row count and retention days, and its command-level regression test verifies that log.
- [x] ADMIN Android CI #200 passed on ADMIN main `608af2d407946a377d0450ea30a620c7b403e5dc`.
- [x] RAVEN23 Laravel HTTP Integration #306 passed on app main `c57b53e4be9db82f6eba8285dbc0091ef8d04777`.
- [x] Backend Authentication #754 and Pint #876 passed on Backend main `ea7e3b63ab3a2458d171cf67c649cb5a9924874e`.
- [ ] Backend Docker #1132 and Security #878 complete successfully on that exact Backend SHA.
- [ ] RAVEN23 Android #710 completes successfully on exact app SHA `c57b53e4be9db82f6eba8285dbc0091ef8d04777`.
- [ ] The new frozen-clock scheduler regression test passes in the complete Backend Docker suite.

### Post-deploy field observations (not blockers for subsequent source development)

- [ ] After the next natural 04:20 UTC cycle, confirm the dedicated completion log appears in Render. This verifies the live scheduler delivery path; CI no longer depends on waiting for that calendar event.
- [ ] On a physical Android device, explicitly opt in, submit one real allow-listed playback diagnostic, revoke consent, and verify that later ingestion is rejected. Do not enable consent remotely or create synthetic production telemetry.
- [ ] Verify the deployed ADMIN screen reads only privacy-safe aggregates and hides every metric/group below the ten-consenting-account threshold. Automated API and widget tests cover the contract; live ADMIN sign-in remains an owner-device check.

The production schedule remains daily at 04:20 UTC. Backend main now pins the schedule to UTC and tests its due state with a frozen clock at 04:20 UTC. The existing command test independently covers deletion and safe logging. This combination eliminates the daily-clock wait from CI and phase progression without adding a second Cron service or changing production data.

Subsequent engineering may proceed after exact-head CI and deployment gates pass. The natural scheduled log and real-device checks remain release follow-up and must not hold unrelated development for hours.

## Current disposition

Phase38 is **ENGINEERING / DEPLOYMENT ACCEPTANCE IN PROGRESS** while the exact-head Backend Docker/Security and RAVEN23 Android workflows finish. The deterministic clock test has removed the daily schedule delay from the engineering gate. The Render deployment of Backend SHA `ea7e3b63ab3a2458d171cf67c649cb5a9924874e` is live and its release migration hook completed successfully. Phase39 is open at the specification level. Phase38 must not be labelled fully field-accepted until the natural scheduled log and owner-device consent/revocation check are observed.
