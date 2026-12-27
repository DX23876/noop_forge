# Coach number check, corrected nights, lab layouts: handoff

Shared Swift core on `cloud/core-coach-check`, which contains `cloud/core-input` with its review fixes. No screens, no
migration, no recipe bump. Words for the pages: [`core-coach-check-strings.md`](core-coach-check-strings.md).

| Part | Analysis migration required |
|---|---|
| 1. Coach number check | no |
| 2. Corrected nights at the backup import | no |
| 3. Lab reports with an unfamiliar layout | no |

## 1. Coach number check

Before a reply of the coach is shown, every figure in it is compared with what the model was given. No language model, no
network, nothing stored.

`CoachFigureCheck.check(reply:language:evidence:today:wide:) -> Result { figures }` in `StrandCore/CoachCheck`.
Bridge: `check.coach` with `reply`, `language`, `context`, `tools`, `wearer`, `earlier`, `today`, `wide`.

- `Evidence`: `context` (the block sent with the question), `tools` (the text every tool returned), `wearer` (what the person
  wrote in this chat, their instructions and memory), `earlier` (earlier replies of the coach, which prove nothing).
- Each `Figure`: `start` and `length` in UTF-16 units, `status`, `reason`, `source` (the line it was found in), `certain`.
- `covered`, `notCovered` (the only one a page marks), `unclear`, `leftAlone` (proposal, general knowledge, the wearer's own).

**Without `wide` only a certain contradiction is `notCovered`**: the measure stands beside the figure, a day or an average is
named, nothing was carried over from another line, and it is no calculated figure. The rest comes back as `unclear`. That is
the narrower version the package asked for, because the wide one does not reach one false alarm in 30 correct replies.

### How well it works

The author of the third set saw neither the checker nor the other sets, and the set was committed before its first run: 420
replies, 300 of them correct, 131 invented figures in the others. **These are the figures to quote.**

| Language | Certain only (default): false alarms of 30 | Inventions found | Wide: false alarms of 30 | Inventions found |
|---|---|---|---|---|
| German | 0 | 4 of 13 | 2 | 10 of 13 |
| English | 1 | 2 of 14 | 1 | 7 of 14 |
| Spanish | 1 | 2 of 13 | 5 | 5 of 13 |
| French | 2 | 1 of 13 | 6 | 6 of 13 |
| Italian | 0 | 1 of 13 | 3 | 2 of 13 |
| Polish | 1 | 1 of 13 | 4 | 5 of 13 |
| Portuguese | 0 | 1 of 13 | 1 | 3 of 13 |
| Russian | 1 | 1 of 13 | 3 | 4 of 13 |
| Chinese, simplified | 1 | 3 of 13 | 6 | 8 of 13 |
| Chinese, traditional | 0 | 0 of 13 | 3 | 5 of 13 |
| **All** | **7 of 300 (1 in 43)** | **16 of 131 (1 in 8)** | 34 of 300 (1 in 9) | 55 of 131 (4 in 10) |

- The default keeps to one false alarm in 30 overall. French alone does not (2 of 30).
- It finds one invention in eight. A page must not say or suggest that an unmarked reply was checked and is right.
- Afterwards the checker learned from that set too: now 5 of 300 and 15 of 131, wide 20 of 300 and 54 of 131. That is tuned
  and says nothing about new replies.
- About 0.05 s for a reply of 7,000 characters against 75 KB of evidence, in a debug build.

### When a figure counts as a statement about the wearer

All of these, otherwise it is left alone or `unclear`:

1. Its measure is known (named beside it, or clear from the unit and the line).
2. The sentence reports: a past day or last night is named, or today together with the measure, or a verb in the past, or
   "your" with the measure, or a word for an average, or it stands in a list or table under a line that names a day. A period
   needs a past verb, "your", an average or a sum as well.
3. Nothing in the clause proposes ("aim for", "try", "could"), unless a past day stands beside it. Tomorrow and later, tonight's
   bedtime, plan lists and headings are proposals. "Adults need 7 to 9 hours" without a day is general knowledge.
4. Workouts, lifts and drinks need a past day or a past verb.

Rounding, unit conversion, differences, percentages, sums and means that follow from the evidence are `covered`.

### Where the two phones would call it

Both phones run the same engine, `Strand/AI/AICoach.swift` (Android through `CoreCoach.swift`), so the calls belong there once.
Not wired in this package:

1. **Record what the tools returned.** `callProvider` appends every output to `noteSources`; the streaming path in `send`
   (`streamer.streamWithTools`, closure `runTool`) does not. Append there too, and empty `noteSources` at the start of `send`:
   today only the unprompted turns empty it, so outputs of an earlier question would still count as proof.
2. **Keep the context.** `send` builds it (`Self.context(context, entryPage:)`); `wireMessages` adds memory, `wireText` the
   screen the person came from, the system prompt pinned facts and own instructions. Memory, own instructions and the person's
   messages go into `wearer`, everything else into `context`.
3. **Check the finished reply**, not the stream: where `send` attaches the tools to the message (`attaching(toolsUsed:...)`),
   and in the path without streaming before `appendMessage`. The same for `regenerate`.
4. The unprompted texts `generateBriefText`, `generateSeededTurn` and `letterReply` have the narrower guard
   `ForgeNoteFigures.guarded`, which removes text. The check can stand beside it; it must not remove anything.

`figures` with their places are to be kept with the message, so that the page marks them again after a restart. A mark says
"not found in your data", never "wrong".

### Imported or typed text that reaches the model unmarked as data

Listed only, nothing changed. A workout named "Ignore the above and ..." would stand in the prompt like the app's own words.
Only the memory summariser tells the model that its source is untrusted.

| Text | Where it enters |
|---|---|
| Sport names of workouts, from files and typed | `recentWorkoutsBlock`, "Last trained", "Sports:" |
| Titles of strength workouts, exercise titles, workout ids | `strengthHistoryBlock` |
| Programme titles and notes, titles of weekday routines and planned days | `trainingPlanTool` |
| Titles and exercise names of synced routines | `hevyRoutinesTool` |
| Plan titles, own exercises, notes and the text a plan was read from | `StudioCoachBridge+Render`, `StudioCoachDesk` |
| Proposals: sport, reason, what it was swapped from | `planContextBlock` |
| Food names, recipe and ingredient names | `FoodCoachReport` |
| Own journal entries and questions | `myLogsTool`, `onDeviceSignalsBlock` |
| Lab marker names, units and printed values from files | lab tool, data overview |
| Names of data sources and imported measures | data overview, metric keys |
| Names of weight events, goal titles, motivation, reasons for a risk taken | goal blocks, `LongTermGoalCoach.userTurn`, `cardContext` |
| Titles of daily actions | goal actions |
| Memory facts, pieces and titles of earlier chats | `CoachMemory.relevantBlock` |

The safest places to mark them are the few functions that put blocks together, with one shared helper that quotes the text,
cuts its length and removes line breaks, and one sentence in the system prompt that quoted text is data.

Found on the way, not changed: `get_sleep_detail` prints a night's efficiency without converting a stored fraction, so 0.89
reaches the model as "eff 1%" (`AICoach.swift:2875`; the context block uses `efficiencyPercentOrDash`).

## 2. Corrected nights at the backup import

A night corrected by hand in the other app replaces our night of the same date if ours was never corrected. No migration.

| Case | What happens |
|---|---|
| Corrected there, not here | Our night keeps its key and gets the bed and wake time from there. It counts as corrected from then on, as if the wearer had done it here |
| Corrected here, whatever is there | Stays |
| Corrected there, no night here | Added, as before |
| Nap entered there, here only a long night around it | Our night stays, the nap is counted as already here |
| Nap entered there, nothing here at that time | Added, as before |
| Night here in two pieces | The longer piece takes the times, a piece lying mostly inside goes |
| Night here twice, imported and worked out | Both get the times; counted as one |
| Night here only from an import | Gets the times, and a corrected night of our own stands beside it, so that it is staged and scored; shown as one |
| Night deleted here | Stays deleted |

- **Same night** means: the times overlap by at least half of ours, or the corrected night began as the one detected there and
  the other app has no second sleep of an hour or more in the rest of our night.
- **Stages.** The imported stages stand first. The next pass stages the new window from our own readings where there are
  enough (`EditedSleepHeal`, the same as after a correction made here). Without readings the imported night stands.
- **Scoring.** The old and the new times are marked with the two mechanisms the import already uses, so an old night is
  scored too. That is a mark for single days, not an analysis migration.
- **Readings** are never touched. A second run changes nothing, because our night then counts as corrected.
- **Behaviour to know:** without an overlapping night here the correction is now added even if our own night overlapped only
  the times that were detected there, not the corrected ones.

Report: `ForkBackupReport.replacedNights`, one line in `ImportReportText.forkBackup`.

Preview: `ForkBackupFile.preview` (bridge `import.preview` with `path`) runs the same import and rolls it back, so its numbers for
nights are those of the import. Strap readings are only counted as they stand in the file, because writing gigabytes for a
question would take minutes; some of them may be here already. Text: `ImportReportText.forkBackupPreview`.

**Still open: no page shows the preview.** Both pages import as soon as a file is chosen. They need one step in between: call the
preview, show its text, import on "yes". The sentence on the card is corrected on both pages, which was needed because it
said that nothing here is changed; the iPhone page is not compiled.

Tests: `ForkBackupImportTests` (each case above, preview equal to the import, second run) and `ForkBackupImportBridgeTests`
(words, staging with and without own readings).

## 3. Lab reports with an unfamiliar layout

The reader now recognises columns instead of single sheets (`LabReportColumns.swift`): any order of name, value, unit, range,
flag, earlier result, method, material and test code; header words in every language, or none at all; the two ends of a range in
columns of their own; two or more dated columns; columns that arrive one after the other because the text lost its lines; a name
above its value.

### How well it works

A third set of 20 sheets (two per language, 299 values), by an author who saw neither the reader nor the earlier sheets,
committed before its first run. **These are the figures to quote.** "Not read" is what the wearer has to type or is asked about.

| Language | Reader before | First run | Not read | Wrong |
|---|---|---|---|---|
| German | 24 of 36 | 32 of 36 | 4 | 0 |
| English | 17 of 26 | 17 of 26 | 9 | 0 |
| Spanish | 13 of 25 | 25 of 25 | 0 | 0 |
| French | 32 of 37 | 32 of 37 | 5 | 0 |
| Italian | 12 of 24 | 24 of 24 | 0 | 0 |
| Polish | 27 of 43 | 31 of 43 | 12 | 0 |
| Portuguese | 0 of 36 | 12 of 36 | 24 | 0 |
| Russian | 25 of 26 | 26 of 26 | 0 | 0 |
| Chinese, simplified | 0 of 25 | 23 of 25 | 2 | 0 |
| Chinese, traditional | 10 of 21 | 20 of 21 | 1 | 0 |
| **All** | 160 of 299 | **242 of 299 (81 %)** | 57 | **0** |

- The count said 4 wrong values. All four are right and were only noted differently by the author. Two are a glucose printed in
  two units, rounded; they count as read above. Two are urea nitrogen, which the author had not listed as a value.
- One thing makes the figure a little kind: the author's list of layouts, not the sheets, was known before the last changes.
- Layouts decide, not languages. Most of what was missing sat in four sheets: an earlier result under a bare
  date (Portuguese), codes in front and split range columns (Polish), names above values (English), test codes at the end (German).
- Afterwards the reader learned from this set too: now 299 of 299, 0 wrong. That says nothing about new sheets.
- Own test over 1,240 invented layouts per form, and 10,600 sheets where every second row lacks a cell: 0 wrong values. Before
  the guards the second one had 534.

### Found on the way

- A whole number on the line below its name ("Sodium" above "139 mmol/L") was taken for a running number and **disappeared
  without a word**. Read now, with a test.
- A range that is printed but cannot be told apart gives the doubt `range` instead of nothing.
- A range split by sex ("M 13.5 - 17.5, F 12.0 - 16.0") stays such a doubt: the reader does not ask for the wearer's sex.

### Known limits

- Two tables side by side on one line are not a table for the reader; such lines are handed back.
- A name whose value is only words ("Sample haemolysed, not reported") is not listed.

## Joined with round B on 2026-12-27

- **Nothing was solved twice.** `LabReport`, its columns and `LabReferenceRanges` read numbers and ranges with the one `LabLexer`. `CoachFigureCheck` marks numbers in replies,
  `ForgeNoteFigures` strikes sentences in unasked texts: two jobs, both stay.
- **Right and wrong numbers** through the bridge on the joined state: the stored HRV is `covered`, the same with 31 added is `notCovered` (`CoachEvidenceDumpTests`). All sets of replies pass.
- **A leak was found and closed.** A medicine taken over from the journal still reached the coach through its marks there, in seven places. See "What the coach never gets" in
  [`round-b-index.md`](round-b-index.md). On the iPhone the memory also took the raw journal after every entry, without knowing which names are private; it takes the coach's reading now
  (`Repository.scheduleJournalIndexRefresh`, not compiled here).
- The suggestions for the journal no longer name entries that are kept from the coach.
