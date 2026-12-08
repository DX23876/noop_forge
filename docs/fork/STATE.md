# Where the work stands

Updated at every checkpoint (rules: [`AGENT_RULES.md`](AGENT_RULES.md), "Living state"). Newest facts only;
history lives in git and in [`decisions.md`](decisions.md).

Last updated: 2026-12-08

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

## Messages page (2026-12-08, not merged)

- Plan: `backlog/plans/NACHRICHTENSEITE_PLAN.md` (owner chose A, then B, then C; at most 3 notifications a day,
  urgent ones once a day per kind outside the three, information never as a notification).
- Step A is built on `feature/message-inbox` (worktree `.claude/worktrees/coach-chat`), local commit only:
  one message list in the core (`AppMessages.swift`, ops `messages.*`), the strap battery alerts on both
  platforms through it and the shared day budget (`appMessage`, `urgentMessage`), words without the brand and
  with the figure, "fully charged" on the page only, a Messages section on the bell page of both apps.
  B1 is built too (`MissingNightRule`, `MissingNightRead`, op `messages.nightCheck`): two hours past the usual
  wake time with no night, one urgent "last night is missing" a day; two or more nights in a row, one "strap not
  worn?" for the whole gap; both withdrawn once a night arrives. Asked from the stale-battery wakes, the return
  to the app (iOS) and the Today refresh (Android); never in a demo. Not yet checked against a real strap log
  (plan assumption 3). B2 is built too (`BodySignalRule`, read by `AppModel.applyBodySignals` and by the
  `health.illness` op for Android): a resting heart rate above the usual on 3 of the last 4 nights or a skin
  temperature above it on the last 2, one at a time with a shared 7-day pause, silent while the illness heads-up
  is raised, in the second half of a known cycle and without a trusted baseline; only while the illness watch is
  on. The illness heads-up itself now goes through the list as an urgent message (own channel and "not a
  diagnosis" note kept). B3 is built too (`SleepDebtRule`, `SleepDebtRead`, op `messages.sleepDebtCheck`):
  the Sleep tab's own debt estimate grown on 3 nights in a row, by 30 min or more, to 1:30 h or more, the newest
  night today or yesterday; one message per run, leading to the Sleep tab, withdrawn when the run ends; a
  notification at most once a week, held for 20:00. Asked with the missing-night check. B4 is built too, page
  notes only and never a notification: a long-term waypoint passed (`GoalEventPlan.pageMarks`, its own ledger
  `messages.goalMarks`, so it lands whether or not goal notifications are on; Android op `messages.goalMarks`),
  a run of recorded days reaching 7, 14, 30, 60 or 100 (`DayStreakRule`, `DayStreakRead`, op
  `messages.streakCheck`, counted as the goals page counts its streak) and a new best recorded split after a
  workout (iPhone only: Android has no personal-best computation yet). The inactivity and smart alarm notes, goal events and goal waypoints all land on the page now
  (Android too), grouped as new, this week and older, each marked App or Coach, with a notification switch per topic.
  B5 is built: the weekly review on the first day of the week (`WeekRecapRule`, `WeekRecapRead`, op
  `messages.weekRecap`), sleep, Charge and steps against the week before, on the page and as a 09:00 notification only
  when the wearer switches it on. C is built (`Strand/AI/CoachMessages.swift`, shared with Android, ops
  `coach.messages.compose`, `.open`, `.answer`): at most one coach message a day and five a week, worded by the cheap
  model from an evidence pack and dropped when a figure does not check out (`ForgeNoteFigures`). A question about an
  injury mentioned five to ten days ago (once per fact), a journal pattern newly clear over 90 days ("went together"),
  a smaller plan after a setback (the only coach message that may notify, with Adjust plan and Not now). Tapping one
  opens a new chat that starts with it and what it rests on; a thumbs down says "comes too often" (longer gap, twice
  mutes the kind) or "not right" (sets the fact aside in memory, the pattern never returns). Not checked on real data
  or a device; no model call was made in a test. The coach chat restyle sits on `feature/coach-chat` (iOS only,
  Android follow-up).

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
