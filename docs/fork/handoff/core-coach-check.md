# Coach number check, corrected nights, lab layouts: handoff

Shared Swift core on `cloud/core-coach-check`, which contains `cloud/core-input` with its review fixes. No screens, no
migration, no recipe bump. Words for the pages: [`core-coach-check-strings.md`](core-coach-check-strings.md).

| Part | Analysis migration required |
|---|---|
| 1. Coach number check | no |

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
