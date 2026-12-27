# Handoff: spoken sets, one line for anything, lab reports

Branch `cloud/core-input`, cut from `cloud/imports`, with `origin/base/small-fixes` merged first. Core only: no screen,
no migration, no recipe bump, nothing sent anywhere, no language model. All three readers return proposals and store
nothing. Texts for the pages are in [`core-input-strings.md`](core-input-strings.md).

| Part | Where | Analysis migration required |
|---|---|---|
| Spoken set | `Packages/StrandTraining/.../Spoken/` | no |
| One line for anything | `Packages/StrandCore/.../QuickLine/` | no |
| Lab reports | `Packages/StrandImport/.../LabReport*.swift`, `LabUnits.swift`, `MarkerCatalog.swift`, `LabReferenceRanges.swift` | no |
| Bridge | `Packages/NoopCoreJNI/.../CoreInput.swift` | no |

## How well it reads

Three measures, because the first one flatters. "Own" was written by the author of the reader before the reader existed.
"Unseen 1" and "unseen 2" were written by another author who saw neither the reader nor its words; each set was committed
before its first run. After unseen 1 the reader learned from it, then unseen 2 was written. **The first run of unseen 2 is
the fair estimate for a stranger's words today**, before the last corrections; those have no fresh measure of their own.

| | Own, first run | Unseen 1, first run | Unseen 2, first run | All, now |
|---|---|---|---|---|
| Spoken sets | 365 of 368 | 176 of 260 | **110 of 120 (92 %)** | 748 of 748 |
| One line | none | 213 of 280 | **171 of 200 (86 %)** | 480 of 480 |
| Lab sheets, lines | 323 of 342 | 122 of 272 | **77 of 149 (52 %)** | 763 of 763 |

Nine expectations were changed afterwards, plus three in the lab sheets of unseen 1 and one rounding mistake in the own
Polish sheet; each has a note in its file. Per language, first run of unseen 2:

| | de | en | es | fr | it | pl | pt-PT | ru | zh | zh-Hant |
|---|---|---|---|---|---|---|---|---|---|---|
| Sets, of 12 | 12 | 11 | 11 | 11 | 12 | 9 | 12 | 11 | 11 | 10 |
| Lines, of 20 | 16 | 17 | 16 | 18 | 20 | 17 | 19 | 18 | 15 | 15 |
| Lab lines | 12/16 | 0/26 | 11/15 | 12/16 | 11/17 | 12/26 | not in set | 4/17 | 15/16 | not in set |

**Lab sheets have a later, fairer figure**: 242 of 299 values of a third unseen set, none wrong. See
[`core-coach-check.md`](core-coach-check.md), part 3; the lab figures here are from before that work. A fourth unseen set of ten
sheets, one per language, as text: 169 of 178 on the first run with **one wrong value** (a Portuguese limit "< 5,0" in a column
"ref." was read as the result of an empty day), 176 now and none wrong. Photos have their own figures, see "Photos and
scanned PDFs".

**What the lab figure means.** A laboratory's layout decides, not the language: one layout nobody had seen (two date
columns with "14-Nov-25", range before the value) lost the whole sheet at once (it is read now). Nearly all misses are lines handed back,
so the wearer types them. What came out wrong instead of being handed back: in unseen 1 three values (a footnote "(1,2)"
as a vitamin D value, "4#" as 4, an HDL value as total cholesterol) and some birthdays listed as dates of the sheet; in
unseen 2 no value, but readings of two sheets on a wrong day. Each has a test now. Expect more of this kind from real
sheets: the page must show the printed line beside every value.

### After the review

`review-input.md` (branch `review/input`) lists 31 findings. Each was first put into a test. **None of the tested cases was a
false alarm**: 44 of 81 spoken phrases and 42 of 109 lines gave a wrong entry without any doubt, and every lab case failed.
The inputs, with the same mistakes in the other languages, are in `spoken-sets-review.txt`, `lines-review.txt` and
`LabReviewTests.swift`.

| | Before | Now |
|---|---|---|
| Review, spoken sets (81) | 24 right, 13 asked, **44 wrong and clear** | 81 right |
| Review, one line (109) | 24 right, 43 asked, **42 wrong and clear** | 107 right, 2 asked |
| Difficult, spoken sets (30), unseen | first run, after the fixes: 10 right, 20 asked, **0 wrong and clear** | 30 right |
| Difficult, one line (30), unseen | first run, **before** the fixes: 7 right, 17 asked, **6 wrong and clear** | 29 right, 1 asked, 0 |

