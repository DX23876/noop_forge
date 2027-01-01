#!/usr/bin/env python3
"""Generate the theme catalogue for both apps from `Packages/StrandDesign/Themes/*.json`.

One JSON file per theme is the source of truth (schema: `Packages/StrandDesign/Themes/SCHEMA.md`). This script
validates every file, then writes:

- `Packages/StrandDesign/Sources/StrandDesign/Generated/ThemeCatalog.swift` (Swift, read by `ThemeStore`)
- `android/app/src/main/java/com/noop/ui/forge/ThemeCatalog.kt` (Kotlin, read by `ThemeRegistry`)
- `Packages/StrandCore/Sources/StrandCore/Generated/ThemeDocumentRules.swift` (the keys, enums, ranges and required
  sets the core's import validator `ThemeDocument` checks a theme file against, for both phones)
- `Packages/StrandCore/Tests/ThemeFixtures/canonical/<id>.json` and `export/<id>.json`: each bundled theme in the
  canonical form `ThemeDocument.validate` writes, and in the shape `JSONEncoder().encode(theme)` gives (the
  StrandCore and StrandDesign tests hold both sides to them)
- `ThemeFixtures/resolved/<id>.json`, every value a theme is drawn with, and `complete/complete.json`, a theme that writes
  every key: the parity tests of both phones compare their own resolved values with that list
- `android/app/src/main/assets/scenes/<id>.json`, the byte copy of `Resources/Scenes/<id>.json` Android reads

Both files also carry `ThemeDefaults`: every default a theme file may leave out (the radius and spacing ladders, the
optional groups' keys) and the scripts each app language needs. They are written here once, so Swift, Kotlin and
this validator cannot drift apart.

The output is deterministic: themes sorted by `order`, then `id`; numbers printed in one fixed spelling.
`--check` writes nothing and exits 1 when either file differs from what would be generated.

Usage: python3 Tools/gen_themes.py [--check]
"""
from __future__ import annotations

import argparse
import copy
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
THEMES_DIR = ROOT / "Packages/StrandDesign/Themes"
SWIFT_OUT = ROOT / "Packages/StrandDesign/Sources/StrandDesign/Generated/ThemeCatalog.swift"
KOTLIN_OUT = ROOT / "android/app/src/main/java/com/noop/ui/forge/ThemeCatalog.kt"
CORE_RULES_OUT = ROOT / "Packages/StrandCore/Sources/StrandCore/Generated/ThemeDocumentRules.swift"
FIXTURES_DIR = ROOT / "Packages/StrandCore/Tests/ThemeFixtures"
SCENES_DIR = ROOT / "Packages/StrandDesign/Sources/StrandDesign/Resources/Scenes"
SCENE_ASSETS_DIR = ROOT / "android/app/src/main/assets/scenes"

SCHEMA_VERSION = 1
FALLBACK_ID = "colorful"

SCHEMES = ("light", "dark", "system")
CHROME_COLORS = ("canvas", "surface", "surfaceTop", "surfaceBottom", "inset", "border", "borderHighlight", "divider")
OPTIONAL_COLORS = ("accent", "onAccent")
TEXT_COLORS = ("primaryText", "secondaryText", "tertiaryText")
DATA_COLORS = ("charge", "effort", "rest", "chargeInk", "effortInk", "restInk")
ALL_COLORS = CHROME_COLORS + OPTIONAL_COLORS + TEXT_COLORS + DATA_COLORS

FONT_ROLES = ("figure", "title", "section", "headline", "body", "label", "caption", "editorial")
WEIGHTS = ("ultraLight", "thin", "light", "regular", "medium", "semibold", "bold", "heavy", "black")
WEIGHT_NUMBERS = {w: (i + 1) * 100 for i, w in enumerate(WEIGHTS)}
RADII = ("card", "inner", "control", "button", "panel")
# The radius ladder beside the five roles above (`docs/fork/design/THEME_TOKEN_MAP.md`): one step per corner the screens
# drew as a number before themes, each defaulting to that number, so a theme that leaves them alone draws as before.
# A bundled theme writes every step; an imported one may leave any out and takes its default.
RADIUS_LADDER = {"xs": 4, "s": 6, "m": 8, "l": 16, "tile": 18, "sheet": 20, "xl": 22, "feature": 24, "xxl": 28}
ALL_RADII = RADII + tuple(RADIUS_LADDER)
# The short form of `radii`: four named steps that stand for all fourteen. A file that names `small` writes these four
# and may leave every other corner out; each left out takes the value of the step it belongs to, and one written
# anyway keeps its own. A file without `small` is read exactly as before. The canonical form always writes the fourteen
# older keys and never `small`, so an app version from before the short form reads it too.
RADIUS_STEPS = {"small": ("xs", "s", "m"), "control": ("control", "inner", "button"),
                "card": ("card", "panel", "l", "tile"), "sheet": ("sheet", "xl", "feature", "xxl")}
RADIUS_SHORT_KEY = "small"
SPACING = ("gutter", "cardPadding", "cardGap")
# The per-page spacing beside the three above, each defaulting to the number its pages drew before themes (Today's
# margin 22, a pushed page's 16; the stack of cards 14 on a tab, 16 on a pushed page). Like the radius ladder: a
# bundled theme writes every step, an imported one may leave any out.
SPACING_LADDER = {"gutterToday": 22, "gutterDetail": 16, "cardGapTab": 14, "cardGapDetail": 16}
ALL_SPACING = SPACING + tuple(SPACING_LADDER)
# Figure weights, a figure's unit and the header title's size (optional group, every key optional). The defaults are
# the drawing before themes: the header title at its own size, each call site's unit, one weight per figure size step.
DEFAULT_TYPOGRAPHY = {"headerTitleScale": 1.0, "unitScale": None, "unitWeight": None, "unitTone": None,
                      "figureWeightStep": 1, "figureScale": 1.0}
RING_CAPS = ("round", "butt")
# The score ring kinds a theme can bring (`ScoreRingStyle` on both phones); without one the wearer's setting holds.
RING_STYLES = ("organic", "classic", "colored", "neon", "segments", "dial", "gauge", "level", "figure")
# The faint colour at the top of a plain page, per area; Energy has its own. Optional: a theme without them takes
# washes derived from its canvas and data colours (`ThemeWashes.derived` in Swift).
WASHES = ("today", "training", "sleep", "health", "nutrition", "energy")

# The scene behind a page and the chrome's small colours (two optional groups; every key in them optional too). Each
# default is the literal the screens drew before themes, so a theme that leaves a key out draws exactly as before.
# A token's alpha multiplies the opacity a call site draws it at: the defaults are opaque, and a theme turns a gloss
# off with an alpha of 00. `None` (segmentThumb) means white in light and the appearance's raised surface in dark.
SKY_HOURS = (0, 5, 6.5, 8.5, 11, 14, 17.5, 19.5, 22, 24)
# The time-of-day sky (iOS `liquidSkyAt`): per hour, top, middle and horizon, light then dark.
DEFAULT_SKY = tuple(
    {"hour": h, "top": (lt, dt), "middle": (lm, dm), "horizon": (lh, dh)}
    for h, (lt, lm, lh), (dt, dm, dh) in zip(SKY_HOURS, (
        ("#DCE3ED", "#E5EAF1", "#EEF1F5"), ("#DDE5EE", "#E7EBF1", "#EFF2F5"), ("#E1E8EF", "#E9EDF2", "#F0F2F5"),
        ("#E3EBF1", "#EAF0F3", "#F1F3F5"), ("#E1EAF0", "#E9EEF2", "#F1F3F5"), ("#DFE8EF", "#E8EDF2", "#F0F2F5"),
        ("#E1E7ED", "#E8ECF1", "#EFF1F4"), ("#DDE4EC", "#E6EAF0", "#EEF1F4"), ("#DAE2EC", "#E4E9F0", "#EDF0F4"),
        ("#DCE3ED", "#E5EAF1", "#EEF1F5")), (
        ("#191A1F", "#1D1E23", "#22242B"), ("#1A1B20", "#1D1F24", "#23252C"), ("#1B1C21", "#1F2026", "#25272E"),
        ("#1C1D22", "#202229", "#272A31"), ("#1D1E23", "#21232A", "#292C33"), ("#1D1E23", "#22242B", "#292C34"),
        ("#1C1D22", "#202229", "#272930"), ("#1B1C21", "#1F2026", "#24262D"), ("#191A1F", "#1D1E23", "#22242B"),
        ("#191A1F", "#1D1E23", "#22242B"))))
SKY_KEYS = ("top", "middle", "horizon")
SCENE_COLORS = {
    "settle": ("#F2F2F7", "#1D1E23"),          # the colour the sky settles into at its foot
    "atmosphereGlow": ("#FFC77A", "#FFC77A"),  # the warm glow at the top edge (drawn at 0.34)
    "atmosphereFoot": ("#DBBD8F", "#DBBD8F"),  # the deeper sand toward the bottom (drawn at 0.38)
}
# Two switches of the scene, both off unless a theme turns them on (a theme file may write any subset):
# `daySky` turns the day-cycle sky on when the theme is chosen (Colorful), `atmosphere` draws the warm glow at the top
# edge and the deeper foot (`atmosphereGlow`, `atmosphereFoot`) on a plain page.
SCENE_FLAGS = {"daySky": False, "atmosphere": False}
SCENE_KEYS = ("sky",) + tuple(SCENE_COLORS) + tuple(SCENE_FLAGS)
DEFAULT_CHROME = {
    "shadowTint": ("#5C3D1F", "#5C3D1F"),      # the warm card shadow (iOS `NoopVisualStyle.shadowTint`)
    "cardHighlight": ("#FFFFFF", "#FFFFFF"),   # a card's glass gradient, flat rim and top-lit rim
    "switchThumb": ("#FFFFFF", "#FFFFFF"),
    "segmentThumb": None,                      # white in light, the raised surface in dark
    "tabBarBorder": ("#000000", "#000000"),    # the floating tab bar's hairline (drawn at 0.10)
    "tileGloss": ("#FFFFFF", "#FFFFFF"),       # a menu tile's light from above (0.24 to 0)
    "tileEdge": ("#000000", "#000000"),        # a menu tile's hairline edge (0.08)
    "ringHighlight": ("#FFFFFF", "#FFFFFF"),   # the organic ring's lit edge in dark (0.18 to 0.53)
    "onAccentFixed": ("#FFFFFF", "#FFFFFF"),   # text and symbols on an accent fill that stay white in the older themes
    "tabToday": ("#007AFF", "#0A84FF"),        # Colorful's tab tints (iOS `ForgeColor.tabTint`)
    "tabSleep": ("#5856D6", "#7D7AFF"),
    "tabHealth": ("#13896B", "#3DDC97"),
    "tabOther": ("#0071A4", "#64D2FF"),
}
CHROME_KEYS = tuple(DEFAULT_CHROME)

# The data palette beside Charge, Effort and Rest (optional group, every key optional). A key a theme leaves out keeps
# what the code draws for the wearer's chart style (`StrandPalette`), so there is no default colour here: the older
# themes carry no `palette` and draw exactly as before. Colours with a fixed meaning across themes (the food
# macronutrients, heart-rate zones, the coloured ring style's traffic light, sleep stages, cycle phases) are not here.
PALETTE_KEYS = (
    "chargeLine", "effortLine", "restLine",            # the chart and tile colours of the three scores
    "ringEffort", "ringRest",                          # the living rings of Effort and Rest
    "chargeDepleted", "chargeLow", "chargeModerate", "chargePrimed", "chargePeak",  # Charge's ring per band
    "metricCyan", "metricPurple", "metricAmber", "metricRose",                      # the per-measure accents
)
# Three more optional palette keys, each optional within: `areas` (a screen area's chrome colour: `accent` for fills and
# symbols, `ink` for words on a card, `on` for text on the accent), `status` (`warning`, `alert`: the chrome of a
# notification dot or an off-normal hint; `good`: a verdict that something is as it should be, Charge's colour without it) and `chartRange` (the normal-range band behind a chart line). Left out, every
# call site keeps its own colour. Colours with a meaning (macronutrients, zones, stages, phases, the stress traffic
# light, good and bad status) are not areas.
PALETTE_AREAS = ("weight", "training", "nutrition", "stress", "energy", "insights", "cycle", "health")
AREA_KEYS = ("accent", "ink", "on")
STATUS_KEYS = ("warning", "alert", "good")
# `accentFill`: the accent and the food colour where they fill a shape (battery, day ring, bars) and carry no words.
PALETTE_GROUPS = ("areas", "status", "chartRange", "accentFill")
# How controls and menu symbols are drawn (optional group, every key optional; defaults are the drawing before themes).
CONTROL_OPTIONS = {"buttons": ("tinted", "filledPill"), "icons": ("tile", "plain", "colored"), "lines": ("page", "measure"),
                   "cards": ("surface", "tinted", "open")}
DEFAULT_CONTROLS = {"buttons": "tinted", "icons": "tile", "lines": "page", "cards": "surface"}
# A section's title (optional group, every key optional): the defaults are the bold title3 in primary text.
TEXT_STYLES = ("largeTitle", "title", "title2", "title3", "headline", "body", "callout", "subheadline", "footnote",
               "caption", "caption2")
TEXT_TONES = ("primary", "secondary", "tertiary")
DEFAULT_SECTION_LABEL = {"uppercase": False, "tracking": 0.0, "style": "title3", "role": "section", "tone": "primary"}
# A soft tinted wash at the top of a page (optional group): `color`, `height` (the share of the screen it reaches),
# `opacity` (the colour's strength at the top edge) and `tabs` (optional per-tab colours over `color`). Without the
# group a page draws no glow, as before themes.
GLOW_TABS = ("today", "training", "sleep", "health", "nutrition")
GLOW_KEYS = {"color", "height", "opacity", "tabs"}
# The tab bar's look (optional group, every key optional): the bar's fill and hairline opacity (null keeps the
# platform's own bar) and `contentFade`, how far above the bar a page fades into its canvas (0: no fade). The defaults
# are the bar as it was drawn before themes.
# `tint` is the open tab's colour and every tint that names a tab: `accent` (the theme's accent on every tab) or `areas`
# (each area its own colour, `chrome.tabSleep` and its neighbours: Colorful).
TAB_TINTS = ("accent", "areas")
DEFAULT_TAB_BAR = {"fillOpacity": None, "strokeOpacity": None, "contentFade": 0.0,
                   "tint": "accent"}

