# Phase37 — Support & Playback Diagnostics

- **Status:** ACCEPTED — client consent/runtime, Backend ingest/aggregate API and the permission-gated ADMIN aggregate page passed all latest CI gates. Production rollout remains a separate environment gate.
- **Date:** 1 January 2027.
- **Repositories:** RAVEN23-ADMIN, RAVEN23-BACKEND and RAVEN23.
- **Previous accepted phase:** Phase36 Billing & Finance.
- **Implementation status:** Dedicated aggregate-only ADMIN page, grantable permission and regression coverage are implemented on the accepted ADMIN source head below.

## Goal

Build a safe operational view of playback failures and user-reported playback issues. The source of truth must be a first-party Backend ingestion contract with explicit user consent, strict data minimization and bounded retention. The ADMIN must show meaningful aggregates, not copied Mixpanel user-event streams or fabricated support tickets.

## Current-state audit

1. RAVEN23 has an optional exit survey and a separate silent automatic playback report. Both currently write through AnalyticsService to Mixpanel. StreamFeedbackService explicitly documents that it has no Firestore collection or additional Backend.
2. AutomaticStreamReport selects 20% of player routes, but emits only when observed content watch time reaches five minutes. It is sent at player exit/dispose, not at the five-minute mark. Failed starts, short watches and early failures do not create an automatic report. This sample cannot be treated as all sessions or used as the denominator of a true global failure rate.
3. The optional survey selects 10% of eligible exits and uses a three-day per-installation cooldown. Eligibility is at least 60 seconds of observed playback or a playback/setup error. This is voluntary/sampled feedback, not a support-ticket queue or a representative population measure.
4. StreamFeedbackContext currently includes media type/surface, provider, initial provider, source-switch count, quality and connection type, but can also include TMDB ID, season/episode numbers and live channel identifiers. Existing Mixpanel identity is linked to the user after authentication. These raw analytics payloads must not be surfaced in ADMIN or forwarded unfiltered to Backend.
5. SettingsProvider contains no independent explicit consent preference for sharing playback diagnostics with the RAVEN23 Backend. Mixpanel initialization currently uses optOutTrackingDefault=false and automatic events enabled. This audit must not change that existing provider behavior.
6. RAVEN23-BACKEND currently has no playback-diagnostic ingestion model/route/table or admin aggregate endpoint. Existing queue-worker telemetry is a separate operational signal, not player telemetry.
7. RAVEN23-ADMIN currently has no Support/Playback Diagnostics destination and no support-ticket workflow.

## Proposed phase architecture

### Client consent and submission

- Add a separate preference such as `sharePlaybackDiagnostics`, explicitly opt-in, default OFF and revocable at any time. Keep it independent from Mixpanel preferences and never infer consent from an authenticated session or from Mixpanel being enabled.
- When disabled, the client must not submit diagnostic payloads to the RAVEN23 Backend.
- When enabled, send only versioned, typed, allow-listed diagnostic fields. Derive application version/build/platform from existing trusted request headers where available rather than accepting arbitrary client strings.
- Use bounded batching/flush work only while the app is already active; do not add a persistent worker, frequent polling or wake-up schedule solely for diagnostics.
- A report submission is a diagnostic record, not a support ticket. This phase does not promise an agent response.

### Ingest contract — draft, not yet implemented

Proposed user-authenticated route: `POST /api/v1/diagnostics/playback`.

Allow-list candidates:
- schema version and client-generated UUID event ID (idempotency only);
- enumerated event type: playback end/failure, subtitle failure or provider health result;
- enumerated media type/surface/provider key;
- stable sanitized reason category/code and coarse outcome;
- bounded integer startup/watch/buffering durations, error count and source-switch count;
- coarse network class only when consented;
- trusted app version/build/platform from validated headers.

Reject unknown keys, strings outside finite enums, negative or oversized metrics, nested arbitrary objects and oversized batches. Apply per-authenticated-account throttling and idempotent event acceptance. No raw exception text is accepted.

### Explicitly forbidden data