"Asked" is refused, handed back, or offered with a doubt or a missing value. The 60 difficult phrases (six per language) come
from an author who saw neither the readers nor the other phrases, and were committed before the first run.

### More read without asking

Four more unseen sets of 50 difficult phrases for each reader, by authors who saw neither reader nor the earlier sets, each
committed before its first run. Of the 50, 42 or 43 can be logged at all; the others must be asked about.

| First run, phrases that can be logged | Right | Of these without a question | Wrong and without a question |
|---|---|---|---|
| Sets, old reader, unseen 3 and 4 | 10 and 5 of 42 | 10 and 5 | 3 and 2 |
| Sets, new reader, unseen 3, 4 and 5 | 16, 19 and **22** of 43 | 12, 14 and **15** | 3, 1 and **2** |
| One line, old reader, unseen 3 and 4 | 3 and 9 of 42 | 2 and 8 | 5 and 4 |
| One line, new reader, unseen 3, 4 and 5 | 12, 17 and **30** of 43 | 7, 15 and **22** | 5, 2 and **0** |

**The last column is the honest limit**: of 43 difficult sets nobody had seen, two were wrong without a question on the first
run. All known ones are at zero now, and a test keeps them there, but a stranger's next difficult sentence can still be one.
So the page shows the set it understood before it is stored, and one tap has to undo it.

All five sets together now, right of 50 (30 for the first): sets 30, 48, 47, 49, 34; lines 29, 50, 46, 43, 37; the rest asks.
New for the wearer: corrections in the same sentence count ("80, no, 85"), another person's set is left out, "heavier than
usual" is no load. A thing or an aside nobody knows no longer loses the whole sentence: what was understood is offered with
`certainty` `likely`.

`testNoWrongSetIsClear` and `testNoWrongEntryIsClear` run over every phrase file in all ten languages: wrong and without
doubt must be zero. An entry counts as asked when the page has to ask about it anyway (`missing`), and `cannotLog` never
counts as wrong.

Fixed: 1 to 9, 11 to 31, except as follows.

- **10** (`LabBookView`): left alone as agreed. `LabReportReviewView` changed a little, see "What the existing iPhone page
  does today". That Swift was **not compiled** here.
- **14**: "Bench, 80 kg" still becomes a body weight, but it was and is marked `likely`. "80 kg bench press" is handed back.
- **16**: "my dog weighed 35 kg" is still offered as a weight, now `likely`; the same for another person's blood pressure. No
  list of relatives: any word nobody knows makes its stretch `likely`.
- **24**: such a value has the doubt `columns`, so the existing page, which leaves those out, does not offer it at all.
- **27**: found by two dates of birth. Two names alone are not noticed.

Two older expectations were changed on purpose: a newer range that cannot be read is no longer passed over for an older one
(`LabReferenceRangesTests`), and one folate value under an earlier column is now a question (`LabSheetsBlind/fr.txt`).

**No real report, no real voice and no native speaker** has been near any of this. Confidence in everyday phrasing:
German and English very sure; French, Spanish, Italian sure, their gym slang a little less; Chinese (simplified) sure;
Polish and Russian fairly sure, gym slang least; Chinese (traditional) fairly sure ("自體重量" is formal); Portuguese
(Portugal) fairly sure, "lastro" for added weight weakest.

## 1. Spoken set

`SpokenSet.read(_ text:, context:) -> Answer`, and `read(alternatives:context:) -> [Answer]` for the several versions a
speech recogniser offers. `Context`: language, the wearer's unit (kg or lb), all exercises, the open exercise, the last set
and whose it was, recently used exercises.

- `Answer.proposal(Proposal)` or `.notUnderstood(Refusal)`.
- `Proposal`: `kind` (`newSet`, or `correctsLast`: only the values present change), `exercise` and `exerciseWasNamed`,
  `exerciseChoices` (up to 6 when a name fits several; ask), `weight` (`kg` to store, `amount` and `unit` as said: **show
  these, never kg only**), `bodyweightOnly`, `reps`, `leftReps`, `rightReps`, `seconds`, `metres`, `effort`, `warmup`,
  `missing`, `notRecorded` (said, but this exercise has no such value), `certainty`, `heard`. Each number has an `origin`:
  said, taken from the last set, or worked out ("plus 10 kilos").