# How building blocks are drawn: five optional groups and one optional name, all added 2026-12-26 without a new schema
# version (an older app warns about an unknown key and draws on). Every default is the drawing before them, so a theme
# file without a group resolves to the same values as before.
#
# A group of plain keys is one table: key to (kind, default, options or limit). `choice` is one of the options,
# `optChoice` also null, `number` a number in the named limit, `optNumber` also null, `bool` true or false.
ROLE_GROUPS = {
    # Every chart (`ChartLook`, Kotlin `ForgeChart`). `line` is the main line in its data colour or in the text colour,
    # its newest point always in the data colour. `barRadius` null keeps each chart's own bar corners. `estimated` is
    # how an estimated stretch differs from a measured one: always by its shape, never by colour alone.
    "charts": {
        "line": ("choice", "data", ("data", "neutral")),
        "lineWidth": ("number", 2.5, "chartLineWidth"),
        "endPoint": ("bool", True, None),
        "gridWidth": ("number", 0.5, "chartGridWidth"),
        "rangeOpacity": ("number", 0.16, "chartRangeOpacity"),
        "pastOpacity": ("number", 0.4, "chartPastOpacity"),
        "barRadius": ("optNumber", None, "chartBarRadius"),
        "estimated": ("choice", "dashed", ("dashed", "dotted")),
    },
    # The main figure at the top of a page: the surface behind it, its weight (null: the figure role's) and its width.
    "header": {
        "surface": ("choice", "plain", ("plain", "card", "tint")),
        "figureWeight": ("optChoice", None, WEIGHTS),
        "figureWidth": ("choice", "standard", ("compressed", "condensed", "standard", "expanded")),
        # How Today sets the three scores until the wearer chooses for themselves (`ThemeHeaderScores`).
        "scores": ("choice", "rings", ("rings", "large", "bars", "sentence", "figures")),
    },
    # The top of the Sleep page: `standard` is each phone's own drawing from before the key.
    "night": {
        "top": ("choice", "standard", ("standard", "plain", "sky", "scene")),
    },
    # The one scale every pulse is coloured on (`StrandPalette.pulseColor`): the resting pulse, zone 3 and zone 5, the
    # zones between them mixed. Without all three it is the app's own scale from blue to red.
    "pulse": {
        "calm": ("optColour", None, None),
        "hot": ("optColour", None, None),
        "peak": ("optColour", None, None),
    },
    # The parts of a day's energy: resting, the everyday above it, all activity, and its halves movement and training.
    # Null keeps the app's own fire tones. Body age: a little younger, much younger, older; null keeps cyan to coral.
    "burn": {
        "resting": ("optColour", None, None),
        "everyday": ("optColour", None, None),
        "active": ("optColour", None, None),
        "movement": ("optColour", None, None),
        "training": ("optColour", None, None),
    },
    "age": {
        "young": ("optColour", None, None),
        "youngDeep": ("optColour", None, None),
        "old": ("optColour", None, None),
    },
    # Food and its three macronutrients, on rings, bars and words. Null keeps the app's own ember, violet, azure, yellow.
    "intake": {
        "food": ("optColour", None, None),
        "protein": ("optColour", None, None),
        "carbs": ("optColour", None, None),
        "fat": ("optColour", None, None),
    },
    # The line of the day page (`DayTrail`): the wearer's pulse from top to bottom, in the colours of `pulse`. `style` is
    # its material: a plain line, glowing ember, a thread of light or strokes across. `width` is its widest place, at the
    # highest pulse. `asleep` null is the colour of Rest.
    "trail": {
        "style": ("choice", "line", ("line", "ember", "thread", "strokes")),
        "width": ("number", 14, "trailWidth"),
        "glow": ("number", 0, "opacity"),
        "asleep": ("optColour", None, None),
    },
}
# The four sleep stages, in the order a night is drawn from top to bottom: neighbours here must be told apart.
# `colors` null keeps the chart style's; a set always names all four. `mark` tells stages apart without colour:
# `height` draws a strip's stages at four heights, `pattern` lays a pattern over them, `plain` neither.
SLEEP_STAGES = ("awake", "rem", "light", "deep")
STAGE_MARKS = ("plain", "height", "pattern")
DEFAULT_STAGE_MARK = "plain"
# Five steps from low to high for any measured value (`ThemeRating`), apart from the colours of the three rings.
RATING_STEPS = ("veryLow", "low", "middle", "high", "veryHigh")
DEFAULT_RATING = {
    "veryLow": ("#C2410C", "#FF8A5C"), "low": ("#A16207", "#F2B84B"), "middle": ("#5F6B7E", "#A7B0BE"),
    "high": ("#0E7490", "#4FC3D9"), "veryHigh": ("#1D4ED8", "#7FA8FF"),
}
# A scene is a renderer, which both phones have in code under one name, and the data of a place, one file in
# `SCENES_DIR`: the iPhone reads that file from its bundle, Android the byte copy `SCENE_ASSETS_DIR` holds. Several scenes
# may share a renderer. A renderer names every colour and number it reads, a number with its range; a scene file must
# carry exactly those. A theme names its background from the closed list of scene files and nothing else: no address, no
# picture, no code. `scene:test` is a plain two-tone sky that proves the slot.
SCENE_RENDERERS = {
    # A baked landscape (Scenery/<id>): its numbers live beside its maps, so the scene file carries none.
    "landscape": {"colors": (), "numbers": {}},
    # One view photographed in six lights (Scenery/<id>/<light>.heic), mixed by the time of day. `scrim` is how much of the
    # canvas lies over the top of the sky, so that the page's title reads against clouds.
    "photo": {"colors": (), "numbers": {"scrim": (0, 0.8)}},
    "glow": {
        "colors": ("sky", "ground"),
        "numbers": {"lightX": (0, 1), "lightY": (0, 1), "reach": (0.1, 3), "reachBreath": (0, 1), "strength": (0, 1),
                    "strengthBreath": (0, 1), "breathSeconds": (4, 120), "stillBlur": (0, 60)},
    },
}
SCENE_LIGHT_SIDES = ("left", "top", "right")
BACKGROUND_SCENES = tuple(sorted(p.stem for p in SCENES_DIR.glob("*.json")))
BACKGROUNDS = ("none", "gradient") + tuple(f"scene:{s}" for s in BACKGROUND_SCENES)
DEFAULT_BACKGROUND = "none"

# The ranges an imported theme is clamped to. A bundled theme must already lie inside them.
LIMITS = {
    "radius": (0.0, 32.0),
    "spacing": (0.0, 40.0),
    "tracking": (-2.0, 4.0),
    "borderWidth": (0.0, 4.0),
    "opacity": (0.0, 1.0),
    "ringThickness": (0.5, 2.0),
    "glowHeight": (0.1, 1.0),
    "contentFade": (0.0, 160.0),
    "titleScale": (1.0, 2.0),
    "unitScale": (0.3, 1.0),
    "figureScale": (0.8, 1.4),
    "chartLineWidth": (1.0, 5.0),
    "chartGridWidth": (0.0, 2.0),
    "chartRangeOpacity": (0.08, 0.5),
    "chartPastOpacity": (0.2, 1.0),
    "chartBarRadius": (0.0, 12.0),
    "trailWidth": (3.0, 28.0),
}

# What the code drew before themes existed. A role equal to its default keeps each call site's own weight.
DEFAULT_FONTS = {
    "figure": {"family": "system-rounded", "weight": "light"},
    "title": {"family": "system-rounded", "weight": "bold"},
    "section": {"family": "system", "weight": "bold"},
    "headline": {"family": "system", "weight": "semibold"},
    "body": {"family": "system", "weight": "regular"},
    "label": {"family": "system", "weight": "semibold"},
    "caption": {"family": "system", "weight": "regular"},
    "editorial": {"family": "system-serif", "weight": "regular"},
}

# The iPhone's Charge, Effort and Rest before themes existed (`ForgeColor` in StrandiOS/Forge/ForgeTheme.swift).
DEFAULT_DATA_COLORS = {
    "charge": ("#13896B", "#3DDC97"), "effort": ("#D45F28", "#FF8A3D"), "rest": ("#5B4DBF", "#A996FF"),
    "chargeInk": ("#0E5C4A", "#7FE3B4"), "effortInk": ("#8C3911", "#FFB07A"), "restInk": ("#3F3398", "#C2B5FB"),
}

# Bounds of the scalar values (one source for this validator and the core's `ThemeDocument`).
ID_LENGTH = (2, 32)            # an id: lower case letters, digits and '-', starting with a letter
NAME_MAX = 40                  # a theme's name, in characters (Unicode scalars)
FAMILY_MAX = 64                # a font family's name
SKY_FRAMES = (2, 24)           # keyframes of the day sky
FIGURE_WEIGHT_STEPS = (0, 2)   # typography.figureWeightStep
# An imported theme may leave out `schema` (read as SCHEMA_VERSION) and `order` (IMPORT_DEFAULT_ORDER); `order` is
# clamped into ORDER_RANGE. A key in IMPORT_NULLABLE may be left out and reads as null, as `JSONEncoder` writes a nil.
IMPORT_DEFAULT_ORDER = 100
ORDER_RANGE = (-1000000, 1000000)
IMPORT_OPTIONAL_TOP_KEYS = frozenset({"schema", "order"})
IMPORT_NULLABLE = {"colors": OPTIONAL_COLORS, "card": ("glass",), "ring": ("trackOpacity",)}
# The check every theme passes, one table for the generator (a bundled theme under a floor is refused) and for the
# core's `ThemeDocument` (an imported one is warned about it and accepted). Each row: the floor's name, the colour, the
# colour measured instead when the first is absent (an area without an ink writes its words in its accent), and what it
# stands on. `fills` is every fill text can stand on. Light and dark are measured separately.
CONTRAST_FLOORS = {"text": 4.5, "line": 3.0, "stages": 1.5}
CONTRAST_CHECKS = (
    *(("text", f"colors.{k}", "", "fills") for k in TEXT_COLORS),
    ("text", "colors.onAccent", "", "colors.accent"),
    ("line", "colors.accent", "", "colors.surface"),
    ("text", "chrome.onAccentFixed", "", "colors.accent"),
    *(("line", f"colors.{k}", "", "colors.surface") for k in ("charge", "effort", "rest")),
    *(("text", f"colors.{k}", "", "colors.surface") for k in ("chargeInk", "effortInk", "restInk")),
    *(("line", f"palette.{k}", "", "colors.surface") for k in PALETTE_KEYS),
    *(row for a in PALETTE_AREAS for row in (
        ("text", f"palette.areas.{a}.ink", f"palette.areas.{a}.accent", "colors.surface"),
        ("line", f"palette.areas.{a}.accent", "", "colors.surface"),
        ("text", f"palette.areas.{a}.on", "", f"palette.areas.{a}.accent"))),
    *(("text", f"palette.status.{k}", "", "colors.surface") for k in STATUS_KEYS),
    *(("line", f"rating.{k}", "", "colors.surface") for k in RATING_STEPS),
)
# What a bundled theme must reach beyond the table: its main text strongly, and its accent as words on a card.
BUNDLED_FLOORS = {"colors.primaryText": 12.0, "colors.accent": 4.5}
# The deepest nesting a theme file needs is 6 (palette.areas.weight.accent.light); the core refuses deeper input.
MAX_DEPTH = 16

HEX = re.compile(r"^#[0-9A-F]{6}([0-9A-F]{2})?$")
ID = re.compile(r"^[a-z][a-z0-9-]{%d,%d}$" % (ID_LENGTH[0] - 1, ID_LENGTH[1] - 1))

TOP_KEYS = {"schema", "id", "name", "order", "scheme", "colors", "fonts", "radii", "spacing", "card", "ring", "washes",
            "scene", "chrome", "palette", "controls", "sectionLabel", "pageGlow", "tabBar", "scriptFallbacks", "typography",
            "widgetSet", "charts", "sleepStages", "rating", "header", "night", "pulse", "burn", "age", "intake", "trail", "background"}
OPTIONAL_TOP_KEYS = {"typography", "washes", "scene", "chrome", "palette", "controls", "sectionLabel", "pageGlow", "tabBar",
                     "scriptFallbacks", "widgetSet", "charts", "sleepStages", "rating", "header", "night", "pulse", "burn", "age", "intake", "trail", "background"}
# The extra Today widget sets a theme can offer (`widgetSet`): a theme that names one makes that set's widgets
# available on Today while it is chosen. Placed widgets of a set stay stored under any other theme.
WIDGET_SETS = ("lumen", "forge")
# The scripts a bundled font covers, as `manifest.json` names them (`ThemeFontScript` in Swift). `scriptFallbacks`
# (optional) maps one of them to the bundled family a role draws in when the app language needs that script and the
# role's own family lacks it (Lumen: Cyrillic in Onest).
SCRIPTS = ("latin", "latin-ext", "cyrillic", "greek", "vietnamese")
# The scripts an app language needs beyond the basic Latin letters, by language code (the part before `-` or `_`,
# lower case). A language not listed needs Latin only. Swift `ThemeFontScript.required(forLanguage:)` and Kotlin
# `ThemeFontScripts.required` read this table from the generated files.
LANGUAGE_SCRIPTS = {
    "cyrillic": ("ru", "uk", "be", "bg", "sr", "mk", "kk", "ky", "mn", "tg"),
    "greek": ("el",),
    "vietnamese": ("vi",),
    "latin-ext": ("pl", "cs", "sk", "sl", "hr", "bs", "hu", "ro", "tr", "lv", "lt", "et", "mt", "eo", "cy", "az"),
}
CARD_KEYS = {"borderWidth", "borderOpacity", "shadow", "topHighlight", "glass"}
RING_KEYS = {"trackOpacity", "cap", "thickness", "style", "own", "kept"}
RING_OPTIONAL = frozenset({"style", "own", "kept"})
# The rings' own colours the editor keeps while they are switched off (`ring.kept`), in the editor's order.
KEPT_RINGS = ("charge", "effort", "rest")


class ThemeError(ValueError):
    pass


# ---------------------------------------------------------------------------
# Colour maths: the same as ChromeContrastTests (sRGB, alpha composited over an opaque fill, WCAG ratio)
# ---------------------------------------------------------------------------

def rgba(hex_text: str) -> tuple[float, float, float, float]:
    s = hex_text.lstrip("#")
    v = int(s, 16)
    if len(s) == 8:
        return ((v >> 24) & 0xFF) / 255.0, ((v >> 16) & 0xFF) / 255.0, ((v >> 8) & 0xFF) / 255.0, (v & 0xFF) / 255.0
    return ((v >> 16) & 0xFF) / 255.0, ((v >> 8) & 0xFF) / 255.0, (v & 0xFF) / 255.0, 1.0


