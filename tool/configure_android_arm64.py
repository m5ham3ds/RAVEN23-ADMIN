#!/usr/bin/env python3
"""Enforce a single Android native ABI in the generated ADMIN host project."""

from pathlib import Path
import re
import sys


def configure(root: Path) -> int:
    app_dir = root / "android" / "app"
    candidates = [
        path
        for path in (
            app_dir / "build.gradle.kts",
            app_dir / "build.gradle",
        )
        if path.is_file()
    ]
    if len(candidates) != 1:
        print(
            "Expected exactly one generated Android app Gradle file; "
            f"found {len(candidates)}: {candidates}",
            file=sys.stderr,
        )
        return 1

    gradle_file = candidates[0]
    content = gradle_file.read_text(encoding="utf-8")
    is_kotlin = gradle_file.suffix == ".kts"
    expected = (
        'abiFilters += listOf("arm64-v8a")'
        if is_kotlin
        else "abiFilters 'arm64-v8a'"
    )

    if expected in content:
        print(f"ARM64-only ABI filter already configured in {gradle_file}.")
        return 0

    if "abiFilters" in content:
        print(
            f"{gradle_file} contains an unexpected existing ABI filter; "
            "refusing to silently merge or weaken it.",
            file=sys.stderr,
        )
        return 1

    match = re.search(
        r"(?m)^(?P<indent>[ \t]*)defaultConfig[ \t]*\{[ \t]*$",
        content,
    )
    if match is None:
        print(
            f"Could not locate the defaultConfig block in {gradle_file}.",
            file=sys.stderr,
        )
        return 1

    line_end = content.find("\n", match.end())
    if line_end < 0:
        print(f"Unexpected Gradle formatting in {gradle_file}.", file=sys.stderr)
        return 1

    indent = match.group("indent") + "    "
    block = (
        f"{indent}ndk {{\n"
        f"{indent}    {expected}\n"
        f"{indent}}}\n"
    )
    updated = content[: line_end + 1] + block + content[line_end + 1 :]

    if updated.count(expected) != 1:
        print("Failed to insert exactly one ARM64 ABI allow-list.", file=sys.stderr)
        return 1

    gradle_file.write_text(updated, encoding="utf-8")
    print(f"Configured {gradle_file} for arm64-v8a only.")
    return 0


def main() -> int:
    root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd()
    return configure(root)


if __name__ == "__main__":
    raise SystemExit(main())
