#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import WhoopStore

/// What repeats, what followed in the nights, and what is known about it. Every sentence is the core's; a comparison says
/// what followed and never what caused it.
///
/// Analysis migration required: no.
struct SoberLookBackCards: View {
    @FollowsSettings private var followed
    let counter: SoberPageModel.Counter
    /// Nil while the nights are still being read.
    let nights: [SoberLookBack.Comparison]?

    var body: some View {
        let patterns = SoberLookBack.patterns(counter.record.entries)
        ForgeSectionTitle(title: "Looking back")
        VStack(alignment: .leading, spacing: 10) {
            Text("What repeats").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            if patterns.missing > 0 {
                ForgeStateLine(.tooLittle(SoberText.patternsMissing(patterns.missing).words, have: patterns.entries,
                                          need: SoberLookBack.minimumEntries))
            } else {
                if let from = patterns.fromHour, let to = patterns.toHour {
                    line(SoberText.hours(from: SoberFormat.hour(from), to: SoberFormat.hour(to)).words)
                }
                if !patterns.triggers.isEmpty {
                    repeats(String(localized: "What brings it on"), patterns.triggers.map { (SoberText.trigger($0.name).words, $0.count) })
                }
                if !patterns.helped.isEmpty {
                    repeats(String(localized: "What helped"), patterns.helped.map { (SoberText.helped($0.name).words, $0.count) })
                }
                if patterns.fromHour == nil, patterns.triggers.isEmpty, patterns.helped.isEmpty {
                    line(String(localized: "Nothing repeats so far."))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)

        VStack(alignment: .leading, spacing: 10) {
            Text("Your nights since the start").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            if let nights {
                let clear = nights.filter { $0.change != .tooFew }
                // Too few nights is one sentence, not the same one three times.
                if clear.isEmpty { if let first = nights.first { line(SoberText.comparison(first).words) } else { line(String(localized: "Wear your strap at night, then this fills up.")) } }
                ForEach(clear, id: \.measure) { line(SoberText.comparison($0).words) }
                if !clear.isEmpty {
                    Text(verbatim: SoberText.comparisonNote.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForgeStateLine(.loading())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)

        let facts = SoberSafety.facts(for: counter.status)
        if !facts.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Good to know").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                ForEach(facts) { fact in
                    VStack(alignment: .leading, spacing: 0) {
                        line(fact.text.words)
                        if let url = URL(string: fact.source.url) { ForgeSourceLine(name: fact.source.name, url: url) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    private func line(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
    }

    private func repeats(_ title: String, _ items: [(text: String, count: Int)]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            ForEach(items, id: \.text) { item in
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: item.text).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    Text("\(item.count) times").monospacedDigit().foregroundStyle(ForgeColor.secondary)
                }
                .font(ForgeFont.body)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The log, newest first, and the stretches once there is more than one. An urge opens again to add what helped; a relapse
/// is only taken back where it was said.
struct SoberHistoryCards: View {
    @FollowsSettings private var followed
    let counter: SoberPageModel.Counter
    let open: (SoberEntry) -> Void
    let remove: (String) -> Void
    @State private var all = false
    @State private var removing: SoberEntry?
    private static let first = 5

    var body: some View {
        let entries = Array(counter.record.entries.reversed())
        if !entries.isEmpty {
            ForgeSectionTitle(title: "Your log")
            ForgeGroup {
                let shown = all ? entries : Array(entries.prefix(Self.first))
                ForEach(shown) { entry in
                    row(entry)
                    if entry.id != shown.last?.id { ForgeRowDivider(inset: 16) }
                }
                if entries.count > Self.first {
                    ForgeRowDivider(inset: 16)
                    Button { withAnimation(.snappy) { all.toggle() } } label: {
                        Text(all ? "Show less" : "Show all").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
                            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .confirmationDialog("Remove this entry?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                                titleVisibility: .visible, presenting: removing) { entry in
                Button("Remove", role: .destructive) { remove(entry.id) }
            }
        }
        if counter.record.stretches.count > 1 {
            ForgeSectionTitle(title: "Your stretches")
            ForgeGroup {
                let stretches = Array(counter.record.stretches.reversed())
                ForEach(stretches) { s in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: SoberText.length(days: SoberCounter.days(from: s.startTs, to: s.endTs ?? SoberPageModel.now, timeZone: .current)).words)
                            .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                        Spacer(minLength: 8)
                        Text(verbatim: span(s)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                            .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                    if s.id != stretches.last?.id { ForgeRowDivider(inset: 16) }
                }
            }
        }
    }

    private func span(_ s: SoberStretch) -> String {
        guard let end = s.endTs else { return String(localized: "Since \(SoberFormat.day(s.startTs))") }
        return String(localized: "\(SoberFormat.day(s.startTs)) to \(SoberFormat.day(end))")
    }

    @ViewBuilder private func row(_ entry: SoberEntry) -> some View {
        switch SoberEntryKind(rawValue: entry.kind) {
        case .urge:
            Button { open(entry) } label: { words(entry, leads: true) }.buttonStyle(.plain)
        case .use:
            Button { removing = entry } label: { words(entry, leads: true) }.buttonStyle(.plain)
                .accessibilityHint(Text("Removes the entry after a question"))
        default:
            words(entry, leads: false)
        }
    }

    private func words(_ entry: SoberEntry, leads: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title(entry)).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                let detail = [entry.trigger.map { SoberText.trigger($0).words }, entry.helped.map { SoberText.helped($0).words }, entry.note].compactMap { $0 }
                if !detail.isEmpty {
                    Text(verbatim: detail.joined(separator: ", ")).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                Text(verbatim: SoberFormat.moment(entry.ts)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if leads {
                Image(systemName: entry.kind == SoberEntryKind.use.rawValue ? "trash" : "chevron.right")
                    .font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 44).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func title(_ entry: SoberEntry) -> String {
        switch SoberEntryKind(rawValue: entry.kind) {
        case .urge: return String(localized: "Urge: \(SoberText.strength(entry.strength ?? 3).words)")
        case .use: return String(localized: "Had some: \((entry.amount ?? 1).formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.activeLocale)))")
        default: return String(localized: "It happened")
        }
    }
}
#endif
