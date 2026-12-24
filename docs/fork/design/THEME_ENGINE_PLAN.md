# Theme engine and the "Lumen" theme (decided 2026-12-23)

Branch `feature/aura-theme`, based on `feature/forge-next`. Decisions come from a grilling round with the owner;
the audit numbers were measured on `feature/forge-next` on the same day.

## Goal

Forge keeps its layout, tab bar and page structure. A theme changes how it looks: colours, fonts, radii, card
style, ring style. The first theme, **Lumen**, follows the look of Aura 12.2.4 (a third-party app under
PolyForm Noncommercial; we rebuild values and structure, we do not copy its code). New Forge pages take a theme
automatically, so nobody restyles each design by hand.

## Decisions

1. **Dark only.** Lumen is always dark, as Ember forces light today. A light variant comes only on request.
2. **A theme controls** colours, fonts, radii, card style (border, no shadow, glass over the sky), ring style.
   It never changes layout or the tab bar's shape. The tab bar takes the theme colours.
3. **A theme is data.** One JSON per theme in the core. `Tools/gen_themes.py` generates the Swift and the Kotlin
   tokens, as `Tools/gen_core_dao.py` does for the database. `ForgeColorProfile` (colourful, stone, slate, sage,
   ember) becomes the first entries.
4. **A gate keeps pages on tokens.** A `Tools/` check fails on new hardcoded colours, fonts or radii in the Forge
   folders; today's count is frozen as the baseline (as `doc_comment_lint` does). It runs in `commit-msg` and in CI.
5. **Migration.** Fonts and radii are moved to tokens completely, in agent rounds per folder. Spacing stays
   numeric except three tokens: page gutter, card padding, card gap.
6. **Widgets** read the theme (App Group on iOS, preferences on Android) and are restyled with Lumen's colours,
   fonts and panel glow. No new home screen widget layouts. **Superseded for Today (owner, 2026-12-24):** the
   Today page's widgets of the app Lumen is modelled on are copied one to one as a set of their own, offered only
   while a theme declares it (`widgetSet`); see "As built: the Lumen Today set" below.
7. **Credit.** The theme has its own name. Code comments and commits stay neutral. The note "based on Aura by
   gdorgian" stands in `ATTRIBUTION.md`, the in-app thank-you screen (iOS and Android) and the release notes. The
   fonts are SIL OFL; their licence files ship with them.
8. **Editor in the app first.** Appearance gets a theme editor with a live preview on the real cards, rings and
   fonts, plus JSON export and import. A gallery website with images and JSON downloads may follow, generated
   from the same files.
9. **Fonts.** The app bundles 75 freely licensed families (OFL 1.1, manifest and licence files under
   `Resources/Fonts/Bundled`, source commit pinned); size is no concern (owner, 2026-12-23). The picker shows a preview
   per font and marks fonts that lack the app language's script (Cyrillic for Russian, Latin Extended-A for Polish)
   or tabular figures (needed for figure roles). There is no download inside the app. More fonts come by import: the
   user picks a `.ttf` or `.otf` from Files, the app reads its name, weights, variable axes and glyph coverage and
   warns about missing characters; the file stays on the device (app folder, App Group for widgets) and a notice says
   the user answers for its licence. The import dialog links web pages where free fonts can be browsed and loaded
   (opens the browser, the app itself makes no request). An exported theme names a font and never contains the file; an
   imported theme without that font falls back to a bundled one and says which is missing. The reader for name and
   glyph tables lives in the core (Android reaches it through JNI).
10. **Import safety.** A fixed schema, values clamped (radius 0 to 32 and so on), no network, and a contrast check
    (4.5:1 for text) that warns about an unreadable theme.
11. **Stages.** 1 engine core and Lumen on iOS. 2 Android and widgets. 3 editor, import, export, custom and bundled
    fonts. 4 optional gallery website. Each stage ends with a photo round and a commit; a push follows the full
    `Tools/local-tests.sh` run.
12. **Agents.** Opus builds the core (JSON, generator, gate). Sonnet does the migration rounds on separate files.
    Haiku takes and pairs the screenshots. Builds only at named checkpoints.

## Audit (feature/forge-next, 2026-12-23)

| Area | iOS | Android |
|---|---|---|
| Colours | about 96 % on tokens (2700 uses, 115 literals) | tokens in the thousands, 31 hex and 86 white or black literals |
| Fonts | about 50 % (818 token uses, about 830 literals) | 72 `.sp` literals |
| Radii | 215 token uses, 76 literals, token has only two sizes | 238 literals against 374 token uses |
| Spacing | no token, about 687 numeric paddings | about 1780 `.dp` literals, 27 token uses |
| Widgets | `ForgeWidgetColor` is a copy, about 74 own literals | 41 hex literals, no profile read |

