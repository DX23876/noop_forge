# Nine food additions: what was built, how to take it in, what to check

Written 2026-12-26 for the agent that takes this branch into the app. The owner compared NOOP with Cronometer and asked
for all nine functions NOOP did not have. It builds on [`LOGGING_SPEED_PLAN.md`](LOGGING_SPEED_PLAN.md) on the same
branch.

Analysis migration required: no. Nothing stored is derived differently. One additive schema change: migration
`v134-food-recipe-cooked-weight` adds the nullable column `foodRecipe.cookedGrams`. If `main` has its own v134 by the
time of the merge, rename this one to the next free number **before** it reaches any phone. The same holds for
`v135-food-choice` of [`ACCURACY_AND_LANGUAGES.md`](ACCURACY_AND_LANGUAGES.md).

## What was built

Rules are in `Packages/StrandCore/Sources/StrandCore/Food/`, the Android calls in `CoreFoodMore.swift` (NoopCoreJNI) and
`CoreFoodMore.kt`, the Android pages in `ForgeFoodMore.kt` and `FoodReportPdf.kt`, the iPhone pages in
`StrandiOS/Forge/Food/`.

| Function | Core | iPhone | Where the wearer finds it |
|---|---|---|---|
| Foods by nutrient, per portion, 100 g or 100 kcal | `FoodRichest` | `FoodRichestView` | Nutrients page, bottom; hold a nutrient |
| Own target per nutrient | `FoodNutrientTargets` | `FoodTargetSheet` | Nutrients page, hold a nutrient |
| Nutrient ratios | `FoodNutrientRatio` | `FoodRatiosCard` | Nutrients page |
| Net carbs, and with fibre | `FoodNetCarbs` | `FoodRatiosCard` | Nutrients page |
| Recipe from a pasted ingredient list | `FoodRecipeText` | `FoodRecipeTextSheet` | Add food, above the pots |
| Pot weighed after cooking, plate logged by weight | `FoodPot.weight`, `servings(forGrams:in:)` | `FoodCookedWeightSection`, `FoodPotRow` | Change pot; the pot's menu |
| "Had this too?" | `FoodCompanions` | `FoodCompanionSection` | Add food, once the cart holds something |
| Own charts | `FoodChart` | `FoodChartsView` | Nutrients page, bottom |
| Report as PDF, two pages | `FoodReport` | `FoodReportView`, `FoodReportPDF` | Nutrients page, bottom |

## Decisions to know

- **Foods by nutrient only sorts.** It is not linked to what the day lacks and words no advice, because the owner ruled
  out telling the wearer what to eat. One food in several preparations is listed once.
- **Net carbs are not a subtraction.** BLS and European labels already state carbohydrate without fibre. The page says so.
- **Omega-6 is polyunsaturated fat minus omega-3.** No source states it directly. Ratios are never judged.
- **A target replaces the recommendation everywhere** the references are read: nutrients page, evening sentence, coach and
  report. Protein keeps its goal in the plan. Stored as `food.goal.nutrients`; saved charts as `food.charts`. Both are in
  the backup list on both sides.
- **A companion is offered, never logged**: at least three shared meals in 90 days and at least two in five.
- **The pasted recipe is text only.** No website is fetched. A line without an amount is listed, not guessed.
- **A cooked weight changes only what a gram of the dish holds**, never the nutrients of the whole pot.
- **Charts hold two plots over the same days**, not two scales in one. Today is left out because it is unfinished.

## Changed after the code review

- **A typed meal never hides the search.** The normal results, online ones included, stay below the meal card.
- **A pasted recipe means raw or dry food** (`FoodRecipeText.asBought`), unless the line says cooked or names a tin; the
  cooked row stays the first alternative. A typed meal still means the plate.
- **Picked without the wearer choosing, an own food leads only under its own name** (`FoodLibrary.meant`).
- **After a comma a new ingredient starts** when an amount stands there or the line has none; mixed fractions ("1 1/4") are one
  number (`FoodPhrase.decimals`); "gr" after a number is grams.
- **The report ends yesterday** unless today is marked as complete. Android judges it against the day's goal, as the iPhone does.
- **Charts hold only their own days**, and caffeine is exempt from the energy share rule. An unstated coffee still counts as
  nothing on a day where another drink states its caffeine.
- **A pot's ingredients are never offered as companions.**
- **Back from the recipe check page keeps the text and the corrections**, on both phones.

## To do before it ships

1. `xcodegen generate` (new iOS files), build iOS and macOS, `./gradlew compileFullDebugKotlin`, `Tools/local-tests.sh`.
   What was and was not compiled so far is in the last section.
2. Photo round on both phones, light and dark, German and English, small phone with large text: every page in the table,
   the target dialog, the recipe check page, and both PDF pages printed or opened on a computer. The nutrient table must
   fit on page 2 in German.
3. Try by hand: paste a real recipe from a website and from a chat; weigh a pot; log 300 g of it; set a vitamin D target
   and see it on the nutrients page, in the report and gone again after "Back to the recommendation"; chart energy with
   weight and salt with resting heart rate; share the PDF.
4. Restore a backup with targets, charts and a weighed pot from iPhone to Android and back.
5. Read the new strings in every language with a native eye.
6. Release notes: the nine functions.

## Checked so far

On Linux, 2026-12-26:

- WhoopStore: all 1,227 tests, 0 failures, 3 skipped, with the new migration in the schema oracle.
- StrandCore: the food, diet, nutrition and export tests (368), 0 failures, run again after the review changes, as were all
  others below except the Android backup tests. The WhoopStore tests were not repeated: that package did not change.
- NoopCoreJNI: the food tests, 0 failures. Swift 6.1.3 was used instead of the project's 6.4.1. It cannot type-check a
  few files that have nothing to do with food, so those were replaced by simpler or empty ones in the test machine only.
  **The rest of the NoopCoreJNI suite was not run.**
- Android: `compileFullDebugKotlin` passes for the whole app, without the native core and with an empty stand-in for the
  text recognition library, whose server is not reachable there. The backup tests pass. No APK was built, no page seen.
- iPhone: every Swift file in `StrandiOS/Forge/Food/` parses. **None was type-checked or built**, because that needs Xcode.
  Expect small compile errors there first.
- Tools Python tests, translation gate, doc comment lint and the parity check pass.

The commit before this one (`70d2ea9`) did not compile in NoopCoreJNI: `FoodPhrase.Reading` had no public initialiser.
It is fixed here, so take both commits together.
