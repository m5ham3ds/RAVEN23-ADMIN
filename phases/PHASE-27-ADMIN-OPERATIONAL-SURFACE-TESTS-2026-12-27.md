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

## Release-state refresh repair and final CI revalidation — 28 December 2026

**Disposition: CI ACCEPTED.** The release action refresh regression was corrected and revalidated on ADMIN main commit `6785fe445aab668e79fae4ab43e89e1d3b65b6a5`. Android CI #126 passed in full: [run 52217698448](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52217698448).

### Root cause and correction

The release-state refresh path used an expression-bodied `setState(() => _future = refreshFuture)`. That callback returned the `Future` assigned to `_future`, contrary to Flutter's synchronous `setState` callback contract. The resulting assertion interrupted the refresh before the resource page rebuilt; the GET itself was succeeding and returning the updated record.

The callback now uses a block body and returns no value:

```dart
setState(() {
  _future = refreshFuture;
});
```

The `FutureBuilder` remains keyed to the active future so each refresh is bound to the corresponding request result. The temporary API, widget-build, and test-adapter diagnostics were removed after acceptance.

### Regression coverage and CI #126 evidence

The existing release widget workflow now completes the full state sequence against its isolated mock adapter:

1. Publish a draft and verify the refreshed record is `published`.
2. Block the published release and verify the refreshed record is `blocked`.
3. Restore the blocked release and verify the refreshed record returns to `published`.

The test also verifies that the release-list GET count increases after the block mutation. No CI gate was disabled.

- Python Android ABI configuration suite: success.
- Python ADMIN API / Google OAuth configuration suite: success.
- Dart formatting: success.
- `flutter analyze --fatal-infos`: success.
- Flutter unit/widget suite: **24 passed**.
- Release APK build: success.
- Package: `com.m5ham3ds.raven23admin`.
- ABI: `arm64-v8a` only.
- Native libraries: `lib/arm64-v8a/libapp.so`, `libdartjni.so`, and `libflutter.so`.
- APK size: 20,549,127 bytes.
- APK SHA-256: `0639fe1a52baae2f6edc1fb5180724085fd1aa0d5b4527704c3e07b43865bf97`.
- Persistent ADMIN CI signer SHA-1: `3c9edb8672aaddff3d3dcb653803580fc3ba2d6a`; APK signer verification passed.
- Uploaded artifact: `RAVEN23-ADMIN-arm64-v8a-apk`, ID `18019401128`, ZIP size 10,487,374 bytes, ZIP SHA-256 `7f96ed71e65fadf5a3b6039900292119e9eefe1554b9ffb71733ebc58b08684a`.

See [Android CI #126](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52217698448) and the [ARM64 APK artifact](https://github.com/m5ham3ds/RAVEN23-ADMIN/actions/runs/52217698448/artifacts/18019401128).

### Acceptance boundary

This revalidation covers client behavior and request contracts against the isolated in-memory adapter. It does not claim a live Render/Neon mutation or physical-device acceptance. Real-device verification against the deployed admin backend remains a separate acceptance step. The CI development signing key remains for repeatable CI builds, not production distribution.
