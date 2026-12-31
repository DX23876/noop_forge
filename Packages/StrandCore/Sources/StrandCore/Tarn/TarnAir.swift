import Foundation

/// The colours of the air for one position of sun and moon, worked out once and handed to the picture as a small table.
/// Plain arithmetic without a graphics chip, so that every phone paints from the same numbers. Only the camera belongs to a place.
public struct TarnAir: Sendable {
    public static let wide = 48, high = 96
    public private(set) var sky: [Float] = []             // 48 x 96 x 4, the sky as the camera sees it, top row first
    /// What falls on the land: 0 sun, 1 sun on the heights, 2 light from above, 3 light from the horizon, 4 moon, 5 sun at the high cloud,
    /// 6 exposure and brightness, 7 the sun's disc, 8 the moon's disc, 9 the sun on the water.
    public private(set) var light: [SIMD4<Float>] = []

    private typealias V = SIMD3<Float>
    // The few vector operations needed, written out: the Apple vector library does not exist on Android.
    private static func dot(_ a: V, _ b: V) -> Float { a.x * b.x + a.y * b.y + a.z * b.z }
    private static func length(_ a: V) -> Float { sqrtf(dot(a, a)) }
    private static func normalize(_ a: V) -> V { a / length(a) }
    private static func normalize(_ a: SIMD2<Float>) -> SIMD2<Float> { a / sqrtf(a.x * a.x + a.y * a.y) }
    private static func dot(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { a.x * b.x + a.y * b.y }
    private static func mix(_ a: V, _ b: V, _ t: V) -> V { a + (b - a) * t }
    private static let ray = V(5.802, 13.558, 33.1) * 1e-3, oz = V(0.650, 1.881, 0.085) * 1e-3, mie: Float = 4.2e-3, ground: Float = 6360, top: Float = 6460
    private static func lum(_ c: V) -> Float { Self.dot(c, V(0.2126, 0.7152, 0.0722)) }
    private static func e(_ v: V) -> V { V(expf(v.x), expf(v.y), expf(v.z)) }
    private static func soft(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
    private static func out(_ o: V, _ d: V, _ r: Float) -> Float { let b = Self.dot(o, d), c = Self.dot(o, o) - r * r, h = b * b - c; return h < 0 ? -1 : -b + sqrtf(h) }
    private static func dense(_ h: Float) -> V { V(expf(-h / 8), expf(-h / 1.2), max(0, 1 - abs(h - 25) / 15)) }
    private static func depth(_ p: V, _ d: V, _ n: Int) -> V { let s = out(p, d, top) / Float(n); var o = V(); for i in 0..<n { o += dense(max(0, Self.length(p + d * s * (Float(i) + 0.5)) - ground)) * s }; return o }
    private static func through(_ o: V) -> V { e(-(ray * o.x + V(repeating: mie * 1.11 * o.y) + oz * o.z)) }
    /// Light of a far source arriving at a height in km, with the soft edge of the earth's shadow.
    private static func arrive(_ h: Float, _ alt: Float) -> V {
        let dip = -sqrtf(2 * h / ground), v = soft(-0.010, 0.006, alt - dip), a = max(alt, dip + 0.002)
        return v * through(depth(V(0, ground + h + 0.01, 0), V(0, sinf(a), cosf(a)), 24))
    }

    // How much air lies between a height and a source at an angle. The only costly part, so it is kept: 64 heights by 256 angles.
    private static let far: [V] = (0..<64).flatMap { j -> [V] in let h = powf(Float(j) / 63, 2) * 99.9; return (0..<256).map { i in
        let q = Float(i) / 255 * 2 - 1, c = q * abs(q); return depth(V(0, ground + h, 0), V(0, c, sqrtf(max(0, 1 - c * c))), 8) } }
    private static func farDepth(_ h: Float, _ c: Float) -> V {
        // Typed and in steps, here and below: the older compiler that builds the release gives up on such sums as one expression.
        let y: Float = sqrtf(min(1, max(0, h / 99.9))) * 63
        let root: Float = c < 0 ? -sqrtf(-c) : sqrtf(c)
        let x: Float = (root * 0.5 + 0.5) * 255
        let i = min(254, Int(x)), j = min(62, Int(y))
        let a = V(repeating: x - Float(i)), b = V(repeating: y - Float(j)), at = j * 256 + i
        return far.withUnsafeBufferPointer { (f: UnsafeBufferPointer<V>) -> V in
            let low = Self.mix(f[at], f[at + 1], a), high = Self.mix(f[at + 256], f[at + 257], a)
            return Self.mix(low, high, b)
        }
    }
    private static let steps: [(t: Float, dt: Float)] = { var o: [(Float, Float)] = [], t0: Float = 0; for i in 0..<28 { let t1 = powf(Float(i + 1) / 28, 2.2); o.append(((t0 + t1) / 2, t1 - t0)); t0 = t1 }; return o }()

    public static func colour(_ look: SIMD3<Float>, _ sd: SIMD3<Float>) -> SIMD3<Float> {
        let ro = V(0, ground + 0.5, 0), rd = Self.normalize(V(look.x, max(look.y, 0.001), look.z)), tm = out(ro, rd, top), mu = Self.dot(rd, sd), g: Float = 0.78
        let gg: Float = g * g, round: Float = 1 + mu * mu
        let pr: Float = 3 / (16 * Float.pi) * round
        let ahead: Float = (1 - gg) * round, spread: Float = powf(1 + gg - 2 * g * mu, 1.5)
        let pm: Float = 3 / (8 * Float.pi) * ahead / ((2 + gg) * spread)
        var od = V(), lr = V(), lm = V(), ms = V(); let high = 0.30 + 0.70 * soft(-0.02, 0.22, sd.y)
        for s in steps {
            let p = ro + rd * (s.t * tm), r = Self.length(p), h = r - ground
            let step = V(repeating: s.dt * tm)      // typed, for the same older compiler
            let d: V = dense(h) * step; od += d
            let c = Self.dot(p, sd) / r, q = ground / r, hc = -sqrtf(max(0, 1 - q * q)), T = through(od), vis = soft(-0.012, 0.012, c - hc)
            if vis > 0 { let L = vis * through(farDepth(h, c)) * T; lr += L * d.x; lm += L * d.y }
            let vs = soft(-0.16, 0.10, c - hc); if vs > 0 {
                let share: Float = d.x * vs * high, ozone: V = e(-(oz * (180 * (1 - vs))))
                let lifted: V = T * share * ozone
                ms += lifted * V(0.052, 0.060, 0.066)
            }
        }
        let low: Float = 1 - soft(0, 0.20, abs(sd.y)), glow: Float = 1 + 2.6 * low
        let fine: V = lr * ray * (pr * (1 - 0.18 * low)), haze: V = lm * (mie * pm * glow), many: V = ms * ray * 1.4
        let r: V = 22 * (fine + haze + many)
        let az = Self.dot(Self.normalize(SIMD2(rd.x, rd.z)), Self.normalize(SIMD2(sd.x, sd.z) + 1e-4))
        let dusk: Float = soft(-0.18, -0.03, sd.y) * (1 - soft(0, 0.10, sd.y)), near: Float = 0.35 + 0.65 * soft(0.6, 1, az)
        let band: Float = dusk * expf(-max(rd.y, 0) * 6.5) * near, dim: Float = expf(-max(-sd.y, 0) * 34)
        let orange: V = V(1, 0.40, 0.13) * (band * dim * 0.30), fade: Float = expf(-max(rd.y - 0.1, 0) * 4)
        let rose: V = V(0.9, 0.32, 0.30) * (band * dim * 0.10 * fade)
        return r + orange + rose
    }

    /// `size` and `horizon` in points of the place, `k` the tangent of one point.
    public init(sun: SIMD3<Float>, sunAlt: Float, moon: SIMD3<Float>, moonAlt: Float, moonLit: Float, width: Float, horizon: Float, k: Float) {
        let power = 0.0034 * powf(max(moonLit, 0.02), 1.3) * Self.soft(-0.02, 0.10, moonAlt), mt = V(0.60, 0.82, 1.22) * power, night = V(0.00052, 0.00088, 0.00190)
        let day = sunAlt > -0.42, lit = power > 1e-7      // what can no longer be seen is not worked out
        func both(_ d: V) -> V { (day ? Self.colour(d, sun) : V()) + (lit ? Self.colour(d, moon) * mt : V()) }
        let count = Self.wide * Self.high * 4
        _ = Self.far; let rows = UnsafeMutableBufferPointer<Float>.allocate(capacity: count); rows.initialize(repeating: 1); defer { rows.deallocate() }      // every row is worked out by itself, on as many cores as there are
        DispatchQueue.concurrentPerform(iterations: Self.high) { y in for x in 0..<Self.wide {
            let across: Float = ((Float(x) + 0.5) / Float(Self.wide) - 0.5) * width * k
            let up: Float = (1 - (Float(y) + 0.5) / Float(Self.high)) * horizon * k
            let d = Self.normalize(V(across, up, 1)), rim: Float = powf(1 - min(1, max(0, d.y)), 6)
            let c: V = both(d) + night * (1 + 1.1 * rim), i = (y * Self.wide + x) * 4
            rows[i] = c.x; rows[i + 1] = c.y; rows[i + 2] = c.z } }
        sky = Array(rows)
        let n: (Float, Float, Float) -> V = { Self.normalize(V($0, $1, $2)) }
        let z: V = both(n(0.25, 1, 0.1)) + night
        var byDay = V(), byNight = V()
        if day {
            let right: V = Self.colour(n(0.9, 0.25, 0.4), sun), left: V = Self.colour(n(-0.9, 0.25, 0.4), sun)
            let behind: V = Self.colour(n(0.3, 0.25, -0.9), sun) * 2
            byDay = (right + left + behind) * 0.25
        }
        if lit { byNight = Self.colour(n(0.3, 0.3, -0.9), moon) * mt }
        let h: V = byDay + byNight + night * 1.4
        let moonFactor: Float = 22 * 0.30 * power
        let ofMoonlight: V = Self.arrive(0.5, moonAlt) * V(repeating: moonFactor)
        let mo: V = ofMoonlight * V(0.72, 0.88, 1.12)
        let ofSky: Float = Self.lum(z * 1.4 + h * 1.2), ofSun: Float = Self.lum(Self.arrive(0.8, sunAlt) * 6.6)
        let ofMoon: Float = Self.lum(Self.arrive(0.5, moonAlt) * (6.6 * power))
        let L: Float = ofSky + 0.10 * ofSun + 0.12 * ofMoon
        let darker: Float = 1 - 0.34 * Self.soft(0.10, 0.22, -sunAlt)      // a night stays darker than a dusk
        let ev: Float = min(24, 0.44 * powf(L, -0.80)) * darker
        let low: V = Self.arrive(0.3, sunAlt) * 6.6, heights: V = Self.arrive(2.2, sunAlt) * 6.6, cloud: V = Self.arrive(7, sunAlt) * 6.6
        let disc: V = Self.arrive(0.5, sun.y), moonDisc: V = Self.arrive(0.5, moonAlt), water: V = Self.arrive(0.3, sun.y) * 6.6
        let all: [V] = [low, heights, z, h, mo, cloud, V(ev, L, 0), disc, moonDisc, water]
        light = all.map { SIMD4<Float>($0, 1) }
    }
}
