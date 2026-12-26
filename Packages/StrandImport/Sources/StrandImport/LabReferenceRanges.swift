import Foundation

/// How one reading sits against a range.
public enum LabRangeStatus: String, Codable, Sendable, Equatable {
    case low, inRange, high
}

/// A range to read a marker against, and whose range it is.
public struct LabReferenceRange: Sendable, Equatable {
    public enum Origin: Sendable, Equatable {
        /// Typed from the wearer's own lab report. It knows the lab's method, so it always wins.
        case ownReport
        /// The general adult figure below. A screen that rates against it says "general".
        case general
    }

    public let lower: Double?
    public let upper: Double?
    public let origin: Origin

    public init(lower: Double?, upper: Double?, origin: Origin) {
        self.lower = lower
        self.upper = upper
        self.origin = origin
    }

    public func status(of value: Double) -> LabRangeStatus {
        if let lower, value < lower { return .low }
        if let upper, value > upper { return .high }
        return .inRange
    }
}

/// General adult ranges for the catalog's blood and blood-pressure markers, in each marker's canonical unit.
///
/// Decided 2026-11-03 at the owner's request (see `docs/fork/decisions.md`): the logbook says whether a value
/// is high, in range or low. These are orientation only. A lab's own range differs by method, age and sex,
/// which is why a range the wearer typed from the report takes precedence, and why a reading in another unit
/// gets no rating rather than a converted guess. Where a limit differs by sex the wider one stands, so a rating
/// errs on the side of saying nothing.
///
/// Sources: ESC/EAS 2019 (LDL, total cholesterol, triglycerides), NCEP ATP III (HDL), ADA Standards of Care
/// (fasting glucose, HbA1c), IOM 2011 (vitamin D), WHO 2011 and 2020 (haemoglobin, ferritin), KDIGO 2012
/// (eGFR), ACC/AHA 2017 (blood pressure). The remaining markers use the common clinical laboratory intervals.
public enum LabReferenceRanges {
    private static let general: [String: (lower: Double?, upper: Double?, unit: String)] = [
        "total_cholesterol": (nil, 5.2, "mmol/L"),
        "ldl": (nil, 3.0, "mmol/L"),
        "hdl": (1.0, nil, "mmol/L"),
        "triglycerides": (nil, 1.7, "mmol/L"),
        "fasting_glucose": (3.9, 5.5, "mmol/L"),
        "hba1c": (nil, 38, "mmol/mol"),
        "ferritin": (15, 300, "µg/L"),
        "iron": (10, 30, "µmol/L"),
        "transferrin_saturation": (20, 50, "%"),
        "haemoglobin": (120, 175, "g/L"),
        "vitamin_d": (50, 125, "nmol/L"),
        "vitamin_b12": (200, 900, "ng/L"),
        "folate": (4, 20, "µg/L"),
        "tsh": (0.4, 4.0, "mIU/L"),
        "free_t4": (12, 22, "pmol/L"),
        "crp": (nil, 5, "mg/L"),
        "egfr": (60, nil, "mL/min/1.73m²"),
        "creatinine": (45, 110, "µmol/L"),
        "alt": (nil, 45, "U/L"),
        "ast": (nil, 40, "U/L"),
        "ggt": (nil, 60, "U/L"),
        "sodium": (135, 145, "mmol/L"),
        "potassium": (3.5, 5.1, "mmol/L"),
        "bp_systolic": (90, 129, "mmHg"),
        "bp_diastolic": (60, 79, "mmHg"),
        "resting_pulse": (nil, 100, "bpm"),
    ]

    /// mg/dL to mmol/L for the markers that can be typed in either (lipids share 38.67, glucose uses 18).
    /// The editor converts the value with these before it is stored, so the range has to follow with the same.
    public static let mmolPerMgdl: [String: Double] = [
        "total_cholesterol": 1.0 / 38.67,
        "ldl": 1.0 / 38.67,
        "hdl": 1.0 / 38.67,
        "triglycerides": 1.0 / 88.57,
        "fasting_glucose": 1.0 / 18.0,
    ]

    /// What a marker's reading was stored with, for `range(markerKey:readingsNewestFirst:)`.
    public struct Stored: Sendable, Equatable {
        public let unit: String
        public let referenceText: String?

