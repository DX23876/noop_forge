# NOOP's night math beside Oura's (2026-12-10)

open_oura (MIT, `ef5d6c3ac`) ports several of the Oura app's on-device algorithms to Rust
(`crates/oura-analysis/src/ported/`). Those that need no Oura model were run beside NOOP's own code on the
same inputs: the owner's strap nights from the standing data copy (2026-11-28), WHOOP 5.0 and MG, 58 main
nights from 2026-09-18 to 2026-11-28 where the store holds exactly one R-R path per night (earlier nights
carry two interleaved paths and were left out rather than untangled a second way). The harnesses ran
outside the repository; per-night values stay with the data copy, only differences are recorded here.

## Method

- **R-R cleaning.** Oura: `correct_ibis` (7-beat median and variance test, 30 to 150 bpm, interpolation of
  rejected runs). NOOP: `HRVAnalyzer.cleanRRGapAware` (300 to 2000 ms range, Malik 20 % ectopic test over
  two neighbours each side). Both see the same beats with the same reconstructed beat times, cut into the
  same 5-minute windows; RMSSD per window (at least 30 successive pairs, never across a dropped beat), the
  night is the mean of its windows.
- **Nightly skin temperature.** Oura: `nightly_temperature` (7-sample median, 30-sample windows with less
  than 2.5 °C range, the second-highest window maximum) over 30-second means of the strap's samples inside
  the night. NOOP: the stored `dailyMetric.skinTempC` (mean of worn samples in the night).
- **Temperature deviation.** Oura: the nightly value minus its ported asymmetric baseline EMA
  (`Baseline::update`, seeded with the first night). NOOP: the stored `skinTempDevC`.

## Results (Oura minus NOOP)

| Measure | Nights | Median | Bland-Altman 95 % | Rank correlation |
|---|---|---|---|---|
| Beats rejected | 58 | Oura 0.5 % (plus 0.6 % interpolated), NOOP 1.0 % | | |
| HRV, same windows, cleaner only | 58 | +0.9 ms | ±1.7 ms | 0.99 |
| HRV, NOOP's stored nightly value | 57 | +1.6 ms | ±4.5 ms | 0.96 |
| Skin temperature, absolute | 57 | +1.6 °C | ±1.0 °C | 0.08 |
| Skin temperature, deviation | 56 | −0.07 °C | ±1.1 °C | 0.08 |

## Reading

- **HRV agrees.** The two cleaners differ by about 1 ms on a night, in Oura's direction because it keeps or
  interpolates beats NOOP drops. NOOP's stored nightly value moves further on a few nights (up to 5 ms),
  which comes from NOOP's per-segment path selection and aggregation (AI-12), not from the cleaning. No
  change to NOOP's cleaner follows from this; Oura's corrector is not more correct, only gentler.
- **Skin temperature does not agree, and nothing here says which is right.** The absolute offset is
  expected (a high window maximum against a mean). The near-zero rank correlation of the night-to-night
  deviation is not: the two methods do not see the same nights as warm or cool. Oura's method was built for a
  finger, where the night plateau is stable; on a wrist, short warm stretches can win the second-highest
  window. Settling it needs a reference (a fever night, a cycle with a known ovulation, or a thermometer
  series). Until then NOOP keeps its mean; this stays an open question for the temperature input of Charge
  and the illness and cycle cards.
- **Not compared:** SpO₂ (needs per-ring calibration from an Oura ring), sleep stages and readiness (need
  Oura's models, which NOOP does not take), sleep debt (NOOP stores no per-night need to feed it), and the
  basal rate and VO₂max formulas (published formulas, NOOP chose Mifflin-St Jeor on purpose).

## Follow-up: which temperature method is more reliable (2026-12-10)

The store holds no illness, alcohol or cycle marks for these months, so there is no outside reference.
Both methods were instead measured against themselves and against the heart, on all 122 nights with skin
temperature (2026-07-14 to 2026-11-28; R-R is not needed here). Each deviation is the night minus the
median of the previous 14 nights, the same baseline for both methods, so only the nightly measure differs.

| Check | NOOP mean | Oura window maximum |
|---|---|---|
| First half of the night against the second (deviation) | +0.21 | +0.23 |
| Against the resting-HR deviation (should be positive) | +0.24 | +0.16 |
| Against the HRV deviation (should be negative) | −0.21 | −0.18 |
| Night-to-night persistence | +0.22 | +0.21 |
| Spread of the deviation (SD) | 0.46 °C | 0.85 °C |

Rank correlations, 115 to 117 nights; the 95 % intervals are about ±0.18 wide. With the same baseline the
two methods agree moderately (rank correlation 0.49); the 0.08 above came from the shorter sample and
from comparing NOOP's own baseline against the ported EMA. NOOP's stored deviation (its worn gate, its
baseline) gives +0.17, −0.19 and +0.20 on the last three checks. The range-gated mean used for the halves
tracks NOOP's stored nightly value at a rank correlation of 0.77, not 1, because it lacks NOOP's
worn-by-heart-rate gate.

**Reading.** Neither method is more reliable than the other: both reach about 0.2 between the two halves
of one night and about 0.2 with the heart, and Oura's maximum swings almost twice as wide for no better fit.
NOOP keeps its mean. The larger finding is that a single wrist night is a weak temperature signal with either
method, so the deviation should count only when it persists over more than one night or agrees with the
heart. Whether Charge, the illness card and the cycle phase already treat it that way is a separate check.
