import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
@preconcurrency import UserNotifications
import StrandAnalytics
import StrandCore
import StrandDesign
import WhoopStore

/// The small picture beside the morning's message and the weekly review: the night in its phases, or the week day by day. What it holds,
/// and whether there is one today, is the core's (`NotificationPicture`); this draws it and hands it to the notification.
///
/// Off until the wearer turns it on. Without a picture the words go out as they always did. A phone that hides what notifications say on
/// the lock screen hides the picture with them. Android's twin is `MessagePicture.kt`.
///
/// Analysis migration required: no.
@MainActor
enum MessagePicture {
    nonisolated static let key = "noop.report.withPicture"

    enum Content { case night(NotificationPicture.Night), week(NotificationPicture.Week) }

    static func night(_ voice: NotificationVoice, now: Date = Date()) async -> UNNotificationAttachment? {
        await picture { reader, _, calendar in
            try await NotificationPicture.morning(for: voice, reader: reader, now: Int(now.timeIntervalSince1970), calendar: calendar, privacyLock: false,
                                                  weekNotifies: UserDefaults.standard.bool(forKey: WeekRecapRule.notifyKey)).map(Content.night)
        }
    }

    /// `date` is when the notification goes out: the review is put together hours before its nine o'clock.
    static func week(at date: Date = Date()) async -> UNNotificationAttachment? {
        await picture { reader, dismissed, calendar in
            try await NotificationPicture.week(reader: reader, now: Int(date.timeIntervalSince1970), calendar: calendar, privacyLock: false,
                                               dismissedDetectedSpans: dismissed).map(Content.week)
        }
    }

    /// Only after a notification went out, or was planned, with its picture: one a morning.
    static func shown(at date: Date = Date()) async {
        guard let store = await AppModel.shared?.repo.storeHandle() else { return }
        try? await NotificationPicture.markShown(store: store, now: Int(date.timeIntervalSince1970), timeZone: .current)
    }

    /// The locks of the app are for single private pages; none covers sleep or training, so no lock holds a picture back here.
    private static func picture(_ read: (StoreReader, [String], Calendar) async throws -> Result<Content, NotificationPicture.Nothing>) async -> UNNotificationAttachment? {
        guard PageReady.figure, UserDefaults.standard.bool(forKey: key), let repo = AppModel.shared?.repo, let store = await repo.storeHandle() else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.firstWeekday = UserDefaults.standard.string(forKey: TrainingPreferences.weekStartKey) == "sunday" ? 1 : 2
        guard case .success(let content)? = try? await read(repo.storeReader(store), repo.dismissedDetectedWorkoutSpans, calendar) else { return nil }
        return attachment(content)
    }

    private static func attachment(_ content: Content) -> UNNotificationAttachment? {
        let renderer = ImageRenderer(content: MessagePictureView(content: content)
            .environment(\.colorScheme, .dark).environment(\.locale, AppLanguage.activeLocale).environment(\.dynamicTypeSize, .large))
        renderer.scale = 3
        renderer.isOpaque = true
        // The notification centre moves the file away once it took the picture.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("message-\(UUID().uuidString).png")
        guard let image = renderer.cgImage,
              let out = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(out, image, nil)
        guard CGImageDestinationFinalize(out) else { return nil }
        return try? UNNotificationAttachment(identifier: "picture", url: file)
    }
}

/// Twice as wide as high, on the dark ground a notification's picture is looked at on by night and by day.
struct MessagePictureView: View {
    let content: MessagePicture.Content
    static let size = CGSize(width: 360, height: 180)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch content {
            case .night(let night):
                NightPicture(night: night)
                caption(NotificationPictureText.night(night))
            case .week(let week):
                WeekPicture(week: week)
                caption(NotificationPictureText.week(week))
            }
        }
        .padding(16)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(StrandPalette.surfaceRaised)
    }

    private func caption(_ phrase: CatalogPhrase) -> some View {
        Text(verbatim: phrase.words).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
    }
}

private struct NightPicture: View {
    let night: NotificationPicture.Night

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(NotificationPicture.Phase.allCases, id: \.self) { phase in
                    name(phase).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary).lineLimit(1).frame(maxHeight: .infinity)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            Canvas { context, size in
                let row = size.height / CGFloat(NotificationPicture.Phase.allCases.count)
                // What was not recorded stays empty.
                for piece in night.pieces {
                    let box = CGRect(x: piece.from * size.width, y: (CGFloat(piece.phase.row) + 0.5) * row - 8,
                                     width: max(3, (piece.to - piece.from) * size.width), height: 16)
                    context.fill(Path(roundedRect: box, cornerRadius: min(4, box.width / 2)), with: .color(color(piece.phase)))
                }
            }
        }
    }

    private func name(_ phase: NotificationPicture.Phase) -> Text {
        switch phase {
        case .awake: return Text("Awake")
        case .rem: return Text("REM")
        case .light: return Text("Light")
        case .deep: return Text("Deep")
        }
    }

    private func color(_ phase: NotificationPicture.Phase) -> Color {
        switch phase {
        case .awake: return StrandPalette.sleepAwake
        case .rem: return StrandPalette.sleepREM
        case .light: return StrandPalette.sleepLight
        case .deep: return StrandPalette.sleepDeep
        }
    }
}

private struct WeekPicture: View {
    let week: NotificationPicture.Week

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                legend(Text("Sleep"), StrandPalette.restColor)
                legend(Text("Training"), StrandPalette.effortColor)
            }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(week.days, id: \.day) { day in
                    VStack(spacing: 4) {
                        GeometryReader { geo in
                            HStack(alignment: .bottom, spacing: 4) {
                                // No bar for a night nobody knows; a day without training is a rest day and gets a dot.
                                bar(day.asleepShare, StrandPalette.restColor, geo.size.height)
                                if day.trainingMinutes > 0 { bar(day.trainingShare, StrandPalette.effortColor, geo.size.height) } else {
                                    Circle().fill(StrandPalette.textTertiary).frame(width: 5, height: 5).frame(width: 12)
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        }
                        Text(verbatim: letter(day.day)).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func legend(_ name: Text, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            name.font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
        }
    }

    @ViewBuilder
    private func bar(_ share: Double?, _ color: Color, _ height: CGFloat) -> some View {
        if let share {
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(color).frame(width: 12, height: max(4, share * height))
        } else {
            Color.clear.frame(width: 12, height: 1)
        }
    }

    private func letter(_ day: String) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = AppLanguage.activeLocale
        guard let date = WeightSeries.date(forDay: day) else { return "" }
        return calendar.veryShortStandaloneWeekdaySymbols[calendar.component(.weekday, from: date) - 1]
    }
}
