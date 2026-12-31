#if os(iOS)
import SwiftUI
import StrandDesign

/// How it works (owner 2026-11-28, onboarding round 7): short guides to every part of the app, read from the one help
/// source (`HelpCatalog`), with a search field. The page is a list of questions: a tap opens an answer under its
/// question with "Show me", which leads to the place itself. All answers at once were ten screens of text.
///
/// Analysis migration required: no. Presentation only.
struct ForgeHelpView: View {
    @EnvironmentObject private var router: NavRouter
    @State private var query = ""
    @State private var tipsOn = HelpTips.isEnabled()
    @State private var scrolledPast = false
    @StateObject private var report = ProjectReportModel()
    /// The one answer that stands open.
    @State private var open: HelpTopic?

    private var found: [HelpTopic] { HelpCatalog.search(query) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ForgeSpacing.cardGapTab) {
                ForgeDetailHeader(overline: nil, title: String(localized: "Quick guide"), scrolledPast: $scrolledPast)
                Text("Short answers to where things are and how they work.")
                    .font(ForgeFont.body)
                    .foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                searchField
                HStack(spacing: 12) {
                    Button { HelpTour.start(); router.open(help: .today) } label: {
                        Label("Start the tour", systemImage: "hand.tap.fill")
                            .font(ForgeFont.rowLabel)
                    }
                    .buttonStyle(.noopBordered)
                    .controlSize(.large)
                    Spacer()
                    Toggle(isOn: $tipsOn) { Text("Tips").font(ForgeFont.body) }
                        .fixedSize()
                        // The switch draws past its own frame; this keeps it inside the page's margin.
                        .padding(.trailing, 3)
                        .onChange(of: tipsOn) { _, on in HelpTips.setEnabled(on) }
                }
                ForgeGroup {
                    NavigationLink { ForgePlainPage(title: AppPages.title(.strapHelp), tab: .today) { StrapHelpList() } } label: {
                        ForgeRow(systemImage: AppPages.ID.strapHelp.symbol, tint: AppleInspiredColorRole.blue.color, title: AppPages.title(.strapHelp),
                                 subtitle: String(localized: "Step by step when your strap does not connect."), compact: true, menuRole: .blue)
                    }
                    .buttonStyle(.plain)
                    ForgeRowDivider(inset: ForgeRowDivider.menuInset)
                    NavigationLink { ReportProblemView(model: report) } label: {
                        ForgeRow(systemImage: "ladybug", tint: AppleInspiredColorRole.red.color,
                                 title: String(localized: "Report a problem"),
                                 subtitle: String(localized: "With a picture and your log, if you want. Or shake your phone."),
                                 compact: true, menuRole: .red)
                    }
                    .buttonStyle(.plain)
                    ForgeRowDivider(inset: ForgeRowDivider.menuInset)
                    Button {
                        router.open(help: .today)
                        UserDefaults.standard.set(true, forKey: OnboardingWizard.againKey)
                    } label: {
                        ForgeRow(systemImage: "arrow.counterclockwise", tint: AppleInspiredColorRole.green.color, title: SetupText.again,
                                 subtitle: SetupText.againLine, compact: true, menuRole: .green)
                    }
                    .buttonStyle(.plain)
                }
                if found.isEmpty {
                    Text("Nothing found. Try another word or ask the coach.")
                        .font(ForgeFont.body)
                        .foregroundStyle(ForgeColor.secondary)
                        .padding(.horizontal, 4)
                        .padding(.top, 8)
                }
                ForEach(HelpTopic.Section.allCases, id: \.self) { section in
                    let rows = found.filter { $0.section == section }
                    if !rows.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ForgeSectionTitle(title: LocalizedStringKey(section.title))
                            ForgeGroup {
                                ForEach(Array(rows.enumerated()), id: \.element) { index, topic in
                                    if index > 0 { ForgeRowDivider(inset: ForgeRowDivider.menuInset) }
                                    // A search that found few answers shows them; there is nothing left to choose.
                                    ForgeHelpRow(topic: topic, tint: Self.tint(section),
                                                 isOpen: open == topic || (!query.isEmpty && found.count <= 3),
                                                 onToggle: { withAnimation(.snappy) { open = open == topic ? nil : topic } }) {
                                        if let target = topic.target { router.open(help: target) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 56)
        }
        .background(ForgeBackground(tab: .today))
        .forgeDetailBar(title: String(localized: "Quick guide"), showsTitle: scrolledPast)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField("", text: $query, prompt: Text("Search the guide").foregroundColor(ForgeColor.secondary))
                .accessibilityLabel(Text("Search the guide"))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(ForgeColor.text)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").tapArea(12) }
                    .accessibilityLabel(Text("Clear"))
            }
        }
        .font(ForgeFont.text(.body))
        .foregroundStyle(ForgeColor.secondary)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.fill))
    }

    /// One colour per section, the Settings tile colours.
    static func tint(_ section: HelpTopic.Section) -> Color {
        switch section {
        case .today: return ForgeColor.accent
        case .strap: return .green
        case .values: return ForgeColor.charge
        case .training: return ForgeColor.effort
        case .goalsCoach: return .indigo
        case .data: return .gray
        }
    }
}

/// One topic: its symbol and title; open, its text and "Show me" when it has a place to lead to.
struct ForgeHelpRow: View {
    let topic: HelpTopic
    let tint: Color
    var isOpen = true
    /// Opens and closes the answer; nil where it always stands open (the search).
    var onToggle: (() -> Void)?
    let showMe: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let onToggle {
                Button(action: onToggle) { question }
                    .buttonStyle(.plain)
                    .accessibilityValue(Text(isOpen ? String(localized: "Expanded") : String(localized: "Closed")))
            } else {
                question
            }
            if isOpen {
                VStack(alignment: .leading, spacing: 4) {
                    Text(topic.body)
                        .font(ForgeFont.body)
                        .foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if topic.target != nil {
                        Button(action: showMe) {
                            Label("Show me", systemImage: "arrow.right.circle.fill")
                                .font(ForgeFont.calloutStrong)
                                .foregroundStyle(ForgeColor.accent)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Text(topic.title))
                    }
                }
                .padding(.leading, ForgeRowDivider.menuInset)
                .padding(.trailing, 16)
                .padding(.bottom, topic.target == nil ? 12 : 4)
            }
        }
    }

    private var question: some View {
        HStack(spacing: 12) {
            MenuSymbolTile(symbol: topic.symbol, tint: tint)
            Text(topic.title)
                .font(ForgeFont.calloutStrong)
                .foregroundStyle(ForgeColor.text)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if onToggle != nil {
                Image(systemName: "chevron.down").font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary)
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}
#endif
