# Theme font shortlist (SIL OFL 1.1, from github.com/google/fonts)

Downloaded and verified 2026-12-23 from github.com/google/fonts at commit `ba5b6e57f9ba58c967fbe54dafb5eaa12fcc77c9` into `Packages/StrandDesign/Sources/StrandDesign/Resources/Fonts/Bundled/` (see `manifest.json` there: sha256 per file, scripts, tnum, glyph checks). Scripts and tabular figures in the table now come from the fonts' own cmap and GSUB (fontTools), not from METADATA.

- Every entry has its `OFL.txt` in its directory. Reserved Font Names: see the list below.
- Size = upright file(s) only (italics left out), KB = bytes/1024. Static families list only the weights named.
- Tabular figures: `yes (tnum)` = the font has a `tnum` GSUB feature; `no tnum` = it has none (digits may still be tabular by design; check before using for numbers); `mono` = monospaced.
- Latin Ext-A = Polish and the rest of Latin Extended-A (ł ą ę ż ć ń ś ź). Cyrillic = full U+0410-044F. Greek = full lower-case Greek.

**75 families, total 18282 KB = 17.9 MB.** Not-recommended-for-bundling (over 500 KB): Inter, Source Sans 3, Open Sans, Nunito Sans, IBM Plex Sans, Literata, Source Serif 4, Unbounded; offer them as optional downloads.

