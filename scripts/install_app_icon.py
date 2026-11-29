#!/usr/bin/env python3
"""Add the app icon and icon metadata to a Theos-built app bundle."""

from __future__ import annotations

import plistlib
import shutil
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
ICON_SOURCE = ROOT / "ThreeOneOSFive" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"
ICON_FILENAME = "AppIcon-1024.png"


def install_icon(bundle: Path) -> None:
    bundle = bundle.resolve()
    info_path = bundle / "Info.plist"
    if not bundle.is_dir() or not info_path.is_file():
        raise SystemExit(f"Not an app bundle with Info.plist: {bundle}")
    if not ICON_SOURCE.is_file():
        raise SystemExit(f"App icon source is missing: {ICON_SOURCE}")

    shutil.copyfile(ICON_SOURCE, bundle / ICON_FILENAME)
    with info_path.open("rb") as source:
        info = plistlib.load(source)

    icons = info.setdefault("CFBundleIcons", {})
    primary_icon = icons.setdefault("CFBundlePrimaryIcon", {})
    primary_icon["CFBundleIconFiles"] = [Path(ICON_FILENAME).stem]
    primary_icon["UIPrerenderedIcon"] = False

    with info_path.open("wb") as destination:
        plistlib.dump(info, destination, fmt=plistlib.FMT_XML, sort_keys=False)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: install_app_icon.py <path-to-app-bundle>")
    install_icon(Path(sys.argv[1]))
