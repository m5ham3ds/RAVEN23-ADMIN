# Phase38 progress — Production Rollout & End-to-End Acceptance — 2 January 2027

**Status:** IN PROGRESS.  
**Scope:** Live production verification for Phase37 across ADMIN, Backend, RAVEN23, Render and Neon.

## Repository and CI audit

- ADMIN audited head: `c998c9b0efcd7bcdd0062d21c1a57c8b435976d7`; Android CI #198: SUCCESS.
- RAVEN23 audited head: `92a9e1ec30c82c75339274f0dd70c4ba710f14ed`; Android #708 and Laravel Integration #304: SUCCESS.
- Backend pre-Phase38 head: `19218be0468e4d3c5fd3a3e56f68e881cf80d090`; Docker #1129, Authentication #751, Pint #873 and Security #875: SUCCESS.
- Backend Phase38 commits: `78662ca2c045c8276879c914474db24a33e29179` (safe prune log) and final head `680bac34a567e3b7136067e34ffbc90bd1a15c1c` (retention log regression test).
- On the final Backend head, Authentication #753 passed. Docker #1131, Pint #875 and Security #877 were still running at report preparation; they must be checked before Phase38 can pass its source/CI gate.

## Production deployment and database

- Render service `RAVEN23-BACKEND` is linked to GitHub `main` with auto-deploy enabled.
- Render deploy `dep-dcs2iljncjis73cavrlg` for the exact Backend head `680bac34a567e3b7136067e34ffbc90bd1a15c1c` reached **live**.
- Render recorded successful build and deploy events. Startup logs reported `Running the explicitly enabled one-off Laravel release migrations`, `Nothing to migrate`, and `Release migrations completed successfully`.
- The Render service exposes the environment variable name `APP_KEY`. `PLAYBACK_DIAGNOSTICS_HASH_KEY` is not separately listed; the committed config falls back to `APP_KEY`. Secret values were not read, logged or changed.
- Neon production's `migrations` table returned both `2027_01_01_000037_create_playback_diagnostics_tables` and `2027_01_01_000038_add_occurred_at_to_playback_diagnostic_events` at batch 16.
- Neon schema inspection showed `playback_diagnostic_consents`, `playback_diagnostic_events` and their expected indexes.
- Diagnostic table counts were zero consent rows and zero event rows at audit time. This matches default-OFF consent. No production records were inserted or changed.

## Scheduler and retention investigation

- Backend schedules `playback-diagnostics:prune` daily at 04:20 UTC.
- The internal scheduler endpoint is protected by `cloudflare.queue.signature` and `throttle:10,1`; the controller calls Laravel `schedule:run`.
- A Render log showed the signed scheduler request returned HTTP 200 and the controller logged scheduler completion. That proves the scheduler endpoint ran, not that the diagnostics prune command itself executed.
- The original prune command deleted expired records and emitted only Artisan output; it did not have a distinct app log. Therefore the specific scheduled execution was not independently observable in Render.
- Repair committed to Backend `main`: the command now writes `Playback diagnostics retention completed.` with only `deleted_records` and `retention_days`. No user ID, event UUID, HMAC, payload or content metadata is logged.
- The retention feature test now spies on that exact log event and asserts the safe metadata. Authentication #753 passed; Docker #1131, Pint #875 and Security #877 were still running at report preparation.
- After the daily schedule executes on the deployed revision, verify the dedicated log record before marking this gate complete.

## Remaining acceptance gates

1. Complete Docker #1131, Pint #875 and Security #877 on Backend SHA `680bac34a567e3b7136067e34ffbc90bd1a15c1c`.
2. Verify Render continues to report that exact revision as `live` after CI finishes.
3. Inspect Render logs after a scheduled 04:20 UTC invocation and confirm the dedicated retention-completed record appears.
4. On a real test device, explicitly opt in; verify an authenticated report reaches Backend with only allow-listed fields; revoke; and confirm subsequent ingestion is rejected.
5. Verify the ADMIN page reads only privacy-safe aggregates and hides every metric/group for cohorts below ten distinct consenting users.

## Safety and change boundary

- No production environment variable, database value, consent row, event row, notification, account, device or release was changed.
- No consent was enabled and no synthetic telemetry was inserted.
- Backend changes were limited to `app/Console/Commands/PrunePlaybackDiagnostics.php` and `tests/Feature/PlaybackDiagnosticsOperationsTest.php`.
- ADMIN and RAVEN23 runtime source were not changed by this Phase38 progress work.