| # | Family | Category | google/fonts dir | File(s) | Licence | KB (verified) | Variable | Weights | Latin Ext-A | Cyrillic | Greek | Tabular figs | Character |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Inter | Sans | `ofl/inter` | `Inter[opsz,wght].ttf` | OFL | 856 | Y | 100–900 (+opsz) | yes | yes | yes | yes (tnum) | neutral, precise, UI |
| 2 | DM Sans | Sans | `ofl/dmsans` | `DMSans[opsz,wght].ttf` | OFL | 235 | Y | 100–1000 (+opsz) | yes | no | no | no tnum | geometric, friendly, low-contrast |
| 3 | Manrope ★ | Sans | `ofl/manrope` | `Manrope[wght].ttf` | OFL | 161 | Y | 200–800 | yes | yes | yes | yes (tnum) | modern, semi-condensed, techy |
| 4 | Plus Jakarta Sans | Sans | `ofl/plusjakartasans` | `PlusJakartaSans[wght].ttf` | OFL | 172 | Y | 200–800 | yes | no | no | yes (tnum) | clean, upbeat, geometric |
| 5 | Outfit ★ | Geometric | `ofl/outfit` | `Outfit[wght].ttf` | OFL | 108 | Y | 100–900 | yes | no | no | yes (tnum) | geometric, light, airy |
| 6 | Instrument Sans | Sans | `ofl/instrumentsans` | `InstrumentSans[wdth,wght].ttf` | OFL | 190 | Y | 400–700 (+wdth 75–100) | yes | no | no | yes (tnum) | crisp, editorial, compact |
| 7 | Figtree ★ | Sans | `ofl/figtree` | `Figtree[wght].ttf` | OFL | 61 | Y | 300–900 | yes | no | no | yes (tnum) | friendly, simple, compact |
| 8 | Work Sans | Sans | `ofl/worksans` | `WorkSans[wght].ttf` | OFL | 353 | Y | 100–900 | yes | no | no | yes (tnum) | grotesque, sturdy, readable |
| 9 | Public Sans ★ | Sans | `ofl/publicsans` | `PublicSans[wght].ttf` | OFL | 101 | Y | 100–900 | yes | no | no | yes (tnum) | neutral, civic, sturdy |
| 10 | Hanken Grotesk | Sans | `ofl/hankengrotesk` | `HankenGrotesk[wght].ttf` | OFL | 130 | Y | 100–900 | yes | no | no | no tnum | soft grotesque, calm |
| 11 | Albert Sans | Geometric | `ofl/albertsans` | `AlbertSans[wght].ttf` | OFL | 126 | Y | 100–900 | yes | no | no | no tnum | geometric, restrained, modern |
| 12 | Onest ★ | Sans | `ofl/onest` | `Onest[wght].ttf` | OFL | 189 | Y | 100–900 | yes | yes | no | yes (tnum) | neutral, wide, modern |
| 13 | Rethink Sans | Sans | `ofl/rethinksans` | `RethinkSans[wght].ttf` | OFL | 118 | Y | 400–800 | yes | no | no | no tnum | bold, contemporary, lively |
| 14 | Karla ★ | Sans | `ofl/karla` | `Karla[wght].ttf` | OFL | 92 | Y | 200–800 | yes | no | no | yes (tnum) | quirky grotesque, warm |
| 15 | Space Grotesk ★ | Sans | `ofl/spacegrotesk` | `SpaceGrotesk[wght].ttf` | OFL | 133 | Y | 300–700 | yes | no | no | yes (tnum) | quirky, technical, geometric |
| 16 | Bricolage Grotesque | Display | `ofl/bricolagegrotesque` | `BricolageGrotesque[opsz,wdth,wght].ttf` | OFL | 399 | Y | 200–800 (+opsz, wdth) | yes | no | no | yes (tnum) | characterful, ink-trap, bold |
| 17 | Epilogue | Sans | `ofl/epilogue` | `Epilogue[wght].ttf` | OFL | 198 | Y | 100–900 | yes | no | no | yes (tnum) | editorial grotesque, punchy |
| 18 | Urbanist ★ | Geometric | `ofl/urbanist` | `Urbanist[wght].ttf` | OFL | 83 | Y | 100–900 | no | no | no | no tnum | geometric, minimal, light |
| 19 | Red Hat Display ★ | Geometric | `ofl/redhatdisplay` | `RedHatDisplay[wght].ttf` | OFL | 96 | Y | 300–900 | yes | no | no | yes (tnum) | geometric, confident, headline |
| 20 | Wix Madefor Display | Sans | `ofl/wixmadefordisplay` | `WixMadeforDisplay[wght].ttf` | OFL | 156 | Y | 400–800 | yes | yes | no | no tnum | neutral, polished, display |
| 21 | Afacad | Humanist | `ofl/afacad` | `Afacad[wght].ttf` | OFL | 115 | Y | 400–700 | yes | no | no | yes (tnum) | narrow, humanist, tidy |
| 22 | Kumbh Sans | Geometric | `ofl/kumbhsans` | `KumbhSans[YOPQ,wght].ttf` | OFL | 116 | Y | 100–900 | yes | no | no | no tnum | clean, geometric, balanced |
| 23 | Geologica | Sans | `ofl/geologica` | `Geologica[CRSV,SHRP,slnt,wght].ttf` | OFL | 340 | Y | 100–900 (+SHRP, slnt) | yes | yes | yes | yes (tnum) | sharpness axis, flexible |
| 24 | Lexend | Geometric | `ofl/lexend` | `Lexend[wght].ttf` | OFL | 172 | Y | 100–900 | yes | no | no | no tnum | readability-tuned, wide, open |
| 25 | Gabarito | Geometric | `ofl/gabarito` | `Gabarito[wght].ttf` | OFL | 154 | Y | 400–900 | yes | no | no | yes (tnum) | bold, playful geometric |
| 26 | Nunito | Rounded | `ofl/nunito` | `Nunito[wght].ttf` | OFL | 270 | Y | 200–1000 | yes | yes | no | no tnum | rounded terminals, soft, friendly |
| 27 | Quicksand ★ | Rounded | `ofl/quicksand` | `Quicksand[wght].ttf` | OFL | 122 | Y | 300–700 | yes | no | no | no tnum | rounded, geometric, light |
| 28 | Comfortaa | Rounded | `ofl/comfortaa` | `Comfortaa[wght].ttf` | OFL | 197 | Y | 300–700 | yes | yes | yes | no tnum | rounded, playful, round |
| 29 | Varela Round | Rounded | `ofl/varelaround` | `VarelaRound-Regular.ttf` | OFL | 130 | N | 400 | yes | no | no | yes (tnum) | rounded, simple, soft |
| 30 | Fredoka | Rounded | `ofl/fredoka` | `Fredoka[wdth,wght].ttf` | OFL | 155 | Y | 300–700 (+wdth 75–125) | no | no | no | no tnum | rounded, chunky, cheerful |
| 31 | Mulish | Rounded | `ofl/mulish` | `Mulish[wght].ttf` | OFL | 207 | Y | 200–1000 | yes | yes | no | no tnum | minimalist, rounded-ish, calm |
| 32 | Maven Pro | Rounded | `ofl/mavenpro` | `MavenPro[wght].ttf` | OFL | 86 | Y | 400–900 | yes | no | no | no tnum | rounded, techy, light |
| 33 | Readex Pro | Rounded | `ofl/readexpro` | `ReadexPro[HEXP,wght].ttf` | OFL | 272 | Y | 160–700 (+HEXP) | yes | no | no | no tnum | open, extendable, readable |
| 34 | Source Sans 3 | Humanist | `ofl/sourcesans3` | `SourceSans3[wght].ttf` | OFL | 631 | Y | 200–900 | yes | yes | yes | no tnum | humanist, tidy, neutral |
| 35 | Open Sans | Humanist | `ofl/opensans` | `OpenSans[wdth,wght].ttf` | OFL | 520 | Y | 300–800 (+wdth) | yes | yes | yes | yes (tnum) | humanist, familiar, neutral |
| 36 | Nunito Sans | Humanist | `ofl/nunitosans` | `NunitoSans[YTLC,opsz,wdth,wght].ttf` | OFL | 558 | Y | 200–1000 (+3 axes) | yes | yes | no | no tnum | humanist, clean, warm |
| 37 | Overpass | Humanist | `ofl/overpass` | `Overpass[wght].ttf` | OFL | 311 | Y | 100–900 | yes | yes | no | yes (tnum) | highway-sign, sturdy, open |
| 38 | Asap | Humanist | `ofl/asap` | `Asap[wdth,wght].ttf` | OFL | 368 | Y | 100–900 (+wdth) | yes | no | no | yes (tnum) | humanist, compact, readable |
| 39 | IBM Plex Sans | Sans | `ofl/ibmplexsans` | `IBMPlexSans[wdth,wght].ttf` | OFL | 525 | Y | 100–700 (+wdth) | yes | yes | yes | no tnum | engineered, precise, grotesque |
| 40 | Instrument Serif ★ | Display serif | `ofl/instrumentserif` | `InstrumentSerif-Regular.ttf` | OFL | 68 | N | 400 | yes | no | no | n/a | condensed, elegant, display |
| 41 | Fraunces | Display serif | `ofl/fraunces` | `Fraunces[SOFT,WONK,opsz,wght].ttf` | OFL | 352 | Y | 100–900 (+SOFT, WONK, opsz) | yes | no | no | no tnum | soft, wonky, old-style |
| 42 | Lora | Serif | `ofl/lora` | `Lora[wght].ttf` | OFL | 207 | Y | 400–700 | yes | yes | no | yes (tnum) | calligraphic, warm, text |
| 43 | Newsreader | Serif | `ofl/newsreader` | `Newsreader[opsz,wght].ttf` | OFL | 441 | Y | 200–800 (+opsz) | yes | no | no | yes (tnum) | editorial, readable, refined |
| 44 | Crimson Pro | Serif | `ofl/crimsonpro` | `CrimsonPro[wght].ttf` | OFL | 241 | Y | 200–900 | yes | no | no | yes (tnum) | old-style, bookish, light |
| 45 | Petrona | Serif | `ofl/petrona` | `Petrona[wght].ttf` | OFL | 213 | Y | 100–900 | yes | no | no | yes (tnum) | sturdy, editorial, modern |
| 46 | Gelasio | Serif | `ofl/gelasio` | `Gelasio[wght].ttf` | OFL | 165 | Y | 400–700 | yes | no | no | yes (tnum) | Georgia-metric, familiar |
| 47 | Libre Baskerville | Serif | `ofl/librebaskerville` | `LibreBaskerville[wght].ttf` | OFL | 168 | Y | 400–700 | yes | no | no | no tnum | classic, high-contrast, web |
| 48 | Bitter | Serif | `ofl/bitter` | `Bitter[wght].ttf` | OFL | 321 | Y | 100–900 | yes | yes | no | yes (tnum) | slab serif, sturdy, readable |
| 49 | Literata | Serif | `ofl/literata` | `Literata[opsz,wght].ttf` | OFL | 933 | Y | 200–900 (+opsz) | yes | yes | yes | yes (tnum) | bookish, e-reader, warm |
| 50 | Source Serif 4 | Serif | `ofl/sourceserif4` | `SourceSerif4[opsz,wght].ttf` | OFL | 1181 | Y | 200–900 (+opsz) | yes | yes | yes | yes (tnum) | transitional, neutral, text |
| 51 | Playfair Display | Display serif | `ofl/playfairdisplay` | `PlayfairDisplay[wght].ttf` | OFL | 294 | Y | 400–900 | yes | yes | no | no tnum | high-contrast, dramatic, display |
| 52 | Bodoni Moda | Display serif | `ofl/bodonimoda` | `BodoniModa[opsz,wght].ttf` | OFL | 158 | Y | 400–900 (+opsz) | yes | no | no | yes (tnum) | didone, fashion, sharp |
| 53 | DM Serif Display | Display serif | `ofl/dmserifdisplay` | `DMSerifDisplay-Regular.ttf` | OFL | 75 | N | 400 | yes | no | no | n/a | bold, high-contrast, friendly |
| 54 | Young Serif ★ | Display serif | `ofl/youngserif` | `YoungSerif-Regular.ttf` | OFL | 104 | N | 400 | yes | no | no | yes (tnum) | heavy, old-style, warm |
| 55 | Gloock | Display serif | `ofl/gloock` | `Gloock-Regular.ttf` | OFL | 96 | N | 400 | yes | no | no | yes (tnum) | high-contrast, poster, bold |
| 56 | Bebas Neue ★ | Condensed | `ofl/bebasneue` | `BebasNeue-Regular.ttf` | OFL | 60 | N | 400 | yes | no | no | yes (tnum) | all-caps, sporty, tall |
| 57 | Oswald | Condensed | `ofl/oswald` | `Oswald[wght].ttf` | OFL | 168 | Y | 200–700 | yes | yes | no | no tnum | gothic, condensed, headline |
| 58 | Antonio ★ | Condensed | `ofl/antonio` | `Antonio[wght].ttf` | OFL | 72 | Y | 100–700 | yes | no | no | no tnum | tall, refined, condensed |
| 59 | Archivo Narrow | Condensed | `ofl/archivonarrow` | `ArchivoNarrow[wght].ttf` | OFL | 91 | Y | 400–700 | yes | no | no | yes (tnum) | narrow, practical, neutral |
| 60 | Big Shoulders Display | Condensed | `ofl/bigshouldersdisplay` | `BigShouldersDisplay[wght].ttf` | OFL | 214 | Y | 100–900 | yes | no | no | no tnum | Chicago-signage, athletic, bold |
| 61 | Alumni Sans | Condensed | `ofl/alumnisans` | `AlumniSans[wght].ttf` | OFL | 133 | Y | 100–900 | yes | yes | no | yes (tnum) | varsity, condensed, sporty |
| 62 | Staatliches | Condensed | `ofl/staatliches` | `Staatliches-Regular.ttf` | OFL | 62 | N | 400 | yes | no | no | n/a | poster, all-caps, bold |
| 63 | Roboto Condensed | Condensed | `ofl/robotocondensed` | `RobotoCondensed[wght].ttf` | OFL | 363 | Y | 100–900 | yes | yes | yes | yes (tnum) | neutral, narrow, utilitarian |
| 64 | Teko | Condensed | `ofl/teko` | `Teko[wght].ttf` | OFL | 285 | Y | 300–700 | yes | no | no | no tnum | digital, sporty, condensed |
| 65 | JetBrains Mono | Mono | `ofl/jetbrainsmono` | `JetBrainsMono[wght].ttf` | OFL | 183 | Y | 100–800 | yes | yes | yes | mono | coder, tall x-height, crisp |
| 66 | DM Mono ★ | Mono | `ofl/dmmono` | `DMMono-Regular.ttf + DMMono-Medium.ttf` | OFL | 98 | N | 400, 500 (static) | yes | no | no | mono | soft, geometric, compact |
| 67 | IBM Plex Mono | Mono | `ofl/ibmplexmono` | `IBMPlexMono-Regular.ttf + Medium + Bold` | OFL | 400 | N | 400, 500, 700 (static) | yes | yes | no | mono | engineered, serious, slab |
| 68 | Space Mono | Mono | `ofl/spacemono` | `SpaceMono-Regular.ttf + Bold` | OFL | 193 | N | 400, 700 (static) | yes | no | no | mono | retro, quirky, geometric |
| 69 | Roboto Mono | Mono | `ofl/robotomono` | `RobotoMono[wght].ttf` | OFL | 179 | Y | 100–700 | yes | yes | yes | mono | neutral, readable, familiar |
| 70 | Martian Mono | Mono | `ofl/martianmono` | `MartianMono[wdth,wght].ttf` | OFL | 145 | Y | 100–800 (+wdth) | yes | yes | no | mono | wide, modern, techy |
| 71 | Azeret Mono | Mono | `ofl/azeretmono` | `AzeretMono[wght].ttf` | OFL | 104 | Y | 100–900 | yes | no | no | yes (tnum) | friendly, rounded-square, clean |
| 72 | Syne | Display | `ofl/syne` | `Syne[wght].ttf` | OFL | 144 | Y | 400–800 | yes | no | yes | yes (tnum) | artsy, wide-bold, expressive |
| 73 | Unbounded | Display | `ofl/unbounded` | `Unbounded[wght].ttf` | OFL | 760 | Y | 200–900 | yes | yes | no | yes (tnum) | wide, rounded, futuristic |
| 74 | Exo 2 | Display | `ofl/exo2` | `Exo2[wght].ttf` | OFL | 297 | Y | 100–900 | yes | yes | no | yes (tnum) | techy, squared, sporty |
| 75 | Sora | Geometric | `ofl/sora` | `Sora[wght].ttf` | OFL | 109 | Y | 100–800 | yes | no | no | yes (tnum) | geometric, digital, wide |