The colour profile is persisted under `noop.forgeDesign.colorProfile`; iOS rebuilds the tree through
`.noopForgeProfile(raw)` and Android uses a Compose state, so a switch is live on both.

## Aura facts used for Lumen

Canvas `#0A0C0B`, card `#141817`, ink `#EDF1EF`, accent blue `#17A2E6`, Rest lavender `#8B99D6`, Effort amber
`#F2B45C`; card radius 22, control 12, button 16, panel 22; card border white 6 % at 0.5 pt and no shadow; sky glass
as a white 7.5 % to 4.5 % gradient; round-capped rings with a white 6 % track. Type: Outfit light for figures and
titles, Instrument Sans for interface text, Instrument Serif for editorial text; all three are OFL.

Owner decision 2026-12-24: in Lumen, Effort is turquoise `#38CCD1` instead of the amber above; energy and warnings stay
amber. Cardio takes the lavender so it stays apart from Effort and Charge on the training load pages.

## Open

- The curated font list and its download (needs the owner's yes per file source and size).
- Lumen's name in the picker and its icon.

## As built: stage 1, the engine core (2026-12-23)

- **Files.** One JSON per theme in `Packages/StrandDesign/Themes/` (schema 1, `SCHEMA.md` there): colorful, stone,
  slate, sage and ember with their earlier values unchanged, and lumen (dark only). `Tools/gen_themes.py` validates
  them (fixed keys, ranges, text contrast 12:1 primary and 4.5:1 secondary and tertiary on every fill) and writes
  `Packages/StrandDesign/Sources/StrandDesign/Generated/ThemeCatalog.swift` and
  `android/app/src/main/java/com/noop/ui/forge/ThemeCatalog.kt`; `--check` for CI, `Tools/test_gen_themes.py` runs it.
- **Swift.** `Theme` and its parts (`ThemeColors`, `ThemeFontSet`, `ThemeRadii`, `ThemeSpacing`, `ThemeCardStyle`,
  `ThemeRingStyle`, all Codable, `Theme.clamped()`), `ThemeStore` (`all`, `theme(id:)`, `resolve(_:)`, `active`),
  `ThemeFonts` (roles, safe fallback for a missing family, `registerBundled()` stub). `ForgeColorProfile` keeps its
  API and gains `.lumen` and `.theme`; its hex table is gone. On the iPhone `ForgeFont`, `ForgeRadius` (plus
  `control`, `button`, `panel`), `ForgeSpacing` (`gutter`, `cardPadding`, `cardGap`), the text greys, Charge, Effort,
  Rest and the card's border, shadow and glass resolve through the theme. A theme's forced scheme replaces the
  Ember check in `StrandiOSApp`.
- **Android.** The same model in `ForgeTheme.kt`; `ForgeColorProfile` (with `Lumen`) reads the generated catalogue,
  `Forge.type` and `ForgeMetrics` radii and spacing read the active theme, `forgeDark()` follows the theme's scheme.
- **Rule for no visual change.** A font role equal to its default draws what each call site drew before; Android
  keeps its own data colours while a theme's equal the iPhone defaults.
- **Not yet.** Ring style and Android's card style are data only; the per-tab washes stay in code; bundled fonts,
  the token gate, widgets and the editor are the next stages. Nothing here was compiled for the apps yet.

## As built: fonts, rings, cards and washes (2026-12-23)

- **Fonts.** SwiftPM copies `Resources/Fonts` as a folder (`.copy`), so each family keeps its directory and its
  `OFL.txt`. `Tools/gen_font_assets.py` checks `manifest.json` against the files (size, sha256, licence, no stray
  file) and generates `ThemeFonts.catalog` (Swift), `ThemeFontCatalog` (Kotlin) and a byte copy in
  `android/app/src/main/assets/fonts/` (assets, not `res/font`: file names and variable axes survive). On Apple
  `ThemeFonts.registerBundled()` (called by the app and the widget extension at launch) registers every file in the
  background; `resolvedFamily(_:)` registers a family on demand, so a themed font never waits for the whole set. On
  Android `ThemeFontFiles` builds Compose families from the assets. `gen_themes.py` refuses a bundled theme whose
  font is neither a system face nor bundled.
- **Rings and cards.** `ThemeRingStyle.active` (standard in the shipped design) sets track, ends and stroke in
  `GlowRing`, `FlatScoreRing`, `ForgeGlowRing`, `ForgeMiniRings` and Android's classic and coloured rings; the
  standard style `{null, round, 1}` keeps every call site as it was. Android's `ForgeCard` now follows
  `ThemeCardStyle` (shadow, top highlight, flat rim, glass) as iOS's `ForgeCardModifier` already did. The living
  organic ring keeps its own drawing.
- **Washes.** The per-tab washes and Energy's are theme data (`washes`, optional, derived from the colours when
  missing); the six bundled themes carry the earlier values. Android draws no page wash; the data rides along.


