# Everyday package in the core: Forgecore (energy battery), meal plan, AgeLess with sliders

Written 2026-12-26 for whoever builds the pages on the iPhone and on Android. Logic and storage are in the shared core, with
tests. No screen and no setting was added. All texts are in [`core-everyday-strings.md`](core-everyday-strings.md), in
English and German, recipes included.

| Part | Analysis migration required | Storage |
|---|---|---|
| 1. Energy battery | no | none, worked out when read |
| 2. Meal plan | no | `v136-meal-plan`: planned meals, what the wearer leaves out, ticks of the shopping list |
| 3. AgeLess with sliders | no | none |

The new tables are in backup, restore (also of an older backup without them) and the readable export (`meal_plan.csv`,
`meal_plan_exclusions.csv`, `shopping_ticks.csv`). `AnalysisRecipe.currentVersion` was not touched. v136 is no longer free.

The work lies on `claude/charming-mayer-28wsf1`, on top of the endurance package.

**The translation gate does not see these texts.** The files with words carry the marker `// i18n: data`, as in the two
packages before. With it nothing warns that a text is missing from the catalogue, and a page would show English. Enter the
list before the first page ships.

## How to call it

As in `core-round-b.md`: Swift functions on the iPhone, `CoreCall` operations on Android, `now` and `timeZone` with every
call, a refusal answers `{"error": "<name>"}` and sometimes `text`.

## 1. Forgecore (energy battery)

The app calls it **Forgecore**, in every language (decided 2026-12-26). `title` is the name, `whatText` one plain sentence that says what it is. The code keeps the
name `EnergyBattery`.

Swift: `EnergyBatteryRead.read(reader:now:calendar:maxHR:age:sex:stress:)` and `EnergyBatteryText` (StrandCore),
`EnergyBattery` (StrandAnalytics). For `stress` hand over `DaytimeStressSpan.hours(source: repo, from:, to:, calendar:)`
(`Strand/Data`). Android: `energyBattery.read {maxHR, age, sex}`. `maxHR` is the maximum heart rate **of the profile**; the
measured one is looked up inside. There is no lens to pass any more.

Without enough data the answer is `missing` (`night`, `charge`, `readings`, `lastNight`) with `title` and `text`, and no
number. Otherwise:

| Field | Meaning |
|---|---|
| `reading.now`, `start`, `atBedtime` | the value now, after waking, at the usual bedtime if nothing more happens |
| `reading.curve`, `forecast` | points of `ts` and `value`, every 5 and every 15 minutes |
| `portions` | `awake`, `load`, `stress`, `quiet`, `nap` with `points`; the whole numbers in `shown` add up to the change shown |
| `stretches` | parts of the curve to colour: `load`, `after`, `stress`, `quiet`, `nap`, each with start, end and text |
| `reading.measured` | share of the day with a pulse; `gapsText` below 90 of 100 |
| `chargeText` | one sentence when Charge is high and the morning low, or the other way round |
| `maximumText`, `reading.measuredMaxHR` | the pulse went above the profile's maximum, the measured value counts |
| `stressText` | stress is not in it yet because the calm pulse of the last weeks is not known |
| `trainingText` | under the training part, when there is one |

### Rules for the page

- **It stays under "try out" and never feeds Charge**, a goal, a workout suggestion or a notification.
- Write "62 of 100", never percent. Training is good use of it, so no red, no warning and no "lost" for it.
- Do not claim measured energy, an accuracy, a prediction of tiredness or performance, a sign of illness, or that it
  confirms Charge.
- Published patents reach close to it (EP3677171B1, US9519755B2, US10966647B2). This is not legal advice, only what the code
  keeps to and a page must keep to as well: sleep pressure comes from sleep and time awake alone and is never adjusted by
  the battery or by HRV; no recommended bedtime and no need for sleep out of battery plus sleep pressure; no choice between
  several states out of a table of scored patterns; no ratio of low to high frequency of HRV. The forecast ends at the
  *usual* bedtime; do not turn it into advice when to go to bed. The patents themselves were not read here.

### What the second pass changed

Values after waking and at the end of made-up days (resting pulse 55, maximum 190, 16 hours unless it says otherwise),
calculated with the code before and after:

