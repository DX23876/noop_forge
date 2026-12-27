#if os(iOS)
import SwiftUI
import StrandDesign

/// Something that may stand on a shared picture, with its switch. Heart values and names start off.
struct ForgePictureOption: Identifiable {
    let id: String
    let label: String
    let startsOn: Bool
}

enum ForgePictureFormat: String, CaseIterable, Identifiable {
    case tall, square
    var id: String { rawValue }
    var label: String { self == .tall ? String(localized: "Tall") : String(localized: "Square") }
    var size: CGSize { self == .tall ? CGSize(width: 340, height: 510) : CGSize(width: 340, height: 340) }
}

/// One sheet for every picture that leaves the app: the preview, what may stand on it, its format, and the share button.
/// The wearer sees the picture before anybody else does.
///
/// The picture itself is the caller's, drawn at a fixed size. A line of a route may only come from `ways.shareLine`.
///
/// Analysis migration required: no.
struct ForgeShareSheet<Picture: View>: View {
    var title = String(localized: "Share a picture")
    let fileName: String
    let options: [ForgePictureOption]
    var formats: [ForgePictureFormat] = ForgePictureFormat.allCases
    /// Why something is missing on the picture ("Start and end are hidden.").
    var note: String?
    /// False when nothing may leave the phone right now; `note` then says why.
    var allowed = true
    /// Called with the options that are on, for a caller whose picture has to be made anew for them.
    var changed: (Set<String>) -> Void = { _ in }
    /// The picture for the options that are on and the chosen format.
    @ViewBuilder let picture: (Set<String>, ForgePictureFormat) -> Picture
    @State private var on: Set<String>
    @State private var format: ForgePictureFormat
    @Environment(\.dismiss) private var dismiss

    init(title: String = String(localized: "Share a picture"), fileName: String, options: [ForgePictureOption], formats: [ForgePictureFormat] = ForgePictureFormat.allCases,
         note: String? = nil, allowed: Bool = true, changed: @escaping (Set<String>) -> Void = { _ in },
         @ViewBuilder picture: @escaping (Set<String>, ForgePictureFormat) -> Picture) {
        self.title = title
        self.fileName = fileName
        self.options = options
        self.formats = formats
        self.note = note
        self.allowed = allowed
        self.changed = changed
        self.picture = picture
        _on = State(initialValue: Set(options.filter(\.startsOn).map(\.id)))
        _format = State(initialValue: formats.first ?? .tall)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    picture(on, format)
                        .frame(width: format.size.width, height: format.size.height)
                        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.feature, style: .continuous))
                        .frame(maxWidth: .infinity)
                    if let note {
                        Text(verbatim: note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if formats.count > 1 {
                        Picker("Format", selection: $format) { ForEach(formats) { Text(verbatim: $0.label).tag($0) } }
                            .pickerStyle(.segmented)
                    }
                    if !options.isEmpty {
                        ForgeGroup {
                            ForEach(Array(options.enumerated()), id: \.element.id) { index, item in
                                if index > 0 { ForgeRowDivider(inset: 16) }
                                Toggle(isOn: Binding(get: { on.contains(item.id) },
                                                     set: { if $0 { on.insert(item.id) } else { on.remove(item.id) }; changed(on) })) {
                                    Text(verbatim: item.label).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                                }
                                .tint(ForgeColor.accent)
                                .padding(.horizontal, 16).padding(.vertical, 6).frame(minHeight: 48)
                            }
                        }
                    }
                }
                .padding(ForgeSpacing.gutterDetail)
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(Text(verbatim: title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                Button { TrendsReportRenderer.exportPNG(page: picture(on, format).frame(width: format.size.width, height: format.size.height),
                                                        suggestedName: fileName) } label: {
                    Label("Share", systemImage: "square.and.arrow.up").font(ForgeFont.calloutStrong)
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.noopBordered).noopTint(ForgeColor.accent)
                .disabled(!allowed)
                .padding(.horizontal, ForgeSpacing.gutterDetail).padding(.vertical, 12)
                .background(ForgeColor.canvas)
            }
        }
    }
}
#endif
