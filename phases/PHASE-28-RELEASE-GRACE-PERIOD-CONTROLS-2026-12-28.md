# Phase 28 — Release grace-period controls in ADMIN

**Date:** 28 December 2026  
**Repository:** `m5ham3ds/RAVEN23-ADMIN` — `main`  
**Backend contract:** `RAVEN23-BACKEND` Phase 20.

## Implemented

- New draft creation accepts an optional minimum supported build.
- Administrators can set a grace period between 0 and 2160 hours; blank values default to 168 hours (7 days).
- Draft editing loads and persists the configured minimum build and grace period.
- The immediate mandatory-update checkbox remains an emergency override, separate from the delayed grace deadline.
- Client-side validation rejects an invalid minimum build or grace value before sending a request; Backend repeats the validation.
- The Flutter widget/API contract tests verify the default and request payload.

## Acceptance boundary

These UI tests use the deterministic in-memory API adapter. They do not prove a live ADMIN request, production migration, deployed bootstrap response, or phone acceptance. CI is required before accepting this phase.
