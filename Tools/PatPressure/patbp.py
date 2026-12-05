"""Offline PAT -> blood-pressure feasibility and validation (pure standard library).

Research instrumentation. NOT a medical measurement, a shipped estimator or a diagnostic
classifier. Turns a set of per-segment pulse-arrival-time (PAT) values plus reference cuff
readings into an honest yes/no on whether PAT tracks YOUR blood pressure, before anyone writes
app code.

Why this exists
---------------
`Tools/EcgPpgReference/reference.py` already emits, per contiguous segment, the median
ECG-R-peak -> optical-pulse offset as ``slots.<A|B>.<50|25>.<foot|slope|peak>.lag_median_ms``.
That offset IS the pulse arrival time. This tool does not recompute it; it consumes those PAT
values (tagged with a strap-clock timestamp) against cuff readings and asks the only question
that matters under the #194 rule: does the estimate TRACK a moving target, and does it refuse to
"track" when the target did not move (shuffle control) or when blood pressure barely changed
across the session (range guard)?

PAT is pulse ARRIVAL time, not isolated vascular transit time: it folds in the pre-ejection
period, which a single wrist sensor cannot separate. Treat every number here as a per-user,
recalibration-bound, non-diagnostic estimate.

Validation is leave-one-session-out, never a within-session random split: beats and segments
inside one sitting are autocorrelated, so a random split reports a flattering error that a new
day will not reproduce.

Inputs (CSV, header row required)
---------------------------------
pat.csv  : t_unix, pat_ms [, session, n_beats, pat_sd_ms, arm_cm]
cuff.csv : t_unix, systolic, diastolic [, session]

``t_unix`` is the strap/phone Unix second at the centre of the capture segment / cuff reading.
``session`` groups readings taken in one sitting (default: derived from the UTC calendar day of
t_unix, so separate days are separate folds). Everything else is optional context.

Privacy: real pat.csv / cuff.csv and any report are private health data. Keep them OUTSIDE git.
This file ships no fixtures; the tests build synthetic data only.
"""
from __future__ import annotations

import argparse
import csv
import datetime as _dt
import json
import math
from dataclasses import dataclass


# --------------------------------------------------------------------------- feature

def feature(pat_ms: float, mode: str) -> float:
    """Map a PAT in milliseconds to the regression feature.

    'inv' (default): 1000/PAT. Blood pressure rises as the wave speeds up (PAT shortens), so the
    inverse is the near-linear physiological feature. 'linear': PAT itself, for comparison.
    """
    if pat_ms <= 0:
        raise ValueError("PAT must be positive")
    if mode == "inv":
        return 1000.0 / pat_ms
    if mode == "linear":
        return pat_ms
    raise ValueError(f"unknown feature mode {mode!r}")


# --------------------------------------------------------------------------- IO

@dataclass(frozen=True)
class Pair:
    t: int
    pat_ms: float
    systolic: float
    diastolic: float
    session: str
    dt: float  # seconds between the cuff reading and its matched PAT segment


def _session_of(row: dict, t: int) -> str:
    s = (row.get("session") or "").strip()
    if s:
        return s
    # Default: the UTC calendar day, so each day is its own held-out fold.
    return _dt.datetime.fromtimestamp(t, _dt.timezone.utc).strftime("%Y-%m-%d")


def load_pat(path: str) -> list[dict]:
    out = []
    with open(path, newline="") as fh:
        for row in csv.DictReader(fh):
            out.append({
                "t": int(float(row["t_unix"])),
                "pat_ms": float(row["pat_ms"]),
                "session": (row.get("session") or "").strip(),
            })
    if not out:
        raise ValueError(f"{path}: no PAT rows")
    return out


def load_cuff(path: str) -> list[dict]:
    out = []
    with open(path, newline="") as fh:
        for row in csv.DictReader(fh):
            out.append({
                "t": int(float(row["t_unix"])),
                "systolic": float(row["systolic"]),
                "diastolic": float(row["diastolic"]),
                "session": (row.get("session") or "").strip(),
            })
    if not out:
        raise ValueError(f"{path}: no cuff rows")
    return out


