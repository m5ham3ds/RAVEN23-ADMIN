# Phase32 — Versioned application configuration publisher

**Date:** 29 December 2026  
**Repository:** `m5ham3ds/RAVEN23-ADMIN`  
**Branch:** `main`

## Scope

Add an ADMIN surface for the Backend's approved versioned public app-configuration API.

## Implemented client behavior

- Adds a separate **App configuration** destination while keeping the existing **Runtime settings** maintenance editor unchanged.
- Reads the active snapshot, saved drafts and published revision history through the ADMIN session.
- Allows a principal with `config.publish` to create a draft, edit a selected draft, publish a saved draft after confirmation, and restore a published historical revision after confirmation.
- Uses a JSON editor that starts with the active configuration or a safe default document. Server-side validation remains authoritative and rejects unknown or private fields.
- Shows saved draft selection and published history; restoration is performed as a new revision, matching the Backend's immutable history contract.
- Read-only `config.read` principals see the active snapshot and published history but cannot edit, create drafts, publish or restore.
- Publishing permission is distinct from `config.write`, which remains limited to maintenance settings.

## Security

- The client checks `config.publish` before invoking mutation methods.
- The server independently checks that permission on all create/update/publish/restore routes.
- ADMIN requests use the dedicated admin API session; the ordinary RAVEN23 user token is not substituted.
- UI text explicitly warns operators not to enter API secrets, the Backend URL or private provider credentials.

## Tests

New `test/admin_app_config_test.dart` verifies:
1. `config.write` cannot create/publish config revisions but can still edit maintenance settings.
2. `config.publish` sends the exact draft, update, publish and restore routes and payloads.
3. `config.read` can read config but cannot write it.
4. `config.publish` can be delegated through the administrator permission editor.

## CI acceptance — 1 January 2027

The cumulative ADMIN main `090f6052f37ebcd113aa976dea5808eaf6730404` passed Android CI #175, including formatting, analysis, all Flutter tests, ARM64 release APK, package/ABI/signature verification and artifact upload. The current Backend main `693efbc9097d52ed544d5a6f8a9990d81c5851e5` passed Docker Validation #1104 and Security Scan #850. These cumulative runs include the current app-configuration source and contract tests.

- [ADMIN Android CI #175](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52847179475)
- [Backend Docker Validation #1104](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633195)
- [Backend Security Scan #850](https://github.com/m5ham3ds/RAVEN23-BACKEND/actions/runs/53075633184)

Production configuration was not published as part of this acceptance. A deployed-backend check and physical-device configuration refresh remain separate acceptance items.

No production configuration was published and no live Render/Neon resource was changed.
