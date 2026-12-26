# Running and training in the core: eight features

Written 2026-12-26 for whoever builds the pages on the iPhone and on Android. Logic, storage and the Android bridge are in the
shared core, with tests. No page and no setting was added. The texts are in [`core-running-strings.md`](core-running-strings.md),
the numbers and their sources in [`science.md`](../training-studio/science.md), topics 49 to 55.

Analysis migration required: no, for all eight. No migration number was used. The only new stored thing beside the Studio's own
plans is the test week for strength, in the race records (kind `strengthTest`), which are in the backup already.

**Nothing here was tried on a real run, a real track or in a gym.** Following a route and counting laps were set on made up
tracks. See "What needs a real run" at the end.

## How to call it

Swift functions on the iPhone, `CoreCall` operations on Android. All operations begin with `studio.`, so `studio.load` comes first as
for every Studio page. `distanceUnit` (`km` or `mi`) goes along wherever a text names a distance or a pace. A refusal answers `{"error": "<name>"}`. The words come finished from the operation; on the iPhone take
them from the `...Text` enums in `StrandCore/Running`.

The files with words carry `// i18n: data`, so the translation gate does not notice missing German. Enter the list before a page ships.

## 1. Running with walking breaks

Swift: `StudioRunWalk`, `WalkBreaks` (StrandTraining), `StudioPlanSync.recordRunWalk` and its neighbours, `RunWalkText` (StrandCore).

| Operation | Arguments | Answer |
|---|---|---|
| `studio.runWalk.offer` | `runPlan`? | title, question with `answers`, `safety`, `blocked`, `clearance`, `suggested` days, `olderStep`, `declined` |
| `studio.runWalk.start` | `now`, `days` (2 to 4), `weekStartsOn`, `runPlan`? | the state; `endOlderPlan`: clear `training.runPlan` |
| `studio.runWalk.state` | | `standing`, `step`, `managed`, `today`, `week` |
| `studio.runWalk.finish` | `week`, `sessionId`, `seconds`, `finished`, `answer`? | `outcome` managed, again or painful, and the state |
| `studio.runWalk.change` | `change` again, easier, harder | the state |
| `studio.runWalk.breaks` | `choice`? | walking breaks in the easy and long runs of another plan |

`state` names in `now` the step that is run today and in `easier` whether this is a lighter week. A lighter week runs an earlier step and leaves
the count alone.

It is an ordinary Studio plan. The guided player, the voice and the vibration play its steps as they are.

**What the page builder must do**

- Add two lines in `StudioStepText` for the cues `run.easy` and `walk.break` (`RunWalkText.cue`). Until then the voice says "Work" and
  "Recover".
- Call `finish` from the page after a session: it records what was really run. A run that is only ticked off as done counts as managed, by the
  wearer's word.

**Decisions the owner may want to change.** Two managed runs a step, 80 % of a run counts as done, a lighter week every third, 5 km
planned as 40 minutes, a break of more than 7 days repeats the step, more than 14 goes two back. A repeated week is worded as part of the plan. With three runs a week the way
to 5 km takes 15 weeks when every run is managed: every third week is lighter and brings no new step.

## 2. What you could run

Swift: `RunBasis`, `RunOutlook` (StrandTraining), `RunningBook.outlook`, `RunningText.Outlook` (StrandCore).

`studio.running.outlook`: `state` is `rows`, `nothing` or `stopped`; `basis` is the one sentence on what it rests on, `basisSession` the run;
each row has `name`, `lowS`, `valueS`, `highS` and `text`, or only a `text` that says how far a run it takes, and `goalId` when the followed
plan races that distance.

**One resolver.** `RunBasis.pick` now also answers for the race page, the plan's race time and the run of a triathlon: a result the wearer
named, then speed from training or a stated pace, then the best stretch of recent runs. **This changes the race page in one case:** where it said "no
speed yet", it now gives a time with a wide range when there are recent runs. Where it had a time, the time is the same. An estimated VO₂max is never used.

**Decisions.** A distance gets a time up to 2.2 times the longest recent run (a marathon from 19.2 km). A run without a hard pulse is
taken as 6 % slower than a race.

## 3. Follow a route

Swift: `RouteToFollow`, `RouteFollower` (StrandTraining), `RunningBook.route(session:)`, `route(course:)`, `RunningText.Follow`.

| Operation | Arguments | Answer |
|---|---|---|
| `studio.running.follow.open` | `line`, or `courseId`, or a session (`deviceId`, `startTs`, `sport`); `reversed`? | `token`, `line`, `meters`, `isLoop`, `safety` |
| `studio.running.follow.fix` | `token`, `fixes: [{lat, lon, ts, accuracyM?}]` | `reading`, `text`, `events` with `key` and `say` |
| `studio.running.follow.tick` | `token`, `now` | the same, for when no position comes |
| `studio.running.follow.close` | `token` | |

