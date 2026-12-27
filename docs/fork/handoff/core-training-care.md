# Training care: shared logic of the core

Written from 2026-12-26 for whoever builds the pages on the iPhone and on Android. Everything here is in the shared core with
tests; no screen and no setting was added. The texts are in
[`core-training-care-strings.md`](core-training-care-strings.md), in English and German. The files with texts carry the marker
`// i18n: data`, so the translation gate does not see them: enter the list into the catalogue before a page ships.

| Part | Analysis migration required | Storage |
|---|---|---|
| 1. Bring back a shortened workout | no | `raceRecord`, kind `workoutSpan`, no migration |
| 2. A forgotten stop | no | `raceRecord`, kind `stopAnswer`, no migration |
| 3. Move a plan day for this week | no | in the plan (`StudioPlan.overrides`) or in `plannedDay`, no migration |
| 4. Pause the plan | no | `raceRecord`, kind `planPause`, and in the plan (`StudioPlan.pauses`), no migration |
| 5. Missing values | no | none, read on demand |
| 6. Gaps in curves | no | none, read on demand |
| 7. Goal orders Today | no | settings `onboarding.priorities` (as before) and `onboarding.todayLaid` |
| 8. Connection help | no | setting `strap.help.done` |
| Own routes for today | no | none, read on demand |
| Loops from a region | no | region files in a private folder, outside database and backup |

## 1. Bring back a shortened workout

Swift: `SessionSpan`, `SpanText` (StrandCore, folder `Span`), `WorkoutCopy` and `writeWorkoutSpan` (WhoopStore). Android: `span.read`,
`span.preview`, `span.set`, `span.restore` (`CoreSpan`).

### How to call it

All four take the row the page shows: `startTs`, `sport`, `source`, and `dismissedWorkouts` as the other training operations do.
Preview and set also take `from` and `to` (unix seconds) and the wearer's profile (`energyProfile`, `sex` on Android).

| Operation | Swift | Answer |
|---|---|---|
| `span.read` | `SessionSpan.state` | `state` (`startTs`, `endTs`, `originalStartTs`, `originalEndTs`, `isShortened`, `refusal`), `refusalText` |
| `span.preview` | `SessionSpan.preview` | `values` for that span, `unknownTexts`, `typedTexts`. Writes nothing |
| `span.set` | `SessionSpan.set` | the change, see below |
| `span.edit` | `SessionSpan.edit` | for the edit form (`edited`, `old`: whole rows): `edited` false when the times stand; else `edit` with the `change` already written, `save` (the row still to store, absent when the times were all), `over` (the row in force) and `overIsImport` |
| `span.restore` | `SessionSpan.restore` | the change |

Errors: `args`, `read`, `write`, and `refused` with `refusal` and `refusalText`. After an error nothing was changed: every change is one
transaction.

**After `set` and `restore`** the phone does three things:

1. It shows the row `startTs`, `sport`, `source` of the answer. The start may have moved, and an imported workout becomes the wearer's
   own row (`manual`) while it is shortened.
2. If it keeps files filed under the start of a workout (route points, photos), it files them from `filesFromStartTs` to `startTs`. It never
   cuts them. When it hands the points to `RouteDigests.put` again, the core takes only the part in force.
3. It runs the analysis with `analyse` as edited workouts, as after any edit.

### What the page shows

- Show the way back whenever `isShortened` is true, for as long as the workout exists. There is no time limit.
- The slider goes from `originalStartTs` to `originalEndTs`. A cut can be changed or widened: the core always starts from the original.
- Before saving, show `preview`: what is not known for the shorter workout and what stays because the wearer typed it.
- With `refusal` `elsewhere` (a log or export of another app, a workout the strap found by itself) offer no cut. When the workout is shortened
  already and such a copy joined it later, a new cut is refused as well: offer to bring the workout back, that always works.
- A copy that arrives later is compared with the workout as it was recorded, so it joins the shortened one however much was cut from the start.
- The existing edit sheet may go on changing sport and note; both stay after a restore. **Changes of start or end inside the original go
  through `span.set`**, otherwise the original is lost with the old row.

### What follows the shorter span

| Value | From | When it cannot be worked out |
|---|---|---|
| Heart rate, load, calories | the readings of the strap, else of the recording, else the minutes a health store keeps, through `ManualWorkoutRescore` as any workout entered by hand | empty when less than half of the minutes has heart rate |
| Zones | not stored; the pages work them out from the curve | |
| Distance | its share of the way: timed route, else speed, else pool lengths | empty; stays when the wearer typed it |
| Climb | unchanged when under 100 m of way was cut, else its share of the measured height | empty |
| Best times, stretches, records | the shorter route in `routeDigest`, the shorter distance | |
| Laps, curves, splits | cut with it. When the start moves there are no kilometre splits, since none of them was run like that | |
| Steps | | empty |
| Map | the cut line | the whole line when it was saved without times (`route` in `unknown`) |

### Decisions

- The strap's readings are never touched. The rows of the workout as they were are kept in one document and written back unchanged.
- A session made of several copies becomes one row while it is short. Imported copies are kept away through `removedImport`, as when
  a wearer deletes one, or the next sync would bring the long one back; a restore lets them in again.
- A strength workout logged in the app changes only its times. All sets stay, also one that would lie after the end.
- The page writes the times itself (`originalStartTs`, `originalEndTs`) beside `shortenedText`.
- Rating, name and merge decisions hang on the session's id, so its shorter row is linked to the same id.
- The document goes when its workout is deleted (`pruneWorkoutSpans`, run by `routes.refresh`). It is part of a backup.
- Assumptions: half of the minutes as the least heart rate, 100 m as "standing still".
- Not decided here: whether a shorter workout is sent again to a health store the phone exports to. The phones own that export.

## 2. A forgotten stop

Swift: `ForgottenStop.check` (StrandAnalytics), `StopCheck`, `StopText` (StrandCore, folder `Span`). Android: `span.stop`, `span.keepEnd`.

