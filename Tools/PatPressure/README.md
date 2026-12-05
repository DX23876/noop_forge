# PAT → blood-pressure feasibility (offline, pure standard library)

Research instrumentation, not an app detector, a medical measurement or a diagnostic classifier.
**Analysis migration required: no** — no production formula, stored value or source selection changes.

This tool answers one question before anyone writes app code: **does pulse arrival time (PAT) track
*your* blood pressure**, measured against a cuff you own? It deliberately does not recompute PAT.
`Tools/EcgPpgReference/reference.py` already emits, per contiguous segment, the median
ECG-R-peak → optical-pulse offset as `slots.<A|B>.<50|25>.<foot|slope|peak>.lag_median_ms` — that
offset *is* the PAT. You tag each segment with a cuff reading; this tool does the honest validation.

PAT is pulse **arrival** time, not isolated vascular transit time: it folds in the pre-ejection
period, which a single wrist sensor cannot separate. Every number here is a per-user,
recalibration-bound, **non-diagnostic** estimate, and a single-user single-method result is **not**
clinical validation.

## Run locally

Python 3.12+ , standard library only (no numpy/scipy):

```sh
python3 Tools/PatPressure/run_tests.py            # the gated synthetic suite (15 tests)
python3 Tools/PatPressure/patbp.py pat.csv cuff.csv --target systolic > /path/outside/repo/report.json
```

### Inputs (CSV, header row required)

| file | columns |
|---|---|
| `pat.csv`  | `t_unix, pat_ms` ( `, session, n_beats, pat_sd_ms, arm_cm` optional ) |
| `cuff.csv` | `t_unix, systolic, diastolic` ( `, session` optional ) |

`t_unix` is the strap/phone Unix second at the centre of the capture segment / cuff reading.
`session` groups a sitting; default is the UTC calendar day, so each day is a separate held-out
fold. Everything else is optional context.

**Privacy:** real `pat.csv` / `cuff.csv` and any report are private health data. Keep them **outside
git**. This directory ships no fixtures; the tests build synthetic data only.

## What the report tells you

- **`validation`** — leave-one-session-out (never a within-session random split; beats in one
  sitting are autocorrelated and would flatter the error):
  - `tracking_slope` — predicted-vs-true slope on held-out days. ≈1 means the estimate moves *with*
    real BP; ≈0 means it reports a near-constant number regardless (the #194 failure).
  - `mae_mmhg`, `rmse_mmhg`, and **`binned_mae`** across BP bins, so an estimator that only works
    near the calibration point cannot hide inside one overall number.
  - `bland_altman` — bias, 95% limits of agreement, and a proportional-bias slope.
- **`shuffle_control`** — breaks the real PAT↔BP correspondence and re-runs. A pipeline reading a
  real signal sees its tracking slope collapse toward zero here; if it stays high, the method is
  fitting structure that is not the physiological link.
- **`range_guard`** — warns when the reference BP barely moved across the captures. No error number
  from a stable range means anything (the #194 trap: matching once is not validation).
- **`verdict`** — deliberately conservative: `tracks_on_this_user_experimental_only`,
  `does_not_track`, `range_too_narrow_recapture`, or `inconclusive`.

## The estimation model

`patbp.py` also exposes the single-shot calibration model (`fit_model` / `estimate`): a per-user
affine fit `systolic = a + b·(1000/PAT)` with a confidence score and an explicit refusal path — it
**refuses rather than fabricates** when the calibration is too small, too flat, stale, or the live
PAT is out of the calibrated range. This is the reference twin of `swift/PatPressureModel.swift`;
keep the two byte-identical (the Swift oracle in `swift/main.swift` carries values generated here).

## Swift twin

`swift/PatPressureModel.swift` is the pure, Foundation-only twin of the estimation model, compiled
**standalone** (not part of any shipped app or package target):

```sh
Tools/PatPressure/swift/build.sh        # swiftc -O … && ./patbp_oracle  (needs a Swift toolchain)
```

The oracle literals in `main.swift` were generated from `patbp.py`. Regenerate them (the command is
in `main.swift`) if the model changes, and re-run on a machine with Swift — the model is unverified
on the Apple side until a toolchain has compiled and run it.

## Not in scope here

The signal-processing that extracts PAT from raw frames (Butterworth filtering, beat detection,
tangent-foot fiducials) lives in `Tools/EcgPpgReference/` and stays there until hardware validation;
porting that to Swift is a later, validation-gated step. See
[`docs/fork/research/pat-bp-feasibility.md`](../../docs/fork/research/pat-bp-feasibility.md) for the
capture protocol, the architecture, and the scope/safety boundary.