- More than one answer from `alternatives` means that the versions disagree: let the wearer pick.
- `notRecorded` can also hold a side or a weight the exercise does not take.
- `Refusal`: `empty`, `notASet`, `unknownWords`, `unclearNumber`, `severalSets`, `unclearUnit`, `noLastSet`, `outOfRange`.

Decisions:
- Any other subject in the sentence refuses the whole sentence. A question is never a set.
- A bare "8" is refused while an exercise with weight is open: it could be either number.
- Two bare numbers are weight, then repetitions, marked `likely`. "80 auf 8", "80 à 8", "80 a 8" are the same said clearly.
- "3 sets of 10" is refused: one sentence, one set. So are "3 x 30 sec", "3 x 40 reps" and "5x5".
- "Up to 85" and "lighter, 70 kilos" name the weight itself; a change by half of the last weight or more is `likely`.
- "8 to 10 reps" is a range and refused. "Again 85" is `likely`. "80,8" is `likely`: it may have been "80, 8".
- "Same weight, one less" counts repetitions from the last set. "2 left" are two in reserve, unless the exercise counts sides.
- A text over 300 characters is refused.
- "Pfund", "livre" and "斤" are refused unless the wearer's unit is lb; they mean different weights.
- "Plus 10 kilos" is added to the last set; on a bodyweight exercise it is the added weight.
- "RPE 8" alone rates the last set. "It was 7" corrects it; "it was 80 for 8" is a new set.
- "About 80" is read and marked `likely`, "80 or 85" is refused. Nothing above 700 kg.

`ExerciseSearch.ranked` has a new parameter `languageTag` with the old behaviour as default.

## 2. One line for anything

`QuickLine.read(_ text:, language:, now:, calendar:, pounds:) -> Answer { entries, leftover }`, then
`QuickLineFood.resolve(answer, store:, now:, calendar:)` for the foods. Longest line 1000 characters.

What the app can store, and the function the page calls after the wearer confirmed that one entry:

| `kind` | What is in the entry | Stored by |
|---|---|---|
| `water` | ml | `QuickLog.log(id: "water")` |
| `caffeine` | `id` of the preset and `count`, or mg | `QuickLog.log(id: "caffeine")` |
| `alcohol` | `id` of the preset, nil when the size was not said | `JournalBook.logIntake` |
| `food` | `name`, g, ml, count or stated kcal | `FoodCartLog.log`, or `FoodLog.quickEntry` with stated kcal |
| `weight` | `amount` always in kg; `saidAmount` and `saidUnit` when pounds were said: show those | `WhoopStore.upsertBodyWeights` |
| `bodyMeasure` | `id` is the `MarkerCatalog` key, cm or % | `BodyPreparation.measurementRows` |
| `bloodPressure` | `amount` over `second` | `WhoopStore.upsertLabMarkers` |
| `pulse` | bpm | `WhoopStore.upsertLabMarkers`, key `resting_pulse` |
| `workout` | `id` is the `WorkoutCatalog` name, minutes, km, effort | the app's manual workout |
| `journal` | `id` of `JournalBehaviourCatalog`, `answer` false for "no alcohol" | `JournalBook.add` or `answer` |
| `nightFeel` | 1 poorly, 2 okay, 3 rested | `SleepRating.save` |
| `fastStart`, `fastStop` | time | `FastingTimer.start`, `stop` |
| `cycleStart` | day | `CycleLog.saveLoggingStart` |
| `cannotLog` | `id`: `steps`, `temperature`, `glucose`, `oxygen`, `medication`, `late_meal`, `sleep_duration`, `calories_burned` | nothing: say "cannot log this yet" |

- `When`: `day` is the app's day (new at four in the morning), `part` of the day, clock time, `precision`. **`at` is nil
  when only a day or a part of it was said**; do not make a time up, ask or store it as the function allows for a day.
- `missing`: `amount`, `size` (which preset), `minutes`, `name`. `certainty`: `clear` or `likely`.
- `leftover`: the wearer's own words that nobody understood. The page may ASK whether the coach should help. It must not
  hand them over by itself.
- Foods: `resolve` returns up to 6 per entry, read by `FoodPhrase`, the one reader of typed meals (the food chosen for the
  word before, own foods and recipes, then the catalogues on the phone; never online). `lines` holds the same food weighed
  for what was said, ready for the cart; `assumed` marks an amount nobody gave. A swap goes through `food.choose`. Calories and the food's classification come only from the food
  chosen. A leftover that consists wholly of words of a food's name becomes a food entry, `likely`, without an amount.

