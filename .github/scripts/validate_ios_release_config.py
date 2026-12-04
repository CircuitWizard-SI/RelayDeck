#!/usr/bin/env python3
"""Fail CI when the iOS archive, signing, or version settings drift apart."""

from pathlib import Path
import plistlib
import re
import sys


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> None:
    print(f"iOS release configuration: {message}", file=sys.stderr)
    raise SystemExit(1)


def xcconfig_value(name: str) -> str:
    content = (ROOT / "ios/Base.xcconfig").read_text()
    match = re.search(rf"^{re.escape(name)}\s*=\s*(\S+)\s*$", content, re.MULTILINE)
    if not match:
        fail(f"{name} is missing from ios/Base.xcconfig")
    return match.group(1)


def main() -> None:
    bundle_id = xcconfig_value("BASE_BUNDLE_IDENTIFIER")
    project = (ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text()

    if re.search(r"^\s*DEVELOPMENT_TEAM\s*=", project, re.MULTILINE):
        fail("Xcode signing team must come from ios/Base.xcconfig")

    pubspec = (ROOT / "pubspec.yaml").read_text()
    version_match = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", pubspec, re.MULTILINE)
    if not version_match:
        fail("pubspec.yaml must contain a semantic version and numeric build number")
    marketing_version, build_number = version_match.groups()
    for target in ("ios/Runner/Info.plist", "ios/HiddifyPacketTunnel/Info.plist"):
        info = plistlib.loads((ROOT / target).read_bytes())
        if info.get("CFBundleVersion") != "$(FLUTTER_BUILD_NUMBER)" or info.get(
            "CFBundleShortVersionString"
        ) != "$(FLUTTER_BUILD_NAME)":
            fail(f"{target} must use the same Flutter build and marketing version")

    with (ROOT / "ios/exportOptions.plist").open("rb") as handle:
        export_options = plistlib.load(handle)
    expected_profiles = {bundle_id, f"{bundle_id}.HiddifyPacketTunnel"}
    actual_profiles = set(export_options.get("provisioningProfiles", {}))
    if actual_profiles != expected_profiles:
        fail(
            "exportOptions.plist provisioning profile bundle IDs must be "
            f"{sorted(expected_profiles)}, got {sorted(actual_profiles)}"
        )

    for relative_path in (
        "ios/Runner/Runner.entitlements",
        "ios/HiddifyPacketTunnel/HiddifyPacketTunnel.entitlements",
        "ios/Runner/Info.plist",
        "ios/HiddifyPacketTunnel/Info.plist",
        "ios/Runner/PrivacyInfo.xcprivacy",
        "ios/HiddifyPacketTunnel/PrivacyInfo.xcprivacy",
    ):
        with (ROOT / relative_path).open("rb") as handle:
            plistlib.load(handle)

    # Must be in Copy Bundle Resources or the IPA ships without the privacy manifest.
    if project.count("PrivacyInfo.xcprivacy in Resources") < 2:
        fail(
            "PrivacyInfo.xcprivacy must be in the Runner and HiddifyPacketTunnel "
            "Resources build phases"
        )

    print(
        f"iOS release configuration is consistent: {bundle_id}, "
        f"version {marketing_version} ({build_number})"
    )


if __name__ == "__main__":
    main()
