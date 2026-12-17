#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore

/// Navigation prototype (feature/nav-prototype): tomorrow morning's Charge estimate on the Sleep tab, where the
/// evening decision is made, instead of four taps deep under Help. Same forecaster and inputs as the scoring-model
/// page (`IntelligenceView.forecast`); hidden until there are enough scored nights to anchor it.
struct ForgeTomorrowChargeCard: View {
    @EnvironmentObject private var engine: IntelligenceEngine
    @EnvironmentObject private var repo: Repository

    /// The engine's scored nights when it has them, otherwise the stored days the rings read (oldest first).
    private var forecast: RecoveryForecast? {
        let charge: [Double], effort: [Double], sleeps: [Double], todayEffort: Double?
        if engine.results.isEmpty {
            let days = repo.days
            charge = days.compactMap(\.recovery)
            effort = days.compactMap(\.strain)
            sleeps = days.compactMap(\.totalSleepMin)
            todayEffort = days.last?.strain
        } else {
            charge = engine.results.compactMap { $0.recovery }.reversed()
            effort = engine.results.compactMap { $0.strain }.reversed()
            sleeps = engine.results.compactMap { $0.sleepMin }
            todayEffort = engine.results.first?.strain
        }
        let planned = sleeps.isEmpty ? RecoveryForecaster.defaultNeedHours : (sleeps.reduce(0, +) / Double(sleeps.count)) / 60.0
        return RecoveryForecaster.forecast(recentCharge: charge, recentEffort: effort,
                                           todayEffort: todayEffort, plannedSleepHours: planned)
    }

    var body: some View {
        if let f = forecast {
            let value = Int(f.charge.rounded())
            let band = Int(f.band.rounded())
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 16) {
                    ZStack {
                        Circle().stroke(ForgeColor.charge.opacity(0.16), lineWidth: 8)
                        Circle().trim(from: 0, to: min(max(f.charge / 100, 0), 1))
                            .stroke(ForgeColor.charge, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(value)").font(ForgeFont.figure(24)).foregroundStyle(ForgeColor.chargeInk)
                    }
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tomorrow morning").font(.system(.body, weight: .semibold)).foregroundStyle(ForgeColor.text)
                        Text("Charge about \(value), give or take \(band)")
                            .font(.system(.subheadline)).foregroundStyle(ForgeColor.secondary)
                    }
                    Spacer(minLength: 0)
                }
                Rectangle().fill(ForgeColor.separator).frame(height: 0.5)
                Text("If you sleep about \(Self.hours(f.plannedSleepHours)) tonight. An estimate from today's effort and your last \(f.nights) nights, not a measurement.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .forgeCard(radius: ForgeRadius.card, padding: 16)
            .accessibilityElement(children: .combine)
        }
    }

    private static func hours(_ h: Double) -> String {
        let total = Int((h * 60).rounded())
        return "\(total / 60) h \(String(format: "%02d", total % 60)) min"
    }
}
#endif