def composite(fg: str, bg: str) -> tuple[float, float, float]:
    f = rgba(fg)
    b = rgba(bg)
    return tuple(f[3] * f[i] + (1 - f[3]) * b[i] for i in range(3))


def relative_luminance(c) -> float:
    def linear(v):
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return 0.2126 * linear(c[0]) + 0.7152 * linear(c[1]) + 0.0722 * linear(c[2])


def contrast_ratio(fg: str, bg: str) -> float:
    l1 = relative_luminance(composite(fg, bg))
    l2 = relative_luminance(rgba(bg)[:3])
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def _mix(base, toward, amount: float) -> str:
    """`base` (channels 0 to 1) with `amount` of `toward` laid over it, opaque; rounded as the core's `Contrast.mixHex`."""
    return "#" + "".join(format(int((x * (1 - amount) + y * amount) * 255 + 0.5), "02X") for x, y in zip(base, toward))


def suggest(fg: str, bg: str, floor: float) -> str:
    """The nearest colour to `fg` that reaches `floor` on `bg`: `fg` moved toward black or toward white in hundredths,
    whichever gets there first (black on a tie). Empty when neither does. The core's `Contrast.suggest` gives the same."""
    base = composite(fg, bg)
    for step in range(1, 101):
        for toward in ((0.0, 0.0, 0.0), (1.0, 1.0, 1.0)):
            candidate = _mix(base, toward, step / 100)
            if contrast_ratio(candidate, bg) >= floor:
                return candidate
    return ""


def measured(ratio: float) -> str:
    """A ratio with two decimals, cut rather than rounded, so a miss never reads as the value it missed."""
    return f"{int(ratio * 100) / 100:.2f}"


def _at(theme: dict, path: str, scheme: str):
    value = theme
    for key in path.split("."):
        value = value.get(key) if isinstance(value, dict) else None
        if value is None:
            return None
    return value[scheme]


def contrast_failures(theme: dict) -> list[str]:
    """Everything `CONTRAST_CHECKS` finds under its floor (`BUNDLED_FLOORS` where that is higher), and every two
    neighbouring sleep stages too close to tell apart. Each line names the colour, what was measured, what is wanted
    and what to change, in the words of the core's `ThemeIssue.advice`."""
    out = []
    for scheme in ("light", "dark"):
        surface = theme["colors"]["surface"][scheme]
        fills = [(name, theme["colors"][name][scheme]) for name in CHROME_COLORS[:5]]
        # A card under a glass gradient is lighter at its top than its plain fill: check text on the lit top too.
        glass = (theme.get("card") or {}).get("glass")
        if glass:
            lit = composite("#FFFFFF" + format(round(glass["top"] * 255), "02X"), surface)
            fills.append(("surfaceUnderGlass", "#" + "".join(format(round(v * 255), "02X") for v in lit)))
        seen = set()
        for kind, path, instead, against in CONTRAST_CHECKS:
            fg = _at(theme, path, scheme)
            if fg is None and instead:
                path, fg = instead, _at(theme, instead, scheme)
            on = fills if against == "fills" else [(against.split(".")[-1], _at(theme, against, scheme))]
            floor = max(CONTRAST_FLOORS[kind], BUNDLED_FLOORS.get(path, 0))
            for name, bg in on:
                if fg is None or bg is None or (path, name) in seen:
                    continue
                r = contrast_ratio(fg, bg)
                if r < floor:
                    seen.add((path, name))
                    out.append(f"{theme['id']}: " + contrast_advice(path, scheme, name, measured(r), num(floor), suggest(fg, bg, floor)))
        stages = theme.get("sleepStages") or {}
        if stages.get("colors") and stages["mark"] == DEFAULT_STAGE_MARK:
            for a, b in zip(SLEEP_STAGES, SLEEP_STAGES[1:]):
                r = contrast_ratio(stages["colors"][a][scheme], stages["colors"][b][scheme])
                if r < CONTRAST_FLOORS["stages"]:
                    out.append(f"{theme['id']}: " + stage_advice(a, b, scheme, measured(r), num(CONTRAST_FLOORS["stages"])))
    return out


def contrast_advice(path: str, scheme: str, fill: str, ratio: str, floor: str, hex_text: str) -> str:
    """One finding as a sentence that says what to change (Swift `ThemeIssue.advice`, `lowContrast`)."""
    fix = f", for example to {hex_text}" if hex_text else ""
    return (f"{path} on {fill} has a contrast of {ratio} in the {scheme} appearance and needs at least {floor}. "
            f"Change {path}.{scheme}{fix}.")


def stage_advice(a: str, b: str, scheme: str, ratio: str, floor: str) -> str:
    """Two sleep stages too close to tell apart (Swift `ThemeIssue.advice`, `stagesTooClose`)."""
    return (f"sleepStages.colors.{a} and sleepStages.colors.{b} have a contrast of {ratio} in the {scheme} appearance "
            f"and need at least {floor}. Make one of the two lighter or darker, or set sleepStages.mark to height or "
            "pattern.")


# ---------------------------------------------------------------------------
# Validation and clamping
# ---------------------------------------------------------------------------

def _pair(value, where: str) -> dict:
    """A colour is one hex for both appearances, or {"light": hex, "dark": hex}."""
    if isinstance(value, str):
        value = {"light": value, "dark": value}
    if not isinstance(value, dict) or set(value) != {"light", "dark"}:
        raise ThemeError(f"{where}: a colour is a hex string or {{\"light\", \"dark\"}}")
    out = {}
    for k in ("light", "dark"):
        v = value[k]
        if not isinstance(v, str) or not HEX.match(v.upper()):
            raise ThemeError(f"{where}.{k}: {v!r} is not #RRGGBB or #RRGGBBAA")
        out[k] = v.upper()
    return out


