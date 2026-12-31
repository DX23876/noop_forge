import SwiftUI
import StrandDesign
import StrandAnalytics
import WhoopStore

/// The packs as a row of cards above the areas.
struct LongTermStartPacksRow: View {
    @FollowsSettings private var followed
    let packs: [LongTermStartPack]
    var onAdded: () -> Void = {}
    @State private var open: LongTermStartPack?

    var body: some View {
        if !packs.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Start packs").strandOverline().padding(.horizontal, 2)
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(packs) { pack in
                            Button { open = pack } label: { card(pack) }.buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .sheet(item: $open) { pack in LongTermStartPackSheet(pack: pack, onAdded: onAdded) }
        }
    }

    private func card(_ pack: LongTermStartPack) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(pack.title, systemImage: pack.icon).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
            Text(verbatim: LongTermStartPack.goalLine(pack.goal))
                .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary).lineLimit(1)
            // The measuring weekly goal says what the goal line already says; only the extras are new.
            ForEach(pack.extraWeekly) { goal in
                Text(GoalFormat.title(goal)).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text("Look").font(StrandFont.caption.weight(.semibold)).foregroundStyle(StrandPalette.accent)
        }
        .frame(width: 220, height: 130, alignment: .topLeading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: NoopMetrics.groupedRadius, style: .continuous)
            .fill(StrandPalette.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: NoopMetrics.groupedRadius, style: .continuous)
            .strokeBorder(StrandPalette.hairline, lineWidth: 1))
    }
}

struct LongTermStartPackSheet: View {
    @FollowsSettings private var followed
    let pack: LongTermStartPack
    var onAdded: () -> Void = {}

    @EnvironmentObject private var repo: Repository
    @ObservedObject private var goals = CoachGoalStore.shared
    @ObservedObject private var periodStore = PeriodGoalStore.shared
    @ObservedObject private var tracking = GoalTrackingStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<UUID> = []
    @State private var message: String?

    private var sameGoal: CoachGoal? {
        pack.sameGoal(in: goals)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(pack.goal.title) { Text(verbatim: LongTermStartPack.goalLine(pack.goal)) }
                    if let same = sameGoal {
                        Text("“\(same.title)” already measures this.")
                            .font(StrandFont.caption).foregroundStyle(StrandPalette.statusWarningForeground)
                    }
                } header: {
                    Text("Long-term goal")
                }
                Section {
                    if let measuring = pack.measuringWeekly {
                        LabeledContent(GoalFormat.title(measuring)) {
                            Text("Measures the goal").font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                        }
                    }
                    ForEach(pack.extraWeekly) { goal in
                        Toggle(isOn: Binding(get: { chosen.contains(goal.id) },
                                             set: { if $0 { chosen.insert(goal.id) } else { chosen.remove(goal.id) } })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(GoalFormat.title(goal))
                                if let refused = periodStore.canAdd(goal) {
                                    Text(verbatim: refused.words).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Every week")
                } footer: {
                    Text("Values are read from your last weeks. You can change each goal later.")
                }
                if let message { Section { Text(message).foregroundStyle(StrandPalette.statusCritical) } }
            }
            // A large title: inline, "Cancel" and "Add" left a pack name like "Kraft aufbauen" no room.
            .forgeListBackground()
            .navigationTitle(pack.title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add() }.disabled(sameGoal != nil)
                }
            }
            .onAppear { chosen = Set(pack.extraWeekly.filter { periodStore.canAdd($0) == nil }.map(\.id)) }
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #endif
    }

    private func add() {
        switch pack.add(chosen: chosen, goals: goals, periods: periodStore, today: Repository.localDayKey(Date())) {
        case .goalLimit?:
            message = String(localized: "Close or set aside a goal first, or raise the limit in the goal settings.")
            return
        case .periodLimit?:
            message = String(localized: "You have reached your limit of \(GoalPrefs.periodLimit) weekly and monthly goals.")
            return
        case nil:
            break
        }
        StrandHaptic.commit.play()
        Task { await tracking.refresh(repo: repo) }
        onAdded()
        dismiss()
    }
}
