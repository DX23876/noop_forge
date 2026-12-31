# Theme token map: every remaining font and radius literal and its token (2026-12-23)

The first migration rounds moved fonts and radii onto tokens only where an existing token drew the same thing. This
page gives every literal that stayed a token that draws **exactly** the same under the five calm and colourful
themes (same text style or size, weight and design; same corner), so the rest of the migration is mechanical. Lumen
and any later theme then reach these spots too. The tokens live in `StrandiOS/Forge/ForgeTheme.swift`
(`ForgeFont`, `ForgeRadius`), `Packages/StrandDesign/Sources/StrandDesign/ThemeFonts.swift` (the font rule),
`android/.../ui/forge/ForgeTheme.kt` (`ForgeDisplaySize`, `ForgeMetrics`) and the theme files
(`Packages/StrandDesign/Themes/*.json`, `radii`).

How to apply: replace the literal by the token in the same place, keep every other argument (`.monospacedDigit()`,
`lineHeight`, `color`, `fontFeatureSettings`, `style: .continuous`). Never pick a token whose default differs from
the literal, even by a point: that is a visual change and needs the owner and a photo round. A literal with no
token below stays, with `// theme-ok: <reason>` when the gate (`Tools/check_theme_tokens.py`) should not count it.

## iOS fonts

### The rule

A literal `.system(style, design:, weight:)` maps to a role by one rule, `ThemeFonts.role(style:weight:design:)`:

