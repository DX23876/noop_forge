import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// The beat for the steps in the workout settings: the switch, what is usual and what the beat will be, or counting by hand
/// while there are too few runs. Only where the wearer runs.
///
/// Analysis migration required: no.
struct WorkoutStepBeatSection: View {
    /// The voice has the same switch above when it is on.
    let asksForSpeaker: Bool
    @AppStorage(StepBeatSettings.onKey) private var isOn = false
    @AppStorage(StepBeatSettings.aimKey) private var aim = StepBeat.Aim.hold.rawValue
    @AppStorage(StepBeatSettings.stepsKey) private var steps = 0
    @AppStorage(StepBeatSettings.oneFootKey) private var oneFoot = false
    @AppStorage(StepBeatSettings.everySecondKey) private var everySecond = false
    @AppStorage(WorkoutFeedbackPreferences.speakerKey) private var speaker = false
    @State private var fromRuns: StepBeat.Usual?
    @State private var isRead = false

    private var usual: StepBeat.Usual? { fromRuns ?? (steps > 0 ? StepBeat.counted(steps, oneFoot: oneFoot) : nil) }

    /// The two core sentences under the switch, one blank line apart.
    private var beatFooterText: String {
        [RunningText.Beat.method.words, RunningText.Beat.promise.words].joined(separator: String(repeating: Character(UnicodeScalar(10)), count: 2))
    }

    var body: some View {
        Section {
            Toggle(isOn: $isOn) { Text(verbatim: RunningText.Beat.title.words) }
            if isOn, isRead {
                if fromRuns == nil { countRows }
                if let usual {
                    note(RunningText.Beat.usual(usual).words)
                    Picker("Aim", selection: $aim) {
                        Text("Hold the rhythm").tag(StepBeat.Aim.hold.rawValue)
                        Text("A little quicker").tag(StepBeat.Aim.quicker.rawValue)
                    }
                    .pickerStyle(.segmented)
                    note(RunningText.Beat.target(StepBeat.target(usual, aim: StepBeat.Aim(rawValue: aim) ?? .hold), usual: usual.cadence).words)
                    Toggle("Only on every second step", isOn: $everySecond)
                    if asksForSpeaker { Toggle("Allow speaker", isOn: $speaker) }
                }
            }
        } footer: {
            if isOn {
                Text(verbatim: beatFooterText)
            }
        }
        .task {
            guard !isRead else { return }
            if let store = await AppModel.shared?.repo.storeHandle() {
                fromRuns = await RunningBook.cadence(store: store, now: Int(Date.now.timeIntervalSince1970), timeZone: .current)
            }
            isRead = true
        }
    }

    @ViewBuilder private var countRows: some View {
        note(RunningText.Beat.count.words)
        LabeledContent("Steps in 30 seconds") {
            TextField("Steps in 30 seconds", value: $steps, format: .number)
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
        }
        Picker("Counted", selection: $oneFoot) {
            Text("Both feet").tag(false)
            Text("One foot").tag(true)
        }
        .pickerStyle(.segmented)
        if steps > 0, StepBeat.counted(steps, oneFoot: oneFoot) == nil {
            Text("That is no running rhythm. Count again and check whether you counted one foot or both.")
                .font(StrandFont.footnote).foregroundStyle(StrandPalette.statusWarningForeground)
        }
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
    }
}