Never ingest or display:
- stream, subtitle, manifest, proxy or scraper URLs;
- HTTP headers, authorization values, API keys, cookies, tokens or session IDs;
- email, username, stable device fingerprint or raw installation identifier;
- title, TMDB ID, season/episode ID, channel ID, search query or any content locator;
- unfiltered Mixpanel distinct ID, raw Mixpanel properties, stack traces or arbitrary exception text;
- free-form feedback text in the first diagnostics slice.

### Storage and privacy

- Preserve the minimum data needed to aggregate service quality. Do not expose event-level or account-level rows to ADMIN.
- If deduplication/distinct-user counts are required, use a keyed server-side pseudonymous value with a documented rotation/retention policy; never expose it in API responses. Otherwise aggregate without retaining a user identifier.
- Draft retention target: delete raw diagnostic records within 30 days, with a tested scheduled purge and bounded query windows.
- Suppress low-volume groups (proposed minimum cohort of 10 distinct consented users) to reduce re-identification risk.
- Separate consent state from legacy Mixpanel tracking. Revocation must prevent future uploads; document treatment of already-received data and deletion requests.

### ADMIN aggregate view

Proposed dedicated permission: `support.playback.read` (must not imply dashboard/user/device/audit permissions).

Proposed ADMIN page: **Support & Playback Diagnostics**:
- aggregate playback-health outcomes and trends;
- provider failure rates within the consenting cohort;
- startup and buffering distributions;
- subtitle failure category counts;
- breakdown by app version/build, Android vs Android TV, media type and surface;
- reporting coverage, consented-user denominator, date range and suppressed cohort notice.

No user directory search, content title, channel identifier, individual event viewer or fake ticket queue is included. A future support-ticket system requires its own product/API phase and explicit user-submitted case workflow.

## Acceptance gates before completion

- [ ] Explicit opt-in defaults OFF, survives restart, is revocable, and is independent of Mixpanel.
- [ ] Client does not upload when consent is OFF, user is logged out, or backend is unavailable; playback/navigation are never blocked by reporting failure.
- [ ] Client allow-list strips all content IDs, URLs, raw exceptions, headers, tokens and user/device identities.
- [ ] Backend feature tests reject missing consent, unauthorized requests, malformed/unknown keys, oversized payloads, replayed event IDs and rate-limit overflow.
- [ ] Integration tests prove app version/build/platform are derived from validated headers and PII/secret fields are never persisted.
- [ ] Retention and low-cohort suppression tests pass.
- [ ] ADMIN endpoint has a separate server-enforced permission and returns aggregates only.
- [ ] ADMIN Flutter tests prove the aggregate page renders true empty states, error states and suppressed groups without fabricated data.
- [ ] Backend Docker/Auth/Pint/Security and ADMIN Android Analyze/Tests/ARM64/package/signature CI all pass on the accepted implementation SHAs.
- [ ] Cross-repository HTTP contract tests prove the client/backend/admin contract end-to-end.

## Current phase decision

Phase37 is opened as an audit/specification phase. No runtime telemetry is being re-routed yet. Do not create Backend tables or ADMIN widgets until the client consent and exact allow-list are implemented and tested together.

## ADMIN aggregate page implementation

- Added a dedicated **Support & Playback Diagnostics** navigation destination keyed to `support.playback.read`. The destination is omitted for administrators without that grant and does not alter the mobile primary bottom-navigation set.
- Added the dedicated permission to the UI grantable-permissions list; the Backend's existing administrator permission catalog and route middleware already recognize/enforce it independently.
- The screen reads only `admin/support/playback/overview` for a selected 7- or 30-day window. It renders the backend's report/account summary, start/playback/buffering/subtitle/decode counts, average startup/buffering times, and provider/failure/version/build/surface/platform aggregates.
- No raw event, account, device, title, TMDB, channel, URL, token, free-text or stack-trace view exists.
- When the Backend marks a period as suppressed, the screen shows only the privacy notice and minimum threshold; summary metrics and grouped values remain hidden.
- Tests cover an authorized aggregate response, a suppressed cohort, and a non-owner administrator lacking the dedicated permission (no navigation destination and no HTTP call).
- Loading, empty, error and refresh states are present and are driven only by server responses.

