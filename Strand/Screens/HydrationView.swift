import SwiftUI
import StrandCore
import StrandDesign
import StrandAnalytics
import StrandTraining

// MARK: - Hydration detail (MVP, opt-in, local-only)
//
// Liquid finish: water in a vessel is the literal metaphor, so the hero is the canonical `LiquidVessel`
// tinted the action blue, filling to today's fraction of goal with the litre figure counting up over it.
// The day total sits in a filling `LiquidTube` (the same horizontal vessel Today's grid uses), the three
// quick-log buttons (Sip / Cup / Bottle) stay in the secondary NoopButton style, and the 7-day mini bars
// remain. Frosted `card {}` surfaces (rounded 22 + resting hairline), the day-of-sky backdrop, and
// `LiquidPressStyle` on the tappable drink rows line the screen up with the liquid Today + batch-1 tabs.
// BYTE-PARITY twin of the Android `HydrationScreen`: the day total + history come from the local-only
// `HydrationStore` series (additive day total), and the goal is the pure `HydrationGoal` engine (profile
// sex + today's Effort bump). Per-tap rows aren't separately persisted on either platform — the day total
// is the source of truth, so the screen shows the honest day figure.
struct HydrationView: View {
    @EnvironmentObject var repo: Repository
    @EnvironmentObject var profile: ProfileStore

    /// Today's running total (ml) + the 7-day history (oldest→newest), loaded off the gesture path and
    /// refreshed after each log. A reload key the taps bump so the `.task` re-reads the store.
    @State private var totalML: Double = 0
    @State private var history: [(day: String, value: Double)] = []
    @State private var reloadTick = 0
    /// The animated fill the hero vessel + tube drive to on appear and after each log, so the liquid
    /// rises smoothly rather than snapping (the Today HeroScoreCell idiom).
    @State private var heroFraction: Double = 0
    /// #798 - today's individual logged drinks (for swipe-to-delete + tap-to-edit), and the entry being
    /// edited in the amount sheet (nil when the sheet is closed).
    @State private var entries: [HydrationEntry] = []
    /// Water imported from Apple Health for today (#949) — part of `totalML`, surfaced separately so the
    /// drinks card can show it as its own, non-editable line.
    @State private var importedML: Double = 0
    @State private var editingEntry: HydrationEntry?
    /// #798 - the user's custom container size (ml), editable from the custom-size sheet. Persisted local-only.
    @AppStorage(HydrationStore.customSizeKey) private var customSizeML = HydrationStore.localCupML
    @State private var showCustomSizeSheet = false
    @State private var confirmClear = false
    /// Whether there is water logged by hand to take away. One listed drink has its own trash.
    private var canClear: Bool { totalML - importedML >= 1 && entries.count != 1 }
    /// Observed, so the page redraws when the wearer changes the unit.
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    private var units: WaterUnits { WaterUnits(stored: unitSystemRaw) }

    /// "Card transparency" (0–100, default 100): fades the hydration cards in lockstep with the frosted
    /// cards; content stays readable. Mirrors Kotlin `NoopPrefs.cardOpacityPercent`.
    @AppStorage(CardAppearancePrefs.opacityKey) private var cardOpacityPercent = CardAppearancePrefs.defaultPercent
    private var cardOpacity: Double { max(0, min(1, Double(cardOpacityPercent) / 100)) }

    private var goalML: Int { repo.hydrationGoalML(profileSex: profile.sex) }
    /// The day's water as it stands beside its goal.
    private var shownTotal: WaterUnits.Figure { units.total(totalML, of: Double(goalML)) }
    private var fraction: Double { HydrationGoal.fraction(totalML: totalML, goalML: goalML) }
    private var percent: Int { WaterUnits.percent(totalML, of: Double(goalML)) }

