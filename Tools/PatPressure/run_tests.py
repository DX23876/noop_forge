"""CI entry point: a stable test roster, no skips and no non-success results.

Mirrors the gate idiom of Tools/EcgPpgReference/run_tests.py: assert the exact roster so a suite
that silently stops discovering tests fails loudly instead of going green on nothing.
"""
import sys
import unittest

import test_patbp


EXPECTED = {
    'StatTests.test_ols_recovers_known_coefficients',
    'StatTests.test_ols_refuses_constant_feature',
    'StatTests.test_feature_modes_and_positive_guard',
    'StatTests.test_bland_altman_bias_near_zero_on_symmetric',
    'StatTests.test_binned_mae_covers_multiple_bins',
    'PairingTests.test_pairing_matches_nearest_within_window',
    'PairingTests.test_insufficient_pairs_reported',
    'ValidationTests.test_tracks_when_bp_depends_on_pat',
    'ValidationTests.test_does_not_track_when_bp_independent_of_pat',
    'ValidationTests.test_range_guard_flags_narrow_span',
    'ValidationTests.test_leave_one_session_out_folds_equal_sessions',
    'ValidationTests.test_insufficient_sessions_reported',
    'ModelTests.test_fit_model_summarizes_calibration',
    'ModelTests.test_estimate_matches_closed_form_and_confidence',
    'ModelTests.test_estimate_refuses_small_narrow_stale_or_extrapolated',
}


def tests(suite):
    for item in suite:
        if isinstance(item, unittest.TestSuite):
            yield from tests(item)
        else:
            yield item


suite = unittest.defaultTestLoader.loadTestsFromModule(test_patbp)
actual = [item.id().split('.', 1)[1] for item in tests(suite)]
if set(actual) != EXPECTED or len(actual) != len(EXPECTED):
    raise SystemExit(f'Test roster changed: missing={EXPECTED - set(actual)}, '
                     f'extra={set(actual) - EXPECTED}')
result = unittest.TextTestRunner(verbosity=2).run(suite)
sys.exit(0 if result.wasSuccessful() and not result.skipped
         and not result.expectedFailures and result.testsRun == len(EXPECTED) else 1)
