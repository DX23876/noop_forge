# Round B: which page needs which calls

One short index over all handoffs of the round, for whoever builds the pages. The iPhone calls the Swift name, Android the
operation. The linked handoff has the arguments, the states to draw and the decisions; this file only says where to look.

| Page or place | Operations | Swift | Handoff |
|---|---|---|---|
| Sober counter | `sober.*`, `sober.outside` for notification, widget and lock screen | `SoberCounter`, `SoberLookBack`, `SoberSafety`, `SoberText` | [round b, 1](core-round-b.md) |
| Medication list, reminders | `medications.*` | `MedicationPlan`, `MedicationText` | [round b, 2](core-round-b.md) |
| Cycle | `cycle.forecast`, `cycle.phase`, `cycle.fertileReminder` | `CyclePhaseEngine` | [round b, 3](core-round-b.md) |
| Medals, suggestions for the week | `medals.read`, `medals.seen`, `quests.read`, `quests.choose` | `Medals`, `Quests` | [round b, 4](core-round-b.md) |
| Forgecore (energy battery) | `energyBattery.read` | `EnergyBatteryRead` | [everyday, 1](core-everyday.md) |
| Meals for the rest of today, shopping list | `mealPlan.*` | `MealPlanBook` | [everyday, 2](core-everyday.md) |
| AgeLess with sliders | `ageSliders.*` | `HealthspanSliders`, `AgeSlidersText` | [everyday, 3](core-everyday.md) |
| Best times, repeated stretches | `routes.refresh` first, `routes.best`, `routes.stretches` | `RouteBook`, `RouteDigests` | [endurance, 1](core-endurance.md) |
| Map of all ways, private places, every line that leaves the app | `ways.*` | `WayBook` | [endurance, 2](core-endurance.md) |
| Heat form | `heat.*` | `HeatForm`, `HeatBook` | [endurance, 3](core-endurance.md) |
| Reserve in hard intervals | `reserve.read`, `reserve.live`, `reserve.ride` | `ReserveBook` | [endurance, 4](core-endurance.md) |
| Run with walking breaks | `studio.runWalk.*`; `finish` after every session | `StudioRunWalk` | [running, 1](core-running.md) |
| What you could run, and the race page | `studio.running.outlook` | `RunningBook.outlook` | [running, 2](core-running.md) |
| Follow a route | `studio.running.follow.*` | `RouteFollower` | [running, 3](core-running.md) |
| Beat for the steps | `studio.running.cadence`, `studio.running.beat` | `StepBeat` | [running, 4](core-running.md) |
| Today without a plan | `studio.day.today`, `studio.day.start` | `StudioController.daySession` | [running, 5](core-running.md) |
| Are you getting fitter | `studio.running.fitness` | `RunningBook.fitness` | [running, 6](core-running.md) |
| Test week for strength | `studio.strengthTest.*` | `StrengthTestWeek`, `StrengthTestBook` | [running, 7](core-running.md) |
| Track mode | `studio.running.track.*` | `TrackLaps` | [running, 8](core-running.md) |
| Workout page: shorten, bring back, forgotten stop | `span.*` | `SessionSpan`, `StopCheck` | [care, 1 and 2](core-training-care.md) |
| Plan: move a day | `studio.plan.moveDay*`, `plan.day.move*` | `PlanMove` | [care, 3](core-training-care.md) |
| Plan: pause and return | `plan.pause.*` | `PlanPauseBook` | [care, 4](core-training-care.md) |
| Why a value is missing, gaps in curves | `values.states`, `values.curve` | `MetricStates`, `CurveReasons` | [care, 5 and 6](core-training-care.md) |
| Setup: order of Today | `onboarding.today` | `TodayStart` | [care, 7](core-training-care.md) |
| The strap does not connect | `strap.help`, `strap.helpTick` | `StrapHelp` | [care, 8](core-training-care.md), while pairing [gaps, 5](core-gaps.md) |
| Own routes for the session of today | `routes.refresh` first, `routes.suggest` | `RouteSuggestions` | [care, own routes](core-training-care.md) |
| Year in sport | `routes.refresh` first, `year.read`, a map only from `ways.map` | `YearInSport` | [year](core-year-routes.md) |
| Share a workout as a picture | `share.workout.place` first, then `share.workout.picture` | `ShareBook` | [sharing, 1](core-sharing-and-voice.md) |
| Picture beside the morning or the weekly notification | `picture.night`, `picture.week`, then `picture.shown` | `NotificationPicture` | [sharing, 2](core-sharing-and-voice.md) |
| The figure and its sentence (`poseOnly` for the pose alone) | `figure.read`, `figure.answer` | `Figure` | [sharing, 3](core-sharing-and-voice.md) |
| "No, thanks" to an offer | `offers.read`, `offers.answer` | `OfferAnswers` | [gaps, 4](core-gaps.md) |
| Medicines of the journal, and the journal page | `medications.journal`, `medications.takeOver`, `inJournal` of `medications.state` | `MedicationJournal` | [gaps, 1](core-gaps.md) |
| After a workout | `afterWorkout.read`, with its `voiceId` into `conversation.ask` | `AfterWorkout` | [gaps, 2](core-gaps.md) |
| During a workout, the one extra line | `liveLine.pick` once a second | `LiveLine` | [gaps, 3](core-gaps.md) |
| Weather of past workouts, asked once for the heat form and the fitness reading | `weather.past.read`, `weather.past.set`; `askWeather` on both pages | `PastWeather` | [gaps, 6](core-gaps.md) |
| New loops from here, and the regions of map data for them | `loops.find`, `loops.choices`, `regions.*` | `LoopRoutes`, `RouteRegions` | [care, loops](core-training-care.md) |
| Say a set | `input.set` | `SpokenSet` | [input, 1](core-input.md) |
| One line for anything | `input.line` | `QuickLine`, `QuickLineFood` | [input, 2](core-input.md) |
| Lab reports | `input.lab` | `LabReport` | [input, 3](core-input.md) |
| Imports: Fitbit, another fork's backup | see the handoff | `FitbitCSVExport`, `ForkBackupFile` | [imports](imports.md) |

The texts stand beside each handoff in a file ending in `-strings.md`. They are not in the catalogue yet, and the files with them
carry `// i18n: data`, so no gate reports them: enter a list before its page ships.

**Tested on the joined state,** on Linux, without a failure: StrandTraining 1,213 tests, WhoopStore 1,245, StrandAnalytics 4,109, StrandCore 2,341, NoopCoreJNI 1,147,
StrandImport, and `Tools/RouteRegions` 3. Not run: a build with Xcode or Gradle, the StrandTests, anything on a phone or with a real strap.

**Red until the catalogue is filled:** 70 texts of the input package (help, import, lab reports) are plain source literals that are
not in the catalogue yet. `Tools/i18n_audit.py --ci origin/work` and four Tools tests (`test_help_wording` three times,
`test_i18n_audit_gate` once) fail for that reason alone.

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

## Open after bringing the branches together

- **One line** answers `cannotLog` with the id `medication` for "took my ibuprofen". The medication list exists now, but a line still
  cannot tick a dose. Say "open your list" there, not "cannot be logged".
- **Another fork's backup** still only counts sober entries and medications. The tables exist here now.
- The coach's check of its own answers (`cloud/core-coach-check`) is not in this branch.