def _number(value, where: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ThemeError(f"{where}: {value!r} is not a number")
    return float(value)


def _keys(obj, expected: set, where: str, optional: set = frozenset()):
    if not isinstance(obj, dict):
        raise ThemeError(f"{where}: expected an object")
    missing = expected - optional - set(obj)
    extra = set(obj) - expected
    if missing:
        raise ThemeError(f"{where}: missing {sorted(missing)}")
    if extra:
        raise ThemeError(f"{where}: unknown {sorted(extra)}")


def clamp(value: float, limit: str) -> float:
    lo, hi = LIMITS[limit]
    return min(max(value, lo), hi)


def _short_radii(radii) -> bool:
    """Whether `radii` is the short form: it names `small`, and is not an older complete file that happens to."""
    return (isinstance(radii, dict) and RADIUS_SHORT_KEY in radii
            and ("sheet" in radii or not all(k in radii for k in RADII)))


def normalise(raw: dict, *, strict: bool = True) -> dict:
    """Validate one theme document and return it in canonical form. `strict` (bundled themes) rejects a number
    outside its range; otherwise (an import) the number is clamped into it."""
    _keys(raw, TOP_KEYS, "theme", optional=OPTIONAL_TOP_KEYS | (frozenset() if strict else IMPORT_OPTIONAL_TOP_KEYS))
    schema = raw.get("schema", SCHEMA_VERSION)
    if schema != SCHEMA_VERSION or isinstance(schema, bool):
        raise ThemeError(f"schema {schema!r}: only {SCHEMA_VERSION} is known")
    tid = raw["id"]
    if not isinstance(tid, str) or not ID.match(tid):
        raise ThemeError(f"id {tid!r}: lower case letters, digits and '-', {ID_LENGTH[0]} to {ID_LENGTH[1]} long")
    name = raw["name"]
    if not isinstance(name, str) or not name.strip() or len(name) > NAME_MAX:
        raise ThemeError(f"{tid}: name must be 1 to {NAME_MAX} characters")
    order = raw.get("order", IMPORT_DEFAULT_ORDER)
    if isinstance(order, bool) or not isinstance(order, int):
        raise ThemeError(f"{tid}: order must be an integer")
    if not strict:
        order = min(max(order, ORDER_RANGE[0]), ORDER_RANGE[1])
    if raw["scheme"] not in SCHEMES:
        raise ThemeError(f"{tid}: scheme must be one of {SCHEMES}")

    def ranged(value, limit, where):
        v = _number(value, where)
        c = clamp(v, limit)
        if strict and c != v:
            lo, hi = LIMITS[limit]
            raise ThemeError(f"{where}: {v} lies outside {lo} to {hi}")
        return c

    def nullable(group):
        return frozenset() if strict else frozenset(IMPORT_NULLABLE[group])

    _keys(raw["colors"], set(ALL_COLORS), f"{tid}.colors", optional=nullable("colors"))
    colors = {}
    for key in ALL_COLORS:
        value = raw["colors"].get(key)
        if key in OPTIONAL_COLORS and value is None:
            colors[key] = None
        else:
            colors[key] = _pair(value, f"{tid}.colors.{key}")
    if (colors["accent"] is None) != (colors["onAccent"] is None):
        raise ThemeError(f"{tid}: accent and onAccent are both set or both null")

    _keys(raw["fonts"], set(FONT_ROLES), f"{tid}.fonts")
    fonts = {}
    for role in FONT_ROLES:
        r = raw["fonts"][role]
        _keys(r, {"family", "weight"}, f"{tid}.fonts.{role}")
        family = r["family"]
        if not isinstance(family, str) or not family.strip() or len(family) > FAMILY_MAX:
            raise ThemeError(f"{tid}.fonts.{role}.family: 1 to {FAMILY_MAX} characters")
        if r["weight"] not in WEIGHTS:
            raise ThemeError(f"{tid}.fonts.{role}.weight: one of {WEIGHTS}")
        fonts[role] = {"family": family, "weight": r["weight"]}

    raw_radii = raw["radii"]
    if _short_radii(raw_radii):
        # The short form: the four named steps, every other corner its step's value unless the file writes it.
        _keys(raw_radii, set(ALL_RADII) | set(RADIUS_STEPS), f"{tid}.radii", optional=frozenset(ALL_RADII) - set(RADIUS_STEPS))
        step_of = {k: step for step, keys in RADIUS_STEPS.items() for k in keys}
        radii = {k: ranged(raw_radii.get(k, raw_radii[step_of[k]]), "radius", f"{tid}.radii.{k}") for k in ALL_RADII}
        ranged(raw_radii[RADIUS_SHORT_KEY], "radius", f"{tid}.radii.{RADIUS_SHORT_KEY}")
    else:
        _keys(raw_radii, set(ALL_RADII), f"{tid}.radii", optional=frozenset() if strict else frozenset(RADIUS_LADDER))
        radii = {k: ranged(raw_radii.get(k, RADIUS_LADDER.get(k)), "radius", f"{tid}.radii.{k}") for k in ALL_RADII}
    _keys(raw["spacing"], set(ALL_SPACING), f"{tid}.spacing",
          optional=frozenset() if strict else frozenset(SPACING_LADDER))
    spacing = {k: ranged(raw["spacing"].get(k, SPACING_LADDER.get(k)), "spacing", f"{tid}.spacing.{k}")
               for k in ALL_SPACING}

    card_raw = raw["card"]
    _keys(card_raw, CARD_KEYS, f"{tid}.card", optional=nullable("card"))
    for flag in ("shadow", "topHighlight"):
        if not isinstance(card_raw[flag], bool):
            raise ThemeError(f"{tid}.card.{flag}: true or false")
    glass = card_raw.get("glass")
    if glass is not None:
        _keys(glass, {"top", "bottom"}, f"{tid}.card.glass")
        glass = {k: ranged(glass[k], "opacity", f"{tid}.card.glass.{k}") for k in ("top", "bottom")}
    card = {"borderWidth": ranged(card_raw["borderWidth"], "borderWidth", f"{tid}.card.borderWidth"),
            "borderOpacity": ranged(card_raw["borderOpacity"], "opacity", f"{tid}.card.borderOpacity"),
            "shadow": card_raw["shadow"], "topHighlight": card_raw["topHighlight"], "glass": glass}

    ring_raw = raw["ring"]
    _keys(ring_raw, RING_KEYS, f"{tid}.ring", optional=nullable("ring") | RING_OPTIONAL)
    if ring_raw["cap"] not in RING_CAPS:
        raise ThemeError(f"{tid}.ring.cap: one of {RING_CAPS}")
    track = ring_raw.get("trackOpacity")
    ring = {"trackOpacity": None if track is None else ranged(track, "opacity", f"{tid}.ring.trackOpacity"),
            "cap": ring_raw["cap"],
            "thickness": ranged(ring_raw["thickness"], "ringThickness", f"{tid}.ring.thickness")}
    if ring_raw.get("style") is not None:
        if ring_raw["style"] not in RING_STYLES:
            raise ThemeError(f"{tid}.ring.style: one of {RING_STYLES}")
        ring["style"] = ring_raw["style"]
    if ring_raw.get("own") is not None:
        if not isinstance(ring_raw["own"], bool):
            raise ThemeError(f"{tid}.ring.own: true or false")
        ring["own"] = ring_raw["own"]
    if ring_raw.get("kept") is not None:
        _keys(ring_raw["kept"], set(KEPT_RINGS), f"{tid}.ring.kept")
        ring["kept"] = {k: _pair(ring_raw["kept"][k], f"{tid}.ring.kept.{k}") for k in KEPT_RINGS}

    washes = raw.get("washes")
    if washes is not None:
        _keys(washes, set(WASHES), f"{tid}.washes")
        washes = {k: _pair(washes[k], f"{tid}.washes.{k}") for k in WASHES}

    scene = raw.get("scene")
    if scene is not None:
        _keys(scene, set(SCENE_KEYS), f"{tid}.scene", optional=frozenset(SCENE_KEYS))
        out = {}
        if "sky" in scene:
            out["sky"] = _sky(scene["sky"], f"{tid}.scene.sky")
        for k in SCENE_COLORS:
            if k in scene:
                out[k] = _pair(scene[k], f"{tid}.scene.{k}")
        for k in SCENE_FLAGS:
            if k in scene:
                if not isinstance(scene[k], bool):
                    raise ThemeError(f"{tid}.scene.{k}: true or false")
                out[k] = scene[k]
        scene = out
    chrome = raw.get("chrome")
    if chrome is not None:
        _keys(chrome, set(CHROME_KEYS), f"{tid}.chrome", optional=frozenset(CHROME_KEYS))
        chrome = {k: _pair(chrome[k], f"{tid}.chrome.{k}") for k in CHROME_KEYS if k in chrome}

    palette = raw.get("palette")
    if palette is not None:
        every = set(PALETTE_KEYS) | set(PALETTE_GROUPS)
        _keys(palette, every, f"{tid}.palette", optional=frozenset(every))
        raw_palette = palette
        palette = {k: _pair(raw_palette[k], f"{tid}.palette.{k}") for k in PALETTE_KEYS if k in raw_palette}
        if "areas" in raw_palette:
            areas = raw_palette["areas"]
            _keys(areas, set(PALETTE_AREAS), f"{tid}.palette.areas", optional=frozenset(PALETTE_AREAS))
            out_areas = {}
            for a in PALETTE_AREAS:
                if a in areas:
                    _keys(areas[a], set(AREA_KEYS), f"{tid}.palette.areas.{a}", optional=frozenset(AREA_KEYS))
                    out_areas[a] = {k: _pair(areas[a][k], f"{tid}.palette.areas.{a}.{k}")
                                    for k in AREA_KEYS if k in areas[a]}
            palette["areas"] = out_areas
        if "status" in raw_palette:
            status = raw_palette["status"]
            _keys(status, set(STATUS_KEYS), f"{tid}.palette.status", optional=frozenset(STATUS_KEYS))
            palette["status"] = {k: _pair(status[k], f"{tid}.palette.status.{k}") for k in STATUS_KEYS if k in status}
        for key in ("chartRange", "accentFill"):
            if key in raw_palette:
                palette[key] = _pair(raw_palette[key], f"{tid}.palette.{key}")
    controls = raw.get("controls")
    if controls is not None:
        _keys(controls, set(CONTROL_OPTIONS), f"{tid}.controls", optional=frozenset(CONTROL_OPTIONS))
        for k, v in controls.items():
            if v not in CONTROL_OPTIONS[k]:
                raise ThemeError(f"{tid}.controls.{k}: one of {CONTROL_OPTIONS[k]}")
        controls = {**DEFAULT_CONTROLS, **controls}
    section_label = raw.get("sectionLabel")
    if section_label is not None:
        _keys(section_label, set(DEFAULT_SECTION_LABEL), f"{tid}.sectionLabel",
              optional=frozenset(DEFAULT_SECTION_LABEL))
        sl = {**DEFAULT_SECTION_LABEL, **section_label}
        if not isinstance(sl["uppercase"], bool):
            raise ThemeError(f"{tid}.sectionLabel.uppercase: true or false")
        if sl["style"] not in TEXT_STYLES:
            raise ThemeError(f"{tid}.sectionLabel.style: one of {TEXT_STYLES}")
        if sl["role"] not in FONT_ROLES:
            raise ThemeError(f"{tid}.sectionLabel.role: one of {FONT_ROLES}")
        if sl["tone"] not in TEXT_TONES:
            raise ThemeError(f"{tid}.sectionLabel.tone: one of {TEXT_TONES}")
        sl["tracking"] = ranged(sl["tracking"], "tracking", f"{tid}.sectionLabel.tracking")
        section_label = sl

    page_glow = raw.get("pageGlow")
    if page_glow is not None:
        _keys(page_glow, GLOW_KEYS, f"{tid}.pageGlow", optional=frozenset({"tabs"}))
        tabs = page_glow.get("tabs") or {}
        _keys(tabs, set(GLOW_TABS), f"{tid}.pageGlow.tabs", optional=frozenset(GLOW_TABS))
        page_glow = {"color": _pair(page_glow["color"], f"{tid}.pageGlow.color"),
                     "height": ranged(page_glow["height"], "glowHeight", f"{tid}.pageGlow.height"),
                     "opacity": ranged(page_glow["opacity"], "opacity", f"{tid}.pageGlow.opacity"),
                     "tabs": {k: _pair(tabs[k], f"{tid}.pageGlow.tabs.{k}") for k in GLOW_TABS if k in tabs}}
    tab_bar = raw.get("tabBar")
    if tab_bar is not None:
        _keys(tab_bar, set(DEFAULT_TAB_BAR), f"{tid}.tabBar", optional=frozenset(DEFAULT_TAB_BAR))
        tb = {**DEFAULT_TAB_BAR, **tab_bar}
        for k in ("fillOpacity", "strokeOpacity"):
            if tb[k] is not None:
                tb[k] = ranged(tb[k], "opacity", f"{tid}.tabBar.{k}")
        if tb["tint"] not in TAB_TINTS:
            raise ThemeError(f"{tid}.tabBar.tint: one of {TAB_TINTS}")
        tb["contentFade"] = ranged(tb["contentFade"], "contentFade", f"{tid}.tabBar.contentFade")
        tab_bar = tb

    fallbacks = raw.get("scriptFallbacks")
    if fallbacks is not None:
        if not isinstance(fallbacks, dict) or not fallbacks:
            raise ThemeError(f"{tid}.scriptFallbacks: an object of script to family, not empty")
        for script, family in fallbacks.items():
            if script not in SCRIPTS:
                raise ThemeError(f"{tid}.scriptFallbacks: {script!r} is not one of {SCRIPTS}")
            if not isinstance(family, str) or not family.strip() or len(family) > FAMILY_MAX:
                raise ThemeError(f"{tid}.scriptFallbacks.{script}: a family name of 1 to {FAMILY_MAX} characters")
        fallbacks = {k: fallbacks[k] for k in SCRIPTS if k in fallbacks}

    widget_set = raw.get("widgetSet")
    if widget_set is not None and widget_set not in WIDGET_SETS:
        raise ThemeError(f"{tid}.widgetSet: null or one of {WIDGET_SETS}")

    typography = raw.get("typography")
    if typography is not None:
        _keys(typography, set(DEFAULT_TYPOGRAPHY), f"{tid}.typography", optional=frozenset(DEFAULT_TYPOGRAPHY))
        ty = {**DEFAULT_TYPOGRAPHY, **typography}
        ty["headerTitleScale"] = ranged(ty["headerTitleScale"], "titleScale", f"{tid}.typography.headerTitleScale")
        if ty["unitScale"] is not None:
            ty["unitScale"] = ranged(ty["unitScale"], "unitScale", f"{tid}.typography.unitScale")
        if ty["unitWeight"] is not None and ty["unitWeight"] not in WEIGHTS:
            raise ThemeError(f"{tid}.typography.unitWeight: null or one of {WEIGHTS}")
        if ty["unitTone"] is not None and ty["unitTone"] not in TEXT_TONES:
            raise ThemeError(f"{tid}.typography.unitTone: null or one of {TEXT_TONES}")
        step = ty["figureWeightStep"]
        lo, hi = FIGURE_WEIGHT_STEPS
        if isinstance(step, bool) or not isinstance(step, int) or not lo <= step <= hi:
            raise ThemeError(f"{tid}.typography.figureWeightStep: an integer from {lo} to {hi}")
        ty["figureScale"] = ranged(ty["figureScale"], "figureScale", f"{tid}.typography.figureScale")
        typography = ty

    def role_group(group):
        value = raw.get(group)
        if value is None:
            return None
        table, where = ROLE_GROUPS[group], f"{tid}.{group}"
        _keys(value, set(table), where, optional=frozenset(table))
        out = {}
        for k, (kind, default, rule) in table.items():
            v = value.get(k, default)
            if v is None and kind.startswith("opt"):
                out[k] = None
            elif kind == "bool":
                if not isinstance(v, bool):
                    raise ThemeError(f"{where}.{k}: true or false")
                out[k] = v
            elif kind == "optColour":
                out[k] = _pair(v, f"{where}.{k}")
            elif kind in ("number", "optNumber"):
                out[k] = ranged(v, rule, f"{where}.{k}")
            else:
                if v not in rule:
                    raise ThemeError(f"{where}.{k}: one of {rule}")
                out[k] = v
        return out

    stages = raw.get("sleepStages")
    if stages is not None:
        _keys(stages, {"colors", "mark"}, f"{tid}.sleepStages", optional=frozenset({"colors", "mark"}))
        stage_colors = stages.get("colors")
        if stage_colors is not None:
            _keys(stage_colors, set(SLEEP_STAGES), f"{tid}.sleepStages.colors")
            stage_colors = {k: _pair(stage_colors[k], f"{tid}.sleepStages.colors.{k}") for k in SLEEP_STAGES}
        mark = stages.get("mark", DEFAULT_STAGE_MARK)
        if mark not in STAGE_MARKS:
            raise ThemeError(f"{tid}.sleepStages.mark: one of {STAGE_MARKS}")
        stages = {"colors": stage_colors, "mark": mark}

    rating = raw.get("rating")
    if rating is not None:
        _keys(rating, set(RATING_STEPS), f"{tid}.rating")
        rating = {k: _pair(rating[k], f"{tid}.rating.{k}") for k in RATING_STEPS}

    background = raw.get("background")
    if background is not None:
        if not isinstance(background, str):
            raise ThemeError(f"{tid}.background: one of {BACKGROUNDS}")
        if background not in BACKGROUNDS:
            if strict:
                raise ThemeError(f"{tid}.background: one of {BACKGROUNDS}")
            background = None   # an import from a newer app draws without the scene this one lacks

    return {"id": tid, "name": name, "order": order, "scheme": raw["scheme"], "colors": colors, "fonts": fonts,
            "radii": radii, "spacing": spacing, "card": card, "ring": ring, "washes": washes,
            "scene": scene, "chrome": chrome, "palette": palette, "controls": controls, "sectionLabel": section_label,
            "pageGlow": page_glow, "tabBar": tab_bar, "scriptFallbacks": fallbacks,
            "typography": typography, "widgetSet": widget_set, "charts": role_group("charts"), "sleepStages": stages,
            "rating": rating, "header": role_group("header"), "night": role_group("night"), "pulse": role_group("pulse"), "burn": role_group("burn"), "age": role_group("age"), "intake": role_group("intake"), "trail": role_group("trail"), "background": background}


def _sky(value, where: str) -> list:
    """The time-of-day sky: 2 to 24 keyframes, hours rising from 0 to 24, each with a top, middle and horizon."""
    if not isinstance(value, list) or not SKY_FRAMES[0] <= len(value) <= SKY_FRAMES[1]:
        raise ThemeError(f"{where}: a list of {SKY_FRAMES[0]} to {SKY_FRAMES[1]} keyframes")
    out = []
    for i, frame in enumerate(value):
        _keys(frame, {"hour", *SKY_KEYS}, f"{where}[{i}]")
        hour = _number(frame["hour"], f"{where}[{i}].hour")
        if out and hour <= out[-1]["hour"]:
            raise ThemeError(f"{where}[{i}].hour: hours must rise")
        out.append({"hour": hour, **{k: _pair(frame[k], f"{where}[{i}].{k}") for k in SKY_KEYS}})
    if out[0]["hour"] != 0 or out[-1]["hour"] != 24:
        raise ThemeError(f"{where}: the first keyframe is hour 0 and the last hour 24")
    return out


def scene_text(path: Path) -> str:
    """A scene file's text, after checking it against its renderer; the Android copy is this text byte for byte."""
    text = path.read_text(encoding="utf-8")
    raw, where = json.loads(text), path.name
    _keys(raw, {"schema", "id", "renderer", "light", "place"}, where)
    if raw["schema"] != SCHEMA_VERSION or raw["id"] != path.stem or not ID.match(str(raw["id"])):
        raise ThemeError(f"{where}: schema {SCHEMA_VERSION} and the file's name as id")
    if raw["renderer"] not in SCENE_RENDERERS:
        raise ThemeError(f"{where}.renderer: one of {tuple(SCENE_RENDERERS)}")
    needs = SCENE_RENDERERS[raw["renderer"]]
    _keys(raw["light"], {"color", "side"}, f"{where}.light")
    _pair(raw["light"]["color"], f"{where}.light.color")
    if raw["light"]["side"] not in SCENE_LIGHT_SIDES:
        raise ThemeError(f"{where}.light.side: one of {SCENE_LIGHT_SIDES}")
    _keys(raw["place"], {"colors", "numbers"}, f"{where}.place")
    _keys(raw["place"]["colors"], set(needs["colors"]), f"{where}.place.colors")
    _keys(raw["place"]["numbers"], set(needs["numbers"]), f"{where}.place.numbers")
    for k in needs["colors"]:
        pair = raw["place"]["colors"][k]
        _pair(pair, f"{where}.place.colors.{k}")
        if not isinstance(pair, dict):   # the phones read `{light, dark}` only
            raise ThemeError(f"{where}.place.colors.{k}: light and dark")
    for k, (low, high) in needs["numbers"].items():
        if not low <= _number(raw["place"]["numbers"][k], f"{where}.place.numbers.{k}") <= high:
            raise ThemeError(f"{where}.place.numbers.{k}: {num(low)} to {num(high)}")
    return text


def scene_needs() -> dict[str, list[str]]:
    """Every value a renderer reads, by name, for the tests that hold both phones' renderers to one list."""
    return {r: sorted([*needs["colors"], *needs["numbers"]]) for r, needs in SCENE_RENDERERS.items()}


def default_scene() -> dict:
    """The scene defaults in normalised form, as a theme file would carry them."""
    sky = [{"hour": float(f["hour"]), **{k: {"light": f[k][0], "dark": f[k][1]} for k in SKY_KEYS}} for f in DEFAULT_SKY]
    return {"sky": sky, **{k: {"light": v[0], "dark": v[1]} for k, v in SCENE_COLORS.items()}}


def default_chrome() -> dict:
    return {k: {"light": v[0], "dark": v[1]} for k, v in DEFAULT_CHROME.items() if v is not None}


def data_colors_are_default(theme: dict) -> bool:
    return all((theme["colors"][k]["light"], theme["colors"][k]["dark"]) == v for k, v in DEFAULT_DATA_COLORS.items())


def unbundled_fonts(themes: list[dict]) -> list[str]:
    """Every `theme/role: family` that names neither a system face nor a family of the bundled fonts' manifest."""
    import gen_font_assets
    families = gen_font_assets.load_manifest(hashes=False)
    return gen_font_assets.unbundled_theme_families(themes, families)


def script_fallback_failures(themes: list[dict], families: list[dict] | None = None) -> list[str]:
    """Every `theme/scriptFallbacks.script: family` whose family is not bundled or does not cover that script by the
    bundled fonts' manifest."""
    if families is None:
        import gen_font_assets
        families = gen_font_assets.load_manifest(hashes=False)
    by_name = {f["family"]: f for f in families}
    out = []
    for t in themes:
        for script, family in (t.get("scriptFallbacks") or {}).items():
            entry = by_name.get(family)
            if entry is None:
                out.append(f"{t['id']}/scriptFallbacks.{script}: {family} is not bundled")
            elif script not in entry["scripts"]:
                out.append(f"{t['id']}/scriptFallbacks.{script}: {family} does not cover {script}")
    return out


def load_themes(directory: Path = THEMES_DIR) -> list[dict]:
    themes = []
    for path in sorted(directory.glob("*.json")):
        try:
            raw = json.loads(path.read_text(encoding="utf-8"))
            theme = normalise(raw, strict=True)
        except (ThemeError, json.JSONDecodeError) as e:
            raise ThemeError(f"{path.name}: {e}") from e
        if path.stem != theme["id"]:
            raise ThemeError(f"{path.name}: the file name must be the id ({theme['id']}.json)")
        failures = contrast_failures(theme)
        if failures:
            raise ThemeError(f"{path.name}: colours too close to read\n  " + "\n  ".join(failures))
        themes.append(theme)
    ids = [t["id"] for t in themes]
    unbundled = unbundled_fonts(themes)
    if unbundled:
        raise ThemeError("fonts that are neither a system face nor bundled (Resources/Fonts/Bundled/manifest.json):\n  "
                         + "\n  ".join(unbundled))
    fallback_failures = script_fallback_failures(themes)
    if fallback_failures:
        raise ThemeError("script fallbacks that are not a bundled family covering the script:\n  "
                         + "\n  ".join(fallback_failures))
    if len(set(ids)) != len(ids):
        raise ThemeError("two themes share an id")
    if FALLBACK_ID not in ids:
        raise ThemeError(f"the fallback theme {FALLBACK_ID}.json is missing")
    themes.sort(key=lambda t: (t["order"], t["id"]))
    return themes


# ---------------------------------------------------------------------------
# Emitters
# ---------------------------------------------------------------------------

def num(v: float) -> str:
    """One fixed spelling for every number: integers without a point, others in their shortest repr."""
    v = float(v)
    return str(int(v)) if v.is_integer() else repr(v)


def ident(theme_id: str) -> str:
    parts = theme_id.split("-")
    return parts[0] + "".join(p.capitalize() for p in parts[1:])


def kotlin_ident(theme_id: str) -> str:
    return ident(theme_id)


def swift_string(s: str) -> str:
    return json.dumps(s, ensure_ascii=False)


def kotlin_string(s: str) -> str:
    return json.dumps(s, ensure_ascii=False).replace("$", "\\$")


HEADER = "GENERATED by Tools/gen_themes.py from Packages/StrandDesign/Themes/*.json. Do not edit; run the script."


# The Swift and Kotlin types of the role groups, and the enum behind each `choice` key.
ROLE_TYPES = {"charts": "ThemeCharts", "header": "ThemeHeader", "night": "ThemeNight", "pulse": "ThemePulse", "burn": "ThemeBurn", "age": "ThemeAge", "intake": "ThemeIntake", "trail": "ThemeTrail"}
ROLE_ENUMS = {("charts", "line"): "ThemeLineInk", ("charts", "estimated"): "ThemeEstimateMark",
              ("header", "surface"): "ThemeHeaderSurface", ("header", "figureWeight"): "ThemeFontWeight",
              ("header", "figureWidth"): "ThemeFigureWidth", ("header", "scores"): "ThemeHeaderScores", ("night", "top"): "ThemeNightTop",
              ("trail", "style"): "ThemeTrailStyle"}


def swift_role(group: str, key: str, value) -> str:
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, dict):
        return f'.init(light: "{value["light"]}", dark: "{value["dark"]}")'
    return f".{value}" if isinstance(value, str) else num(value)


