# Theme files (schema 1)

One JSON file per theme, named after its id (`lumen.json`). `Tools/gen_themes.py` validates every file and writes
`Sources/StrandDesign/Generated/ThemeCatalog.swift` and `android/app/src/main/java/com/noop/ui/forge/ThemeCatalog.kt`;
`python3 Tools/gen_themes.py --check` fails when either is out of date, and `Tools/test_gen_themes.py` runs it in
the Tools Python tests. Never edit the generated files.

A theme changes how the app looks, never its layout or the tab bar's shape. Every key below is required; unknown
keys are rejected.

| Key | Type | Meaning |
|---|---|---|
| `schema` | `1` | The schema version. |
| `id` | string | Lower case letters, digits and `-`, 2 to 32 long. Stored under `noop.forgeDesign.colorProfile`; an unknown stored id falls back to `colorful`. |
| `name` | string | The theme's own name (1 to 40 characters). The pickers show a localised label for bundled themes. |
| `order` | integer | Position in the picker (ties by id). |
| `scheme` | `light`, `dark` or `system` | `light` and `dark` force that appearance (Ember, Lumen); `system` follows the Appearance setting. |
| `colors` | object | See below. |
| `fonts` | object | See below. |
| `radii` | object | `card`, `inner`, `control`, `button`, `panel`, in points, 0 to 32. |
| `spacing` | object | `gutter` (page side margin), `cardPadding`, `cardGap`, in points, 0 to 40. Every other spacing stays a number at its call site. |
| `card` | object | `borderWidth` (0 to 4 pt) and `borderOpacity` (0 to 1) of a flat white rim, `shadow` (the light-mode shadows), `topHighlight` (the top-lit rim), `glass` (null, or `{top, bottom}` white opacities of a gradient over the fill). |
| `ring` | object | `trackOpacity` (null keeps the design's own track, else a white track at that opacity), `cap` (`round` or `butt`), `thickness` (0.5 to 2, against the size the call site asks for). |

## Colours

A colour is `"#RRGGBB"` or `"#RRGGBBAA"` for both appearances, or `{"light": …, "dark": …}`. Upper or lower case;
the generator writes upper case. Kotlin receives `0xAARRGGBB`.

- Chrome: `canvas`, `surface`, `surfaceTop`, `surfaceBottom` (the card's quiet vertical gradient), `inset`,
  `border`, `borderHighlight`, `divider`.
- `accent` and `onAccent`: both a colour, or both `null` to follow the wearer's accent choice (Colorful).
- Text: `primaryText`, `secondaryText`, `tertiaryText` (translucent greys are composited over the fill).
- Data: `charge`, `effort`, `rest` and their inks `chargeInk`, `effortInk`, `restInk` (words and small marks).
  Android keeps its own design-system data colours while a theme's data colours equal the iPhone's defaults.

The generator refuses a theme whose text is unreadable: primary text 12:1, secondary and tertiary text 4.5:1 on
`canvas`, `surface`, `surfaceTop`, `surfaceBottom` and `inset` in both appearances; with an accent, `onAccent` on
`accent` and `accent` on `surface` 4.5:1. The maths is `ChromeContrastTests`' (WCAG relative luminance, alpha
composited over the opaque fill). A theme with a forced scheme still carries both appearances: give one hex.

## Fonts

Roles: `figure`, `title`, `section`, `headline`, `body`, `label`, `caption`, `editorial`. Each is
`{"family": string, "weight": name, "tracking": points}`, weight one of `ultraLight`, `thin`, `light`, `regular`,
`medium`, `semibold`, `bold`, `heavy`, `black`, tracking -2 to 4. Sizes stay with the call sites (text styles).

- Families `system`, `system-rounded` and `system-serif` are the platform faces (on Android: Inter, Nunito and the
  platform serif). Any other name is an installed family; a family that is not installed falls back to the
  system face of the role's default, so a theme never draws in a missing font. Bundled fonts are a later step.
- A role equal to its default (`DEFAULT_FONTS` in the generator, `ThemeCatalog.defaultFonts` in code) draws
  exactly what each call site drew before themes, with that site's own weight. A changed role sets the family,
  weight and tracking for every use of it.
- `figure`: its weight applies from 40 points up; figures from 24 points draw one weight heavier, smaller ones two
  (the default `light` gives light, regular and medium).

## Ranges

`ThemeLimits` (both languages, generated from `LIMITS`) holds the ranges. A bundled theme must lie inside them; an
imported theme will be clamped into them (`Theme.clamped()`).