| Day | Before | After |
|---|---|---|
| Calm day, Charge 50 | 67 to 15 | 70 to 39 |
| Calm day, Charge 70 | 76 to 24 | 80 to 48 |
| One hard hour, Charge 50 | 67 to 0 | 70 to 24 |
| One hard hour, Charge 70 | 76 to 3 | 80 to 33 |
| Four hard days in a row, 75 min each: day 1, Charge 75, 8 h sleep | 78 to 0 | 82 to 31 |
| day 2, Charge 62, 7.5 h sleep | 71 to 0 | 75 to 24 |
| day 3, Charge 50, 7 h sleep | 65 to 0 | 69 to 19 |
| day 4, Charge 40, 7 h sleep | 61 to 0 | 64 to 14 |
| Race day, half marathon in 1:45, Charge 75 | 78 to 0 | 82 to 19 |
| Race day, marathon in 4 h, Charge 75 | 78 to 0 | 82 to 8 |
| Night shift, up 17 h, Charge 60 | 72 to 17 | 75 to 42 |
| First night shift, up 22 h, Charge 60 | 72 to 9 | 75 to 37 |
| The same with a nap of 90 min before | 72 to 18 | 75 to 43 |
| 5 h sleep, Charge 45 | 56 to 11 | 63 to 36 |
| The same with a nap of 80 min | 56 to 22 | 63 to 42 |
| Rest day on the sofa, Charge 85 | 83 to 42 | 87 to 63 |
| Rest day, Charge 100, 10 h sleep | 94 to 51 | 96 to 71 |
| 5 h sleep, Charge 35, one hard hour | 52 to 0 | 58 to 16 |
| 4 h sleep, Charge 25, three very hard hours | 45 to 0 | 52 to 0 |
| Four tense hours, Charge 60 | 72 to 7 | 75 to 32 |

1. **Scale.** Sleep pressure now takes 60 points for its whole range instead of 100, so a usual day costs about 32. Load
   takes a little less with every further unit and at most 50 points a day.
2. **Stress** is always read against the calm pulse of the wearer's last thirty days, whatever the stress page is set to.
   Chosen because the app already folds that baseline (`DaytimeStressMode`), and a day compared with itself cannot tell a
   tense day from a calm one. Without a usable baseline there is no stress part, and the page says so. The reading is by the
   hour and leaves out hours of moving; it is not made of still minutes only.
3. **After training.** Minutes after at least 10 minutes of load, until the pulse is back at the calm one, 2 hours at most,
   are the stretch `after`. They cost only the time and never count as stress. An hour that held training is read again for
   stress from the rest of its minutes. **Limit:** while the pulse is still above 30 percent of the reserve the minute counts
   as load, because the pulse alone cannot tell a walk home from rest.
4. **Maximum heart rate.** Used when it lies above the profile's: the level the app confirmed in training on two days of the
   last 90 (`MaxHeartRate.measuredLevels`), or a pulse held for 3 readings within 3 minutes today, up to 25 above the
   profile. The other case, training that never comes near the maximum, is not detected.
5. **Gaps.** Tested: a gap, a restart and history that arrives late make no jump, `measured` falls by the gap, a calm gap
   changes nothing, and a session that arrives late changes the value by exactly what it costs.
6. **Daily rhythm (process C) stays out.** With the numbers of the three-process model (swing 2.5, highest at 16:48, put on
   this scale) the same calm day reads:

   | Clock | 7:00 | 10:00 | 13:00 | 16:00 | 19:00 | 23:00 |
   |---|---|---|---|---|---|---|
   | without | 76 | 67 | 60 | 54 | 49 | 44 |
   | with | 76 | 75 | 78 | 77 | 70 | 54 |

   The value would stand still until late afternoon and then drop, with no cause the page could name, and the phase is
   unknown after a night shift or a flight. That is a reason about the page, **not proof**: for sleepiness of flight crews
   the rhythm did improve the model (Ingre et al. 2014, read second hand). Whether it is closer to what a person feels can
   only be told with answers, by the check below.

### The honest check, prepared only

