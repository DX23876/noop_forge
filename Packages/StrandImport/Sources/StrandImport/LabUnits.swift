import Foundation

// i18n: table

/// Units as laboratories print them, and the conversions that are certain.
///
/// A spelling is brought to one id ("ng/ml" and "µg/L" are both `ug/l`), and a value is turned into the unit the Lab
/// Book stores only where the factor is a fact: the same dimension, or a substance with a known molar mass. Lipoprotein
/// (a) in nmol/L, insulin in pmol/L and haemoglobin in mmol/L have no factor laboratories agree on and stay unread.
///
/// Molar factors: total cholesterol, LDL, HDL 38.67 and triglycerides 88.57 mg/dL per mmol/L, glucose 18, as the editor
/// already uses them (`LabReferenceRanges.mmolPerMgdl`); the others follow from the molar mass of the substance
/// (creatinine 113.1, uric acid 168.1, urea 60.06, bilirubin 584.7, iron 55.85, calcium 40.08, magnesium 24.31,
/// phosphorus 30.97, zinc 65.4, 25-OH vitamin D3 400.6, cobalamin 1355.4, folic acid 441.4, thyroxine 776.9,
/// triiodothyronine 651, cortisol 362.5, testosterone 288.4, homocysteine 135.2 g/mol). HbA1c: IFCC master equation.
public enum LabUnits {
    struct Spec {
        /// Unit id the value is stored in.
        var canonical: String
        /// What one of `unit` is worth in the canonical unit, for mass against amount of substance.
        var cross: (unit: String, factor: Double)?
        /// Further spellings of the same thing with their factor.
        var extra: [String: Double] = [:]
        /// What no sample of a living person goes beyond. A value outside was misread, not measured.
        var plausible: ClosedRange<Double>
    }

