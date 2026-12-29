#!/usr/bin/env python3
"""Makes assets/fonts/FamilyToDoIcons.ttf and lib/design/icons.dart from Lucide's SVG files.

To add an icon, put its Lucide name at the END of ICONS, so the others keep their place, then run:
  npm pack lucide-static@1.96.0 && tar xf lucide-static-1.96.0.tgz
  pip install fonttools==4.69.1 picosvg==0.23.0
  scripts/design/make-icons.py package
"""

import re
import sys
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path
from picosvg.svg import SVG

ICONS = """sun star star-filled calendar-days user inbox list-checks bell repeat tag sticky-note
users user-plus search settings lightbulb cloud-check cloud-upload cloud-off check plus x
chevron-down chevron-right ellipsis trash-2 arrow-up-down arrow-left printer bold italic underline
list-ordered circle-alert triangle-alert palette panel-left""".split()
FIRST = 0xE000
UNITS = 960  # 40 for each of Lucide's 24
STROKE = "1.75"  # docs/design/design-system.md
FAMILY = "FamilyToDoIcons"

root = Path(__file__).resolve().parents[2]
lucide = Path(sys.argv[1])


def glyph(name):
    svg = (lucide / "icons" / f"{name.removesuffix('-filled')}.svg").read_text()
    svg, strokes = re.subn(r'stroke-width="2"', f'stroke-width="{STROKE}"', svg)
    assert strokes == 1, name
    svg = svg.replace("currentColor", "black")
    if name.endswith("-filled"):
        svg = svg.replace('fill="none"', 'fill="black"')
    pen = TTGlyphPen(None)
    scale = UNITS / 24
    # SVG's y axis points down, a font's points up; the flip also turns the outlines the right way.
    target = TransformPen(Cu2QuPen(pen, 0.5), (scale, 0, 0, -scale, 0, UNITS))
    for shape in SVG.fromstring(svg).topicosvg().shapes():
        parse_path(shape.as_path().d, target)
    return pen.glyph()


def dart_name(name):
    first, *rest = name.split("-")
    return first + "".join(part.capitalize() for part in rest)


glyphs = {".notdef": TTGlyphPen(None).glyph()} | {name: glyph(name) for name in ICONS}
font = FontBuilder(UNITS, isTTF=True)
font.setupGlyphOrder(list(glyphs))
font.setupCharacterMap({FIRST + i: name for i, name in enumerate(ICONS)})
font.setupGlyf(glyphs)
font.setupHorizontalMetrics({name: (UNITS, getattr(glyph, "xMin", 0)) for name, glyph in font.font["glyf"].glyphs.items()})
font.setupHorizontalHeader(ascent=UNITS, descent=0)
font.setupNameTable({"familyName": FAMILY, "styleName": "Regular", "copyright": "Lucide, ISC license"})
font.setupOS2(sTypoAscender=UNITS, sTypoDescender=0, usWinAscent=UNITS, usWinDescent=0)
font.setupPost()
font.font["head"].created = font.font["head"].modified = 0  # the same input gives the same file
font.font.recalcTimestamp = False
font.save(root / f"assets/fonts/{FAMILY}.ttf")
(root / "assets/fonts/LICENSE-Lucide.txt").write_text((lucide / "LICENSE").read_text())

lines = [
    "// Made by scripts/design/make-icons.py. Don't edit.",
    "import 'package:flutter/widgets.dart';",
    "",
    "/// Lucide's icons with the 1.75 px line of docs/design/design-system.md.",
    "abstract final class AppIcons {",
]
for i, name in enumerate(ICONS):
    lines.append(f"  static const {dart_name(name)} = IconData(0x{FIRST + i:x}, fontFamily: '{FAMILY}');")
(root / "lib/design/icons.dart").write_text("\n".join(lines + ["}", ""]))
