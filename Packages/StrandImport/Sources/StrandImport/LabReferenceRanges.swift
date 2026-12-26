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
    /// report and not by the general figure. Without any, the general range.
    public static func range(markerKey: String, readingsNewestFirst readings: [Stored]) -> LabReferenceRange? {
        guard let latest = readings.first else { return nil }
        let unit = latest.unit.trimmingCharacters(in: .whitespaces)
        let own = readings.first { $0.unit.trimmingCharacters(in: .whitespaces) == unit && parse($0.referenceText, markerKey: markerKey) != nil }
        return range(markerKey: markerKey, unit: unit, referenceText: own?.referenceText)
    }

    /// The range this reading is read against, or nil when there is none it can honestly use.
    public static func range(markerKey: String, unit: String, referenceText: String?) -> LabReferenceRange? {
        if let own = parse(referenceText, markerKey: markerKey) {
            if let (printed, ids) = printedUnit(referenceText) { return withUnit(printed, ids, own, markerKey: markerKey, unit: unit) }
            return inReadingsUnit(own, markerKey: markerKey, unit: unit)
        }
        guard let entry = general[markerKey], entry.unit == unit.trimmingCharacters(in: .whitespaces) else { return nil }
        return LabReferenceRange(lower: entry.lower, upper: entry.upper, origin: .general)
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
            let scale = id == "/ul" && text.range(of: #"\d[.,]\d{3}(?!\d)"#, options: .regularExpression) != nil ? 1000.0 : 1
            let lower = own.lower.map { LabUnits.canonical(markerKey, $0 * scale, from: id) }, upper = own.upper.map { LabUnits.canonical(markerKey, $0 * scale, from: id) }
            if lower != .some(nil), upper != .some(nil) { return LabReferenceRange(lower: lower ?? nil, upper: upper ?? nil, origin: own.origin) }
        }
        return nil
    }

    /// The range as this marker reads it. Blood pressure is typed once for both numbers, so "90-129/60-79" and
    /// "< 130/80" are split between them; a single range there can only mean the upper number.
    static func parse(_ text: String?, markerKey: String) -> LabReferenceRange? {
        guard markerKey == "bp_systolic" || markerKey == "bp_diastolic", let text else { return parse(text) }
        let parts = text.split(separator: "/", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2 else { return markerKey == "bp_systolic" ? parse(text) : nil }
        guard markerKey == "bp_diastolic" else { return parse(parts[0]) }
        let sign = parts[0].prefix { "<>≤≥=".contains($0) }
        return parse(parts[1]) ?? parse(sign + parts[1])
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

    /// Reads "3.5-5.1", "3,5 – 5,1", "< 3.0" or "> 1.0" from a report's reference column; nil for anything else.
    public static func parse(_ text: String?) -> LabReferenceRange? {
        guard let text else { return nil }
        let cleaned = text.replacingOccurrences(of: #"(\d) (\d{3})(?!\d)"#, with: "$1$2", options: .regularExpression).replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty else { return nil }
        let number = #"(\d+(?:\.\d+)?)"#
        if let match = cleaned.firstMatch(of: try! Regex("^\(number)\\s*(?:-|–|—|to|bis|a|à|do|до|至)\\s*\(number)")),
           let low = match.output[1].substring.flatMap({ Double($0) }),
           let high = match.output[2].substring.flatMap({ Double($0) }), low <= high {
            return LabReferenceRange(lower: low, upper: high, origin: .ownReport)
        }
        if let match = cleaned.firstMatch(of: try! Regex("^(?:<=|<|≤|bis|up to|hasta|[Ii]nf\\.? à|jusqu'à|fino a|até|do|до)\\s*\(number)")),
           let high = match.output[1].substring.flatMap({ Double($0) }) {
            return LabReferenceRange(lower: nil, upper: high, origin: .ownReport)
        }
        if let match = cleaned.firstMatch(of: try! Regex("^(?:>=|>|≥)\\s*\(number)")),
           let low = match.output[1].substring.flatMap({ Double($0) }) {
            return LabReferenceRange(lower: low, upper: nil, origin: .ownReport)
        }
        return nil
    }
}