    static let specs: [String: Spec] = {
        let mmol = "mmol/l", umol = "umol/l", enzyme = ["ukat/l": 60.0]
        func lipid(_ perMgdl: Double, _ range: ClosedRange<Double>) -> Spec { Spec(canonical: mmol, cross: ("mg/dl", perMgdl), plausible: range) }
        func count(_ range: ClosedRange<Double>) -> Spec { Spec(canonical: "10^9/l", extra: ["/ul": 0.001], plausible: range) }
        let percent = Spec(canonical: "%", plausible: 0...100)
        let table = LabReferenceRanges.mmolPerMgdl
        var out: [String: Spec] = [
            "total_cholesterol": lipid(table["total_cholesterol"]!, 0.5...30), "ldl": lipid(table["ldl"]!, 0.1...25),
            "hdl": lipid(table["hdl"]!, 0.1...6), "triglycerides": lipid(table["triglycerides"]!, 0.1...120),
            "fasting_glucose": lipid(table["fasting_glucose"]!, 0.5...80), "custom_non_hdl_cholesterol": lipid(1 / 38.67, 0.3...30),
            "hba1c": Spec(canonical: "mmol/mol", plausible: 10...200),
            "ferritin": Spec(canonical: "ug/l", plausible: 0.5...100_000),
            "iron": Spec(canonical: umol, cross: ("ug/dl", 10 / 55.845), plausible: 0.3...150),
            "transferrin_saturation": Spec(canonical: "%", plausible: 0.5...110),
            "haemoglobin": Spec(canonical: "g/l", plausible: 20...260),
            "vitamin_d": Spec(canonical: "nmol/l", cross: ("ug/l", 2.496), plausible: 2...1000),
            "vitamin_b12": Spec(canonical: "ng/l", cross: ("pmol/l", 1.3554), plausible: 20...20_000),
            "folate": Spec(canonical: "ug/l", cross: ("nmol/l", 0.4414), plausible: 0.3...200),
            "tsh": Spec(canonical: "mu/l", plausible: 0...500),
            "free_t4": Spec(canonical: "pmol/l", cross: ("ng/dl", 12.87), plausible: 0.5...200),
            "crp": Spec(canonical: "mg/l", plausible: 0...700),
            "egfr": Spec(canonical: "ml/min", plausible: 1...200),
            "creatinine": Spec(canonical: umol, cross: ("mg/dl", 88.42), plausible: 12...3000),
            "alt": Spec(canonical: "u/l", extra: enzyme, plausible: 1...30_000), "ast": Spec(canonical: "u/l", extra: enzyme, plausible: 1...30_000),
            "ggt": Spec(canonical: "u/l", extra: enzyme, plausible: 1...10_000),
            "sodium": Spec(canonical: mmol, extra: ["meq/l": 1], plausible: 90...200),
            "potassium": Spec(canonical: mmol, extra: ["meq/l": 1], plausible: 1.2...12),
            "custom_chloride": Spec(canonical: mmol, extra: ["meq/l": 1], plausible: 60...160),
            "custom_calcium": Spec(canonical: mmol, cross: ("mg/dl", 0.2495), extra: ["meq/l": 0.5], plausible: 0.8...5),
            "custom_magnesium": Spec(canonical: mmol, cross: ("mg/dl", 0.4114), extra: ["meq/l": 0.5], plausible: 0.1...6),
            "custom_phosphate": Spec(canonical: mmol, cross: ("mg/dl", 0.3229), plausible: 0.1...6),
            "custom_zinc": Spec(canonical: umol, cross: ("ug/dl", 0.153), plausible: 2...60),
            "custom_haematocrit": Spec(canonical: "%", extra: ["l/l": 100], plausible: 8...75),
            "custom_leukocytes": count(0.05...800), "custom_platelets": count(1...3000),
            "custom_erythrocytes": Spec(canonical: "10^12/l", extra: ["/ul": 0.000_001], plausible: 0.5...10),
            "custom_mcv": Spec(canonical: "fl", extra: ["um3": 1], plausible: 40...160), "custom_mch": Spec(canonical: "pg", plausible: 10...60),
            "custom_mchc": Spec(canonical: "g/l", plausible: 200...450), "custom_rdw": Spec(canonical: "%", plausible: 8...40),
            "custom_mpv": Spec(canonical: "fl", plausible: 4...20),
            "custom_esr": Spec(canonical: "mm/h", plausible: 0...170),
            "custom_urea": Spec(canonical: mmol, cross: ("mg/dl", 1 / 6.006), plausible: 0.3...100),
            "custom_uric_acid": Spec(canonical: umol, cross: ("mg/dl", 59.48), plausible: 20...1500),
            "custom_total_protein": Spec(canonical: "g/l", plausible: 20...150), "custom_albumin": Spec(canonical: "g/l", plausible: 5...70),
            "custom_total_bilirubin": Spec(canonical: umol, cross: ("mg/dl", 17.1), plausible: 0.5...900),
            "custom_direct_bilirubin": Spec(canonical: umol, cross: ("mg/dl", 17.1), plausible: 0...700),
            "custom_alkaline_phosphatase": Spec(canonical: "u/l", extra: enzyme, plausible: 3...10_000),
            "custom_ldh": Spec(canonical: "u/l", extra: enzyme, plausible: 20...50_000),
            "custom_creatine_kinase": Spec(canonical: "u/l", extra: enzyme, plausible: 3...500_000),
            "custom_lipase": Spec(canonical: "u/l", extra: enzyme, plausible: 1...50_000), "custom_amylase": Spec(canonical: "u/l", extra: enzyme, plausible: 1...30_000),
            "custom_transferrin": Spec(canonical: "g/l", plausible: 0.2...8),
            "custom_free_t3": Spec(canonical: "pmol/l", cross: ("ng/l", 1.536), plausible: 0.3...80),
            "custom_psa": Spec(canonical: "ug/l", plausible: 0...20_000),
            "custom_inr": Spec(canonical: "", plausible: 0.5...20),
            "custom_fibrinogen": Spec(canonical: "g/l", plausible: 0.2...20),
            "custom_homocysteine": Spec(canonical: umol, cross: ("mg/l", 7.397), plausible: 1...500),
            "custom_lipoprotein_a": Spec(canonical: "mg/dl", plausible: 0...600),
            "custom_apolipoprotein_b": Spec(canonical: "g/l", plausible: 0.1...5),
            "custom_insulin": Spec(canonical: "mu/l", plausible: 0.1...1000),
            "custom_cortisol": Spec(canonical: "nmol/l", cross: ("ug/dl", 27.59), plausible: 1...3000),
            "custom_testosterone": Spec(canonical: "nmol/l", cross: ("ng/dl", 0.03467), plausible: 0.01...150),
            "resting_pulse": Spec(canonical: "bpm", plausible: 25...230), "weight": Spec(canonical: "kg", extra: ["lb": 0.45359237], plausible: 20...400),
            "height": Spec(canonical: "cm", extra: ["m": 100], plausible: 50...260), "waist": Spec(canonical: "cm", plausible: 30...250),
            "body_fat": Spec(canonical: "%", plausible: 2...75),
        ]
        for cell in ["neutrophils", "lymphocytes", "monocytes", "eosinophils", "basophils"] {
            out["custom_" + cell] = count(0...800)
            out["custom_" + cell + "_pct"] = percent
        }
        return out
    }()

