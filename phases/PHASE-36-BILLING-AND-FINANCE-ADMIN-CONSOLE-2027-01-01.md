# Phase36 — Billing & Finance Admin Console

- **Status:** COMPLETE — ADMIN UI and Backend API accepted by all required CI gates.
- **Date:** 1 January 2027.
- **Repositories:** `m5ham3ds/RAVEN23-ADMIN`, `m5ham3ds/RAVEN23-BACKEND`.
- **ADMIN implementation SHA:** `a8e7e04975e4e11eb8328f5f4e4ab963114020c4`.
- **Backend implementation SHA:** `1a34742360bb04821ff103e2a3a027a8553867a8`.
- **Previous accepted phase:** Phase35 System Health.

## Goal

Add an audit-safe, read-only administrative finance center based exclusively on persisted Backend wallet and entitlement data. Keep finance read access separate from dashboard access. Do not invent payment/top-up records or enable commercial operations.

## Delivered interface

The ADMIN app adds **Billing & Finance / المركز المالي** with four tabs:

1. Overview: wallet counts, per-currency balances, transaction counts and per-currency ledger credits/debits.
2. Wallets: owner, currency, balance, spendable balance, status and frozen state.
3. Transactions: persisted wallet ledger entries and references.
4. Plus: current ad-free entitlement records and append-only subscription-event history.

The page requests the overview, wallet list, transaction list, entitlement list and event-history read endpoints. API responses are shown as data returned by the Backend; the interface does not compute a cross-currency grand total.

## Backend contract

All routes are protected by the dedicated `billing.read` permission, independent from `dashboard.read`:

- `GET /api/v1/admin/billing/overview`
- `GET /api/v1/admin/billing/wallets`
- `GET /api/v1/admin/billing/transactions`
- `GET /api/v1/admin/billing/entitlements`
- `GET /api/v1/admin/billing/subscription-events`

Lists are bounded and paginated; wallet/transaction/entitlement/event resources support their applicable filters. Responses use `Cache-Control: no-store`. Financial amounts remain integer cents and totals remain grouped by currency.

## Explicitly unavailable in this phase

The current Phase09 decision leaves commerce closed. There is no top-up/payment provider, signed payment webhook, settlement, coupon redemption, refund workflow, Plus auto-renewal, or balance mutation endpoint in this work. The UI says these functions are unavailable rather than representing empty fake payment queues. Any future adjustment must be a separately authorized, idempotent, append-only financial event and reviewed as a separate phase.

## Security and privacy

- `billing.read` is not implied by `dashboard.read`.
- No direct balance write, freeze/unfreeze, refund or ledger-delete operation is included.
- Ledger `idempotency_key`, payload hashes and event hashes are not returned to the UI.
- The finance API uses owner display data only where necessary for authorized administrative review.
- All endpoints are authenticated ADMIN routes; normal user tokens do not satisfy administrator-session middleware.

## Acceptance gates

- [x] ADMIN Flutter analysis, unit tests, ARM64 APK, package/ABI and signer verification — [CI #188](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53169625725).
- [x] Backend Auth regression — [#736](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182016).
- [x] Backend Pint — [#858](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182057).
- [x] Backend Security scan — [#860](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182048).
- [x] Backend Docker/SQLite/PostgreSQL/runtime/rollback/release-evidence gate — [#1114](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182009) — SUCCESS; SQLite 188/2,070, PostgreSQL 45/773 (two optional skips), finance feature tests, PostgreSQL 18 migration rehearsal, encrypted/full-schema backup restore, non-root readiness, isolated rollback traffic switch and trusted-main signed release evidence all passed.

## Known CI repair history

The first ADMIN widget-test iterations exposed test-only assumptions about lazy list children, multiline text matching and horizontal tab visibility. The assertions and interactions were aligned with the actual rendered widgets; the exact latest ADMIN main commit passed the full Android CI #188.

Backend Docker initially exposed three finance-test defects: raw SQL used the reserved SQLite/PostgreSQL alias `transaction` without quoting, and the entitlement projection test expected revision 4 even though applying the ledger event advances it to 5. The final Backend SHA quotes the alias in raw SQL and asserts the correct post-projection revision. Docker #1114 passed on the corrected final Backend SHA; all four finance feature tests passed.

## Next

Phase36 is accepted. Proceed to Phase37 Support & Playback Diagnostics using the existing playback/source-health telemetry only; do not expose private stream URLs, tokens, search terms or credentials.