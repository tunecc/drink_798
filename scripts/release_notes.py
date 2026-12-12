#!/usr/bin/env python3
"""Generate GitHub Release notes from the project CHANGELOG.

The release workflow passes the tag being published (for example ``v1.2.0``).
This script extracts the matching ``## [1.2.0] - ...`` section from
CHANGELOG.md so every release shows the same notes that are maintained in the
repository. It fails when the section is missing instead of publishing an
empty or auto-generated release body.
"""

from __future__ import annotations

import argparse
import os
import re
import sys
from pathlib import Path

HEADING_RE = re.compile(
    r"^##\s+\[?v?(?P<version>[0-9][^\s\]]*)\]?(?:\s+-\s+.*)?\s*$"
)


def normalize_version(tag: str) -> str:
    return tag[1:] if tag.startswith("v") else tag


def extract_section(changelog: str, version: str) -> str | None:
    lines = changelog.splitlines()
    start: int | None = None
    for index, line in enumerate(lines):
        match = HEADING_RE.match(line)
        if match and match.group("version") == version:
            start = index + 1
            break
    if start is None:
        return None

    end = len(lines)
    for index in range(start, len(lines)):
        if lines[index].startswith("## "):
            end = index
            break

    return "\n".join(lines[start:end]).strip()


def available_versions(changelog: str) -> list[str]:
    versions: list[str] = []
    for line in changelog.splitlines():
        match = HEADING_RE.match(line)
        if match:
            versions.append(match.group("version"))
    return versions


def build_notes(section: str, tag: str, repo: str | None) -> str:
    parts = [section]
    if repo:
        changelog_url = f"https://github.com/{repo}/blob/{tag}/CHANGELOG.md"
        parts.append(f"---\n\n完整更新日志：[CHANGELOG.md]({changelog_url})")
    return "\n\n".join(part.rstrip() for part in parts) + "\n"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True, help="Release tag, e.g. v1.2.0")
    parser.add_argument(
        "--changelog",
        default="CHANGELOG.md",
        help="Path to CHANGELOG.md (default: CHANGELOG.md)",
    )
    parser.add_argument("--output", required=True, help="Output markdown path")
    parser.add_argument(
        "--repo",
        default=os.environ.get("GITHUB_REPOSITORY"),
        help="GitHub repository slug, e.g. tunecc/drink_798",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    version = normalize_version(args.tag)
    changelog_path = Path(args.changelog)

    if not changelog_path.is_file():
        print(f"error: changelog not found: {changelog_path}", file=sys.stderr)
        return 1

    changelog = changelog_path.read_text(encoding="utf-8")
    section = extract_section(changelog, version)
    if section is None:
        known = ", ".join(available_versions(changelog)) or "(none)"
        print(
            f"error: no CHANGELOG section for version {version}; "
            f"known versions: {known}",
            file=sys.stderr,
        )
        return 1

    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(
        build_notes(section, args.tag, args.repo), encoding="utf-8"
    )
    print(output_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
