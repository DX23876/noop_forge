# Interval replay

This experiment is off in production. Analysis migration required? No. The shipping calculation and recipe stay unchanged. Run the experiment in package tests or an offline harness on a copy of the database only. An enabled build must never use the live store. A release change would require independent validation, a recipe decision and a rebuild review.

## Reproduce with synthetic input

Run from the repository root.

```sh
swift test --package-path Packages/StrandAnalytics
swift test --package-path Packages/StrandAnalytics -Xswiftc -DFORGE_INTERVAL_REPLAY --filter 'IntervalEvidenceTests|ReviewGuardTests'
swift test --package-path Packages/StrandCore -Xswiftc -DFORGE_INTERVAL_REPLAY --filter DayCycleWorkerTests
```

## What the tests can establish

- A late lock can cap a phone-use window at an hour. Ten uninterrupted minutes of strap sleep can release the override. A new unlock interrupts confirmation. Missing seconds cannot supply confirmation.
- A sustained awake span can displace overlapping light sleep. Deep and REM segments stay intact. The median sleeping heart rate is a diagnostic only.
- A vigorous interval followed by apparent walking needs an overlapping raw bout before the prompts can combine. A prior answer blocks the merge. Three sustained efforts with intervening drops can suggest HIIT. This never logs the activity without confirmation.
- The nap helper requires explicit band input. Production callers still use the usual detector. A provisional cardiac baseline is downweighted only in replay.
- A partial night ending at midnight must not replace the fuller next-day interval. Preserve manual edits.

## What remains unknown

Synthetic cases test behavior. They cannot establish accuracy. Before considering a default change, follow [the validation protocol](../VALIDATION_PROTOCOL.md) on independent nights. Record total and per-stage signed error and absolute error in minutes. For workouts, use independently logged sessions and report missed sessions and false suggestions separately. A second wrist sensor cannot establish ground truth for sleep stages. No contributor database, tokens, device identifiers or per-night traces belong in this repository.

## Public evaluation · 2026-12-26

See the [frozen plan](interval-evaluation-plan.md). The two tests below are opt-in. They use no app database. Run from the repository root in a POSIX shell with Python 3.10+, Swift, curl and unzip. Use a new temporary directory each time. Keep the recordings and intermediate files outside the checkout.

```sh
set -eu
data=$(mktemp -d)
base=https://physionet.org/static/published-projects
curl -fL "$base/sleep-accel/motion-and-heart-rate-from-a-wrist-worn-wearable-and-labeled-sleep-from-polysomnography-1.0.0.zip" -o "$data/sleep.zip"
curl -fL "$base/wearable-device-dataset/wearable-device-dataset-from-induced-stress-and-structured-exercise-sessions-1.0.0.zip" -o "$data/bike.zip"
curl -fL 'https://archive.ics.uci.edu/static/public/231/pamap2+physical+activity+monitoring.zip' -o "$data/pam.zip"
unzip -q "$data/sleep.zip" -d "$data"
unzip -q "$data/pam.zip" PAMAP2_Dataset.zip -d "$data"
export SLEEP_ACCEL_ROOT="$data" PUBLIC_PREDICTIONS="$data/default.bin" PUBLIC_INTERVALS="$data/exercise.json"
python3 Tools/ActivityBench/prepare_public_replay.py "$data/bike.zip" "$data/PAMAP2_Dataset.zip" "$PUBLIC_INTERVALS"
swift test -c release --package-path Tools/SleepPSG --filter PublicReplayTests
swift test -c release --package-path Tools/SleepPSG -Xswiftc -DFORGE_INTERVAL_REPLAY --filter PublicReplayTests
swift test --package-path Tools/ActivityBench --filter PublicIntervalTests
swift test --package-path Tools/ActivityBench -Xswiftc -DFORGE_INTERVAL_REPLAY --filter PublicIntervalTests
```

Read the lines starting with `PUBLIC`. The sleep fields are count, signed mean error and mean absolute error in minutes. The activity counters count recordings with at least one event. Pattern counts use maximum heart rates of 170, 190 and 210 bpm in that order. Both builds can call the isolated helper. Only the experimental build enables its use in proposal review.

### Sources

