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
    legacy_filter = (
        'abiFilters += listOf("arm64-v8a")'
        if is_kotlin
        else "abiFilters 'arm64-v8a'"
    )
    expected_lines = (
        [
            "abiFilters.clear()",
            'abiFilters.addAll(listOf("arm64-v8a"))',
        ]
        if is_kotlin
        else [
            "abiFilters.clear()",
            "abiFilters.addAll(['arm64-v8a'])",
        ]
    )

    default_config = re.search(
        r"(?ms)^(?P<indent>[ \t]*)defaultConfig[ \t]*\{(?P<body>.*?)^\1\}",
        content,
    )
    if default_config is None:
        print(
            f"Could not locate the defaultConfig block in {gradle_file}.",
            file=sys.stderr,
        )
        return 1

    body = default_config.group("body")
    if all(line in body for line in expected_lines):
        print(f"ARM64-only ABI filter already configured in {gradle_file}.")
        return 0

    filter_lines = [
        line for line in content.splitlines() if "abiFilters" in line
    ]
    if filter_lines:
        # Upgrade only the exact filter written by the previous ADMIN patcher.
        # Do not overwrite custom developer configuration or widen/narrow it silently.
        if len(filter_lines) != 1 or filter_lines[0].strip() != legacy_filter:
            print(
                f"{gradle_file} contains an unexpected existing ABI filter; "
                "refusing to silently merge or weaken it.",
                file=sys.stderr,
            )
            return 1

        legacy_line = filter_lines[0]
        if legacy_line not in body:
            print(
                "The legacy ABI filter is outside defaultConfig; refusing to modify it.",
                file=sys.stderr,
            )
            return 1
        line_indent = re.search(
            r"(?m)^(?P<indent>[ \t]*)" + re.escape(legacy_filter) + r"[ \t]*$",
            body,
        )
        if line_indent is None:
            print(
                "Unexpected formatting around the legacy ABI filter.",
                file=sys.stderr,
            )
            return 1

        indent = line_indent.group("indent")
        replacement = "\n".join(
            f"{indent}{line}" for line in expected_lines
        )
        updated_body = body.replace(legacy_line, replacement, 1)
        updated = (
            content[: default_config.start("body")]
            + updated_body
            + content[default_config.end("body") :]
        )
        gradle_file.write_text(updated, encoding="utf-8")
        print(f"Upgraded the legacy ARM64 filter in {gradle_file}.")
        return 0

    line_end = content.find("\n", default_config.start("body"))
    if line_end < 0:
        print(f"Unexpected Gradle formatting in {gradle_file}.", file=sys.stderr)
        return 1

    indent = default_config.group("indent") + "    "
    block = (
        f"{indent}ndk {{\n"
        + "".join(f"{indent}    {line}\n" for line in expected_lines)
        + f"{indent}}}\n"
    )
    updated = content[: line_end + 1] + block + content[line_end + 1 :]

    if sum(updated.count(line) for line in expected_lines) != len(expected_lines):
        print(
            "Failed to insert the complete ARM64 ABI allow-list.",
            file=sys.stderr,
        )
        return 1

    gradle_file.write_text(updated, encoding="utf-8")
    print(
        f"Configured {gradle_file} for arm64-v8a only "
        "(cleared Flutter defaults)."
    )
    return 0


def main() -> int:
    root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd()
    return configure(root)


if __name__ == "__main__":
    raise SystemExit(main())
