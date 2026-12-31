import SwiftUI
import StrandDesign

/// One way out of a question that has several, as a row of a `choiceSheet`.
struct SheetChoice {
    let title: Text
    let role: ButtonRole?
    let action: () -> Void

    init(_ title: Text, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.title = title
        self.role = role
        self.action = action
    }
}

extension View {
    /// A question with several answers, slid in from below. A `confirmationDialog` on a page shows as a bubble at the
    /// page and not at the control that was tapped, so it is kept for dialogs that hang on their own button
    /// (`Tools/test_page_dialogs.py`). A plain yes or no is an `.alert`.
    ///
    /// The chosen action runs once the sheet is gone, so it may open another sheet or an alert.
    func choiceSheet(_ title: Text, isPresented: Binding<Bool>, message: Text? = nil, cancel: Text = Text("Cancel"),
                     onCancel: @escaping () -> Void = {}, choices: @escaping () -> [SheetChoice]) -> some View {
        modifier(ChoiceSheet(isPresented: isPresented, title: title, message: message, cancel: cancel,
                             onCancel: onCancel, choices: choices))
    }

    /// The same about one item. The rows get the item itself, so they do not read a state the closing sheet has cleared.
    func choiceSheet<Item>(item: Binding<Item?>, title: @escaping (Item) -> Text,
                           message: @escaping (Item) -> Text? = { _ in nil }, cancel: Text = Text("Cancel"),
                           choices: @escaping (Item) -> [SheetChoice]) -> some View {
        modifier(ItemChoiceSheet(item: item, title: title, message: message, cancel: cancel, choices: choices))
    }
}

private struct ChoiceSheet: ViewModifier {
    @Binding var isPresented: Bool
    let title: Text
    let message: Text?
    let cancel: Text
    let onCancel: () -> Void
    let choices: () -> [SheetChoice]
    @State private var picked: (() -> Void)?

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented, onDismiss: finish) {
            ChoiceSheetPage(title: title, message: message, cancel: cancel, choices: choices()) { choice in
                picked = choice?.action
                isPresented = false
            }
        }
    }

    private func finish() {
        let run = picked ?? onCancel
        picked = nil
        run()
    }
}

private struct ItemChoiceSheet<Item>: ViewModifier {
    struct Shown: Identifiable {
        let value: Item
        var id: Int { 0 }
    }

    @Binding var item: Item?
    let title: (Item) -> Text
    let message: (Item) -> Text?
    let cancel: Text
    let choices: (Item) -> [SheetChoice]
    @State private var picked: (() -> Void)?

    private var shown: Binding<Shown?> {
        Binding(get: { item.map { Shown(value: $0) } }, set: { if $0 == nil { item = nil } })
    }

    func body(content: Content) -> some View {
        content.sheet(item: shown, onDismiss: finish) { shown in
            ChoiceSheetPage(title: title(shown.value), message: message(shown.value), cancel: cancel,
                            choices: choices(shown.value)) { choice in
                picked = choice?.action
                item = nil
            }
        }
    }

    private func finish() {
        let run = picked
        picked = nil
        run?()
    }
}

private struct ChoiceSheetPage: View {
    let title: Text
    let message: Text?
    let cancel: Text
    let choices: [SheetChoice]
    /// The tapped choice, nil for the way out.
    let onPick: (SheetChoice?) -> Void
    /// The content's own height, so the sheet is as tall as its rows.
    @State private var contentHeight: CGFloat = 320

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                question
                ForEach(choices.indices, id: \.self) { row(choices[$0]) }
                Button { onPick(nil) } label: {
                    cancel
                        .font(StrandFont.body)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
            .padding(NoopMetrics.space5)
            .background(GeometryReader { Color.clear.preference(key: ChoiceSheetHeightKey.self, value: $0.size.height) })
        }
        .onPreferenceChange(ChoiceSheetHeightKey.self) { contentHeight = $0 }
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
        #if os(iOS)
        .presentationDetents([.height(min(max(contentHeight + 16, 220), 640)), .large])
        .presentationDragIndicator(.visible)
        #else
        .frame(minWidth: 380, idealHeight: min(contentHeight, 640))
        #endif
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            title
                .font(StrandFont.headline)
                .foregroundStyle(StrandPalette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            message?
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, NoopMetrics.space2)
    }

    private func row(_ choice: SheetChoice) -> some View {
        Button(role: choice.role) { onPick(choice) } label: {
            choice.title
                .font(StrandFont.body.weight(.semibold))
                .foregroundStyle(choice.role == .destructive ? StrandPalette.statusCritical : StrandPalette.textPrimary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                .padding(NoopMetrics.space3)
                .background(StrandPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: NoopMetrics.cardRadius, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct ChoiceSheetHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
