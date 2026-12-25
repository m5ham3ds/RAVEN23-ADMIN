#!/usr/bin/env bash
set -euo pipefail

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter is required. Install Flutter 3.35.7 or a compatible stable release." >&2
  exit 1
fi

if [[ -d android ]]; then
  echo "Android host project already exists; leaving it untouched."
  exit 0
fi

flutter create --platforms=android --org com.m5ham3ds --project-name raven23admin .
# Flutter's template test targets the generated package name and assumes MyApp.
# Remove only that exact generated scaffold test; keep all repository-owned tests.
if [[ -f test/widget_test.dart ]] \
  && grep -q "package:raven23admin/main.dart" test/widget_test.dart \
  && grep -q "MyApp()" test/widget_test.dart; then
  rm test/widget_test.dart
fi

echo "Android host generated. Expected applicationId: com.m5ham3ds.raven23admin"
