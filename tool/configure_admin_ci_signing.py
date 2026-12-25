#!/usr/bin/env python3
"""Bind ADMIN release signing to the persistent CI debug keystore when it exists."""

from pathlib import Path
import argparse
import re
import sys


def _find_block(content: str, name: str, *, start: int = 0, end: int | None = None):
    limit = len(content) if end is None else end
    opening_pattern = re.compile(
        rf"(?m)^(?P<indent>[ \t]*){re.escape(name)}[ \t]*\{{[ \t]*$"
    )
    opening = opening_pattern.search(content, start, limit)
    )
    if opening is None:
        return None
    newline = content.find("\n", opening.end(), limit)
    if newline < 0:
        return None
    indent = opening.group("indent")
    closing_pattern = re.compile(rf"(?m)^{re.escape(indent)}\}}[ \t]*$")
    closing = closing_pattern.search(content, newline + 1, limit)
    if closing is None:
        return None
    return newline + 1, newline + 1 + closing.start(), indent


def configure(root: Path, *, verify_only: bool = False) -> int:
    app = root / "android" / "app"
    candidates = [p for p in (app / "build.gradle.kts", app / "build.gradle") if p.is_file()]
    if len(candidates) != 1:
        print(f"Expected exactly one Android app Gradle file; found {len(candidates)}.", file=sys.stderr)
        return 1

    gradle = candidates[0]
    content = gradle.read_text(encoding="utf-8")
    kotlin = gradle.suffix == ".kts"

    if kotlin:
        declaration = (
            'val ciDevelopmentKeystore = file(System.getProperty("user.home") + '
            '"/.android/debug.keystore")'
        )
        config_marker = 'create("ciDevelopment")'
        config_block = (
            "    signingConfigs {\n"
            "        if (ciDevelopmentKeystore.isFile) {\n"
            '            create("ciDevelopment") {\n'
            '                keyAlias = "androiddebugkey"\n'
            '                keyPassword = "android"\n'
            "                storeFile = ciDevelopmentKeystore\n"
            '                storePassword = "android"\n'
            "            }\n"
            "        }\n"
            "    }\n"
        )
        release_line = (
            'signingConfig = if (ciDevelopmentKeystore.isFile) '
            'signingConfigs.getByName("ciDevelopment") else signingConfigs.getByName("debug")'
        )
    else:
        declaration = (
            "def ciDevelopmentKeystore = new File("
            "System.getProperty('user.home'), '.android/debug.keystore')"
        )
        config_marker = "ciDevelopment {"
        config_block = (
            "    signingConfigs {\n"
            "        if (ciDevelopmentKeystore.isFile()) {\n"
            "            ciDevelopment {\n"
            "                keyAlias 'androiddebugkey'\n"
            "                keyPassword 'android'\n"
            "                storeFile ciDevelopmentKeystore\n"
            "                storePassword 'android'\n"
            "            }\n"
            "        }\n"
            "    }\n"
        )
        release_line = (
            "signingConfig = ciDevelopmentKeystore.isFile() "
            "? signingConfigs.ciDevelopment : signingConfigs.debug"
        )

    if declaration not in content:
        if verify_only:
            print("CI signing keystore path declaration is missing.", file=sys.stderr)
            return 1
        android_open = re.search(r"(?m)^[ \t]*android[ \t]*\{[ \t]*$", content)
        if android_open is None:
            print("Could not find the generated android { block.", file=sys.stderr)
            return 1
        content = content[:android_open.start()] + declaration + "\n\n" + content[android_open.start():]

    if config_marker not in content:
        if verify_only:
            print("Explicit ciDevelopment signing config is missing.", file=sys.stderr)
            return 1
        android_block = _find_block(content, "android")
        if android_block is None:
            print("Could not locate the generated Android block.", file=sys.stderr)
            return 1
        body_start, _, indent = android_block
        block = "".join(
            (indent + line if line else "") + "\n"
            for line in config_block.splitlines()
        )
        content = content[:body_start] + block + content[body_start:]

    android_block = _find_block(content, "android")
    if android_block is None:
        print("Could not locate the generated Android block.", file=sys.stderr)
        return 1
    android_start, android_end, _ = android_block
    build_types = _find_block(content, "buildTypes", start=android_start, end=android_end)
    if build_types is None:
        print("Could not locate buildTypes.", file=sys.stderr)
        return 1
    build_start, build_end, _ = build_types
    release = _find_block(content, "release", start=build_start, end=build_end)
    if release is None:
        print("Could not locate buildTypes.release.", file=sys.stderr)
        return 1

    release_start, release_end, release_indent = release
    body = content[release_start:release_end]
    lines = body.splitlines(keepends=True)
    signing_indexes = [
        index for index, line in enumerate(lines)
        if re.match(r"^[ \t]*signingConfig\b", line)
    ]
    if len(signing_indexes) > 1:
        print("Multiple release signingConfig entries found; refusing to overwrite.", file=sys.stderr)
        return 1

    if signing_indexes:
        current = lines[signing_indexes[0]].strip()
        if current != release_line:
            if verify_only:
                print("Release signingConfig does not use the cached CI keystore.", file=sys.stderr)
                return 1
            newline = "\r\n" if lines[signing_indexes[0]].endswith("\r\n") else "\n"
            indent = re.match(r"^[ \t]*", lines[signing_indexes[0]]).group(0)
            lines[signing_indexes[0]] = f"{indent}{release_line}{newline}"
    else:
        if verify_only:
            print("Release signingConfig is missing.", file=sys.stderr)
            return 1
        newline = "\r\n" if body.endswith("\r\n") else "\n"
        lines.insert(0, f"{release_indent}    {release_line}{newline}")

    updated_body = "".join(lines)
    if updated_body != body:
        content = content[:release_start] + updated_body + content[release_end:]

    if verify_only:
        print(f"Verified release signing uses the cached ADMIN keystore when present: {gradle}.")
        return 0

    gradle.write_text(content, encoding="utf-8")
    print(f"Configured release signing to use ~/.android/debug.keystore when present: {gradle}.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", action="store_true")
    parser.add_argument("root", nargs="?", type=Path, default=Path.cwd())
    args = parser.parse_args()
    return configure(args.root.resolve(), verify_only=args.verify)


if __name__ == "__main__":
    raise SystemExit(main())
