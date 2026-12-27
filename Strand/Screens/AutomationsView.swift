import SwiftUI
import StrandDesign
import StrandAnalytics

/// Automations — turn the strap's physical inputs (double-tap, wrist on/off) and live biometrics
/// into actions (Shortcuts, and Mac-only screen lock) and haptic coaching. All on-device.
///
/// Since the 2026-10 Settings reorganisation the screen is shown as two Settings pages: `.strapActions`
/// (what the strap does: double-tap, buzzes, wear, heart-rate ceiling) and `.notifications` (the live
/// notifications, wrist alerts and reminders). `.all` keeps the whole column for the macOS sidebar.
struct AutomationsView: View {
    enum Scope {
        case all, strapActions, notifications
        /// Single cards another Settings page draws in its own column: cycle awareness on Profile, the nap
        /// check on Calculations and the rhythm picture in Lab (new design, 2026-12 regrouping).
        case cycle, naps, rhythm
    }

    var scope: Scope = .all

    @EnvironmentObject var model: AppModel
    @EnvironmentObject var behavior: BehaviorStore
    @EnvironmentObject var profile: ProfileStore
    /// The Apple Watch is the active device: no strap, so the strap-only cards below stay out of the page.
    @EnvironmentObject var repo: Repository
    // PERF: this screen does NOT observe `LiveState`. Its only live-dependent pixel is the "Strap
    // bonded / not connected" pill inside the double-tap card, which is now the `BondStatePill` leaf
    // that owns its own `@EnvironmentObject live`. Observing `live` at this level would re-render the
    // whole 8-9 card automations column on every ~1 Hz strap tick (bond state changes only rarely);
    // scoping it means a tick re-renders just the one pill.
    /// Deep-link into the experimental Rhythm visualization (it self-gates on its own consent).
    @EnvironmentObject var router: NavRouter

    /// v5 cycle-awareness opt-in (default OFF — the most sensitive health category, manual-first).
    @AppStorage(AppModel.cycleAwarenessKey) private var cycleAwareness = false
    /// #hide-cycle: the user's "not for me" opt-out (never age-based). Master visibility control lives here
    /// so it stays reachable to un-hide even after the offer is gone from Today + Health.
    @AppStorage(AppModel.cycleAwarenessHiddenKey) private var cycleHidden = false

    /// Whether the cycle-awareness opt-in is offered for this profile (#801). Delegates to the shared
    /// ``ProfileStore/cycleAwarenessApplies`` gate (mirrors HealthView's opt-in gate) so a male profile
    /// can't enable the feature here when it can't see the Health card either.
    private var cycleOptInApplies: Bool { model.profile.cycleAwarenessApplies }
    /// v5 Rhythm experimental gate (the screen still shows its own consent clickwrap when opened).
    @AppStorage(RhythmConsent.enabledKey) private var rhythmEnabled = false
    /// Short-nap review (#49): the opt-in switch and the queue it feeds, read when the screen appears.
    @AppStorage(NapReviewPrefs.enabledKey) private var napDetectionEnabled = false
    @State private var pendingNaps: [PendingNap] = []
    /// What the last answer to a found nap came to when it was not simply kept: already stored, not a valid
    /// window, or a write the store refused. The same sentences "Add a sleep" says for the same outcomes.
    @State private var napReviewNote: String?
    @AppStorage(FertileReminder.enabledKey) private var fertileReminder = false
    @AppStorage(FertileReminder.discreetKey) private var fertileDiscreet = true
    @StateObject private var fertileConsent = FertileReminderConsentModel()
    /// Inactivity reminder (#419) — UI-local store, persisted in UserDefaults. The buzz itself fires
    /// from the BLE offload path (BLEManager.maybeBuzzInactivity → the shipped SedentaryDetector); this
    /// screen only edits the prefs the engine reads.
    @StateObject private var inactivity = InactivityPrefs()
    #if os(iOS)
    /// Wrist-alerts master gate (PR #572). On iOS the NotificationSettingsView (and its store) are
    /// excluded by project.yml, so `notif.masterEnabled` — the key SedentaryDetector + the wrist-buzz
    /// posting read — has no UI to flip and is stuck at its default OFF. Bind the SAME raw key here so
    /// iPhone users can actually turn wrist alerts on. Default OFF, matching the store's default.
    @AppStorage("notif.masterEnabled") private var wristAlertsMaster = false
    /// The quiet hours (PR #124), on the keys `QuietHoursReader` and the core read. The Mac edits the switch and
    /// the times in its Notifications screen.
    @AppStorage(QuietHours.enabledKey) private var quietEnabled = false
    @AppStorage(QuietHours.timesKey) private var quietTimesRaw = ""
    @AppStorage(QuietHours.startKey) private var quietStartMinutes = QuietHours.defaultStartMinute
    @AppStorage(QuietHours.endKey) private var quietEndMinutes = QuietHours.defaultEndMinute
    @AppStorage(QuietHours.leadKey) private var quietLeadMinutes = 0
    @AppStorage(QuietHours.endWhenAwakeKey) private var quietEndWhenAwake = false
    @AppStorage(QuietHours.wakeExtensionKey) private var quietWakeExtensionMinutes = QuietHours.defaultWakeExtensionMinutes
    #endif

    // #haptics (#1115): per-event toggles for NOOP's IN-SESSION strap buzzes. Default ON (opt-out) — these
    // are feedback to a feature you started, so a fresh install buzzes as before and a user turns off any
    // cue. Ambient cues (inactivity / stress / coaching) keep their own opt-in cards; double-tap is gated by
    // its action picker. Same keys the buzz sites read via HapticPrefs (which also defaults an unset key on).
    @AppStorage(HapticPrefs.breathing) private var breathingHaptic = true
    @AppStorage(HapticPrefs.intervals) private var intervalsHaptic = true
    @AppStorage(HapticPrefs.liveSession) private var liveSessionHaptic = true
    @AppStorage(HapticPrefs.workout) private var workoutHaptic = true

    @AppStorage(ReportSummaryNotifier.morningKey) private var morningSummary = false
    @AppStorage(ReportSummaryNotifier.workoutKey) private var workoutSummary = false

    /// The system refused the permission a switch on this page just asked for.
    @State private var refused = false
    @State private var notificationsOff = false
    @Environment(\.scenePhase) private var scenePhase

    /// The Settings page this scope stands for, for the new design's picture header.
    private var bannerPage: SettingsPage? {
        switch scope {
        case .strapActions: return .strapActions
        case .notifications: return .notifications
        default: return nil
        }
    }

    @ViewBuilder
    var body: some View {
        switch scope {
        case .cycle: if cycleOptInApplies { cycleCard }
        case .naps: if !repo.activeDeviceIsAppleWatch { napReviewCard }
        case .rhythm: rhythmCard
        case .all, .strapActions, .notifications: fullPage
        }
    }

