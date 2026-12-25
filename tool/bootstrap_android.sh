#!/usr/bin/env bash
set -euo pipefail

requested_abi="${1:-arm64-v8a}"
case "$requested_abi" in
  arm64-v8a|armeabi-v7a|x86_64) ;;
  *)
    echo "Unsupported ABI: $requested_abi" >&2
    echo "Choose arm64-v8a, armeabi-v7a, or x86_64." >&2
    exit 1
    ;;
esac

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter is required. Install Flutter 3.35.7 or a compatible stable release." >&2
  exit 1
fi

if [[ ! -d android ]]; then
  flutter create --platforms=android --org com.m5ham3ds --project-name raven23admin .
fi

# Flutter's template test targets the generated package name and assumes MyApp.
# Remove only that exact generated scaffold test; keep repository-owned tests.
if [[ -f test/widget_test.dart ]] \
  && grep -q "package:raven23admin/main.dart" test/widget_test.dart \
  && grep -q "MyApp()" test/widget_test.dart; then
  rm test/widget_test.dart
fi

python3 tool/configure_android_abi.py --abi "$requested_abi"
echo "Android host configured. applicationId: com.m5ham3ds.raven23admin; ABI: $requested_abi only."
