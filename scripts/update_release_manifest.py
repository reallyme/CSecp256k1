#!/usr/bin/env python3
# SPDX-FileCopyrightText: Copyright © 2026 ReallyMe Technologies Limited. All rights reserved
#
# SPDX-License-Identifier: Apache-2.0

"""Patch Package.swift with the release asset URL and SwiftPM checksum."""

from __future__ import annotations

import argparse
from pathlib import Path
import re
import sys


CHECKSUM_PATTERN = re.compile(r'checksum: "[0-9a-f]{64}"')
URL_PATTERN = re.compile(
    r'url: "https://github\.com/[^"]+/CSecp256k1\.xcframework\.zip"'
)
VERSION_PATTERN = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+$")
REPOSITORY_PATTERN = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Patch Package.swift for a CSecp256k1 release."
    )
    parser.add_argument("--version", required=True)
    parser.add_argument("--checksum", required=True)
    parser.add_argument("--repository", required=True)
    parser.add_argument("--manifest", default="Package.swift")
    return parser.parse_args()


def fail(message: str) -> None:
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def validate_version(version: str) -> None:
    if VERSION_PATTERN.fullmatch(version) is None:
        fail("version must be MAJOR.MINOR.PATCH")


def validate_checksum(checksum: str) -> None:
    if re.fullmatch(r"[0-9a-f]{64}", checksum) is None:
        fail("checksum must be 64 lowercase hexadecimal characters")


def validate_repository(repository: str) -> None:
    if REPOSITORY_PATTERN.fullmatch(repository) is None:
        fail("repository must be OWNER/NAME")


def patch_manifest(
    manifest_path: Path,
    version: str,
    checksum: str,
    repository: str,
) -> None:
    text = manifest_path.read_text(encoding="utf-8")
    url = (
        f"https://github.com/{repository}/releases/download/"
        f"{version}/CSecp256k1.xcframework.zip"
    )

    text, url_count = URL_PATTERN.subn(f'url: "{url}"', text)
    text, checksum_count = CHECKSUM_PATTERN.subn(f'checksum: "{checksum}"', text)

    if url_count != 1 or checksum_count != 1:
        fail("expected exactly one binary target URL and one checksum")

    manifest_path.write_text(text, encoding="utf-8")


def main() -> None:
    args = parse_args()
    validate_version(args.version)
    validate_checksum(args.checksum)
    validate_repository(args.repository)
    patch_manifest(
        Path(args.manifest),
        args.version,
        args.checksum,
        args.repository,
    )


if __name__ == "__main__":
    main()