    /// Grams or moles per litre.
    private static let mass: [String: Double] = ["g/l": 1, "g/dl": 10, "mg/ml": 1, "mg/dl": 1e-2, "mg/l": 1e-3, "ug/ml": 1e-3, "ug/dl": 1e-5,
                                                 "ug/l": 1e-6, "ng/dl": 1e-8, "ng/l": 1e-9]
    private static let amount: [String: Double] = ["mol/l": 1, "mmol/l": 1e-3, "umol/l": 1e-6, "nmol/l": 1e-9, "pmol/l": 1e-12]

    /// What a value printed in `unit` has to be multiplied with, or nil when the unit is not one of this marker.
    static func factor(_ markerKey: String, from unit: String) -> Double? {
        guard let spec = specs[markerKey] else { return nil }
        if unit == spec.canonical { return 1 }
        if let extra = spec.extra[unit] { return extra }
        func ratio(_ from: String, _ to: String) -> Double? {
            for table in [mass, amount] { if let a = table[from], let b = table[to] { return a / b } }
            return nil
        }
        if let same = ratio(unit, spec.canonical) { return same }
        if let cross = spec.cross, let step = unit == cross.unit ? 1 : ratio(unit, cross.unit) { return step * cross.factor }
        return nil
    }

    /// A printed value in the unit the Lab Book stores.
    static func canonical(_ markerKey: String, _ value: Double, from unit: String) -> Double? {
        if markerKey == "hba1c", unit == "%" { return (value - 2.15) * 10.929 }
        guard let factor = factor(markerKey, from: unit) else { return nil }
        return factor == 1 ? value : tidy(value * factor)
    }

    /// Floating point dust from a factor of ten must not show ("138.00000000000003").
    private static func tidy(_ value: Double) -> Double {
        guard value != 0, value.isFinite else { return value }
        let scale = pow(10, 9 - floor(log10(abs(value))))
        return (value * scale).rounded() / scale
    }

    // MARK: - Spellings

