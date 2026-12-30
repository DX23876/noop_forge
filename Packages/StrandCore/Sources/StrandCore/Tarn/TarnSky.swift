import Foundation

/// Where sun and moon stand at one moment. Part of the Tarn scene; both phones paint from these numbers.
public struct TarnSkyState: Equatable, Sendable {
    public var sunAlt: Double      // radians
    public var moonAlt: Double
    public var dayPart: Double     // 0 at sunrise, 1 at sunset, beyond that before and after
    public var moonPart: Double    // 0 at moonrise, 1 at moonset
    public var moonLit: Double
    public var waxing: Bool
    public var turn: Double        // how far the stars have turned
}

/// Sun and moon from the date and a place alone, accurate to a fraction of a degree. No location is read: the caller says
/// where, and the default is the middle of Europe the scene was built for.
public struct TarnSky: Sendable {
    public var latitude: Double
    public var longitude: Double
    public init(latitude: Double = 50.0, longitude: Double = 9.0) { self.latitude = latitude; self.longitude = longitude }
    private static func rad(_ d: Double) -> Double { d * .pi / 180 }
    private static func rev(_ d: Double) -> Double { let x = d.truncatingRemainder(dividingBy: 360); return x < 0 ? x + 360 : x }
    private static func days(_ date: Date) -> Double { date.timeIntervalSince1970 / 86400 + 2440587.5 - 2451543.5 }

    private static func sun(_ d: Double) -> (lon: Double, ra: Double, dec: Double, L: Double, M: Double) {
        let w = 282.9404 + 4.70935e-5 * d, e = 0.016709 - 1.151e-9 * d, M = rev(356.0470 + 0.9856002585 * d)
        let E = eccentric(M, e)
        let x = cos(rad(E)) - e, y = sin(rad(E)) * sqrt(1 - e * e)
        let v = atan2(y, x) * 180 / .pi, lon = rev(v + w), ob = rad(23.4393 - 3.563e-7 * d)
        let xs = cos(rad(lon)), ys = sin(rad(lon))
        return (lon, atan2(ys * cos(ob), xs), asin(ys * sin(ob)), rev(w + M), M)
    }
    // Typed and in steps, here and below: the older compiler that builds the release gives up on such sums as one expression.
    private static func eccentric(_ M: Double, _ e: Double) -> Double {
        let swing: Double = 180 / Double.pi * e * sin(rad(M)), more: Double = 1 + e * cos(rad(M))
        return M + swing * more
    }
    private static func moon(_ d: Double) -> (lon: Double, ra: Double, dec: Double) {
        let N = 125.1228 - 0.0529538083 * d, i = 5.1454, w = 318.0634 + 0.1643573223 * d, a = 60.2666, e = 0.054900
        let M = rev(115.3654 + 13.0649929509 * d)
        var E = eccentric(M, e)
        for _ in 0..<4 {
            let swing: Double = 180 / Double.pi * e * sin(rad(E)), off: Double = E - swing - M
            E -= off / (1 - e * cos(rad(E)))
        }
        let x = a * (cos(rad(E)) - e), y = a * sqrt(1 - e * e) * sin(rad(E))
        let r = hypot(x, y), v = atan2(y, x) * 180 / .pi, vw = rad(v + w)
        let cn: Double = cos(rad(N)), sn: Double = sin(rad(N)), ci: Double = cos(rad(i))
        let xe: Double = r * (cn * cos(vw) - sn * sin(vw) * ci)
        let ye: Double = r * (sn * cos(vw) + cn * sin(vw) * ci), ze: Double = r * sin(vw) * sin(rad(i))
        var lon = atan2(ye, xe) * 180 / .pi, lat = atan2(ze, hypot(xe, ye)) * 180 / .pi
        let s = sun(d), Lm = rev(N + w + M), D = Lm - s.L, F = Lm - N
        let D2: Double = 2 * D
        let east: [(Double, Double)] = [(-1.274, M - D2), (0.658, D2), (-0.186, s.M), (-0.059, 2 * M - D2),
                                        (-0.057, M - D2 + s.M), (0.053, M + D2), (0.046, D2 - s.M), (0.041, M - s.M)]
        let north: [(Double, Double)] = [(-0.173, F - D2), (-0.055, M - F - D2), (-0.046, M + F - D2), (0.033, F + D2)]
        lon += waves(east)
        lat += waves(north)
        let ob = rad(23.4393), xh = cos(rad(lon)) * cos(rad(lat)), yh = sin(rad(lon)) * cos(rad(lat)), zh = sin(rad(lat))
        return (rev(lon), atan2(yh * cos(ob) - zh * sin(ob), xh), asin(yh * sin(ob) + zh * cos(ob)))
    }
    private static func waves(_ terms: [(Double, Double)]) -> Double {
        var sum = 0.0
        for (size, angle) in terms { sum += size * sin(rad(angle)) }
        return sum
    }
    private func altitude(_ ra: Double, _ dec: Double, _ d: Double) -> Double {
        let ut = (d - floor(d)) * 24, s = Self.sun(d), gmst: Double = s.L / 15 + 12 + ut
        let lst: Double = Self.rad((gmst + longitude / 15) * 15), H: Double = lst - ra, lat: Double = Self.rad(latitude)
        let up: Double = sin(lat) * sin(dec), side: Double = cos(lat) * cos(dec) * cos(H)
        return asin(up + side)
    }
    public func sunAltitude(_ date: Date) -> Double { let d = Self.days(date), s = Self.sun(d); return altitude(s.ra, s.dec, d) }
    public func moonAltitude(_ date: Date) -> Double { let d = Self.days(date), m = Self.moon(d); return altitude(m.ra, m.dec, d) - Self.rad(0.95) * 0.9 }

    /// The rise before and the set after a moment, stepping outward from it (or the nearest pair when it is down).
    public func window(around date: Date, level: Double, _ alt: (Date) -> Double) -> (rise: Date, set: Date) {
        func cross(_ from: Date, _ step: Double) -> Date {
            var t = from
            for _ in 0..<400 { let n = t.addingTimeInterval(step); let a = alt(t) - level, b = alt(n) - level
                if (a > 0) != (b > 0) { return t.addingTimeInterval(step * a / (a - b)) }
                t = n }
            return t
        }
        if alt(date) > level { return (cross(date, -600), cross(date, 600)) }
        // down: take whichever is nearer, the last set or the next rise
        let lastSet = cross(date, -600), nextRise = cross(date, 600)
        if date.timeIntervalSince(lastSet) < nextRise.timeIntervalSince(date) { return (cross(lastSet.addingTimeInterval(-900), -600), lastSet) }
        return (nextRise, cross(nextRise.addingTimeInterval(900), 600))
    }
    public func sunWindow(_ date: Date) -> (rise: Date, set: Date) { window(around: date, level: Self.rad(-0.83), sunAltitude) }

    public func state(_ date: Date) -> TarnSkyState {
        let d = Self.days(date), s = Self.sun(d), m = Self.moon(d), w = sunWindow(date), mw = window(around: date, level: 0, moonAltitude)
        let age = Self.rev(m.lon - s.lon)
        return TarnSkyState(sunAlt: sunAltitude(date), moonAlt: moonAltitude(date),
                        dayPart: date.timeIntervalSince(w.rise) / w.set.timeIntervalSince(w.rise),
                        moonPart: date.timeIntervalSince(mw.rise) / mw.set.timeIntervalSince(mw.rise),
                        moonLit: (1 - cos(Self.rad(age))) / 2, waxing: age < 180, turn: (d - floor(d)) * 2 * .pi)
    }
}
