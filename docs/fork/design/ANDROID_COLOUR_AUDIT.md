# Android Forge colour audit (2026-12-23)

Every colour literal that `Tools/check_theme_tokens.py` counted in the Android Forge screens
(`android/app/src/main/java/com/noop/ui/forge/**`, token files excluded) on the tree before this round, classified
by purpose. 205 literals on 113 lines (the gate counts each `Color(0x…)`, bare `0xRRGGBB`, `Color.White` and
`Color.Black`, so a line can hold several). No rendered colour changed: a literal was replaced only where a token
draws exactly the same value in light and dark under every one of the old themes (colourful, ember, sage, slate,
stone) and in the shipped design.

| Class | Literals | Handling |
|---|---:|---|
| 1. Chrome role with an exact token | 6 | replaced |
| 2a. Ink on a fill or photo with an exact token | 9 | replaced |
| 2b. White ink on a coloured fill, no exact token | 41 | kept, listed below |
| 3. Data colours (must not follow a theme) | 36 | kept, `// theme-ok: data colour` |
| 4. Scrims, masks, shadows, plates under pictures | 21 | kept, `// theme-ok: …` |
| 5. Chrome without a token | 92 | kept, listed below (60 of them are the scene sky table) |

After this round the gate counts 133 Android colour literals (classes 2b and 5); the baseline was lowered with
`--update-baseline`.

## Replaced (classes 1 and 2a)

| Site | Was | Now |
|---|---|---|
| `ForgeTileFoot.kt` `trackColor()` | `Color(0xFF767680).copy(alpha = dark ? 0.26 : 0.13)` | `Forge.colors.systemFill` (same formula) |
| `ForgeShell.kt` `forgeTabTint` Today | `dyn(0xFF007AFF, 0xFF0A84FF)` | `ForgeTokens.Color.systemBlue.resolve()` |
| `ForgeTraining.kt` `TrainingStartHero` fill | `F05A00` light / `FF7A00` dark | `ForgeTokens.StrandPalette.forgeTrainingAccent.resolve()` |
| `ForgeTraining.kt` `TrainingStartHero` ink | white light / black dark | `ForgeTokens.StrandPalette.forgeOnTrainingAccent.resolve()` |
| `ForgeWorkouts.kt` `ActionChip` prominent ink | white light / black dark | `ForgeTokens.StrandPalette.forgeOnTrainingAccent.resolve()` |
| `ForgeSettingsColorWell.kt` custom accent fallback | `Color(0xFF149A78)` | `Color(ForgeTokens.NoopVisualStyle.mint.light)` |
| `ForgeGoals.kt` `LongTermPhotoCard` text, track and bar (5) | `Color.White` (with alpha) | `ForgePhoto.ink` (with the same alpha) |

## Marked (classes 3 and 4)

- Data colour: `ForgeTrainingKit.kt` lane colours (strength/cardio, 24), `ForgeWorkouts.kt` week heatmap ramps (8),
  `ForgeSettingsColorWell.kt` the HSV picker gradients (3), `ForgeFood.kt` the overflow lap shade of a macro ring,
  `OrganicRing.kt` the particle core lightened from the score tint.
