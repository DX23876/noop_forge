# Where the work stands

Updated at every checkpoint (rules: [`AGENT_RULES.md`](AGENT_RULES.md), "Living state"). Newest facts only;
history lives in git and in [`decisions.md`](decisions.md).

Last updated: 2026-12-06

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
| 1 | Merge the open fixes (live heart-rate banner, Android 45 s re-ask, crash report and Health Connect brake, large heap, Aura import, Apple Health steps and disconnect, Imperial units check, whole-day heart card check) and review PR #92 | open |
| 2 | Core findings from the 2026-11-30 search (confirmed, plausible with real effect, all import crashes, #84) | open |
| 3 | iOS redesign finish: Trends, Journal, Today, Goals, You page strap runtime, heart duplicates, Yesterday sheet, Apple Health page | open |
| T | App copy since 13.0.0 plus `COPY_GUIDE.md` | open |
| C1 | iOS simulator build on real data, photo round | open |
| 4 | Android to the same state, route extra and `Tools/parity_shots.sh`, one comparison round | open |
| C2 | Second photo round on both platforms | open |
| 5 | GitHub answers (drafts, posted on the owner's yes), suggestions, Inbox app idea | open |
| D | Documentation layout | open |
| C3 | `Tools/local-tests.sh`, gates, release notes, push, CI | open |

## Checked and not checked

- Not checkable here: anything on a real strap (live heart rate, reconnects, alarms) and on Android
  devices. The owner has no Android device; testers confirm.
- Red on the working branch before Package T: `Tools/test_singular_blind_strings.py` (Android 39 of 37 allowed,
  Apple 121 of 119: new strings put a count beside a plural noun with no singular). Fixed in Package T.
- App-target Swift is compiled locally only (newer Xcode than the workflows pin), see `AGENT_RULES.md`.
