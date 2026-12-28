# Food: supplements, usual foods, planning ahead

Written 2026-12-27 for the agent that takes this branch into the app. It builds on
[`ACCURACY_AND_LANGUAGES.md`](ACCURACY_AND_LANGUAGES.md) and the two documents named there.

Analysis migration required: no. Nothing stored is derived differently. Two additive schema changes: `v142-supplements` (tables
`supplement`, `supplementIntake`) and `v143-food-plan` (table `foodPlan`). They were v136 and v137 on the branch;
renumbered with the merge of 2026-12-27, because round B had taken v134 to v139.

## In round B

- A supplement that is also in the medication list under the same name (its strength left aside) is asked for there alone.
  A tick in the list writes the intake (`medication:…`), so its nutrients count once; the row on the Nutrition page only
  shows it. The coach never gets those intakes (`entries(…, forCoach: true)`), as it never gets the list.
- The quick log leaves out what a kept supplement answers. The journal page keeps the entry.
- "Type anything" reads its foods with `FoodPhrase` (`docs/fork/handoff/core-input.md`), so there is one reader of food.

## What changed

| Part | Core | iPhone | Android |
|---|---|---|---|
| Supplements with their nutrients, one tap a day | `FoodSupplements`, `SupplementStore` | `FoodSupplementsCard`, `FoodSupplementSheet` | `ForgeFoodAhead.kt` |
| "From food" and "from supplements" in the nutrient page and the PDF | `FoodNutrientReport.Row.supplementAverage`, `.over` | `FoodNutrientRow`, `FoodReportView` | `ForgeFoodNutrients.kt`, `FoodReportPdf.kt` |
| Usual foods of the meal at the top of the add page | `FoodUsual` | `FoodUsualSection` | `FoodUsualCard` |
| Food planned for up to 14 days ahead, confirmed when eaten | `FoodPlan`, `FoodPlanStore` | `FoodPlannedCard`, `FoodPlanSheet` | `ForgeFoodAhead.kt` |

Android reaches the core through `food.supplement…`, `food.usual` and `food.ahead…` (`food.plan…` is the diet plan), and through
`coach.foodCartComplete` after it when the coach is on.

## Decisions to know

- **A supplement counts in the nutrients and nowhere else**: not in energy, the nutrition score, the ratios or net carbs, and it
  makes no day a logged one: until food is on the day, only the supplements card shows it. Writing it to
  Apple Health or Health Connect is a switch of its own (below).
- **The journal and the card do not count a capsule twice.** The journal's vitamin D, magnesium, zinc and iron answers with an amount
  count too, but not on a day with an own product of the same nutrient. In return a product taken answers the journal's question.
- **Folic acid counts 1.7 times** as folate, the unit of the reference (EFSA).
- **Upper levels** are EFSA's for adults and were written down from knowledge: EFSA's pages were not reachable. Only vitamin B6
  (12 mg, opinion of 2023) was confirmed, through its abstract. Check the table `FoodSupplements.uppers` against EFSA's summary
  (https://www.efsa.europa.eu/sites/default/files/2024-05/ul-summary-report.pdf) before a release. They are named only when a supplement has a part in it.
- **A usual food** was eaten at that meal on at least 3 of the last 60 days; newer days count more. It shows what the wearer eats, it
  suggests nothing new.
- **Planned food is no meal.** It has a table of its own, so the day's energy, the score, the journal and the health platforms do not
  know of it. "Ate it" logs it through the same sequence as a cart (`FoodCartLog`). A plan nobody confirmed goes 14 days after its day.
- **Supplements in Apple Health and Health Connect** (added later the same day): a switch in Food data, off by default, because
  another app may already write the same vitamins. Each intake becomes one record with the label's amounts, taken-back intakes
  lose theirs. The record carries the intake's id (`noop:supplement:<id>`, `noop-supplement-<id>`), so nothing is stored in NOOP
  and no migration was needed. Written from the moment the switch is on, not for days before. Journal answers with an amount are
  not written. Fish oil has no field in either and stays in NOOP.
- **"All taken"** adds one dose of every open product, offered from two on. The check for "already taken" runs in the same database
  step as the write, so a double tap adds nothing twice.
- **"Add all"** puts the usual foods of the meal into the cart; the cart's own button still logs them.
- **The Day view is shorter.** Order: the plate and its lines, planned food, favourites, a fast in use, meals, supplements, energy and
  water. Ideas, the idle fasting timer and the first supplement stand behind "More", which stays as it was left. Nothing was removed.
- **On a day ahead** the add page plans a cart and a kept meal. A pot portion and a plain calorie entry are still logged there at
  once, as before.

## To do before it ships

1. Everything in the lists of the earlier documents.
2. Build the iPhone app: nothing in `StrandiOS/Forge/Food/` or `FoodHealthSync.swift` was type-checked.
3. Photo round on both phones: the supplements card and its edit page (unit menu, long names), the planned card on today and on
   tomorrow, the cart bar with the calendar button, the nutrient rows with the two extra lines; Russian and French for length.
4. Try by hand: vitamin D 1,000 IU reads as 25 µg in the nutrients; tap twice and it is gone; plan a dinner for tomorrow, open
   tomorrow, change the amount, move the phone's date and tap "Ate it" twice quickly: it is logged once and written to Health once.
   With the Health switch on: tick a supplement and see it in Health with its amounts, untick it and see it gone; do the same
   with a quick double tap and with "All taken"; check that the day's calories there do not change.
5. Read the new strings with a native eye.
6. Release notes: supplements, usual foods, planning ahead.

## Checked so far

On Linux, 2026-12-27:

- WhoopStore: all 1,230 tests, 0 failures, 3 skipped, with both migrations in the schema oracle.
- StrandCore: the food, diet, nutrition, journal and export tests, 0 failures. The rest of the package was not run.
- NoopCoreJNI: the food tests, 0 failures, on the same terms as in `NINE_ADDITIONS.md`; the rest of that suite was not run.
- Android: `compileFullDebugKotlin` passes, without the native core. No APK was built, no page seen.
- iPhone: every Swift file in `StrandiOS/Forge/Food/` parses. **None was type-checked or built**, because that needs Xcode.
- Tools Python tests, translation gate and doc comment lint pass.

After the Health switch, "All taken", "Add all" and the shorter Day view, the same day: the StrandCore food, nutrition, journal and
export tests, the WhoopStore food log and schema tests and the NoopCoreJNI food tests again, 0 failures; the whole Android app and its
tests compile, and `FoodHealthConnectSupplementTest` passes. `FoodHealthSync.swift` parses. Nothing was written to a real Apple
Health or Health Connect.
