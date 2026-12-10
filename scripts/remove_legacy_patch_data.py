#!/usr/bin/env python3
"""Remove PatchData.bundle from built app bundles after embedding its files."""

from __future__ import annotations

import argparse
import shutil
from pathlib import Path


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--bundle", required=True, type=Path)
    bundle = parser.parse_args().bundle
    patch_bundle = bundle / "PatchData.bundle"
    if patch_bundle.is_dir():
        shutil.rmtree(patch_bundle)
    elif patch_bundle.exists():
        patch_bundle.unlink()


if __name__ == "__main__":
    main()