        public init(unit: String, referenceText: String?) {
            self.unit = unit
            self.referenceText = referenceText
        }
    }

    /// The one range a marker's newest reading is rated against. The wearer's own report comes first: the newest
    /// range typed with a reading in the same unit, so a later reading typed without it keeps being judged by the
    /// report and not by the general figure. Where that newest range cannot be read, nothing is judged. Without any, the general
    /// range.
    public static func range(markerKey: String, readingsNewestFirst readings: [Stored]) -> LabReferenceRange? {
        guard let latest = readings.first else { return nil }
        let unit = latest.unit.trimmingCharacters(in: .whitespaces)
        let own = readings.first { $0.unit.trimmingCharacters(in: .whitespaces) == unit && isPrinted($0.referenceText, markerKey: markerKey) }
        return range(markerKey: markerKey, unit: unit, referenceText: own?.referenceText)
    }

    /// The range this reading is read against, or nil when there is none it can honestly use. A range that was printed and is not
    /// understood is one of those: the general figure would call a value high that the laboratory calls normal.
    public static func range(markerKey: String, unit: String, referenceText: String?) -> LabReferenceRange? {
        let entry = general[markerKey].flatMap { $0.unit == unit.trimmingCharacters(in: .whitespaces) ? $0 : nil }
        guard isPrinted(referenceText, markerKey: markerKey) else {
            return entry.map { LabReferenceRange(lower: $0.lower, upper: $0.upper, origin: .general) }
        }
        let printed = printedUnit(referenceText)
        var own: [LabReferenceRange] = []
        for reading in readings(referenceText, markerKey: markerKey) {
            let range = printed.map { withUnit($0.text, $0.ids, reading, markerKey: markerKey, unit: unit) } ?? inReadingsUnit(reading, markerKey: markerKey, unit: unit)
            if let range, !own.contains(range) { own.append(range) }
        }
        guard own.count > 1 else { return own.first }
        // "< 1.000" is one or a thousand; what this marker can be decides, or nothing does.
        func bound(_ range: LabReferenceRange) -> Double { range.upper ?? range.lower ?? 0 }
        if let usual = entry?.upper ?? entry?.lower {
            let near = own.filter { bound($0) > 0 && abs(log10(bound($0) / usual)) < 1 }
            return near.count == 1 ? near[0] : nil
        }
        guard let spec = LabUnits.specs[markerKey], LabUnits.ids(unit).contains(spec.canonical) else { return nil }
        let possible = own.filter { spec.plausible.contains(bound($0)) }
        return possible.count == 1 ? possible[0] : nil
    }

    /// Whether the report printed a range with this reading: anything but nothing, a dash or a point.
    private static func isPrinted(_ text: String?, markerKey: String) -> Bool {
        guard let text, text.contains(where: { $0.isLetter || $0.isNumber }) else { return false }
        // One range beside a blood pressure is about the upper number and says nothing about the lower one.
        return markerKey != "bp_diastolic" || text.contains("/")
    }

    /// The unit written behind a range ("0,70 - 1,20 mg/dl"), as `LabReport` keeps it where a value was converted.
    private static func printedUnit(_ text: String?) -> (text: String, ids: [String])? {
        for item in LabLexer().items(Array(text ?? "")) {
            if case .unit(let ids, _) = item.token, !ids.isEmpty { return (text ?? "", ids) }
        }
        return nil
    }