`EnergyBatteryCheck.run([Answer])` (StrandAnalytics) compares the battery, for one person, with four rivals: the time of day;
time of day, hours awake and length of the night; the same person's answer a day earlier at the same time (within 90
minutes); Charge falling in a straight line. Battery and rivals get a straight fit from all other days and are judged on
the day left out; the unit is the day. It needs 14 days and 30 answers. Per rival it answers `better`, `worse`, `same` or
`tooFew`. Only `beatsAll` would allow saying that the battery helps this person. With made-up answers it finds the right
winner, and with pure chance it never called the battery better than all four in 30 tries. **No real answer has been
compared yet.** Asking often and looking after every answer would find a "better" by chance sooner or later: fix the day of
the look before, for example after 30 days.

It would need one table (no migration number taken): `id`, `ts`, `timeZone`, `day` (logical day), `felt` (0 to 100),
`askedBeforeValue`, and what was known at that moment: `battery`, `hoursAwake`, `asleepMinutes`, `charge`, plus a
`modelVersion`, because the constants can change. The question "How much energy do you have right now?" comes before the
value is on the screen, is optional, and an answer given after seeing it is stored as such and left out.

### Decisions the owner may want to change

Every constant without a source is marked ASSUMPTION in `EnergyBattery.swift`: points for sleep pressure (60), share of
Charge in the morning (half), most and speed of load (50, 290), points for stress (2 an hour and step), quiet (5 an hour, 8
a day, from 15 minutes below a tenth of the reserve), a missing night (30 h between sleeps), pulse needed for half the time from
two hours on, 36 hours at most. The name is decided: Forgecore.

## 2. Meal plan for the rest of today

Swift: `MealPlanBook` (read, make, alternatives, swap, setServings, remove, eat, exclusions, setExclusions, shopping, tick),
`MealPlanText`, `MealAmount` (StrandCore, `Food/Plan`).

Every operation takes `goals: [{day, kcal, proteinG}]`, one per day to show, as the food page shows them
(`FoodTargets.dayGoal`), the `plan` as the other food operations do, and `imperial` for ounces and cups.

| Operation | Arguments | Answer |
|---|---|---|
| `mealPlan.read` | | `days`, `estimateText`, `allergyText`, `citation` |
| `mealPlan.make` | `slots` when the wearer picks the meals (`pickable` of the day) | as `read`, with `sameText` when the same dishes came out |
| `mealPlan.card` | `day`, `goalKcal`, `eatenKcal` | for the food page: `shown`, `roomToPlan`, `planned` (id, slot, name) |
| `mealPlan.alternatives` | `id` | `dishes` that could stand there instead |
| `mealPlan.swap` | `id`, and `source`, `sourceId`, `servings` of a dish; without them the best one | as `read` |
| `mealPlan.servings` | `id`, `servings` 0.25 to 10 | as `read` |
| `mealPlan.remove` | `id` | as `read` |
| `mealPlan.eat` | `id`, `at` | `entries` of the food log, to hand to the health store as after any other meal |
| `mealPlan.exclusions`, `mealPlan.setExclusions` | `diets`, `foods` | the choices with text and `on`; `unmatched` typed words with the line to show |
| `mealPlan.shopping` | `from`, `through`, today without them | `items` with name, amount, `ticked` |
| `mealPlan.tick` | `id`, `on`, `from`, `through` | as `shopping` |

**States to draw** (`state`, each with `stateText`): `fits`, `short` (says what is missing), `over`, `empty`, `done`,
`fasting` (`untilTs`), `fastingDay`, `dayOver`, `mealsEaten` (the wearer can pick a meal, `slots`), `nothingSuits`, `noGoal`, `noFoodTable`. An item without `dish` has a
`goneText`: the pot is empty or the meal was deleted. An item with `conflict` was planned before the wearer left something
out: show `conflictText` and offer `mealPlan.alternatives`. Refusals: `gone`, `eaten`, `otherDay`, `servings`, `notSaved`.

**What it does.** Eaten plus planned ends within 5 percent of the day's calories with the protein reached. Own meals come
first, then pots, then favourites, then recipes. The same input gives the same plan. Nothing is planned during a fast, and the
calories keep the limits of `DietTargets`. If nothing fits, it says what is missing. The food log is written only by
`mealPlan.eat`, on the wearer's tap.

