import Foundation

// MARK: - Marker dictionary (non-diagnostic)
//
// MarkerCatalog.swift — a small dictionary of common, NON-DIAGNOSTIC marker
// definitions so the user can pick a marker by name (with a sensible canonical unit
// and decimal precision prefilled) instead of typing everything free-hand.
//
// Per the Health Records design spec (2026-06-19-v5-health-records-design.md,
// §"New" and §"Non-clinical / legal framing"):
//   - This file carries no ranges. `referenceTextHint` is a neutral placeholder prompting
//     the user to copy the range FROM THEIR OWN REPORT. The general ranges a value is
//     compared with when no report range is stored live in `LabReferenceRanges`.
//   - `higherIsBetter` is intentionally `nil` for every entry: NOOP makes no value
//     judgement about a marker's direction. The field exists only so a future
//     descriptive sparkline could phrase a trend, never a clinical verdict.
//   - The catalog is NOT a gate: a user can always add a custom marker (free name +
//     unit), so the store is never limited by this dictionary.
//
// Pure data — no DB, no I/O. Mirrors the flat, deterministic style of the other
// StrandImport model files.

/// A non-diagnostic marker definition: how to label and format one marker the user
/// chooses from the picker. Carries NO clinical thresholds.
public struct MarkerDefinition: Sendable, Equatable, Codable {
    /// Stable key stored on every `LabMarker` (e.g. `"ldl"`, `"bp_systolic"`).
    public let key: String
    /// Human display name (e.g. `"LDL cholesterol"`).
    public let displayName: String
    /// Organisational category for grouping in the Lab Book.
    public let category: LabMarkerCategory
    /// Canonical unit prefilled in the editor (e.g. `"mmol/L"`, `"mmHg"`).
    public let canonicalUnit: String
    /// How many decimal places to show for this marker's values.
    public let decimals: Int
    /// Neutral placeholder prompting the user to copy the range from their own
    /// report. NOT a shipped reference range (see file header). `nil` where a range
    /// makes no sense (e.g. body measurements, notes).
    public let referenceTextHint: String?
    /// Direction hint — ALWAYS `nil` (NOOP makes no value judgement). Present only as
    /// a deliberate, documented placeholder so no caller infers a default of `true`.
    public let higherIsBetter: Bool?

    public init(
        key: String,
        displayName: String,
        category: LabMarkerCategory,
        canonicalUnit: String,
        decimals: Int,
        referenceTextHint: String? = nil,
        higherIsBetter: Bool? = nil
    ) {
        self.key = key
        self.displayName = displayName
        self.category = category
        self.canonicalUnit = canonicalUnit
        self.decimals = decimals
        self.referenceTextHint = referenceTextHint
        self.higherIsBetter = higherIsBetter
    }
}

/// The built-in, non-diagnostic marker dictionary. Extensible at runtime via custom
/// markers — see `custom(key:displayName:unit:)`.
public enum MarkerCatalog {

    /// A neutral hint shown in the range field — the user copies their own report's
    /// range here; NOOP ships none.
    private static let fromReport = "From your own report (optional)"