- `likely` also means: a word or number of that stretch was not understood, two numbers were said, a duration above five hours,
  a speed nobody has.

Dates ("24.12.", "14 June", "6月14日") are days, up to a year back. Readable two ways (6/5 in English), still to come or older:
handed back. Beside a sport, a maximum or above 120 a pulse is not taken for the one at rest.

Decisions: tomorrow and later is not logged and stays in the leftover; "a few" gives no count; a question is never logged;
斤 is half a kilogram for simplified Chinese and handed back for traditional Chinese (600 g there).

## 3. Lab reports

`LabReport.read(_ text:, language:) -> Answer`. The language matters only where the sheet itself does not tell (03/04/2026,
4.610): names of nine languages are looked up together.

- `findings`: `markerKey`, `category`, `value` and `unit` as stored, `bound` (`below` for "<0.5", then `value` is the limit
  and no measurement), `printedValue` and `printedUnit` as on the paper, `converted`, `referenceText`, `flag`
  (`high`, `low`, `marked` for "*"), `day` (only for a column or line with its own date), `doubts`, `line`.
- `doubts`, each to be shown as a question: `fasting` (the sheet says glucose only), `name` ("Bilirubin" without "total"),
  `recognition` (photo or scan: not certain that this is what is printed), `columns` (paired from torn columns by order), `flag` (flag and range disagree), `range` (several ranges, or one that could not
  be told apart; none is taken).
- `unassigned`: `reason`, `line`, `markerKey` where one was seen. Reasons: `unknown`, `unit`, `several`, `specimen`,
  `kind`, `value`, `columns`, `twice`. Prose, addresses and headings are not listed.
- `dates` with a role (`collected`, `reported`, `column`, `unknown`) and `alternatives` when day and month are unclear;
  birthdays, dates still to come and an unlabelled date 18 years or more before the sheet are dropped. `severalPeople` is true
  when two dates of birth stand in the text: say so before anything is saved. `suggestedDay` is the day the blood was taken, or nil: then ask.
- `Finding.marker(takenAt:)` builds the row. "<0.5" is stored as text without a number, a converted value keeps the printed
  one in `valueText`.

Units are converted only with a factor from the molar mass or a plain power of ten (`LabUnits`); lipoprotein(a) in nmol/L,
for example, is not. A value no living person can have is handed back.

The printed range wins over every general one. **One that is printed but not understood is judged by nothing**
(`LabReferenceRanges.range` returns nil): show the text of the range and no verdict. With a converted value it is kept with its unit ("0,70 - 1,20 mg/dl") and
`LabReferenceRanges` converts it; without a certain factor there is no rating at all, not a general one. The new markers
have **no** general ranges: they are rated against the sheet or not at all.

### Photos and scanned PDFs

`LabReport.read(scans: [[LabScanWord]], language:) -> Answer`, the same answer as for text. A `LabScanWord` is one recognised
piece: `text`, `x`, `y` (down from the top), `width`, `height` in pixels of the page, `confidence` 0 to 100, `page` from 0.

**Hand over the words with their boxes, not plain lines**, and **read every page twice**. Measured on 104 pictures of 52
invented sheets in all ten languages, 908 values clean and 908 as a photo (turned, shadow, noise, JPEG), Tesseract 5.3.4
with the tessdata_fast models:

| Handed over | Clean, right | Photo, right |
|---|---|---|
| Plain lines, usual layout setting (`psm` 3) | 521 | 554 |
| Plain lines, page as one block (`psm` 6) | 658 | 580 |
| Boxes, one reading | 804 | 711 |
| **Boxes, two readings** (`psm` 6 and 11) | **847** | **790** |

Plain lines also gave 5 to 17 wrong values without a question; those four figures are from an earlier state of the reader.

| Boxes, two readings | Values | Right | Of these without a question | Handed back | Left out | Wrong, with a question | **Wrong, without one** |
|---|---|---|---|---|---|---|---|
| Known sheets, clean | 908 | 847 (93 %) | 668 | 34 | 22 | 7 | **0, and 2 printed traps** |
| Known sheets, photo | 908 | 790 (87 %) | 600 | 58 | 42 | 19 | **0, and 2 printed traps** |
| Unseen sheets, clean, first run | 178 | 149 (84 %) | 92 | 20 | 8 | 1 | **0** |
| Unseen sheets, photo, first run | 178 | 152 (85 %) | 88 | 11 | 9 | 6 | **0** |
| The same unseen sheets now, clean | 178 | 168 (94 %) | 109 | 5 | 5 | 0 | **0** |
| The same unseen sheets now, photo | 178 | 158 (89 %) | 96 | 8 | 8 | 4 | **0** |

