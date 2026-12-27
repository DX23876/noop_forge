# Imports: the new Fitbit export and backups of the app Aura

Branch `cloud/imports`, cut from `work`. Analysis migration required: no; `AnalysisRecipe.currentVersion` is not
touched. No database migration. New words are in [`imports-strings.md`](imports-strings.md).

## 1. The new Fitbit export

`StrandImport`: `FitbitCSVExport` (files, columns, units, time), `FitbitExportFold` (many files into days, nights,
workouts and minutes), `CSVByteStream` (rows out of a stream), `ExportEntries` (folder, ZIP or single file).
`FitbitExportParser` still reads the old JSON. `Strand/Data/WearableImporter.swift` stores the result on both phones.

- Read: days, nights with stages, workouts, heart rate, resting heart rate, HRV, blood oxygen, breathing rate.
- Files are streamed, never loaded whole. Heart rate is kept as one mean per minute.
- Old JSON and new CSV of the same days are merged: one row per day and night, nothing added up twice. A later import
  never blanks a stored value and never lowers a day's total.
- CSV times are UTC and are put into the wearer's zone with its daylight saving rules: the zone in the export's
  profile file, else the phone's.
- Workouts are stored with the imported workout files, under the source `fitbit-import`.
- **Imported heart rate enters no score.** It lies under its own source, and no device is registered for it.
- Not read: `weight.csv`, and the old JSON files `exercise-*.json` and `heart_rate-*.json`.

### Which fact comes from where

The header of `FitbitCSVExport.swift` lists the sources as [A] to [F], and what no source proves.

| Fact | Source |
|---|---|
| File names, headers, units; day files carry the wearer's own day | [A] public source of github.com/gdorgian/aura (read for facts, no code taken) |
| All time stamps UTC, one heart rate file per day, zone in the profile file | [B] wearableconverter.com |
| New folders beside the old JSON folder | [C] FME tutorial, support.safe.com |
| Daily resting heart rate, HRV (RMSSD) and breathing rate files | [D] takeoutreader.com |
| Units and stage names | [E] Google Health API, data types |
| Sleep stage CSV beside old sleep JSON, and that they can disagree | [F] community.fitbit.com |

### What still needs a real export

- Everything above: no file of a real person was available.
- **Exports in another language.** No source shows one; all have English names. A file with another name is recognised
  by its columns, and a three-column series by position. That is a guess until somebody's German export confirms it.
- The older column names `rmssd`, `daily_respiratory_rate`, `average_value`, and columns with a zone offset.

## 2. Backups of Aura

