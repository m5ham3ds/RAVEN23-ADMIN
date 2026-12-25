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
echo "Android host generated. Expected applicationId: com.m5ham3ds.raven23admin"