"Unseen" are the ten sheets of `LabSheetsBlind4`, by an author who saw neither the reader nor the other sheets. **Their first
run is the fair estimate.** One value there differed by its rounding only; the expectation was corrected (`es-1.txt`).

**The two traps.** `LabSheets/unsafe-en` prints 14O with a letter O, `LabSheetsBlind2/ru` prints 4,б with a Cyrillic letter. As
text both are handed back. In a picture they look like 140 and 4,6: both readings say so with 92 to 96 of 100, and so would a
person. Nothing on the page tells them apart, so no rule was invented for them. Only asking about every value of a photo
would catch them.

What keeps a wrong value from standing without a question:

- **One reading alone always asks, for every value.** On one photo an 11 was read as 14 without hesitation; only the second
  reading showed it. The same reading handed over twice counts as one.
- Both readings must have the same number with the same decimal sign at the same place of the page.
- The recogniser must be sure (80 of 100), the value must lie in the printed range or carry the matching flag, and it must not
  be far from what the marker usually is.
- A name, unit or number that had to be repaired asks. Exception: only the spelling of the unit was repaired ("UA" for
  "U/l") and the value is a usual one in that unit.

**What still asks often**, in this order: a value outside the printed range without a flag beside it (a third to a half of
all questions; many sheets print no flag, or the arrow is lost), a repaired unit, a number the recogniser hesitated about, a
repaired name, a number only one reading has. So the values a wearer cares about most, the high and low ones, ask most.

#### What the pages have to do

- **Android.** Two passes per page over the same picture with `TessBaseAPI` (tesseract4android 4.8.0): `setPageSegMode` 6 and
  11, `setVariable("thresholding_method", "2")` before the picture is set (it helps in shadows; "1" ruins photos). Take
  words, boxes and confidence from `getResultIterator()` at the level of words. Not tried on a phone. On this machine
  one pass took 1 to 3 seconds per page.
- **iPhone.** `LabReportImageTextExtractor` joins the pieces of Vision into lines and loses the columns. Hand over
  every observation with its box instead: Vision counts from the bottom left in shares of the page, so
  `x = minX * width`, `y = (1 - maxY) * height`, in pixels; `confidence * 100`. A second reading of the original and of an
  enlarged or contrast-enhanced copy is needed, otherwise every value asks. **Vision could not be measured here**; all
  figures are Tesseract's.
- Leave `page` out only when there is one page. Never hand over the same reading twice.
- Show the picture or the printed line beside every value before it is saved.
- One review page for every photo and scan, decided on 2026-12-27: see "Lab reports: the review page" in [`round-b-index.md`](round-b-index.md).
- **PDF with a text layer: `text`, no recognition.** The iPhone does that already with PDFKit. Android draws every PDF as a
  picture today, because its `PdfRenderer` gave no text on the versions the app supports; the newest Android may (to
  be checked), otherwise a library is needed. Until then a digital PDF goes in as a drawn page: the "clean" figures.

#### Language models

From https://github.com/tesseract-ocr/tessdata_fast (4.1.0), licence Apache-2.0. **None was added to the repository.** The
bundled `deu` and `eng` are the same files as measured here. Known sheets, two readings, right of all, clean and photo
together:

| Language | Model | Size | Own model and `eng` | Only `deu` and `eng` (bundled) |
|---|---|---|---|---|
| German | `deu` | 1.5 MB, bundled | 194 of 212 | 194 |
| English | `eng` | 4.1 MB, bundled | 203 of 212 | 198 |
| Spanish | `spa` | 2.3 MB | 143 of 162 | 145 |
| Portuguese | `por` | 2.0 MB | 165 of 184 | 164 |
| Italian | `ita` | 2.7 MB | 158 of 162 | 147 |
| French | `fra` | 1.1 MB | 194 of 212 | 177 |
| Polish | `pol` | 4.8 MB | 209 of 216 | 198 |
| Russian | `rus` | 3.9 MB | 133 of 170 | **0** |
| Chinese, simplified | `chi_sim` | 2.5 MB | 132 of 164 | 44 |
| Chinese, traditional | `chi_tra` | 2.4 MB | 106 of 122 | 72 |

