# Where the work stands

Updated at every checkpoint (rules: [`AGENT_RULES.md`](AGENT_RULES.md), "Living state"). Newest facts only;
history lives in git and in [`decisions.md`](decisions.md).

Last updated: 2026-12-09

## Release

- Shipped: **13.0.0** (`v13.0.0-dx`), analysis recipe AI-39.
- In progress: **13.1.0**, not released. It ships only on the owner's word.
- Analysis recipe on `main`: **AI-40** (`b0df330b2`), unreleased. Every 13.1 analysis change rides on AI-40;
  no further bump before 13.1 ships.

## Working branch

`feature/ui-night-polish` (worktree `.claude/worktrees/data-sources`) is the one 13.1 branch. Everything for
13.1 is merged here, tested once with `Tools/local-tests.sh` and pushed to `origin/main` in one go.

## Packages for 13.1

| Package | What | State |
|---|---|---|
| 0 | Save unsaved work, free disk space | done 2026-12-06 |
| R | Working rules, model choice, platform parity gate, autonomy table, this file | done 2026-12-06 |
| 1 | Merge the open fixes (live heart-rate banner, Android 45 s re-ask, crash report and Health Connect brake, large heap, sibling-app backup import, Apple Health steps and disconnect, Imperial units check, whole-day heart card check) and review PR #92 | done 2026-12-06 (PR #92 merged with rome6's commit) |
| 2 | Core findings from the 2026-11-30 search (confirmed, plausible with real effect, all import crashes); #84 answered as a proposal instead | done 2026-12-06: a, b and c merged (40 fixes, migration v98); #14 sleep window reclip landed later with its Kotlin twin and oracle, plus the 4.0 NaN gravity and the 2^53 bridge integers |
| 3 | iOS redesign finish: Journal, You page strap runtime, heart duplicates, Apple Health page | done on iOS 2026-12-06 except the ten You page pictures (owner delivers); Trends, Goals, Today and Yesterday gaps are Android-side, see package 4 |
| T | App copy since 13.0.0 plus `COPY_GUIDE.md` | done 2026-12-06: guide, plural gate green, copy fixes, journal strings in nine languages |
| C1 | iOS simulator build on real data, photo round | done 2026-12-06 on the 11-28 store: You page tiles opened nothing, Trends lead line disagreed, Apple Health decimals and German zip wording, vitals headline hyphenation; all fixed (98482df5d), second look in C2 |
| 4 | Android to the same state: journal head, Health Connect disconnect, You page ring and runtime, Trends summary through the core (JNI), Goals series tiles, week columns and period detail, Yesterday sheet, Today caption and glass; route extra and `Tools/parity_shots.sh`, one comparison round | open |
| C2 | Second photo round on both platforms | open |
| 5 | GitHub answers (drafts, posted on the owner's yes), suggestions, Inbox app idea | open |
| D | Documentation layout | open |
| C3 | `Tools/local-tests.sh`, gates, release notes, push, CI | open |

## Since the last checkpoint (2026-12-07)

- Today's tiles share one kit on both platforms (`ForgeTileKit`); Momentum is a stack of cards with a check
  mark, swiped away to hide, no fold-out. Photographed on iOS only; the Android photo round is still open.
- The Apple Watch app (`claude/great-hypatia-84o579`) is merged with its build fixes (`e6bcb02eb`).
- The Updates inbox lists only detected activities that still wait for an answer, each with an X for "not
  training" (core rule `ActivitySuggestions.inbox`, both platforms).
- On the owner's iPhone: Debug 13.1.0 (335) from `e6bcb02eb`, WITHOUT the watch app. Xcode has no signed-in
  account, so no profile exists for the watch targets; the owner signs in under Xcode › Settings › Accounts,
  then the device build includes the watch. The two profiles that exist expire 2026-12-13.
- Not merged on purpose: `feature/training-load-instruments` (colours rejected). Worktrees `core-fix-a`, `-b`,
  `-c` belong to package 2's sessions; check before removing them.
- Open owner question: should Momentum messages land in the inbox when the Momentum tile is not on Today?

## Stress v2 (proposal, not part of 13.1)

- [`STRESS_PLAN.md`](STRESS_PLAN.md) (German): findings on today's stress (day-relative default reads 57 % of
  waking hours high, motion gate misses slow walking, eleven double readouts, Android dashboards show Effort as
  Stress), the evidence, a 5-minute core scorer with recovery states, the page design and packages P0 to P4.
  Mockup: [`design/mockup-stress.html`](design/mockup-stress.html).