    /// The unit ids a spelling can mean, best first; empty for something that is no unit. "G/L" is giga per litre on a
    /// French sheet and grams on one printed in capitals; the marker decides.
    static func ids(_ raw: String) -> [String] {
        var text = raw.filter { !$0.isWhitespace }
        guard !text.isEmpty, text.count <= 28 else { return [] }
        if ["G/l", "G/L"].contains(text) { return ["10^9/l", "g/l"] }
        if ["T/l", "T/L"].contains(text) { return ["10^12/l"] }
        for (index, sign) in "⁰¹²³⁴⁵⁶⁷⁸⁹".enumerated() { text = text.replacingOccurrences(of: String(sign), with: "^\(index)") }
        text = text.replacingOccurrences(of: "1^1^2", with: "1^12").replacingOccurrences(of: "^1^2", with: "^12")
        text = text.precomposedStringWithCompatibilityMapping.lowercased().replacingOccurrences(of: "μ", with: "u").replacingOccurrences(of: "µ", with: "u")
        for (from, to) in cyrillic { text = text.replacingOccurrences(of: from, with: to) }
        text = text.replacingOccurrences(of: "×", with: "x").replacingOccurrences(of: "·", with: "")
        if text.hasPrefix("x10") || text.hasPrefix("*10") { text.removeFirst() }
        for (from, to) in [("10**", "10^"), ("10*", "10^"), ("10e+", "10^"), ("10e", "10^"), ("10x", "10^"), ("^^", "^"), ("mcg", "ug"), ("mcmol", "umol"), ("mcl", "ul"), ("mcu", "uu"),
                           ("mmc", "mm3"), ("mm^3", "mm3"), ("m^2", "m2"), ("m\u{b2}", "m2"), (".", "")] { text = text.replacingOccurrences(of: from, with: to) }
        if text.range(of: #"^ml/min(/1,?73(m\*?2|qm|m)?)?$"#, options: .regularExpression) != nil { return ["ml/min"] }
        if let known = spelled[text] { return known }
        return simple.contains(text) ? [text] : []
    }

    private static let cyrillic: [(String, String)] = [
        ("х10", "x10"), ("тыс", "10^3"), ("млн", "10^6"), ("мкмоль", "umol"), ("ммоль", "mmol"), ("нмоль", "nmol"), ("пмоль", "pmol"), ("моль", "mol"), ("мкг", "ug"), ("мкед", "uu"), ("мкме", "uu"),
        ("ммед", "mu"), ("мме", "mu"), ("мед", "mu"), ("ед", "u"), ("ме", "u"), ("мкл", "ul"), ("мкат", "kat"), ("дл", "dl"), ("мл", "ml"), ("нг", "ng"), ("пг", "pg"), ("мг", "mg"),
        ("мин", "min"), ("мм", "mm"), ("час", "h"), ("ч", "h"), ("фл", "fl"), ("кг", "kg"), ("г", "g"), ("м2", "m2"), ("л", "l"),
    ]

    private static let simple: Set<String> = Set(mass.keys).union(amount.keys)
        .union(["mmol/mol", "u/l", "ukat/l", "mu/l", "10^9/l", "10^12/l", "/ul", "%", "l/l", "fl", "pg", "mm/h", "ml/min", "meq/l", "um3", "bpm", "kg", "lb", "cm", "mmhg", "m"])

    private static let spelled: [String: [String]] = {
        var out: [String: [String]] = [:]
        func put(_ id: String, _ list: String) { for name in list.split(separator: " ") { out[String(name), default: []].append(id) } }
        put("ug/l", "ng/ml"); put("ng/l", "pg/ml"); put("mg/l", "ug/ml"); put("g/l", "mg/ml")
        put("u/l", "ui/l iu/l ie/l e/l units/l unit/l uil iu/li u/i iu/i")
        put("mu/l", "miu/l mui/l mie/l me/l uu/ml uiu/ml uui/ml uie/ml ue/ml miu/i mlu/l mlu/i")
        put("10^9/l", "/nl giga/l gpt/l tsd/ul tausend/ul tys/ul migliaia/ul mila/ul miles/ul mil/ul milhares/ul k/ul 10^3/ul 10^3/mm3 thou/ul thousand/ul 109/l 103/ul 10^3ul x10^3/ul 千/ul")
        put("10^12/l", "/pl tera/l tpt/l mio/ul mio/mm3 mln/ul mln/mm3 milioni/ul millones/ul milhoes/ul milhões/ul mill/ul mil/ul million/ul millions/ul m/ul 10^6/ul 10^6/mm3 1012/l 106/ul x10^6/ul 百万/ul")
        put("/ul", "/mm3 cells/ul zellen/ul celulas/ul células/ul cellules/ul cel/ul kom/ul cellule/ul 个/ul")
        put("%", "vol% percent prozent"); put("l/l", "l/1")
        put("mm/h", "mm/1h mm/std mm/hr mm/ora mm/hora mm/hour mm/1hr mm/1std mm/1sth mm/1ªh mm/1ah mm/1eh mm/godz mm/heure mm/1reh mm/1reheure")
        put("meq/l", "mval/l"); put("um3", "u3"); put("bpm", "/min min-1")
        put("mmol/mol", "mmol/molhb"); put("nmol/l", "nmol/i"); put("mmol/l", "mmol/i mmo1/l mmol/1"); put("umol/l", "umol/i umo1/l umol/1")
        put("g/dl", "g/100ml g% gr/dl g/di"); put("mg/dl", "mg/100ml mg% mg/di"); put("g/l", "gr/l")
        return out
    }()

    /// Whether something reads like the unit of a laboratory value this file does not know ("IU/mL", "mg/mmol").
    static func looksLikeUnit(_ raw: String) -> Bool {
        if !ids(raw).isEmpty { return true }
        return raw.range(of: #"^[\p{L}µμ%0-9^*.²³]{0,12}/[\p{L}µμ0-9.²³]{1,12}$"#, options: .regularExpression) != nil
            && raw.contains(where: \.isLetter) && raw.range(of: #"^\d+/\d+$"#, options: .regularExpression) == nil
    }
}
