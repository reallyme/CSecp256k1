#!/usr/bin/env python3
# SPDX-FileCopyrightText: Copyright © 2026 ReallyMe Technologies Limited. All rights reserved
#
# SPDX-License-Identifier: Apache-2.0

"""Check whether the pinned libsecp256k1 submodule tag is current."""

from __future__ import annotations

from dataclasses import dataclass
import os
from pathlib import Path
import re
import subprocess
import sys


UPSTREAM_URL = "https://github.com/bitcoin-core/secp256k1.git"
SEMVER_TAG = re.compile(r"^v([0-9]+)\.([0-9]+)\.([0-9]+)$")


@dataclass(frozen=True, order=True)
class Version:
    major: int
    minor: int
    patch: int

    @classmethod
    def parse(cls, tag: str) -> "Version | None":
        match = SEMVER_TAG.fullmatch(tag)
        if match is None:
            return None
        return cls(*(int(part) for part in match.groups()))

    def tag(self) -> str:
        return f"v{self.major}.{self.minor}.{self.patch}"


def run_git(args: list[str]) -> str:
    completed = subprocess.run(
        ["git", *args],
        check=False,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    if completed.returncode != 0:
        print(completed.stderr.strip(), file=sys.stderr)
        raise SystemExit(completed.returncode)
    return completed.stdout.strip()


def current_tag() -> str:
    return run_git(["-C", "vendor/secp256k1", "describe", "--tags", "--exact-match", "HEAD"])


def latest_upstream_tag() -> str:
    output = run_git(["ls-remote", "--tags", "--refs", UPSTREAM_URL])
    versions: list[Version] = []
    for line in output.splitlines():
        ref = line.rsplit("/", maxsplit=1)[-1]
        version = Version.parse(ref)
        if version is not None:
            versions.append(version)

    if not versions:
        print("error: no upstream semver tags found", file=sys.stderr)
        raise SystemExit(1)

    return max(versions).tag()


def write_summary(markdown: str) -> None:
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path is None:
        return
    Path(summary_path).write_text(markdown, encoding="utf-8")


def main() -> None:
    pinned = current_tag()
    latest = latest_upstream_tag()
    pinned_version = Version.parse(pinned)
    latest_version = Version.parse(latest)

    if pinned_version is None:
        print(f"error: pinned submodule tag is not semver: {pinned}", file=sys.stderr)
        raise SystemExit(1)
    if latest_version is None:
        print(f"error: latest upstream tag is not semver: {latest}", file=sys.stderr)
        raise SystemExit(1)

    if pinned_version < latest_version:
        message = (
            "# Upstream libsecp256k1 Update Available\n\n"
            f"- Pinned: `{pinned}`\n"
            f"- Latest upstream: `{latest}`\n\n"
            "Review the upstream release notes, update `vendor/secp256k1`, "
            "run the local build, and cut a new package release deliberately.\n"
        )
        write_summary(message)
        print(f"upstream update available: pinned {pinned}, latest {latest}", file=sys.stderr)
        raise SystemExit(1)

    message = (
        "# Upstream libsecp256k1 Check\n\n"
        f"`vendor/secp256k1` is pinned to `{pinned}`, which matches the latest "
        f"upstream release tag `{latest}`.\n"
    )
    write_summary(message)
    print(f"upstream current: {pinned}")


if __name__ == "__main__":
    main()