- [`Tools/StressBench`](../../Tools/StressBench/README.md) measures today's scorer and the candidate on two PhysioNet
  datasets (data git-ignored, `fetch.sh`). Nothing in the app or the core changed.
- Branch `claude/practical-allen-32lq19`. Waits on the owner's decisions D1 to D7 (plan §8); P0 needs none of
  them and no recipe bump.

## Translations and test coverage (implemented on the branch, not on `main`)

- [`I18N_CI_PLAN.md`](I18N_CI_PLAN.md) (German), §0 has the implementation state. Branch
  `claude/practical-allen-32lq19`, commits `6d85e1b` to `b6f4831`. Owner decisions E1 to E7
  taken as recommended, except E2 (score names stay English by default) and E3 (the Android screens job starts
  dispatch-only).
- Now in place: a test inventory gate (`Tools/test_inventory.py`, [`TEST_MATRIX.md`](TEST_MATRIX.md)); `NoopCoreJNI`
  in the package matrix; `local-tests.sh` runs dependents and the iOS tests; `pre-push` refuses a push to `main`
  while CI is missing, running or red, and a skip needs a `Local-tests: skipped (<reason>)` or
  `Main-CI: overridden (<reason>)` trailer; the core packages run on Linux (`core-linux.yml`, 8151 tests, 0
  failures); the i18n gate checks every key in every offered language, the core included; the backlog is 0;
  Android lint checks translations in CI; debug Android builds offer the pseudo-locale `en-XA`; 140 pages have
  route IDs for the scrolling capture, the screen text scan and `/screen-review`.
- Fixed on the way: on Android the goal settings (limits, rest days, motivation, step goal) were written to the
  core's UserDefaults while the goal code reads the goal image, so they did nothing. Introduced 2026-12-06
  (`29f0d5c`), never released; fixed in `b6f4831`. The goal keys now live in the image only; earlier values move there once.
  Still open (older): Android Momentum takes the step goal from the daily step goal action only, while Apple's also
  reads the Settings step goal.
- Not verified here: every Apple build and test, `NOOPiOSUITests` (never compiled), an APK with the Swift core,
  emulator and devices, the new workflows on GitHub. Before `main`: one `Tools/local-tests.sh` run on the Mac (the
  stamp format changed, an old stamp no longer counts).
- Owner to-dos: review the German translations; the Watch and complications name the scores
  "Ladung/Anstrengung/Ruhe" against E2; the score-name switch works in German only.

## Checked and not checked

- Not checkable here: anything on a real strap (live heart rate, reconnects, alarms) and on Android
  devices. The owner has no Android device; testers confirm.
- `Tools/test_singular_blind_strings.py` and `i18n_audit --ci origin/main` green (2ead81d36).
- Parity debt (`check_platform_parity.py --debt --since origin/main`): Health Connect disconnect, You page ring
  and runtime, journal head. Closed in package 4.
- App-target Swift is compiled locally only (newer Xcode than the workflows pin), see `AGENT_RULES.md`.

## Open decisions for the owner

- Imported rows already read wrong (decimal comma, kJ energy, day-first dates) stay wrong until the file is
  imported again; there is no repair.
- A rep or rest range in a program sheet is stored as its lower bound; the upper bound or the middle is a
  one-line change.
- The volume summary counts a per-implement dumbbell weight once. Kept: a set stores the weight per implement
  but not how many implements were used, so doubling would be wrong for every one-arm movement.
- Re-importing a lift program clears secondary muscles set by hand, as it already overwrites the primary.
- After an Android restore every history ack is held until the app restarts, as on iOS.
- Diet plans already moved to the v10 energy model are not repaired by the burn model fix; a typed average heart
  rate that an earlier rescore overwrote is lost.
- The strength and cardio week summaries, muscle stimulus and the training history always start the week on
  Monday, while the plan, the weekly tonnes and the activity grid follow the week-start setting. Following the
  setting everywhere touches about fifteen places, the week navigation included.