`span.stop` takes the shown row as the operations above, and `lastActionTs` when the phone knows when the last set was ticked off or the last lap
pressed (the store keeps no time for a set, so hand it over right after the workout). The answer has `suggestion` or nothing:

| Field | Meaning |
|---|---|
| `endTs` | the suggested end |
| `earliestTs`, `latestTs` | the last moment that was surely training, the first that was surely rest. The real end lies between |
| `restMinutes` | how long the rest at the end is |
| `motionKnown` | something besides the pulse says that nobody moved. Without it show `unsureText` |

Nothing is cut here. "Shorten" calls `span.set` with this end or the one the wearer chose; "The end is right" calls `span.keepEnd`, and the question
does not come back for this end. There is also no question for a workout that is already shortened or cannot be changed here.

**When to ask:** once after the workout is stored and its strap data is there, and on the page of the workout. Never as a warning.

### How it decides

- Only the end counts: rest means that the pulse has come down to within 40 percent of the way from resting to working pulse and stays there until the
  end. Up to three minutes of moving about are allowed. A break with training after it is never the end, however long it is.
- At least 10 minutes of rest, 15 after strength training. Ten more when nothing but the pulse tells it.
- Motion counts as known when 6 of 10 minutes of the rest have at least ten readings each. **A WHOOP 4.0 often stores fewer**, so there the rest has to
  be longer and the page says that the pulse alone tells it. The rule looks at the readings and not at the model, so a WHOOP 5 or MG with gaps
  is treated the same way.
- Position, speed, cadence and power beat the pulse: an easy way home after a coffee stop has a low pulse and is not rest. When they measured to the
  end, the workout ends where they stopped.
- A cool-down belongs to the workout: without such a source the end is halfway between the last hard minute and the first of rest.
- No question without a resting heart rate from the last two weeks, without a pulse at the end (the strap was taken off), or when the pulse never
  rose 25 beats above rest.

All limits are assumptions, tried on made-up sessions: runs with 15 minutes to 3 hours on the sofa, strength with breaks of 4 to 8 minutes, intervals
with standing breaks, a ride with a 40 minute stop. **Not checked on recordings of a real strap.** Somebody who walks about at home after training gets
no suggestion.

## 3. Move a plan day for this week

Swift: `PlanMove` (StrandTraining, folder `Studio`), `PlanMoveText` (StrandCore, folder `PlanCare`). Android: `CorePlanMove`.

| Plan | Preview | Save |
|---|---|---|
| Training Studio | `studio.plan.moveDayPreview`: `plan`, `from`, `to` (days) | `studio.plan.moveDay`: the same and `way`. Answers as `studio.plan.move` does |
| Run and walk plan | `plan.day.movePreview`: `from`, `to`, `weekStart` | `plan.day.move`: the same and `way`. Answers `ok` |

Optional: `sessionId` for one session instead of the whole day, `doneIds` for what is already done, `raceDays` for races that are only in the race
page and not in the plan (Studio only). When the chosen way no longer exists at saving, the preview comes back instead and nothing is written. On the
iPhone: `PlanMove.options`, `PlanMove.apply`, then store as after any other edit.

**What the page shows.** `options` is the list of ways, the one with the fewest consequences first:

| Way | Meaning |
|---|---|
| `move` | the day is free |
| `swap` | the two days change places. Missing when the old day is over: the other session would be lost |
| `push` | what is there goes a day later, and so on until a free day. Missing when a fixed session or the end of the week is in the way |
| `join` | both on one day |

Each has `steps` (`id`, `from`, `to`: every session that changes its day) and `warnings` (`kind`, `days`, `text`), or `nothingText` when nothing
follows. A warning only names what was not so before. With `refusal` there are no ways and `refusalText` says why.

**What is checked:** two hard days in a row, also across the edge of the week; two hard sessions on one day; heavy leg training the day before the key
run or ride; a long session within 3 days before or 2 days after a race; a session on race day; more sessions or minutes than the wearer gave the day; a
day they set as free.

### Decisions

- **It is the wearer's plan.** What follows is told and never forbidden. Only a race, a fixed appointment and a finished session stay where they are.
- **Only this week.** The weeks after it are not rewritten, not even when a hard Sunday now meets a hard Monday: the page says so instead.
- **The plan check respects the choice.** Every plan passes `PlanValidator` before it is stored, and it used to move such sessions on by itself. A session
  moved here carries the reason `dayChosen`: the check still reports it and no longer moves it, makes it easier or cuts it for its day. The coach
  cannot set that reason. The older `studio.plan.move` (dragging on the board) works as before; use the new operation where the page can show
  what follows.
- A run straight after a ride goes along with its ride. Moved alone it becomes a run of its own.
- Not across weeks: one week would lose a session and the other get one too many.
- A long session is the plan's own long one, or 90 minutes of running, 150 of cycling, 180 of walking. These limits and the days around a race are
  assumptions.

## 4. Pause the plan

Swift: `PlanPauseBook`, `PlanPauseText` (StrandCore, folder `PlanCare`), `PlanPause` (StrandTraining, folder `Studio`). Android: `CorePlanPause`.

| Operation | Swift | Takes |
|---|---|---|
| `plan.pause.read` | `read` | nothing. `state` is missing when there is no pause to show |
| `plan.pause.preview` | `preview` | `reason` (`ill`, `injured`, `travelling`, `other`), `from` (today when missing), `back` (the first day back, missing: open end), `parts` (areas, only with `injured`), `seeDoctor`. Writes nothing |
| `plan.pause.set` | `set` | the same, and `id` to change a pause. Also extends one |
| `plan.pause.end` | `end` | `id`, `back` (today when missing), `cleared` |
| `plan.pause.undo` | `undo` | `id`. As if it had never been |