def argb(h: str) -> str:
    s = h.lstrip("#")
    a = s[6:8] if len(s) == 8 else "FF"
    # A value that fits an Int (alpha under 0x80) is an Int literal in Kotlin; ForgeColor holds Longs.
    return f"0x{a}{s[:6]}" + ("L" if int(a, 16) < 0x80 else "")


def kotlin_role(group: str, key: str, value) -> str:
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, dict):
        return f"ForgeColor({argb(value['light'])}, {argb(value['dark'])})"
    if isinstance(value, str):
        return f"{ROLE_ENUMS[(group, key)]}.{constant(value)}"
    return f"{num(value)}f"


def emit_swift(themes: list[dict]) -> str:
    def pair(p):
        return f'.init(light: "{p["light"]}", dark: "{p["dark"]}")'

    def opt_pair(p):
        return "nil" if p is None else pair(p)

    def role(r):
        return f'.init(family: {swift_string(r["family"])}, weight: .{r["weight"]})'

    def theme(t):
        c = t["colors"]
        colors = ",\n".join(
            f"                {k}: {opt_pair(c[k]) if k in OPTIONAL_COLORS else pair(c[k])}" for k in ALL_COLORS)
        fonts = ",\n".join(f"                {r}: {role(t['fonts'][r])}" for r in FONT_ROLES)
        radii = ", ".join(f"{k}: {num(t['radii'][k])}" for k in ALL_RADII)
        spacing = ", ".join(f"{k}: {num(t['spacing'][k])}" for k in ALL_SPACING)
        card = t["card"]
        glass = "nil" if card["glass"] is None else \
            f'.init(top: {num(card["glass"]["top"])}, bottom: {num(card["glass"]["bottom"])})'
        ring = t["ring"]
        track = "nil" if ring["trackOpacity"] is None else num(ring["trackOpacity"])
        washes = "nil" if t["washes"] is None else \
            "ThemeWashes(\n" + ",\n".join(f"            {k}: {pair(t['washes'][k])}" for k in WASHES) + ")"
        groups = ""
        if t["scene"] is not None:
            groups += f",\n        scene: {scene(t['scene'], '            ')}"
        if t["chrome"] is not None:
            groups += f",\n        chrome: {chrome(t['chrome'], '            ')}"
        if t.get("palette") is not None:
            pal = t["palette"]
            args = [f"            {k}: {pair(pal[k])}" for k in PALETTE_KEYS if k in pal]
            if "areas" in pal:
                areas = ",\n".join(
                    f"                {a}: ThemeAreaColor(" + ", ".join(
                        f"{k}: {pair(pal['areas'][a][k])}" for k in AREA_KEYS if k in pal["areas"][a]) + ")"
                    for a in PALETTE_AREAS if a in pal["areas"])
                args.append(f"            areas: ThemeAreas(\n{areas})")
            if "status" in pal:
                args.append("            status: ThemeStatusColors(" + ", ".join(
                    f"{k}: {pair(pal['status'][k])}" for k in STATUS_KEYS if k in pal["status"]) + ")")
            for key in ("chartRange", "accentFill"):
                if key in pal:
                    args.append(f"            {key}: {pair(pal[key])}")
            groups += ",\n        palette: ThemePalette(\n" + ",\n".join(args) + ")"
        if t.get("controls") is not None:
            groups += (f",\n        controls: ThemeControls(buttons: .{t['controls']['buttons']}, "
                       f"icons: .{t['controls']['icons']}, lines: .{t['controls']['lines']}, cards: .{t['controls']['cards']})")
        if t.get("sectionLabel") is not None:
            sl = t["sectionLabel"]
            groups += (f",\n        sectionLabel: ThemeSectionLabel(uppercase: {'true' if sl['uppercase'] else 'false'}, "
                       f"tracking: {num(sl['tracking'])}, style: .{sl['style']}, role: .{sl['role']}, tone: .{sl['tone']})")
        if t.get("pageGlow") is not None:
            g = t["pageGlow"]
            tabs = ", ".join(f"{k}: {pair(g['tabs'][k])}" for k in GLOW_TABS if k in g["tabs"])
            groups += (f",\n        pageGlow: ThemePageGlow(color: {pair(g['color'])}, height: {num(g['height'])}, "
                       f"opacity: {num(g['opacity'])}, tabs: ThemePageGlowTabs({tabs}))")
        if t.get("tabBar") is not None:
            tb = t["tabBar"]

            def opt(v):
                return "nil" if v is None else num(v)
            groups += (f",\n        tabBar: ThemeTabBar(fillOpacity: {opt(tb['fillOpacity'])}, "
                       f"strokeOpacity: {opt(tb['strokeOpacity'])}, "
                       f"contentFade: {num(tb['contentFade'])}, tint: .{tb['tint']})")
        if t.get("scriptFallbacks"):
            groups += (",\n        scriptFallbacks: [" + ", ".join(
                f"{swift_string(k)}: {swift_string(v)}" for k, v in t["scriptFallbacks"].items()) + "]")
        if t.get("typography") is not None:
            ty = t["typography"]

            def sopt(v, enum=False):
                return "nil" if v is None else (f".{v}" if enum else num(v))
            groups += (f",\n        typography: ThemeTypography(headerTitleScale: {num(ty['headerTitleScale'])}, "
                       f"unitScale: {sopt(ty['unitScale'])}, unitWeight: {sopt(ty['unitWeight'], True)}, "
                       f"unitTone: {sopt(ty['unitTone'], True)}, figureWeightStep: {ty['figureWeightStep']}, "
                       f"figureScale: {num(ty['figureScale'])})")
        if t.get("widgetSet") is not None:
            groups += f",\n        widgetSet: {swift_string(t['widgetSet'])}"
        for group in ROLE_GROUPS:
            if group == "header" and t.get("sleepStages") is not None:
                st = t["sleepStages"]
                colors_arg = "nil" if st["colors"] is None else "ThemeStageColors(" + ", ".join(
                    f"{k}: {pair(st['colors'][k])}" for k in SLEEP_STAGES) + ")"
                groups += f",\n        sleepStages: ThemeSleepStages(colors: {colors_arg}, mark: .{st['mark']})"
            if group == "header" and t.get("rating") is not None:
                groups += ",\n        rating: ThemeRating(" + ", ".join(f"{k}: {pair(t['rating'][k])}" for k in RATING_STEPS) + ")"
            if t.get(group) is not None:
                groups += (f",\n        {group}: {ROLE_TYPES[group]}("
                           + ", ".join(f"{k}: {swift_role(group, k, v)}" for k, v in t[group].items()) + ")")
        if t.get("background") is not None:
            groups += f",\n        background: {swift_string(t['background'])}"
        return (f"    public static let {ident(t['id'])} = Theme(\n"
                f"        id: {swift_string(t['id'])}, name: {swift_string(t['name'])}, scheme: .{t['scheme']},\n"
                f"        colors: ThemeColors(\n{colors}),\n"
                f"        fonts: ThemeFontSet(\n{fonts}),\n"
                f"        radii: ThemeRadii({radii}),\n"
                f"        spacing: ThemeSpacing({spacing}),\n"
                f"        card: ThemeCardStyle(borderWidth: {num(card['borderWidth'])}, borderOpacity: {num(card['borderOpacity'])}, "
                f"shadow: {'true' if card['shadow'] else 'false'}, topHighlight: {'true' if card['topHighlight'] else 'false'}, "
                f"glass: {glass}),\n"
                f"        ring: ThemeRingStyle(trackOpacity: {track}, cap: .{ring['cap']}, thickness: {num(ring['thickness'])}"
                + (f", style: .{ring['style']}" if "style" in ring else "") + "),\n"
                f"        washes: {washes}{groups})\n")

    def keyframe(f):
        return (f"ThemeSkyKeyframe(hour: {num(f['hour'])}, top: {pair(f['top'])}, middle: {pair(f['middle'])}, "
                f"horizon: {pair(f['horizon'])})")

    def scene(sc, pad):
        args = []
        if "sky" in sc:
            args.append(f"{pad}sky: [\n" + ",\n".join(f"{pad}    {keyframe(f)}" for f in sc["sky"]) + "]")
        args.extend(f"{pad}{k}: {pair(sc[k])}" for k in SCENE_COLORS if k in sc)
        args.extend(f"{pad}{k}: {'true' if sc[k] else 'false'}" for k in SCENE_FLAGS if k in sc)
        return "ThemeScene(\n" + ",\n".join(args) + ")"

    def chrome(ch, pad):
        return "ThemeChrome(\n" + ",\n".join(f"{pad}{k}: {pair(ch[k])}" for k in CHROME_KEYS if k in ch) + ")"

    defaults = ",\n".join(f"        {r}: {role(DEFAULT_FONTS[r])}" for r in FONT_ROLES)
    limits = "\n".join(f"    public static let {k}: ClosedRange<Double> = {num(lo)}...{num(hi)}" for k, (lo, hi) in LIMITS.items())
    out = [f"// {HEADER}\n", "\n", "import Foundation\n", "\n",
           "/// Every bundled theme, in picker order. `ThemeStore` is the way in; this table is data only.\n",
           "public enum ThemeCatalog {\n",
           f"    /// The theme an unknown or missing stored id resolves to.\n",
           f"    public static let fallbackId = {swift_string(FALLBACK_ID)}\n",
           "    public static let all: [Theme] = [" + ", ".join(ident(t["id"]) for t in themes) + "]\n", "\n",
           "    /// The fonts the code drew before themes existed. A role equal to its default keeps each call site's\n",
           "    /// own weight; a changed role sets family and weight for every use of it.\n",
           "    public static let defaultFonts = ThemeFontSet(\n", defaults, ")\n", "\n",
           "    /// The scene and chrome colours the screens drew before themes; a key a theme leaves out takes these.\n",
           f"    public static let defaultScene = {scene(default_scene(), '        ')}\n",
           f"    public static let defaultChrome = {chrome(default_chrome(), '        ')}\n", "\n"]
    out.extend(theme(t) + "\n" for t in themes)
    out[-1] = out[-1].rstrip("\n") + "\n"
    out.append("}\n\n")
    out.append("/// The ranges an imported theme's numbers are clamped to.\n")
    out.append("public enum ThemeLimits {\n" + limits + "\n}\n\n")
    out.append(swift_defaults())
    return "".join(out)