States: `toStart`, `on`, `off` (with `offM` and `backTo` for an arrow), `wrongWay`, `finished`, `noSignal`. An event comes once and is what the
voice says. The state lives in the process: after a restart of the app open again, the follower finds its place from wherever the runner is.

**Decisions.** Off the route from 35 m for 12 seconds. A parallel street 30 m away therefore counts as the route. Turning round on a way that comes back
over itself counts as going on, not as the wrong direction. A route is given no turns.

## 4. A beat for the steps

Swift: `StepBeat` (StrandTraining), `RunningBook.cadence`, `RunningText.Beat`.

`studio.running.cadence` {`counted`?, `oneFoot`?, `aim`? `quicker` or `hold`}: `state` `ready` with `usual` and `target`, or `count` when fewer than three
runs of six weeks have steps; then the wearer counts for 30 seconds. `studio.running.beat` {`target`, `running`, `paused`, `secondsInStep`, `cadence`?, `voice`?,
`everySecondStep`?}: `interval` in seconds, or `quiet` with the reason. Ask it every second. `running` is `StepBeat.runs(step)` of the guided step, so it starts
and stops with the session.

**Decisions.** 3 % above the usual and never above 180. One minute of beats, three of quiet. The text says that preventing injuries is not shown.

## 5. A session without a plan

Swift: `StudioDaySession` (StrandTraining), `StudioController.daySession` (`Strand/Data`), `DaySessionText`, `StudioPlanSync.keepDaySession` (StrandCore).

| Operation | Arguments | Answer |
|---|---|---|
| `studio.day.today` | `minutes`?, `place`? | `state`: `session`, `rest`, `planned`, `paused` (with `seeDoctor`), `done`, `waiting`, `stop`; `text`; `session` and `others` |
| `studio.day.start` | `session` as it came | `start`: `routine` with `routineId` for the strength logger, or `guided` for the guided player |

Each choice has `what`, `howLong`, `howHard` and `why`, one sentence each, and `card` as other Studio pages draw it.

**It cannot disagree with the morning advice,** because it does not judge the day: it takes the guidance snapshot the Training tab shows and turns
it into a session. Rest stays rest, a lane the advice holds back is never offered as training, and the minutes never exceed the advice's own offer. A test goes through 11,520 combinations. Never on top of a plan: an
active Studio plan, a programme with days, or the older running and walking plan answer `planned`.

**What the page builder must do.** Play an endurance session with the guided player **without a plan id**, and save it as a workout like any other. It is
not written as a planned day; that would make the morning advice answer from its own suggestion.

**Decisions.** Hard only on a day the advice says so, three days after the last hard one and with six sessions of that sport in four weeks. At most a tenth longer than the longest of the last four weeks. Strength goes first when it waited longer.

## 6. Are you getting fitter

Swift: `RunFitness` (StrandTraining), `RunningBook.fitness`, `RunningText.Fitness`.

`studio.running.fitness` {`weather`?, `usedToHeat`?}: `state` is `up`, `steady`, `down`, `unclear`, `early`, `nothing` or `medication`; `points` with `month`, `runs`, `pace`, `slow`, `fast`
in seconds per km; `caveat` always; `thin`, `weatherText`. `askWeather` and `needs` as for the heat form ([`core-gaps.md`](core-gaps.md), 6): `needs` lists the hours of weather that are missing and stays empty before a yes
(`heat.read`) and only with the wearer's consent. Without them it still answers, but it asks for a larger change before it says up or down.
In the state `nothing` the field `missing` names the reason (`noPulseRange`, `noRuns`, `notRecorded`, `noHeights`, `hilly`, `hot`, `notSteady`) and `text` says it, with what would
help. "Never recorded" uses the same words as every other page (`ValueStateText`).

**Only runs recorded in this app count,** with pulse, kilometres and height. Imported runs do not carry the pulse of each kilometre here.
The Lab's "pulse at the same pace" looks at eight weeks and stays as it is; the page may link to it.

**Decisions.** Three runs a month for a point, three months for a direction, 2.5 % as the smallest change named (5 % when the weather is missing for a third of the runs). With a pulse
medicine there is no verdict at all: the operation checks the safety answers itself, the iPhone page must ask `pulseMedication` before it calls
`RunningBook.fitness` and show `RunningText.Fitness.medication`.

## 7. A test week for strength

Swift: `StrengthTestWeek`, `Loadable` (StrandTraining), `StrengthTestBook`, `StrengthTestText` (StrandCore), `StudioController+StrengthTest`.

