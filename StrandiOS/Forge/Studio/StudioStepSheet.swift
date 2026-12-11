#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// One endurance step (ui-brief.md §6): what kind of step, how long (time, distance, until the heart rate is low, or
// open) and what it aims for. Simple mode offers the seven feelings; Detailed adds zone, pace, heart rate and, for
// cycling and rowing, power. Every change writes through at once; the sheet has only Done.
//
// Analysis migration required: no.

struct StudioStepSheet: View {
    @Binding var step: StudioStep
    let family: PlannedDay.Family
    let detailed: Bool
    @Environment(\.dismiss) private var dismiss

    private enum LengthKind: String, CaseIterable, Identifiable {
        case time, distance, heartRate, open
        var id: String { rawValue }
    }

    private enum TargetKind: String, CaseIterable, Identifiable {
        case feeling, zone, pace, heartRate, power
        var id: String { rawValue }
    }

    private var usesPower: Bool { family == .cycling || family == .rowing }
    private var usesPace: Bool { [.running, .walking, .hiking, .swimming, .rowing].contains(family) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(String(localized: "Step"), selection: $step.role) {
                        ForEach(StudioStep.Role.allCases, id: \.self) { Text(StudioStepText.role($0)).tag($0) }
                    }
                }
                lengthSection
                targetSection
            }
            .scrollContentBackground(.hidden)
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(StudioStepText.role(step.role))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done")) { dismiss() }
                }
            }
        }
        .tint(ForgeColor.trainingAccent)
    }

    // MARK: Length

    private var lengthKind: Binding<LengthKind> {
        Binding(get: {
            switch step.length {
            case .seconds: return .time
            case .meters: return .distance
            case .untilHeartRateBelow: return .heartRate
            case .open: return .open
            }
        }, set: { kind in
            switch kind {
            case .time: step.length = .seconds(300)
            case .distance: step.length = .meters(1000)
            case .heartRate: step.length = .untilHeartRateBelow(bpm: 120, maxSeconds: 180)
            case .open: step.length = .open
            }
        })
    }

    private var lengthSection: some View {
        Section(String(localized: "How long")) {
            Picker(String(localized: "How long"), selection: lengthKind) {
                Text(String(localized: "Time")).tag(LengthKind.time)
                Text(String(localized: "Distance")).tag(LengthKind.distance)
                if detailed { Text(String(localized: "Heart rate")).tag(LengthKind.heartRate) }
                Text(String(localized: "Open")).tag(LengthKind.open)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            switch step.length {
            case .seconds(let s):
                Stepper(value: Binding(get: { s }, set: { step.length = .seconds(max(5, $0)) }),
                        in: 5...14_400, step: s < 120 ? 5 : (s < 600 ? 30 : 60)) {
                    labeled(String(localized: "Duration"), StudioStepText.length(step.length))
                }
            case .meters(let m):
                Stepper(value: Binding(get: { m }, set: { step.length = .meters(max(50, $0)) }),
                        in: 50...100_000, step: m < 1000 ? 50 : (m < 5000 ? 100 : 500)) {
                    labeled(String(localized: "Distance"), StudioStepText.length(step.length))
                }
            case .untilHeartRateBelow(let bpm, let cap):
                Stepper(value: Binding(get: { bpm }, set: { step.length = .untilHeartRateBelow(bpm: $0, maxSeconds: cap) }),
                        in: 80...170, step: 5) {
                    labeled(String(localized: "Until the pulse is below"), "\(bpm) bpm")
                }
                Stepper(value: Binding(get: { cap }, set: { step.length = .untilHeartRateBelow(bpm: bpm, maxSeconds: $0) }),
                        in: 30...600, step: 15) {
                    labeled(String(localized: "At most"), StudioStepText.length(.seconds(cap)))
                }
            case .open:
                Text(String(localized: "You end this step yourself."))
                    .font(.system(.footnote)).foregroundStyle(ForgeColor.secondary)
            }
        }
    }

    // MARK: Target

    private var targetKind: Binding<TargetKind> {
        Binding(get: {
            switch step.target {
            case .zone: return .zone
            case .pace: return .pace
            case .heartRate: return .heartRate
            case .power: return .power
            default: return .feeling
            }
        }, set: { kind in
            let effort = step.target?.effort ?? .easy
            switch kind {
            case .feeling: step.target = .effort(effort)
            case .zone: step.target = .zone(effort.zone)
            case .pace: step.target = .pace(fastS: 330, slowS: 360)
            case .heartRate: step.target = .heartRate(low: 130, high: 145)
            case .power: step.target = .power(low: 180, high: 210)
            }
        })
    }

    private var targetSection: some View {
        Section(String(localized: "Aim")) {
            if detailed {
                Picker(String(localized: "Aim by"), selection: targetKind) {
                    Text(String(localized: "Feeling")).tag(TargetKind.feeling)
                    Text(String(localized: "Zone")).tag(TargetKind.zone)
                    if usesPace { Text(String(localized: "Pace")).tag(TargetKind.pace) }
                    Text(String(localized: "Pulse")).tag(TargetKind.heartRate)
                    if usesPower { Text(String(localized: "Power")).tag(TargetKind.power) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            switch step.target {
            case .zone(let z):
                Picker(String(localized: "Zone"), selection: Binding(get: { z }, set: { step.target = .zone($0) })) {
                    ForEach(1...5, id: \.self) { Text(String(localized: "Zone \($0)")).tag($0) }
                }
            case .pace(let fast, let slow):
                Stepper(value: Binding(get: { fast }, set: { step.target = .pace(fastS: $0, slowS: max($0 + 5, slow)) }),
                        in: 120...900, step: 5) {
                    labeled(String(localized: "Fastest"), StudioStepText.pace(fast) + " /km")
                }
                Stepper(value: Binding(get: { slow }, set: { step.target = .pace(fastS: min(fast, $0 - 5), slowS: $0) }),
                        in: 125...905, step: 5) {
                    labeled(String(localized: "Slowest"), StudioStepText.pace(slow) + " /km")
                }
            case .heartRate(let low, let high):
                Stepper(value: Binding(get: { low }, set: { step.target = .heartRate(low: $0, high: max($0 + 2, high)) }),
                        in: 60...210) { labeled(String(localized: "From"), "\(low) bpm") }
                Stepper(value: Binding(get: { high }, set: { step.target = .heartRate(low: min(low, $0 - 2), high: $0) }),
                        in: 62...212) { labeled(String(localized: "To"), "\(high) bpm") }
            case .power(let low, let high):
                Stepper(value: Binding(get: { low }, set: { step.target = .power(low: $0, high: max($0 + 5, high)) }),
                        in: 30...1500, step: 5) { labeled(String(localized: "From"), "\(low) W") }
                Stepper(value: Binding(get: { high }, set: { step.target = .power(low: min(low, $0 - 5), high: $0) }),
                        in: 35...1505, step: 5) { labeled(String(localized: "To"), "\(high) W") }
            default:
                feelingPicker
            }
        }
    }

    /// The seven feelings as a native inline list, the chosen one ticked.
    private var feelingPicker: some View {
        Picker(String(localized: "Feeling"), selection: Binding(
            get: { step.target?.effort ?? .easy },
            set: { step.target = .effort($0) })) {
            ForEach(StudioEffort.allCases, id: \.self) { effort in
                Text(StudioKind.effortWord(effort)).tag(effort)
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(ForgeColor.secondary)
        }
    }
}
#endif