    /// Common markers across the categories. Order is the suggested picker order.
    /// Reference hints are neutral prompts only; `higherIsBetter` is `nil` everywhere.
    public static let builtIn: [MarkerDefinition] = [
        // Lipids (blood panel)
        .init(key: "total_cholesterol", displayName: "Total cholesterol", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "ldl", displayName: "LDL cholesterol", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "hdl", displayName: "HDL cholesterol", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "triglycerides", displayName: "Triglycerides", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 2, referenceTextHint: fromReport),
        // Glucose
        .init(key: "fasting_glucose", displayName: "Fasting glucose", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 1, referenceTextHint: fromReport),
        .init(key: "hba1c", displayName: "HbA1c", category: .bloodPanel, canonicalUnit: "mmol/mol", decimals: 0, referenceTextHint: fromReport),
        // Iron studies
        .init(key: "ferritin", displayName: "Ferritin", category: .bloodPanel, canonicalUnit: "µg/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "iron", displayName: "Serum iron", category: .bloodPanel, canonicalUnit: "µmol/L", decimals: 1, referenceTextHint: fromReport),
        .init(key: "transferrin_saturation", displayName: "Transferrin saturation", category: .bloodPanel, canonicalUnit: "%", decimals: 0, referenceTextHint: fromReport),
        .init(key: "haemoglobin", displayName: "Haemoglobin", category: .bloodPanel, canonicalUnit: "g/L", decimals: 0, referenceTextHint: fromReport),
        // Vitamins
        .init(key: "vitamin_d", displayName: "Vitamin D", category: .bloodPanel, canonicalUnit: "nmol/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "vitamin_b12", displayName: "Vitamin B12", category: .bloodPanel, canonicalUnit: "ng/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "folate", displayName: "Folate", category: .bloodPanel, canonicalUnit: "µg/L", decimals: 1, referenceTextHint: fromReport),
        // Thyroid
        .init(key: "tsh", displayName: "TSH", category: .bloodPanel, canonicalUnit: "mIU/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "free_t4", displayName: "Free T4", category: .bloodPanel, canonicalUnit: "pmol/L", decimals: 1, referenceTextHint: fromReport),
        // Inflammation
        .init(key: "crp", displayName: "C-reactive protein (CRP)", category: .bloodPanel, canonicalUnit: "mg/L", decimals: 1, referenceTextHint: fromReport),
        // Kidney
        .init(key: "egfr", displayName: "eGFR", category: .bloodPanel, canonicalUnit: "mL/min/1.73m²", decimals: 0, referenceTextHint: fromReport),
        .init(key: "creatinine", displayName: "Creatinine", category: .bloodPanel, canonicalUnit: "µmol/L", decimals: 0, referenceTextHint: fromReport),
        // Liver
        .init(key: "alt", displayName: "ALT", category: .bloodPanel, canonicalUnit: "U/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "ast", displayName: "AST", category: .bloodPanel, canonicalUnit: "U/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "ggt", displayName: "GGT", category: .bloodPanel, canonicalUnit: "U/L", decimals: 0, referenceTextHint: fromReport),
        // Electrolytes
        .init(key: "sodium", displayName: "Sodium", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "potassium", displayName: "Potassium", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 1, referenceTextHint: fromReport),
        // What a normal blood panel holds beyond the first list. Their keys are the ones `LabMarkerCsvImport.customKey`
        // makes from the English name, so readings somebody already keeps from a CSV or typed by hand go on in the same
        // series and a file imported again adds nothing twice. No general range is given for them: they are read
        // against the range the report prints, or not at all.
        // Blood count
        .init(key: "custom_leukocytes", displayName: "Leukocytes", category: .bloodPanel, canonicalUnit: "10⁹/L", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_erythrocytes", displayName: "Erythrocytes", category: .bloodPanel, canonicalUnit: "10¹²/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_haematocrit", displayName: "Haematocrit", category: .bloodPanel, canonicalUnit: "%", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_mcv", displayName: "MCV", category: .bloodPanel, canonicalUnit: "fL", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_mch", displayName: "MCH", category: .bloodPanel, canonicalUnit: "pg", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_mchc", displayName: "MCHC", category: .bloodPanel, canonicalUnit: "g/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_rdw", displayName: "RDW", category: .bloodPanel, canonicalUnit: "%", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_platelets", displayName: "Platelets", category: .bloodPanel, canonicalUnit: "10⁹/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_mpv", displayName: "MPV", category: .bloodPanel, canonicalUnit: "fL", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_neutrophils", displayName: "Neutrophils", category: .bloodPanel, canonicalUnit: "10⁹/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_neutrophils_pct", displayName: "Neutrophils %", category: .bloodPanel, canonicalUnit: "%", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_lymphocytes", displayName: "Lymphocytes", category: .bloodPanel, canonicalUnit: "10⁹/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_lymphocytes_pct", displayName: "Lymphocytes %", category: .bloodPanel, canonicalUnit: "%", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_monocytes", displayName: "Monocytes", category: .bloodPanel, canonicalUnit: "10⁹/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_monocytes_pct", displayName: "Monocytes %", category: .bloodPanel, canonicalUnit: "%", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_eosinophils", displayName: "Eosinophils", category: .bloodPanel, canonicalUnit: "10⁹/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_eosinophils_pct", displayName: "Eosinophils %", category: .bloodPanel, canonicalUnit: "%", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_basophils", displayName: "Basophils", category: .bloodPanel, canonicalUnit: "10⁹/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_basophils_pct", displayName: "Basophils %", category: .bloodPanel, canonicalUnit: "%", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_esr", displayName: "ESR", category: .bloodPanel, canonicalUnit: "mm/h", decimals: 0, referenceTextHint: fromReport),
        // Kidney, protein, liver, pancreas, muscle
        .init(key: "custom_urea", displayName: "Urea", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_uric_acid", displayName: "Uric acid", category: .bloodPanel, canonicalUnit: "µmol/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_total_protein", displayName: "Total protein", category: .bloodPanel, canonicalUnit: "g/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_albumin", displayName: "Albumin", category: .bloodPanel, canonicalUnit: "g/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_total_bilirubin", displayName: "Total bilirubin", category: .bloodPanel, canonicalUnit: "µmol/L", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_direct_bilirubin", displayName: "Direct bilirubin", category: .bloodPanel, canonicalUnit: "µmol/L", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_alkaline_phosphatase", displayName: "Alkaline phosphatase", category: .bloodPanel, canonicalUnit: "U/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_ldh", displayName: "LDH", category: .bloodPanel, canonicalUnit: "U/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_lipase", displayName: "Lipase", category: .bloodPanel, canonicalUnit: "U/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_amylase", displayName: "Amylase", category: .bloodPanel, canonicalUnit: "U/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_creatine_kinase", displayName: "Creatine kinase", category: .bloodPanel, canonicalUnit: "U/L", decimals: 0, referenceTextHint: fromReport),
        // Minerals
        .init(key: "custom_calcium", displayName: "Calcium", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_magnesium", displayName: "Magnesium", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_phosphate", displayName: "Phosphate", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_chloride", displayName: "Chloride", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_zinc", displayName: "Zinc", category: .bloodPanel, canonicalUnit: "µmol/L", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_transferrin", displayName: "Transferrin", category: .bloodPanel, canonicalUnit: "g/L", decimals: 2, referenceTextHint: fromReport),
        // Lipids beyond the first four, clotting, hormones
        .init(key: "custom_non_hdl_cholesterol", displayName: "Non-HDL cholesterol", category: .bloodPanel, canonicalUnit: "mmol/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_lipoprotein_a", displayName: "Lipoprotein(a)", category: .bloodPanel, canonicalUnit: "mg/dL", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_apolipoprotein_b", displayName: "Apolipoprotein B", category: .bloodPanel, canonicalUnit: "g/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_homocysteine", displayName: "Homocysteine", category: .bloodPanel, canonicalUnit: "µmol/L", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_inr", displayName: "INR", category: .bloodPanel, canonicalUnit: "", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_fibrinogen", displayName: "Fibrinogen", category: .bloodPanel, canonicalUnit: "g/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_free_t3", displayName: "Free T3", category: .bloodPanel, canonicalUnit: "pmol/L", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_psa", displayName: "PSA", category: .bloodPanel, canonicalUnit: "µg/L", decimals: 2, referenceTextHint: fromReport),
        .init(key: "custom_insulin", displayName: "Insulin", category: .bloodPanel, canonicalUnit: "mIU/L", decimals: 1, referenceTextHint: fromReport),
        .init(key: "custom_cortisol", displayName: "Cortisol", category: .bloodPanel, canonicalUnit: "nmol/L", decimals: 0, referenceTextHint: fromReport),
        .init(key: "custom_testosterone", displayName: "Testosterone", category: .bloodPanel, canonicalUnit: "nmol/L", decimals: 1, referenceTextHint: fromReport),
        // Blood pressure (the paired marker — see LabBookProjection.bpSystolicKey/bpDiastolicKey)
        .init(key: "bp_systolic", displayName: "Blood pressure (systolic)", category: .bloodPressure, canonicalUnit: "mmHg", decimals: 0, referenceTextHint: fromReport),
        .init(key: "bp_diastolic", displayName: "Blood pressure (diastolic)", category: .bloodPressure, canonicalUnit: "mmHg", decimals: 0, referenceTextHint: fromReport),
        .init(key: "resting_pulse", displayName: "Resting pulse", category: .bloodPressure, canonicalUnit: "bpm", decimals: 0, referenceTextHint: fromReport),
        // Body measurements
        .init(key: "weight", displayName: "Weight", category: .bodyMeasurement, canonicalUnit: "kg", decimals: 1),
        .init(key: "body_fat", displayName: "Body fat", category: .bodyMeasurement, canonicalUnit: "%", decimals: 1),
        .init(key: "waist", displayName: "Waist circumference", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "height", displayName: "Height", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        // Circumferences. Only `waist` has an Apple Health counterpart; the rest are NOOP-local, which
        // the Body page states so their absence from Health does not read as a sync fault. Sided sites
        // are separate keys rather than one key with a side field: the store projects by key, and a
        // left/right difference is only readable when each side has its own series.
        .init(key: "neck", displayName: "Neck", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "shoulders", displayName: "Shoulders", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "chest", displayName: "Chest", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        // Hevy tracks waist and abdomen as SEPARATE sites (waist at the narrowest point, abdomen at the
        // navel), and people who have been logging there have two different series. Collapsing them
        // into one key would silently merge two measurements taken at different heights.
        .init(key: "abdomen", displayName: "Abdomen", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "hips", displayName: "Hips", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "thigh_l", displayName: "Thigh (left)", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "thigh_r", displayName: "Thigh (right)", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "calf_l", displayName: "Calf (left)", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "calf_r", displayName: "Calf (right)", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "biceps_l", displayName: "Biceps (left)", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "biceps_r", displayName: "Biceps (right)", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "forearm_l", displayName: "Forearm (left)", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
        .init(key: "forearm_r", displayName: "Forearm (right)", category: .bodyMeasurement, canonicalUnit: "cm", decimals: 1),
    ]

    /// The circumference sites, in head-to-toe order — the order the capture sheet and the Body page
    /// list them in. Kept here rather than in the view so both surfaces cannot drift apart, and so a
    /// site added to the catalog appears everywhere at once.
    public static let circumferenceKeys = [
        "neck", "shoulders", "chest", "waist", "abdomen", "hips",
        "biceps_l", "biceps_r", "forearm_l", "forearm_r",
        "thigh_l", "thigh_r", "calf_l", "calf_r",
    ]

    /// Fast lookup by key. Built once from `builtIn`.
    private static let byKey: [String: MarkerDefinition] = {
        var m: [String: MarkerDefinition] = [:]
        for d in builtIn { m[d.key] = d }
        return m
    }()

    /// The built-in definition for `key`, or `nil` if it's a custom marker.
    public static func definition(for key: String) -> MarkerDefinition? {
        byKey[key]
    }

    /// Whether imports of free names treat this key as one the wearer named: everything the CSV import makes up, also where
    /// the catalogue has since learned the name.
    public static func isCustomKey(_ key: String) -> Bool { key.hasPrefix("custom_") }

    /// Build a definition for a user-added custom marker. Categorised as `.other`
    /// with no reference hint and no direction judgement — the store is never gated
    /// by the built-in dictionary.
    public static func custom(key: String, displayName: String, unit: String, decimals: Int = 1) -> MarkerDefinition {
        MarkerDefinition(
            key: key,
            displayName: displayName,
            category: .other,
            canonicalUnit: unit,
            decimals: decimals,
            referenceTextHint: nil,
            higherIsBetter: nil
        )
    }
}
