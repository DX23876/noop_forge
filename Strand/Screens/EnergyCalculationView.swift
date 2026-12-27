import SwiftUI
import StrandAnalytics
import StrandDesign
import WhoopStore
import StrandCore

// EnergyCalculationView.swift — "how do you know?", one level below "how much?".
//
// This was a DisclosureGroup at the bottom of the Energy detail screen. Everything in it is worth
// keeping and none of it is worth competing with the day's figure for the reader's first glance:
// a model generation, a weight source and a calibration factor are what someone comes looking for
// deliberately, on the day they distrust the number, and never otherwise. Nothing was dropped in
// the move — the row that leads here says which source and how much of the day it covered, which
// is the part that answers the question most of the time.

extension EnergyProvenance {
    static func confidenceColor(_ confidence: ScoreConfidence) -> Color {
        switch confidence {
        case .solid:       return StrandPalette.statusPositive
        case .building:    return StrandPalette.statusWarning
        case .calibrating: return StrandPalette.textTertiary
        }
    }
}

/// Where the day's figure came from, what it was calibrated against, and the separate long-horizon
/// estimate that never touches it.
struct EnergyCalculationView: View {
    let summary: DailyEnergySummary
    /// Body weights on this screen follow Settings › Units; observed so a switch redraws it.
    @AppStorage(UnitPrefs.systemKey) private var bodyUnitsRaw = UnitSystem.metric.rawValue
    private var bodyUnits: UnitSystem { UnitSystem(rawValue: bodyUnitsRaw) ?? .metric }

    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore

    @State private var calibration = EnergyCalibrationViewState.off
    @State private var adaptiveEstimate: AdaptiveExpenditureEstimate?
    @State private var updatingCalibration = false
    @State private var loaded = false
    /// The day's stored model row, for the aerobic ceiling its workouts were priced with.
    @State private var modelRow: WhoopDailyEnergyRow?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NoopMetrics.sectionGap) {
                SectionHeader("How this was calculated",
                              overline: "Energy",
                              trailing: EnergyProvenance.confidenceLabel(summary.confidence))
                NoopCard(tint: StrandPalette.energyHighlight) {
                    VStack(alignment: .leading, spacing: 10) { provenanceRows }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                calibrationSection
                if let adaptiveEstimate { adaptiveComparison(adaptiveEstimate) }
            }
            .padding(NoopMetrics.screenPadding)
        }
        .navigationTitle(Text("Calculation"))
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
        .task { await load() }
    }

    /// The rows both phones show (`EnergyCalculationRows`).
    private var provenanceRows: some View {
        itemRows(EnergyCalculationRows.provenance(summary, model: modelRow, heightCm: profile.heightCm, bodyUnits: bodyUnits))
    }

    private func itemRows(_ items: [EnergyCalculationRows.Item]) -> some View {
        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
            if let label = item.label { row(verbatim: label, item.value ?? "") }
            if let text = item.note { note(verbatim: text) }
        }
    }

    private var calibrationSection: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            SectionHeader("Calibration", trailing: calibrationLabel(calibration.status))
            NoopCard {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Calibrate against Apple Watch", isOn: Binding(
                        get: { calibration.status == .active || calibration.status == .learning },
                        set: { enabled in Task { await setCalibration(enabled) } }))
                        .disabled(updatingCalibration)
                    if let factor = calibration.factor {
                        row("Applied factor", "×" + factor.formatted(.number.precision(.fractionLength(3))))
                    }
                    if calibration.sampleDays > 0 {
                        row("Days", "\(calibration.sampleDays) · \(calibration.sampleBuckets) samples")
                    }
                    note("A bounded reference multiplier on ACTIVE energy only. Apple stays a reference; it never replaces the strap's own measurement.")
                    if calibration.status == .active || calibration.status == .paused {
                        Button("Reset", role: .destructive) {
                            Task {
                                updatingCalibration = true
                                calibration = await repo.resetEnergyCalibration()
                                updatingCalibration = false
                            }
                        }
                        .disabled(updatingCalibration)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// A long-horizon comparison, never a replacement for today's WHOOP estimate. It appears only
    /// after enough complete nutrition and weight history exists; absence is quieter and more honest
    /// than a permanently "learning" card for users who do not track food.
    private func adaptiveComparison(_ estimate: AdaptiveExpenditureEstimate) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            SectionHeader("Adaptive expenditure", trailing: EnergyCalculationRows.adaptiveConfidence(estimate.confidence))
            NoopCard {
                VStack(alignment: .leading, spacing: 8) {
                    itemRows(EnergyCalculationRows.adaptive(estimate, scaleApplies: summary.scaleCorrectionFactor != nil))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func row(_ label: LocalizedStringKey, _ value: String) -> some View { row(Text(label), value) }
    private func row(verbatim label: String, _ value: String) -> some View { row(Text(verbatim: label), value) }

    private func row(_ label: Text, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            label.font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            Spacer(minLength: 8)
            Text(value).font(StrandFont.caption).foregroundStyle(StrandPalette.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View { note(Text(text)) }
    private func note(verbatim text: String) -> some View { note(Text(verbatim: text)) }

    private func note(_ text: Text) -> some View {
        text
            .font(StrandFont.caption)
            .foregroundStyle(StrandPalette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func calibrationLabel(_ status: EnergyCalibrationStatus) -> String {
        switch status {
        case .off:      return String(localized: "Off")
        case .learning: return String(localized: "Learning")
        case .active:   return String(localized: "Active")
        case .paused:   return String(localized: "Paused")
        }
    }

    private func load() async {
        guard !loaded else { return }
        loaded = true
        calibration = await repo.energyCalibrationState()
        adaptiveEstimate = await repo.adaptiveExpenditureEstimate()
        modelRow = await repo.whoopEnergyRow(day: summary.day)
    }

    private func setCalibration(_ enabled: Bool) async {
        guard !updatingCalibration else { return }
        updatingCalibration = true
        calibration = await repo.setEnergyCalibrationEnabled(
            enabled, profile: Repository.analyticsProfile(profile))
        updatingCalibration = false
    }
}