    private var fullPage: some View {
        ScreenScaffold(title: screenTitle,
                       // The new design says it in the picture header instead.
                       subtitle: bannerPage == nil ? screenSubtitle : classicOnlySubtitle(screenSubtitle),
                       // PERF: the cards are direct children of the scaffold column, so the LazyVStack
                       // path (byte-identical layout) genuinely builds the off-screen cards on demand
                       // instead of constructing all eight/nine + their toggle subtrees up-front.
                       lazy: true,
                       topBackground: liquidScaffoldSky()) {
            if NoopVisualStyle.skin == .forge, let page = bannerPage { SettingsPageBanner(page: page) }
            if scope == .notifications, NoopVisualStyle.skin == .forge {
                alertGroups
            } else {
                separateCards
            }
        }
        .notificationsOffAlert(isPresented: $refused)
        // Read again whenever the app comes back to the front, for example from the system settings.
        .task(id: scenePhase) { notificationsOff = await NotificationAccess.isOff() }
    }

    /// "Alerts and reminders" of the new design: what decides about everything below leads, then the notices by how much
    /// they matter (health and the strap itself, the day, training) and last how they look on the Lock Screen. A switch
    /// says in one sentence what it does.
    @ViewBuilder
    private var alertGroups: some View {
        let strap = !repo.activeDeviceIsAppleWatch
        if notificationsOff { NotificationsOffRow() }
        // How much the app says on its own: every voice below asks it first.
        CounterpartSettingsEntry.dial
        #if os(iOS)
        if strap { SettingsList { wristAlertsRow } }
        #endif
        SettingsListGroup(title: "Health and strap") {
            illnessRow
            if strap { stressRows }
            if cycleOptInApplies && !cycleHidden && cycleAwareness { fertileRows }
            if strap {
                batteryRows
                #if os(iOS)
                syncReminderRow
                #endif
            }
        }
        SettingsListGroup(title: "Through the day") {
            #if os(iOS)
            quietHoursRows
            #endif
            morningSummaryRow
            MessagePictureSwitch()
            JournalReminderRow(asRows: true)
            if strap { inactivityRows }
        }
        SettingsListGroup(title: "Training") {
            strainTargetRow
            trainingLoadRow
            workoutSummaryRow
            if strap { ceilingRows }
        }
        #if os(iOS)
        LiveNotificationSettingsCard()
        #endif
    }

    /// The other pages and the Mac: one titled card per subject.
    @ViewBuilder
    private var separateCards: some View {
        if scope != .strapActions {
            // How much the app says on its own leads the page: every voice below asks it first.
            if notificationsOff { NotificationsOffRow() }
            CounterpartSettingsEntry.dial
            #if os(iOS)
            LiveNotificationSettingsCard()
            if !repo.activeDeviceIsAppleWatch { wristAlertsCard }
            quietHoursCard
            #endif
        }
        if scope != .notifications {
            doubleTapCard
            hapticsCard
            wearCard
        }
        // Heart-rate ceiling and stress check-ins are things NOOP tells you, so they sit with the alerts.
        if scope != .strapActions, !repo.activeDeviceIsAppleWatch {
            coachingCard
        }
        // #766: the strap's silent wake-alarm card used to sit here, which let users conflate it with
        // the wind-down reminder. It's moved to the dedicated Alarms screen (SmartAlarmView) so every
        // wake/wind-down control lives in one place. Automations is just inputs-to-actions now.
        if scope != .strapActions {
            if scope == .all, !repo.activeDeviceIsAppleWatch { napReviewCard }
            if !repo.activeDeviceIsAppleWatch { inactivityCard }
            illnessCard
            if scope != .all { fertileReminderCard } else if cycleOptInApplies || rhythmOffered { healthInsightsCard }
            if !repo.activeDeviceIsAppleWatch { batteryCard }
            #if os(iOS)
            if !repo.activeDeviceIsAppleWatch { syncReminderCard }
            #endif
            strainTargetCard
            trainingLoadAlertCard
            summariesCard
        }
    }

    /// Asks for the permission a switch needs; when it was refused, turns the switch back off and says why.
    private func askToNotify(_ isOn: ReferenceWritableKeyPath<BehaviorStore, Bool>, granted: @escaping @MainActor () -> Void = {}) {
        askToNotify(granted: granted, turnOff: { behavior[keyPath: isOn] = false })
    }

    private func askToNotify(granted: @escaping @MainActor () -> Void, turnOff: @escaping @MainActor () -> Void) {
        NotificationAccess.request { allowed in
            notificationsOff = !allowed
            if allowed { granted() } else { turnOff(); refused = true }
        }
    }

    private var screenTitle: LocalizedStringKey {
        switch scope {
        case .all: return "Automations"
        case .strapActions: return "Strap Actions"
        // The page's name in the Settings index, so the row and the page it opens say the same thing.
        case .notifications: return "Alerts and reminders"
        case .cycle: return "Cycle awareness"
        case .naps: return "Nap check"
        case .rhythm: return "Rhythm"
        }
    }

    private var screenSubtitle: LocalizedStringKey {
        switch scope {
        case .all: return "Make the strap do things: tap to act, walk away to lock, train by feel."
        case .strapActions: return "Double-tap and buzzes"
        case .notifications: return "Lock Screen, wrist alerts and reminders"
        case .cycle, .naps, .rhythm: return ""
        }
    }

    // MARK: - Wrist alerts master (iOS only — PR #572)

    #if os(iOS)
    /// The master switch for wrist-buzz notifications. On macOS this lives in its own Notifications
    /// screen; that screen is excluded from the iOS target, so without this the gate is unreachable on
    /// iPhone and every wrist alert (inactivity, app notifications) stays silently off. Binds the same
    /// `notif.masterEnabled` key the SedentaryDetector and the notification posting read.
    private var wristAlertsCard: some View {
        Section2(icon: "bell.badge.fill", title: String(localized: "Wrist alerts"),
                 blurb: String(localized: "Let Forge tap your wrist for the things you turn on below, so you can leave your phone and still feel what matters."),
                 active: wristAlertsMaster) {
            SettingsRowStack { wristAlertsRow }
        }
    }

    private var wristAlertsRow: some View {
        ToggleRow(symbol: "iphone.radiowaves.left.and.right", label: String(localized: "Wrist alerts"),
                  line: String(localized: "Lets the strap buzz for what you turn on below. Off keeps it quiet whatever else is on."),
                  isOn: $wristAlertsMaster)
    }

    // MARK: - Quiet hours (iOS only — PR #124)

    /// The quiet hours the wrist alerts and NOOP's own notices keep, with the settings Android has on its Quiet
    /// Hours page (less Do Not Disturb, which the iPhone does not let an app follow). The window line is the core's
    /// (`QuietHoursReader.window`, `QuietHours.alertWindow`), never worked out here.
    private var quietHoursCard: some View {
        Section2(icon: "moon.zzz.fill", title: String(localized: "Quiet hours"), active: quietEnabled) {
            SettingsRowStack { quietHoursRows }
        }
    }

