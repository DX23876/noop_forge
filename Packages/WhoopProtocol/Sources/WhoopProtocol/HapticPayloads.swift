import Foundation

/// WHOOP 5.0 / MG (device family GOOSE/MAVERICK) haptic + alarm command payload encoders.
///
/// These are WHOOP 5.0/MG protocol facts — command numbers, field offsets and byte layouts —
/// documented as factual wire-format observations for interoperability; no proprietary code is
/// reproduced (see ATTRIBUTION.md / DISCLAIMER.md). Swift twin of the Android
/// `protocol/AlarmPayload.kt`; byte parity is pinned by cross-platform golden frames in both
/// test suites. All multi-byte fields are little-endian. Revision values: REVISION_1=1,
/// REVISION_2=2, REVISION_4=4.
///
/// EXPERIMENTAL (same posture as the Android client): unlike the maverick buzz (hardware-confirmed
/// on a real MG), the rev4 alarm layout is self-consistent and arming has been ACKed on hardware.
/// One full wake chain has since been captured on an MG, STRAP_DRIVEN_ALARM_EXECUTED (57) then
/// HAPTICS_FIRED (60) (#864, 2026-08-25), with a second wake reported on a 5.0 without a log
/// (#2464). Neither has been shown to repeat, so the caller still gates this behind Protocol probes
/// and the UI does not promise a wake.

/// The canonical WHOOP waveform-effect pair, used by both the notification buzz and the wake alarm.
private let waveformEffects: [UInt8] = [47, 152, 0, 0, 0, 0, 0, 0]

public enum MaverickHaptics {
    /// 12-byte payload for RUN_HAPTIC_PATTERN_MAVERICK (cmd 19/0x13) — a buzz on a 5/MG strap:
    /// `[REVISION_1][waveFormEffect1..8][loopControlForEffects u16 LE = 0][overallLoop]`.
    ///
    /// `overallLoop` counts the repeats that follow the FIRST pulse, not the total, so `loops` is written
    /// as `loops - 1`. HARDWARE-CONFIRMED on a real WHOOP 5/MG by @dwehrmann (#926): writing 3 produced
    /// FOUR buzzes. The model also explains the behaviour that shipped for years — the hardcoded `0` in
    /// `BLEManager.send` / `WhoopBleClient.send` meant "no repeats", which is exactly the single identical
    /// buzz every BuzzPattern used to give; a reading where 0 meant "zero buzzes" would predict silence.
    ///
    /// This function ENCODED THE OPPOSITE convention until that measurement existed — it wrote `loops`
    /// straight into the byte, so asking it for one buzz would have produced two. It was documented as the
    /// only code that knew how to build a variable-loop body, which is precisely why the error mattered:
    /// the next caller to adopt it would have inherited a silent off-by-one from the file that claims
    /// authority over this field.
    ///
    /// Clamped to 1...8 (`overallLoop` 0...7), 7 being the largest value any captured body evidences — the
    /// alarm's long wake train (`AlarmPayload.setAlarmRev4`, pinned in `DeviceFamilyFramingTests`). The old
    /// `UInt8(clamping:)` admitted 255, a value nothing has ever observed on the wire.
    ///
    /// Kotlin twin: `WhoopBleClient.maverickHapticBody`.
    public static func notificationBuzz(loops: Int) -> [UInt8] {
        [0x01] + waveformEffects + [0x00, 0x00, UInt8(min(max(loops, 1), 8) - 1)]
    }
}

/// The preset buzz (RUN_HAPTICS_PATTERN, pattern 2) for a number of whole patterns, as each strap reads its count
/// (PR #124 by @Partixel). The caller asks for `pulses` patterns, the first included.
///
/// A WHOOP 4.0 reads byte 1 as the repeats AFTER the first pattern, as the 5/MG reads its `overallLoop`
/// (`MaverickHaptics.notificationBuzz`): writing the total there gave one pattern too many. Observed by @Partixel on a
/// WHOOP 4.0 (one execution of pattern 2 is two short vibrations); not yet confirmed on the fork's own straps. On a
/// 5/MG the body is rebuilt from byte 1 by `MaverickHaptics.notificationBuzz`, which subtracts the one itself, so the
/// total goes there unchanged.
///
/// Kotlin reaches it through the core (`wrist.buzzPayload`); the iPhone calls it directly.
public enum StrapBuzz {
    /// The most whole patterns one command asks for (the 5/MG `overallLoop` 0...7).
    public static let maxPulses = 8

