#if os(iOS)
import SwiftUI
import StrandDesign

/// Something the app read from words: a line typed into the plus, a spoken set, a value on a lab report. It says what it
/// understood and the words it came from, asks for what is missing, and saves nothing before the yes.
///
/// `fields` is whatever is still open: a number, a choice, a name. The card draws it between the reading and the button.
///
/// Analysis migration required: no.
struct ForgeReadCard<Fields: View>: View {
    /// What it is ("Weight", "Bench press").
    let title: String
    /// The reading, with its unit ("82.4 kg", "3 × 8 at 60 kg").
    let value: String
    /// The words it came from, as they were typed, said or printed.
    var from: String?
    /// Why this one is not certain ("Did you mean this?").
    var doubt: String?
    /// What the core will not accept, beside the field it is about.
    var refusal: String?
    let yes: String
    var no: String?
    var enabled = true
    var tint: Color = ForgeColor.accent
    var onYes: () -> Void
    var onNo: () -> Void = {}
    @ViewBuilder var fields: () -> Fields

    init(title: String, value: String, from: String? = nil, doubt: String? = nil, refusal: String? = nil, yes: String, no: String? = nil,
         enabled: Bool = true, tint: Color = ForgeColor.accent, onYes: @escaping () -> Void, onNo: @escaping () -> Void = {},
         @ViewBuilder fields: @escaping () -> Fields) {
        self.title = title
        self.value = value
        self.from = from
        self.doubt = doubt
        self.refusal = refusal
        self.yes = yes
        self.no = no
        self.enabled = enabled
        self.tint = tint
        self.onYes = onYes
        self.onNo = onNo
        self.fields = fields
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(ForgeFont.overDate).foregroundStyle(ForgeColor.secondary)
                Text.forgeFigure(value, 22).foregroundStyle(ForgeColor.text)
                if let from {
                    Text(verbatim: from).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                if let doubt {
                    Text(verbatim: doubt).font(ForgeFont.caption).foregroundStyle(ForgeColor.text)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            fields()
            if let refusal {
                Label { Text(verbatim: refusal) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                    .font(ForgeFont.caption).foregroundStyle(StrandPalette.statusWarningForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForgeCardButtons(first: yes, second: no, tint: tint, busy: !enabled, onFirst: onYes, onSecond: onNo)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }
}

extension ForgeReadCard where Fields == EmptyView {
    init(title: String, value: String, from: String? = nil, doubt: String? = nil, refusal: String? = nil, yes: String, no: String? = nil,
         enabled: Bool = true, tint: Color = ForgeColor.accent, onYes: @escaping () -> Void, onNo: @escaping () -> Void = {}) {
        self.init(title: title, value: value, from: from, doubt: doubt, refusal: refusal, yes: yes, no: no, enabled: enabled, tint: tint,
                  onYes: onYes, onNo: onNo, fields: { EmptyView() })
    }
}
#endif