    /// The report's range in the reading's unit, by the unit printed with it; no range where there is no certain factor.
    private static func withUnit(_ text: String, _ ids: [String], _ own: LabReferenceRange, markerKey: String, unit: String) -> LabReferenceRange? {
        let stored = LabUnits.ids(unit)
        if !Set(stored).isDisjoint(with: ids) { return own }
        guard let spec = LabUnits.specs[markerKey], stored.contains(spec.canonical) else { return nil }
        for id in ids {
            // Cells per microlitre are whole numbers: "150.000 - 400.000 /µl" are thousands.
            let scale = id == "/ul" && (own.upper ?? own.lower ?? 0) < 1000 && text.range(of: #"\d[.,]\d{3}(?!\d)"#, options: .regularExpression) != nil ? 1000.0 : 1
            let lower = own.lower.map { LabUnits.canonical(markerKey, $0 * scale, from: id) }, upper = own.upper.map { LabUnits.canonical(markerKey, $0 * scale, from: id) }
            if lower != .some(nil), upper != .some(nil) { return LabReferenceRange(lower: lower ?? nil, upper: upper ?? nil, origin: own.origin) }
        }
        return nil
    }

    /// The range as this marker reads it. Blood pressure is typed once for both numbers, so "90-129/60-79" and
    /// "< 130/80" are split between them; a single range there can only mean the upper number.
    private static func readings(_ text: String?, markerKey: String) -> [LabReferenceRange] {
        guard markerKey == "bp_systolic" || markerKey == "bp_diastolic", let text else { return readings(text) }
        let parts = text.split(separator: "/", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2 else { return markerKey == "bp_systolic" ? readings(text) : [] }
        guard markerKey == "bp_diastolic" else { return readings(parts[0]) }
        let sign = parts[0].prefix { "<>≤≥=".contains($0) }, own = readings(parts[1])
        return own.isEmpty ? readings(sign + parts[1]) : own
    }

    /// The report's range in the unit the reading is stored in. A value typed in mg/dL is stored in mmol/L while its
    /// range is kept as typed, so "< 115" beside a stored 3.4 would have called every value in range. The two units lie
    /// a factor of 18 or more apart, so bounds more than eight times the general figure can only be mg/dL. HbA1c in
    /// percent (never above 15) beside mmol/mol is turned the same way (IFCC master equation).
    private static func inReadingsUnit(_ own: LabReferenceRange, markerKey: String, unit: String) -> LabReferenceRange {
        guard let entry = general[markerKey], entry.unit == unit.trimmingCharacters(in: .whitespaces),
              let usual = entry.upper ?? entry.lower, let bound = own.upper ?? own.lower else { return own }
        func mapped(_ turn: (Double) -> Double) -> LabReferenceRange {
            LabReferenceRange(lower: own.lower.map(turn), upper: own.upper.map(turn), origin: own.origin)
        }
        if let factor = mmolPerMgdl[markerKey], bound > usual * 8 { return mapped { $0 * factor } }
        if markerKey == "hba1c", bound < 15 { return mapped { ($0 - 2.15) * 10.929 } }
        return own
    }

    /// Reads "3.5-5.1", "3,5 – 5,1", "< 3.0", "less than 3.0" or "> 1.0" from a report's reference column; nil for anything else and
    /// where a point may stand for thousands or decimals ("< 1.000").
    public static func parse(_ text: String?) -> LabReferenceRange? {
        let all = readings(text)
        return all.count == 1 ? all[0] : nil
    }

    /// Every way the text can be read: one, or two where "1.000" is a thousand or a one.
    private static func readings(_ text: String?) -> [LabReferenceRange] {
        guard let text else { return [] }
        let cleaned = text.replacingOccurrences(of: #"(\d) (\d{3})(?!\d)"#, with: "$1$2", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(max|min|sup|inf)\."#, with: "$1", options: .regularExpression)
        let signs: [Character?] = LabLexer.decimalSign(of: cleaned).map { [$0] } ?? [nil, ".", ","]
        var out: [LabReferenceRange] = []
        for sign in signs {
            let items = LabLexer(decimal: sign).items(Array(cleaned)).map(\.token)
            // Exactly one range, at the start: "men 1.0 - 3.0, women 1.1 - 3.3" is not for this code to choose from.
            guard let first = items.first, items.dropFirst().allSatisfy({ token in
                switch token { case .number, .limit, .range, .broken: return false; default: return true }
            }) else { continue }
            let range: LabReferenceRange
            switch first {
            case .range(let low, let high, _): range = LabReferenceRange(lower: low, upper: high, origin: .ownReport)
            case .limit(.below, let limit, _, _): range = LabReferenceRange(lower: nil, upper: limit, origin: .ownReport)
            case .limit(.above, let limit, _, _): range = LabReferenceRange(lower: limit, upper: nil, origin: .ownReport)
            default: continue
            }
            if !out.contains(range) { out.append(range) }
        }
        return out
    }
}
