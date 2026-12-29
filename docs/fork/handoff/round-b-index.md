# Round B: everything in one place

For whoever builds the pages: per feature the functions, the operations, where it is stored, and what is open. The iPhone calls the
Swift name, Android the operation through `CoreCall`. The linked handoff has the arguments, the states to draw and the decisions.
The texts stand beside each handoff in a file ending in `-strings.md`.

## Features

A single name under "Stored in", such as `heatAnswer`, is a kind of record in the table `raceRecord` (see "Tables").

| Page or place | Swift | Operations | Stored in | Handoff |
|---|---|---|---|---|
| Sober counter | `SoberCounter`, `SoberLookBack`, `SoberSafety`, `SoberText` | `sober.*`, `sober.outside` for notification, widget and lock screen | v134 | [round b, 1](core-round-b.md) |
| Medication list, reminders | `MedicationPlan`, `MedicationText` | `medications.*` | v135; the link to a journal entry in `medicationLink` | [round b, 2](core-round-b.md) |
| Cycle | `CyclePhaseEngine` | `cycle.forecast`, `cycle.phase`, `cycle.fertileReminder` | no new table; the confirmation for the reminder in the core settings | [round b, 3](core-round-b.md) |
| Medals, suggestions for the week | `Medals`, `Quests` | `medals.read`, `medals.seen`, `quests.read`, `quests.choose` | v137 | [round b, 4](core-round-b.md) |
| Forgecore (energy battery) | `EnergyBatteryRead` | `energyBattery.read` | nothing, worked out when read | [everyday, 1](core-everyday.md) |
| Meals for the rest of today, shopping list | `MealPlanBook` | `mealPlan.*` | v136; an eaten meal in the food log | [everyday, 2](core-everyday.md) |
| AgeLess with sliders | `HealthspanSliders`, `AgeSlidersText` | `ageSliders.*` | nothing, only plays through | [everyday, 3](core-everyday.md) |
| Best times, repeated stretches | `RouteBook`, `RouteDigests` | `routes.refresh` first, `routes.best`, `routes.stretches` | v138 for the ways, `stretch` for the names | [endurance, 1](core-endurance.md) |
| Map of all ways, private places, every line that leaves the app | `WayBook` | `ways.*` | v138, `privacyPlace`, `formerPrivacyMiddle` | [endurance, 2](core-endurance.md) |
| Heat form | `HeatForm`, `HeatBook` | `heat.*` | `heatAnswer`, `weather` | [endurance, 3](core-endurance.md) |
| Reserve in hard intervals | `ReserveBook` | `reserve.read`, `reserve.live`, `reserve.ride` | nothing, worked out when read | [endurance, 4](core-endurance.md) |
| Run with walking breaks | `StudioRunWalk` | `studio.runWalk.*`; `finish` after every session | the Studio plan and its planned days | [running, 1](core-running.md) |
| What you could run, and the race page | `RunningBook.outlook` | `studio.running.outlook` | nothing | [running, 2](core-running.md) |
| Follow a route | `RouteFollower` | `studio.running.follow.*` | nothing, open only while it runs | [running, 3](core-running.md) |
| Beat for the steps | `StepBeat` | `studio.running.cadence`, `studio.running.beat` | nothing | [running, 4](core-running.md) |
| Today without a plan | `StudioController.daySession` | `studio.day.today`, `studio.day.start` | the session it starts, as any Studio session | [running, 5](core-running.md) |
| Are you getting fitter | `RunningBook.fitness` | `studio.running.fitness` | nothing | [running, 6](core-running.md) |
| Test week for strength | `StrengthTestWeek`, `StrengthTestBook` | `studio.strengthTest.*` | `strengthTest` | [running, 7](core-running.md) |
| Track mode | `TrackLaps` | `studio.running.track.*` | nothing; `finish` hands over the laps, the page saves them with the workout | [running, 8](core-running.md) |
| Workout page: shorten, bring back, forgotten stop | `SessionSpan`, `StopCheck` | `span.*` | `workoutSpan`, `stopAnswer` | [care, 1 and 2](core-training-care.md) |
| Plan: move a day | `PlanMove` | `studio.plan.moveDay*`, `plan.day.move*` | in the stored plan | [care, 3](core-training-care.md) |
| Plan: pause and return | `PlanPauseBook` | `plan.pause.*` | `planPause` | [care, 4](core-training-care.md) |
| Why a value is missing, gaps in curves | `MetricStates`, `CurveReasons` | `values.states`, `values.curve` | nothing | [care, 5 and 6](core-training-care.md) |
| Setup: order of Today | `TodayStart` | `onboarding.today` | nothing; the page saves the order it gets | [care, 7](core-training-care.md) |
| The strap does not connect | `StrapHelp` | `strap.help`, `strap.helpTick` | ticks in the settings, for a day | [care, 8](core-training-care.md), while pairing [gaps, 5](core-gaps.md) |
| Own routes for the session of today, all own routes and race courses | `RouteSuggestions`, `OwnRouteBook` | `routes.refresh` first, `routes.suggest`, `routes.own` | v138, read only | [care, own routes](core-training-care.md) |
| Year in sport | `YearInSport` | `routes.refresh` first, `year.read`, a map only from `ways.map` | nothing | [year](core-year-routes.md) |
| Share a workout as a picture | `ShareBook` | `share.workout.place` first, then `share.workout.picture` | `noPrivatePlace`, and the places of the map | [sharing, 1](core-sharing-and-voice.md) |
| Picture beside the morning or the weekly notification | `NotificationPicture` | `picture.night`, `picture.week`, then `picture.shown` | a cursor with the last day | [sharing, 2](core-sharing-and-voice.md) |
| The figure and its sentence (`poseOnly` for the pose alone) | `Figure` | `figure.read`, `figure.answer` | the yes or no in `conversationPreference` | [sharing, 3](core-sharing-and-voice.md) |
| "No, thanks" to an offer | `OfferAnswers` | `offers.read`, `offers.answer` | `offerAnswer` | [gaps, 4](core-gaps.md) |
| Medicines of the journal, and the journal page | `MedicationJournal` | `medications.journal`, `medications.takeOver`, `inJournal` of `medications.state` | `medicationLink`, and the journal | [gaps, 1](core-gaps.md) |
| After a workout | `AfterWorkout` | `afterWorkout.read`, with its `voiceId` into `conversation.ask` | nothing of its own | [gaps, 2](core-gaps.md) |
| During a workout, the one extra line | `LiveLine` | `liveLine.pick` once a second | nothing | [gaps, 3](core-gaps.md) |
| Weather of past workouts, asked once for the heat form and the fitness reading | `PastWeather` | `weather.past.read`, `weather.past.set`; `askWeather` on both pages | `weather`, the yes in the core settings | [gaps, 6](core-gaps.md) |
| New loops from here, and the regions of map data for them | `LoopRoutes`, `RouteRegions`, `RouteRegionHost` | `loops.find`, `loops.choices`, `regions.*` | region files in the app folder, not in a backup | [care, loops](core-training-care.md) |
| Say a set | `SpokenSet` | `input.set` | nothing, the page saves | [input, 1](core-input.md) |
| One line for anything | `QuickLine`, `QuickLineFood` | `input.line` | nothing, the page saves | [input, 2](core-input.md) |
| Lab reports, from text, a photo or a scan | `LabReport.read(_:)`, `LabReport.read(scans:)` with `LabScanWord` | `input.lab` with `text` or `readings` | nothing, the page saves into the lab book | [input, 3](core-input.md) |
| Imports: Fitbit | `FitbitCSVExport` | `import.file` | the tables that exist | [imports, 1](imports.md) |
| Imports: a backup of another fork, asked before it writes | `ForkBackupFile.preview`, then the import | `import.preview`, then `import.file` with `forkBackup` | the tables that exist | [imports, 2](imports.md), [coach check, 2](core-coach-check.md) |
| Numbers in a reply of the coach | `CoachFigureCheck.check` | `check.coach` | nothing | [coach check, 1](core-coach-check.md) |

