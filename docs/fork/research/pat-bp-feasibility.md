# Cuffless blood pressure from pulse arrival time — feasibility, capture and placement

Status: offline research planning + tooling, 2026-12-05. No private recordings, measurements or
derived reports are stored in this document or the tool it describes.
**Analysis migration required: no** — instrumentation, documentation and offline validation tooling
only; no production scoring formula, stored derived value, source precedence or cache invalidation
changes. A future *shipped* estimator would be reassessed against the rules in
[`AGENT_RULES.md`](../AGENT_RULES.md) at that point.

## The question, honestly framed

A WHOOP MG computes a "Blood Pressure Insights" estimate; the owner of an MG and reference cuffs
wants an **open-source, on-device, explicitly non-diagnostic** reimplementation. That is legitimate
and in the clean-room spirit of this project. Three facts set the real shape of the work:

1. **Blood pressure is not a readable field.** [`docs/WHOOP5_OPTICAL_EXPERIMENT.md`](../../WHOOP5_OPTICAL_EXPERIMENT.md)
   states it directly: *"Blood pressure remains a separate modeling and clinical-validation problem;
   it is not expected to be a hidden scalar in this record."* There is nothing to "unlock" in
   firmware — there is a model to build from raw signals. Modifying firmware is both unnecessary and
   counterproductive: all required signals are already captured passively over BLE, and altered
   firmware is a documented confounder (it changes the very signal characteristics being modelled).

2. **The MG uniquely gives the right primitive: pulse arrival time (PAT).** PAT is the delay from
   the ECG R-peak to the arrival of the pulse at the wrist. Cuffless BP is classically estimated
   from PAT / pulse transit time. Only the MG carries the ECG-conductive clasp
   ([`Whoop5Variant.swift`](../../../Packages/WhoopProtocol/Sources/WhoopProtocol/Whoop5Variant.swift),
   whose own doc names the future `BP` capability gate), so only the MG provides both fiducials:
   ECG (R16/R17) and optical pulse (R20).

3. **PAT is arrival, not transit.** Per Yuda et al. 2020 (cited in
   [`ecg-ppg-reference.md`](ecg-ppg-reference.md)), the R-to-pulse-foot delay includes the
   pre-ejection period plus vascular propagation. A single wrist site cannot separate the cardiac
   component from the vascular one, so PAT→BP conflates stiffness with ejection timing. Even WHOOP's
   own feature is cuff-calibrated and non-diagnostic for this reason. Realistic ceiling: a per-user,
   recalibration-bound trend estimate — **not** a cuff replacement.

## What already exists in the tree

- **PAT falls out of the existing offline tool.** `Tools/EcgPpgReference/reference.py` detects ECG
  R-peaks (`ecg_beats`) and optical fiducials (`optical_beats`: `foot`/`slope`/`peak` and the
  derivative-threshold variants), then in `compare()` fits a single constant latency in a predeclared
  50–650 ms band and matches beats 1:1. That per-beat offset *is* PAT; it is already reported per
  segment/fiducial/slot/rate as `slots.<A|B>.<50|25>.<foot|slope|peak>.lag_median_ms`. A feasibility
  pass needs **no new signal code** — tag each segment's `lag_median_ms` with a cuff reading.
- **Decoders exist:** `Whoop5Ecg`, `Whoop5EcgReading`, `Whoop5RawOptical` in `WhoopProtocol`.
- **The instrumentation precedent is `PpgHr`** (`WhoopProtocol/PpgHr.swift`): a pure estimator that
  computes a candidate, stores it *beside* the measured value, refuses to fabricate below a
  confidence floor, and is wired to **no** downstream gate. A BP candidate copies this shape exactly.
- **A durable raw-reference store is already specified** (not built) in
  [`ecg-ppg-reference.md`](ecg-ppg-reference.md) §"Proposed durable reference capture": preserve
  CRC-valid R16/R17/R20 frames with provenance *before* acknowledging offload. That is the
  prerequisite data layer.
