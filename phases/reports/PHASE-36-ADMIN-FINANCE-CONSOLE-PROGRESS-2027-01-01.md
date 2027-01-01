# Phase36 progress report — Billing & Finance Admin Console — 1 January 2027

- **Status:** PARTIAL / IN_PROGRESS — ADMIN UI accepted; Backend Docker validation pending.
- **Started:** 2027-01-01.
- **Branch:** `main` only.
- **ADMIN SHA:** `a8e7e04975e4e11eb8328f5f4e4ab963114020c4`.
- **Backend SHA:** `1a34742360bb04821ff103e2a3a027a8553867a8`.
- **Base:** ADMIN `cca20000eca19e3f206d7c4befc0d748ef775c89`; Backend `a418fb17f7f1d236706b4e747ec80aee66e652c8`.
- **Dependency:** Phase35 System Health accepted. Commercial operations remain gated by Phase09/D-050/D-051.

## 1. Executive result

A protected read-only Billing & Finance UI and its five Backend GET resources are implemented. The ADMIN app has passed its full Android CI and artifact/signature checks. Backend Auth, Pint and Security workflows have passed on the finance API SHA; Backend Docker #1114 is still performing the final known-good release/traffic rollback rehearsal at report time. Phase36 must remain open until that Docker workflow reports success.

## 2. Implemented

**ADMIN**
- Added the dedicated Billing & Finance destination and a bespoke read-only screen.
- Added Overview, Wallets, Transactions and Plus tabs.
- Reads five APIs concurrently: overview, wallets, transactions, entitlements and subscription-event history.
- Displays wallet balance and spendable amount, frozen/inactive state, ledger entries and Plus entitlement/event state.
- Added `billing.read` to controller permission validation and the set of grantable administrator capabilities.
- The overview groups currency totals separately and states that top-ups/payment settlement/coupons/auto-renewal are unavailable.

**Backend**
- Added `AdminBillingController` with `overview`, `wallets`, `transactions`, `entitlements` and `subscriptionEvents` read methods.
- Added routes under `/api/v1/admin/billing`, each protected by `admin.permission:billing.read`.
- Added `billing.read` to the Backend administrator permission allow-list.
- Added focused feature tests for permission isolation, currency aggregation, wallet/transaction pagination and filtering, entitlement projection/event history and internal-field redaction.
- No schema migration or production data change was required; existing wallet and entitlement/event tables are read directly.

## 3. Deliberately not implemented

Top-ups, payment settlement, payment-provider selection, webhooks, refunds, coupon redemption, auto-renewal and direct balance mutation remain unavailable. This is consistent with Phase09, which says purchases stay disabled until the commercial plan and provider decisions are explicitly approved. No fake financial records or user-facing write controls were added.

## 4. Changed files

**ADMIN**
- `lib/admin_app.dart`
- `test/admin_operations_test.dart`
- `test/admin_surfaces_test.dart`

**Backend**
- `routes/api.php`
- `app/Http/Controllers/Api/AdminAdministratorsController.php`
- `app/Http/Controllers/Api/AdminBillingController.php` (new)
- `tests/Feature/AdminBillingOperationsTest.php` (new)

## 5. CI evidence

| Workflow | SHA | Result |
|---|---|---|
| ADMIN Android CI #188 | `a8e7e049...` | SUCCESS — Flutter format/analyze/unit tests, ARM64 APK, package/ABI/signer checks and artifact upload. |
| Backend Auth #736 | `1a347423...` | SUCCESS |
| Backend Pint #858 | `1a347423...` | SUCCESS |
| Backend Security #860 | `1a347423...` | SUCCESS — Gitleaks, filesystem and production-image scans. |
| Backend Docker #1114 | `1a347423...` | IN_PROGRESS — SQLite/production image, PostgreSQL schema/integration, Neon synthetic migration and backup/restore, non-root readiness and security baseline succeeded; isolated rollback rehearsal is the remaining step. |

Links:
- [ADMIN Android CI #188](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/53169625725)
- [Backend Docker #1114](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182009)
- [Backend Auth #736](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182016)
- [Backend Pint #858](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182057)
- [Backend Security #860](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53169182048)

## 6. Repairs performed

- ADMIN widget-test iterations were corrected to account for lazy list rendering, exact Text widget composition and a horizontally scrollable TabBar. The latest full CI passed.
- Backend Docker initially failed three new finance tests. Two overview 500 responses were traced to the reserved SQL alias `transaction` used unquoted inside raw expressions; both raw SQL references are now quoted. The event-ledger projection also advances revision when a new event is applied, so the expected revision was corrected from 4 to 5. The final SHA was rerun through Docker, Auth, Pint and Security.

## 7. Data safety and operational boundaries

- No production database, Render service, Neon project, wallet balance, payment credential, Push configuration or environment variable was changed.
- All finance routes are GET-only; no balance update, freeze action, refund or ledger deletion was introduced.
- Currency totals are not combined across currencies.
- Ledger idempotency/payload/event hashes are not returned to the ADMIN UI.
- CI/PostgreSQL/backup/rollback rehearsals use disposable synthetic environments. CI acceptance is not live production deployment or provider-delivery proof.

## 8. Acceptance decision

- [x] ADMIN interface and permissions accepted by full Android CI #188.
- [x] Backend authentication regression accepted.
- [x] Backend Pint accepted.
- [x] Backend security scan accepted.
- [ ] Backend Docker, database integrations, rollback rehearsal and release evidence accepted.

**Phase36 remains IN_PROGRESS** until Docker #1114 succeeds on the exact Backend SHA. Then update this report and the Backend phase index to COMPLETE, and proceed to Phase37 Support & Playback Diagnostics.