All answers hold the texts of the page. `state` has `phase` (`planned`, `paused`, `wayBack`, `over`), `plan` (what the plan does, see below), `next` (the first session
after the return), `daysAway`, `ease`, `easyUntil`, `rebuild`, `unknownExercises`. Errors: `args`, `write`; `refusal` with `refusalText`.

**After `set` and `end` the phone does three things:**

1. It sets the status of the wearer to the `status` of the answer (`sick`, `injured`, `onBreak`), and back to active on the return, so that both say the same.
2. When `bodyCare` is there, it stores it under `training.bodyCare`, and hands that setting in with every call. The strength planner spares the areas from there,
   and the app asks after two weeks whether it still hurts.
3. It loads the plan again and plans its reminders anew. On Android the open Studio pages are read again by the core.

### What the plan does

| `plan` | Meaning |
|---|---|
| `waits` | The week that was interrupted stays without the days of the pause. The first week that had not begun moves to the return, and all later ones with it. When more than half of its sessions would already be over there, it begins the week after |
| `goesOn` | the pause is too short to move a week |
| `raceStays` | A dated goal is ahead: the weeks go on by the calendar, only the days of the pause are empty |
| `around` | Injured with an area named: what does not load it stays. If nothing would be left, the plan waits instead |
| `none` | no Training Studio plan |

The days of a pause are missed nowhere: not in the week behind, not in the offer to make up a session, not in what the plans learn from kept days, not in the weekdays
of a strength plan. The run and walk plan stand still as well, except around an area running does not load. The training load reads the days as a break, as it does for the
status, and now still knows them after the status has gone back to active.

### The way back

| Days off | Travelling, other | Ill | Injured |
|---|---|---|---|
| under 7 | as before | as many easy days as it lasted, at least 3 | 7 easy days |
| 7 to 13 | 7 easy days | 7 at about half, 7 at three quarters | 7 at about half, 7 at three quarters |
| 14 to 27 | 7 at about half, 7 at three quarters | 14 at about half, 7 at three quarters | 14 at about half, 7 at three quarters |
| 28 and more | 14 at about half, 7 at three quarters, and look at the plan again | the same | the same |

Easy means the plan's own lighter variant (`PlanAdaptation.lighter`): no hard work, fewer sets with more in reserve. A race is never changed.

**These numbers are assumptions.** The pages of the medical guidance could not be opened where this was built. Search results agreed on the direction only (no
training with fever, return in steps, no number of days that fits everybody). The easier week after seven days away is the app's own earlier decision (Q73). Somebody should
check the table against the sources before a page ships. The same goes for which sport loads which area (`PlanPause.loading`).

### Decisions

- **Never medical advice.** With fever or chest complaints the answer holds one sentence, see a doctor first, and no day, no way back and no other text. It ends only with
  `cleared`. The page asks for it with the reason `ill`.
- **Nothing in the plan is rewritten.** The wait and the easy days are laid over the plan when a week is read (`StudioPlan.weekStart`, `weekIndex(of:)`, `week`,
  `datedWeek`), so the end can be moved or the pause taken back at any time. `weekIndex(of:)` is empty while the plan waits; use `weekIndexOrNext(of:)` for the week it goes
  on with.
- A pause may begin up to 60 days back ("ill since Monday"). Two pauses cannot overlap.
- Sessions the coach put on single days stay as they are; they no longer count as missed.
- An exercise the app does not know the muscles of stays in the plan and is listed in `unknownExercises`.
- Small changes outside the packages, because the rules live there: `TrainingLoadLanes.swift`, `StudioController.swift`, `StudioController+FirstSteps.swift`, `DietTrainingPlan.swift`,
  `TrainingGuidanceReader.swift`, `TrainingWeekReader.swift`. No view was changed.

## 5. One language for missing values

Swift: `ValueState` (StrandAnalytics), `MetricStates` and `ValueStateText` (StrandCore, folder `Values`). Android: `values.states`.

`MetricStates.facts` reads the store once, `resolve(metric, facts)` answers for each metric. `ValueStateText.sentence` is the one line to show, `next` the step, if there is one.
Android gets both as `text` and `nextText` per metric.