- **The scope boundary already covers this.** [`SCOPE.md`](../../SCOPE.md) puts
  diagnostic-style alerts out of scope (#752) but local, default-off, non-diagnostic instrumentation
  *in* scope, mirroring the physiological-signal rule in [`AGENTS.md`](../../../AGENTS.md): an
  unproven derivation lands as instrumentation, never a shipped default, and never feeds a gate.

## (a) Capture & validation protocol

The governing rule is #194: a method that matches once on a stable range is not validated; it must
track a **varying** input, and must *not* "track" when the target did not move. Design the capture so
blood pressure actually moves, with the cuff as ground truth.

**Per measurement point**
- 60–90 s seated and still, hand on the ECG clasp (R16/R17 recording), wrist optical active.
- Cuff on the **other** arm; one reading immediately before and one after the window, averaged
  (inflating the measured arm would disturb the PPG).
- Record: strap-second timestamp, **arm height / position** (a large hydrostatic PAT confounder),
  posture, and cuff systolic/diastolic.

**Move BP across a wide range, over several days**
- rest → immediately post-exercise → recovery ramp (BP decays, yielding a continuum); supine vs
  standing; morning vs evening; after caffeine. A cold-pressor raises BP but also changes peripheral
  perfusion (a PPG confound) — note it, don't treat it as a clean point.
- Target **≥ 40–60 paired points**, the range genuinely spread (e.g. ~100–150 systolic), across
  **≥ several days / ≥ a few sessions**. 50 points all at resting 120/80 prove nothing.

**Validation standard** (implemented in `Tools/PatPressure`, below)
- Fit per-user; validate **leave-one-session-out**, never a within-session random split
  (intra-session autocorrelation flatters the error).
- Report whether the estimate **tracks** when BP moves (predicted-vs-true slope ≈ 1, not flat), MAE
  **across the range** (binned), Bland–Altman with a proportional-bias check.
- **Negative controls:** a shuffle control (break PAT↔BP correspondence → tracking must collapse);
  a range guard (refuse to interpret a too-narrow BP span).
- Compare fiducials (`foot`/`slope`/`peak`), slots A/B, 50 vs 25 Hz.
- **Recalibration drift:** does yesterday's fit still hold today? This is the known weak point of
  cuffless PAT BP; measure it explicitly.

## (b) The offline feasibility tool

[`Tools/PatPressure`](../../../Tools/PatPressure/) — pure standard library (no numpy/scipy), so it
runs anywhere and is self-contained (its own gated test roster; it does not touch the
`EcgPpgReference` suite). It consumes a `pat.csv` (segment PATs, e.g. the `lag_median_ms` values) and
a `cuff.csv`, pairs them by time, and produces the leave-one-session-out report, shuffle control,
range guard and a conservative one-line verdict. It also carries the single-shot calibration model
(`fit_model` / `estimate`) with confidence + an explicit refusal path, the reference twin of the
Swift model below. Reports and real captures are private health data — keep them outside git.

## (c) Where a proven estimator would dock

Following the `PpgHr` precedent, never replacing an incumbent and never feeding a gate:

1. **Decode / preserve** — build the specified durable raw-reference store (R16/R17 + R20, CRC-valid,
   with provenance, committed before offload ack). Prerequisite.
2. **Feature extraction** — a pure Swift twin of the Python fiducial/PAT extraction (filtering, beat
   detection, tangent-foot). This is the larger, **hardware-validation-gated** step; it stays in the
   offline Python reference until a captured-data comparison is done, and any Swift port is guarded by
   an oracle test against that reference (the project's byte-identical-by-oracle rule).
3. **Calibration model** — a pure Experimental engine in `StrandAnalytics` (e.g.
   `PatPressureCandidate`), holding the per-user cuff calibration and emitting an estimate **with
   confidence and staleness**, stored beside the incumbent, consumed by no scoring path. The arithmetic
   layer is already prototyped and twinned: `Tools/PatPressure/patbp.py` ↔
   `Tools/PatPressure/swift/PatPressureModel.swift`.
4. **Surface** — MG-gated via `Whoop5Variant.isMG` (the capability gate the code already anticipates),
   as default-off Test Centre instrumentation (a new disabled-by-default emitter; `TestDomain` is the
   mechanism) and/or a default-off Experimental display mirroring `Spo2Display`, with explicit
   non-diagnostic wording. Never an alert, never "possible hypertension", never a downstream gate.
5. **Analysis recipe** — as long as it is Experimental instrumentation stored beside the incumbent
   and consumed by no scoring (like `EcgAnalysis`, recomputed transiently), it is
   `Analysis migration required: no`. That is a decision to record in [`decisions.md`](../decisions.md)
   when the feature is proposed, not a foregone conclusion.

## Scope & safety invariants

Offline, on-device, anonymous, **not a medical device**. Per-user calibration only; non-diagnostic
wording throughout; MG-gated; default-off; stored beside the incumbent; wired to no gate. All
captures and reports are private health data kept outside git; CI uses synthetic signals only. The
method is PAT-based and will conflate pre-ejection with vascular timing; state that plainly wherever
a number is shown.

## Open questions

- Which fiducial (`foot` vs `slope`) gives the most BP-stable PAT on real MG captures?
- How fast does the per-user fit drift — hours, days? What recalibration cadence keeps MAE bounded?
- Does adding arm-height / posture as a covariate materially reduce error?
- Is a second timing reference ever available (it is not on one wrist), or is PAT the ceiling?

## Literature

See [`ecg-ppg-reference.md`](ecg-ppg-reference.md) for the primary citations already in the tree:
Charlton et al. 2022 (PPG beat detection depends strongly on activity; test many conditions),
Peralta et al. 2019 (pulse fiducials are not interchangeable), Yuda et al. 2020 (R-to-pulse-foot is
pulse *arrival* time, including pre-ejection), Choi & Shin 2017 (downsampled-rate caveats).
