# Food logging: accuracy, speed and languages

Written 2026-12-27 for the agent that takes this branch into the app. It builds on
[`LOGGING_SPEED_PLAN.md`](LOGGING_SPEED_PLAN.md) and [`NINE_ADDITIONS.md`](NINE_ADDITIONS.md).

Analysis migration required: no. Nothing already stored is derived differently: the caffeine values and weights only reach
foods logged from now on. One additive schema change: migration `v135-food-choice` adds the table `foodChoice`. If `main` has
its own v134 or v135 by the time of the merge, rename these to the next free numbers **before** they reach any phone.

## What changed

| Part | Where |
|---|---|
| 378 everyday foods with household amounts (before: about 120) | `FoodEveryday.swift` |
| Evidence for each of the 489 weights | [`household-weights.tsv`](household-weights.tsv), `Tools/test_household_weights.py` |
| Typical caffeine for coffee, tea, cola and chocolate | `FoodCaffeine.swift` |
| Typed meals, recipes, measures and everyday words in Spanish, French, Italian, Polish, Portuguese, Russian and Chinese | `FoodPhraseWords.swift`, `FoodEverydayWords.swift` |
| Swap a wrong food in the typed meal; the choice is remembered for the word | `FoodPhrase.Line.swapped`, `FoodShelf`, table `foodChoice`, JNI operation `food.choose` |
| "500 g Mehl, Salz" keeps the salt, listed as without an amount | `FoodRecipeText` |
| Own foods, times and choices are read once per meal or recipe | `FoodShelf` |

## Decisions to know

- **Weights.** 167 rows name a USDA measure and lie within 26 % of it; 63 are drink volumes (a glass, a cup); 259 have no USDA
  measure and say `typical`. A US slice or fruit is not always the size sold in Germany, so the check finds gross errors, it does
  not prove a weight.
- **Caffeine is marked `typical:caffeine_mg`**, apart from vitamins borrowed from a similar food. Both phones say so when the
  amount is chosen, and the iPhone's entry page says "estimated". Drinks with milk are worked out by share. Mate and Turkish mocha
  have no value in the source and stay without one; so do cakes and filled chocolate. Baking cocoa uses the lower, alkalised value.
- **The journal does not count a coffee twice.** A typical amount gives way to caffeine from another source within 30 minutes.
  Caffeine noted without a time still counts beside it unless the amounts agree within 20 %, as before.
- **A remembered choice** leads for its word in the search and in meals. One made in a recipe counts in meals too when it is an own or a
  branded food, because a catalogue food in a recipe is usually the raw one.

## Speed, measured

Debug build on Linux, 200 own foods, 60 recipes, 1,500 entries, so only the ratio carries over to a phone:

| | before | now |
|---|---|---|
| Typed meal of 8 foods | about 640 ms | about 200 ms |
| Pasted recipe of 20 lines | about 1,500 ms | about 360 ms |

## To do before it ships

1. Everything in the lists of the two earlier documents.
2. Photo round on both phones: the swap menu in the meal card, the caffeine line when adding a coffee, long texts in
   Russian and French.
3. Try by hand: type a meal in one other language; swap a food, type it again; log a coffee as food and as caffeine within
   half an hour and look at the journal; restore a backup and see that a swapped food is still remembered.
4. Read the word lists and new strings with a native eye. Chinese is read in simplified characters only.
5. Release notes: more foods with amounts, caffeine, languages, swapping a food.

## Checked so far

On Linux, 2026-12-27:

- WhoopStore: all 1,228 tests, 0 failures, 3 skipped, with the new migration in the schema oracle.
- StrandCore: the food, diet, nutrition, journal, water and export tests, 0 failures. The rest of the package was not run.
- NoopCoreJNI: the food tests, 0 failures, on the same terms as in `NINE_ADDITIONS.md`; the rest of that suite was not run.
- Android: `compileFullDebugKotlin` passes, without the native core. No APK was built, no page seen.
- iPhone: every Swift file in `StrandiOS/Forge/Food/` parses. **None was type-checked or built**, because that needs Xcode.
- Tools Python tests, translation gate and doc comment lint pass.