def pair_readings(pat: list[dict], cuff: list[dict], max_dt: float) -> list[Pair]:
    """Match each cuff reading to the nearest PAT segment within ``max_dt`` seconds.

    A cuff reading with no PAT inside the window is dropped (reported in the summary). Each PAT
    segment may back at most one cuff reading is NOT enforced: a bracketing before/after cuff pair
    legitimately points at the same segment, and averaging them is the caller's choice.
    """
    pairs: list[Pair] = []
    for c in cuff:
        best = None
        for p in pat:
            dt = abs(p["t"] - c["t"])
            if dt <= max_dt and (best is None or dt < best[0]):
                best = (dt, p)
        if best is None:
            continue
        dt, p = best
        session = c["session"] or p["session"] or _session_of(c, c["t"])
        pairs.append(Pair(t=c["t"], pat_ms=p["pat_ms"], systolic=c["systolic"],
                          diastolic=c["diastolic"], session=session, dt=float(dt)))
    return pairs


# --------------------------------------------------------------------------- stats (stdlib only)

def ols(xs: list[float], ys: list[float]) -> tuple[float, float, float, float]:
    """Ordinary least squares y = a + b*x. Returns (a, b, rmse, pearson_r).

    Raises on a degenerate (constant-x) design, which is exactly the "BP did not move" case the
    caller must be told about rather than handed a fitted slope for.
    """
    n = len(xs)
    if n < 2:
        raise ValueError("need >= 2 points to fit")
    mx = sum(xs) / n
    my = sum(ys) / n
    sxx = sum((x - mx) ** 2 for x in xs)
    syy = sum((y - my) ** 2 for y in ys)
    sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
    if sxx == 0:
        raise ValueError("feature has zero variance (target never moved?)")
    b = sxy / sxx
    a = my - b * mx
    resid = [y - (a + b * x) for x, y in zip(xs, ys)]
    rmse = math.sqrt(sum(r * r for r in resid) / n)
    r = sxy / math.sqrt(sxx * syy) if syy > 0 else 0.0
    return a, b, rmse, r


def _mae(true: list[float], pred: list[float]) -> float:
    return sum(abs(t - p) for t, p in zip(true, pred)) / len(true)


def _rmse(true: list[float], pred: list[float]) -> float:
    return math.sqrt(sum((t - p) ** 2 for t, p in zip(true, pred)) / len(true))


def binned_mae(true: list[float], pred: list[float], width: float = 10.0) -> list[dict]:
    """MAE grouped by true-BP bin, so an estimator that only works near the calibration point is
    visible instead of hidden inside one overall number."""
    bins: dict[int, list[tuple[float, float]]] = {}
    for t, p in zip(true, pred):
        key = int(math.floor(t / width))
        bins.setdefault(key, []).append((t, p))
    out = []
    for key in sorted(bins):
        rows = bins[key]
        out.append({
            "bin_mmhg": [key * width, (key + 1) * width],
            "n": len(rows),
            "mae": _mae([t for t, _ in rows], [p for _, p in rows]),
        })
    return out


def bland_altman(true: list[float], pred: list[float]) -> dict:
    diffs = [p - t for t, p in zip(true, pred)]
    means = [(p + t) / 2 for t, p in zip(true, pred)]
    n = len(diffs)
    bias = sum(diffs) / n
    sd = math.sqrt(sum((d - bias) ** 2 for d in diffs) / (n - 1)) if n > 1 else 0.0
    prop = None
    try:
        _, prop_slope, _, _ = ols(means, diffs)
        prop = prop_slope  # non-zero => error depends on BP level (proportional bias)
    except ValueError:
        prop = None
    return {
        "bias_mmhg": bias,
        "loa_low_mmhg": bias - 1.96 * sd,
        "loa_high_mmhg": bias + 1.96 * sd,
        "sd_mmhg": sd,
        "proportional_bias_slope": prop,
    }


# --------------------------------------------------------------------------- estimation model

DAY_S = 86_400


def _clamp(v: float, lo: float, hi: float) -> float:
    return lo if v < lo else hi if v > hi else v


def _round_half_up(x: float) -> float:
    """Round half away from zero, matching Swift's Double.rounded(); x is non-negative here.

    Python's built-in round() is banker's rounding, which would diverge from the Swift twin on a
    .5 boundary, so the oracle uses this instead.
    """
    return math.floor(x + 0.5)


@dataclass(frozen=True)
class PatModel:
    """A per-user affine PAT -> systolic calibration, plus the summary a refusal decision needs.

    This is the twin reference for Tools/PatPressure/swift/PatPressureModel.swift; keep the formula
    (feature, OLS, confidence, rounding) byte-identical so the Swift oracle test matches.
    """
    a: float
    b: float
    rmse: float
    n: int
    pat_min: float
    pat_max: float
    bp_span: float
    last_calib_unix: int


