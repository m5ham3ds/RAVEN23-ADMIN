# Phase37 initial audit — Support & Playback Diagnostics — 1 January 2027

**Status:** ACCEPTED — this file records the historical audit; the dedicated aggregate page and its CI acceptance are documented below.

## Repositories inspected

- `m5ham3ds/RAVEN23-ADMIN`: current `main` and `lib/admin_app.dart`, navigation, protected destinations and phase records.
- `m5ham3ds/RAVEN23-BACKEND`: current `main`, routes, models, migrations, existing operations health/queue telemetry and finance/admin controllers.
- `m5ham3ds/RAVEN23`: current `main`, AnalyticsService, AutomaticStreamReport, StreamFeedbackService, StreamFeedbackSession, SettingsProvider and existing stream-feedback documentation/tests.

## Findings

- The player sends sampled reports and exit-survey events to Mixpanel via AnalyticsService; StreamFeedbackService explicitly says it has no Firestore documents or additional Backend.
- The 20% automatic report is sent only on exit/disposal and only after at least five minutes of actual watched content. Failed starts and shorter sessions are excluded, including sessions that recorded errors but did not reach the watch threshold.
- The 10% exit survey applies to eligible sessions only and uses a three-day installation cooldown; eligibility is at least 60 seconds watched or an observed playback/setup error.
- Existing context can contain TMDB IDs, season/episode numbers and channel IDs. AnalyticsService also identifies authenticated users in Mixpanel. Existing raw event streams are therefore not suitable for an Admin event browser.
- SettingsProvider has no separate opt-in setting for sending playback diagnostics to the RAVEN23 Backend. Mixpanel currently initializes with `optOutTrackingDefault: false`; this phase must not silently reuse that choice for a new first-party data destination.
- Backend currently has no first-party player-diagnostics model, ingest route or aggregate ADMIN read API.
- ADMIN currently has no diagnostic screen, no support-ticket model/API and no true ticket queue.

## Decision

Start with a separate explicit opt-in, default OFF, and a strict first-party allow-list. Backend should accept only bounded, typed diagnostic metrics and return aggregate data to an Admin page under a separate permission. Retention and cohort suppression are mandatory. Raw event-level rows, content identifiers, URLs, session identifiers, account/device identity, credentials and free-form text are excluded.

## Next execution slice

Implement and test the privacy contract first:
1. client consent preference and consent UI;
2. typed, redacted payload builder with negative tests;
3. authenticated, rate-limited, idempotent Backend ingestion and retention;
4. aggregate-only ADMIN API and permission;
5. responsive Support & Playback Diagnostics page.

No Phase37 source code, migration, production deployment or telemetry destination change was made during this audit.

See the companion specifications in each repository's `phases/` folder.

## ADMIN implementation follow-up

The dedicated Support & Playback Diagnostics destination now calls only the Backend aggregate endpoint and is gated by `support.playback.read`. The permission has been added to the ADMIN grant list. The page supports the 7-day and 30-day windows, displays only server-returned aggregate metrics, hides all aggregate values for suppressed cohorts, and provides explicit loading/empty/error/refresh states. Widget tests cover authorized, suppressed and permission-denied cases.

This does not introduce support tickets, raw event browsing, account/device lookup or content-level diagnostics. CI and cross-repository acceptance remain open until the latest commits pass their required gates.


## Final implementation and CI acceptance — 1 January 2027

Accepted ADMIN source SHA: \`229e01ebd3a6f8404b35f768c5ab8a6c3bab348d\`.

- ADMIN Android CI run #194 passed 29/29 steps.
- ARM64 APK artifact \`18425820180\` (\`RAVEN23-ADMIN-arm64-v8a-apk\`, 10,596,277-byte archive).
- Flutter Analyze, unit/widget tests, selected ABI build, package/ABI audit, persistent CI signing-key match and artifact upload passed.
- The Support & Playback Diagnostics view is guarded by \`support.playback.read\`, requests only the aggregate API, supports 7/30 day filters, and hides all metric/group data when the Backend suppresses the cohort.
- No raw event browser, account/device lookup, titles, channels, URLs, tokens, stack traces or ticket queue was added.
- RAVEN23 and RAVEN23-BACKEND companion CI gates are accepted. Production migration/scheduler/hash-key deployment verification remains separate and pending.