`routes.refresh` comes before anything that reads the ways, `studio.load` before any operation that begins with `studio.`.

## Every new operation

- `afterWorkout.`: `read`
- `ageSliders.`: `outcome`, `read`, `way`
- `check.`: `coach`
- `cycle.`: `confirmFertileReminder`, `fertileReminder`, `forecast`
- `energyBattery.`: `read`
- `figure.`: `answer`, `read`
- `heat.`: `advice`, `answer`, `read`
- `import.`: `preview`
- `input.`: `lab`, `line`, `set`
- `lab.`: `ratings`
- `liveLine.`: `pick`
- `loops.`: `choices`, `find`
- `mealPlan.`: `alternatives`, `card`, `eat`, `exclusions`, `make`, `read`, `remove`, `servings`, `setExclusions`, `shopping`, `swap`, `tick`
- `medals.`: `read`, `seen`
- `medications.`: `answer`, `days`, `delete`, `journal`, `reminders`, `save`, `state`, `takeOver`
- `offers.`: `answer`, `read`
- `onboarding.`: `today`
- `picture.`: `night`, `shown`, `week`
- `plan.day.`: `move`, `movePreview`
- `plan.pause.`: `end`, `preview`, `read`, `set`, `undo`
- `quests.`: `choose`, `read`
- `regions.`: `credits`, `host`, `install`, `installed`, `list`, `remove`
- `reserve.`: `live`, `read`, `ride`
- `routes.`: `best`, `forgetStretch`, `markStretch`, `nameStretch`, `own`, `put`, `refresh`, `session`, `stretches`, `suggest`
- `share.workout.`: `notPrivate`, `picture`, `place`
- `sober.`: `choices`, `delete`, `detail`, `edit`, `end`, `outside`, `pause`, `relapse`, `removeEntry`, `resume`, `setSince`, `start`, `state`, `undoRelapse`, `urge`, `use`
- `span.`: `keepEnd`, `preview`, `read`, `restore`, `stop`
- `strap.`: `help`, `helpTick`
- `studio.day.`: `start`, `today`
- `studio.plan.`: `moveDay`, `moveDayPreview`
- `studio.runWalk.`: `breaks`, `change`, `finish`, `offer`, `start`, `state`
- `studio.running.`: `beat`, `cadence`, `fitness`, `outlook`
- `studio.running.follow.`: `close`, `fix`, `open`, `tick`
- `studio.running.track.`: `close`, `finish`, `fix`, `open`, `tap`, `undo`
- `studio.strengthTest.`: `confirm`, `end`, `hurts`, `offer`, `set`, `start`, `state`, `undo`
- `values.`: `curve`, `states`
- `ways.`: `deletePlace`, `map`, `places`, `savePlace`, `shareLine`
- `weather.past.`: `read`, `set`
- `year.`: `read`