`values.states` takes `metrics` (missing: all), `hrvEpoch`, `recoveryEpoch`, `personalBaseline`, `alarmWakeMinute` and `sleepNeedMinutes` as `today.snapshot`, `stress` and
`sleep.window` take them, `effort` (today's live effort) and, from the training load page, `hasLoad`, `loadLearningDay` and `everTrained`. Ask for `stress` only on a page
that shows it; it reads the day.

| State | When | Metrics |
|---|---|---|
| `measured` | nothing to say | all |
| `estimated` (`from`) | a value stands beside it: `watch`, `partial` (night with too little motion data), `shortBaseline` (Charge under 14 nights), `pulseOnly`, `beats` (breathing on every strap), `unconfirmed` (the strap's own blood oxygen), `neighbours` (curves) | by metric |
| `learning` (`daysLeft`) | Charge under 4 nights, skin temperature under 4 nights, training load under 28 days | these three |
| `wornTooLittle` (`secondsLeft`) | see below | effort, stress; nights without a number |
| `moved` | hours left out because of walking | stress only |
| `notWorn` | the strap itself said that it was off for most of the night | nightly ones |
| `notLoaded` | most of the night has not arrived | nightly ones |
| `afterNight` | the usual wake time and two hours after it have not passed | nightly ones |
| `neverRecorded` | nothing of it in the whole history | all |
| `notSupported` | the strap has no such reading, so waiting does not help (blood oxygen on a 4.0) | blood oxygen |
| `unclear` | there is no value and no evidence why | all |

**Where a time left is honest.** Only two rules ask for a plain amount of time: today's effort (600 readings at one a second, or 20 readings over ten minutes) and one hour of stress (300
readings within the hour). There the number is the rule's own, and a test checks that a day with exactly that much more is scored. Everything else needs a night, a
baseline or weeks, and says so without a number. So "about 2 more hours" does not occur today; the sentence is there should a rule need it.

Decisions:

- **Movement is only named for stress.** Nothing stored says that a night's value failed because of movement, so the app does not say it. To change that, the nightly
  analysis would have to store the reason.
- An empty day alone never means "not worn". It takes the strap's own word, because the data may still be on the strap.
- `TodaySnapshot.Charge`, `LaneReading.learningDay`, `StrapNight` and `MissingNightRule` decide as before; the new type only gives their answers one name. No threshold was
  copied.
- To replace on the pages: the home page says "Calibrating" for stress when the hours simply hold no heart rate (`LiquidTodayView.swift`, two places). Use the state.

## 6. Gaps in curves

Swift: `CurveGaps` (StrandAnalytics), `CurveReasons` (StrandCore). Android: `values.curve` with `signal`, `from`, `to` (for today: now), `ts` and `values` of equal length, for stress also
`masked` (starts of the hours left out for movement).

The answer is a list of stretches: `measured` with its points, `estimated` with the two ends of a line (`line`) to draw dashed or pale, `empty` with the reason (`why`, words in `texts`).
`joins` is false for blood oxygen: draw dots. **An estimated stretch holds no points**, and `CurveGaps.measured` hands a calculation only what was measured.

**What a gap is.** More than 2.5 times the curve's own usual spacing, and at least 30 seconds. A strap writes a record a second, a watch reads about every five minutes; both keep their own
rhythm that way, and one missed reading is no gap.

**How long is bridged.** A signal forgets where it was after its correlation time tau. The line between two readings is worst in the middle, by `s * sqrt(tanh(gap / 2 tau))`, where s is how far
the signal wanders at all. It is drawn while that error stays under half of s, which gives a longest gap of about half of tau.

| Signal | tau | Bridged up to | Where tau comes from |
|---|---|---|---|
| heart rate | 6 min | 3 min | the value `SparseHeartRateFill` already uses |
| HRV | 10 min | 5 min | assumption: its longest window |
| stress | 120 min | 61 min | assumption: hours read every half hour, so one missing point |
| skin temperature | 40 min | 20 min | assumption |
| breathing | 10 min | 5 min | assumption: how long a sleep stage holds |
| blood oxygen | none | never, dots | read for half a minute about every 19 minutes |
| movement | none | never | counted, not read |

A stretch with a known reason (off the wrist, still on the strap, moving) is never bridged, however short.

**Not checked on real recordings.** The repository holds none, so the sampling comes from the protocol notes and most of tau from reasoning. The formula itself is checked on signals with a known
speed. `CurveGaps.heldOut(points, gap:)` takes stretches out of a real recording and measures the error of the line; the result should stay under 0.5 at the limits above. Somebody with
recordings should run it before the numbers are called measured.

To replace on the pages: the day chart breaks at 30 minutes, the sleep chart at 5 minutes. Both should use the stretches.

## 7. Goal orders Today

This existed: setup asks "What matters to you?" and proposes tiles (`OnboardingPackage`). Two things were missing.

- **Gain weight** is a new choice (`weightGain`): weight, food, training load, energy, latest workout. In the training plan it stands for building muscle. "Health in view" is
  `healthyAging`, "just look around" is `justMeasure`. The choice appears on both phones by itself; the grid then has eight.
- **An arranged order is never touched.** So far, running setup again replaced Today, whatever stood on it. `TodayStart.tiles(picked:dropped:layout:)` answers nil when somebody arranged it.

For the pages (not changed here):

- iPhone, `OnboardingWizard.applyTiles`: call `TodayStart.tiles` with the stored layout as `TodayStart.token(kind:key:resized:)` spells it, nil when nothing is stored, and
  replace the tiles only when it answers.
- Android, leaving `OnboardingPage.Tiles`: call `onboarding.today` with `picked`, `dropped` and `layout` (measures by their catalogue key, `measure:rhr`), and save only when `arrange`
  is true. It also keeps the picks, as `onboarding.tiles` with `save` does.
- Hide the tiles page when `TodayStart.mayArrange` is false, otherwise it proposes something that will not happen.

Also fixed: "Age healthily" proposed the fitness age, a measure that no longer has a tile, so it was offered and never placed. It now places the AgeLess card. That card shows only
while AgeLess is switched on.

## 8. Connection help

Swift: `StrapHelp.plan(input, ticked:)`, `StrapHelpProgress`, `StrapHelpText` (StrandCore). Android: `strap.help` and, to tick a step, `strap.helpTick` with `step` and `done`.
Both take the arguments of `strap.health` and three more; the answer to a tick is the page after it. Null means that nothing is wrong.

| New argument | What to pass |
|---|---|
| `pairing` | what the connection code saw: `refused` (no valid pairing), `lost` (the strap removed the pairing, or the link dropped right after pairing again and again), `unanswered` (no reply to the handshake). Leave it out when unknown |
| `pairs` | true for a 5.0 or MG. A 4.0 is not paired with the phone, so nothing can be forgotten there |
| `backgroundLimited` | Android: `BackgroundHealth.isAggressiveVendor() && !isBatteryExempt(context)` |

**The reason** comes from `StrapHealth.finding` and the link facts, so this page and the Strap Health page never disagree. Only one thing is judged sooner: a strap that is not connected gets help at
once, not after the six hours a warning waits.

| Reason | Steps, in order |
|---|---|
| `bluetoothOff`, `bluetoothNotAllowed` | the one switch. Afterwards the page asks again |
| `bluetoothUnsupported` | none, only the sentence |
| `empty` | charge, come close, close other apps, Bluetooth off and on, restart the phone |
| `outOfRange` | come close, close other apps, charge, keep alive, Bluetooth off and on, restart the phone, remove the pairing, pair again |
| `heldElsewhere` | close other apps, remove the pairing, pair again, Bluetooth off and on, restart the phone |
| `pairingLost` | remove the pairing, pair again, close other apps, restart the phone |
| `noAnswer` | connect again, close other apps, charge, pair again, restart the phone |
| `keepsDropping` | come close, charge, close other apps, keep alive, Bluetooth off and on, restart the phone, remove the pairing, pair again |
| `noHistory` | connect again, charge, close other apps, Bluetooth off and on, restart the phone, restart the strap |
| `clockWrong` | charge to 100%, connect again |
| `locked` | the existing help page on locked straps |

A step carries `done`, `seen` and `action`. `seen` means that the app knows for itself whether it is done: show a check mark and no box to tick. Everything else the wearer ticks. Ticks belong to
one reason and last a day. `next` is the first open step. When all are done and the strap still does not work, `nothingHelped` holds the last sentence.

Decisions:

- **No new command.** `action` names buttons the app has. "Restart the strap" is the one under Devices, with its question before it. It appears only for a connected 5.0 or MG, since a 4.0
  does not react to it.
- An old battery level is no proof. "Charge" is ticked by the app only while the strap itself reports its level.
- "Another app or phone is probably using it" stands only where the strap refused. When it just does not answer, the sentence says only that.
- No text names another app or sends anyone to one.
- The three Bluetooth reasons use the words of `StrapRadioText`. On the iPhone, read them there, as `StrapHelpText` answers nil.

Open for the pages: the connection code knows which way pairing failed (`BondLoopPauseCause`, `peerRemovedPairingInformation`, the unanswered handshake) but does not publish it. Which value it must
publish, and the state while pairing is under way, stand in [`core-gaps.md`](core-gaps.md), 5. Without `pairing`
the page still works and starts with "close other apps". The order rests on the notes in the connection code, not on a count of what helped people. Not tried with a real strap.

## Own routes for today

Step 1 of what came out of the route trial ([`core-year-routes.md`](core-year-routes.md)): up to three ways the wearer has already recorded
that fit the session of the day. No map data and no network.

Swift: `RouteSuggestions.read`, `RouteSuggestionText` (StrandCore, folder `Routes`), over `SessionWay` and `OwnRoutes` (StrandTraining, folder
`Measure`). Android: `routes.suggest` (`CoreRouteSuggestions`).

### How to call it

Run `routes.refresh` first, as the page of best times does. Then hand over the session of the plan (`session`, a `StudioSession`), or `kind` and
`family` with `meters` or `minutes` for a plan without steps. `near` (`lat`, `lon`) is optional: with it only ways that begin within 3 km (running) or
6 km (cycling) count, without it the place where most of the last twenty ways began. The position is used for the answer and written nowhere.

| Answer | Meaning |
|---|---|
| `way` | what today asks for: `kind`, `family`, `meters`, `seconds` |
| `suggestions` | the best first, each `suggestion` with `distanceM`, `climbM`, `fromSeconds`, `toSeconds`, `lastDay`, `times`, `isLoop`, `awayM`, `isFlat`, `sessionId`; `polyline`, `whyText`, `usesText`, `climbUnknownText` |
| `missing`, `missingText` | why there is nothing |
| `nearestM`, `nearestText` | with `noneThisLong`: the length that comes closest |
| `ways` | different ways of this sport on record |

Errors: `args`, `read`.

**Sharing:** the polyline is for the wearer's own screen. A picture or file of it goes through `ways.shareLine` (`WayBook.shared`), which hides the
start, the end and the private places by the one rule for every line ([sharing, 1](core-sharing-and-voice.md)); ask `share.workout.place` with the
`polyline` before. The same holds for a loop from a region.

### All own routes

`routes.own` (`OwnRouteBook.page`) gives every way once, by the same rule: `routes` with the often used first, each `route` with `sessionId`, `family`,
`distanceM`, `climbM`, `lastDay`, `times`, `isLoop`, beside it `polyline`, `usesText`, `climbUnknownText`; `courses`, the files of races in the wearer's
plans, with the `id` that `studio.running.follow.open` takes as `courseId`; `families` with their words. The polylines are simplified for drawing.

### How it chooses

- **Length** from the plan's own steps. Minutes become metres through the wearer's pace: the middle of their last twenty sessions with a route, for
  running never faster than 0.85 of their best 10 km speed (0.80 of the best 5 km), since a list of races says nothing about an easy day. It never
  falls below their slower quarter: whoever only runs easy has an easy run as their best time.
- **The same way** is one way whatever the direction and wherever it begins: nine tenths of each lie on the other, and the lengths differ by at most
  8 percent.
- **Fits** when it is at most 15 percent shorter or longer. Steady sessions, intervals and recovery leave out what climbs more than 15 m a kilometre;
  hills need at least 10 m a kilometre, measured. A climb that was never measured is not held against a way, and the page says so.
- **Order:** closeness in length, climb, and how long ago it was used. A way of the last days and one used all the time go down. Two suggestions
  share at most 70 percent of their ground.
- **Time** is the planned session's own speed on this way, corrected by how the wearer did on it before (from three times on), give or take how much
  their speed differs from day to day, in whole minutes.
- Ground, traffic and lights are not known from a recording. Nothing is said about them.

All shares and limits are assumptions, written beside the constants in `OwnRoutes`.

**Speed:** 1,500 sessions on 40 different ways took 0.9 s in a debug build on the Linux machine, without reading the store. Not measured on a phone.

## Loops from a region

Step 2 of what came out of the route trial: up to three new loops from where the wearer stands, worked out on the phone from a file with the ways
of a region. No network, no library, no server. Texts: "Loops from a region" in
[`core-training-care-strings.md`](core-training-care-strings.md).

| | Swift | Android |
|---|---|---|
| Loops | `LoopRoutes.read`, `LoopText`, `RouteCredits` (StrandCore, `Routes`) | `loops.find`, `loops.choices` |
| Regions on the phone | `RouteRegions`, `RouteRegionText` (StrandCore, `Routes`) | `regions.list`, `regions.installed`, `regions.install`, `regions.remove`, `regions.credits` |
| Search and file format | `LoopFinder`, `LoopWish`, `WayRegion`, `WayRegionFile` (StrandTraining, `Loops`) | through the above |
| Making the files | `Tools/RouteRegions`, on a computer | |

Android goes through `CoreLoops`. **Not decided and not done: where the files lie.** Nothing was published or uploaded, no address is in the code. `RouteRegionHost.list`
is that address, for both phones (`regions.host` on Android). While it is nil the pages say that there is nothing to load yet.

### Finding loops

`loops.find` takes `folder` (where the regions are kept), `here` (`lat`, `lon`) and one of these:

| Asked by | Arguments |
|---|---|
| Today's session | `session` (a `StudioSession`) |
| A plan without steps | `kind` and `family`, with `meters` or `minutes` |
| The wearer | `sport` (`running`, `cycling`), `meters` or `minutes`, `ground` (`any`, `firm`, `soft`), `hills` (`any`, `flat`, `hilly`) |

Minutes become metres through the wearer's own pace, as for their recorded routes. `loops.choices` gives the title, the method and the choices with their words and the possible
lengths (running 3 to 25 km, cycling 10 to 100 km). `longer` and `looser` (both off) are for the second try, see "When the time is up".

| Answer | Meaning |
|---|---|
| `loops` | the best first; for an easy or long day of the plan the gentlest first. Each with `polyline`, `climbText`, `terrainText`, `groundText`, `noteTexts` and `loop`: `meters`, `climbAboutM`, `terrain`, `seconds`, `ground`, `firmShare`, `softShare`, `mainRoadShare`, `twiceShare`, `notes` |
| `missing`, `missingText` | why there is none: `noSession`, `noPace`, `length`, `noRegion`, `broken`, `noWays`, `noLoop`, `regionEnds`, `notFinished`. With `noRegion`, `broken` and `regionEnds` offer the page of regions |
| `isUnfinished`, `unfinishedText` | the time was up. `unfinishedText` is there when loops were found all the same: show it under them |
| `offers` | buttons for a second try, each with `id` and `text`: `longer` and `looser`. Call again with that argument set to true, and keep the one already set |
| `brokenTexts` | one sentence for each region on the phone that cannot be read. Whether it holds this place is not known, so it stands beside the answer. Pass `list` and `language` to have the region named; without them it is the id |
| `climbMethodText` | that the climb is approximate. Once under the loops |
| `creditText`, `creditUrl` | see "Who has to be named" |
| `methodText`, `careText` | how it was found, and to look out for oneself. Show `careText` with every loop |
| `region`, `date`, `oldText` | which file, the day of its map data, and a sentence once that is more than a year ago |

**Always show `climbText` and `terrainText`** as they come ("About 60 m of climb", "Flat"). It is what the loop has, not what was wished. The exact sum is not handed out on purpose:
on flat land it was measured up to 39% too high (see "Numbers"). `climbAboutM` is rounded to 10 metres, from 200 on to 50. `terrain` is `flat` up to 6 m per km, `hilly` from 15 on, and
`rolling` in between, the same limits as for recorded routes. There is no way to ask for a number of metres: the trial showed that the land decides. When the flattest loop is still hilly, or no hilly one exists, `noteTexts` says so.

**When the time is up.** A search has 6 seconds, shared among the regions that hold the start, with a share for each. Nothing found by then is `notFinished`, never `noLoop`: it says nothing about the area. The
page offers what is in `offers`:

| Offer | What it does |
|---|---|
| `longer` | looks for up to 30 seconds. Show that it is working. Only offered when the time was up |
| `looser` | also shows loops up to 25% off in length (else 10), with up to 35% twice (else 15), 40% beside itself (else 20) and 40% main roads (else 25). Each that would not have been shown before has the note `fitsLess`, and `repeats` when that is a reason |

An offer already used does not come again. The limits are assumptions.

What today's session asks for (assumptions, `LoopWish.init(_:)`):

| Session | Ground, run | Ground, ride | Hills |
|---|---|---|---|
| Recovery | soft | firm | flat |
| Easy | soft | any | any |
| Long | any | any | any |
| Even and brisk, intervals | firm | firm | flat |
| Hills | any | any | hilly |

**The start** is used for the answer and written nowhere. Loops are not stored either. A recorded run on one is an ordinary route.
**Sharing:** a loop begins where the wearer is, often at home. A picture or file of it goes through `ways.shareLine` (`WayBook.shared`) like every
other line, and carries `creditText`.

Left out, as decided: hill repeats, spoken directions, street names, walking.

### Regions

The host loads two things, and only after a tap: the list of regions and one file. The core never goes online.

1. `regions.list` with `folder`, `list` (the text of the list as loaded), and if known `here` and `language`. Regions that hold `here` come first. Which one that is
   is worked out on the phone. Each has `name`, `megabytes`, `row.state`, `stateText`.
2. **Before a download show `askText`** with a yes and a no. It names the region and the size and says what the server sees: the internet address and which
   region is loaded, not where the wearer is.
3. Load `entry.file` from beside the list into a temporary place, then `regions.install` with `folder`, `list`, `id`, `file`. It checks the file as described
   below. Then delete the temporary file, whatever the answer was.
4. `regions.remove` deletes one. `regions.installed` works without a list, for a phone without network.

| `state` | Show |
|---|---|
| `notLoaded` | load |
| `loaded` | delete |
| `update` | newer map data: load again, delete |
| `needsNewerApp` | no button |
| `broken` | load again, delete |

**Before a file is used**, in this order. The first that fails ends it, and an older file stays as it was:

| Check | Refusal |
|---|---|
| The version named in the list is one the app reads | `tooNew` |
| The size is exactly `bytes` of the list. **The host stops loading as soon as more than `bytes` have come**, so a wrong server cannot fill the phone | `wrongFile` |
| There is room for it and 50 MB more | `notEnoughSpace` |
| The SHA-256 is that of the list | `wrongFile` |
| It is a region file of a version the app reads, and the checksums of its header and of every block fit | `notARegion`, `tooNew`, `tooOld`, `damaged` |
| Its own id is the one asked for | `wrongFile` |

Only then it takes the place of the old one, in one step. Whenever a loop is looked for, the header and each block that is read are checked again.

A refusal answers `error` (`notAList`, `listTooNew`, `wrongFile`, `notARegion`, `damaged`, `tooNew`, `tooOld`, `notEnoughSpace`) with `text`. Other errors: `args`, `read`, `write`.

`folder` is a private folder outside the backup (Android `noBackupFilesDir`, Apple Application Support; the core marks the files there as not to be backed up).
A copy left behind because the app ended during `install` is deleted at the next `install` or `remove`.
SHA-256 comes from the same place as the file. It guards against damage, not against somebody who controls the host. A file made wrong on purpose is refused or
gives poor loops, but it does not crash: a test changes 300 files at random and makes the checksums fit.

### The file

`<id>.ways`, version 2, described at the top of `WayRegionFile.swift`. Cut into blocks of 0.1 by 0.15 degrees, about 11 by 11 km, each with its own checksum; only the blocks around
the start are read. That is why a region may be as large as a state: a phone needs the same memory for it as for a small one.

**Why large:** whoever hosts the files sees which one is loaded from which address. A region of a state says no more than the address does already.

The list is JSON, written by `scripts/region_list.py` from the finished files: `format` 1 and `regions` with `id`, `names`, `country`, `box`, `date`, `file`, `bytes`, `sha256`, `version`, `attribution`. An entry
without attribution makes the list unreadable for the app.

**Anyone can make the files** with one command from a plan of names and boxes, see [`Tools/RouteRegions/README.md`](../../../Tools/RouteRegions/README.md). `example/` there holds an invented town and its list as the tool writes them, for trying
out a page without any map data.

### Numbers

Measured after the move into the package, on real map data (Overture Maps release 2026-12-16 with ways from OpenStreetMap, heights of about 30 m), one thread of a server at
2.1 GHz. **Not measured on a phone.** 24 starts within 9 km of the middle; the middle value, and the worst start in brackets.

| Region | File | Ways | Run 10 km: read and search | Ride 40 km | Ride 80 km | Memory for region and search, 80 km |
|---|---|---|---|---|---|---|
| Heidelberg, hills and plain, 58 by 61 km | 4.5 MB | 40,192 km | 0.04 + 0.04 s (0.06) | 0.13 + 0.28 s (0.80) | 0.24 + 0.68 s (1.82) | 33 MB |
| Bremen, flat, 67 by 61 km | 2.5 MB | 25,179 km | 0.03 + 0.04 s (0.07) | 0.08 + 0.27 s (0.45) | 0.14 + 0.39 s (0.74) | 19 MB |
| Flensburg, coast and border, 74 by 61 km | 1.5 MB | 16,737 km | 0.01 + 0.02 s (0.04) | 0.03 + 0.11 s (0.96) | 0.07 + 0.27 s (2.44) | 11 MB |
| A box around Baden-Württemberg, 220 by 255 km | 54.7 MB | 525,753 km | 0.04 + 0.04 s (0.07) | 0.14 + 0.30 s (0.79) | 0.28 + 0.64 s (1.73) | 53 MB |

The brackets are the search alone. A search ends after six seconds with what it has (`LoopRoutes.patience`).

| Starts with a loop worth showing, of 24 | Heidelberg | Bremen | Flensburg |
|---|---|---|---|
| Run 3 km | 23 | 18 | 16 |
| Run 5 km | 24 | 19 | 21 |
| Run 10 km | 24 | 23 | 22 |
| Run 20 km | 24 | 24 | 23 |
| Ride 20 km | 23 | 24 | 23 |
| Ride 40, 60 and 80 km | 24 | 24 | 23 |

The best loop is 1 to 2% off its length in the middle and up to 9% for one in ten of the short ones, uses nothing twice in the middle, and has 0 to 2% main roads.

| Climb of the best 10 km run, m per km, middle and ninth tenth | Heidelberg | Bremen | Flensburg |
|---|---|---|---|
| Any | 28, 51 | 4, 6 | 8, 14 |
| As flat as possible | 17, 44 | 3, 4 | 6, 11 |
| Hilly | 35, 51 | 5, 8 | 9, 17 |

**Checked from outside:** 27 loops against the source data with none of our code (`check_loops.py`): all close, length within 1%, not one of 7,833 points off a way, also on the
coast and across the border. **The climb is on the high side:** worked out anew it was 6 to 9% lower on the
steep loops around Heidelberg (1,237 m against 1,350 m), 9 to 28% lower around Flensburg, and 26 to 39% lower in flat Bremen (39 m against 60 m). On flat land small steps in the
height data add up. Hence "about".

**Weak points.** Short runs in open country often have no loop, which is said. Private ways the map does not mark, closures nobody entered, ice and darkness are unknown. Nobody has run one of
these loops yet: ten of them outside come before any release.

**Ways closed at times** (at night, in the breeding season, during school) carry a mark in the file. A loop with one gets the note `closedAtTimes`; the hours themselves are not in the file. It is rare in the data: 30 of 476,000 pieces around
Heidelberg, 4 of 155,000 around Flensburg. So no note does not mean always open.

### Size and updates, for the owner's decision

| | Area | Estimate |
|---|---|---|
| Germany | 357,000 km² | 220 to 450 MB in about 8 files |
| Austria | 84,000 km² | 50 to 110 MB in 2 files |
| Switzerland | 41,000 km² | 25 to 55 MB in 1 file |

Estimated from the 0.6 to 1.3 MB per 1,000 km² of Bremen, Heidelberg and the large box; only that box was really packed at this size. Boxes overlap at their edges, which adds
some. So about 11 files of 25 to 70 MB. Zipped they are a quarter smaller (54.7 MB become 41.1).

- **An update** is the whole file again; there are no partial ones. 1,000 people who load one region of 55 MB cause 55 GB. Once every three months is enough for paths: a loop goes wrong only
  where a way was closed. The page offers it and never loads by itself.
- **Making them** took 26 s for the large box from the raw file, plus loading 650 MB of open data and about 2.5 GB of memory on the computer.
- **A new version** of the format needs both files beside each other for a while, since older apps say "needs a newer version of the app" and keep what they have.

### Why not files that somebody already hosts

Asked again on 2026-12-26. No open host was found that offers finished routing files and lets an app with many users load them. The closest, BRouter (MIT, weekly files with heights), says so itself: loading
from its server is fine for testing, but "for that, you need your own infrastructure" ([issue 1002](https://github.com/abrensch/brouter/issues/1002), its owner, 2026-11-03), so
hosting would stay with us either way. The others offer raw data that a phone would first have to turn into ways, or map pictures without connected ways, or need a large library.

| | Licence of code; data | May an app with many users load there? | Size | Swift and Android | What the host learns |
|---|---|---|---|---|---|
| BRouter | MIT; ODbL | testing only | about 128 MB for 5 by 5 degrees (from a search result) | Java. The reader alone would have to be written anew in Swift | address and a very large tile |
| Overture Maps | open data, ODbL | open bucket; each release stays 60 days at most | 649 MB raw for the large box | needs a reader for its table format and our build step on the phone | reading a part of it shows the place |
| OpenStreetMap extracts (Geofabrik) | ODbL | nothing found about apps; asks to load responsibly | raw, not looked at | build step on the phone | address and state |
| Valhalla | MIT; ODbL | no free host found; one sells daily files, listed at 624 dollars a month | not looked at | C++ library for both phones exists, no loops | not looked at |
| Organic Maps | Apache 2.0; own licence for the files that asks for its name and a link | nothing found | not looked at | large C++ code base | not looked at |
| Protomaps, OpenFreeMap | ODbL data | Protomaps asks to copy instead of linking | | pictures of maps, no connected ways | the tiles show the place |
| Overpass | ODbL data | about 10,000 queries a day for a user | | | every query names the place |

Pages of BRouter, Geofabrik, Valhalla's seller, Protomaps, OpenFreeMap and Overpass were blocked from here: what is said about them comes from search results, except the BRouter issue and the repositories, which were read. One
way stays open: copying BRouter's files to our own host each week. It spares our build tool, not the hosting, and ties the app to a format that its owner says can change at any time. Not recommended.

### Who has to be named

| Text | Where |
|---|---|
| "© OpenStreetMap contributors" (`loops.credit`), leading to openstreetmap.org/copyright | beside every loop, on every map that shows one, and on every shared picture of one |
| `RouteCredits.sources` and `loops.license` (`regions.credits`) | on the page with licences: OpenStreetMap, Overture Maps Foundation, and the sources of the heights in their own words, not translated |
| The licence (ODbL) and the same names | beside the region files, wherever they are offered |

A region file is a database made from ODbL data, so it is under the same licence and has to be open to everyone. The sentences for the heights were read at their source. **The attribution pages of the
OpenStreetMap Foundation, Overture and the ODbL text were blocked from here: have the wording checked against them before release.**

### Decisions

- No own second count of climb: `CourseRoute.climb`, as for every course.
- Two loops share at most 60% of their ways. Not more than 10% off in length, 15% used twice, 20% beside itself, 25% main roads; otherwise nothing is shown.
- When two regions hold the start, the one with more room around it is asked first, then the other.
- Same wish, same start, same file: same loops. There is no chance in it.
- `Tools/RouteRegions` replaces `Tools/RouteTrial`. No workflow runs its three Swift tests; those of the search, the format, the list and the invented town run with the packages and the Python tests.

## What the review changed

From `review-running.md`.

- **1 A copy that arrived after the cut stays.** Restoring, and cutting again, take away only what the cut itself wrote. A copy that came later (an
  import, the strap's own recording) is left where it is.
- **A distance typed in on a treadmill** stays typed after a cut, and a note written on a shortened import comes along on the way back.
- **What the wearer answered** about a session (hot indoors, one pair of recordings or two) goes along with its new start.
- **7 The weeks of a paused plan** are counted by one rule, the plan's own (`StudioPlan.weekIndex`), also in the lighter weeks and the plan with
  walking breaks.
- **6 A changed week** is settled in one place (`StudioPlan.settled`) before it is stored: the easing after a pause never becomes part of the plan.
- **9 A forgotten stop** compares the end with the middle of the hardest sixteen minutes, so one peak does not decide.
- **12 The first workout** waits during a pause and is there on the first days back.
- Moving a day answers with what was done (`CorePlanMove.done`).

## What was tested, and what was not

On the state of this package before it was joined with the others, on Linux: StrandTraining 1,108 tests, NoopCoreJNI 1,103, `Tools/RouteRegions` 3 and the Python tests under `Tools` 896, all without failure.
StrandAnalytics (4,063) and WhoopStore (1,232) passed before the changes from the second review, which do not touch them. StrandCore 2,229 tests with one that fails: `BackupArchiveTests.testARestoreThatCannotLandLeavesTheStoreAndCanBeRetried`.
It takes the write permission from a folder, and this machine runs tests as root, who may write anyway. Run without that right (`setpriv`), all 23 tests of the file pass.

The one command for region files was run on real data for Flensburg. The file has the same size and the same junctions and ways as the one measured above.

**Second review** (`review-second.md`): findings 7 and 8 and the small ones 9 to 12 are fixed here. Findings 1 to 6 and the small ones 1 to 8 are not in these files. Finding 2 also concerns a shared loop:
it leaves the app through `WayBook.shared`, so the fix there covers it, and nothing in the loops has to change.

**Not done:** a build with Xcode or for Android, the StrandTests (one line was added to `ForgeTodayTileSeedTests`), anything on a phone or with a real strap.
