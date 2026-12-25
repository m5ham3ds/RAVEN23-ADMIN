#!/usr/bin/env python3
"""Configure one supported Android ABI in the generated ADMIN release build."""

from pathlib import Path
import argparse
import re
import sys

SUPPORTED_ABIS = ("arm64-v8a", "armeabi-v7a", "x86_64")
ADD_KOTLIN = re.compile(
    r'^abiFilters\.addAll\(listOf\("(arm64-v8a|armeabi-v7a|x86_64)"\)\)$'
)
ADD_GROOVY = re.compile(
    r"^abiFilters\.addAll\(\['(arm64-v8a|armeabi-v7a|x86_64)'\]\)$"
)
LEGACY_FILTERS = (
    'abiFilters += listOf("arm64-v8a")',
    "abiFilters 'arm64-v8a'",
)


def _find_block(
    content: str,
    name: str,
    *,
    start: int = 0,
    end: int | None = None,
) -> tuple[int, int, str] | None:
    """Return body start/end and indentation for a simple generated Gradle block."""
    limit = len(content) if end is None else end
    opening_pattern = re.compile(
        rf"(?m)^(?P<indent>[ \t]*){re.escape(name)}[ \t]*\{{[ \t]*$"
    )
    opening = opening_pattern.search(content, start, limit)
    if opening is None:
        return None

    newline = content.find("\n", opening.end(), limit)
    if newline < 0:
        return None

    indent = opening.group("indent")
    closing_pattern = re.compile(
        rf"(?m)^{re.escape(indent)}\}}[ \t]*$"
    )
    closing = closing_pattern.search(content, newline + 1, limit)
    if closing is None:
        return None
    return newline + 1, closing.start(), indent


def _abi_lines(is_kotlin: bool, abi: str) -> tuple[str, str]:
    if is_kotlin:
        return (
            "abiFilters.clear()",
            f'abiFilters.addAll(listOf("{abi}"))',
        )
    return (
        "abiFilters.clear()",
        f"abiFilters.addAll(['{abi}'])",
    )


def _recognized_add(line: str, is_kotlin: bool) -> bool:
    pattern = ADD_KOTLIN if is_kotlin else ADD_GROOVY
    return pattern.fullmatch(line.strip()) is not None


def _clean_default_config(
    body: str,
    is_kotlin: bool,
    *,
    verify_only: bool,
) -> tuple[str, str | None]:
    """Remove only filters created by previous ADMIN patchers from defaultConfig."""
    lines = body.splitlines(keepends=True)
    indexes = [i for i, line in enumerate(lines) if "abiFilters" in line]
    if not indexes:
        return body, None

    if verify_only:
        return body, "ABI filters must be configured in buildTypes.release, not defaultConfig."

    if len(indexes) == 1:
        index = indexes[0]
        if lines[index].strip() not in LEGACY_FILTERS:
            return body, "Found an unknown/custom ABI filter in defaultConfig; refusing to overwrite it."
        del lines[index]
        return "".join(lines), None

    if len(indexes) == 2:
        first, second = indexes
        if (
            second == first + 1
            and lines[first].strip() == "abiFilters.clear()"
            and _recognized_add(lines[second], is_kotlin)
        ):
            del lines[second]
            del lines[first]
            return "".join(lines), None

    return body, "Found unknown/custom ABI filters in defaultConfig; refusing to overwrite them."