**The page must show** `citation` (the food table is BLS 4.0 of the Max Rubner-Institut, CC BY 4.0) and `allergyText` where
the wearer sets what to leave out.

**Recipes.** 43, written for this app, one portion each. A test works out each recipe's energy and protein from the food
table and compares them with the figures stated. **Nobody has cooked them**; amounts and times are kitchen conventions.

**Decisions the owner may want to change**

- The usual size of the meals (breakfast 25, lunch 32, dinner 33, snack 10 of 100 parts of the day) and the most each may take
  have no source.
- A food is called free of something only when it is one plain food of the table. Anything mixed, coated, filled or canned counts
  as not known. So some harmless dishes are left out as well.
- An own dish whose contents are not known is left out as soon as something is excluded, and counted in `unknownText`.
- Pots and salt are not on the shopping list. Rows of the plan older than 30 days are deleted.
- "No gluten" and the others go by the ingredients, not by traces. It is no allergy check, and the text says so.

## 3. AgeLess with sliders

Swift: `HealthspanSliders` (StrandAnalytics), `AgeSlidersText` (StrandCore). Every operation takes `age` or `dobMillis` and
`sex` as `ageless.latest` does, and if known `weightKg`, `heightCm` and `imperial`. Without weight and height there is no step
that loses fat.

| Operation | Arguments | Answer |
|---|---|---|
| `ageSliders.read` | | `today`, `sliders` with `component`, `value`, `low`, `high`, `step`, `years`; `modelText`, `shownLaterText` |
| `ageSliders.outcome` | `values: {component: value}`, moved ones only | `age`, `today`, `change`, `text`, `changes` with `goal` |
| `ageSliders.way` | `wished`, `using: [component]` | `state`, `weeks`, `steps` with `text`, `studied`, `paceText`, `citation`, `url`, `goal` |

It uses the page's own model on the page's own week, so sliders that are not moved give exactly today's number. A measure
without a reading has no slider. `goal` is what `AgeLessGoalLink.prefill` takes; it is missing when the change would not
make the wearer younger. The sober counter is no input.

**States to draw:** no age yet (`error: noAge` with `text`); same as today; younger; older; and for the way `way`,
`alreadyThere`, `tooFar` (shows the nearest age), `nothingToGain`. A study's `citation` belongs under its step with the link.

**Decisions the owner may want to change**

- Paces: only sleep (Tasali 2022) and lean mass by losing fat (Garthe 2011) follow a trial. All others are estimated and
  marked so, also where a study is named for how far a measure can go. The papers were read only in abstracts and summaries.
- The way asks for small steps on several measures at once, 52 weeks at most, and never for less sleep or less fat than the
  target of the model.
- Losing fat ends where the BMI would be 18.5, for men and women. The slider itself can still be moved further: it only asks
  "what if", and hands over no goal and no weight then.
- The page averages about half a year, so it shows a change in full only 26 weeks later. The text says it.
- The ends of the sliders are reasoned, not taken from a study.

The review of 2026-12-26 and what was changed after it stand in [`core-round-b.md`](core-round-b.md).

## Checked and not checked

- **Passed on `da47b165`:** `swift test` in `WhoopStore` (1232 tests), `StrandAnalytics` (4081), `StrandCore` (2194) and
  `NoopCoreJNI` (1092), run in shards. The only failure was
  `CoreTrainingGuidanceTests.testANewWearerGetsTheGuidelineAndAStartingWalk`: the day's advice is held in the process's
  defaults, so an earlier test that asked about today answered for it. It passes alone, and it now clears that key first.
- **Passed after the documents:** the translation gate, the doc comment lint and the `Tools/` Python tests.

- **Not checked:** the iPhone app (`Strand/Data/DaytimeStressSpan.swift` is app code; here it was compiled only as part of
  `NoopCoreJNI`), Android (no Kotlin was changed, Gradle was not run), `Tools/local-tests.sh` (needs a Mac), a real strap.
- **Sources.** The papers' own pages could not be opened from the machine this was built on. The time constants of sleep
  pressure, the three-process model, Kim et al. 2018 (stress and HRV) and a public white paper of 2014 on stress and recovery were read in search
  summaries or descriptions, not in full. The list is in [`science.md`](../training-studio/science.md), topics 47 and 48.