Older operations that answer more now: `cycle.phase`, `journal.quickBoard` (leaves out what the medication list asks for), the journal's page and entries (`onMedicationList`), `import.file`.

## Tables

| Migration | Tables | Holds |
|---|---|---|
| v134 | `soberHabit`, `soberStretch`, `soberEntry` | counters, their stretches and pauses, urges and relapses with notes |
| v135 | `medication`, `medicationDose` | the list, one row per answered dose |
| v136 | `mealPlanItem`, `mealPlanExclusion`, `mealPlanTick` | planned meals, what somebody does not eat, ticks of the shopping list |
| v137 | `medal`, `quest` | medals with their day, chosen suggestions |
| v138 | `routeDigest` | a short form of every recorded way, worked out from the points |
| v139 | `removedEntry` | what was deleted, so an older backup does not bring it back |
| v140 | `foodRecipe.cookedGrams` | what a pot weighed once cooked |
| v141 | `foodChoice` | the food meant by a word in a typed meal |
| v142 | `supplement`, `supplementIntake` | supplements with the nutrients on their label, what was taken |
| v143 | `foodPlan` | food planned for a day and not eaten yet |

`raceRecord` is older (v131). It got new kinds without a migration: `stretch`, `privacyPlace`, `formerPrivacyMiddle`, `strengthTest`, `heatAnswer`,
`workoutSpan`, `stopAnswer`, `planPause`, `medicationLink`, `offerAnswer`, `noPrivatePlace`.

All tables are part of a backup. A backup from before them opens, and the tables are then empty. The schema ends at v143, and no part of the round
changes a stored score: `Analysis migration required: no` for all of it.