| Operation | Arguments | Answer |
|---|---|---|
| `studio.strengthTest.offer` | | words, `safety`, `beginner`, `blocked`, `suggested` days, `freeDays` (no programme has strength on them), `declined` |
| `studio.strengthTest.start` | `days` (2 to 4), `place`? | the state; `running` as error while a test runs: offer `studio.strengthTest.end` first |
| `studio.strengthTest.state` | | `standing` none, today, next, `waits`, finished; `days` with `lifts` |
| `studio.strengthTest.set` | `exerciseId`, `weightKg`, `reps`, `left` | the state with the next set |
| `studio.strengthTest.hurts`, `.undo` | `exerciseId` | the state |
| `studio.strengthTest.confirm` | `weights: {exerciseId: kg}` | the state; the weights go into the followed plan's coming weeks |
| `studio.strengthTest.end` | | |

`waits` comes with `wait` (`limits`, `paused` or `rest`) and a `text`, and `set` is refused as `waits`: the open day stays open. `start` answers
`planned` for a day that a programme on fixed weekdays has strength on. The strength session of the followed Studio plan gives way on a day of the
test, and comes back when the test is put away before that day was trained.

A lift has `step` `set`, `done` or `pain`, the weight with `platesPerSideKg` and, when done, a `suggestion`. Every operation takes the weight settings
`CoreStrengthRound.mirrorSettings` takes (unit, steps, plates, places), so weights are ones that can be loaded, in kg or lb. The sets of a day become one ordinary workout.

**Decisions.** Sets of eight, five at most, four lifts a day. An exercise ends as soon as two or three are left. "It hurts" ends it without a weight. Not offered with an open warning sign, in
pregnancy or after a birth. The exercises are those of the followed plan, else of a full week the engine makes; bodyweight ones are left out.

## 8. Track mode

Swift: `TrackLane`, `TrackLaps` (StrandTraining), `RunningText.Track`.

`studio.running.track.open` {`lane`, `lapM`?, `start`?}, `.fix` {`token`, `fixes`}, `.tap` {`ts`}, `.finish` {`ts`}, `.undo`, `.close`. The answer has `laps` with `seconds`, `pace` and `how` (`loop`, `tap`,
`halved`), `pace` and `pace3` for the last and the last three laps (`paceText`, `pace3Text` written out), `meters`, and `state` `waiting`, `counting` or `tapOnly`. A tap close to a counted lap
corrects its time and adds none. Call `finish` when the runner stops, so a lap ending on the line counts.

**Decisions.** Laps are only counted in the direction the run began. Changing the lane during a run needs a new `open`.

## Checked and not checked

- **Passed:** `swift test` in `StrandTraining` (1130 tests), `WhoopStore` (1232), `StrandAnalytics` (4083), `StrandCore` (2216) and
  `NoopCoreJNI` (1102), run in shards on Linux; the translation gate, the doc comment lint and the `Tools/` Python tests (887).
- **Made up tracks:** following a route with 5 m of jitter, 10 m of slow drift and jumps, over 40 seeds; laps on lanes 1, 4 and 8.
  The speed at the same pulse was tried on made up runners who get faster, slower and stay the same, with hills and heat.
- **Not checked:** the iPhone app (the two new files in `Strand/Data` were compiled only as part of `NoopCoreJNI`), Android (no Kotlin was
  changed, Gradle was not run), `Tools/local-tests.sh` (needs a Mac), a real strap, a real run.
- **Sources:** two published pages and abstracts were read for topic 49; topics 54 and 55 were checked in the review.

## What the review changed

From `review-running.md`. Everything it named was right and is changed, but for the notes below.

- **2 A lighter week skipped a step.** Each session remembers its own step, so a lighter week counts for nothing and skips nothing. The plan got
  longer by this: 15 weeks with three runs a week. The older running plan (`LadderPlan`) still counts the lighter weeks of its walking and first
  running tiers as before.
- **3 The next weight** is never above what the last set supports. When the next weight that can be loaded is too far away, the exercise ends
  there and the suggestion says that it was still easy. One exception: for the legs and the back 2.5 kg more is always allowed, because a
  machine that begins at 2.5 kg would otherwise end with its first set.
- **4 The ambitious running plan** comes back from an illness at the volume before the break, eased.
- **5 The test week** waits during a pause, an illness, a hold on weights and a morning that says rest, and takes the place of the plan's strength day.
- **Distances in miles** in every text of this package (`distanceUnit`).
- **Sessions without a pulse** (14): nobody knows whether they were hard, so no hard session is offered for three days.
- **Usual steps a minute** (13) come from running only, without the walking breaks.
- `Strand/Screens/TrainingLoadLanes.swift:93` still calls the older form of `PlanPauseBook`. It compiles and should move to the one that throws.

## What needs a real run

1. Following a route: false alarms between houses and under trees, how soon "off the route" comes, a crossing, an out and back way.
2. Track mode on a real track in lanes 1 and 4: are all laps counted, do the times match a stopwatch.
3. The guided player with run and walk steps: voice, vibration, a locked phone.
4. The beat: whether it is in time with the sound of the phone and with headphones, and whether one minute in four is right.
5. A test week in a gym, with a beginner.
6. The speed at the same pulse with somebody's own months of recordings.