def emit_kotlin(themes: list[dict]) -> str:

    def pair(p):
        return f"ForgeColor({argb(p['light'])}, {argb(p['dark'])})"

    def opt_pair(p):
        return "null" if p is None else pair(p)

    # Families as named constants: a string literal after `title =` or `label =` reads to the i18n audit as copy.
    families = sorted({t["fonts"][r]["family"] for t in themes for r in FONT_ROLES} | {v["family"] for v in DEFAULT_FONTS.values()}
                      | {f for t in themes for f in (t.get("scriptFallbacks") or {}).values()})

    def family_const(family: str) -> str:
        return "FAMILY_" + re.sub(r"[^A-Za-z0-9]+", "_", family).strip("_").upper()

    def role(r):
        return f'ThemeFontRole({family_const(r["family"])}, ThemeFontWeight.{WEIGHT_ENUM[r["weight"]]})'

    def theme(t):
        c = t["colors"]
        colors = ",\n".join(
            f"            {k} = {opt_pair(c[k]) if k in OPTIONAL_COLORS else pair(c[k])}" for k in ALL_COLORS)
        fonts = ",\n".join(f"            {r} = {role(t['fonts'][r])}" for r in FONT_ROLES)
        radii = ", ".join(f"{k} = {num(t['radii'][k])}f" for k in ALL_RADII)
        spacing = ", ".join(f"{k} = {num(t['spacing'][k])}f" for k in ALL_SPACING)
        card = t["card"]
        glass = "null" if card["glass"] is None else \
            f'ThemeGlass({num(card["glass"]["top"])}f, {num(card["glass"]["bottom"])}f)'
        ring = t["ring"]
        track = "null" if ring["trackOpacity"] is None else f"{num(ring['trackOpacity'])}f"
        washes = "null" if t["washes"] is None else \
            "ThemeWashes(\n" + "".join(f"            {k} = {pair(t['washes'][k])},\n" for k in WASHES) + "        )"
        groups = ""
        if t["scene"] is not None:
            groups += f"        scene = {scene(t['scene'], '            ', '        ')},\n"
        if t["chrome"] is not None:
            groups += f"        chrome = {chrome(t['chrome'], '            ', '        ')},\n"
        if t.get("palette") is not None:
            pal = t["palette"]
            body = "".join(f"            {k} = {pair(pal[k])},\n" for k in PALETTE_KEYS if k in pal)
            if "areas" in pal:
                body += "            areas = ThemeAreas(\n" + "".join(
                    f"                {a} = ThemeAreaColor(" + ", ".join(
                        f"{k} = {pair(pal['areas'][a][k])}" for k in AREA_KEYS if k in pal["areas"][a]) + "),\n"
                    for a in PALETTE_AREAS if a in pal["areas"]) + "            ),\n"
            if "status" in pal:
                body += "            status = ThemeStatusColors(" + ", ".join(
                    f"{k} = {pair(pal['status'][k])}" for k in STATUS_KEYS if k in pal["status"]) + "),\n"
            for key in ("chartRange", "accentFill"):
                if key in pal:
                    body += f"            {key} = {pair(pal[key])},\n"
            groups += "        palette = ThemePalette(\n" + body + "        ),\n"
        if t.get("controls") is not None:
            groups += (f"        controls = ThemeControls(buttons = ThemeButtonFill.{CONTROL_ENUM[t['controls']['buttons']]}, "
                       f"icons = ThemeIconStyle.{CONTROL_ENUM[t['controls']['icons']]}, "
                       f"lines = ThemeLineColor.{CONTROL_ENUM[t['controls']['lines']]}, "
                       f"cards = ThemeCardTint.{CONTROL_ENUM[t['controls']['cards']]}),\n")
        if t.get("sectionLabel") is not None:
            sl = t["sectionLabel"]
            groups += (f"        sectionLabel = ThemeSectionLabel(uppercase = {'true' if sl['uppercase'] else 'false'}, "
                       f"tracking = {num(sl['tracking'])}f, style = \"{sl['style']}\", role = \"{sl['role']}\", "
                       f"tone = \"{sl['tone']}\"),\n")
        if t.get("pageGlow") is not None:
            g = t["pageGlow"]
            tabs = ", ".join(f"{k} = {pair(g['tabs'][k])}" for k in GLOW_TABS if k in g["tabs"])
            groups += (f"        pageGlow = ThemePageGlow(color = {pair(g['color'])}, height = {num(g['height'])}f, "
                       f"opacity = {num(g['opacity'])}f, tabs = ThemePageGlowTabs({tabs})),\n")
        if t.get("tabBar") is not None:
            tb = t["tabBar"]

            def kopt(v):
                return "null" if v is None else f"{num(v)}f"
            groups += (f"        tabBar = ThemeTabBar(fillOpacity = {kopt(tb['fillOpacity'])}, "
                       f"strokeOpacity = {kopt(tb['strokeOpacity'])}, "
                       f"contentFade = {num(tb['contentFade'])}f, tint = ThemeTabTint.{tb['tint'].upper()}),\n")
        if t.get("scriptFallbacks"):
            groups += ("        scriptFallbacks = mapOf(" + ", ".join(
                f"\"{k}\" to {family_const(v)}" for k, v in t["scriptFallbacks"].items()) + "),\n")
        if t.get("typography") is not None:
            ty = t["typography"]

            def ktext(v):
                return "null" if v is None else f"\"{v}\""
            unit_scale = "null" if ty["unitScale"] is None else f"{num(ty['unitScale'])}f"
            groups += (f"        typography = ThemeTypography(headerTitleScale = {num(ty['headerTitleScale'])}f, "
                       f"unitScale = {unit_scale}, unitWeight = {ktext(ty['unitWeight'])}, "
                       f"unitTone = {ktext(ty['unitTone'])}, figureWeightStep = {ty['figureWeightStep']}, "
                       f"figureScale = {num(ty['figureScale'])}f),\n")
        if t.get("widgetSet") is not None:
            groups += f"        widgetSet = \"{t['widgetSet']}\",\n"
        for group in ROLE_GROUPS:
            if t.get(group) is not None:
                groups += (f"        {group} = {ROLE_TYPES[group]}("
                           + ", ".join(f"{k} = {kotlin_role(group, k, v)}" for k, v in t[group].items()) + "),\n")
        if t.get("sleepStages") is not None:
            st = t["sleepStages"]
            colors_arg = "null" if st["colors"] is None else "ThemeStageColors(" + ", ".join(
                f"{k} = {pair(st['colors'][k])}" for k in SLEEP_STAGES) + ")"
            groups += f"        sleepStages = ThemeSleepStages(colors = {colors_arg}, mark = ThemeStageMark.{st['mark'].upper()}),\n"
        if t.get("rating") is not None:
            groups += "        rating = ThemeRating(" + ", ".join(f"{k} = {pair(t['rating'][k])}" for k in RATING_STEPS) + "),\n"
        if t.get("background") is not None:
            groups += f"        background = \"{t['background']}\",\n"
        return (f"    val {kotlin_ident(t['id'])} = Theme(\n"
                f"        id = \"{t['id']}\", name = {kotlin_string(t['name'])}, scheme = ThemeScheme.{t['scheme'].upper()},\n"
                f"        colors = ThemeColors(\n{colors},\n        ),\n"
                f"        fonts = ThemeFontSet(\n{fonts},\n        ),\n"
                f"        radii = ThemeRadii({radii}),\n"
                f"        spacing = ThemeSpacing({spacing}),\n"
                f"        card = ThemeCardStyle(borderWidth = {num(card['borderWidth'])}f, borderOpacity = {num(card['borderOpacity'])}f, "
                f"shadow = {'true' if card['shadow'] else 'false'}, topHighlight = {'true' if card['topHighlight'] else 'false'}, "
                f"glass = {glass}),\n"
                f"        ring = ThemeRingStyle(trackOpacity = {track}, cap = ThemeRingCap.{ring['cap'].upper()}, "
                f"thickness = {num(ring['thickness'])}f"
                + (f", style = ScoreRingStyle.{ring['style'].capitalize()}" if "style" in ring else "") + "),\n"
                f"        washes = {washes},\n"
                f"{groups}"
                f"        dataColorsAreDefault = {'true' if data_colors_are_default(t) else 'false'},\n"
                f"    )\n")

    def keyframe(f):
        return (f"ThemeSkyKeyframe({float(f['hour'])!r}, {pair(f['top'])}, {pair(f['middle'])}, "
                f"{pair(f['horizon'])})")

    def scene(sc, pad, close):
        args = []
        if "sky" in sc:
            args.append(f"{pad}sky = listOf(\n" + "".join(f"{pad}    {keyframe(f)},\n" for f in sc["sky"]) + f"{pad})")
        args.extend(f"{pad}{k} = {pair(sc[k])}" for k in SCENE_COLORS if k in sc)
        args.extend(f"{pad}{k} = {'true' if sc[k] else 'false'}" for k in SCENE_FLAGS if k in sc)
        return "ThemeScene(\n" + "".join(a + ",\n" for a in args) + f"{close})"

    def chrome(ch, pad, close):
        return "ThemeChrome(\n" + "".join(f"{pad}{k} = {pair(ch[k])},\n" for k in CHROME_KEYS if k in ch) + f"{close})"

    defaults = ",\n".join(f"        {r} = {role(DEFAULT_FONTS[r])}" for r in FONT_ROLES)
    limits = "\n".join(f"    val {k}: ClosedFloatingPointRange<Float> = {num(lo)}f..{num(hi)}f" for k, (lo, hi) in LIMITS.items())
    out = [f"// {HEADER}\n", "\n", "package com.noop.ui.forge\n", "\n",
           "/** Every bundled theme, in picker order (iOS `ThemeCatalog`). Data only; [ForgeColorProfile] is the way in. */\n",
           "object ThemeCatalog {\n",
           f"    const val FALLBACK_ID = \"{FALLBACK_ID}\"\n", "\n",
           "    /** The font families the themes name (`ThemeFonts` on iOS); the system ones stand for the platform faces. */\n",
           *(f"    const val {family_const(f)} = {kotlin_string(f)}\n" for f in families), "\n",
           "    /** The fonts the code drew before themes existed; a role equal to its default keeps each style's own weight. */\n",
           "    val defaultFonts = ThemeFontSet(\n", defaults, ",\n    )\n", "\n",
           "    /** The scene and chrome colours the screens drew before themes; a key a theme leaves out takes these. */\n",
           f"    val defaultScene = {scene(default_scene(), '        ', '    ')}\n",
           f"    val defaultChrome = {chrome(default_chrome(), '        ', '    ')}\n", "\n"]
    out.extend(theme(t) + "\n" for t in themes)
    out.append("    val all: List<Theme> = listOf(" + ", ".join(kotlin_ident(t["id"]) for t in themes) + ")\n\n")
    out.append("    fun byId(id: String?): Theme? = all.firstOrNull { it.id == id }\n")
    out.append("}\n\n")
    out.append("/** The ranges an imported theme's numbers are clamped to (iOS `ThemeLimits`). */\n")
    out.append("object ThemeLimits {\n" + limits + "\n}\n\n")
    out.append(kotlin_defaults())
    return "".join(out)


WEIGHT_ENUM = {w: re.sub(r"(?<!^)([A-Z])", r"_\1", w).upper() for w in WEIGHTS}
SWIFT_SCRIPT_CASE = {"latin": "latin", "latin-ext": "latinExtended", "cyrillic": "cyrillic", "greek": "greek",
                     "vietnamese": "vietnamese"}


def scripts_by_language() -> dict[str, list[str]]:
    """`LANGUAGE_SCRIPTS` turned round: each listed language code and the scripts it needs beyond Latin."""
    out: dict[str, list[str]] = {}
    for script in SCRIPTS:
        for code in LANGUAGE_SCRIPTS.get(script, ()):
            out.setdefault(code, []).append(script)
    return dict(sorted(out.items()))


def constant(name: str) -> str:
    """`gutterToday` as `GUTTER_TODAY`."""
    return re.sub(r"(?<!^)([A-Z])", r"_\1", name).upper()


def swift_defaults() -> str:
    def opt(v, enum=False):
        if v is None:
            return "nil"
        if isinstance(v, bool):
            return "true" if v else "false"
        return f".{v}" if enum else num(v)

    lines = ["/// Every default a theme file may leave out, and the scripts each app language needs. Written once in",
             "/// `Tools/gen_themes.py`; the theme types take their defaults from here, so the generator, Swift and Kotlin",
             "/// cannot disagree.",
             "public enum ThemeDefaults {",
             "    /// The radius ladder: the numbers the screens drew before themes (`RADIUS_LADDER`).",
             "    public enum Radius {"]
    lines += [f"        public static let {k}: Double = {num(v)}" for k, v in RADIUS_LADDER.items()]
    lines += ["    }", "",
              "    /// The per-page spacing steps (`SPACING_LADDER`).", "    public enum Spacing {"]
    lines += [f"        public static let {k}: Double = {num(v)}" for k, v in SPACING_LADDER.items()]
    lines += ["    }", "",
              "    public enum Controls {",
              f"        public static let buttons: ThemeButtonFill = .{DEFAULT_CONTROLS['buttons']}",
              f"        public static let icons: ThemeIconStyle = .{DEFAULT_CONTROLS['icons']}",
              f"        public static let lines: ThemeLineColor = .{DEFAULT_CONTROLS['lines']}",
              f"        public static let cards: ThemeCardTint = .{DEFAULT_CONTROLS['cards']}",
              "    }", "",
              "    public enum SectionLabel {",
              f"        public static let uppercase = {opt(DEFAULT_SECTION_LABEL['uppercase'])}",
              f"        public static let tracking: Double = {num(DEFAULT_SECTION_LABEL['tracking'])}",
              f"        public static let style: ThemeTextStyle = .{DEFAULT_SECTION_LABEL['style']}",
              f"        public static let role: ThemeFonts.Role = .{DEFAULT_SECTION_LABEL['role']}",
              f"        public static let tone: ThemeTextTone = .{DEFAULT_SECTION_LABEL['tone']}",
              "    }", "",
              "    public enum TabBar {",
              f"        public static let fillOpacity: Double? = {opt(DEFAULT_TAB_BAR['fillOpacity'])}",
              f"        public static let strokeOpacity: Double? = {opt(DEFAULT_TAB_BAR['strokeOpacity'])}",
              f"        public static let contentFade: Double = {num(DEFAULT_TAB_BAR['contentFade'])}",
              f"        public static let tint: ThemeTabTint = .{DEFAULT_TAB_BAR['tint']}",
              "    }", "",
              "    public enum Typography {",
              f"        public static let headerTitleScale: Double = {num(DEFAULT_TYPOGRAPHY['headerTitleScale'])}",
              f"        public static let unitScale: Double? = {opt(DEFAULT_TYPOGRAPHY['unitScale'])}",
              f"        public static let unitWeight: ThemeFontWeight? = {opt(DEFAULT_TYPOGRAPHY['unitWeight'], True)}",
              f"        public static let unitTone: ThemeTextTone? = {opt(DEFAULT_TYPOGRAPHY['unitTone'], True)}",
              f"        public static let figureWeightStep: Int = {DEFAULT_TYPOGRAPHY['figureWeightStep']}",
              f"        public static let figureScale: Double = {num(DEFAULT_TYPOGRAPHY['figureScale'])}",
              "    }", "",
              "    public enum Scene {"]
    lines += [f"        public static let {k} = {opt(v)}" for k, v in SCENE_FLAGS.items()]
    lines += ["    }", ""]
    swift_types = {"number": "Double", "optNumber": "Double?", "bool": "Bool", "optColour": "ThemeColorPair?"}
    for group, table in ROLE_GROUPS.items():
        lines += [f"    public enum {group.capitalize()} {{"]
        for k, (kind, default, _) in table.items():
            kind_type = swift_types.get(kind) or ROLE_ENUMS[(group, k)] + ("?" if kind == "optChoice" else "")
            lines += [f"        public static let {k}: {kind_type} = {swift_role(group, k, default)}"]
        lines += ["    }", ""]
    lines += ["    /// The second mark of the sleep stages, the five rating steps and the page's background.",
              f"    public static let stageMark: ThemeStageMark = .{DEFAULT_STAGE_MARK}",
              "    public static let rating = ThemeRating(" + ", ".join(
                  f'{k}: .init(light: "{v[0]}", dark: "{v[1]}")' for k, v in DEFAULT_RATING.items()) + ")",
              f"    public static let background = {swift_string(DEFAULT_BACKGROUND)}",
              "    /// Every background a theme can name; the scenes are the ones the app ships.",
              f"    public static let backgrounds: [String] = {_swift_list(BACKGROUNDS)}",
              "    /// Every scene renderer and the values of a place it reads (`SCENE_RENDERERS`).",
              "    public static let sceneRenderers: [String: [String]] = [" + ", ".join(
                  f"{swift_string(r)}: {_swift_list(keys)}" for r, keys in scene_needs().items()) + "]", "",
              "    /// The scripts a language code needs beyond the basic Latin letters (`LANGUAGE_SCRIPTS`); any other code",
              "    /// needs Latin only.",
              "    public static let languageScripts: [String: Set<ThemeFontScript>] = ["]
    lines += [f'        "{code}": [' + ", ".join(f".{SWIFT_SCRIPT_CASE[s]}" for s in scripts) + "],"
              for code, scripts in scripts_by_language().items()]
    lines += ["    ]", "}", ""]
    return "\n".join(lines)