    @ViewBuilder
    private var quietHoursRows: some View {
        ToggleRow(symbol: "moon.zzz.fill", label: String(localized: "Quiet hours"),
                  line: String(localized: "Mute wrist alerts overnight."),
                  isOn: $quietEnabled)
        if quietEnabled {
            rowDivider
            // Sleep, like the switch above it; cyan is free in the card.
            ToggleRow(symbol: "bed.double.fill", hue: .cyan, label: String(localized: "Follow my sleep window"),
                      line: String(localized: "Quiet from your usual bedtime to your usual wake time, as your nights show them."),
                      isOn: quietFollowsSleepBinding)
            rowDivider
            if quietFollowsSleep {
                stepperRow(label: String(localized: "Start before bedtime"), help: nil,
                           value: quietLeadBinding, suffix: String(localized: "min"),
                           range: 0...QuietHours.maxLeadMinutes, step: QuietHours.stepMinutes)
                rowDivider
                // Sleep too; the sunrise keeps yellow.
                ToggleRow(symbol: "sunrise.fill", hue: .yellow, label: String(localized: "End when awake"),
                          line: String(localized: "Ends once your strap shows that you are up."),
                          help: String(localized: "End quiet hours after synced strap data confirms the end of your main sleep. This can take 10 minutes or more. If no wake is detected, the time limit still applies."),
                          isOn: $quietEndWhenAwake)
                if quietEndWhenAwake {
                    rowDivider
                    stepperRow(label: String(localized: "Max. time past usual wake-up"), help: nil,
                               value: quietWakeExtensionBinding, suffix: String(localized: "min"),
                               range: 0...QuietHours.maxWakeExtensionMinutes, step: QuietHours.stepMinutes)
                }
                if let line = quietWindowLine {
                    rowDivider
                    Text(line)
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                }
            } else {
                HStack(spacing: 12) {
                    Text("From").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                    DatePicker("", selection: quietStartBinding, displayedComponents: .hourAndMinute)
                        .labelsHidden().datePickerStyle(.compact)
                        .accessibilityLabel("Quiet hours start")
                    Text("to").font(StrandFont.body).foregroundStyle(StrandPalette.textSecondary)
                    DatePicker("", selection: quietEndBinding, displayedComponents: .hourAndMinute)
                        .labelsHidden().datePickerStyle(.compact)
                        .accessibilityLabel("Quiet hours end")
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 42).padding(.vertical, 4)
            }
        }
    }

    /// Whether the quiet hours follow the sleep window (`QuietHours.times`, the one resolver the readers use).
    private var quietFollowsSleep: Bool {
        QuietHours.times(stored: quietTimesRaw.isEmpty ? nil : quietTimesRaw,
                         customTimesSet: UserDefaults.standard.object(forKey: QuietHours.startKey) != nil
                             || UserDefaults.standard.object(forKey: QuietHours.endKey) != nil) == .sleep
    }

    private var quietFollowsSleepBinding: Binding<Bool> {
        Binding(get: { quietFollowsSleep },
                set: { quietTimesRaw = $0 ? QuietHours.Times.sleep.rawValue : QuietHours.Times.custom.rawValue })
    }

    /// The lead and the wake limit as the core keeps them (`QuietHours.steps`), so a stepper never shows a value
    /// the reader would round away.
    private var quietLeadBinding: Binding<Int> {
        Binding(get: { QuietHours.steps(quietLeadMinutes, max: QuietHours.maxLeadMinutes) },
                set: { quietLeadMinutes = QuietHours.steps($0, max: QuietHours.maxLeadMinutes) })
    }
    private var quietWakeExtensionBinding: Binding<Int> {
        Binding(get: { QuietHours.steps(quietWakeExtensionMinutes, max: QuietHours.maxWakeExtensionMinutes) },
                set: { quietWakeExtensionMinutes = QuietHours.steps($0, max: QuietHours.maxWakeExtensionMinutes) })
    }

    private var quietStartBinding: Binding<Date> {
        Binding(get: { Self.date(fromMinutes: quietStartMinutes) },
                set: { quietStartMinutes = Self.minutes(from: $0) })
    }
    private var quietEndBinding: Binding<Date> {
        Binding(get: { Self.date(fromMinutes: quietEndMinutes) },
                set: { quietEndMinutes = Self.minutes(from: $0) })
    }

    /// The window the alerts keep tonight, from the stored settings and the current sleep window: the lead and,
    /// with "End when awake", the latest end included. Read in the body, so every switch and stepper above
    /// redraws it.
    private var quietWindowLine: String? {
        guard let window = QuietHoursReader.window() else { return nil }
        let start = AppClock.hourMinute(Self.date(fromMinutes: window.start))
        let end = AppClock.hourMinute(Self.date(fromMinutes: window.end))
        return quietEndWhenAwake ? String(localized: "Starts at \(start) · Ends by \(end)") : "\(start) – \(end)"
    }
    #endif

    // MARK: - Haptics (#1115)

    /// Per-event opt-in toggles for NOOP's in-session strap buzzes (all default OFF, existing installs
    /// migrated on). Parity with the Android Automations "Haptics" section. Ambient cues and the
    /// Android-only call/notification buzzes are not shown here (the latter can't exist on Apple).
    private var hapticsCard: some View {
        Section2(icon: "waveform.path", title: String(localized: "Haptics"),
                 blurb: String(localized: "Choose which in-session cues buzz your wrist during a breathing session, timer, or workout."),
                 active: breathingHaptic || intervalsHaptic || liveSessionHaptic || workoutHaptic) {
            SettingsRowStack {
                ToggleRow(symbol: "wind", label: String(localized: "Breathing pacer"),
                          line: String(localized: "Buzz each inhale and exhale during a breathing or resonance session."),
                          isOn: $breathingHaptic)
                rowDivider
                // Training, which "Workout start & end" holds in the card; yellow is free.
                ToggleRow(symbol: "timer", hue: .yellow, label: String(localized: "Interval timer"),
                          line: String(localized: "Buzz on each interval change."),
                          isOn: $intervalsHaptic)
                rowDivider
                ToggleRow(symbol: "waveform", topic: .heart, label: String(localized: "Live Session cues"),
                          line: String(localized: "Coaching buzzes during a live workout session."),
                          isOn: $liveSessionHaptic)
                rowDivider
                ToggleRow(symbol: "figure.run", label: String(localized: "Workout start & end"),
                          line: String(localized: "A buzz confirms a workout starting and saving."),
                          isOn: $workoutHaptic)
            }
        }
    }

    // MARK: - Double tap

