import AppIntents
import SwiftUI
import WidgetKit

/// The everyday actions in Control Center, on the lock screen and on the Action button (iOS 18). Three open the app on
/// their page, three store without opening it; what they show was written by the app (`QuickControlState`).
@available(iOS 18.0, *)
struct NOOPQuickControls: WidgetBundle {
    var body: some Widget {
        StartWorkoutControl()
        FastControl()
        LogWaterControl()
        LogFoodControl()
        CounterControl()
        MarkMomentControl()
    }
}

@available(iOS 18.0, *)
struct StartWorkoutControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: QuickControlState.workoutKind, provider: LastSportValue()) { sport in
            ControlWidgetButton(action: StartWorkoutControlIntent()) {
                Label {
                    Text("Start workout")
                    if let sport { Text(verbatim: sport) }
                } icon: {
                    Image(systemName: "figure.run")
                }
            }
        }
        .displayName("Start workout")
        .description("Starts the activity you used last.")
    }
}

@available(iOS 18.0, *)
struct LastSportValue: ControlValueProvider {
    var previewValue: String? { nil }
    func currentValue() async throws -> String? { QuickControlState.lastSport }
}

@available(iOS 18.0, *)
struct FastControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: QuickControlState.fastKind, provider: FastRunsValue()) { runs in
            ControlWidgetToggle("Fasting", isOn: runs, action: FastControlIntent()) { on in
                Label(on ? "Running" : "Off", systemImage: "timer")
            }
        }
        .displayName("Fasting")
        .description("Starts and ends a fast.")
    }
}

@available(iOS 18.0, *)
struct FastRunsValue: ControlValueProvider {
    var previewValue: Bool { false }
    func currentValue() async throws -> Bool { QuickControlState.fastRuns }
}

/// One cup in the wearer's unit.
@available(iOS 18.0, *)
struct LogWaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: QuickControlState.waterKind, provider: WaterCupValue()) { cup in
            ControlWidgetButton(action: LogWaterControlIntent()) {
                Label {
                    Text("Log Water")
                    if let cup { Text(verbatim: cup) }
                } icon: {
                    Image(systemName: "drop.fill")
                }
            }
        }
        .displayName("Log Water")
        .description("Logs one cup of water.")
    }
}

/// The cup's size from the Log widget's water tile. Without the tile water is switched off in the app. The day's total
/// stays out: a control is not redrawn at midnight and would show yesterday's.
@available(iOS 18.0, *)
struct WaterCupValue: ControlValueProvider {
    var previewValue: String? { nil }

    func currentValue() async throws -> String? {
        guard let shown = QuickLogWidgetSnapshot.load() else { return nil }
        guard let water = shown.tile("water", at: Date()) else { return String(localized: "Off") }
        return water.detail
    }
}

@available(iOS 18.0, *)
struct LogFoodControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: QuickControlState.foodKind) {
            ControlWidgetButton(action: LogFoodControlIntent()) {
                Label("Log food", systemImage: "fork.knife")
            }
        }
        .displayName("Log food")
        .description("Opens Forge where you add food.")
    }
}

@available(iOS 18.0, *)
struct CounterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: QuickControlState.counterKind) {
            ControlWidgetButton(action: CounterControlIntent()) {
                Label("Quick counter", systemImage: "plus.circle")
            }
        }
        .displayName("Quick counter")
        .description("Opens the quick counter.")
    }
}

@available(iOS 18.0, *)
struct MarkMomentControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: QuickControlState.momentKind) {
            ControlWidgetButton(action: MarkMomentControlIntent()) {
                Label("Mark a moment", systemImage: "mappin.and.ellipse")
            }
        }
        .displayName("Mark a moment")
        .description("Puts a marker on today's timeline.")
    }
}
