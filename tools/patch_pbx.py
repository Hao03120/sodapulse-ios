#!/usr/bin/env python3
"""Rewrite the generated Xcode project so the app ships as com.sodapulse.music.

Run from the repository root after `flutter create --platforms=ios .`.
"""
import pathlib
import re
import sys

PBX = pathlib.Path("ios/Runner.xcodeproj/project.pbxproj")


def main() -> int:
    if not PBX.exists():
        print(f"missing {PBX}", file=sys.stderr)
        return 1

    text = PBX.read_text()

    # 1) Bundle identifiers: keep the .RunnerTests suffix on the test target.
    def rewrite_id(match: re.Match) -> str:
        current = match.group(1)
        if current.endswith(".RunnerTests"):
            return "PRODUCT_BUNDLE_IDENTIFIER = com.sodapulse.music.RunnerTests;"
        return "PRODUCT_BUNDLE_IDENTIFIER = com.sodapulse.music;"

    text, n_id = re.subn(
        r"PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);", rewrite_id, text
    )

    # 2) Deployment target: raise to 15.0 everywhere.
    text, n_target = re.subn(
        r"IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;",
        "IPHONEOS_DEPLOYMENT_TARGET = 15.0;",
        text,
    )

    PBX.write_text(text)

    print(f"bundle identifiers rewritten: {n_id}")
    print(f"deployment targets rewritten: {n_target}")
    for line in text.splitlines():
        if "PRODUCT_BUNDLE_IDENTIFIER" in line or "IPHONEOS_DEPLOYMENT_TARGET" in line:
            print("  " + line.strip())

    if "com.sodapulse.music" not in text:
        print("bundle id rewrite failed", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