def _configure_release(
    body: str,
    indent: str,
    is_kotlin: bool,
    abi: str,
    *,
    verify_only: bool,
) -> tuple[str, str | None]:
    clear_line, selected_line = _abi_lines(is_kotlin, abi)
    lines = body.splitlines(keepends=True)
    indexes = [i for i, line in enumerate(lines) if "abiFilters" in line]

    if not indexes:
        if verify_only:
            return body, "The release build type has no selected ABI filter."
        inner = indent + "    "
        block = (
            f"{inner}ndk {{\n"
            f"{inner}    {clear_line}\n"
            f"{inner}    {selected_line}\n"
            f"{inner}}}\n"
        )
        if body.startswith("\n"):
            return body[:1] + block + body[1:], None
        return "\n" + block + body, None

    if len(indexes) == 1:
        index = indexes[0]
        legacy = lines[index].strip()
        if legacy not in LEGACY_FILTERS:
            return body, "Found an unknown/custom ABI filter in buildTypes.release."
        if verify_only:
            return body, "The release ABI filter is still in the legacy format."
        newline = "\r\n" if lines[index].endswith("\r\n") else "\n"
        line_indent = re.match(r"^[ \t]*", lines[index]).group(0)
        lines[index] = (
            f"{line_indent}{clear_line}{newline}"
            f"{line_indent}{selected_line}{newline}"
        )
        return "".join(lines), None

    if len(indexes) == 2:
        first, second = indexes
        if (
            second == first + 1
            and lines[first].strip() == clear_line
            and _recognized_add(lines[second], is_kotlin)
        ):
            match = ADD_KOTLIN if is_kotlin else ADD_GROOVY
            current_match = match.fullmatch(lines[second].strip())
            if current_match is None:
                return body, "Could not read the existing selected ABI."
            if current_match.group(1) == abi:
                return body, None
            if verify_only:
                return body, f"Release ABI is {current_match.group(1)}, expected {abi}."
            newline = "\r\n" if lines[second].endswith("\r\n") else "\n"
            line_indent = re.match(r"^[ \t]*", lines[second]).group(0)
            lines[second] = f"{line_indent}{selected_line}{newline}"
            return "".join(lines), None

    return body, "Found unknown/custom ABI filters in buildTypes.release; refusing to overwrite them."


def configure(root: Path, abi: str = "arm64-v8a", *, verify_only: bool = False) -> int:
    if abi not in SUPPORTED_ABIS:
        print(
            f"Unsupported Android ABI {abi!r}; choose one of: {', '.join(SUPPORTED_ABIS)}",
            file=sys.stderr,
        )
        return 1

    app_dir = root / "android" / "app"
    candidates = [
        path
        for path in (app_dir / "build.gradle.kts", app_dir / "build.gradle")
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

    default_block = _find_block(content, "defaultConfig")
    build_types_block = _find_block(content, "buildTypes")
    if default_block is None or build_types_block is None:
        print(
            f"Could not locate defaultConfig and buildTypes blocks in {gradle_file}.",
            file=sys.stderr,
        )
        return 1

    default_start, default_end, _ = default_block
    clean_default, error = _clean_default_config(
        content[default_start:default_end],
        is_kotlin,
        verify_only=verify_only,
    )
    if error is not None:
        print(error, file=sys.stderr)
        return 1

    updated = content
    if clean_default != content[default_start:default_end]:
        updated = content[:default_start] + clean_default + content[default_end:]

    build_types_block = _find_block(updated, "buildTypes")
    if build_types_block is None:
        print(f"Could not locate buildTypes in {gradle_file}.", file=sys.stderr)
        return 1
    build_start, build_end, _ = build_types_block

    release_block = _find_block(
        updated,
        "release",
        start=build_start,
        end=build_end,
    )
    if release_block is None:
        print(
            f"Could not locate buildTypes.release in {gradle_file}.",
            file=sys.stderr,
        )
        return 1

    release_start, release_end, release_indent = release_block
    release_body, error = _configure_release(
        updated[release_start:release_end],
        release_indent,
        is_kotlin,
        abi,
        verify_only=verify_only,
    )
    if error is not None:
        print(error, file=sys.stderr)
        return 1

    if release_body != updated[release_start:release_end]:
        updated = updated[:release_start] + release_body + updated[release_end:]

    clear_line, selected_line = _abi_lines(is_kotlin, abi)
    filter_lines = [
        line.strip() for line in updated.splitlines() if "abiFilters" in line
    ]
    if len(filter_lines) != 2 or filter_lines != [clear_line, selected_line]:
        print(
            "The Gradle file must contain exactly one clear/addAll pair, "
            "inside buildTypes.release.",
            file=sys.stderr,
        )
        return 1

    if verify_only:
        print(f"Verified buildTypes.release is restricted to {abi} in {gradle_file}.")
        return 0

    if updated == content:
        print(f"Android release ABI already configured: {abi} ({gradle_file}).")
        return 0

    gradle_file.write_text(updated, encoding="utf-8")
    print(f"Configured buildTypes.release for {abi} only ({gradle_file}).")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--abi", choices=SUPPORTED_ABIS, default="arm64-v8a")
    parser.add_argument(
        "--verify",
        action="store_true",
        help="verify the release ABI filter without changing the Gradle file",
    )
    parser.add_argument("root", nargs="?", type=Path, default=Path.cwd())
    args = parser.parse_args()
    return configure(args.root.resolve(), args.abi, verify_only=args.verify)


if __name__ == "__main__":
    raise SystemExit(main())