- **One pair can serve several languages**: `deu` and `eng` are enough for German, English, Spanish and Portuguese, and do
  for Italian, French and Polish. Over all ten languages the pair reads 693 clean and 646 on photos, of 908 each; no real
  misreading stood without a question (the printed 14O did, and a printed "4 .4" with a space inside).
- **Needed on top: `rus`, `chi_sim`, `chi_tra`, 8.7 MB together.** Worth it for better reading: `fra`, `ita`, `pol`, 8.6 MB.
- The models for a whole script (`Latin` 89 MB, `Cyrillic` 29 MB) are too large for an app and were not measured; `HanS`
  6.0 MB and `HanT` 5.4 MB were not measured either.
- Choose the model by the language of the app, and let the wearer change it: a sheet need not be in that language.

`Tools/lab_scans.py` draws the sheets and reads them; `LabReportScanTests` runs on what came out (`LabScans`, 24 pictures,
240 KB of text, no pictures). It fails when a value is wrong without a question.

### The catalogue

48 markers are new, with keys that begin with `custom_`: exactly the keys that a hand entry or a CSV import of the
same English name already got, so existing histories continue and nothing is migrated. Three things follow:

- Both file importers still keep the unit the file states and never fill one in. A stored history can therefore hold two
  units, as before ("cells/uL" beside "10⁹/L"); the chart has to go by the unit of the row.
- New rows get the group "blood panel"; rows from before still say "other", and the Lab Book groups by the stored value. The
  page should group by `MarkerCatalog.definition(for:)?.category ?? stored`, otherwise one marker can show in two groups. Two
  existing tests that expected "other" were changed for this.
- `MarkerCatalog.kt` is unchanged. Android gets names and decimals from `input.lab`.

### What the existing iPhone page does today

`LabReportTextImport.parse(text:)` is now a thin layer over `LabReport.read`, so the review page in `LabBookView` finds
more without a change to it. It gets only plain numbers: no "<0.5", nothing paired from torn columns, only the newest date
column. To do there, not done here because screens were off limits:

1. `saveReportCandidates` passes `referenceText: nil` and `valueText: nil`. Pass `candidate.referenceText` and
   `candidate.printed`, otherwise the printed range is still lost.
2. Move to `LabReport.read` to show doubts, limits, unassigned lines, dates and the printed line.

## Bridge

`CoreCall.run`, none of them writes:

| Operation | Arguments | Answer |
|---|---|---|
| `input.set` | `alternatives` (or `text`), `unit`, `exerciseId`, `lastSet` (`NativeWorkoutSet`), `lastSetExerciseId`, `recent` | `proposals` (best first), `refusal` |
| `input.line` | `text`, `now`, `timeZone`, `pounds` | `entries`, `leftover`, `foods` (`entry` is the place in `entries`, `items`), `lines` (`entry`, `line`: `FoodPhrase.Line`) |
| `input.lab` | `text`, or `readings`: `[[{text, x, y, width, height, confidence, page}]]` | `findings`, `unassigned`, `dates`, `suggestedDay`, `language`, `textTooLarge`, `severalPeople`, `names` |

Without a text, with a `lastSet` that cannot be read, with a word in `readings` that has no text or place, or when the store fails, the answer is `{"error": "..."}`.
`language` is optional everywhere; without it the app's language counts. Without an open store `input.set` uses the
exercises that ship with the app, and `input.line` leaves `foods` empty.

## Checked

- `swift test` on `cloud/core-coach-check`: StrandImport 542, StrandTraining 1034, WhoopStore 1247, NoopCoreJNI 1105, StrandCore 2165. No
  failure except `BackupArchiveTests.testARestoreThatCannotLandLeavesTheStoreAndCanBeRetried`, which fails in this container
  because it runs as root, with or without this branch.
- Android: `compileFullDebugKotlin` passes, without building the Swift core for the phone.
- `Tools/` Python tests: 5 of 887 do not pass. Three (`test_help_wording`) ask for the translations of help texts that came
  with `base/small-fixes`; the fourth is the translation gate, which lists those and the words of the import package; the
  fifth wants `docs/fork/TEST_MATRIX.md` written again (`python3 Tools/test_inventory.py --write`), best once after merging.
- Not run: any Xcode build, any phone, Vision, a real photo. No Kotlin was changed, and of the screens only `LabReportReviewView`.
- All sheets and phrases are invented; no real person's data is in the tests.