## What the coach never gets

The sober counter, the medication list and the body scan never reach the coach, whatever somebody allows under "Data access".
`CoachNeverHearsTests` fills a store, allows everything and searches all that a model could be given. It also fails as soon as code of the coach names one of the three.

- **A medicine that was taken over from the journal** keeps its marks there, and the journal is something the coach may read. Such an entry now carries
  `onMedicationList` and is left out everywhere for the coach: log, patterns, memory, evening question, suggestions for the journal and habits for a goal. It counts for all
  its entries, also the ones from before.
- **A medicine that is only in the journal** follows the switch "Keep from the coach" there, which is on by default. Deleted from the list, an entry follows that switch again.
- **For the pages:** the pickers for a habit goal (`ForgeGoals.kt`, `Repository.journalHabitChoices`) should leave out entries with `onMedicationList`. The coach reads
  the goals, so a goal with such an entry, also one set earlier, would name it.
- What somebody writes to the coach in the chat is theirs to tell.
- The body scan (`body-scan`) is not in this branch. Nothing in it touches the coach.

## Lab reports: the review page

Decided on 2026-12-27, for both phones:

- **A photo or a scan always leads to one review page.** Every value stands beside the printed line it came from.
- **Nothing is stored before the wearer confirms that page.** The core writes nothing either: `input.lab` only answers.
- **Values the reader is unsure about are confirmed one by one**, the others with one tap for all.

What the core gives for it:

| On the page | From the answer |
|---|---|
| The value and the printed line beside it | `value`, `unit`, `bound`; `line`, with `printedValue` and `printedUnit` as on the paper |
| Confirm one by one | every entry of `findings` whose `doubts` is not empty; each doubt is a question with a text of its own |
| One tap for all | the entries of `findings` with empty `doubts` |
| "Not taken over" | `unassigned`, with its `line` and `reason`; to type in, never silently dropped |
| The day | `suggestedDay`, otherwise ask; the `day` of a finding wins for that value |
| Before anything else | `severalPeople`: say that two people seem to be on the sheet |

The line beside a value matters for the sure ones too: a letter O printed in place of a zero looks like a zero to the reader and carries no doubt. On photos of unseen sheets about
four of ten values that were read right carried a question, most often the high and low ones, so the page must make single confirmations quick.
**A photo needs two readings with the places of the words**, otherwise every value asks.

## One question, one answer

Where two packages touched the same fact, this one decides. Do not work it out again on a page.

| Question | The one answer |
|---|---|
| Is there a plan today? | `studio.day.today`. A paused plan is `paused`, never "no plan". It also says so when somebody without a plan paused training |
| Which week of the plan is it? | `StudioPlan.weekIndex(of:)`, empty while the plan waits; `weekIndexOrNext(of:)` for the week it goes on with. Also for a plan with walking breaks. Never count from the start day |
| What is easier after a pause? | `PlanPause.wayBack`. The Studio plan, the run and walk plan, a session without a plan and the suggestions of the week all read it |
| Which route for today? | `routes.suggest`. Hand it the `session` that `studio.day.today` or the plan gave, then follow it with `studio.running.follow.open` and the `polyline` as `line` |
| How fast could I run? | `RunningBook.outlook`, for "What you could run" and the race page. `routes.suggest` works with the usual easy speed, which is another question |
| How long and how far was it? | the stored row. A shortened workout is cut everywhere: best times, forecast, fitness, own routes, records and the year |
| What may leave the app? | `share.workout.picture` for one workout, `ways.map` with `forSharing` for all ways; `ways.shareLine` cuts any other line. All three hide the same ground by one rule, also when no place is marked; ask `share.workout.place` before each. No other line, also not one from `routes.suggest` or `year.read` |
| Why is there no value? | `values.states` for what the strap measures. The fitness reading has reasons of its own (`missing`), since it is about runs |
| Is this number of the coach right? | `CoachFigureCheck` marks what is not in the data, in a finished reply, and removes nothing. `ForgeNoteFigures` strikes sentences from the texts the coach writes unasked. Two jobs, both stay |
| What stands on a lab sheet, and which range? | `LabReport.read` for a sheet, as text or as a picture, `LabReferenceRanges` for a stored value. Both read numbers and ranges with the one `LabLexer` |

