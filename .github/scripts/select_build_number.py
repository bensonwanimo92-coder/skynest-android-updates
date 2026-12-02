#!/usr/bin/env python3
"""Select an Android build number that can never downgrade a published SkyNest release."""

from __future__ import annotations

import argparse
import re
from pathlib import Path

VERSION_NAME = "1.1.3"
RUN_NUMBER_OFFSET = 2000
LAST_KNOWN_PRODUCTION_BUILD = 5532

_RELEASE_TAG = re.compile(r"^v?1\\.1\\.3\\+([0-9]+)$")
_SHOREBIRD_RELEASE = re.compile(r"(?<![0-9.])1\\.1\\.3\\+([0-9]+)(?![0-9])")


def parse_published_release_numbers(tags: str) -> set[int]:
    """Return build suffixes from published 1.1.3 GitHub release tags."""
    numbers: set[int] = set()
    for line in tags.splitlines():
        match = _RELEASE_TAG.fullmatch(line.strip())
        if match:
            numbers.add(int(match.group(1)))
    return numbers


def parse_shorebird_release_numbers(releases: str) -> set[int]:
    """Return build suffixes from Shorebird's human-readable release listing."""
    return {int(match.group(1)) for match in _SHOREBIRD_RELEASE.finditer(releases)}


def select_build_number(
    run_number: int,
    release_tags: str,
    shorebird_releases: str,
) -> int:
    """Choose an unused build suffix greater than every known version source."""
    if isinstance(run_number, bool) or not isinstance(run_number, int) or run_number < 0:
        raise ValueError("workflow run number must be a non-negative integer")

    published = parse_published_release_numbers(release_tags)
    shorebird = parse_shorebird_release_numbers(shorebird_releases)
    occupied = published | shorebird

    # A workflow run number alone is not a release sequence: old fixed floors
    # can fall behind a later manual release. Compare all three sources before
    # selecting the next Android versionCode.
    highest_known = max(
        {LAST_KNOWN_PRODUCTION_BUILD, RUN_NUMBER_OFFSET + run_number} | occupied
    )
    candidate = highest_known + 1

    # Keep an explicit collision check even though candidate is above the
    # parsed maxima; it protects this selector if the selection policy evolves.
    while candidate in occupied:
        candidate += 1
    return candidate


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run-number", required=True, type=int)
    parser.add_argument("--release-tags-file", required=True, type=Path)
    parser.add_argument("--shorebird-releases-file", required=True, type=Path)
    args = parser.parse_args()

    try:
        release_tags = args.release_tags_file.read_text(encoding="utf-8")
        shorebird_releases = args.shorebird_releases_file.read_text(encoding="utf-8")
        build_number = select_build_number(
            args.run_number, release_tags, shorebird_releases
        )
    except (OSError, ValueError) as error:
        parser.error(str(error))

    print(build_number)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