## ADMIN acceptance gate status

- [x] Dedicated destination guarded by `support.playback.read`.
- [x] Permission available in the ADMIN grant UI.
- [x] Aggregate-only page; no event-level or user-level detail.
- [x] Suppressed cohorts hide all counts and groups.
- [x] Widget tests for authorized, suppressed and denied states added.
- [x] ADMIN Android Analyze, unit/widget tests, ARM64 package/ABI validation, persistent signer verification and APK upload passed on the accepted implementation commit.
- [x] Backend Docker/Neon, Auth, Pint and Security passed on the accepted Backend commit.
- [x] RAVEN23 Android (35/35), focused consent/runtime tests, ABI/offline contract tests, ARM64 APK audit/upload and Laravel HTTP Integration passed on the accepted client commit.
- [x] The v1 DTO, event enums, consent endpoints, allow-list, rate/size/time bounds and aggregate suppression are covered by companion client and Backend tests. ADMIN authorized/suppressed/denied widget tests passed.
- [ ] Production rollout evidence remains separate: apply migration 000038, verify scheduler execution and hash-key configuration before allowing production reporting. CI does not prove physical-device playback or a live Render deployment.


## Final CI acceptance — 1 January 2027

- Accepted ADMIN source SHA: \`229e01ebd3a6f8404b35f768c5ab8a6c3bab348d\`.
- ADMIN Android CI [#194](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53198057713): **29/29 steps passed**. This includes Flutter Analyze, unit/widget tests, release APK build, native library layout report, package/ABI validation, persistent CI keystore signer verification and APK upload.
- Artifact: \`RAVEN23-ADMIN-arm64-v8a-apk\`, ID \`18425820180\`, archive size **10,596,277 bytes**.
- The three new widget tests pass: authorized aggregate rendering, suppressed cohort hides all counts/groups, and no destination/request is available without \`support.playback.read\`.
- The admin navigation change preserves existing destination ordering; playback diagnostics is placed after Audit Log and remains outside the primary mobile bottom-navigation items.
- Companion RAVEN23 client and Backend CI gates also passed; their accepted SHAs and artifact identifiers are recorded in their Phase37 implementation records.


## Verified acceptance gates

- [x] Explicit opt-in defaults OFF, survives restart, is revocable, and is independent of Mixpanel.
- [x] Client does not submit when consent is absent/OFF, the session is guest or logged out, or server authorization is unavailable; reporting is best-effort and never blocks player transitions.
- [x] Client allow-list strips content IDs, URLs, raw exceptions, headers, tokens and user/device identities; negative serialization tests verify forbidden keys and values.
- [x] Backend feature tests cover missing consent, guest/unauthorized requests, malformed/unknown keys, oversized batches, replayed event IDs, clock skew and per-account rate limits.
- [x] Backend derives version/build/platform from validated headers; sensitive identifiers and secrets are not persisted.
- [x] Retention and low-cohort suppression tests pass.
- [x] ADMIN endpoint has a separate server-enforced permission and returns aggregates only.
- [x] ADMIN Flutter widget tests cover authorized data, suppressed cohorts, true empty responses, API error responses and permission denial.
- [x] Backend Docker/Auth/Pint/Security and ADMIN Android Analyze/Tests/ARM64/package/signature CI passed on the accepted implementation SHAs.
- [ ] A single deployed cross-repository end-to-end run from an installed app through the live Backend into ADMIN is not claimed; separate client HTTP-contract, Backend feature/PostgreSQL and ADMIN API/widget suites passed.
- [ ] Production rollout remains separate: apply migration 000038, verify scheduler execution and hash-key configuration before enabling production reporting.

## Operational boundary

The ADMIN API remains aggregate-only and server-enforced. It does not expose event-level rows, account/device lookup or free-text tickets. A production rollout still requires migration 000038 and Backend scheduler/hash-key verification in the target environment. This CI run does not prove a live Render deployment or physical-device playback.