- Walch O. (2019), [sleep-accel 1.0.0](https://doi.org/10.13026/hmhs-py35), PhysioNet, ODC-By 1.0. Apple Watch motion and pulse with independent human sleep lab scores. See the [SleepPSG reader notes](../../Tools/SleepPSG/README.md) for mapping and attribution.
- Hongn A., Bosch F., Prado L. and Bonomini P. (2025), [Wearable Device Dataset from Induced Stress and Structured Exercise Sessions 1.0.0](https://doi.org/10.13026/zzf8-xv61), PhysioNet, ODC-By 1.0. Use the exercise protocols only. Align E4 accelerometer and HR by file start time. Average each full second of 32 Hz acceleration and divide by 64 to express it in g. Round 1 Hz HR to whole bpm. Require 30 observed seconds for a candidate minute, as in the app.
- Reiss A. (2012), [PAMAP2 Physical Activity Monitoring](https://doi.org/10.24432/C5NW2H), UCI Machine Learning Repository, CC BY 4.0. Use only the Protocol recordings. Average valid HR observations in one-second buckets from each bout’s start. Missing observations do not count toward effort.

### Sleep results

All 31 nights passed the loader. Default and replay agreed on every scored epoch. Both matched the human four-class label on 16,535 of 26,773 epochs (61.76%). The table applies to both builds. Positive errors mean more minutes or a later edge than the lab. Errors are means across nights. The four-class comparison pools scored epochs, ignoring unscored labels. V3 detected sessions using the existing Edges window and its fixed clock origin. No session overlap was required for inclusion. Outside detected sleep the prediction is wake.

| Quantity | Mean signed error (min) | Mean absolute error (min) |
| --- | ---: | ---: |
| Total sleep | +22.16 | 23.35 |
| Light (N1 and N2) | +4.77 | 38.97 |
| Deep (N3) | +1.10 | 29.39 |
| REM | +16.29 | 30.65 |
| Wake | −22.16 | 23.35 |
| First sleep | −9.85 | 9.85 |
| Last sleep | +3.73 | 4.34 |

A small signed deep-sleep error hides large errors on individual nights. These recordings lack the strap’s sleep-state stream, phone-use events and beat intervals. The public run checks the missing-input behavior. It cannot establish whether releasing a phone override, recovering a leading fragment or correcting light sleep from an “up” state helps. It also does not test the daily store, nap, midnight-selection or recovery changes.

### Workout results

Each row counts recordings that met the standalone `intervalPattern` rule. The study assigned the protocol independently of the recorded HR. These are known session windows. A flag on a graded ride or a walk is a false positive for this task. The maximum HR assumptions are fixed inputs, not measured personal maxima.

| Protocol | Recordings | 170 bpm | 190 bpm (primary) | 210 bpm |
| --- | ---: | ---: | ---: | ---: |
| Sprint S, 3 × 30 s | 16 | 0 | 0 | 0 |
| Sprint f, 4 × 45 s | 13 | 0 | 0 | 0 |
| Graded S | 14 | 0 | 0 | 0 |
| Graded f | 13 | 2 | 1 | 0 |
| Walking | 7 | 0 | 0 | 0 |
| Nordic walking | 6 | 0 | 0 | 0 |

The primary rule missed 29/29 sprint sessions and fired on 1/27 graded sessions (3.7%) and 0/13 walks. One walk and one Nordic walk were too short for the planned test. These short controls give the detector few chances to fire. Some participants contributed to multiple protocols. The counts are descriptive, with no population or per-person accuracy claim.

A trigger needs three efforts, each with two consecutive 30 s HR bins at or above 85% of maximum, separated by drops of at least 20 bpm. The prescribed sprints are shorter than those 60 s windows. Prescribed power and wrist HR need not rise and fall together. This result argues against using the current rule as a general sprint detector. A new test on longer independently timed intervals would be needed before changing thresholds.

**Detector versus suggestion.** At max 190 and rest 60 bpm the raw workout detector returned at least one bout on 1/29 sprint recordings by default and 2/29 with replay. Both runs detected bouts on 3/27 graded rides. These are session counts, not matches to individual sprints.

Both builds generated at least one activity candidate on 5/29 sprint sessions and 10/27 graded sessions. Neither generated a first-choice HIIT suggestion. The E4 data has no strap step or locomotion classes, so **0/56** recordings supplied the required adjacent heart-rate and walking candidates. The merge rule had no opportunity to operate. The false positive in the standalone test was therefore never a prompt. The walking check exercised only the HR helper. No claims about workout boundaries or free-living prompt accuracy follow from these tests.
