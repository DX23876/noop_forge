#if os(iOS)
import SwiftUI
import StrandCore

/// The wearer's arrangement of the Training tab (#96), kept per install in UserDefaults as the two lists
/// `TrainingTabLayout` reads back (the same keys Android keeps in its preferences). Not in the backup, like
/// every other layout preference.
@MainActor
final class ForgeTrainingLayoutStore: ObservableObject {
    static let orderKey = "forge.training.sectionOrder"
    static let hiddenKey = "forge.training.hiddenSections"
    static let shared = ForgeTrainingLayoutStore()

    @Published private(set) var layout: TrainingTabLayout

    init(defaults: UserDefaults = .standard) {
        layout = TrainingTabLayout.resolve(order: defaults.stringArray(forKey: Self.orderKey),
                                           hidden: defaults.stringArray(forKey: Self.hiddenKey))
    }

    func update(_ change: (inout TrainingTabLayout) -> Void) {
        var next = layout
        change(&next)
        layout = next
        if next.isDefault {
            UserDefaults.standard.removeObject(forKey: Self.orderKey)
            UserDefaults.standard.removeObject(forKey: Self.hiddenKey)
        } else {
            UserDefaults.standard.set(next.storedOrder, forKey: Self.orderKey)
            UserDefaults.standard.set(next.storedHidden, forKey: Self.hiddenKey)
        }
    }
}

extension TrainingTabLayout.Section {
    var title: String {
        switch self {
        case .advice: return String(localized: "Today's advice")
        case .plans: return String(localized: "Your plans")
        case .library: return String(localized: "Plan and library")
        case .muscles: return String(localized: "Muscles")
        case .body: return String(localized: "Your body")
        case .week: return String(localized: "Your week")
        }
    }

    var symbol: String {
        switch self {
        case .advice: return "lightbulb"
        case .plans: return "calendar"
        case .library: return "list.bullet"
        case .muscles: return "figure.strengthtraining.traditional"
        case .body: return "cross.case"
        case .week: return "calendar.day.timeline.left"
        }
    }
}

/// The editor: drag to reorder, the eye to hide or show, Reset back to the default. The start button is not
/// listed, it always stays on top.
struct ForgeTrainingLayoutEditor: View {
    @ObservedObject var store: ForgeTrainingLayoutStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.layout.order, id: \.self) { section in
                        let hidden = store.layout.hidden.contains(section)
                        HStack(spacing: 12) {
                            Image(systemName: section.symbol).frame(width: 24)
                                .foregroundStyle(hidden ? ForgeColor.tertiary : ForgeColor.trainingAccent)
                            Text(section.title).foregroundStyle(hidden ? ForgeColor.secondary : ForgeColor.text)
                            Spacer()
                            Button {
                                store.update { $0.setHidden(section, !hidden) }
                            } label: {
                                Image(systemName: hidden ? "eye.slash" : "eye")
                                    .foregroundStyle(hidden ? ForgeColor.tertiary : ForgeColor.text)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text(hidden ? String(localized: "Show") : String(localized: "Hide")))
                        }
                        .accessibilityValue(Text(hidden ? String(localized: "Hidden") : ""))
                    }
                    .onMove { from, to in store.update { $0.move(fromOffsets: from, toOffset: to) } }
                } footer: {
                    Text("Drag to change the order. Start training always stays on top.")
                }
                if !store.layout.isDefault {
                    Section {
                        Button(String(localized: "Reset")) { store.update { $0 = .standard } }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(String(localized: "Arrange page"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Done")) { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
#endif
