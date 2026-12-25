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