def fit_model(pat_ms: list[float], systolic: list[float], last_calib_unix: int) -> PatModel:
    xs = [feature(p, "inv") for p in pat_ms]
    a, b, rmse, _ = ols(xs, systolic)
    return PatModel(a=a, b=b, rmse=rmse, n=len(pat_ms),
                    pat_min=min(pat_ms), pat_max=max(pat_ms),
                    bp_span=max(systolic) - min(systolic), last_calib_unix=last_calib_unix)


def estimate(model: PatModel, pat_ms: float, now_unix: int,
             min_pairs: int = 4, min_span: float = 15.0, max_age_s: int = 7 * DAY_S) -> dict:
    """Single-shot systolic estimate with an explicit refusal path.

    Refuses (never fabricates) when the calibration is too small, too flat (the #194 trap), stale,
    or the live PAT falls outside the calibrated range. Confidence is deterministic and in [0,1].
    """
    if model.n < min_pairs:
        return {"status": "refused", "reason": "too_few_calibration_pairs"}
    if model.bp_span < min_span:
        return {"status": "refused", "reason": "calibration_range_too_narrow"}
    if pat_ms < model.pat_min * 0.9 or pat_ms > model.pat_max * 1.1:
        return {"status": "refused", "reason": "pat_out_of_calibrated_range"}
    if now_unix - model.last_calib_unix > max_age_s:
        return {"status": "refused", "reason": "calibration_stale"}
    x = feature(pat_ms, "inv")
    sbp = model.a + model.b * x
    if pat_ms < model.pat_min:
        range_factor = _clamp(1.0 - (model.pat_min - pat_ms) / (model.pat_min * 0.1), 0.0, 1.0)
    elif pat_ms > model.pat_max:
        range_factor = _clamp(1.0 - (pat_ms - model.pat_max) / (model.pat_max * 0.1), 0.0, 1.0)
    else:
        range_factor = 1.0
    span_factor = _clamp(model.bp_span / 40.0, 0.0, 1.0)
    n_factor = _clamp(model.n / 12.0, 0.0, 1.0)
    fit_factor = _clamp(1.0 - model.rmse / 10.0, 0.0, 1.0)
    conf = span_factor * n_factor * range_factor * fit_factor
    return {"status": "ok",
            "systolic": int(_round_half_up(sbp)),
            "confidence": _round_half_up(conf * 1000.0) / 1000.0}


# --------------------------------------------------------------------------- validation

def _target(pair: Pair, which: str) -> float:
    return pair.systolic if which == "systolic" else pair.diastolic


def leave_one_session_out(pairs: list[Pair], feature_mode: str, target: str) -> dict:
    """Fit on every session but one, predict the held-out session, repeat. Aggregate the held-out
    (true, pred) pairs and score them. This is the honest number; an in-sample fit is not."""
    sessions = sorted({p.session for p in pairs})
    if len(sessions) < 2:
        return {"status": "insufficient_sessions",
                "sessions": len(sessions),
                "note": "Need >= 2 sessions for leave-one-session-out. Capture on more days."}
    held_true: list[float] = []
    held_pred: list[float] = []
    folds = []
    for held in sessions:
        train = [p for p in pairs if p.session != held]
        test = [p for p in pairs if p.session == held]
        xs = [feature(p.pat_ms, feature_mode) for p in train]
        ys = [_target(p, target) for p in train]
        try:
            a, b, rmse, _ = ols(xs, ys)
        except ValueError as exc:
            folds.append({"session": held, "status": f"skip: {exc}"})
            continue
        t = [_target(p, target) for p in test]
        pr = [a + b * feature(p.pat_ms, feature_mode) for p in test]
        held_true.extend(t)
        held_pred.extend(pr)
        folds.append({"session": held, "n_test": len(test), "n_train": len(train),
                      "fit_a": a, "fit_b": b, "train_rmse": rmse,
                      "test_mae": _mae(t, pr) if t else None})
    if len(held_true) < 3:
        return {"status": "insufficient_matched", "folds": folds}
    # Tracking: regress predicted on true. Slope ~1 => the estimate moves WITH real BP. Slope ~0
    # => it reports a near-constant number regardless of real BP (the #194 failure).
    track_a, track_slope, _, track_r = ols(held_true, held_pred)
    return {
        "status": "ok",
        "n": len(held_true),
        "sessions": len(sessions),
        "true_range_mmhg": [min(held_true), max(held_true)],
        "tracking_slope": track_slope,
        "tracking_intercept": track_a,
        "tracking_r": track_r,
        "mae_mmhg": _mae(held_true, held_pred),
        "rmse_mmhg": _rmse(held_true, held_pred),
        "binned_mae": binned_mae(held_true, held_pred),
        "bland_altman": bland_altman(held_true, held_pred),
        "folds": folds,
    }


