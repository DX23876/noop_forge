"""Synthetic-only validation. Never load a user's captures in automated tests."""
import unittest

import patbp
from patbp import (DAY_S, Pair, analyze, bland_altman, binned_mae, estimate,
                   feature, fit_model, leave_one_session_out, ols, pair_readings,
                   range_guard)

# A fixed calibration shared with the Swift oracle (swift/main.swift). If this changes, regenerate
# the Swift expected literals with: python3 -c "import patbp; ...".
CAL_PAT = [300.0, 260.0, 230.0, 200.0, 185.0]
CAL_SBP = [110.0, 120.0, 130.0, 140.0, 148.0]
CAL_T = 1_700_000_000

DAY = 86_400
T0 = 1_700_000_000


def make(model, sessions, per_session=5, pat_lo=180.0, pat_hi=300.0):
    """Build (pat_rows, cuff_rows) in load_* output shape. Each session is a distinct UTC day, so
    the default session grouping yields one fold per session. ``model(pat_ms, s, i) -> (sbp, dbp)``.
    """
    pat_rows, cuff_rows = [], []
    for s in range(sessions):
        base = T0 + s * DAY
        for i in range(per_session):
            pat = pat_lo + (pat_hi - pat_lo) * i / (per_session - 1)
            t = base + i * 60
            sbp, dbp = model(pat, s, i)
            pat_rows.append({"t": t, "pat_ms": pat, "session": ""})
            cuff_rows.append({"t": t, "systolic": sbp, "diastolic": dbp, "session": ""})
    return pat_rows, cuff_rows


def tracking_model(pat, s, i):
    # Real physiological link: sbp = 50 + 18*(1000/pat); tiny deterministic wobble, no RNG.
    sbp = 50.0 + 18.0 * (1000.0 / pat) + ((i % 3) - 1) * 0.3
    return sbp, 0.6 * sbp


def independent_model(pat, s, i):
    # BP depends only on the session, never on PAT; PAT spans the full range every session.
    sbp = 110.0 + s * 8.0 + (i % 2) * 1.0
    return sbp, 0.6 * sbp


def narrow_model(pat, s, i):
    # BP barely moves: span of 2 mmHg across everything.
    sbp = 120.0 + (i % 2) * 2.0
    return sbp, 0.6 * sbp


class StatTests(unittest.TestCase):
    def test_ols_recovers_known_coefficients(self):
        xs = [1.0, 2.0, 3.0, 4.0]
        ys = [3.0 + 2.0 * x for x in xs]
        a, b, rmse, r = ols(xs, ys)
        self.assertAlmostEqual(a, 3.0, places=9)
        self.assertAlmostEqual(b, 2.0, places=9)
        self.assertAlmostEqual(rmse, 0.0, places=9)
        self.assertAlmostEqual(r, 1.0, places=9)

    def test_ols_refuses_constant_feature(self):
        with self.assertRaises(ValueError):
            ols([5.0, 5.0, 5.0], [1.0, 2.0, 3.0])

    def test_feature_modes_and_positive_guard(self):
        self.assertAlmostEqual(feature(200.0, "inv"), 5.0, places=9)
        self.assertAlmostEqual(feature(200.0, "linear"), 200.0, places=9)
        with self.assertRaises(ValueError):
            feature(0.0, "inv")
        with self.assertRaises(ValueError):
            feature(200.0, "nonsense")

    def test_bland_altman_bias_near_zero_on_symmetric(self):
        true = [120.0, 130.0, 140.0, 150.0]
        pred = [122.0, 128.0, 142.0, 148.0]
        ba = bland_altman(true, pred)
        self.assertAlmostEqual(ba["bias_mmhg"], 0.0, places=9)
        self.assertGreater(ba["loa_high_mmhg"], 0.0)
        self.assertLess(ba["loa_low_mmhg"], 0.0)

    def test_binned_mae_covers_multiple_bins(self):
        true = [112.0, 118.0, 131.0, 149.0]
        pred = [113.0, 117.0, 133.0, 146.0]
        bins = binned_mae(true, pred, width=10.0)
        self.assertGreaterEqual(len(bins), 3)
        self.assertEqual(sum(b["n"] for b in bins), 4)


class PairingTests(unittest.TestCase):
    def test_pairing_matches_nearest_within_window(self):
        pat = [{"t": 1000, "pat_ms": 200.0, "session": ""},
               {"t": 1005, "pat_ms": 210.0, "session": ""}]
        cuff = [{"t": 1004, "systolic": 120.0, "diastolic": 80.0, "session": ""},  # nearest 1005
                {"t": 5000, "systolic": 130.0, "diastolic": 85.0, "session": ""}]  # no PAT in window
        pairs = pair_readings(pat, cuff, max_dt=120.0)
        self.assertEqual(len(pairs), 1)
        self.assertEqual(pairs[0].pat_ms, 210.0)
        self.assertEqual(pairs[0].t, 1004)

    def test_insufficient_pairs_reported(self):
        pat, cuff = make(tracking_model, sessions=1, per_session=3)
        report = analyze(pat, cuff[:3], "inv", "systolic", max_dt=120.0)
        self.assertEqual(report["status"], "insufficient_pairs")


