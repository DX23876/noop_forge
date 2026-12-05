import Foundation

// Oracle for PatPressureModel.swift. Expected values were generated from the Python twin
// (Tools/PatPressure/patbp.py); the two implementations must agree. Build and run standalone:
//
//   cd Tools/PatPressure/swift
//   swiftc -O PatPressureModel.swift main.swift -o patbp_oracle && ./patbp_oracle
//
// This is research instrumentation, compiled standalone — NOT part of any shipped app or package
// target. Regenerate the literals below if the model changes:
//
//   python3 - <<'PY'
//   import patbp, json
//   m = patbp.fit_model([300,260,230,200,185],[110,120,130,140,148],1_700_000_000)
//   print(m.a, m.b, m.rmse)
//   for pat, now in [(240,1_700_003_600),(180,1_700_003_600),(320,1_700_003_600),
//                    (400,1_700_003_600),(240,1_700_000_000+8*86400)]:
//       print(pat, json.dumps(patbp.estimate(m, pat, now)))
//   PY

var failures = 0
func check(_ label: String, _ ok: Bool) {
    print("\(ok ? "PASS" : "FAIL"): \(label)")
    if !ok { failures += 1 }
}
func near(_ x: Double, _ y: Double, _ tol: Double = 1e-6) -> Bool { abs(x - y) <= tol }

let calPat: [Double] = [300, 260, 230, 200, 185]
let calSbp: [Double] = [110, 120, 130, 140, 148]
let calT = 1_700_000_000

guard let m = PatPressure.fit(patMs: calPat, systolic: calSbp, lastCalibUnix: calT) else {
    print("FAIL: fit returned nil"); exit(1)
}

// Model coefficients (from the Python twin).
check("fit.a", near(m.a, 50.2795133708))
check("fit.b", near(m.b, 18.0826845536))
check("fit.rmse", near(m.rmse, 0.6369670535))
check("fit.n/patMin/patMax/span", m.n == 5 && m.patMin == 185 && m.patMax == 300 && m.bpSpan == 38)

// Estimates (systolic mmHg, confidence rounded to 3 dp) and refusals.
check("in-range 240 -> 126 / 0.371",
      PatPressure.estimate(m, patMs: 240, nowUnix: calT + 3600) == .ok(systolic: 126, confidence: 0.371))
check("below-min 180 -> 151 / 0.27",
      PatPressure.estimate(m, patMs: 180, nowUnix: calT + 3600) == .ok(systolic: 151, confidence: 0.27))
check("above-max 320 -> 107 / 0.124",
      PatPressure.estimate(m, patMs: 320, nowUnix: calT + 3600) == .ok(systolic: 107, confidence: 0.124))
check("out-of-range 400 -> refused",
      PatPressure.estimate(m, patMs: 400, nowUnix: calT + 3600) == .refused(reason: "pat_out_of_calibrated_range"))
check("stale -> refused",
      PatPressure.estimate(m, patMs: 240, nowUnix: calT + 8 * 86_400) == .refused(reason: "calibration_stale"))

// Refusals that depend on the calibration itself.
if let few = PatPressure.fit(patMs: Array(calPat.prefix(3)), systolic: Array(calSbp.prefix(3)), lastCalibUnix: calT) {
    check("too-few pairs -> refused",
          PatPressure.estimate(few, patMs: 240, nowUnix: calT + 3600) == .refused(reason: "too_few_calibration_pairs"))
} else { check("too-few fit", false) }
if let flat = PatPressure.fit(patMs: calPat, systolic: [120, 121, 120, 122, 121], lastCalibUnix: calT) {
    check("narrow range -> refused",
          PatPressure.estimate(flat, patMs: 240, nowUnix: calT + 3600) == .refused(reason: "calibration_range_too_narrow"))
} else { check("narrow fit", false) }

print(failures == 0 ? "ALL PASS" : "\(failures) FAILURE(S)")
exit(failures == 0 ? 0 : 1)