def kotlin_defaults() -> str:
    def opt(v, text=False):
        if v is None:
            return "null"
        if isinstance(v, bool):
            return "true" if v else "false"
        return f'"{v}"' if text else f"{num(v)}f"

    lines = ["/**",
             " * Every default a theme file may leave out, and the scripts each app language needs (iOS `ThemeDefaults`).",
             " * Written once in `Tools/gen_themes.py`; the theme classes take their defaults from here.",
             " */",
             "object ThemeDefaults {"]
    lines += [f"    const val RADIUS_{constant(k)} = {num(v)}f" for k, v in RADIUS_LADDER.items()]
    lines += [f"    const val SPACING_{constant(k)} = {num(v)}f" for k, v in SPACING_LADDER.items()]
    lines += [f"    val CONTROLS_BUTTONS = ThemeButtonFill.{CONTROL_ENUM[DEFAULT_CONTROLS['buttons']]}",
              f"    val CONTROLS_ICONS = ThemeIconStyle.{CONTROL_ENUM[DEFAULT_CONTROLS['icons']]}",
              f"    val CONTROLS_LINES = ThemeLineColor.{CONTROL_ENUM[DEFAULT_CONTROLS['lines']]}",
              f"    val CONTROLS_CARDS = ThemeCardTint.{CONTROL_ENUM[DEFAULT_CONTROLS['cards']]}",
              f"    const val SECTION_UPPERCASE = {opt(DEFAULT_SECTION_LABEL['uppercase'])}",
              f"    const val SECTION_TRACKING = {num(DEFAULT_SECTION_LABEL['tracking'])}f",
              f"    const val SECTION_STYLE = \"{DEFAULT_SECTION_LABEL['style']}\"",
              f"    const val SECTION_ROLE = \"{DEFAULT_SECTION_LABEL['role']}\"",
              f"    const val SECTION_TONE = \"{DEFAULT_SECTION_LABEL['tone']}\"",
              f"    val TAB_BAR_FILL_OPACITY: Float? = {opt(DEFAULT_TAB_BAR['fillOpacity'])}",
              f"    val TAB_BAR_STROKE_OPACITY: Float? = {opt(DEFAULT_TAB_BAR['strokeOpacity'])}",
              f"    const val TAB_BAR_CONTENT_FADE = {num(DEFAULT_TAB_BAR['contentFade'])}f",
              f"    val TAB_BAR_TINT = ThemeTabTint.{DEFAULT_TAB_BAR['tint'].upper()}",
              f"    const val TYPOGRAPHY_HEADER_TITLE_SCALE = {num(DEFAULT_TYPOGRAPHY['headerTitleScale'])}f",
              f"    val TYPOGRAPHY_UNIT_SCALE: Float? = {opt(DEFAULT_TYPOGRAPHY['unitScale'])}",
              f"    val TYPOGRAPHY_UNIT_WEIGHT: String? = {opt(DEFAULT_TYPOGRAPHY['unitWeight'], True)}",
              f"    val TYPOGRAPHY_UNIT_TONE: String? = {opt(DEFAULT_TYPOGRAPHY['unitTone'], True)}",
              f"    const val TYPOGRAPHY_FIGURE_WEIGHT_STEP = {DEFAULT_TYPOGRAPHY['figureWeightStep']}",
              f"    const val TYPOGRAPHY_FIGURE_SCALE = {num(DEFAULT_TYPOGRAPHY['figureScale'])}f"]
    lines += [f"    const val SCENE_{constant(k)} = {opt(v)}" for k, v in SCENE_FLAGS.items()]
    kotlin_types = {"number": "Float", "optNumber": "Float?", "bool": "Boolean", "optColour": "ForgeColor?"}
    for group, table in ROLE_GROUPS.items():
        for k, (kind, default, _) in table.items():
            kind_type = kotlin_types.get(kind) or ROLE_ENUMS[(group, k)] + ("?" if kind == "optChoice" else "")
            lines += [f"    val {constant(group)}_{constant(k)}: {kind_type} = {kotlin_role(group, k, default)}"]
    lines += [f"    val STAGE_MARK = ThemeStageMark.{DEFAULT_STAGE_MARK.upper()}",
              "    val RATING = ThemeRating(" + ", ".join(
                  f"{k} = ForgeColor(0xFF{v[0][1:]}, 0xFF{v[1][1:]})" for k, v in DEFAULT_RATING.items()) + ")",
              f'    const val BACKGROUND = "{DEFAULT_BACKGROUND}"',
              "    /** Every background a theme can name; the scenes are the ones the app ships. */",
              "    val BACKGROUNDS: List<String> = listOf(" + ", ".join(f'"{b}"' for b in BACKGROUNDS) + ")",
              "    /** Every scene renderer and the values of a place it reads (`SCENE_RENDERERS`). */",
              "    val SCENE_RENDERERS: Map<String, List<String>> = mapOf(" + ", ".join(
                  f'"{r}" to listOf(' + ", ".join(f'"{k}"' for k in keys) + ")" for r, keys in scene_needs().items()) + ")"]
    lines += ["",
              "    /** The scripts a language code needs beyond the basic Latin letters; any other code needs Latin only. */",
              "    val LANGUAGE_SCRIPTS: Map<String, Set<String>> = mapOf("]
    lines += [f'        "{code}" to setOf(' + ", ".join(f'"{s}"' for s in scripts) + "),"
              for code, scripts in scripts_by_language().items()]
    lines += ["    )", "}", ""]
    return "\n".join(lines)
CONTROL_ENUM = {v: re.sub(r"(?<!^)([A-Z])", r"_\1", v).upper() for opts in CONTROL_OPTIONS.values() for v in opts}


# ---------------------------------------------------------------------------
# The core's import validator: its rules and the canonical form it writes
# ---------------------------------------------------------------------------

def _integral(value):
    """Floats that hold a whole number as ints, everywhere in a document, so both writers spell them alike."""
    if isinstance(value, bool) or value is None:
        return value
    if isinstance(value, float) and value.is_integer():
        return int(value)
    if isinstance(value, dict):
        return {k: _integral(v) for k, v in value.items()}
    if isinstance(value, list):
        return [_integral(v) for v in value]
    return value


def canonical(theme: dict) -> dict:
    """A normalised theme as the theme file `ThemeDocument.validate` writes: `schema` first among its keys, every colour
    as `{light, dark}`, every default filled, an optional group the theme leaves out absent, whole numbers as ints."""
    out = {"schema": SCHEMA_VERSION}
    for k, v in theme.items():
        if v is None and k in OPTIONAL_TOP_KEYS:
            continue
        out[k] = v
    return _integral(out)


def canonical_text(theme: dict) -> str:
    """The canonical file's exact text: sorted keys, two spaces, no ASCII escaping, one final newline. The Swift writer
    (`ThemeJSON.canonicalText`) spells it byte for byte the same."""
    return json.dumps(canonical(theme), ensure_ascii=False, indent=2, sort_keys=True) + "\n"


def export_shape(theme: dict) -> dict:
    """A bundled theme as `JSONEncoder().encode(theme)` writes it on the iPhone: no `schema` and no `order` (the Swift
    `Theme` carries neither), and every nil left out."""
    def strip(v):
        if isinstance(v, dict):
            return {k: strip(x) for k, x in v.items() if x is not None}
        if isinstance(v, list):
            return [strip(x) for x in v]
        return v
    doc = canonical(theme)
    doc.pop("schema")
    doc.pop("order")
    return strip(doc)


def _swift_list(items) -> str:
    return "[" + ", ".join(swift_string(i) for i in items) + "]"


def _swift_json(value) -> str:
    if value is None:
        return ".null"
    if isinstance(value, bool):
        return f".bool({'true' if value else 'false'})"
    if isinstance(value, (int, float)):
        return f".number({num(value)})"
    if isinstance(value, dict):
        return ".object([" + ", ".join(f"({swift_string(k)}, {_swift_json(v)})" for k, v in value.items()) + "])"
    return f".string({swift_string(value)})"


