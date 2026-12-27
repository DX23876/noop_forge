# Faster food logging: what changed, what to check, what could follow

Written 2026-12-26 for the agent that takes this branch into the app. The aim is the logging speed of FDDB,
MyFitnessPal, MacroFactor and Cronometer. NOOP's evaluation (39 nutrients with coverage, score, adaptive plan, burn from
food and weight) was already strong; finding a food and giving its amount was the slow part.

Analysis migration required: no. Nothing stored is derived differently; no schema change.

## What was slow

Measured on the bundled BLS table (7,140 foods) with everyday words:

- "ei" led with Eiswein, "milch" with Milchschokolade, "bananen" with Bananenquark, "käse" with Käsewiener.
- "brokkoli", "hühnchen", "mozarella" and "nutella" found nothing.
- No BLS food states a portion, so every plain food started at 100 g.
- An own food holding the letters anywhere ("ei" in "Reis") stood above the whole catalogue.
- A typed meal could only be read by the coach, online.

## What changed (core, both phones)

| Part | File in `Packages/StrandCore/Sources/StrandCore/Food/` |
|---|---|
| Everyday words, synonyms and household amounts, about 120 foods at first, 378 since 2026-12-27 | `FoodEveryday.swift` (new) |
| Plurals and endings, typing errors | `FoodSearchText.variants`, `prefixDistance`, `allowedErrors` |
| Ranking: exact word, whole word, everyday meaning, what the wearer logs often | `FoodCatalog.search`, `nameScore`, `habitScore` |
| Own foods lead but fill at most half the list; letters inside a word come last | `FoodLibrary.search` |
| "1 Scheibe (25 g)", also 2 and 3 of a countable amount | `FoodPortions.Kind.household`, `householdLabel` |
| "2 Eier, 150 g Reis und 1 Scheibe Toast" without coach or network | `FoodPhrase.swift` (new), JNI operation `food.phrase` |

Screens: iOS `FoodPhraseSection` (new) in `FoodAddSheet`, `FoodSearchModel.phrase`, labels in `FoodPortionSheet` and
`FoodItemRow`; Android `FoodPhraseCard` in `ForgeFood.kt`, `CoreFood.phrase`, `CartLine.quick`, `FoodPortionDialog`.
A typed meal fills the cart, never the diary. An amount the text did not give is marked "amount assumed". The normal
search results stay below the meal, because the same words can be one food's name ("Reis mit Huhn"); with online search
switched on the text therefore goes to Open Food Facts as any other search does.

Typing errors are only tried when the catalogue finds nothing, and only for words of five letters or more.

**The household weights are typical rounded values, checked against USDA measures where one exists** (since 2026-12-27,
[`ACCURACY_AND_LANGUAGES.md`](ACCURACY_AND_LANGUAGES.md)). They are starting amounts the wearer changes. Labels speak the
app language.

## To do before it ships

1. `xcodegen generate` (one new iOS file), build iOS and macOS, `./gradlew compileFullDebugKotlin`, then
   `Tools/local-tests.sh`. **No screen of this change was compiled or seen**: it was written on Linux without Xcode or
   the Android SDK. Since then the Android app compiled with it; what holds now: [`NINE_ADDITIONS.md`](NINE_ADDITIONS.md).
2. Photo round, both phones: search "ei", "milch", "brokkoli gekocht"; portion choices of an egg and of toast; type
   "2 Eier, 150 g Reis und Butter", add it to the cart, change an amount, log it.
3. Look at the length of the household choices on a small phone and with large text.
4. Read the new strings in every language with a native eye.
5. Release notes: faster search, household amounts, typed meals.

## What could follow

In order of use for the effort. Each needs the owner's yes; none is started.

1. **Usual foods by meal.** Recents sorted by what is eaten at this hour, instead of only by date.
2. **Own household amounts.** "My bowl = 320 g" kept per food; the place is the own food's serving list.
3. **Repeats on weekdays.** A shake every training day, offered for one tap and never logged unasked, because an
   entry nobody ate would spoil the burn from food and weight. "As usual" covers the daily case today.
4. **Turn a day's entries into a recipe, and a recipe entry back into its foods.**
5. **Dictation.** The keyboard's microphone already types into the search field and `FoodPhrase` reads it. An own button
   would only be shorter.
6. **More everyday foods.** A line in `FoodEveryday.table`; `testEveryListedFoodIsInTheBundledTable` checks the code.

Foods by nutrient stood here too; the owner asked for it on 2026-12-26, see [`NINE_ADDITIONS.md`](NINE_ADDITIONS.md).

## Where the comparison comes from

The feature comparison uses public knowledge of these apps, and for Cronometer 4.60.9 the names of its functions as
shown in its own interface text. No code, data, wording or picture of any of them was taken.