## As built: themes that do not ship, and speed (2026-12-24)

- **Selection is an id.** `ForgeColorProfile` is an id (a struct on iOS, a class on Android) with the six bundled ids
  as constants; `ThemeStore` (iOS) and `ThemeRegistry` (Android) take themes registered at runtime
  (`register`, `unregister`; a bundled id is refused, an unknown id draws Colorful while it stays selected). Same
  stored key and widget mirroring as before.
- **Behaviour from data.** New optional keys `scene.daySky` (Colorful), `scene.atmosphere` (Ember) and `tabBar.tint`
  (`accent` or `areas`, Colorful) replace the checks by theme name; the accent choice shows for a theme without an
  accent; picker previews come from the theme's colours (`Theme.previewSwatches`); a registered theme is named by its
  file. `fonts.*.tracking` is gone (never drawn).
- **One source for defaults.** `gen_themes.py` writes `ThemeDefaults` (radius and spacing ladders, optional groups,
  scene switches, the language-to-script table) into both catalogues.
- **Speed.** The drawn theme is one immutable `ResolvedTheme` reference (`ThemeStore.current`) under an unfair lock,
  replaced on a change, with its resolved groups, role bitmask, script fallbacks and `UIColor`s built once.
  `NoopVisualStyle.themed` hands out one `Color` per key; font lookups are memoised per name; CoreText registration
  runs outside the registry's lock; `DynamicColorMemo` keeps two bounded generations. `ThemeControlChrome` is applied
  by the store on every change, so turning the new design off restores the system controls. The header title scales
  relative to title3 and follows the Dynamic Type cap.


## Theme

**Release note draft** (for the release that ships the theme engine; the credit decided in point 7):

> **Themes.** Settings › Appearance gets themes, and the first one is Lumen: always dark, with its own colours, fonts
> and rings. The Lumen look is based on Aura by @gdorgian (PolyForm Noncommercial 1.0.0); its fonts and the 72 other
> bundled theme fonts are under the SIL Open Font License 1.1. Thanks to @gdorgian.

## As built: own themes on the iPhone (2026-12-24)

- **Files.** Own themes are theme files in the App Group's `Themes` folder. `StrandiOSShared/UserThemeFiles.swift`
  reads and registers them (app and widget extension; the widget reads the folder again only when a file changed),
  `Strand/Forge/UserThemeStore.swift` imports, saves, renames, duplicates, exports and deletes them; every write goes
  through `ThemeDocument.validate` and stores its canonical file. Deleting the chosen theme chooses Colorful.
- **Editor.** Settings › Appearance › Your themes (`Strand/Screens/SettingsTheme*.swift`). The editor writes only the
  keys of values the wearer changed into the source file (`ThemeDraft.apply`), so every other key stays. Its preview
  draws the draft from its own data and never switches the app; Cancel discards the draft. Android follows later.

## As built: the Lumen Today set (2026-12-24)

- **Decision.** Replaces the note in point 6 that only existing widgets are restyled: the owner asked for the Today
  tiles and cards of the app Lumen is modelled on as whole copies, looking as they do there and bound to this app's
  data, usable only under that theme. Home screen widgets are unchanged.
- **Gate.** A theme declares its set with the top-level key `widgetSet` (`"lumen"`, the only known set,
  `Tools/gen_themes.py` `WIDGET_SETS`). It is carried by `lumen.json`, the generated Swift and Kotlin catalogues,
  `Theme.widgetSet`, `SCHEMA.md` and the core import check (`ThemeDocument`, `ThemeDocumentRules.widgetSets`), so a
  copy of Lumen and an imported file keep it and an unknown set is refused.
- **Widgets.** One widget kind, `lumen`, whose `key` names the piece (`LumenPiece`): fifteen half-width tiles
  (`tile.*`) and twelve full-width cards and rows (`card.*`, `row.*`). Code in `StrandiOS/Forge/Lumen/`; literal
  drawing colours only in `LumenPalette`, under `// theme-ok:`; type through `ThemeFonts` (body and figure roles).
  The add sheet shows them in their own first section while the chosen theme declares the set.
- **Under another theme** placed pieces are not drawn, also not in the editor, and stay in the stored layout.
- **Older builds.** The layout is stored twice: `forge.today.widgets` without the new kind (what an older build
  decodes as one array) and `forge.today.widgets.full` with everything. On load the full list wins unless an older
  build changed the shared one; then the shared list holds and the hidden pieces return after the widget they
  followed (`StrandCore.LayoutMerge`). Entries a build cannot decode are kept and written back. Backups do not carry
  the Today layout. Android knows the kind (`TodayWidget.Kind.Lumen`) and never draws it yet.
- **Not copied:** the supplement-stack tile (no store for stacks here), the night card and the floating coach.