- Scrim over picture: `ForgeScene.kt` the night and artwork protection washes, `ForgeGoals.kt` the photo card scrim.
- Alpha mask, not a drawn colour: `ForgeFood.kt` header fade, `ForgeToday.kt` scene fade (`BlendMode.DstIn`).
- Drop shadow: `ForgeClassicRing.kt` ring tip, `ForgeQuickActions.kt` tile, `ForgeShell.kt` tab bar (the line was split
  so the escape does not also hide the bar's corner radius), `ForgeToday.kt` the two scene text shadows,
  `OrganicRing.kt` the score text shadow and halo.
- White plate under a white-background picture: `ForgeBodyMap.kt` the exercise still.

## Kept without a token: proposed tokens

Hex values are what the screens draw today in every old theme; a token with these defaults changes nothing.

### `onTint` (white / white): white glyph or text on a solid data or menu colour (24)

`ForgeAgeLess.kt:334`, `ForgeCoachPicture.kt:59`, `ForgeCycle.kt:682` (on the period red; `onCyclePeriod` is black in
dark, so it does not match), `ForgeCycle.kt:767`, `ForgeDashboards.kt:294` (system red badge), `ForgeExplainer.kt:212`,
`ForgeFoodNotes.kt:291`, `ForgeGoalBadges.kt:80`, `ForgeGoals.kt:491`, `ForgeIconColors.kt:79` (`glyphOn`, white or
`inkOnBright` by luminance), `ForgeLiftLogger.kt:461` (on charge), `ForgeLongTermGoals.kt:571`,
`ForgeQuickActions.kt:270`, `ForgeSettingsComponents.kt:326`, `ForgeSettingsComponents.kt:558` (tint or accent),
`ForgeSettingsRows.kt:152`, `ForgeStrapBattery.kt:292`, `ForgeTodayStatus.kt:98`, `ForgeTodayStatus.kt:100`,
`ForgeTodayTimeline.kt:292` (on effort), `ForgeTodayWidgets.kt:858`, `ForgeTrainingFlagship.kt:938`,
`ForgeTrainingFlagship.kt:1075`, `ForgeTrainingReports.kt:515`.

### White on the accent fill: should become `Forge.colors.onAccent` (17), owner decision

`ForgeCoachButton.kt:149`, `ForgeCoachDrafts.kt:80`, `ForgeExerciseLibrary.kt:327`, `ForgeExerciseMusclePicker.kt:156`,
`ForgeGoalOnboarding.kt:223`, `ForgeGoals.kt:701`, `ForgeGoals.kt:782`, `ForgeGoals.kt:803`, `ForgeHealthTab.kt:631`,
`ForgeLongTermGoals.kt:234`, `ForgeSettingsGoalsTraining.kt:120`, `ForgeSettingsStrap.kt:140`,
`ForgeTodayStatus.kt:258`, `ForgeTraining.kt:1060`, `ForgeTraining.kt:1117`, `ForgeTrends.kt:1182`, `ForgeTrends.kt:1184`.
`onAccent` is white in colourful and the shipped design but dark ink in ember, sage, slate and stone dark
(`0xFF2A1D00`, `0xFF0B1B2B`, `0xFF0D2214`, `0xFF2A1405`), so the switch is a visual change in those four dark themes
(probably the intended one: white on their bright dark-mode accents). Not done here.

### Card chrome (ForgeComponents.kt)

- `shadowTint` light `0xFF5C3D1F` (iOS `NoopVisualStyle.shadowTint`), drawn at 0.16 and in the layered shadow:
  `ForgeComponents.kt:131`, `:150`.
- `cardShadow` black at 0.06 (shipped design): `ForgeComponents.kt:209`.
- `cardHighlight` white: the theme glass gradient (`:176`, 2), the theme rim (`:181`), the top highlight (`:189`, 2).

### Controls

- `switchThumb` white / white: `ForgeSettingsComponents.kt:473`, `:475`, `:482`, `:484`.
- `segmentThumb` white light / `surfaceTop` dark: `ForgeTraining.kt:803`, `ForgeTrainingMuscles.kt:77` (equals
  `surfaceTop` light only in the shipped design, so `surfaceTop` is not a replacement).
- `tabBarBorder` black at 0.10: `ForgeShell.kt:178`.
- `onAccentRim` white at 0.18 on the coach bubble: `ForgeCoachButton.kt:133`.

### Menu tiles (ForgeIconColors.kt)

- `tileGloss` white 0.24 → 0: `ForgeIconColors.kt:62` (2).
- `tileEdge` black at 0.08: `ForgeIconColors.kt:63`.

### Colourful tab tints (ForgeShell.kt `forgeTabTint`)

`tabTint.sleep` `0xFF5856D6` / `0xFF7D7AFF` (`:214`; `systemIndigo` dark is `0xFF5E5CE6`, no match),
`tabTint.health` `0xFF13896B` / `0xFF3DDC97` (`:215`), `tabTint.other` `0xFF0071A4` / `0xFF64D2FF` (`:217`).

### Scene (ForgeScene.kt)

- `sceneSky`: the time-of-day sky (iOS `liquidSkyAt`), ten keyframes of top, middle and horizon per appearance
  (`:278` to `:282` dark, `:285` to `:289` light, 60 literals) and the `mix` alpha base (`:305`, 2).
- `sceneSettle` `0xFFF2F2F7` light / `0xFF1D1E23` dark (`:302`, not equal to any theme's `canvas`).
- Ember only, `atmosphereFoot` `0xFFDBBD8F` at 0.38 (`:315`) and `atmosphereGlow` `0xFFFFC77A` at 0.34 (`:317`).

### Organic ring

- `ringHighlight` white at 0.18 to 0.53 on the dark ring edge: `OrganicRing.kt:240`.

## Follow-up: scene and chrome tokens (2026-12-23, second round)

The class 5 colours became theme tokens in two optional groups of the theme schema (`Packages/StrandDesign/Themes/SCHEMA.md`
"Scene and chrome"): `scene.sky`, `scene.settle`, `scene.atmosphereGlow`, `scene.atmosphereFoot`, and `chrome.shadowTint`,
`cardHighlight`, `switchThumb`, `segmentThumb`, `tabBarBorder`, `tileGloss`, `tileEdge`, `ringHighlight`, `onAccentFixed`,
`tabSleep`, `tabHealth`, `tabOther`. Each default is the literal above, and the five older themes carry neither group, so
they draw as before; a token's alpha multiplies the call site's opacity. Android reads them from `ForgeColors`; the sky
table moved into the generated `ThemeCatalog.defaultScene`. 90 of the 92 class 5 literals moved; `cardShadow` (the
shipped design's card) and `onAccentRim` (the coach bubble's rim) stay. The 17 white-on-accent sites read
`onAccentFixed`: white in every older theme, Lumen's own dark ink, since white on Lumen's accent reads at 2.9:1. On iOS
only `ForgeColor.tabTint` reads the tokens; the shadow tint and Ember's atmosphere are float colours there, a hair off
the hex values, and stay.

## Not verified

No Gradle build ran; the edits were read back for syntax. `ForgeColor.resolve()` reads `Forge.colors.dark`, the same
flag the replaced literals read. Line numbers above are those of the tree after this round.