| Literal | Role a theme sets |
|---|---|
| `design: .rounded`, style `.title3` or larger | `title` |
| `design: .rounded`, smaller style | `figure` (weight: the figure weight for the style's size) |
| `design: .serif` | `editorial` |
| default design, style `.title3` or larger | `section` |
| default design, `.headline` | `headline` |
| default design, weight semibold, bold, heavy or black | `label` |
| default design, `.footnote`, `.caption`, `.caption2` otherwise | `caption` |
| default design, `.body`, `.callout`, `.subheadline` otherwise | `body` |

While the theme leaves that role at its default, the token draws the literal itself (`.system(style, design:,
weight:)`, a missing weight staying the style's own: semibold for `.headline`). A themed role takes its family and
weight.

### Generic tokens

| Literal | Token |
|---|---|
| `.system(.S)` | `ForgeFont.text(.S)` |
| `.system(.S, weight: .W)` | `ForgeFont.text(.S, .W)` |
| `.system(.S, design: .rounded)` | `ForgeFont.roundedText(.S)` |
| `.system(.S, design: .rounded, weight: .W)` | `ForgeFont.roundedText(.S, .W)` |
| words in `.system(.headline, design: .rounded, weight: .W)` (a filled button, a question) | `ForgeFont.headlineWord(.W)` |
| `.system(size: N)`, `.system(size: N, weight: .W)`, `.system(size: N, weight: .W, design: .D)` on text | `ForgeFont.fixed(N)`, `ForgeFont.fixed(N, .W)`, `ForgeFont.fixed(N, .W, design: .D)` |

`ForgeFont.fixed` does not follow Dynamic Type, as `.system(size:)` does not. `ForgeFont.rounded(N, .W)` does
follow it (up to 1.5 times, below 34 points), so it is **not** a replacement for `.system(size: N, ..., design:
.rounded)`.

### Named tokens (use these where they apply; they equal the generic form)

| Literal | Token |
|---|---|
| `.system(.callout, weight: .semibold)` | `ForgeFont.calloutStrong` |
| `.system(.body, weight: .semibold)` | `ForgeFont.bodyStrong` |
| `.system(.subheadline, weight: .semibold)` | `ForgeFont.rowLabel` |
| `.system(.footnote, weight: .semibold)` | `ForgeFont.footnoteStrong` (same font as `ForgeFont.overDate`, which stays for dates over a title) |
| `.system(.caption, weight: .semibold)` | `ForgeFont.captionStrong` |
| `.system(.caption2)` | `ForgeFont.micro` |
| `.system(.caption2, weight: .semibold)` | `ForgeFont.microStrong` |
| `.system(.caption2, weight: .medium)` | `ForgeFont.axis` |
| `.system(.headline, design: .rounded, weight: .bold)` | `ForgeFont.headlineFigure` |
| `.system(.subheadline)`, `.system(.subheadline, weight: .regular)` | `ForgeFont.body` |
| `.system(.footnote)`, `.system(.footnote, weight: .regular)` | `ForgeFont.caption` |
| `.system(.headline)`, `.system(.headline, weight: .semibold)` | `ForgeFont.cardTitle` |
| `.system(.title3, weight: .bold)` | `ForgeFont.section` |
| `.system(.title3, design: .rounded, weight: .bold)` | `ForgeFont.headerTitle` |
| `.system(.body, design: .serif)` | `ForgeFont.editorial` |

Every other combination takes the generic form, for example `.system(.callout)` becomes `ForgeFont.text(.callout)`,
`.system(.footnote, weight: .medium)` becomes `ForgeFont.text(.footnote, .medium)`, `.system(.title2, design:
.rounded, weight: .bold)` becomes `ForgeFont.roundedText(.title2, .bold)`, `.system(.caption, design: .rounded)`
becomes `ForgeFont.roundedText(.caption)`.

The same applies where the font is passed as a value (`font: .system(...)`, `let f = Font.system(...)`), and to the
short forms, which the gate does not count but which a theme cannot reach either: `.font(.S)` is `.system(.S)` and
`.font(.S.weight(.W))` is `.system(.S, weight: .W)` (`.font(.footnote)` becomes `ForgeFont.caption`,
`.font(.subheadline.weight(.semibold))` becomes `ForgeFont.rowLabel`).

### iOS fonts that stay literal

- A symbol's size: `.font(...)` on an `Image(systemName:)` (the glyph follows the font, a theme must not change it).
  A `.font` on a `Label` or an `HStack` of glyph and words is text and takes the token.
- `.system(.S, design: .monospaced)`: a monospaced figure the theme faces cannot draw. Mark it `// theme-ok:
  monospaced`.
- Text drawn in a `Canvas`, a `GraphicsContext`, a `UIGraphicsPDFRenderer` or with `UIFont` (charts, PDF export).
- `ForgeFont.rounded(N, .W)` and `ForgeFont.figure(N)` calls: they already are tokens.

## Android fonts

### The size ladder

Sizes are not theme data: a theme changes the face, the size stays with the call site. A `Forge.type.R.copy(fontSize
= N.sp, ...)` keeps its role `R` and names its size with `ForgeDisplaySize`:

| `N.sp` | `ForgeDisplaySize.` | iOS meaning |
|---|---|---|
| 9 | `micro` | a badge count, a chart grid label |
| 10 | `tiny` | a line under a small tile |
| 11 | `caption2` | `.caption2` |
| 12 | `caption` | `.caption` |
| 13 | `footnote` | `.footnote` |
| 15 | `subheadline` | `.subheadline` |
| 16 | `callout` | `.callout` |
| 17 | `headline` | `.headline`, `.body` |
| 20 | `stat` | `.title3` |
| 22 | `title2` | `.title2` |
| 24 | `figureSmall` | a small figure |
| 26 | `figureMedium` | a figure beside a label |
| 28 | `title` | `.title` |
| 30 | `figureLarge` | a timer, a vital's figure |
| 34 | `largeTitle` | `.largeTitle` |
| 36 | `display` | a day's total |
| 40 | `largeTitleLine` | a large head figure |
| 46 | `hero` | a page's hero figure |
| 48 | `heroLarge` | a circuit's countdown |
| 52 | `heroMax` | the largest figure |

Example: `Forge.type.caption.copy(fontSize = 11.sp)` becomes `Forge.type.caption.copy(fontSize =
ForgeDisplaySize.caption2)`; `Forge.type.title1.copy(fontSize = 52.sp, fontWeight = FontWeight.Bold)` becomes
`Forge.type.title1.copy(fontSize = ForgeDisplaySize.heroMax, fontWeight = FontWeight.Bold)`.

`lineHeight = N.sp` may stay a number (the gate does not count it).

### Android fonts that stay literal, or need a decision

- `fontSize = 25.sp` (`ForgeDashboards.kt`, one site): no step. Keep it, `// theme-ok: dashboard figure, no step`,
  until its iOS twin is checked.
- A bare `TextStyle(fontSize = 11.sp, color = ...)` for a chart axis (`ForgeSleepTrend.kt`): it draws the platform
  face, not Inter. `Forge.type.caption.copy(fontSize = ForgeDisplaySize.caption2, color = ...)` is the token but
  changes the face (to Inter, as iOS's SF), so it needs a photo round; until then `// theme-ok: chart axis`.
- Text measured for a `Canvas` (`TextMeasurer`, `drawText`, `Paint`, `textSize`): the gate exempts it.
- `Icon(...)` sizes: a glyph, not text.

## Radii (both platforms)

The theme's `radii` carries five roles and a ladder. The ladder's defaults are the numbers the screens drew; the five
older themes keep them. Lumen rounds its larger steps toward the reference (`tile` 22, `sheet` 26, `feature` 24,
`xxl` 26, `card` 22). The rule for a card-like shape: a hero card or a large picture is `feature` (`xxl` for the
largest stage), a tile in a grid and a stat tile are `card` (a board tile `tile`), a hand-drawn sheet is `sheet`
(`panel` for a large panel). Every Forge card and tile now reads a token (`ForgeCardSurface(radius:)` included); the
system sheet's own corner is the platform's.

| Literal | iOS `ForgeRadius.` | Android `ForgeMetrics.` | Use |
|---|---|---|---|
| 4 | `xs` | `xsRadius` | a small mark or fill in a card: a bar, a lane, a swatch |
| 6 | `s` | `sRadius` | a small block: a lane's well, a badge, a thumbnail |
| 8 | `m` | `mRadius` | a chip, a small tile |
| 9 (a hand-drawn segmented control's track) | | `segmentRadius` (`control` - 1) | Android only |
| 7 (that control's thumb, inside a 2 dp padding) | | `segmentThumbRadius` (`control` - 3) | Android only |
| 10 | `inner` (a block in a card), `control` (a field, a menu) | `innerRadius`, `controlRadius` | by meaning |
| 12 on a button that is not a capsule | `button` | `buttonRadius` | |
| 14 on a card or a card-like block | `card` (`panel` for a sheet) | `cardRadius` (`panelRadius`) | |
| 16 | `l` | `lRadius` | a large tile, a row block |
| 18 | `tile` | `tileRadius` | a board tile (a plan day, a quick action) |
| 20 | `sheet` | `sheetRadius` | a dialog or sheet drawn by hand |
| 22 | `xl` | `xlRadius` | a soft card, an explainer block |
| 24 | `feature` | `featureRadius` | a large picture or feature card |
| 28 | `xxl` | `xxlRadius` | the largest stage, a hero card |
| half the height of the shape | `Capsule()` | `RoundedCornerShape(50)` (percent) | a pill: Android's 17 on a 34 dp box |

iOS forms: `RoundedRectangle(cornerRadius: 6, style: .continuous)` becomes `RoundedRectangle(cornerRadius:
ForgeRadius.s, style: .continuous)`; `.rect(cornerRadius: 4)` becomes `.rect(cornerRadius: ForgeRadius.xs)`;
`.cornerRadius(6)` becomes `.cornerRadius(ForgeRadius.s)`; `forgeCard(radius: 22)` becomes `forgeCard(radius:
ForgeRadius.xl)`. Android: `RoundedCornerShape(8.dp)` becomes `RoundedCornerShape(ForgeMetrics.mRadius)`.

New code names one of four steps instead (`ThemeCorner`: small, control, card, sheet; `SCHEMA.md`, Corner steps).

A pill only when its height is fixed at twice the radius; otherwise keep the number.

### Radii that stay literal

- Hairline marks and strokes of 3 points or less (2, 2.5, 3 on both platforms, 1 on Android) and `0.dp`.
- An icon tile whose corner is a share of its own size (Android 8.4 on 30 dp, 14 on 46 and 60 dp, 12 on 44 and 76 dp,
  11 on 40 dp, 7 on 26 dp): a theme must not round one tile size and not the next. `// theme-ok: icon tile`.
- 5 (iOS stage lanes and strength bars, Android once) and 11 on a chip (Android `ForgeTodayStatus.kt`,
  `ForgeMomentumCard.kt`): no step; keep until the iOS twin is checked, as moving them to 4 or 6 is a visual change.
  The same for 12 on anything that is not a button (Android rows and pictures).
- iOS's 30 in `Food/Plan/DietPlanView.swift`: a rounded box on purpose, not a capsule (its lines wrap).
- The tab bar's 32 (Android `ForgeShell.kt`): a theme never changes the tab bar's shape.
- Drawings: `Strand/Forge/ForgeExplainerDrawings.swift` (5, 7, 12, 22 inside a picture) and every `Path(roundedRect:)`
  in a `Canvas` or `GraphicsContext`.
- A shadow's `radius:` and a blur radius: not a corner.

## Area and status colours (iOS, 2026-12-23)

A theme's `palette.areas`, `palette.status` and `palette.chartRange` (`Packages/StrandDesign/Themes/SCHEMA.md`) reach
these sites; a theme without them draws every site as before.

| Site | Token |
|---|---|
| Weight page (picture, ring, milestones, filter symbol, trend line): `WeightDetailView.weightTint` | `areas.weight.accent` |
| Training's orange everywhere: `ForgeColor.trainingAccent`, `onTrainingAccent` | `areas.training.accent`, `.on` |
| Nutrition's sand: `ForgeColor.nutritionAccent`, `onNutritionAccent`, `nutritionInk` (Lumen leaves it) | `areas.nutrition` |
| Stress page picture (`StressView`) | `areas.stress.accent` |
| Energy page picture and its empty card's flame (`ForgeEnergyView`) | `areas.energy.accent` |
| Insights and "Learned about you" page pictures; Insights behaviour marks under plain symbols | `areas.insights.accent` |
| Cycle: "Turn on cycle tracking" button, the topic cards' and the topic page's symbol | `areas.cycle.accent`, `.on` |
| Health: the Live readings row's symbol | `areas.health.accent` |
| The header's new-items dot (`ForgeHeaderIcon.glow`) | `status.warning` |
| `ForgeBadge` attention ("Off baseline" on Health), the metric page's off-range chip, the cycle guide's "easy today" headlines | `status.warning` |
| Momentum's mark on Today under plain symbols: caution / critical | `status.warning` / `status.alert` |
| `TrendChart`'s normal-range band (the HRV page) | `chartRange` |
| You's bedtime symbol under plain symbols | the accent |
| `SegmentedPillControl`'s chosen segment under `controls.buttons: filledPill` (Insights, the metric page's range) | the accent, text in `onAccent` |

### Android sites (2026-12-24)

The same tokens on the Forge Compose screens (`ForgeThemeChrome.kt`, `ForgeTheme.kt`); every helper takes the call
site's colour or number and keeps it under a theme that leaves the token at its default.

| Site | Token |
|---|---|
| Every `Forge.colors.trainingAccent` / `onTrainingAccent` (was `forgeTrainingAccent.resolve()`), `nutritionAccent`, `onNutritionAccent`, `nutritionInk` | `areas.training`, `areas.nutrition` |
| Energy page picture (`ForgeEnergyDetail.kt`) | `areas.energy.accent` (`ForgeArea.ENERGY`) |
| Header bell dot (`ForgeHeaderBellButton`), `ForgeBadgePill` attention | `status.warning` (`forgeWarning`) |
| `Segmented`, `ForgeSegmented` chosen segment | `controls.buttons: filledPill`: accent, `onAccent` |
| `ForgeMenuIcon` | `controls.icons: plain`: line symbol in the accent |
| `SectionHeader`, Training `Section`, `FoodSectionHeader`, `SettingsGroupHeader`, Health `Heading`, vitals head, Energy sections | `sectionLabel` (`ForgeSectionLabel`) |
| `TabHeader`, Today's header title | `typography.headerTitleScale` and the title role (`forgeHeaderTitleStyle`) |
| `MetricTile` unit | `typography.unitScale`, `unitWeight`, `unitTone` (`forgeUnitStyle`, `forgeUnitColor`) |
| `ForgeSceneBackdrop`, canvas bottom sheets | `pageGlow` (`ForgePageGlow`, `forgeSheetGlow` at half strength), per tab via `LocalForgeTab` |
| Floating tab bar fill, hairline, label face; fade above it | `tabBar.fillOpacity`, `strokeOpacity`, caption role; `contentFade` (`ForgeTabBarFade`) |
| Today, Training, Sleep, Health, Nutrition, Trends containers; `SettingsColumn` (Energy and every pushed Settings-style page) | `gutterToday`, `gutter`, `gutterDetail`; `cardGapTab(own)`, `cardGapDetail(own)` move off the page's own gap only when the theme moves the step off its default |
| Appearance tiles in Design | forced by `scheme` (shown, disabled) |

Since 2026-12-27 Android reads the areas (cycle, health, energy, stress and insights besides weight, training and
nutrition), `chartRange`, the filled prominent chip (`ForgeCapsuleChip`) and Momentum's caution and critical marks at
the places iOS reads them. The two page pictures of iOS (`pagePicture`) are not drawn on either phone.

## Meaning colours kept fixed

Every theme draws these as before: the colour is the information.

- Nutrition: calories and macronutrients (`ForgeColor.food`, `protein`, `carbs`, `fat`) and the nutrient hues: each ring and row is read by its colour.
- Heart-rate zones and sport colours (`AppleInspiredColors`): the zone and sport legends name them.
- Sleep stages (hypnogram, stage lanes): the stage legend. Since 2026-12-26 a theme may bring its own set of four
  (`sleepStages.colors`), because the legend follows it; a theme that brings none keeps these.
- Cycle phase dots, the dial's legend, the phase's name and its capsule on the topic page, the "Period" log button and the mind headline in the phase's colour (`ForgeColor.cyclePeriod`, `cycleFollicular`, `cycleShift`, `cycleFertile`, Rest for luteal): they say which phase a day is.
- Stress: the ring, the level word ("High"), the calm / some / high bar and the 14-day bars: the stress traffic light.
- The marker delta chips on Stress (green / yellow "to your usual") and the Insights verdict chip ("Recovery" in Charge or Effort): good or worse than usual.
- Charge bands, the coloured ring style's traffic light (`StrandPalette.coloredRingTint`) and the in-range green of the metric page's chip: recovery bands and "in range".
- The Energy ring's three parts and its legend dots (resting, everyday, active, eaten): data series named by the legend.
- Momentum's positive and critical tones outside plain-symbol themes, and `StatePill` tones: status words share one colour scale.
- A destructive action's red (`ForgeColor.destructive`).

## Words in a data or state colour (2026-12-27)

Fills, rings, dots and washes keep the bright colour. Words and symbols in it take a darker form in light, 4.5:1 on the
theme's darkest light surface, and stay unchanged in dark: `legibleText` on a card, `legibleOnWash(opacity)` on a wash
of the same colour (StrandDesign `LegibleText.swift`, Android `LegibleText.kt`). A tinted system button is
`.noopProminent` (the main action, coloured) or `.noopBordered`, with its colour from `noopTint(_:)`. `statusWarning`
never colours words: `statusWarningForeground` does.

The one main action of a page, sheet or card is solid in every theme: `.noopProminent`, `NoopButton` `.primary`, Android
`solidButtonColors()`. What stands beside it is the wash or neutral, a destructive action red words on a wash. A fill
under words in `onAccent` is `accentFill`, under `onTrainingAccent` `trainingFill`, for a colour chosen at run time
`solidFill(under:)` with `solidInk(_:)` (Android `solidButton(color)`): the accent, deepened until its words read at
4.5:1. Symbols, lines and rings keep the accent. `Tools/test_theme_text_colours.py` holds these rules.

## Not covered by this map

- Android `copy(fontWeight = ...)`, `fontFamily = roundedFamily` and `.merge(rounded)` on a `Forge.type` role set the
  weight or the face past the theme. They draw the same as before, but a theme's weight or face does not reach them;
  moving them needs a role that carries its own weight (a later round).
- Spacing: still numbers except `ForgeSpacing` (`gutter`, `cardPadding`, `cardGap`, and the per-page steps
  `gutterToday`, `gutterDetail`, `cardGapTab`, `cardGapDetail`, each defaulting to the page's earlier number) and
  Android's `ForgeMetrics.space*`. The page containers of Today, the four other tabs, Trends, Energy, AgeLess and Cycle
  read them; the Settings pages keep their 20.
