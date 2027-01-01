# Theme files (schema 1)

One JSON file per theme, named after its id (`lumen.json`). `Tools/gen_themes.py` validates every file and writes
`Sources/StrandDesign/Generated/ThemeCatalog.swift` and `android/app/src/main/java/com/noop/ui/forge/ThemeCatalog.kt`;
`python3 Tools/gen_themes.py --check` fails when either is out of date, and `Tools/test_gen_themes.py` runs it in
the Tools Python tests. Never edit the generated files.

How to make one, in the app or as a file: `docs/fork/design/adding-a-theme.md`.

A theme changes how the app looks, never its layout or the tab bar's shape. Every key below is required in a bundled
theme; unknown keys are rejected. A theme that does not ship (an import, the editor's draft) is checked by the core
instead, more leniently (see Import check).

| Key | Type | Meaning |
|---|---|---|
| `schema` | `1` | The schema version. |
| `id` | string | Lower case letters, digits and `-`, 2 to 32 long, starting with a letter. Stored under `noop.forgeDesign.colorProfile`; the stored id is the selection (see Themes at runtime), and an id no theme is known by draws `colorful`. |
| `name` | string | The theme's own name (1 to 40 characters). The pickers show a localised label for bundled themes. |
| `order` | integer | Position in the picker (ties by id). |
| `scheme` | `light`, `dark` or `system` | `light` and `dark` force that appearance (Lumen); `system` follows the Appearance setting. |
| `colors` | object | See below. |
| `fonts` | object | See below. |
| `radii` | object | Five roles, `card`, `inner`, `control`, `button`, `panel`, and the ladder for every other corner: `xs` 4, `s` 6, `m` 8, `l` 16, `tile` 18, `sheet` 20, `xl` 22, `feature` 24, `xxl` 28 (the defaults, the numbers the screens drew before themes; `RADIUS_LADDER` in the generator). In points, 0 to 32. A bundled theme writes every step; an imported theme may leave a step out and takes its default. A file can also write four named steps instead of the fourteen, see Corner steps. Which literal maps to which step: `docs/fork/design/THEME_TOKEN_MAP.md`. |
| `spacing` | object | `gutter` (a tab's side margin: Training, Sleep, Health, Nutrition), `cardPadding`, `cardGap`, and the per-page steps `gutterToday` 22, `gutterDetail` 16 (a pushed page: Trends, Energy, AgeLess, Cycle), `cardGapTab` 14 (the stack of cards where it was 14: the tabs, Trends), `cardGapDetail` 16 (where it was 16: Energy, AgeLess, Cycle, Nutrition, Today's tiles), in points, 0 to 40. The steps default to those numbers (`SPACING_LADDER`), since the pages never shared one margin; a bundled theme writes every step, an imported one may leave a step out. Every other spacing stays a number at its call site. |
| `card` | object | `borderWidth` (0 to 4 pt) and `borderOpacity` (0 to 1) of a flat rim in `chrome.cardHighlight` (white unless set), `shadow` (the light-mode shadows), `topHighlight` (the top-lit rim), `glass` (null, or `{top, bottom}` white opacities of a gradient over the fill). |
| `ring` | object | `trackOpacity` (null keeps the design's own track, else a white track at that opacity), `cap` (`round` or `butt`), `thickness` (0.5 to 2, against the size the call site asks for). `{null, round, 1}` is the standard style: every ring keeps its own track, ends and stroke. Any other value applies all three. `style` (optional) is the kind of score ring the theme brings, see Score rings. `own` (optional) says whether the wearer gave the rings colours apart from their scores', and `kept` (optional: `charge`, `effort`, `rest`) holds those colours while they are switched off. Only the editor reads both; the rings always draw from `palette`. A theme that ships has neither. |
| `washes` | object, optional | The faint colour at the top of a plain page: `today`, `training`, `sleep`, `health`, `nutrition`, and `energy` (the Energy page), each a colour. Without it the washes are derived: each area's colour 14 % over the canvas (`ThemeWashes.derived`). Every bundled theme carries its own. |
| `scene` | object, optional | The scene behind a page, every key optional (see below). |
| `chrome` | object, optional | The chrome's small colours, every key optional (see below). |
| `pageGlow` | object, optional | A tinted wash at the top of a page (see Page glow and tab bar). |
| `tabBar` | object, optional | The tab bar's fill, hairline, the fade above it and the open tab's tint, every key optional. |
| `palette` | object, optional | The data palette beside Charge, Effort and Rest, every key optional (see below). |
| `controls` | object, optional | `buttons` (`tinted` or `filledPill`), `icons` (`tile`, `plain` or `colored`), `lines` (`page` or `measure`) and `cards` (`surface`, `tinted` or `open`), each optional (see below). |
| `sectionLabel` | object, optional | A section's title: `uppercase`, `tracking`, `style`, `role`, `tone`, each optional (see below). |
| `typography` | object, optional | Figure weights, a figure's unit and the header title's size (see Typography). |
| `scriptFallbacks` | object, optional | A bundled family per script, drawn when the app language needs a script a role's family lacks (see Script fallback). |
| `widgetSet` | string, optional | An extra set of Today widgets the theme offers while it is chosen (see Widget set). |
| `charts`, `sleepStages`, `rating`, `header`, `night`, `pulse`, `burn`, `age`, `intake`, `trail` | object, optional | How building blocks are drawn (see Building blocks). |
| `background` | string, optional | What a page stands on, by a name of a closed list (see Background). |

## Corner steps

New code names four corners: `small`, `control`, `card`, `sheet` (`ThemeCorner` on both phones, read as
`radii[.card]`; `small` is the older `s`). A file may write just these four:

```json
"radii": {"small": 6, "control": 10, "card": 18, "sheet": 24}
```

Each older key then takes its step's value: `xs`, `s`, `m` from `small`; `inner`, `button` from `control`; `panel`, `l`,
`tile` from `card`; `xl`, `feature`, `xxl` from `sheet`. An older key written beside the four keeps its own number. A
file without `small` is read exactly as before. The canonical file always carries the fourteen older keys and never
`small`, so an app from before the short form reads an export too. The bundled themes keep their fourteen numbers.

## Building blocks

Ten optional groups, every key in them optional except the colours of a set. A theme that leaves a group or a key out
draws exactly what the app drew before the groups. They say how a block is drawn, never where it stands and never
whether a number shows. They apply in the new design only. Defaults live in the generator (`ROLE_GROUPS`,
`DEFAULT_RATING`, `DEFAULT_STAGE_MARK`), ranges in `LIMITS`. Types: `ThemeRoles.swift` and `ThemeRoles.kt`, same names.

| Group | Key | Default | Meaning |
|---|---|---|---|
| `charts` | `line` | `data` | the main line in the colour of what it shows, or `neutral`: in the main text colour, with the newest point still in the data colour |
| `charts` | `lineWidth` | 2.5 | the main line, 1 to 5 points |
| `charts` | `endPoint` | `true` | whether the newest reading has a dot; without it the line simply ends. A reading picked by hand always has its dot |
| `charts` | `gridWidth` | 0.5 | grid lines, 0 to 2; 0 draws none. The axis numbers always stay |
| `charts` | `rangeOpacity` | 0.16 | the usual range behind a line, 0.08 to 0.5, so it never disappears |
| `charts` | `pastOpacity` | 0.4 | past days' bars against today's, 0.2 to 1 |
| `charts` | `barRadius` | null | a bar's corners, 0 to 12; null keeps each chart's own |
| `charts` | `estimated` | `dashed` | how an estimated stretch differs from a measured one: `dashed` or `dotted`, always by its shape |
| `sleepStages` | `colors` | null | `{awake, rem, light, deep}`, always all four; null keeps the chart style's |
| `sleepStages` | `mark` | `plain` | the second mark: `height` (a strip's stages at four heights), `pattern` (crossed, slanted, dotted, solid) or none |
| `rating` | `veryLow`, `low`, `middle`, `high`, `veryHigh` | orange, amber, grey, teal, blue | five steps for any measured value, apart from the colours of Charge, Effort and Rest; a set always names all five. A step always comes with its place, 1 to 5 |
| `header` | `surface` | `plain` | behind a page's main figure: nothing, the theme's `card`, or a `tint` of the page's colour |
| `header` | `figureWeight` | null | the main figure's weight; null keeps the figure role's |
| `header` | `figureWidth` | `standard` | `compressed`, `condensed`, `standard` or `expanded` digits of the system face; a theme's own family keeps its own |
| `pulse` | `calm`, `hot`, `peak` | null | the one scale every pulse and the five training zones are coloured on: the resting pulse, zone 3 and zone 5, the zones between mixed; without all three the app's own from blue to red |
| `burn` | `resting`, `everyday`, `active`, `movement`, `training` | null | the parts of a day's energy; each null keeps the app's own fire tone |
| `age` | `young`, `youngDeep`, `old` | null | body age a little younger, much younger, older; each null keeps the app's own |
| `intake` | `food`, `protein`, `carbs`, `fat` | null | food and its macronutrients; each null keeps the app's own |
| `trail` | `style` | `line` | the day page's line: a plain `line`, glowing `ember`, a `thread` of fine strands of light, or `strokes` across it |
| `trail` | `width` | 14 | its widest place, at the highest pulse, 3 to 28 |
| `trail` | `glow` | 0 | light around it, 0 to 1 |
| `trail` | `asleep` | null | its colour in sleep; null is the colour of Rest |
| `night` | `top` | `standard` | the top of the Sleep page: each phone's own drawing, `plain`, `sky`, or the theme's `scene` (the sky when it names none) |

One reader draws each: `ChartLook` and `ForgeChart` the charts, `ThemeStageBlock` a strip's stages,
`StrandPalette.sleepStageColor` and `ForgeColors.sleepDeep` and its neighbours the stage colours, `StrandFont.heroNumber`
and `ForgeType.heroNumber` the main figure. `rating`, `header.surface` and `night` have their types and defaults; the
pages that will read them are not moved yet.

## Background

`background` is one name of `BACKGROUNDS` in the generator: `none` (default), `gradient` (the accent, faint, from the
top) or `scene:<id>` for a scene the app ships (`BACKGROUND_SCENES`; `scene:tarn` painted by a shader, `scene:alpine` and `scene:oldtown` from
photographs in six lights, and `scene:test`, a plain two-tone sky that proves the slot). A file can never bring code, a picture or an address. A bundled theme with an unknown name is
refused; an import draws `none` and is told so (`unknownBackground`), and keeps the name for an app that knows it.

A scene is a renderer plus the data of a place. The renderer is code both phones have under one name
(`ThemeSceneRenderer`: a view that may move and a softened still for cards to stand on); the place is one file,
`Sources/StrandDesign/Resources/Scenes/<id>.json`, which the iPhone reads from its bundle and Android as the byte copy the
generator writes to `assets/scenes/`. Several scenes can share a renderer with different data:

```json
{"schema": 1, "id": "test", "renderer": "glow",
 "light": {"color": {"light": "#FFD9A0", "dark": "#F2B872"}, "side": "left"},
 "place": {"colors": {"sky": {"light": "...", "dark": "..."}, "ground": {"light": "...", "dark": "..."}}, "numbers": {"lightX": 0, "reach": 0.8}}}
```

`light` is the scene's light for the cards that stand in it. `SCENE_RENDERERS` in the generator lists every colour and
number a renderer reads, numbers with their range; a file must carry exactly those. A test on each phone holds its
renderers to that list. A new place is one file. A new renderer is an entry in `SCENE_RENDERERS` and a
`ThemeSceneRenderer` on both phones.

`ThemeBackdrop` draws the slot on both phones: moving while the app is in front, holding its picture in the background
and once the page covers it, and the still under Reduce Motion or the app's quiet motion, in Low Power Mode or battery saver and on a phone that
cannot draw the view (Android below 13). Over a place the photograph runs out dark at the foot of Today, so its first card
reads on water and meadow.

## Both phones draw the same values

`gen_themes.py` writes the list of every resolved value of every bundled theme (`ThemeFixtures/resolved/<id>.json`), and
of `complete`, a theme that writes every key there is and never ships. `ThemeParityTests` on the iPhone and
`ThemeParityTest` on Android build the same list from their own types by reflection. A property known to one phone only,
or a default that differs, fails with its path. A new key therefore needs: the generator (table, default, a value in
`complete_theme`), the Swift type and the Kotlin type with its line in `ThemeFileCodec`. One difference is meant: Android
draws its own Charge, Effort and Rest colours under a theme that keeps the iPhone's defaults.

## Scene and chrome

Both groups and every key in them are optional. A key a theme leaves out takes its default (`DEFAULT_SKY`,
`SCENE_COLORS` and `DEFAULT_CHROME` in the generator, `ThemeCatalog.defaultScene` and `defaultChrome` in code), which
is the literal the screens drew before themes, so a theme that carries neither group draws exactly as
before. A token's alpha multiplies the opacity its call site draws it at: the defaults are opaque, and `#FFFFFF00`
turns a gloss off. The tokens apply in the new design; the shipped design keeps the defaults. Swift reads them through
`Theme.resolvedScene` and `resolvedChrome`, Android through `ForgeColors`.

| Group | Key | Default (light / dark) | Where |
|---|---|---|---|
| `scene` | `sky` | ten keyframes (iOS `liquidSkyAt`) | the time-of-day sky: a list of `{"hour", "top", "middle", "horizon"}`, 2 to 24 keyframes, hours rising from 0 to 24 |
| `scene` | `settle` | `#F2F2F7` / `#1D1E23` | the colour the sky settles into at its foot |
| `scene` | `atmosphereGlow`, `atmosphereFoot` | `#FFC77A`, `#DBBD8F` | the warm glow at the top edge (0.34) and the deeper sand at the foot (0.38), drawn on a plain page only under a theme with `atmosphere` |
| `scene` | `daySky` | `false` | `true` turns the day-cycle sky on when the theme is chosen (Colorful); the switch stays the wearer's after that |
| `scene` | `atmosphere` | `false` | `true` draws `atmosphereGlow` and `atmosphereFoot` behind a plain page (no bundled theme and no field of the editor; a copy of the retired Ember carries it) |
| `chrome` | `shadowTint` | `#5C3D1F` | the warm card shadow (iOS `NoopVisualStyle.shadowTint`) |
| `chrome` | `cardHighlight` | white | a card's `glass` gradient, flat rim and top-lit rim |
| `chrome` | `switchThumb` | white | a switch's thumb |
| `chrome` | `segmentThumb` | white / the raised surface | a hand-drawn segmented control's chosen thumb |
| `chrome` | `tabBarBorder` | black | the floating tab bar's hairline (0.10) |
| `chrome` | `tileGloss`, `tileEdge` | white, black | a menu tile's light from above (0.24 to 0) and its hairline edge (0.08) |
| `chrome` | `ringHighlight` | white | the organic ring's lit edge in the dark appearance (0.18 to 0.53) |
| `chrome` | `onAccentFixed` | white | text and symbols on an accent fill that stayed white in the older themes; checked at 4.5:1 on `accent` when set |
| `chrome` | `tabToday`, `tabSleep`, `tabHealth`, `tabOther` | `#007AFF`/`#0A84FF`, `#5856D6`/`#7D7AFF`, `#13896B`/`#3DDC97`, `#0071A4`/`#64D2FF` | the tab tints under `tabBar.tint` `areas`; Training and Nutrition take `palette.areas`. A theme with `accent` tints every tab with its accent |

Lumen sets its sky and settle to its canvas, `tileGloss` and `ringHighlight` to `#FFFFFF00` and `onAccentFixed` to its
`onAccent`.

## Palette, controls and section label

All three groups and every key in them are optional; a theme that leaves them out draws exactly as before. They apply
in the new design only. Swift reads them through `ThemePalette.active`, `ThemeControls.active` and
`ThemeSectionLabel.active`, Android through `ForgeMetrics.palette`, `controls` and `sectionLabel`.

| Group | Key | Default | Where |
|---|---|---|---|
| `palette` | `chargeLine`, `effortLine`, `restLine` | the chart style's | `StrandPalette.chargeColor`, `effortColor`, `restColor` (charts, Trends lines, tiles) and their deep and bright tones, mixed from the line colour |
| `palette` | `ringEffort`, `ringRest` | the chart style's | the living Effort and Rest rings (`StrandPalette.organicEffort`, `organicRest`) |
| `palette` | `chargeDepleted`, `chargeLow`, `chargeModerate`, `chargePrimed`, `chargePeak` | the chart style's | Charge's colour per band (`StrandPalette.chargeBandColor`: the living Charge ring and every tint that names a Charge) |
| `palette` | `metricCyan`, `metricPurple`, `metricAmber`, `metricRose` | the chart style's | the per-measure accents (tiles) |
| `palette` | `areas` | each call site's | a screen area's chrome: `weight`, `training`, `nutrition`, `stress`, `energy`, `insights`, `cycle`, `health`, each `{accent, ink, on}`, every key optional. `accent` fills buttons, rings, page pictures, badges and symbols; `ink` is words and small marks on a card (else `accent`; 4.5:1 on `surface`); `on` is text on an `accent` fill (4.5:1). Swift `ThemeArea.<area>.accent(or:)`, `ink(or:)`, `onAccent(or:)` |
| `palette` | `status` | each call site's | `warning` and `alert`: the chrome of the header's new-items dot, an off-range badge or chip, a Momentum mark of caution or concern; words on a card too (4.5:1 on `surface`). `good`: a good verdict (in range, "helps", on goal, younger than the calendar), as fill and as words (4.5:1 on `surface`); without it a good verdict takes Charge's colour and ink. The positive status green (`StrandPalette.statusPositive`, Android `forgePositive()`) follows it too, else the chart style's. Swift `ThemePalette.warning(or:)`, `alert(or:)`, `good(or:)` |
| `palette` | `chartRange` | the positive green | the normal-range band behind a trend line (`TrendChart`). Swift `ThemePalette.chartRange(or:)` |
| `palette` | `accentFill` | the accent, or `intake.food` in the food log | shapes filled with it that carry no words: the Core Battery, the food log's day ring, week rings and macro bars. May be brighter than `accent`, which is also text. Swift `ThemePalette.accentFill(or:)`, Android `forgeAccentFill(or)` |
| `controls` | `buttons` | `tinted` | `filledPill`: a screen's main button (`NoopButtonStyle` primary, `.noopProminent`), a prominent `ForgeChip`, a system segmented control's chosen segment and the app's own `SegmentedPillControl` are filled with the accent, their text in `onAccent` |
| `controls` | `icons` | `tile` | `plain`: a menu symbol (`MenuSymbolTile`, so Settings, You and the menus) is a line symbol in the accent without its tile; a colour that means something keeps its own. The same holds for You's bedtime symbol, the Insights behaviour marks (in `areas.insights`) and Momentum's mark on Today (accent; caution and concern in `status`) |. `colored`: the same line symbol in its topic's colour
| `controls` | `lines` | `page` | the trend lines of the metric tiles on Today and Health: `page` draws every line in its tab's tint, `measure` draws each in its measure's colour, the one its symbol has |
| `controls` | `cards` | `surface` | `tinted`: a card with a colour of its own (a metric tile, a Health tile) lays it over its surface and takes it for its rim, any other card its tab's tint, fainter (`ThemeCardTint`); `surface` leaves every card in the theme's surface; `open` draws no card, a group stands on the page itself (unless the system reduces transparency), for a theme whose page is a place, as Tarn. No field of the editor uses it. |
| `sectionLabel` | `uppercase`, `tracking` | `false`, `0` | `ForgeSectionTitle` and `strandOverline` in the new design |
| `sectionLabel` | `style`, `role` | `title3`, `section` | the label's text style (`largeTitle` to `caption2`) and font role |
| `sectionLabel` | `tone` | `primary` | `primary`, `secondary` or `tertiary` text |

Colours with a fixed meaning across themes stay out of the palette: the food log's calories and macronutrients, the
nutrient hues, heart-rate zones, cycle phases, the coloured ring style's traffic light
(`StrandPalette.coloredRingTint`), sport colours (`AppleInspiredColors`), the Energy ring's three parts and good and bad
status. Training's orange, Nutrition's sand and the Energy page's flame are area chrome (`areas`). The full list of
sites kept fixed is `docs/fork/design/THEME_TOKEN_MAP.md`, "Meaning colours kept fixed".

## Page glow and tab bar

Both groups are optional and change the look only, never the layout or the bar's shape. A theme without them draws
exactly as before themes (no glow, the platform's own bar, no fade). Swift: `ThemePageGlow`, `ThemeTabBar` and
`Theme.resolvedTabBar` (`ThemeShell.swift`); Android: the same classes and `ForgeMetrics.pageGlow`, `tabBar`,
`tabBarContentFade`.

| Group | Key | Default | Meaning |
|---|---|---|---|
| `pageGlow` | `color` | required | the glow's colour; drawn from the top edge by `ForgeBackground` on iOS, under no photo |
| `pageGlow` | `height` | required | the share of the screen's height it reaches, 0.1 to 1 |
| `pageGlow` | `opacity` | required | the colour's strength at the top edge, 0 to 1 |
| `pageGlow` | `tabs` | none | optional per-tab colours (`today`, `training`, `sleep`, `health`, `nutrition`) over `color` |
| `tabBar` | `fillOpacity` | null | null keeps the platform's bar; else the bar's fill, the canvas at this opacity |
| `tabBar` | `strokeOpacity` | null | null keeps the platform's hairline; else `chrome.tabBarBorder` at this opacity |
| `tabBar` | `contentFade` | 0 | points above the bar over which a tab's page fades into its canvas, 0 to 160; 0 draws no fade |
| `tabBar` | `tint` | `accent` | the open tab's colour: `accent` on every tab, or `areas`, each area its own (`chrome.tabToday` and its neighbours). Not part of the bar's look: a `tabBar` with only `tint` keeps the platform's bar |

The iPhone also lays the glow, at half strength, behind the shell's sheets (`ForgeSheetBackdrop`), and a theme whose
`caption` role is not the system's sets the tab labels in that face.

Lumen also turns its card's glass down to a hint (`card.glass` 0.025 to 0): over its flat canvas the earlier 7.5 % to
4.5 % white lifted every card to a light grey. A card whose theme has a rim and no shadow (Lumen) draws Today's rings
card as every other card (surface, glass, rim) instead of the dark chamber.

## Typography

Optional, every key optional; a theme without it draws exactly as before. Swift: `ThemeTypography.active`
(`ThemeTypography.swift`), Android `ForgeMetrics.typography` (tokens only).

| Key | Default | Meaning |
|---|---|---|
| `headerTitleScale` | 1 | the tab header's title (`ForgeFont.headerTitle`) against its title3 size, 1 to 2, in the title role |
| `unitScale` | null | a figure's unit (ms, bpm, h) as a share of the figure's size, 0.3 to 1, in the figure face (`ForgeFont.unit`); null keeps each call site's unit font |
| `unitWeight`, `unitTone` | null | the unit's weight and text tone while `unitScale` is set (null: regular, the call site's colour) |
| `figureWeightStep` | 1 | how many weights heavier a themed figure draws from 24 and (twice) under 24 points; 0 keeps the figure weight at every size |
| `figureScale` | 1 | a themed figure's size against its call site's, 0.8 to 1.4: over 1 for a condensed face, whose figures read small at the size the system face needs. A theme that keeps the default figure face ignores it |

Lumen: 1.35, 0.5, light, secondary, 0. The themed section label (`ThemeSectionLabel`) also reaches the shared section
headers (`Text.themedSectionLabel`: Training's sections, Your plans, Food's section header, a score page's history
section, Health's vitals head, the Settings group titles); a card's own title keeps its font. A segmented control's
words take the label role's family when the theme sets it (`ThemeControlChrome`).

## Colours

A colour is `"#RRGGBB"` or `"#RRGGBBAA"` for both appearances, or `{"light": …, "dark": …}`. Upper or lower case;
the generator writes upper case. Kotlin receives `0xAARRGGBB`.

- Chrome: `canvas`, `surface`, `surfaceTop`, `surfaceBottom` (the card's quiet vertical gradient), `inset`,
  `border`, `borderHighlight`, `divider`.
- `accent` and `onAccent`: both a colour, or both `null` to follow the wearer's accent choice (Colorful).
- Text: `primaryText`, `secondaryText`, `tertiaryText` (translucent greys are composited over the fill).
- Data: `charge`, `effort`, `rest` and their inks `chargeInk`, `effortInk`, `restInk` (words and small marks). `chargeInk` also says "good" (in your range, helps, younger) and `effortInk` "look here", so a theme whose Charge is not a good-looking colour for that, such as Anvil's gold, keeps `chargeInk` green.
  Android keeps its own design-system data colours while a theme's data colours equal the iPhone's defaults.

Every theme passes one check, the table `CONTRAST_CHECKS` in the generator, which the core's `ThemeDocument` reads too.
Light and dark are measured separately, WCAG relative luminance with alpha composited over the opaque fill:

| What | On | At least |
|---|---|---|
| `primaryText`, `secondaryText`, `tertiaryText` | `canvas`, `surface`, `surfaceTop`, `surfaceBottom`, `inset` and, for a card with glass, the surface under its lit top | 4.5 |
| `onAccent`, `chrome.onAccentFixed` | `accent` | 4.5 |
| `chargeInk`, `effortInk`, `restInk`, an area's `ink` (its `accent` when it has none), `palette.status` | `surface` | 4.5 |
| an area's `on` | its `accent` | 4.5 |
| `accent`, `charge`, `effort`, `rest`, the palette's lines, rings, bands and measures, an area's `accent`, `rating` | `surface` | 3 |
| two neighbouring `sleepStages.colors` (awake, REM, light, deep) while `mark` is `plain` | each other | 1.5 |

A bundled theme that misses is refused by the generator, and has to reach more in two places (`BUNDLED_FLOORS`): main
text 12, accent 4.5. An import is warned and accepted. Both say the colour, what was measured, what is wanted and what to
change, with a colour near the given one that passes. A theme with a forced scheme still carries both appearances: give
one hex.

## Fonts

Roles: `figure`, `title`, `section`, `headline`, `body`, `label`, `caption`, `editorial`. Each is
`{"family": string, "weight": name}`, weight one of `ultraLight`, `thin`, `light`, `regular`, `medium`, `semibold`,
`bold`, `heavy`, `black`. Sizes and letter spacing stay with the call sites (text styles); a role carries no tracking
(the key was never drawn and is gone; a file that writes it is rejected).
A literal text style at a call site maps to a role by one rule (`ThemeFonts.role(style:weight:design:)`, mapping in
`docs/fork/design/THEME_TOKEN_MAP.md`); Android names its sizes on a ladder (`ForgeDisplaySize`), not in the theme.

- Families `system`, `system-rounded` and `system-serif` are the platform faces (on Android: Inter, Nunito and the
  platform serif). Any other name is an installed family; a family that is not installed falls back to the
  system face of the role's default, so a theme never draws in a missing font. A bundled theme may name only a
  system face or a bundled family (`gen_themes.py` refuses any other); an imported theme may name any, and falls
  back when the family is missing.
- A role equal to its default (`DEFAULT_FONTS` in the generator, `ThemeCatalog.defaultFonts` in code) draws
  exactly what each call site drew before themes, with that site's own weight. A changed role sets the family and
  weight for every use of it.
- `figure`: its weight applies from 40 points up; figures from 24 points draw one weight heavier, smaller ones two
  (the default `light` gives light, regular and medium).

## Script fallback

`scriptFallbacks` maps a script (`latin`, `latin-ext`, `cyrillic`, `greek`, `vietnamese`) to a bundled family that
covers it, by `manifest.json`; `gen_themes.py` refuses any other. Lumen writes `{"cyrillic": "Onest"}`, because
Outfit, Instrument Sans and Instrument Serif have no Cyrillic and the app ships Russian; the others that need it write
their own. One rule on both platforms (iOS `ThemeFonts.choice`, Android `themeFontChoice`): when the app language needs a
script (`ThemeFontScript.required(forLanguage:)`) that a themed role's bundled family lacks and the theme names a
fallback for that script, the role draws in the fallback at the same weight, moved to the nearest weight the
fallback has. Which scripts a language needs is one table, `LANGUAGE_SCRIPTS` in the generator, written into both
catalogues (`ThemeDefaults.languageScripts`, `ThemeDefaults.LANGUAGE_SCRIPTS`). Every role takes it, figures too (month names and units in figure roles). A role at its default, a
system face and an installed family keep their own. The app language is, on iOS, the localisation the app resolves
(`Bundle.main.preferredLocalizations.first`, else `Locale.preferredLanguages.first`), read again after a locale
change; on Android the app's current locale (`Locale.getDefault()`, which `AppLanguagePrefs` sets), with the type
cached per theme and language.

## Widget set

`widgetSet` names one extra set of Today widgets: `lumen`, or `forge` for the same pieces in the Forge theme's own
colours, by day and by night (`LumenTones`; `WIDGET_SETS` in the generator, written into `ThemeDocumentRules.widgetSets`; `gen_themes.py` and `ThemeDocument` refuse any other). Lumen writes `"lumen"`, Forge `"forge"`;
the other themes leave the key out. While a theme that names a set is chosen, Today's add sheet offers that set's
widgets in their own section (iOS `StrandiOS/Forge/Lumen/`). Under a theme without it, placed widgets of the set are
not drawn and edit mode does not show them, but they stay in the stored layout and return with a theme that names the
set. A copy of a theme and an imported file keep the key like any other optional key (`Theme.widgetSet`, Android
`Theme.widgetSet`). It is not a look: the editor's appearance groups never drop it.

## Defaults

Every default a key left out takes is written once, in the generator (`RADIUS_LADDER`, `SPACING_LADDER`,
`DEFAULT_CONTROLS`, `DEFAULT_SECTION_LABEL`, `DEFAULT_TAB_BAR`, `DEFAULT_TYPOGRAPHY`, `SCENE_FLAGS`,
`LANGUAGE_SCRIPTS`), and generated into `ThemeDefaults` in both catalogues; the Swift and Kotlin types read them from
there and carry no literal of their own.

## Themes at runtime

The bundled themes are compiled in; a theme that does not ship (an import, an editor's draft) is registered while the
app runs. On iOS `ThemeStore.register(_:)` clamps it into the ranges and adds it, or replaces the one registered
under its id; a bundled id or an id outside the pattern is refused. `ThemeStore.unregister(id:)` removes it.
`ThemeStore.select(_:)` sets the selection, an id (`noop.forgeDesign.colorProfile`): an id no theme is known by stays
selected and draws `colorful` until a theme of it is registered. The theme drawn now is one immutable reference,
`ThemeStore.current` (`ResolvedTheme`), replaced when the selection, the skin or the selected registered theme changes;
read it once per operation. `ThemeStore.didChange` is posted after such a change, and the system controls are
dressed again then (`ThemeControlChrome`). Android has the same registry (`ThemeRegistry`) and an id-based
`ForgeColorProfile`. One theme file is a complete theme: names, previews (`Theme.previewSwatches`), the day sky, the
atmosphere, the tab tints and the accent choice all come from its data. The wearer's own themes are theme files in the
App Group's `Themes` folder (iOS `UserThemeFiles`), registered by the app and the widget extension at launch;
the app's `UserThemeStore` imports, edits, exports and deletes them.

## Ranges

`ThemeLimits` (both languages, generated from `LIMITS`) holds the ranges. A bundled theme must lie inside them; an
imported theme will be clamped into them (`Theme.clamped()`).

## Bundled fonts

The fonts live once, in `Sources/StrandDesign/Resources/Fonts/Bundled/<Directory>/`, each family beside its
`OFL.txt`, listed in `manifest.json` there (family, files with size and sha256, scripts, tabular figures, variable,
weight range). SwiftPM copies the `Fonts` folder as it is (`.copy`), so the directories and the licence files
survive. `Tools/gen_font_assets.py` checks the manifest against the files and writes:

- `Sources/StrandDesign/Generated/ThemeFontCatalog.swift`, read as `ThemeFonts.catalog`. `ThemeFonts.registerBundled()`
  registers every file of it with CoreText for the process, once; the app and the widget extension call it at
  launch. `ThemeFonts.resolvedFamily(_:)` finds a family by name, case and spaces ignored.
- `android/app/src/main/java/com/noop/ui/forge/ThemeFontCatalog.kt`, and a byte copy of every font and licence under
  `android/app/src/main/assets/fonts/<Directory>/`. Android loads them from the assets (`ThemeFontFiles`), not from
  `res/font`: the assets keep the file names and one variable file serves every weight through its `wght` axis.
  Git stores the copy once, as the same objects.

`--check` fails on a stale generated file, a copy that differs and a stray file. Scripts are `latin`, `latin-ext`
(Latin Extended-A: Polish, Czech, Turkish), `cyrillic`, `greek`, `vietnamese`; `ThemeFontScript.required(forLanguage:)`
names those an app language needs. `tabularFigures` is the `tnum` feature, which the figure roles want.

## Score rings

`ring.style` names the kind of ring for Charge, Effort and Rest (`ScoreRingStyle` on both phones):

| Style | Drawing |
|---|---|
| `organic` | the living rings, the only kind that moves |
| `classic` | still arcs with a soft shading |
| `colored` | flat rings in fixed colours, whatever the theme's (not offered in the editor) |
| `neon` | a crisp arc with a soft light, the number in the ring's colour in the dark appearance |
| `segments` | 36 blocks (28 on a small ring) that light up with the score |
| `dial` | a hairline circle, a fine arc and a point at the score |
| `gauge` | an arc of three quarters, open at the bottom |
| `level` | a disc that fills from below |
| `figure` | no ring: the score's symbol over a large number |

`thickness` shows on `classic`, `colored`, `neon`, `segments`, `dial` and `gauge`. The wearer's setting (Appearance,
Score rings, `noop.scoreRingStyle`) is "From the theme" by default and draws the theme's kind, or `organic` when the
theme names none. A fixed kind chosen there wins over the theme. Choosing a theme that names a kind puts the setting
back to "From the theme" (`ScoreRingStyle.adopt`), so a chosen theme always shows the rings it was drawn with.

## Import check

A theme file that does not ship is checked in the core, the same way on both phones: `ThemeDocument.validate(_:
knownFontFamilies:reservedIds:)` in StrandCore, reached on Android through the core op `theme.validate`
(`{"path": …}` or `{"json": …}`, with `knownFonts` and `reservedIds` lists; it answers `{json, id, name, issues}` or
`{"error": "badArgs" | "unreadable"}`; with `carryUnknownKeys` it also answers `kept`, the checked file with the source's
unknown keys put back). The editor's write-back of a changed value is `ThemeDraftRules.apply` in the core (op
`theme.draft.apply`, `{json, draft, original}` answering `{json}`), so both editors derive the same card, ink and corner
values. The editor's card style is one of three presets (`ThemeCardPreset`: `flat`, `outlined`, `glass`), each a whole
`card` group written when the wearer picks it; a theme whose card matches none (op `theme.card.preset` answers
`{preset: null}`) keeps its own until then. A new Recovery colour also moves `palette.chargeModerate`, `chargePrimed`
and `chargePeak`, so the Charge ring always follows the editor: when all three are shades of the old one (within 20° of
its hue, as Lumen's blues are) each keeps its hue step, saturation ratio and lightness step; otherwise (a ramp of
different hues, or no bands) they become a darker shade, the colour itself and a lighter one. `chargeDepleted` and
`chargeLow` keep their warning colours. The Effort and Rest rings draw `ringEffort` and `ringRest`, which the editor
writes with a picked colour, also into a theme that had left them to the chart style. The ring kind and thickness go to
`ring.style` and `ring.thickness`, whether the rings have colours of their own to `ring.own`, and those colours to
`ring.kept` while they are switched off. A file without `ring.own` is read from its colours. Its keys, enums, ranges and required sets are generated by `gen_themes.py` into
`Packages/StrandCore/Sources/StrandCore/Generated/ThemeDocumentRules.swift`, from the same tables as the bundled
catalogues; `--check` covers that file too.

Against a bundled theme an import may also leave out `schema` (read as 1), `order` (100, clamped to ±1000000),
`colors.accent` with `colors.onAccent`, `card.glass` and `ring.trackOpacity` (each read as null), which is the shape
`JSONEncoder().encode(theme)` writes. Any error refuses the file; a warning keeps it. When nothing is an error the
answer's `json` is the canonical file: `schema` and `order` written, every colour as `{light, dark}` in upper case, every
default filled, numbers clamped, unknown keys dropped, an optional group left out absent, keys sorted, two spaces,
whole numbers without a point (byte for byte `gen_themes.py`'s `canonical_text`). It decodes with `JSONDecoder` into
`Theme`, and it is the file an export writes.

Each issue has a `severity`, a stable `code`, a `path` (`colors.canvas`, `scene.sky[2].hour`; empty for the whole
file) and `args`, listed here in order, for the apps to word in their language. `lowContrast`, `stagesTooClose` and
`unknownBackground` also carry `advice`, one English sentence with the measured and the wanted value and what to change
(`ThemeIssue.advice`, the generator's own words for a bundled theme).

| Code | Severity | Args | When |
|---|---|---|---|
| `notJSON` | error | | not JSON (or invalid UTF-8, a lone surrogate, a number out of range, text after the value) |
| `tooLarge` | error | size, limit | larger than `ThemeDocument.maxBytes` (256 KiB) |
| `tooDeep` | error | limit | nested deeper than 16 levels |
| `wrongSchema` | error | value, known | `schema` is not 1 |
| `missingKey` | error | | a required key is missing |
| `wrongType` | error | expected (`object`, `array`, `string`, `number`, `integer`, `boolean`, `colour`) | a value of the wrong type, `null` included where it is not allowed |
| `unknownValue` | error | value, then every allowed value | a value outside its enum (scheme, weight, cap, style, ...) |
| `badHex` | error | value | a colour that is not `#RRGGBB` or `#RRGGBBAA` |
| `badId` | error | value | an id outside the pattern |
| `reservedId` | error | id | an id in `reservedIds` |
| `nameEmpty` | error | | a name of only spaces |
| `nameTooLong` | error | limit | a name longer than 40 characters |
| `familyName` | error | limit | a font family that is empty or longer than 64 characters |
| `accentPair` | error | `accent`, `onAccent` | one of the two set, the other null |
| `skyFrames` | error | min, max, count | `scene.sky` with fewer than 2 or more than 24 keyframes |
| `skyHours` | error | hour (a keyframe), or first, last (`scene.sky`) | hours that do not rise, or do not run from 0 to 24 |
| `outOfRange` | warning | value, low, high | a number outside its range (Ranges); `json` holds it clamped |
| `unknownKey` | warning | | a key the schema does not know; dropped |
| `duplicateKey` | warning | | a key written twice in one object; the last value counts |
| `unknownFont` | warning | family | a family that is neither a system face, nor bundled, nor in `knownFontFamilies` (case and spaces ignored); kept, and the device draws the role's fallback |
| `lowContrast` | warning | scheme, fill, ratio, floor, a colour that passes (or empty) | a pair of the check under its floor (see Colours); fills `canvas`, `surface`, `surfaceTop`, `surfaceBottom`, `inset`, `surfaceUnderGlass`, `accent` |
| `stagesTooClose` | warning | scheme, the neighbour, ratio, floor | two neighbouring sleep stages under 1.5 with `mark` `plain` |
| `unknownBackground` | warning | value, then every known name | a `background` this app does not have; it draws none |
| `scriptFallbackUncovered` | warning | family, script | a `scriptFallbacks` family that is not bundled or does not cover its script |
| `scriptUncovered` | warning | family, script | a role in a bundled family that lacks a script an offered app language needs (`AppLanguageCatalog`, `LANGUAGE_SCRIPTS`: Cyrillic, Latin Extended-A), with no fallback covering it; an imported family's coverage is not judged |

`reservedIds` is the caller's: the bundled ids on an import, nothing (or the other themes' ids) on an export or an
edit. `ThemeDocument.newID(from:taken:)` makes an id from a name (accents folded, other characters as `-`, numbered
`-2`, `-3`, ... past `taken`). `gen_themes.py` writes every bundled theme into `Packages/StrandCore/Tests/ThemeFixtures/`
twice, `canonical/` (what `validate` returns) and `export/` (what `JSONEncoder` writes); StrandCore's
`ThemeDocumentTests` and StrandDesign's `ThemeDocumentRoundTripTests` hold the core, the decoder and the encoder to them.
