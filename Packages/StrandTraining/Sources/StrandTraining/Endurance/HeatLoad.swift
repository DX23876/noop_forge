import Foundation

// MARK: - Heat load outdoors, with the sun and the wind as they were
//
// `RaceConditions.heatLoad` assumes full sun and light wind, which is right for warning before a race and too high for
// counting what a session was: at night it reads about 6 degrees too much. This one takes radiation or cloud, the
// height of the sun and the wind, and gives the same index (wet bulb globe temperature), so `HeatClass` reads both.
//
//   load = 0.7 natural wet bulb + 0.2 globe + 0.1 air   (ISO 7243, in the sun)
//
// The wet bulb after Stull 2011 (J Appl Meteorol Climatol 50:2267-2269), the relation of globe and radiant temperature
// after ISO 7726 and the sum above are ported from pythermalcomfort (MIT License, Copyright (c) 2019 Federico Tartarini;
// see ATTRIBUTION.md) and checked against its output. The step from the shaded to the natural wet bulb is Bernard and
// Pourmoghani 1999 (Appl Occup Environ Hyg 14:32-37). The whole was compared with the method of Liljegren et al. 2008
// (J Occup Environ Hyg 5:645-655) over 6000 made-up hours from 10 to 42 degrees: 0.5 degrees apart on average, 1.1 at
// most in 95 of 100 (`HeatLoadTests` repeats a part of it).
//
// Analysis migration required: no.

public enum HeatLoad {

    /// Wet bulb temperature in the shade, from air temperature and relative humidity in percent (5 to 99).
    static func wetBulb(_ t: Double, humidity: Double) -> Double {
        let h = min(99, max(5, humidity))
        return t * atan(0.151977 * (h + 8.313659).squareRoot()) + atan(t + h) - atan(h - 1.676331)
            + 0.00391838 * pow(h, 1.5) * atan(0.023101 * h) - 4.686035
    }

    static let sigma = 5.67e-8, globeM = 0.15, globeEmissivity = 0.95

    /// Heat a globe loses to the air, W/m2 per degree: the larger of free and forced convection.
    private static func convection(_ globe: Double, _ air: Double, _ wind: Double) -> Double {
        max(6.3 * pow(max(0, wind), 0.6) / pow(globeM, 0.4), 1.4 * pow(abs(globe - air) / globeM, 0.25))
    }

    /// Mean radiant temperature from a globe thermometer.
    static func radiant(globe: Double, air: Double, wind: Double) -> Double {
        pow(pow(globe + 273.15, 4) + convection(globe, air, wind) * (globe - air) / (globeEmissivity * sigma), 0.25) - 273.15
    }

    /// The globe temperature that belongs to a radiant temperature: `radiant` turned round.
    static func globe(radiant tr: Double, air: Double, wind: Double) -> Double {
        var lo = min(air, tr) - 1, hi = max(air, tr) + 1
        for _ in 0..<40 {
            let m = (lo + hi) / 2
            if radiant(globe: m, air: air, wind: wind) < tr { lo = m } else { hi = m }
        }
        return (lo + hi) / 2
    }

    /// A wet thermometer in sun and wind.
    static func naturalWetBulb(_ wet: Double, air: Double, globe: Double, wind: Double) -> Double {
        let d = globe - air
        if d < 4 {
            let c = wind < 0.03 ? 0.85 : (wind < 3 ? 0.96 + 0.069 * log10(wind) : 1)
            return air - c * (air - wet)
        }
        return wet + 0.25 * d + (wind < 0.1 ? 1.1 : (wind < 1 ? 0.1 / pow(wind, 1.1) - 0.2 : -0.1))
    }

    /// Radiation on level ground under a clear sky, W/m2 (Haurwitz 1945, J Meteorol 2:154-166, the coefficients as
    /// pvlib uses them), less under cloud (Kasten and Czeplak 1980, Sol Energy 24:177-189). Without a cloud cover the
    /// sky counts as clear: an estimate that rather warns than soothes.
    public static func radiation(sunHeightDeg: Double, cloud: Double?) -> Double {
        let c = sin(sunHeightDeg * .pi / 180)
        guard c > 0.01 else { return 0 }
        return 1_098 * c * exp(-0.059 / c) * (1 - 0.75 * pow(min(1, max(0, cloud ?? 0)), 3.4))
    }

    /// The load of one hour. `sunHeightDeg` below zero is night. nil for values that are none.
    public static func outdoor(_ w: RaceConditions, sunHeightDeg: Double) -> Double? {
        let t = w.temperatureC
        guard t.isFinite, w.dewPointC.isFinite, w.windMps.isFinite, sunHeightDeg.isFinite, (-40...60).contains(t) else { return nil }
        func vapour(_ t: Double) -> Double { 6.112 * exp(17.62 * t / (243.12 + t)) }
        let e = vapour(w.dewPointC), wet = wetBulb(t, humidity: 100 * e / vapour(t))
        // From the mast at 10 m to the height of a person. Assumption: open land by day.
        let wind = max(0.3, 0.72 * w.windMps)
        let cosine = sin(sunHeightDeg * .pi / 180)
        let sun = cosine > 0 ? min(1_200, max(0, w.radiationWm2 ?? radiation(sunHeightDeg: sunHeightDeg, cloud: w.cloud))) : 0
        // The part that comes straight from the sun (Liljegren 2008) and how much of it a globe catches.
        let clear = min(0.85, max(0.01, sun / max(1, 1_367 * cosine)))
        let direct = cosine > 0.05 ? min(0.9, max(0, exp(3 - 1.34 * clear - 1.65 / clear))) : 0
        let caught = 1.2 + (cosine > 0.05 ? direct * (1 / (2 * cosine) - 1) : 0)
        // Sky and ground, with the emissivity of a clear sky (Oke), plus the sun; 0.2 comes back from the ground.
        let k4 = pow(t + 273.15, 4) * 0.5 * (min(1, 0.575 * pow(e, 0.143)) + 1) + sun * caught / (2 * sigma)
        let g = globe(radiant: pow(k4, 0.25) - 273.15, air: t, wind: wind)
        return 0.7 * naturalWetBulb(wet, air: t, globe: g, wind: wind) + 0.2 * g + 0.1 * t
    }
}

extension Daylight {
    /// How high the sun stands at a moment, degrees above the horizon; the equations of `sun(lat:lon:day:...)`.
    public static func sunHeightDeg(lat: Double, lon: Double, ts: Double) -> Double {
        let days = (ts / 86_400).rounded(.down), minutes = (ts - days * 86_400) / 60
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let n = calendar.ordinality(of: .day, in: .year, for: Date(timeIntervalSince1970: ts)) ?? 1
        let g = 2 * Double.pi / 365 * (Double(n) - 1 + (minutes / 60 - 12) / 24)
        let (time, decl) = solar(g)
        let hour = (minutes + time + 4 * lon) / 4 - 180, phi = lat * .pi / 180
        let c = sin(phi) * sin(decl) + cos(phi) * cos(decl) * cos(hour * .pi / 180)
        return asin(min(1, max(-1, c))) * 180 / .pi
    }
}