    var body: some View {
        ScreenScaffold(title: "Hydration",
                       subtitle: classicOnlySubtitle("Your fluid intake today, on \(Platform.deviceNounPhrase) only."),
                       onRefresh: { await reload() },
                       // Liquid finish: the same full-bleed day-of-sky backdrop Today + the other liquid
                       // tabs carry, so Hydration sits in one atmosphere.
                       topBackground: liquidScaffoldSky()) {
            VStack(alignment: .leading, spacing: NoopMetrics.sectionGap) {
                if NoopVisualStyle.skin == .forge {
                    forgeHero
                    forgeAddCard
                    forgeDrinks
                    ForgeSectionHeading("Last 7 days")
                    historySection
                } else {
                    ringSection
                    logSection
                    entriesSection
                    historySection
                    todayTotalSection
                }
                Text("A simple goal that adjusts to your effort. General wellness guidance, not medical advice.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Rise the hero vessel + tube to the current fill on appear, and re-draw when a log moves it.
            // macOS-13-safe single-param onChange.
            .onChangeCompat(of: fraction) { newFraction in
                withAnimation(.easeOut(duration: 0.9)) { heroFraction = newFraction }
            }
            .onAppear {
                withAnimation(.easeOut(duration: 0.9)) { heroFraction = fraction }
            }
        }
        .task(id: reloadTick) { await reload() }
        // #798 - edit a logged drink's amount.
        .sheet(item: $editingEntry) { entry in
            HydrationAmountSheet(title: "Edit drink", units: units, initialML: entry.amountMl) { newML in
                editingEntry = nil
                Task { await updateEntry(entry, to: newML) }
            } onCancel: { editingEntry = nil }
        }
        // #798 - set the custom container size.
        .sheet(isPresented: $showCustomSizeSheet) {
            HydrationAmountSheet(title: "Custom size", units: units, initialML: customSizeML) { newML in
                customSizeML = newML
                showCustomSizeSheet = false
            } onCancel: { showCustomSizeSheet = false }
        }
        .confirmationDialog("Clear today's water?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear today", role: .destructive) {
                Task {
                    _ = await repo.clearHydration()
                    reloadTick &+= 1
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Everything you logged by hand today is removed. Water from other apps stays.")
        }
    }

    /// Takes away the whole day's hand-logged water, after a question.
    @ViewBuilder private var clearButton: some View {
        if canClear {
            Button(role: .destructive) { confirmClear = true } label: {
                Label("Clear today", systemImage: "trash")
                    .font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(StrandPalette.statusCritical)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - New design

    /// The day's water as a glass filling toward the goal, the figure under it.
    private var forgeHero: some View {
        card(padding: 18) {
            VStack(spacing: NoopMetrics.space3) {
                ForgeWaterGlass(fraction: heroFraction)
                    .frame(width: 104, height: 136)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    CountUpText(value: shownTotal.number,
                                format: { WaterText.number(shownTotal.with(number: $0)) },
                                font: StrandFont.rounded(44, weight: .bold),
                                color: StrandPalette.textPrimary)
                    Text(String(localized: "of \(WaterText.total(Double(goalML), units: units))"))
                        .font(StrandFont.title2)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
                Text("\(percent)% of today's goal")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
    }

    private var forgeAddCard: some View {
        card(padding: 18) {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                Text("Add a drink")
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.textPrimary)
                HStack(spacing: NoopMetrics.space2) {
                    ForEach(units.quickAmounts) { forgeDrinkButton($0) }
                }
                // The wearer's own size only when it is one: equal to Sip, Cup or Bottle it was the same button twice.
                if units.quickAmounts.contains(where: { $0.ml == customSizeML }) {
                    Button { showCustomSizeSheet = true } label: {
                        Label("Set your own amount", systemImage: "drop.circle")
                            .font(StrandFont.subhead.weight(.semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                HStack(spacing: NoopMetrics.space2) {
                    Button { Task { await add(ml: customSizeML) } } label: {
                        Label("Custom \(WaterText.drink(Double(customSizeML), units: units))", systemImage: "drop.circle")
                            .font(StrandFont.subhead.weight(.semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(LiquidPressStyle())
                    .accessibilityLabel("Log your own amount, \(WaterText.spoken(units.drink(Double(customSizeML))))")
                    Button { showCustomSizeSheet = true } label: {
                        Image(systemName: "pencil")
                            .font(StrandFont.subhead.weight(.semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                            .frame(width: 44, height: 44)
                            .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Set custom container size")
                }
                }
                Text(verbatim: WaterText.quickLine(units))
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
            }
        }
    }

    private static func symbol(_ vessel: WaterUnits.Vessel) -> String {
        switch vessel {
        case .sip: return "drop"
        case .cup: return "cup.and.saucer.fill"
        case .glass: return "mug.fill"
        case .bottle: return "waterbottle.fill"
        }
    }

    private func forgeDrinkButton(_ amount: WaterUnits.QuickAmount) -> some View {
        Button { Task { await add(ml: amount.ml) } } label: {
            VStack(spacing: 4) {
                Image(systemName: Self.symbol(amount.vessel)).font(StrandFont.subhead)
                    // One height for all three, so their names stand on one line.
                    .frame(height: 20)
                Text(verbatim: WaterText.name(amount.vessel))
                    .font(StrandFont.subhead.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(StrandPalette.metricCyan.legibleOnWash(0.13))
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(StrandPalette.metricCyan.opacity(0.13), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(LiquidPressStyle())
        .accessibilityLabel(quickLabel(amount))
    }

    /// "Cup, 8 fluid ounces": the button shows the name, the line under the buttons its amount.
    private func quickLabel(_ amount: WaterUnits.QuickAmount) -> Text {
        Text(verbatim: WaterText.name(amount.vessel) + ", " + WaterText.spoken(units.drink(Double(amount.ml))))
    }

    /// The drinks of the day, or what to do when there are none yet.
    @ViewBuilder private var forgeDrinks: some View {
        ForgeSectionHeading("Today's drinks")
        if entries.isEmpty && importedML <= 0 {
            card(padding: 18) {
                // A day's total can stand without its single drinks (logged on another device, or restored).
                Text(totalML > 0 ? "Today's total came without its single drinks. New ones are listed here."
                     : "No drinks logged yet. Tap Sip, Cup or Bottle to start.")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                clearButton
            }
        } else {
            entriesSection
        }
    }

    // MARK: - Hero (the vessel: water filling toward the goal, in litres)

    private var ringSection: some View {
        card {
            VStack(spacing: NoopMetrics.cardInnerSpacing) {
                // The signature liquid gauge, filling the "of goal" fraction in the action blue. Water in
                // a vessel is the literal metaphor here, so it replaces the old flat progress ring. The
                // litre figure counts up over it; the vessel fills to the SAME animated `heroFraction`
                // driven on appear / after a log, so the fill and the number roll-up land together.
                ZStack {
                    LiquidVessel(value: heroFraction, tint: NoopVisualStyle.skin == .forge ? StrandPalette.metricCyan : StrandPalette.accent, animated: true)
                        .frame(width: 184, height: 184)
                    VStack(spacing: 2) {
                        CountUpText(value: shownTotal.number,
                                    format: { WaterText.number(shownTotal.with(number: $0)) },
                                    font: StrandFont.rounded(40, weight: .bold),
                                    color: StrandPalette.textPrimary)
                            .shadow(color: NoopVisualStyle.skin == .forge ? .clear : .black.opacity(0.5), radius: 6, y: 1)
                        Text(String(localized: "of \(WaterText.total(Double(goalML), units: units))"))
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                    .allowsHitTesting(false)   // taps fall through to the vessel → splash
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Hydration today")
                .accessibilityValue("\(WaterText.number(shownTotal)) of \(WaterText.spoken(units.total(Double(goalML))))")

                Text("\(percent)% of today's goal")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Frosted card helper (matches LiquidTodayView.card: rounded 22 + resting hairline)

    private func card<V: View>(padding: CGFloat = 16, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.gap) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(NoopPanelSurface(cornerRadius: 22, surfaceOpacity: cardOpacity))
    }

    // MARK: - Quick log (Sip / Cup / Bottle, secondary style)

    private var logSection: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            HStack(spacing: NoopMetrics.gap) {
                ForEach(units.quickAmounts) { logButton($0) }
            }
            // #798 - a custom container the user sizes themselves. Tapping logs it; the pencil opens the
            // size editor so a one-off mug / flask / glass can be set once and reused.
            HStack(spacing: NoopMetrics.gap) {
                NoopButton("Custom \(WaterText.drink(Double(customSizeML), units: units))", systemImage: "drop.circle", kind: .secondary, fullWidth: true) {
                    Task { await add(ml: customSizeML) }
                }
                .accessibilityLabel("Log your own amount, \(WaterText.spoken(units.drink(Double(customSizeML))))")
                Button { showCustomSizeSheet = true } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(StrandPalette.accent)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: NoopMetrics.cardRadius, style: .continuous)
                            .fill(StrandPalette.surfaceInset))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Set custom container size")
            }
            Text(verbatim: WaterText.quickLine(units))
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textTertiary)
        }
    }

    /// One quick-add button using the secondary (no-gold) NoopButton style. Logs the amount and refreshes.
    private func logButton(_ amount: WaterUnits.QuickAmount) -> some View {
        // Three across leave no room for "Flasche" beside a symbol in the new design's type.
        NoopButton("\(WaterText.name(amount.vessel))",
                   systemImage: NoopVisualStyle.skin == .forge ? nil : Self.symbol(amount.vessel), kind: .secondary, fullWidth: true) {
            Task { await add(ml: amount.ml) }
        }
        .accessibilityLabel(quickLabel(amount))
    }

    // MARK: - Today's logged drinks (#798) - swipe to delete, tap to edit

    @ViewBuilder private var entriesSection: some View {
        // Also shown when the only water today came from Apple Health (#949) — otherwise the ring would
        // count drinks the screen never accounts for, and the day would look like it appeared from nowhere.
        if !entries.isEmpty || importedML > 0 {
            card(padding: 18) {
                VStack(alignment: .leading, spacing: NoopMetrics.gap) {
                    if NoopVisualStyle.skin != .forge { Text("Today's drinks").strandOverline() }
                    if importedML > 0 { importedRow }
                    // #842 — render rows in a plain VStack inside the page ScrollView. The previous nested,
                    // scroll-disabled List with a hardcoded `count * 44 + 8` height clipped every row past
                    // the third (real rows are taller than 44pt) and couldn't be scrolled to. Tap a row to
                    // edit; the trailing trash deletes (a VStack row can't host native swipe-to-delete).
                    VStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                            entryRow(entry)
                                .padding(.vertical, 6)
                            if idx < entries.count - 1 {
                                Divider().opacity(0.4)
                            }
                        }
                    }
                    if !entries.isEmpty {
                        Text("Tap a drink to edit it, or use the trash to delete.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                    clearButton
                }
            }
        }
    }

    /// Water Apple Health already had, from a hydration app or a smart bottle (#949).
    ///
    /// Deliberately not tappable and with no trash: NOOP does not own these drinks, and "deleting" one
    /// here would be a lie — the next sync re-reads the same day from Health and the figure would come
    /// straight back. Removing it for real means removing it in the app that logged it.
    @ViewBuilder private var importedRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "heart.text.square")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(StrandPalette.textSecondary)
                .accessibilityHidden(true)
            Text("From Apple Health")
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textSecondary)
            Spacer(minLength: 8)
            Text(verbatim: WaterText.drink(importedML, units: units))
                .font(StrandFont.subhead.weight(.semibold))
                .foregroundStyle(StrandPalette.textPrimary)
                .monospacedDigit()
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(WaterText.spoken(units.drink(importedML))) from Apple Health. Edit it in the app that logged it.")
        if !entries.isEmpty { Divider().opacity(0.4) }
    }

    /// One logged-drink row: the time it was logged + its amount (tap to edit) with a trailing trash.
    private func entryRow(_ entry: HydrationEntry) -> some View {
        HStack(spacing: 10) {
            Button { editingEntry = entry } label: {
                HStack(spacing: 10) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(StrandPalette.accent)
                        .accessibilityHidden(true)
                    Text(Self.entryTimeFmt.string(from: entry.loggedAt))
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                    Spacer(minLength: 8)
                    Text(verbatim: WaterText.drink(Double(entry.amountMl), units: units))
                        .font(StrandFont.subhead.weight(.semibold))
                        .foregroundStyle(StrandPalette.textPrimary)
                        .monospacedDigit()
                }
                .contentShape(Rectangle())
            }
            // Liquid tap response: the same physical settle-inward every tappable liquid row gets.
            .buttonStyle(LiquidPressStyle())
            .accessibilityLabel("Logged \(WaterText.spoken(units.drink(Double(entry.amountMl)))) at \(Self.entryTimeFmt.string(from: entry.loggedAt))")
            .accessibilityHint("Tap to edit the amount")
            Button(role: .destructive) {
                Task { await deleteEntry(entry) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StrandPalette.textTertiary)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete the drink of \(WaterText.spoken(units.drink(Double(entry.amountMl)))) logged at \(Self.entryTimeFmt.string(from: entry.loggedAt))")
        }
    }

    /// #1821: routed through AppClock so the Clock format setting reaches this label. Was a `static
    /// let`, which would have frozen the reader's choice at first use until the app relaunched.
    private static var entryTimeFmt: DateFormatter { AppClock.hourMinuteFormatter() }

    // MARK: - 7-day mini history (flat bars, today on the right)

    private var historySection: some View {
        card(padding: 18) {
            VStack(alignment: .leading, spacing: NoopMetrics.gap) {
                if NoopVisualStyle.skin != .forge { Text("Last 7 days").strandOverline() }
                historyBars
            }
        }
    }

    @ViewBuilder private var historyBars: some View {
        if history.isEmpty {
            MetricMissing(missing: .entry)
        } else {
            // Scale the bars to the LARGER of the goal and the biggest day, so an over-goal day doesn't clip.
            let ceiling = max(Double(max(goalML, 1)), history.map(\.value).max() ?? 0, 1)
            let lastIndex = history.count - 1
            let barColor = NoopVisualStyle.skin == .forge ? StrandPalette.metricCyan : StrandPalette.accent
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(history.enumerated()), id: \.element.day) { idx, bar in
                    VStack(spacing: 6) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: ChartLook.barRadius(or: 6), style: .continuous)
                                .fill(NoopVisualStyle.skin == .forge ? Color.clear : StrandPalette.textPrimary.opacity(0.10))
                                .frame(height: 96)
                            let frac = min(1.0, max(0.0, bar.value / ceiling))
                            if frac > 0 {
                                RoundedRectangle(cornerRadius: ChartLook.barRadius(or: 6), style: .continuous)
                                    .fill(barColor.opacity(idx == lastIndex ? 1 : 0.55))
                                    .frame(height: max(3, 96 * CGFloat(frac)))
                            }
                        }
                        Text(weekdayInitial(bar.day))
                            .font(StrandFont.overline)
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(weekdayInitial(bar.day)): \(WaterText.spoken(units.total(bar.value)))")
                }
            }
            .readableSlots(ReadableSlots(count: history.count, rest: lastIndex, gap: 10, height: 96)) { i in
                guard history.indices.contains(i) else { return nil }
                return ChartReading(value: WaterText.total(history[i].value, units: units),
                                    when: Self.dayKeyParser.date(from: history[i].day).map { ChartMoment.day($0) } ?? "")
            }
        }
    }

    // MARK: - Today's total (the honest day figure; per-tap rows aren't persisted)

    private var todayTotalSection: some View {
        card(padding: 18) {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                Text("Today").strandOverline()
                if totalML <= 0 {
                    Text("No drinks logged yet. Tap Sip, Cup or Bottle to start.")
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(StrandPalette.accent)
                            .accessibilityHidden(true)
                        Text("Logged today")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textPrimary)
                        Spacer(minLength: 8)
                        Text(verbatim: WaterText.drink(totalML, units: units))
                            .font(StrandFont.headline.weight(.semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                            .monospacedDigit()
                    }
                    // Progress toward goal as the liquid tube (the same horizontal vessel Today's Key
                    // Metrics use), filling to the animated `heroFraction` so it rises with the hero.
                    LiquidTube(frac: heroFraction, tint: StrandPalette.accent, height: 8, animated: false)
                        .accessibilityLabel("Progress toward today's goal")
                        .accessibilityValue("\(percent) percent")
                }
            }
        }
    }

    // MARK: - Data

    /// The single-letter weekday for a yyyy-MM-dd key in the app's language ("M D M D F S S" in German), or "·" when
    /// unparseable. It was pinned to English, which a German page showed as "W T F S S M T" (photo round 2026-12-08).
    private static let dayKeyParser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private func weekdayInitial(_ dayKey: String) -> String {
        guard let date = Self.dayKeyParser.date(from: dayKey) else { return "·" }
        return date.formatted(.dateTime.weekday(.narrow).locale(AppLanguage.activeLocale))
    }

    /// Log `ml` (additive day total + a per-entry row, #798) and refresh.
    private func add(ml: Int) async {
        guard ml > 0 else { return }
        _ = await repo.logHydration(amountMl: ml)
        reloadTick &+= 1
    }

    /// #798 - delete a logged drink, re-deriving the day total, then refresh.
    private func deleteEntry(_ entry: HydrationEntry) async {
        _ = await repo.deleteHydrationEntry(id: entry.id)
        reloadTick &+= 1
    }

    /// #798 - set a logged drink's amount, re-deriving the day total, then refresh.
    private func updateEntry(_ entry: HydrationEntry, to ml: Int) async {
        _ = await repo.updateHydrationEntry(id: entry.id, amountMl: ml)
        reloadTick &+= 1
    }

    /// Load today's total + the 7-day history + today's per-entry list from the store.
    private func reload() async {
        totalML = await repo.hydrationTotal(day: Repository.logicalDayKey(Date()))
        history = await repo.hydrationHistory(days: 7)
        entries = repo.hydrationEntries()
        // #949: `totalML` already includes this; read it separately so the drinks card can name where
        // the difference came from instead of leaving an unexplained gap between the ring and the list.
        importedML = await repo.hydrationImportedTotal(day: Repository.logicalDayKey(Date()))
    }
}

// MARK: - Amount sheet (#798) - edit a drink / set the custom size

/// A small stepper sheet for one drink, in the wearer's unit. Reused by the edit-entry and custom-size flows. Tokens
/// only, NoopButton actions, ARIA labels. The steps and their bounds are `WaterUnits.stepped`; an amount nobody
/// steps is saved as it was.
private struct HydrationAmountSheet: View {
    @FollowsSettings private var followed
    let title: LocalizedStringKey
    let units: WaterUnits
    let initialML: Int
    let onSave: (Int) -> Void
    let onCancel: () -> Void

    @State private var ml: Int

    init(title: LocalizedStringKey, units: WaterUnits, initialML: Int, onSave: @escaping (Int) -> Void,
         onCancel: @escaping () -> Void) {
        self.title = title
        self.units = units
        self.initialML = initialML
        self.onSave = onSave
        self.onCancel = onCancel
        _ml = State(initialValue: initialML)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.sectionGap) {
            Text(title)
                .font(StrandFont.title2)
                .foregroundStyle(StrandPalette.textPrimary)
            HStack {
                Text("Amount")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                Spacer()
                Text(verbatim: WaterText.drink(Double(ml), units: units))
                    .font(StrandFont.rounded(28, weight: .bold))
                    .foregroundStyle(StrandPalette.textPrimary)
                    .monospacedDigit()
            }
            Stepper {
                Text("Adjust amount")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
            } onIncrement: {
                ml = units.stepped(ml, up: true)
            } onDecrement: {
                ml = units.stepped(ml, up: false)
            }
            .accessibilityLabel("Amount")
            .accessibilityValue(Text(verbatim: WaterText.spoken(units.drink(Double(ml)))))
            HStack(spacing: NoopMetrics.gap) {
                NoopButton("Cancel", kind: .secondary, fullWidth: true) { onCancel() }
                NoopButton("Save", kind: .primary, fullWidth: true) { onSave(ml) }
            }
        }
        .padding(NoopMetrics.space5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
        // iOS-only sheet sizing - macOS sheets are free-floating windows and reject detents (see the
        // shared `noopSheetPresentation` note); the call site stays cross-platform via this guard.
        #if os(iOS)
        .presentationDetents([.height(300)])
        .presentationDragIndicator(.visible)
        #endif
    }
}

/// A drinking glass filling with water, the new design's picture of the day's fluid. The level rises with the
/// figure under it (the caller animates `fraction`), and the surface sways for a few seconds after each change
/// before it settles, so the glass moves when something happened and is still otherwise. Reduce Motion keeps
/// the surface flat; the level still follows the figure.
struct ForgeWaterGlass: View {
    let fraction: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared
    /// When the level last changed; the sway fades out over `settle` seconds from here.
    @State private var stirredAt = Date()
    @State private var swaying = true
    private static let settle: TimeInterval = 3.2

    var body: some View {
        Group {
            // The clock exists only while the surface sways. At rest, or under the quiet-motion gate (Reduce
            // Motion, Low Power, a covered window), the still glass is drawn with no timeline behind it.
            if swaying, !motion.poseStill(reduceMotion) {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    let elapsed = timeline.date.timeIntervalSince(stirredAt)
                    let fade = max(0, 1 - elapsed / Self.settle)
                    glass(phase: elapsed * 2.4, amplitude: 3.5 * fade * fade)
                }
            } else {
                glass(phase: 0, amplitude: 0)
            }
        }
        // The glass appears in the new design, which is iOS only; the macOS 13 target compiles the
        // older single-value form.
        #if os(iOS)
        .onChange(of: fraction) { _, _ in stir() }
        #else
        .onChange(of: fraction) { _ in stir() }
        #endif
        .task(id: stirredAt) {
            // The surface has settled: drop the clock, so nothing redraws until the next drink.
            try? await Task.sleep(nanoseconds: UInt64(Self.settle * 1_000_000_000))
            swaying = false
        }
    }

    private func stir() {
        stirredAt = Date()
        swaying = true
    }

    private func glass(phase: Double, amplitude: Double) -> some View {
        // A glass of water in water's colours: a tinted body, a highlight down one side, a few rising
        // bubbles once there is water, and droplets beside it. An empty glass still reads as a glass.
        let water = StrandPalette.metricCyan
        return ZStack {
            GlassShape().fill(LinearGradient(colors: [water.opacity(0.10), water.opacity(0.04)],
                                             startPoint: .top, endPoint: .bottom))
            WaterShape(level: min(1, max(0.035, fraction)), phase: phase,
                       amplitude: fraction > 0.001 ? amplitude : 0)
                .fill(LinearGradient(colors: [water.opacity(0.65), water, .blue.opacity(0.85)],
                                     startPoint: .top, endPoint: .bottom))
                .clipShape(GlassShape())
                .shadow(color: water.opacity(0.4), radius: 10, y: 4)
            if fraction > 0.05 {
                GeometryReader { geo in
                    ForEach(0..<5, id: \.self) { i in
                        Circle().fill(.white.opacity(0.55))
                            .frame(width: CGFloat(3 + i % 3 * 2), height: CGFloat(3 + i % 3 * 2))
                            .position(x: geo.size.width * [0.35, 0.55, 0.45, 0.62, 0.40][i],
                                      y: geo.size.height * (1 - min(fraction, 1) * [0.2, 0.45, 0.65, 0.3, 0.8][i]))
                    }
                }
                .clipShape(GlassShape())
            }
            GeometryReader { geo in
                Capsule().fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0)],
                                              startPoint: .top, endPoint: .bottom))
                    .frame(width: geo.size.width * 0.07, height: geo.size.height * 0.62)
                    .rotationEffect(.degrees(-5))
                    .position(x: geo.size.width * 0.22, y: geo.size.height * 0.42)
            }
            GlassShape().stroke(water.opacity(0.55), lineWidth: 2)
            Image(systemName: "drop.fill").font(.system(size: 18)).foregroundStyle(water)
                .offset(x: 70, y: -38)
            Image(systemName: "drop.fill").font(.system(size: 11)).foregroundStyle(water.opacity(0.6))
                .offset(x: -66, y: 8)
            Image(systemName: "sparkle").font(.system(size: 12, weight: .bold)).foregroundStyle(water.opacity(0.7))
                .offset(x: 62, y: 30)
        }
    }
}

/// The glass: wide at the rim, narrowing to a rounded foot.
private struct GlassShape: Shape {
    func path(in rect: CGRect) -> Path {
        let size = rect.size
        let inset = size.width * 0.12
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: size.width, y: 0))
        path.addLine(to: CGPoint(x: size.width - inset, y: size.height - 8))
        path.addQuadCurve(to: CGPoint(x: size.width - inset - 8, y: size.height),
                          control: CGPoint(x: size.width - inset, y: size.height))
        path.addLine(to: CGPoint(x: inset + 8, y: size.height))
        path.addQuadCurve(to: CGPoint(x: inset, y: size.height - 8), control: CGPoint(x: inset, y: size.height))
        path.closeSubpath()
        return path.offsetBy(dx: rect.minX, dy: rect.minY)
    }
}

/// The water in the glass up to `level` (0 to 1 of its height), its surface a sine wave of `amplitude` points.
/// The level is animatable, so a level change rises smoothly instead of jumping.
private struct WaterShape: Shape {
    var level: Double
    var phase: Double
    var amplitude: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard level > 0 else { return Path() }
        let surface = rect.height * (1 - level)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        let steps = 24
        for step in 0...steps {
            let x = rect.width * Double(step) / Double(steps)
            let y = surface + amplitude * sin(phase + x / rect.width * .pi * 2.2)
            path.addLine(to: CGPoint(x: rect.minX + x, y: rect.minY + y))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