    private var doubleTapCard: some View {
        Section2(icon: "hand.tap.fill", title: String(localized: "Double-tap"),
                 blurb: String(localized: "Double-tap the strap to trigger an action on \(Platform.deviceNounPhrase). (The strap exposes a single double-tap gesture.)"),
                 active: behavior.doubleTapAction != .none) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    if NoopVisualStyle.skin == .forge {
                        SettingsRowLabel(icon: SettingsIcon("hand.tap.fill"), title: Text("When I double-tap"))
                    } else {
                        Text("When I double-tap").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                    }
                    Spacer()
                    Picker("", selection: $behavior.doubleTapAction) {
                        ForEach(doubleTapOptions) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                    .settingsMenuTint(classic: StrandPalette.accent)
                }
                if behavior.doubleTapAction == .runShortcut {
                    shortcutField(String(localized: "Shortcut name"), text: $behavior.doubleTapShortcut)
                }
                HStack {
                    Button {
                        model.runMacAction(behavior.doubleTapAction, shortcut: behavior.doubleTapShortcut)
                    } label: { Label("Test action", systemImage: "play.fill") }
                    .buttonStyle(.noopBordered).appleInspiredTint("automations")
                    .disabled(behavior.doubleTapAction == .none)
                    Spacer()
                    // Live-observing leaf: re-renders on its own when the strap's bond state flips, so a
                    // ~1 Hz strap tick doesn't re-render the whole automations column (scroll-stutter
                    // isolation). Renders byte-for-byte the previous inline pill.
                    BondStatePill()
                }
                if !model.moments.isEmpty {
                    rowDivider
                    momentsView
                }
            }
        }
    }

    private var momentsView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Recent moments").strandOverline()
                Spacer()
                Button("Clear") {
                    model.moments.removeAll()
                    UserDefaults.standard.removeObject(forKey: "moments")
                }
                .buttonStyle(.plain).font(StrandFont.caption).foregroundStyle(StrandPalette.accent)
            }
            ForEach(Array(model.moments.suffix(5).reversed().enumerated()), id: \.offset) { _, d in
                Text(Self.momentFormatter.string(from: d))
                    .font(StrandFont.captionNumber).foregroundStyle(StrandPalette.textSecondary)
            }
        }
    }
    private static let momentFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = AppLanguage.activeLocale
        // Keep the "EEE d MMM ·" layout but honor the device's 12-/24-hour clock (#337): the "j"
        // template resolves to a 12-hour pattern (contains "a") only where the user prefers it.
        let uses24h = !(DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: AppLanguage.activeLocale) ?? "H").contains("a")
        f.dateFormat = "EEE d MMM · " + (uses24h ? "HH:mm" : "h:mm a")
        return f
    }()

    // MARK: - Wear & presence

    private var wearCard: some View {
        Section2(icon: "figure.walk.motion", title: String(localized: "Wear & presence"),
                 blurb: wearBlurb,
                 active: wearActive) {
            SettingsRowStack {
                #if os(macOS)
                // A device row, but the double-tap holds blue on the page; cyan is free.
                ToggleRow(symbol: "lock.iphone", hue: .cyan, label: String(localized: "Lock the Mac when I take the strap off"),
                          line: String(localized: "Fires the moment the strap leaves your wrist."),
                          isOn: $behavior.autoLockOnWristOff)
                rowDivider
                #endif
                shortcutFieldRow(String(localized: "Run a Shortcut when taken off"),
                                 help: String(localized: "Presence automation: set a Focus, pause media, set away…"),
                                 text: $behavior.wristOffShortcut)
                rowDivider
                shortcutFieldRow(String(localized: "Run a Shortcut when put back on"),
                                 help: String(localized: "Reverse the above when you return."),
                                 text: $behavior.wristOnShortcut)
            }
        }
    }

    // MARK: - Coaching

    private var coachingCard: some View {
        Section2(icon: "bolt.heart.fill", title: String(localized: "Buzz coaching"),
                 blurb: String(localized: "Train by feel. The strap buzzes so you don't have to watch a screen."),
                 active: behavior.zoneCoaching || behavior.stressCheckIn) {
            SettingsRowStack {
                ceilingRows
                rowDivider
                stressRows
            }
        }
    }

    @ViewBuilder
    private var ceilingRows: some View {
        ToggleRow(symbol: "heart.fill", label: String(localized: "Heart-rate ceiling"),
                  line: String(localized: "Buzzes when your heart rate goes over a limit you choose."),
                  help: String(localized: "Buzz as soon as your smoothed heart rate reaches or exceeds the ceiling, continue at your selected frequency, and confirm when it recovers."),
                  isOn: $behavior.zoneCoaching)
        if behavior.zoneCoaching {
            rowDivider
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ceiling source").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                    Text("Use your profile zones or an independent fixed heart rate.")
                        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                }
                Spacer()
                Picker("Ceiling source", selection: $behavior.hrCeilingThresholdMode) {
                    Text("Profile zone").tag(HRCeilingThresholdMode.zone)
                    Text("Fixed BPM").tag(HRCeilingThresholdMode.bpm)
                }
                .labelsHidden().pickerStyle(.menu).fixedSize()
            }
            .frame(minHeight: 42).padding(.vertical, 4)

            rowDivider
            if behavior.hrCeilingThresholdMode == .zone {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Maximum allowed zone").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                        Text("Uses the zones entered in your profile. Changes there apply immediately.")
                            .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                    }
                    Spacer()
                    Picker("Maximum allowed zone", selection: $behavior.hrCeilingAllowedZone) {
                        ForEach(1...4, id: \.self) { zone in
                            Text(verbatim: "Zone \(zone)").tag(zone)
                        }
                    }
                    .labelsHidden().pickerStyle(.menu).fixedSize()
                }
                .frame(minHeight: 42).padding(.vertical, 4)
            } else {
                stepperRow(label: String(localized: "Heart-rate ceiling"),
                           help: String(localized: "A fixed value independent of maximum heart rate and profile zones."),
                           value: $behavior.hrCeilingBPM, suffix: String(localized: "BPM"),
                           range: 40...220, step: 1)
            }

            rowDivider
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Warning frequency").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                    Text("Choose limited reminders or one buzz every two seconds while above the ceiling.")
                        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                }
                Spacer()
                Picker("Warning frequency", selection: $behavior.hrCeilingReminderMode) {
                    Text("Standard").tag(HRCeilingReminderMode.standard)
                    Text("Every 2 seconds").tag(HRCeilingReminderMode.everyTwoSeconds)
                }
                .labelsHidden().pickerStyle(.menu).fixedSize()
            }
            .frame(minHeight: 42).padding(.vertical, 4)

            rowDivider
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Monitor").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                    Text("Always while worn, or only during a workout recorded by Forge.")
                        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                }
                Spacer()
                Picker("Monitor", selection: $behavior.hrCeilingScope) {
                    Text("Always").tag(HRCeilingScope.always)
                    Text("During workouts").tag(HRCeilingScope.workout)
                }
                .labelsHidden().pickerStyle(.menu).fixedSize()
            }
            .frame(minHeight: 42).padding(.vertical, 4)

            rowDivider
            VStack(alignment: .leading, spacing: 4) {
                if let threshold = resolvedHRCeilingDisplayBPM {
                    HStack(spacing: 4) {
                        Text("Buzz at")
                        Text(verbatim: "\(threshold)")
                        Text("BPM")
                    }
                    .font(StrandFont.bodyNumber).foregroundStyle(StrandPalette.accent)
                }
                Text("Requires a connected, worn strap and current heart-rate data. This is a training aid, not medical monitoring, and it may react late or miss a reading.")
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private var stressRows: some View {
        // v5 L3 closed-loop check-in (master + sub toggles). Default OFF, manual-first. The keys
        // mirror BiofeedbackPrefs, which the central detector (AppModel.evaluateStress) reads.
        ToggleRow(symbol: "brain.head.profile", topic: .mind, label: String(localized: "Stress check-ins"),
                  line: String(localized: "Offers a minute of calm breathing when you seem tense while sitting still."),
                  help: String(localized: "When a fresh, non-exercise HRV dip is detected while you're still, Forge offers a one-minute guided breath: a single confirming buzz and a dismissible card. Never an alarm, never a diagnosis."),
                  isOn: $behavior.stressCheckIn)
        if behavior.stressCheckIn {
            rowDivider
            ToggleRow(symbol: "hand.tap.fill", label: String(localized: "Ask on its own"),
                      line: String(localized: "With this off you start the breathing yourself."),
                      isOn: $behavior.stressAutoNudge)
            rowDivider
            ToggleRow(symbol: "moon.fill", label: String(localized: "Respect quiet hours"),
                      line: String(localized: "Never asks between 10 PM and 7 AM."),
                      isOn: $behavior.stressQuietHours)
            rowDivider
            // Breathing is the mind topic, which the stress check-ins hold in the card; teal is free.
            ToggleRow(symbol: "lungs.fill", hue: .teal, label: String(localized: "Use my resonance pace"),
                      line: String(localized: "Breathes at the calm pace found for you."),
                      help: String(localized: "Breathe at the pace your last \u{201C}find my pace\u{201D} sweep locked in, if you have one. Otherwise a calm 5.5 breaths/min."),
                      isOn: $behavior.stressUseResonancePace)
        }
    }

    /// Whole-bpm boundary the wearer will actually cross. A fractional profile edge (for example
    /// 142.4) first admits the integer sample 143, so the preview rounds up rather than nearest.
    private var resolvedHRCeilingDisplayBPM: Int? {
        switch behavior.hrCeilingThresholdMode {
        case .zone:
            guard let lower = HRCeilingAlertEngine.profileZoneCeiling(
                zoneSet: profile.hrZoneSet, allowedZone: behavior.hrCeilingAllowedZone) else { return nil }
            return Int(ceil(lower - HRZoneSet.edgeEpsilon))
        case .bpm:
            return behavior.hrCeilingBPM
        }
    }

    // MARK: - Inactivity reminder (#419)

    /// Short-nap review (#49): the switch and whatever the detector is currently asking about.
    ///
    /// The detector never writes a nap; it offers one. A still afternoon and a real nap look alike from
    /// the wrist, and the wearer is the one who knows which it was — the same reason the reporter asked
    /// to enter naps himself. Accepting writes it through the ordinary hand-entered path; declining
    /// remembers the window so the next sync does not ask twice. Apple twin of Android's review card.
    @ViewBuilder
    private var napReviewCard: some View {
        Section2(icon: "powersleep", title: String(localized: "Nap check"),
                 blurb: String(localized: "After a sync Forge can look for a daytime nap it might have missed and ask whether to keep it. It never adds one on its own."),
                 active: napDetectionEnabled) {
            SettingsRowStack {
                ToggleRow(symbol: "bed.double.fill", label: String(localized: "Look for naps after a sync"),
                          line: String(localized: "Off by default. A found nap waits here for your yes or no."),
                          isOn: $napDetectionEnabled)
                    // Detection starts when the switch does: a nap taken between switching on and the next
                    // sync is still asked about. Seeding the mark at that first sync instead dropped it.
                    .onChangeCompat(of: napDetectionEnabled) { on in
                        if on { NapReviewPrefs.setHighWater(Int(Date().timeIntervalSince1970)) }
                    }
                if napDetectionEnabled {
                    if let napReviewNote {
                        Text(napReviewNote)
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                    }
                    if pendingNaps.isEmpty {
                        Text("Nothing waiting. A nap Forge finds after a sync shows up here.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                    } else {
                        ForEach(pendingNaps) { nap in
                            Divider().overlay(StrandPalette.hairline)
                            napReviewRow(nap)
                        }
                    }
                }
            }
        }
        .onAppear { pendingNaps = NapReviewStore.pending() }
    }

    @ViewBuilder
    private func napReviewRow(_ nap: PendingNap) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(Night.clockString(nap.start)) to \(Night.clockString(nap.end))")
                .font(StrandFont.body)
                .foregroundStyle(StrandPalette.textPrimary)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(nap.durationMin) min")
                // Why it was found.
                if let bpm = nap.meanHr {
                    Text("Quiet and settled, mean HR ~\(bpm) bpm.")
                } else {
                    Text("Quiet and settled.")
                }
            }
            .font(StrandFont.footnote)
            .foregroundStyle(StrandPalette.textTertiary)
            HStack(spacing: 12) {
                Button { Task { await keep(nap) } } label: { Text("Keep this nap") }
                    .buttonStyle(NoopButtonStyle(.primary))
                Button { pendingNaps = NapReviewStore.dismiss(id: nap.id); napReviewNote = nil } label: {
                    Text("Not a nap")
                }
                .buttonStyle(NoopButtonStyle(.secondary))
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Keeping a found nap goes through the same gate and the same write as "Add a sleep": a nap that lies
    /// over a sleep already stored is not written again (the detector looks at motion and heart rate, not at
    /// what the sleep pass already found, so this is where the duplicate is caught), and a write the store
    /// refused leaves the question where it was instead of dropping it unanswered.
    private func keep(_ nap: PendingNap) async {
        switch await model.repo.manualSleepPreflight(startTs: nap.start, endTs: nap.end) {
        case .invalidWindow:
            pendingNaps = NapReviewStore.remove(id: nap.id)
            napReviewNote = String(localized: "Those times aren't a valid sleep window, so nothing was added.")
        case .blocked(let start, let end):
            pendingNaps = NapReviewStore.remove(id: nap.id)
            let span = SleepNightEditing.spanText(start: start, end: end)
            napReviewNote = String(localized: "You already have a sleep from \(span). Two sleeps over the same hours would count those hours twice.")
        case .noRawData, .ok:
            let outcome = await SleepNightEditing.commitAdded(bedTs: nap.start, wakeTs: nap.end,
                                                              repo: model.repo, appModel: model)
            if outcome == .success {
                pendingNaps = NapReviewStore.remove(id: nap.id)
                napReviewNote = nil
            } else {
                napReviewNote = String(localized: "Adding this sleep failed. Nothing was changed; try again.")
            }
        }
    }

    private var inactivityCard: some View {
        Section2(icon: "timer", title: String(localized: "Inactivity reminder"),
                 blurb: String(localized: "A gentle wrist buzz when you've been sitting too long, a nudge to get up and move. Inferred from the strap's motion on each history sync, so it lags real time by a sync or two."),
                 active: inactivity.enabled) {
            SettingsRowStack { inactivityRows }
        }
    }

    @ViewBuilder
    private var inactivityRows: some View {
        ToggleRow(symbol: "chair.lounge.fill", label: String(localized: "Inactivity reminder"),
                  line: String(localized: "A buzz when you have been sitting for too long."),
                  help: String(localized: "Read from the strap's movement at every sync, so it can come a sync or two late."),
                  isOn: $inactivity.enabled)
        if inactivity.enabled {
            if !notifMasterOn {
                Text("Wrist alerts are off, so this cannot buzz yet.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.statusWarningForeground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
            }
            rowDivider
            stepperRow(label: String(localized: "Sitting for"), help: String(localized: "Minutes seated before the first nudge."),
                       value: $inactivity.thresholdMinutes, suffix: String(localized: "min"), range: 15...120, step: 15)
            rowDivider
            stepperRow(label: String(localized: "Remind again every"), help: String(localized: "If you're still seated, buzz again this often."),
                       value: $inactivity.reNudgeMinutes, suffix: String(localized: "min"), range: 15...120, step: 15)
            rowDivider
            stepperRow(label: String(localized: "Buzz strength"), help: String(localized: "How strong the buzz is."),
                       value: $inactivity.buzzLoops, suffix: "×", range: 1...4, step: 1)
            rowDivider
            ToggleRow(symbol: "hand.tap.fill", label: String(localized: "Buzz until tapped"),
                      line: String(localized: "Repeats the buzz until you double-tap the strap, for half a minute at most."),
                      isOn: $inactivity.buzzUntilTapped)
            rowDivider
            // A device row, but "Buzz until tapped" holds blue in the card; cyan is free.
            ToggleRow(symbol: "clock.fill", hue: .cyan, label: String(localized: "Only during active hours"),
                      line: String(localized: "Silent outside the hours you set."),
                      isOn: $inactivity.activeHoursEnabled)
            if inactivity.activeHoursEnabled {
                rowDivider
                HStack(spacing: 12) {
                    Text("From").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                    DatePicker("", selection: activeStartBinding, displayedComponents: .hourAndMinute)
                        .labelsHidden().datePickerStyle(.compact)
                        .accessibilityLabel("Active hours start")
                    Text("to").font(StrandFont.body).foregroundStyle(StrandPalette.textSecondary)
                    DatePicker("", selection: activeEndBinding, displayedComponents: .hourAndMinute)
                        .labelsHidden().datePickerStyle(.compact)
                        .accessibilityLabel("Active hours end")
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 42).padding(.vertical, 4)
            }
        }
    }

    /// The reused global notification master (notif.masterEnabled, default OFF) — drives the inert-feature
    /// warning so enabling the reminder while master is off isn't silently a no-op.
    private var notifMasterOn: Bool {
        UserDefaults.standard.object(forKey: "notif.masterEnabled") as? Bool ?? false
    }
    private var activeStartBinding: Binding<Date> {
        Binding(get: { Self.date(fromMinutes: inactivity.activeStartMinutes) },
                set: { inactivity.activeStartMinutes = Self.minutes(from: $0) })
    }
    private var activeEndBinding: Binding<Date> {
        Binding(get: { Self.date(fromMinutes: inactivity.activeEndMinutes) },
                set: { inactivity.activeEndMinutes = Self.minutes(from: $0) })
    }

    /// A label/help row with a native −[value]+ stepper, clamped to `range` and moved by `step`.
    private func stepperRow(label: String, help: String?, value: Binding<Int>,
                            suffix: String, range: ClosedRange<Int>, step: Int) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                if let help {
                    Text(help).font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Text("\(value.wrappedValue) \(suffix)")
                .font(StrandFont.bodyNumber).foregroundStyle(StrandPalette.textPrimary)
            Stepper("", value: value, in: range, step: step).labelsHidden()
                .accessibilityLabel(label)
        }
        .frame(minHeight: 42).padding(.vertical, 4)
    }

    // MARK: - Illness early-warning

    private var illnessCard: some View {
        Section2(icon: "waveform.path.ecg", title: String(localized: "Illness early-warning"),
                 blurb: String(localized: "Watches your resting HR, HRV, skin temperature and respiration against your own 28-day baseline. On-device and approximate: informational only, not a diagnosis."),
                 active: behavior.illnessWatch) { illnessRow }
    }

    private var illnessRow: some View {
        ToggleRow(symbol: "cross.case.fill", label: String(localized: "Early signs of illness"),
                  line: String(localized: "A note when several body values drift from your usual together, at most once a day."),
                  help: String(localized: "Compares your resting heart rate, HRV, skin temperature and breathing with your last 28 days and needs at least 14 of them. A rough hint for information only, not a diagnosis."),
                  isOn: $behavior.illnessWatch)
            .onChangeCompat(of: behavior.illnessWatch) { _ in
                model.reevaluateIllness()
                // The watch stays on without the permission: its banner on Today needs none.
                if behavior.illnessWatch { NotificationAccess.request { notificationsOff = !$0; refused = !$0 } }
            }
    }

    // MARK: - Health insights (v5: cycle awareness opt-in · experimental Rhythm)

    private var healthInsightsCard: some View {
        Section2(icon: "thermometer.medium", title: String(localized: "Health insights"),
                 blurb: String(localized: "Optional, on-device reads from your nightly signals. Each is off by default: for awareness only, never a diagnosis."),
                 active: cycleAwareness || rhythmEnabled) {
            SettingsRowStack {
                if cycleOptInApplies {
                    cycleRows
                    if !cycleHidden && cycleAwareness {
                        rowDivider
                        fertileRows
                    }
                    if rhythmOffered { rowDivider }
                }
                if rhythmOffered { rhythmRows }
            }
        }
    }

    private var cycleCard: some View {
        Section2(icon: "thermometer.medium", title: String(localized: "Cycle awareness"),
                 blurb: String(localized: "Optional, on-device reads from your nightly signals. Each is off by default: for awareness only, never a diagnosis."),
                 active: cycleAwareness) {
            SettingsRowStack { cycleRows }
        }
    }

    /// The reminder for the fertile days stays with the other reminders; cycle awareness itself is on Profile.
    @ViewBuilder
    private var fertileReminderCard: some View {
        if cycleOptInApplies && !cycleHidden && cycleAwareness {
            Section2(icon: "calendar", title: String(localized: "Cycle"),
                     active: fertileReminder) {
                SettingsRowStack { fertileRows }
            }
        }
    }

    /// The beat-to-beat picture reads a strap's R-R intervals and motion, which a watch never stores; a watch wearer
    /// is offered it only while it is still on, so it can be turned off.
    private var rhythmOffered: Bool { !repo.activeDeviceIsAppleWatch || rhythmEnabled }

    private var rhythmCard: some View {
        Section2(icon: "waveform.path", title: String(localized: "Rhythm"), active: rhythmEnabled) {
            SettingsRowStack { rhythmRows }
        }
    }

    // #801: cycle awareness reads the MENSTRUAL temperature shift, so the toggles are only offered to
    // profiles it applies to (gated the same way as the Health opt-in card).
    @ViewBuilder
    private var cycleRows: some View {
        // #hide-cycle: the master visibility control — a USER opt-out, never age-based. Turning it off hides
        // the cycle-awareness offer on Today + Health AND stops active tracking; turning it back on
        // re-offers it. Reversible, so it is never a one-way door.
        ToggleRow(symbol: "drop.circle.fill", label: String(localized: "Show cycle awareness"),
                  line: String(localized: "The cycle card on Today and in Health."),
                  help: String(localized: "Shows the cycle-awareness card on Today and in Health. Turn off to hide it entirely — a private choice, never based on your age. You can turn it back on here any time."),
                  isOn: Binding(get: { !cycleHidden },
                                set: { show in
                                    cycleHidden = !show
                                    if !show {
                                        cycleAwareness = false
                                        model.cycleAwarenessEnabled = false
                                        Task { await model.refreshV5Signals() }
                                    }
                                }))
        if !cycleHidden {
            rowDivider
            ToggleRow(symbol: "drop.circle.fill", label: String(localized: "Cycle awareness"),
                      line: String(localized: "Reads a rough cycle phase from your skin temperature at night."),
                      help: String(localized: "Reads a coarse menstrual-cycle phase from your nightly skin temperature, entirely on \(Platform.deviceNounPhrase). Awareness only: not contraception, not a fertility predictor, not a medical service. The card appears in Health."),
                      isOn: $cycleAwareness)
                .onChangeCompat(of: cycleAwareness) { on in
                    model.cycleAwarenessEnabled = on
                    Task { await model.refreshV5Signals() }
                }
        }
    }

    /// The same switches as on the cycle page (same keys), so a reminder can be found where every other
    /// reminder lives.
    @ViewBuilder
    private var fertileRows: some View {
        ToggleRow(symbol: "calendar", topic: .body, label: String(localized: "Remind me of my fertile days"),
                  line: String(localized: "A notification the evening before and on the morning of the first likely fertile day. A rough estimate, not birth control."),
                  isOn: Binding(get: { fertileReminder },
                                set: { on in fertileConsent.turn(on) { fertileReminder = $0 == .scheduled } }))
            .fertileReminderQuestion(fertileConsent) { fertileReminder = $0 == .scheduled }
        if fertileConsent.says(fertileReminder) {
            FertileReminderConsentRow(model: fertileConsent, enabled: fertileReminder) { fertileReminder = $0 == .scheduled }
        }
        if fertileReminder {
            rowDivider
            ToggleRow(symbol: "eye.fill", label: String(localized: "Discreet on the Lock Screen"),
                      line: String(localized: "Shows only \"Cycle update\", so nobody reading your Lock Screen learns more."),
                      isOn: Binding(get: { fertileDiscreet }, set: { FertileReminder.setDiscreet($0) }))
        }
    }

    @ViewBuilder
    private var rhythmRows: some View {
        // On the Lab page, where VO₂max holds the heart's red; green is free there.
        ToggleRow(symbol: "waveform.path.ecg", hue: .green, label: String(localized: "Heart rhythm picture"),
                  line: String(localized: "Draws the time between your heartbeats."),
                  help: String(localized: "An experimental picture of your beat-to-beat heart timing. Not an ECG and not a diagnosis. You'll read and accept an experimental note before it shows anything."),
                  isOn: $rhythmEnabled)
        if rhythmEnabled {
            rowDivider
            HStack {
                Text("Open Rhythm").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                Spacer()
                Button {
                    router.openRhythm()
                } label: { Label("Open", systemImage: "waveform.path") }
                .buttonStyle(.noopBordered).appleInspiredTint("automations")
            }
            .frame(minHeight: 42).padding(.vertical, 4)
        }
    }

    // MARK: - Strap battery alerts

    private var batteryCard: some View {
        Section2(icon: "battery.25", title: String(localized: "Battery alerts"),
                 blurb: String(localized: "Get a notification when the strap battery runs low (15%) so you can top it up before tonight, and when it finishes charging."),
                 active: behavior.batteryAlerts) { batteryRows }
    }

    @ViewBuilder
    private var batteryRows: some View {
        ToggleRow(symbol: "battery.25percent", label: String(localized: "Strap battery"),
                  line: String(localized: "When it is down to 15 percent and when it is full."),
                  isOn: $behavior.batteryAlerts)
            .onChangeCompat(of: behavior.batteryAlerts) { on in
                if on { askToNotify(\.batteryAlerts) }
            }
        if behavior.batteryAlerts {
            // Battery, like the switch above; yellow is free in the card.
            ToggleRow(symbol: "hourglass", hue: .yellow, label: String(localized: "Battery will run out soon"),
                      line: String(localized: "A reminder to charge tonight when about one day is left."),
                      isOn: $behavior.batteryPredictiveAlerts)
        }
    }

    // MARK: - Sync reminder (iOS)

    #if os(iOS)
    /// The silent "strap not synced" reminder (`SyncReminderPolicy`). iOS only: a swipe away stops NOOP syncing
    /// there, while Android's foreground service survives one.
    private var syncReminderCard: some View {
        Section2(icon: "arrow.triangle.2.circlepath", title: String(localized: "Sync reminder"),
                 blurb: String(localized: "Swiping Forge away stops it syncing your strap until you open it again. This shows a silent notification when Forge hasn't synced for 3 hours, so a swipe or a strap left out of reach doesn't go unnoticed."),
                 active: behavior.syncReminder) { syncReminderRow }
    }

    private var syncReminderRow: some View {
        ToggleRow(symbol: "arrow.triangle.2.circlepath", label: String(localized: "Remind me when syncing stops"),
                  line: String(localized: "A silent notification when Forge has not synced for 3 hours."),
                  help: String(localized: "Swiping Forge away stops it syncing your strap until you open it again. This is how you notice, also when the strap was left out of reach."),
                  isOn: $behavior.syncReminder)
            .onChangeCompat(of: behavior.syncReminder) { on in
                if on { askToNotify(\.syncReminder) }
                model.rearmSyncReminder()
            }
    }
    #endif

    // MARK: - Strain target nudge (#593)

    private var strainTargetCard: some View {
        Section2(icon: "flame", title: String(localized: "Strain target"),
                 blurb: String(localized: "A once-a-day nudge when your Effort reaches the low end of today's optimal strain range, worked out from your recovery."),
                 active: behavior.strainTargetNudge) { strainTargetRow }
    }

    private var strainTargetRow: some View {
        ToggleRow(symbol: "flag.checkered", label: String(localized: "Effort target reached"),
                  line: String(localized: "When your effort gets to the range that fits your recovery today."),
                  help: repo.activeDeviceIsAppleWatch
                    ? String(localized: "Posts once your watch's data reaches Forge and Forge scores the day, not the exact second you cross it. At most once per day.")
                    : String(localized: "Posts after your strap syncs and Forge scores the day — not the exact second you cross it. At most once per day."),
                  isOn: $behavior.strainTargetNudge)
            .onChangeCompat(of: behavior.strainTargetNudge) { on in
                // The repo.$days sink only fires on data changes, so if today's target is
                // already reached, evaluate now rather than waiting for the next refresh
                // (the reevaluateIllness idiom).
                if on { askToNotify(\.strainTargetNudge) { model.evaluateStrainTarget() } }
            }
    }

    // MARK: - Training load alert (P6)

    private var trainingLoadAlertCard: some View {
        Section2(icon: "chart.bar.xaxis", title: String(localized: "Training load alert"),
                 blurb: String(localized: "One notification when your strength or cardio load of the last seven days moves well above your usual — the same band Training Load shows."),
                 active: behavior.trainingLoadAlert) { trainingLoadRow }
    }

    private var trainingLoadRow: some View {
        ToggleRow(symbol: "chart.line.uptrend.xyaxis", label: String(localized: "Training load"),
                  line: String(localized: "When your strength or endurance training of the last seven days is well above your usual."),
                  help: String(localized: "It tells you once and again only after your training was back to your usual. It says how much it was, never whether that is good or bad."),
                  isOn: $behavior.trainingLoadAlert)
            .onChangeCompat(of: behavior.trainingLoadAlert) { on in
                if on { askToNotify(\.trainingLoadAlert) }
            }
    }

    // MARK: - Summaries

    /// Last night's scores and a finished workout as notifications, for anyone who wants them without the coach
    /// (`ReportSummaryNotifier`). The names and lines are the voices page's own.
    private var summariesCard: some View {
        Section2(icon: "list.bullet.rectangle", title: String(localized: "Summaries"),
                 blurb: String(localized: "Your figures as a short notification. When your coach writes about the same night or workout, only the coach does."),
                 active: morningSummary || workoutSummary) {
            SettingsRowStack {
                morningSummaryRow
                rowDivider
                workoutSummaryRow
            }
        }
    }

    private var morningSummaryRow: some View {
        ToggleRow(symbol: "sun.max.fill", hue: .yellow, label: ConversationVoicesText.name("morning-report"),
                  line: ConversationVoicesText.line("morning-report"), help: summaryHelp, isOn: $morningSummary)
            .onChangeCompat(of: morningSummary) { on in
                if on { askToNotify(granted: {}, turnOff: { morningSummary = false }) }
            }
    }

    private var workoutSummaryRow: some View {
        ToggleRow(symbol: "figure.run", topic: .training, label: ConversationVoicesText.name("workout-summary"),
                  line: ConversationVoicesText.line("workout-summary"), help: summaryHelp, isOn: $workoutSummary)
            .onChangeCompat(of: workoutSummary) { on in
                guard on else { return }
                Task { await ReportSummaryNotifier.workoutsTurnedOn(repo: repo) }
                askToNotify(granted: {}, turnOff: { workoutSummary = false })
            }
    }

    /// Only the new design needs it at the row; the classic card says it above both.
    private var summaryHelp: String? {
        guard NoopVisualStyle.skin == .forge else { return nil }
        return String(localized: "Your figures as a short notification. When your coach writes about the same night or workout, only the coach does.")
    }

    // MARK: - Helpers

    /// Double-tap actions offered in the picker. The "Lock the Mac" action can't work on iPhone
    /// (a third-party app can't lock iOS), so it's dropped there.
    private var doubleTapOptions: [MacActionKind] {
        #if os(iOS)
        MacActionKind.allCases.filter { $0 != .lockScreen }
        #else
        MacActionKind.allCases
        #endif
    }

    /// Wear & presence blurb. macOS mentions the auto-lock affordance (and the Apple-Watch unlock
    /// caveat); iOS, where that toggle is hidden, describes the Shortcut-driven presence reactions.
    /// Wear & presence is "active" when any of its reactions are configured: a wrist-on/off Shortcut,
    /// or (macOS) the auto-lock toggle. Presentation-only — drives the card's accent state.
    private var wearActive: Bool {
        let shortcuts = !behavior.wristOffShortcut.isEmpty || !behavior.wristOnShortcut.isEmpty
        #if os(macOS)
        return shortcuts || behavior.autoLockOnWristOff
        #else
        return shortcuts
        #endif
    }

    private var wearBlurb: String {
        #if os(macOS)
        String(localized: "React when the strap comes off or goes on. Note: macOS reserves true auto-UNLOCK for Apple Watch, so this can lock, not unlock.")
        #else
        String(localized: "React when the strap comes off or goes on. Run a Shortcut to set a Focus, pause media, mark yourself away.")
        #endif
    }

    // `date(fromMinutes:)` / `minutes(from:)` stay: the inactivity active-hours pickers above use them.
    // (The strap-alarm time binding moved to SmartAlarmView with the rest of the alarm UI, #766.)
    private static func date(fromMinutes m: Int) -> Date {
        Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
    }
    private static func minutes(from d: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private func shortcutField(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.roundedBorder)
            .font(StrandFont.body)
            .frame(maxWidth: NoopVisualStyle.skin == .forge ? .infinity : 320)
    }

    @ViewBuilder
    private func shortcutFieldRow(_ label: String, help: String, text: Binding<String>) -> some View {
        if NoopVisualStyle.skin == .forge {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                SettingsRowLabel(icon: SettingsIcon("square.and.arrow.up.on.square"), title: Text(verbatim: label),
                                 info: Text(verbatim: help))
                shortcutField(String(localized: "Shortcut name"), text: text)
                    .frame(maxWidth: .infinity)
            }
            .padding(.vertical, NoopMetrics.space1)
        } else {
            classicShortcutFieldRow(label, help: help, text: text)
        }
    }

    private func classicShortcutFieldRow(_ label: String, help: String, text: Binding<String>) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                Text(help).font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            shortcutField(String(localized: "Shortcut name"), text: text)
        }
        .frame(minHeight: 42).padding(.vertical, 4)
    }

    /// The new design's card draws its own lines between rows.
    @ViewBuilder
    private var rowDivider: some View {
        if NoopVisualStyle.skin != .forge {
            Rectangle().fill(StrandPalette.hairline).frame(height: 1).padding(.vertical, 4)
        }
    }
}

