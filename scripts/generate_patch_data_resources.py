#!/usr/bin/env python3
"""Embed PatchData.bundle files in generated Swift source."""

from __future__ import annotations

import argparse
import base64
import textwrap
from pathlib import Path


RESOURCE_SOURCES = {
    "Assembly-CSharp-patch.bytes": "ThreeOneOSFive/views/Resources/PatchData.bundle/Assembly-CSharp-patch.bytes",
    "localConfig.json": "ThreeOneOSFive/views/Resources/PatchData.bundle/localConfig.json",
    "Tubebong.bpf": "ThreeOneOSFive/views/Resources/PatchData.bundle/Tubebong.bpf",
}


def render_source(root: Path) -> str:
    entries: list[str] = []
    for name, relative_path in RESOURCE_SOURCES.items():
        encoded = base64.b64encode((root / relative_path).read_bytes()).decode("ascii")
        entries.append(f'        "{name}": """\n')
        entries.extend(f"        {line}\n" for line in textwrap.wrap(encoded, width=100))
        entries.append('        """,\n')

    return (
        "import Foundation\n\n"
        "enum BundledPatchData {\n"
        "    private static let encoded: [String: String] = [\n"
        + "".join(entries)
        + "    ]\n\n"
        "    static func data(named name: String) -> Data? {\n"
        "        guard let value = encoded[name] else { return nil }\n"
        "        return Data(base64Encoded: value, options: [.ignoreUnknownCharacters])\n"
        "    }\n"
        "}\n"
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("ThreeOneOSFive/helpers/BundledPatchData.generated.swift"),
    )
    args = parser.parse_args()
    output = args.output if args.output.is_absolute() else args.root / args.output
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(render_source(args.root), encoding="utf-8")


if __name__ == "__main__":
    main()