## Open points

**Before a page ships**

- Enter its words into the catalogue. The files with them carry `// i18n: data`, so no gate reports them.
- 74 texts, 70 of them of the input package, are plain literals that are not in the catalogue. `Tools/i18n_audit.py --ci origin/work` and four Tools tests
  (`test_help_wording` three times, `test_i18n_audit_gate` once) fail for that reason alone.

**Not connected yet**

| Feature | Missing |
|---|---|
| Coach, numbers | The coach does not call the check yet. Where it has to, and which tool outputs have to be kept first, stands in [coach check, 1](core-coach-check.md). A page must not suggest that an unmarked reply was checked and is right: it finds one invention in eight |
| Coach, sleep | `get_sleep_detail` hands the model an efficiency of 0.89 as "1%" (`AICoach.swift`). Older than this round, not changed |
| Coach, foreign text | Names from files and typed names reach the model unmarked as data; the list stands in the same handoff |
| Backup of another fork | No page shows the preview; both import as soon as a file is chosen. Sober entries and medications are only counted, although the tables exist now |
| One line for anything | "took my ibuprofen" answers `cannotLog` with the id `medication`. Say "open your list", a line cannot tick a dose yet |
| Workout picture | The older share picture does not use the private places. Only `share.workout.*` does |
| Medication list | The habit pickers above |
| Lab reports | The iPhone page takes everything at once, loses the printed range and hands over lines instead of words with their places. What to build: "Lab reports: the review page" above. Models for Russian and Chinese are not in the app (8.7 MB), which is the owner's decision ([input, 3](core-input.md)) |
| Loops | Region files have to be hosted somewhere, and their size and rhythm are the owner's decision ([care, loops](core-training-care.md)) |

**Only a phone, a strap or a real file can show**

- The whole round was tested on Linux only: no build with Xcode or Gradle, no StrandTests, no real strap.
- Following a route, track mode, the beat, the player with walking breaks and a locked phone ([running](core-running.md), last section).
- Reserve with a power meter, heat form and fitness with somebody's own months.
- A shared picture: that the file carries no place or time, and whether names on the map give the area away.
- Reminders of the medication list across a clock change and a trip, on both phones.
- Real exports of Fitbit, a real backup of another fork, real lab sheets.

**For the owner to decide:** the lists "Decisions" in [round b](core-round-b.md), [endurance](core-endurance.md), [everyday](core-everyday.md) and [training care](core-training-care.md).

## Tested on the joined state

On 2026-12-27, on Linux, after the finished lab reader was merged in. The packages it did not touch (WhoopStore, StrandAnalytics, RouteRegions) are from the merge before it:

| Package | Tests | Failed |
|---|---|---|
| StrandTraining | 1,215 | 0 |
| WhoopStore | 1,255 | 0 |
| StrandAnalytics | 4,109 | 0 |
| StrandCore | 2,360 | 0 |
| NoopCoreJNI | 1,157 | 0 |
| StrandImport | 542 | 0 |
| Tools/RouteRegions | 3 | 0 |
| Tools (Python) | 896 | 4, the missing translations above |

- **The test that failed after midnight** (`CorePostOffloadPassTests`) was wrong, not the app. Its "last hour" began yesterday between midnight and one, so yesterday really had moved and one day more was
  scored again. The scores were those of a full pass even in the failing run. For a wearer the first sync after midnight works on one day more, and nothing shown is wrong. The test now hands over only
  readings of today, and a second one brings the hour before midnight on purpose, at any time of day. Tried at six hours in UTC and three each in Berlin, Los Angeles and Tokyo. The engine reads
  the phone's clock in many places, so a truly fixed clock would have meant rebuilding it for one test.
- A right number in a reply of the coach is `covered`, a wrong one `notCovered`: `CoachEvidenceDumpTests`, `CoachFigureCheckTests`.
- A backup from before the new tables restores with them empty: `RoundBBackupTests`.
- `CoachNeverHearsTests` was tried against itself: without the filter it finds the medicine in seven places, with it in none.