    /// The five-byte RUN_HAPTICS_PATTERN payload `[2, count, 0, 0, 0]` for `pulses` whole patterns on `family`.
    public static func presetPayload(pulses: Int, family: DeviceFamily) -> [UInt8] {
        let total = min(max(pulses, 1), maxPulses)
        let count = family == .whoop4 ? total - 1 : total
        return [2, UInt8(count), 0, 0, 0]
    }
}

public enum AlarmPayload {
    /// SET_ALARM_TIME (cmd 66) REVISION_4 body — 20 bytes; the strap arms its own RTC and fires the
    /// wake haptic itself (a strap-driven wake event) even with the Mac asleep. Wire layout,
    /// confirmed against captured frames:
    /// ```
    ///   [0]      0x04 (REVISION_4)
    ///   [1]      alarmId
    ///   [2..5]   u32 LE epoch seconds
    ///   [6..7]   u16 LE subseconds = (ms % 1000) * 32768 / 1000   (1/32768-s fixed point)
    ///   [8..19]  haptic pattern: 8 effects + u16 LE loopControl(0) + overallLoop(7) + duration(30)
    /// ```
    public static func setAlarmRev4(wakeEpochMs: Int64, alarmId: UInt8 = 1) -> [UInt8] {
        // Clamp rather than trap (matches armStrapAlarm's WHOOP4 posture for absurd dates).
        let seconds = UInt32(clamping: wakeEpochMs / 1000)
        let subseconds = UInt16(clamping: (max(0, wakeEpochMs % 1000) * 32768) / 1000)
        return [0x04, alarmId,
                UInt8(seconds & 0xFF), UInt8((seconds >> 8) & 0xFF),
                UInt8((seconds >> 16) & 0xFF), UInt8((seconds >> 24) & 0xFF),
                UInt8(subseconds & 0xFF), UInt8((subseconds >> 8) & 0xFF)]
            + waveformEffects
            + [0x00, 0x00, 0x07, 30]   // loopControl u16 LE, overallLoop=7, duration=30 s
    }

    /// DISABLE_ALARM (cmd 69) REVISION_2 body `[0x02, 0xFF]` (the 5/MG form).
    public static func disableRev2() -> [UInt8] { [0x02, 0xFF] }

    /// RUN_ALARM (cmd 68) REVISION_2 body `[0x02, alarmId]` — fire the stored alarm now.
    public static func runAlarmRev2(alarmId: UInt8 = 1) -> [UInt8] { [0x02, alarmId] }

    /// GET_ALARM_TIME (cmd 67) body for a 5/MG, `[0x04, alarmId]` (docs/PROTOCOL_ALARMS.md). Reads, changes nothing.
    public static func getAlarmRev4(alarmId: UInt8 = 1) -> [UInt8] { [0x04, alarmId] }

    /// What a 5/MG says it has stored.
    public enum Stored: Equatable, Sendable {
        /// It holds an alarm for this time, in epoch seconds.
        case time(Int)
        /// The time reads zero: cleared, never set, or its own read failed. It does not say which.
        case zero
    }

    /// The stored alarm in a 5/MG GET_ALARM_TIME answer, `payload` being what follows the result byte: the record
    /// SET sends, back again (21 bytes, at most three of padding behind it). Documented, never captured from a strap,
    /// so anything that does not fit it exactly is nil and claims nothing. Twin of Kotlin `AlarmPayload.stored`.
    public static func stored(in payload: [UInt8], alarmId: UInt8 = 1) -> Stored? {
        guard (20...24).contains(payload.count), payload[0] == 0x04, payload[1] == alarmId else { return nil }
        // Read in 64 bits: this package is built for the watch too, where an Int has 32.
        let epoch = Int64(payload[2]) | Int64(payload[3]) << 8 | Int64(payload[4]) << 16 | Int64(payload[5]) << 24
        if epoch == 0 { return .zero }
        return (1_500_000_000...4_102_444_800).contains(epoch) ? Int(exactly: epoch).map(Stored.time) : nil
    }
}
