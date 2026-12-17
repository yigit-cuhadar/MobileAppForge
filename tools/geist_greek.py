#!/usr/bin/env python3
"""Removes Geist's few Greek letters from forge_ui's bundled fonts.

  tools/geist_greek.py

Geist draws only Λ Ω λ μ π of the Greek alphabet, so a Greek word took those
letters from Geist and the rest from the system font. This unmaps U+039B,
U+03A9, U+03BB, U+03BC and U+03C0 from every cmap subtable (variation
sequences too) of each Geist and GeistMono file in packages/forge_ui/fonts,
so Greek text falls back to the system font whole. The glyphs and every
other table stay as they were: µ U+00B5, ∆, ∏ and ∑ still map. Running it
again changes nothing. It fails when a file is missing or a font maps any
other Greek code point (U+0370-U+03FF): a new Geist covers Greek further,
and whether to keep it is a decision. Run it after every Geist upgrade.

Needs fontTools (python3 -m pip install fonttools); not a repo dependency.
"""

import pathlib
import sys

try:
    from fontTools.ttLib import TTFont
except ImportError:
    sys.exit("tools/geist_greek.py needs fontTools: python3 -m pip install fonttools")

FONTS = pathlib.Path(__file__).resolve().parent.parent / "packages/forge_ui/fonts"
FILES = [
    "Geist-Regular.ttf",
    "Geist-Medium.ttf",
    "Geist-SemiBold.ttf",
    "Geist-Bold.ttf",
    "GeistMono-Regular.ttf",
    "GeistMono-Medium.ttf",
    "GeistMono-SemiBold.ttf",
]
REMOVED = {0x039B, 0x03A9, 0x03BB, 0x03BC, 0x03C0}


def greek(code_point):
    return 0x0370 <= code_point <= 0x03FF


def mapped(subtable):
    if subtable.format == 14:
        return {base for pairs in subtable.uvsDict.values() for base, _ in pairs}
    return set(subtable.cmap)


def main():
    missing = [name for name in FILES if not (FONTS / name).is_file()]
    if missing:
        sys.exit(f"Missing in {FONTS}: {', '.join(missing)}")
    fonts = {
        name: TTFont(FONTS / name, recalcBBoxes=False, recalcTimestamp=False)
        for name in FILES
    }
    # Check every file before changing any.
    for name, font in fonts.items():
        other = sorted(
            {c for t in font["cmap"].tables for c in mapped(t) if greek(c)}
            - REMOVED
        )
        if other:
            sys.exit(
                f"{name} maps more Greek than Geist did: "
                + " ".join(f"U+{c:04X}" for c in other)
            )
    for name, font in fonts.items():
        changed = False
        for subtable in font["cmap"].tables:
            if subtable.format == 14:
                for selector, pairs in subtable.uvsDict.items():
                    kept = [p for p in pairs if p[0] not in REMOVED]
                    if len(kept) != len(pairs):
                        subtable.uvsDict[selector] = kept
                        changed = True
            else:
                for code_point in REMOVED & set(subtable.cmap):
                    del subtable.cmap[code_point]
                    changed = True
        if changed:
            font.save(FONTS / name, reorderTables=False)
            print(f"{name}: Greek letters unmapped")
        else:
            print(f"{name}: no Greek letters mapped")

main()