class ValidationTests(unittest.TestCase):
    def test_tracks_when_bp_depends_on_pat(self):
        pat, cuff = make(tracking_model, sessions=5)
        report = analyze(pat, cuff, "inv", "systolic", max_dt=120.0)
        v = report["validation"]
        self.assertEqual(v["status"], "ok")
        self.assertGreater(v["tracking_slope"], 0.8)
        self.assertGreater(v["tracking_r"], 0.9)
        self.assertLess(v["mae_mmhg"], 3.0)
        self.assertTrue(report["range_guard"]["adequate"])
        # The shuffle control must collapse: broken correspondence cannot keep tracking.
        self.assertLess(abs(report["shuffle_control"]["tracking_slope"]), 0.5)
        self.assertEqual(report["verdict"], "tracks_on_this_user_experimental_only")

    def test_does_not_track_when_bp_independent_of_pat(self):
        pat, cuff = make(independent_model, sessions=5)
        report = analyze(pat, cuff, "inv", "systolic", max_dt=120.0)
        v = report["validation"]
        self.assertEqual(v["status"], "ok")
        self.assertTrue(report["range_guard"]["adequate"])  # BP span is wide...
        self.assertLess(abs(v["tracking_slope"]), 0.3)       # ...but PAT does not explain it.
        self.assertEqual(report["verdict"], "does_not_track")

    def test_range_guard_flags_narrow_span(self):
        pat, cuff = make(narrow_model, sessions=3)
        report = analyze(pat, cuff, "inv", "systolic", max_dt=120.0)
        self.assertFalse(report["range_guard"]["adequate"])
        self.assertEqual(report["verdict"], "range_too_narrow_recapture")

    def test_leave_one_session_out_folds_equal_sessions(self):
        pat, cuff = make(tracking_model, sessions=4)
        pairs = pair_readings(pat, cuff, max_dt=120.0)
        v = leave_one_session_out(pairs, "inv", "systolic")
        self.assertEqual(v["sessions"], 4)
        self.assertEqual(len([f for f in v["folds"] if "n_test" in f]), 4)

    def test_insufficient_sessions_reported(self):
        pat, cuff = make(tracking_model, sessions=1, per_session=6)
        pairs = pair_readings(pat, cuff, max_dt=120.0)
        v = leave_one_session_out(pairs, "inv", "systolic")
        self.assertEqual(v["status"], "insufficient_sessions")


class ModelTests(unittest.TestCase):
    def test_fit_model_summarizes_calibration(self):
        m = fit_model(CAL_PAT, CAL_SBP, CAL_T)
        self.assertEqual(m.n, 5)
        self.assertEqual(m.pat_min, 185.0)
        self.assertEqual(m.pat_max, 300.0)
        self.assertAlmostEqual(m.bp_span, 38.0, places=9)
        # Recovers the physiological sign: higher 1000/PAT (faster wave) -> higher systolic.
        self.assertGreater(m.b, 0.0)

    def test_estimate_matches_closed_form_and_confidence(self):
        m = fit_model(CAL_PAT, CAL_SBP, CAL_T)
        r = estimate(m, 240.0, CAL_T + 3600)
        self.assertEqual(r["status"], "ok")
        # Closed form, rounded half-up to whole mmHg.
        x = 1000.0 / 240.0
        self.assertEqual(r["systolic"], int(patbp._round_half_up(m.a + m.b * x)))
        self.assertGreaterEqual(r["confidence"], 0.0)
        self.assertLessEqual(r["confidence"], 1.0)

    def test_estimate_refuses_small_narrow_stale_or_extrapolated(self):
        m = fit_model(CAL_PAT, CAL_SBP, CAL_T)
        # Out of calibrated PAT range (well beyond +10%).
        self.assertEqual(estimate(m, 400.0, CAL_T + 3600)["reason"],
                         "pat_out_of_calibrated_range")
        # Stale: older than the 7-day default.
        self.assertEqual(estimate(m, 240.0, CAL_T + 8 * DAY_S)["reason"], "calibration_stale")
        # Too few pairs.
        few = fit_model(CAL_PAT[:3], CAL_SBP[:3], CAL_T)
        self.assertEqual(estimate(few, 240.0, CAL_T + 3600)["reason"],
                         "too_few_calibration_pairs")
        # Range too narrow (the #194 trap): calibrated over a 2 mmHg span.
        flat = fit_model([300.0, 260.0, 230.0, 200.0, 185.0],
                         [120.0, 121.0, 120.0, 122.0, 121.0], CAL_T)
        self.assertEqual(estimate(flat, 240.0, CAL_T + 3600)["reason"],
                         "calibration_range_too_narrow")


if __name__ == "__main__":
    unittest.main()
