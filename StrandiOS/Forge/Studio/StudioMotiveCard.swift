#if os(iOS)
import SwiftUI
import StrandTraining

// The builder's "What should it bring you?" step (round-2 plan C.P2.6): up to three reasons in six groups, or the
// wearer's own words. Optional: the step can be passed with nothing picked.
//
// Analysis migration required: no.

struct StudioMotiveCard: View {
    @Binding var motives: [StudioMotive]
    @Binding var ownWhy: String
    @State private var writing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(String(localized: "Pick up to three, or write your own."))
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            ForEach(StudioMotive.Group.allCases, id: \.self) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(StudioMotiveText.group(group)).font(ForgeFont.section).foregroundStyle(ForgeColor.text)
                    ForgeFlowLayout(spacing: 8) {
                        ForEach(StudioMotive.allCases.filter { $0.group == group }, id: \.self) { motive in
                            chip(motive)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(.snappy) { writing.toggle() }
                } label: {
                    Label(String(localized: "In my own words"), systemImage: "pencil")
                        .font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.effortInk)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                if writing || !ownWhy.isEmpty {
                    TextField(String(localized: "For example: keep up with my kids"), text: $ownWhy, axis: .vertical)
                        .lineLimit(2...4)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous)
                            .fill(ForgeColor.raised))
                        .onChange(of: ownWhy) { _, text in
                            if text.count > StudioMotive.maxOwnWhy { ownWhy = String(text.prefix(StudioMotive.maxOwnWhy)) }
                        }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: motives)
    }

    private func chip(_ motive: StudioMotive) -> some View {
        let picked = motives.contains(motive)
        let full = motives.count >= StudioMotive.maxPicked
        return Button {
            if picked { motives.removeAll { $0 == motive } } else if !full { motives.append(motive) }
        } label: {
            Text(StudioMotiveText.title(motive))
                .font(.system(.callout, weight: picked ? .semibold : .regular))
                .padding(.horizontal, 14).frame(minHeight: 44)
                .foregroundStyle(picked ? ForgeColor.onTrainingAccent : ForgeColor.text)
                .background(Capsule().fill(picked ? ForgeColor.trainingAccent : ForgeColor.raised))
        }
        .buttonStyle(.plain)
        .disabled(!picked && full)
        .opacity(!picked && full ? 0.5 : 1)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

enum StudioMotiveText {
    static func group(_ g: StudioMotive.Group) -> String {
        switch g {
        case .everyday: return String(localized: "Everyday")
        case .feeling: return String(localized: "Feeling")
        case .body: return String(localized: "Body")
        case .health: return String(localized: "Health")
        case .performance: return String(localized: "Performance")
        case .together: return String(localized: "Together")
        }
    }

    static func title(_ m: StudioMotive) -> String {
        switch m {
        case .stairs: return String(localized: "Take the stairs easily")
        case .playWithKids: return String(localized: "Play with my kids")
        case .back: return String(localized: "A back that holds up")
        case .energy: return String(localized: "More energy")
        case .mood: return String(localized: "Better mood")
        case .stress: return String(localized: "Less stress")
        case .sleep: return String(localized: "Sleep better")
        case .clothesFit: return String(localized: "Clothes fit better")
        case .feelAttractive: return String(localized: "Feel better and more attractive")
        case .confident: return String(localized: "More confident")
        case .bloodPressure: return String(localized: "Blood pressure")
        case .knees: return String(localized: "Easier on my knees")
        case .breathingPauses: return String(localized: "Fewer breathing pauses at night")
        case .ageLess: return String(localized: "A younger AgeLess")
        case .stronger: return String(localized: "Stronger")
        case .faster: return String(localized: "Faster")
        case .race: return String(localized: "A race")
        case .club: return String(localized: "My club or team")
        case .friends: return String(localized: "Time with friends")
        }
    }

    /// The weekly line for a reason the app cannot read against: the wearer's reason, never a promise.
    static func line(_ motive: StudioMotive?, ownWhy: String?) -> String? {
        if let motive { return String(localized: "Your reason: “\(title(motive)).”") }
        guard let ownWhy else { return nil }
        return String(localized: "Your reason: “\(ownWhy)”")
    }

    /// "You wanted to sleep better: 7h 10m a night this week, 25m more than in your first plan week." (S48)
    static func sleepLine(_ r: StudioMotiveReading) -> String {
        let f = DateComponentsFormatter()
        f.allowedUnits = [.hour, .minute]
        f.unitsStyle = .abbreviated
        let now = f.string(from: (r.now * 3_600).rounded()) ?? ""
        guard let change = r.change else {
            return String(localized: "You wanted to sleep better: \(now) a night this week.")
        }
        let by = f.string(from: (abs(change) * 3_600 / 60).rounded() * 60) ?? ""
        return change > 0
            ? String(localized: "You wanted to sleep better: \(now) a night this week, \(by) more than in your first plan week.")
            : String(localized: "You wanted to sleep better: \(now) a night this week, \(by) less than in your first plan week.")
    }

    /// "You wanted less stress: day stress 42 on average this week, 5 lower than in your first plan week." (S48)
    static func stressLine(_ r: StudioMotiveReading) -> String {
        let now = Int(r.now.rounded())
        guard let change = r.change else {
            return String(localized: "You wanted less stress: day stress \(now) on average this week.")
        }
        let by = Int(abs(change).rounded())
        return change < 0
            ? String(localized: "You wanted less stress: day stress \(now) on average this week, \(by) lower than in your first plan week.")
            : String(localized: "You wanted less stress: day stress \(now) on average this week, \(by) higher than in your first plan week.")
    }

    /// "Your race: 23 days to go." (S48)
    static func raceLine(days: Int) -> String {
        let f = DateComponentsFormatter()
        f.allowedUnits = [.day]
        f.unitsStyle = .full
        let left = f.string(from: Double(days) * 86_400) ?? "\(days)"
        return String(localized: "Your race: \(left) to go.")
    }
}
#endif