## Recommended default set (15, all with Cyrillic), 3273 KB total

The app ships Russian, so the default set now only holds families with full Cyrillic. The earlier small Latin-only picks (Outfit, Figtree, Public Sans, Karla, Space Grotesk, Urbanist, Red Hat Display, Quicksand, Instrument Serif, Young Serif, Bebas Neue, Antonio, DM Mono) stay bundled and selectable.

- Manrope (Sans, 161 KB, Cyrillic, Greek)
- Onest (Sans, 189 KB, Cyrillic)
- Wix Madefor Display (Display sans, 156 KB, Cyrillic)
- Mulish (Rounded-ish, 207 KB, Cyrillic)
- Nunito (Rounded, 270 KB, Cyrillic)
- Overpass (Humanist, 311 KB, Cyrillic)
- Lora (Serif, 207 KB, Cyrillic)
- Playfair Display (Display serif, 294 KB, Cyrillic)
- Bitter (Slab serif, 321 KB, Cyrillic)
- Oswald (Condensed, 168 KB, Cyrillic)
- Alumni Sans (Condensed, 133 KB, Cyrillic)
- Exo 2 (Display, techy, 297 KB, Cyrillic)
- Comfortaa (Rounded, 197 KB, Cyrillic, Greek)
- JetBrains Mono (Mono, 183 KB, Cyrillic, Greek)
- Roboto Mono (Mono, 179 KB, Cyrillic, Greek)

Coverage: sans, display, rounded, humanist, serif, display serif, slab, condensed and mono each have at least one. All 15 have Latin Extended-A (Polish).

## Lacking Latin Extended-A (Polish)

Urbanist, Fredoka. German (ä ö ü ß) works in these; Polish letters fall back to the system font. Consider hiding them for Polish.

## Verified facts

- Cyrillic: 27 families. Greek: 13. Vietnamese: 48. Latin Extended-A: 73 of 75.
- Without a `tnum` feature: 34 of 75; use a mono or tnum font for number-heavy readouts.

## Reserved Font Names

Found in the first lines of these OFL.txt files: Lexend (RevReading Lexend), Readex Pro (RevReading Lexend), Quicksand, Comfortaa, Varela Round (Varela, Varela Round), Maven Pro, Source Sans 3 (Source), IBM Plex Sans (Plex), IBM Plex Mono (Plex), Lora, Libre Baskerville, Bitter (Bitter Pro), Playfair Display, DM Serif Display (its OFL.txt names 'Source'; looks copied from another family, harmless). Such names must not be used for modified versions. The app bundles them unmodified, which the OFL allows. Do not subset or rename these files and keep the OFL.txt next to each.