def emit_core_rules(families: list[dict] | None = None, themes: list[dict] | None = None) -> str:
    """`ThemeDocumentRules` for StrandCore: everything the import validator checks, from the tables above, and the
    fallback theme's corners and card edge the theme editor falls back on."""
    if themes is None:
        themes = load_themes()
    standard = next(t for t in themes if t["id"] == FALLBACK_ID)
    if families is None:
        import gen_font_assets
        families = gen_font_assets.load_manifest(hashes=False)
        system = gen_font_assets.SYSTEM_FAMILIES
    else:
        system = ("system", "system-rounded", "system-serif")

    def pairs(d: dict, value) -> str:
        return "[" + ", ".join(f"({swift_string(k)}, {value(v)})" for k, v in d.items()) + "]"

    required_top = sorted(TOP_KEYS - OPTIONAL_TOP_KEYS - IMPORT_OPTIONAL_TOP_KEYS)
    lines = [f"// {HEADER}", "",
             "import Foundation", "",
             "/// What `ThemeDocument` checks an imported or edited theme file against (`Packages/StrandDesign/Themes/SCHEMA.md`).",
             "/// Written from the same tables as the bundled catalogues, so the generator and both phones judge a file alike.",
             "// i18n: data", "enum ThemeDocumentRules {",
             f"    static let schemaVersion = {SCHEMA_VERSION}",
             f"    static let maxDepth = {MAX_DEPTH}",
             f"    static let idLength = {ID_LENGTH[0]}...{ID_LENGTH[1]}",
             f"    static let nameMax = {NAME_MAX}",
             f"    static let familyMax = {FAMILY_MAX}",
             f"    static let skyFrames = {SKY_FRAMES[0]}...{SKY_FRAMES[1]}",
             f"    static let figureWeightSteps = {FIGURE_WEIGHT_STEPS[0]}...{FIGURE_WEIGHT_STEPS[1]}",
             f"    static let importDefaultOrder = {IMPORT_DEFAULT_ORDER}",
             f"    static let orderRange = {ORDER_RANGE[0]}...{ORDER_RANGE[1]}",
             f"    static let contrastFloor = {num(CONTRAST_FLOORS['text'])}",
             "    static let contrastFloors: [String: Double] = ["
             + ", ".join(f"{swift_string(k)}: {num(v)}" for k, v in CONTRAST_FLOORS.items()) + "]",
             "    /// What is measured on what (`CONTRAST_CHECKS`): the floor, the colour, the one measured instead when it is",
             "    /// absent, and the ground (`fills` for every fill text can stand on).",
             "    static let contrastChecks: [(floor: String, path: String, instead: String, against: String)] = [",
             *(f"        ({', '.join(swift_string(x) for x in row)})," for row in CONTRAST_CHECKS),
             "    ]",
             "",
             f"    static let topKeys: [String] = {_swift_list(sorted(TOP_KEYS))}",
             f"    static let requiredTopKeys: Set<String> = {_swift_list(required_top)}",
             f"    static let schemes: [String] = {_swift_list(SCHEMES)}",
             f"    static let chromeColors: [String] = {_swift_list(CHROME_COLORS)}",
             f"    static let optionalColors: [String] = {_swift_list(OPTIONAL_COLORS)}",
             f"    static let textColors: [String] = {_swift_list(TEXT_COLORS)}",
             f"    static let dataColors: [String] = {_swift_list(DATA_COLORS)}",
             f"    static let allColors: [String] = {_swift_list(ALL_COLORS)}",
             f"    static let fontRoles: [String] = {_swift_list(FONT_ROLES)}",
             f"    static let weights: [String] = {_swift_list(WEIGHTS)}",
             f"    static let radii: [String] = {_swift_list(RADII)}",
             f"    static let radiusLadder: [(String, Double)] = {pairs(RADIUS_LADDER, num)}",
             "    /// The fallback theme's corners, every step: the proportions square cards scale from in the editor.",
             f"    static let standardRadii: [(String, Double)] = {pairs({k: standard['radii'][k] for k in ALL_RADII}, num)}",
             f"    static let spacing: [String] = {_swift_list(SPACING)}",
             f"    static let spacingLadder: [(String, Double)] = {pairs(SPACING_LADDER, num)}",
             f"    static let cardKeys: [String] = {_swift_list(sorted(CARD_KEYS))}",
             f"    static let cardNullable: Set<String> = {_swift_list(IMPORT_NULLABLE['card'])}",
             "    /// The fallback theme's card edge, which a theme switched between light and dark in the editor takes.",
             "    static let standardCard: [(String, ThemeJSON)] = "
             + pairs({k: standard["card"][k] for k in sorted(CARD_KEYS)}, _swift_json),
             f"    static let ringKeys: [String] = {_swift_list(sorted(RING_KEYS))}",
             f"    static let ringNullable: Set<String> = {_swift_list(IMPORT_NULLABLE['ring'])}",
             f"    static let ringCaps: [String] = {_swift_list(RING_CAPS)}",
             f"    static let ringStyles: [String] = {_swift_list(RING_STYLES)}",
             f"    static let ringOptional: Set<String> = {_swift_list(sorted(RING_OPTIONAL))}",
             f"    static let keptRings: [String] = {_swift_list(KEPT_RINGS)}",
             f"    static let washes: [String] = {_swift_list(WASHES)}",
             f"    static let skyKeys: [String] = {_swift_list(SKY_KEYS)}",
             f"    static let sceneColors: [String] = {_swift_list(SCENE_COLORS)}",
             f"    static let sceneFlags: [String] = {_swift_list(SCENE_FLAGS)}",
             f"    static let chromeKeys: [String] = {_swift_list(CHROME_KEYS)}",
             f"    static let paletteKeys: [String] = {_swift_list(PALETTE_KEYS)}",
             f"    static let paletteAreas: [String] = {_swift_list(PALETTE_AREAS)}",
             f"    static let areaKeys: [String] = {_swift_list(AREA_KEYS)}",
             f"    static let statusKeys: [String] = {_swift_list(STATUS_KEYS)}",
             f"    static let paletteGroups: [String] = {_swift_list(PALETTE_GROUPS)}",
             "    static let controlOptions: [(String, [String])] = ["
             + ", ".join(f"({swift_string(k)}, {_swift_list(v)})" for k, v in CONTROL_OPTIONS.items()) + "]",
             f"    static let controlDefaults: [(String, ThemeJSON)] = {pairs(DEFAULT_CONTROLS, _swift_json)}",
             f"    static let textStyles: [String] = {_swift_list(TEXT_STYLES)}",
             f"    static let textTones: [String] = {_swift_list(TEXT_TONES)}",
             f"    static let sectionLabelDefaults: [(String, ThemeJSON)] = {pairs(DEFAULT_SECTION_LABEL, _swift_json)}",
             f"    static let glowTabs: [String] = {_swift_list(GLOW_TABS)}",
             f"    static let glowKeys: [String] = {_swift_list(sorted(GLOW_KEYS))}",
             f"    static let tabTints: [String] = {_swift_list(TAB_TINTS)}",
             f"    static let widgetSets: [String] = {_swift_list(WIDGET_SETS)}",
             f"    static let radiusShortKey = {swift_string(RADIUS_SHORT_KEY)}",
             "    /// The four named corner steps and the older keys each stands for (`RADIUS_STEPS`).",
             "    static let radiusSteps: [(String, [String])] = ["
             + ", ".join(f"({swift_string(k)}, {_swift_list(v)})" for k, v in RADIUS_STEPS.items()) + "]",
             "    /// The groups of plain keys (`ROLE_GROUPS`): key, kind, default, and the options or the limit's name.",
             "    static let roleGroups: [(String, [(key: String, kind: String, standard: ThemeJSON, options: [String], limit: String)])] = [",
             *(line for group, table in ROLE_GROUPS.items() for line in (
                 f"        ({swift_string(group)}, [",
                 *(f"            ({swift_string(k)}, {swift_string(kind)}, {_swift_json(d)}, "
                   f"{_swift_list(rule) if isinstance(rule, tuple) else '[]'}, {swift_string(rule) if isinstance(rule, str) else swift_string('')}),"
                   for k, (kind, d, rule) in table.items()),
                 "        ]),")),
             "    ]",
             f"    static let sleepStages: [String] = {_swift_list(SLEEP_STAGES)}",
             f"    static let stageMarks: [String] = {_swift_list(STAGE_MARKS)}",
             f"    static let stageMarkDefault = {swift_string(DEFAULT_STAGE_MARK)}",
             f"    static let ratingSteps: [String] = {_swift_list(RATING_STEPS)}",
             f"    static let backgrounds: [String] = {_swift_list(BACKGROUNDS)}",
             f"    static let backgroundDefault = {swift_string(DEFAULT_BACKGROUND)}",
             f"    static let tabBarDefaults: [(String, ThemeJSON)] = {pairs(DEFAULT_TAB_BAR, _swift_json)}",
             f"    static let typographyDefaults: [(String, ThemeJSON)] = {pairs(DEFAULT_TYPOGRAPHY, _swift_json)}",
             "    static let limits: [String: ClosedRange<Double>] = ["
             + ", ".join(f"{swift_string(k)}: {num(lo)}...{num(hi)}" for k, (lo, hi) in LIMITS.items()) + "]",
             f"    static let scripts: [String] = {_swift_list(SCRIPTS)}",
             "    /// The scripts a language code needs beyond the basic Latin letters (`LANGUAGE_SCRIPTS`).",
             "    static let languageScripts: [String: [String]] = ["
             + ", ".join(f"{swift_string(k)}: {_swift_list(v)}" for k, v in scripts_by_language().items()) + "]",
             f"    static let systemFamilies: [String] = {_swift_list(system)}",
             "    /// Every bundled font family and the scripts it covers (`Resources/Fonts/Bundled/manifest.json`).",
             "    static let bundledFamilyScripts: [String: [String]] = ["]
    lines += [f"        {swift_string(f['family'])}: {_swift_list(f['scripts'])}," for f in families]
    lines += ["    ]", "}", ""]
    return "\n".join(lines)


def fixtures(themes: list[dict]) -> dict[Path, str]:
    out = {}
    for t in themes:
        out[FIXTURES_DIR / "canonical" / f"{t['id']}.json"] = canonical_text(t)
        out[FIXTURES_DIR / "export" / f"{t['id']}.json"] = \
            json.dumps(export_shape(t), ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    return out


def _flat(value, path: str, out: dict) -> dict:
    if isinstance(value, dict) and set(value) == {"light", "dark"}:
        out[path] = f"{value['light']} {value['dark']}"
    elif isinstance(value, dict):
        for k, v in value.items():
            _flat(v, f"{path}.{k}" if path else k, out)
    elif isinstance(value, list):
        for i, v in enumerate(value):
            _flat(v, f"{path}[{i}]", out)
    else:
        out[path] = ("null" if value is None else ("true" if value else "false") if isinstance(value, bool)
                     else value if isinstance(value, str) else num(value))
    return out


def resolved(theme: dict) -> dict[str, str]:
    """Every value the phones draw `theme` with, as path to text: each group the theme leaves out at its default, each
    key without a default as `null`. Both phones' parity tests build the same list from their own types by reflection and
    compare it with this one, so a role known to one phone only, or resolved differently, fails."""
    t = copy.deepcopy(theme)
    t.pop("order")
    if t["washes"] is None:
        raise ThemeError(f"{t['id']}: the parity list needs a theme's own washes")
    for key in ("style", "own", "kept"):
        t["ring"].setdefault(key, None)
    t["scene"] = {**default_scene(), **SCENE_FLAGS, **(t["scene"] or {})}
    thumb = {"light": "#FFFFFF", "dark": t["colors"]["surfaceTop"]["dark"]}
    t["chrome"] = {**default_chrome(), "segmentThumb": thumb, **(t["chrome"] or {})}
    if (p := t["palette"]) is not None:
        p = {**dict.fromkeys(PALETTE_KEYS + PALETTE_GROUPS), **p}
        if p["areas"] is not None:
            p["areas"] = {**dict.fromkeys(PALETTE_AREAS),
                          **{a: v and {**dict.fromkeys(AREA_KEYS), **v} for a, v in p["areas"].items()}}
        if p["status"] is not None:
            p["status"] = {**dict.fromkeys(STATUS_KEYS), **p["status"]}
        t["palette"] = p
    if t["pageGlow"] is not None:
        t["pageGlow"]["tabs"] = {**dict.fromkeys(GLOW_TABS), **(t["pageGlow"].get("tabs") or {})}
    for group, default in (("tabBar", DEFAULT_TAB_BAR), ("controls", DEFAULT_CONTROLS), ("sectionLabel", DEFAULT_SECTION_LABEL),
                           ("typography", DEFAULT_TYPOGRAPHY), ("scriptFallbacks", {}), ("background", DEFAULT_BACKGROUND),
                           ("sleepStages", {"colors": None, "mark": DEFAULT_STAGE_MARK}),
                           ("rating", {k: {"light": v[0], "dark": v[1]} for k, v in DEFAULT_RATING.items()}),
                           *((g, {k: d for k, (_, d, _) in table.items()}) for g, table in ROLE_GROUPS.items())):
        if t[group] is None:
            t[group] = default
    return _flat(t, "", {})


def complete_theme() -> dict:
    """A theme that writes every key the schema has, each colour once only, so the parity tests also read every key a
    bundled theme leaves out. Not a design, and never shipped."""
    count = 0

    def tone(alpha=""):
        nonlocal count
        count += 1
        return {"light": f"#{(count * 40503) % 0x1000000:06X}{alpha}", "dark": f"#{(count * 40503 + 0x800001) % 0x1000000:06X}{alpha}"}

    def tones(keys, alpha=""):
        return {k: tone(alpha) for k in keys}

    return normalise({
        "schema": SCHEMA_VERSION, "id": "complete", "name": "Complete", "order": IMPORT_DEFAULT_ORDER, "scheme": "dark",
        "colors": tones(ALL_COLORS),
        "fonts": {r: {"family": "system-serif", "weight": WEIGHTS[i % len(WEIGHTS)]} for i, r in enumerate(FONT_ROLES)},
        "radii": {k: i + 1 for i, k in enumerate(ALL_RADII)}, "spacing": {k: i + 0.5 for i, k in enumerate(ALL_SPACING)},
        "card": {"borderWidth": 1.5, "borderOpacity": 0.3, "shadow": True, "topHighlight": True, "glass": {"top": 0.2, "bottom": 0.1}},
        "ring": {"trackOpacity": 0.2, "cap": "butt", "thickness": 1.2, "style": "gauge", "own": False, "kept": tones(KEPT_RINGS)},
        "washes": tones(WASHES),
        "scene": {"sky": [{"hour": h, **tones(SKY_KEYS)} for h in (0, 12.5, 24)], **tones(SCENE_COLORS, "80"),
                  **{k: not v for k, v in SCENE_FLAGS.items()}},
        "chrome": tones(CHROME_KEYS),
        "palette": {**tones(PALETTE_KEYS), "areas": {a: tones(AREA_KEYS) for a in PALETTE_AREAS}, "status": tones(STATUS_KEYS),
                    "chartRange": tone(), "accentFill": tone()},
        "controls": {k: opts[-1] for k, opts in CONTROL_OPTIONS.items()},
        "sectionLabel": {"uppercase": True, "tracking": -0.5, "style": "caption2", "role": "title", "tone": "tertiary"},
        "pageGlow": {"color": tone(), "height": 0.6, "opacity": 0.35, "tabs": tones(GLOW_TABS)},
        "tabBar": {"fillOpacity": 0.7, "strokeOpacity": 0.15, "contentFade": 24, "tint": "areas"},
        "scriptFallbacks": {"cyrillic": "Onest"},
        "typography": {"headerTitleScale": 1.3, "unitScale": 0.45, "unitWeight": "thin", "unitTone": "secondary",
                       "figureWeightStep": 2, "figureScale": 1.15},
        "widgetSet": WIDGET_SETS[0],
        "charts": {"line": "neutral", "lineWidth": 3.5, "endPoint": False, "gridWidth": 1.25, "rangeOpacity": 0.22,
                   "pastOpacity": 0.55, "barRadius": 5, "estimated": "dotted"},
        "sleepStages": {"colors": tones(SLEEP_STAGES), "mark": "pattern"}, "rating": tones(RATING_STEPS),
        "header": {"surface": "tint", "figureWeight": "heavy", "figureWidth": "condensed", "scores": "bars"}, "night": {"top": "scene"},
        "pulse": tones(ROLE_GROUPS["pulse"]), "burn": tones(ROLE_GROUPS["burn"]), "age": tones(ROLE_GROUPS["age"]), "intake": tones(ROLE_GROUPS["intake"]), "trail": {"style": "strokes", "width": 13, "glow": 0.45, "asleep": tone()},
        "background": BACKGROUNDS[-1],
    })


def parity_fixtures(themes: list[dict]) -> dict[Path, str]:
    complete = complete_theme()
    out = {FIXTURES_DIR / "complete/complete.json": canonical_text(complete)}
    for t in [*themes, complete]:
        out[FIXTURES_DIR / "resolved" / f"{t['id']}.json"] = \
            json.dumps(resolved(t), ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    return out


def generate(themes: list[dict]) -> dict[Path, str]:
    return {SWIFT_OUT: emit_swift(themes), KOTLIN_OUT: emit_kotlin(themes), CORE_RULES_OUT: emit_core_rules(themes=themes),
            **fixtures(themes), **parity_fixtures(themes),
            **{SCENE_ASSETS_DIR / p.name: scene_text(p) for p in sorted(SCENES_DIR.glob("*.json"))}}


def stray_fixtures(expected: dict[Path, str]) -> list[Path]:
    """Fixture files no bundled theme writes any more (a theme that was removed or renamed), and Android's copies of
    scenes that are gone."""
    return sorted(p for p in [*FIXTURES_DIR.glob("*/*.json"), *SCENE_ASSETS_DIR.glob("*")] if p not in expected)


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="fail when a generated file is out of date")
    args = parser.parse_args(argv)
    try:
        outputs = generate(load_themes())
    except ThemeError as e:
        print(f"gen_themes: {e}", file=sys.stderr)
        return 1
    stale = []
    for path in stray_fixtures(outputs):
        if args.check:
            stale.append(path.relative_to(ROOT))
        else:
            path.unlink()
            print(f"removed {path.relative_to(ROOT)}")
    for path, text in outputs.items():
        current = path.read_text(encoding="utf-8") if path.exists() else None
        if current == text:
            continue
        if args.check:
            stale.append(path.relative_to(ROOT))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
            print(f"wrote {path.relative_to(ROOT)}")
    if stale:
        print("gen_themes: out of date, run python3 Tools/gen_themes.py: " + ", ".join(map(str, stale)), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