def shuffle_control(pairs: list[Pair], feature_mode: str, target: str, seed: int = 0) -> dict:
    """Break the real PAT<->BP correspondence and re-run LOSO. A pipeline that is actually reading
    a signal should see its tracking slope collapse toward zero here. If the shuffled slope stays
    high, the method is fitting structure that is not the physiological link."""
    import random
    rng = random.Random(seed)
    targets = [_target(p, target) for p in pairs]
    rng.shuffle(targets)
    shuffled = [Pair(t=p.t, pat_ms=p.pat_ms,
                     systolic=val if target == "systolic" else p.systolic,
                     diastolic=val if target == "diastolic" else p.diastolic,
                     session=p.session, dt=p.dt)
                for p, val in zip(pairs, targets)]
    result = leave_one_session_out(shuffled, feature_mode, target)
    return {"status": result.get("status"),
            "tracking_slope": result.get("tracking_slope"),
            "mae_mmhg": result.get("mae_mmhg")}


def range_guard(pairs: list[Pair], target: str, min_span: float = 15.0) -> dict:
    """The #194 trap: a model that matches once on a stable range is not validated. Warn when the
    reference BP barely moved across the captures, because no error number from that set means
    anything."""
    vals = [_target(p, target) for p in pairs]
    span = (max(vals) - min(vals)) if vals else 0.0
    return {"span_mmhg": span, "min_span_mmhg": min_span,
            "adequate": span >= min_span,
            "note": None if span >= min_span else
            "Reference BP barely moved; move it across a wider range before trusting any error."}


# --------------------------------------------------------------------------- report

def analyze(pat: list[dict], cuff: list[dict], feature_mode: str, target: str,
            max_dt: float) -> dict:
    pairs = pair_readings(pat, cuff, max_dt)
    report: dict = {
        "target": target,
        "feature": feature_mode,
        "max_dt_s": max_dt,
        "cuff_readings": len(cuff),
        "pat_segments": len(pat),
        "matched_pairs": len(pairs),
        "unmatched_cuff": len(cuff) - len(pairs),
    }
    if len(pairs) < 4:
        report["status"] = "insufficient_pairs"
        report["note"] = "Need >= 4 matched (PAT, cuff) pairs; aim for >= 40 across several days."
        return report
    report["range_guard"] = range_guard(pairs, target)
    report["validation"] = leave_one_session_out(pairs, feature_mode, target)
    report["shuffle_control"] = shuffle_control(pairs, feature_mode, target)
    # A one-line honest verdict, deliberately conservative.
    v = report["validation"]
    verdict = "inconclusive"
    if v.get("status") == "ok":
        tracks = v["tracking_slope"] >= 0.5 and v["tracking_r"] >= 0.5
        wide = report["range_guard"]["adequate"]
        shuffle_low = (report["shuffle_control"].get("tracking_slope") or 0) < 0.3
        if tracks and wide and shuffle_low and v["mae_mmhg"] <= 8.0:
            verdict = "tracks_on_this_user_experimental_only"
        elif not wide:
            verdict = "range_too_narrow_recapture"
        elif not tracks:
            verdict = "does_not_track"
    report["verdict"] = verdict
    report["disclaimer"] = ("Per-user, non-diagnostic, Experimental. Not a cuff replacement. "
                            "A single-user, single-method result is not clinical validation.")
    return report


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("pat_csv")
    ap.add_argument("cuff_csv")
    ap.add_argument("--feature", choices=("inv", "linear"), default="inv")
    ap.add_argument("--target", choices=("systolic", "diastolic"), default="systolic")
    ap.add_argument("--max-dt", type=float, default=120.0,
                    help="max seconds between a cuff reading and its PAT segment (default 120)")
    args = ap.parse_args(argv)
    report = analyze(load_pat(args.pat_csv), load_cuff(args.cuff_csv),
                     args.feature, args.target, args.max_dt)
    print(json.dumps(report, indent=2, allow_nan=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