`WhoopStore`: `ForkBackupImport.swift` (the import), `ForkBackupTables.swift` (what the other store's tables mean),
`ForkBackupReport.swift` (the result). `StrandCore`: `ForkBackupFile.swift` (from the picked file to the report).

- The file is a `.noopbak` ZIP, whose fingerprint is checked, or a bare database. It is unpacked into a copy that is
  attached read-only and deleted afterwards. It is recognised by five tables and their columns. This app's own backup
  is refused with a hint to restore it.
- One transaction. A failure at the last step leaves every table as it was (tested).
- Free space is checked first: twice the size of the database, plus 50 MB.

### What goes where

| In the backup | Here |
|---|---|
| Raw readings, 13 tables | The same tables. Every WHOOP becomes `my-whoop`; other devices keep their id and get a registry entry that is never active |
| Imported nights, and nights with corrected times | `sleepSession`. Uncorrected nights the other app computed stay out; they are worked out here |
| Workouts | `workout`. One from a service this app does not know is stored as a workout file |
| Strength sessions and sets | `hevyWorkout`, `hevyExercise`, `hevySet` as an import, with one row in the lane `lifting` |
| Effort ratings | `trainingSessionRating` |
| Food log, own foods, favourites, "day complete" | `foodLogEntry`, `foodCustom`, `foodFavourite`, `foodDayComplete` |
| Weight | `bodyWeightEntry`, source `import` |
| Body measures, lab values | `labMarker`. Body measures get the source `import`, so they are not sent to Apple Health |
| Journal and day log | `journal`; amounts of one day are added up |
| Period, flow, cycle symptoms | `metricSeries` under `noop-cycle` |
| Imported days and day values | `dailyMetric`, `appleDaily`, `metricSeries`, `appleStepHour` |
| ECG, live sessions | The same tables |

### When something is already here

- Readings: the same second of the same device. Heartbeats and steps: a minute that has own rows stays as it is.
- Nights: any overlap on the same source. **A night whose times were corrected in the other app replaces ours if ours was
  never corrected** (decided by the owner). Details: [`core-coach-check.md`](core-coach-check.md), part 2.
- Workouts: any workout here that starts within a minute of it.
- Weight, body measures, lab values: one per kind and day. Journal: one answer per question and day.
- Food: the same food within a minute. Period start: one within ten days.
- Nights, workouts and imports the wearer deleted here stay away.
- Data the other app once took from this one is recognised by its ids (`m-food-forge-`, `forge-weight-`, `forge-tw-`).
- Streams with a storage limit only fill the room that is left, so nothing here is pushed out.

### Counted, not taken over

Sober log, medications (the known ones and those in the wearer's list), training plans, photos, meal plans, coach
messages, cycle notes without a match here, period days without a flow level, foods without a serving weight, unknown
log items. Unknown tables and sources are counted; unknown columns are listed in the report and, on iPhone, in the log.

### How the new days are scored

Two existing mechanisms:

1. `WhoopStore.markAnalysisInputsChanged`, in the same transaction: the mark every writer of raw data sets. It makes the
   daily analysis score exactly those days again and reuse the others.
2. `OlderStrapRecords.toScore`: the pass that scores filled-in days from before a strap was paired. The import stores
   its first new day in the cursor `import:scoreFrom`; `toScore` now reads it too. Both phones already ask every minute
   while Today or Devices is open. The cursor goes only when a pass has stored the scores.

Tested with a day 60 days back, which the ordinary pass does not reach.

### Where the facts come from

The other app's public source, commit a39423b2: `Database.swift` (tables up to its v71), `ForkData.swift` (ids of data
that came from here), `BackupAuraState.swift` (settings in the backup), `LogCatalog.swift`, `CycleLog.swift`,
`DetoxLog.swift`, `SoberGoal.swift`, `SoberPack.swift`, `NoopMedicines.swift`.

### What still needs a real backup

- **A backup written by the app itself.** The tests build one from its public schema.
- A large one: time, memory and space for several gigabytes in one transaction were not measured.

### For the owner to decide

- Hand-set sleep stages have no column here. The night comes with its times and stages, without the mark that they were
  set by hand. Keeping the mark would need one nullable integer column on `sleepSession`; none was added.

## 3. On the phones

- Shared text: `Strand/Data/ImportReportText.swift` (linked into `NoopCoreJNI`), one line per kind.
- iPhone and Mac: a card "Aura backup" in `DataSourcesView.swift`. The Fitbit export uses the existing card, which now
  shows the same kind of report. **Not compiled**: there is no Xcode here.
- Android: the same in `DataSourcesScreen.kt`, the page Forge settings open. The report stays on the card instead of a
  toast. Kotlin only copies the file and shows the answer of `import.file` (kind `forkBackup`).
- As before, the phones' file pickers take a file, not a folder. A folder works on the Mac.

## Tests

All data in them is made up; no real person's data.

| Test | Sample |
|---|---|
| `StrandImport/FitbitCSVExportTests` | CSV and JSON texts written in the test |
| `NoopCoreJNI/WearableImporterStoreTests` | The same, stored twice |
| `WhoopStore/ForkBackupImportTests` | `sibling_v12_2_1_store.sql` (the other app's schema, already in the repository) plus made-up rows |
| `NoopCoreJNI/ForkBackupImportBridgeTests` | The same as a ZIP, from file to words, and the scoring pass |

### Run on 2026-12-26, on Linux

| Run | Result |
|---|---|
| `swift test` in `StrandImport`, `WhoopStore`, `NoopCoreJNI` | 502, 1237 and 1088 tests run, no failure |
| `swift test` in `StrandCore` | 2120 tests run, one failure as root: `testARestoreThatCannotLandLeavesTheStoreAndCanBeRetried` needs a folder it may not write, and root may write everywhere. Without that override `BackupArchiveTests` passes, and so do both backup import suites |
| `./gradlew compileFullDebugKotlin` | Builds, with `-Pnoop.swiftCore=false` |
| Android unit tests: `com.noop.ingest`, `ImportFailuresTest`, `StudioTextFallbackTest`, `WorkoutEditingTest`, `WorkoutEditDeviceIdTest` | 403 tests, no failure |
| `Tools/` Python tests | 887 tests, one failure: the translation gate, because the words in `imports-strings.md` are not in the catalogue yet |

Not run: any Xcode build, `StrandTests`, the Swift core built for Android (no Android Swift SDK here), the other Android
unit tests, a phone or an emulator. The Swift packages were linked against SQLite 3.54.1 with the options from
`docs/BUILD.md`, not the pinned 3.53.4, because sqlite.org is blocked here.
