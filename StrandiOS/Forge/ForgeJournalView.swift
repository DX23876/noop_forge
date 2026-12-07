import SwiftUI
import StrandDesign
import StrandCore
import WhoopStore

/// The journal as its own page on the iPhone (journal plan 2026-12-07, section G): the day under a warm glow in
/// the journal's colour, then what went together with the days, the reminder and the caffeine log. The page used
/// to open on the What works screen with the journal on top; What works is now one tap away.
///
/// Analysis migration required: no.
struct ForgeJournalView: View {
    @EnvironmentObject private var repo: Repository
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = JournalBookModel()
    @State private var offset = 0
    @State private var dayKey = JournalBookModel.today

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                JournalDayCard(model: model, dayOffset: $offset, dayAnchor: dayKey)
                VStack(alignment: .leading, spacing: 12) {
                    JournalOverline(text: String(localized: "More"), symbol: "ellipsis.circle.fill",
                                    tint: StrandPalette.textSecondary)
                    NavigationLink { InsightsView() } label: { whatWentTogether }
                        .buttonStyle(.plain)
                    NoopCard { JournalReminderRow() }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 48)
            .background(alignment: .top) { glow }
        }
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
        .onAppear { refreshDay() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { refreshDay() } }
    }

    private func refreshDay() {
        let key = JournalBookModel.today
        if key != dayKey { dayKey = key }
    }

    /// A soft light in the journal's colour behind the header, so the page has a colour of its own.
    private var glow: some View {
        ZStack {
            RadialGradient(colors: [StrandPalette.metricAmber.opacity(0.26), .clear],
                           center: UnitPoint(x: 0.88, y: 0.12), startRadius: 0, endRadius: 280)
            RadialGradient(colors: [StrandPalette.metricRose.opacity(0.12), .clear],
                           center: UnitPoint(x: 0.15, y: 0.0), startRadius: 0, endRadius: 300)
        }
        .frame(height: 460)
        .padding(.horizontal, -20)
        .padding(.top, -110)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The way to What works: a small drawn picture and one line on what the stored effects already say.
    private var whatWentTogether: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(StrandPalette.metricPurple.opacity(0.22)).frame(width: 34, height: 34).offset(x: -8)
                Circle().fill(StrandPalette.chargeColor.opacity(0.28)).frame(width: 34, height: 34).offset(x: 8)
                Image(systemName: "sparkles")
                    .font(.system(.subheadline, weight: .bold))
                    .foregroundStyle(StrandPalette.textPrimary)
            }
            .frame(width: 56, height: 56)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(StrandPalette.surfaceInset))
            VStack(alignment: .leading, spacing: 4) {
                Text("What went together")
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.textPrimary)
                Text(verbatim: effectsLine)
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(StrandPalette.textTertiary)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(StrandPalette.surfaceRaised))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var effectsLine: String {
        let shown = Set(model.effects.filter(\.shown).map(\.behaviourId)).count
        if shown > 0 { return String(localized: "\(shown) entries went together with your days.") }
        if let next = model.progress.first {
            let name = model.entries[next.behaviourId]?.name
                ?? JournalAnswers.label(forStored: next.behaviourId, languageTag: JournalLanguage.tag)
            return [name, String(localized: "\(next.daysNeeded) more days, then a first look.")].joined(separator: ": ")
        }
        return String(localized: "After a few days of answers, this fills in.")
    }
}