// MARK: - Live-observing leaf (scroll-stutter isolation)

/// The strap bond-status pill in the double-tap card ("Strap connected" / "Strap not connected"). It owns
/// its OWN `@EnvironmentObject live` so a ~1 Hz strap publish re-renders only this pill, not the whole
/// automations column (the parent `AutomationsView` no longer observes `LiveState`).
private struct BondStatePill: View {
    @EnvironmentObject private var live: LiveState
    var body: some View {
        StatePill(live.bonded ? "Strap connected" : "Strap not connected",
                  tone: live.bonded ? .positive : .warning, showsDot: true)
    }
}

// MARK: - Local section + row (mirrors the settings idiom)

private struct Section2<Content: View>: View {
    let icon: String; let title: String; var blurb: String? = nil
    /// The classic card says "ON" when this automation is enabled. The new design's switch says it itself.
    var active: Bool = false
    @ViewBuilder var content: () -> Content
    var body: some View {
        if NoopVisualStyle.skin == .forge {
            // The new design's settings group, as `SettingsSection` draws it.
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                SettingsListTitle(title: LocalizedStringKey(title), info: blurb.map { Text($0) })
                SettingsList { content() }
            }
        } else {
            standardBody
        }
    }

    private var standardBody: some View {
        StrandCard(padding: 20, tint: StrandPalette.accent) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        if active {
                            Text("ON").font(StrandFont.overline)
                                .tracking(StrandFont.overlineTracking)
                                .foregroundStyle(StrandPalette.accent)
                        }
                    }
                    HStack(spacing: 10) {
                        Image(systemName: icon)
                            .appleInspiredMenuIcon("automations")
                            .accessibilityHidden(true)
                        Text(title).font(StrandFont.title2).foregroundStyle(StrandPalette.textPrimary)
                    }
                }
                if let blurb {
                    Text(blurb).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                content()
            }
        }
    }
}

private struct ToggleRow: View {
    var symbol: String = "bell.fill"
    /// The symbol's topic or a free hue where the topic's colour is already in the card (`SettingsIcon`).
    var topic: MenuTopic? = nil
    var hue: AppleInspiredColorRole? = nil
    let label: String
    /// What the switch does, in one visible sentence; `help` is the longer explanation behind the info symbol.
    var line: String? = nil
    var help: String? = nil
    @Binding var isOn: Bool
    var body: some View {
        if NoopVisualStyle.skin == .forge {
            Toggle(isOn: $isOn) {
                SettingsRowLabel(icon: SettingsIcon(symbol, topic: topic, hue: hue), title: Text(label),
                                 info: help.map { Text($0) }, caption: line.map { Text($0) })
            }
            .toggleStyle(.switch)
            .tint(ThemeControlChrome.controlTint(StrandPalette.chargeColor))
        } else {
            classicBody
        }
    }

    private var classicBody: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                Text([line, help].compactMap { $0 }.joined(separator: " "))
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: $isOn).labelsHidden().toggleStyle(.switch).appleInspiredTint("automations")
                .accessibilityLabel(label)
        }
        .frame(minHeight: 44).padding(.vertical, 4)
    }
}
