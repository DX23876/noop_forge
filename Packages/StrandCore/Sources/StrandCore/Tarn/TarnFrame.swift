import Foundation

// The numbers a painter needs for one picture of a place: where sun and moon stand in it, how thick the air is, and the
// place's own measures. Both phones' painters read these two structs as they stand, so their fields, their order and
// their types follow `SceneU` and `PlaceU` in the shader.
//
// Analysis migration required: no. The scene shows stored values and changes none.

/// One moment as the shader reads it (`SceneU`).
public struct TarnSceneUniforms: Sendable {
    public var size = SIMD2<Float>(402, 874), scale: Float = 3, time: Float = 0
    public var sunDir = SIMD3<Float>(0, 1, 0), sunAlt: Float = 0
    public var moonDir = SIMD3<Float>(0, 1, 0), moonAlt: Float = 0
    public var sunAz: Float = 0, moonAz: Float = 0, moonLit: Float = 0, moonWax: Float = 1
    public var mist: Float = 0, haze: Float = 0.02, lamp: Float = 0, light: Float = 0
    public var starTurn: Float = 0, offsetX: Float = 19
    public var wind: Float = 1, extra: Float = 0, disc: Float = 1
    public var cap: Float = 0
    public init() {}
}

/// One place as the shader reads it (`PlaceU`).
public struct TarnPlaceUniforms: Sendable {
    var size = SIMD2<Float>(), band = SIMD2<Float>()
    var horizonY: Float = 0, k: Float = 0, eye: Float = 0, mistTop: Float = 0, mistFrom: Float = 0, mistTo: Float = 0
    var capEdge = SIMD2<Float>(), capTop = SIMD2<Float>(), capFrom = SIMD2<Float>()
    var capDist: Float = 0, nearTrees: Float = 0, shore: Float = 0, shoreSeen: Float = 0
    var lampAt = SIMD2<Float>(), chimney = SIMD2<Float>(), stars = SIMD2<Float>(), filterEdge = SIMD2<Float>()
    var moonRadius: Float = 0
    var lampColour = SIMD3<Float>(), rock = SIMD3<Float>(), snow = SIMD3<Float>(), woodA = SIMD3<Float>()
    var woodB = SIMD3<Float>(), deep = SIMD3<Float>(), chartWater = SIMD3<Float>(), filter = SIMD3<Float>()
}

/// One landscape: `place.json` beside its baked maps.
public struct TarnPlace: Decodable, Sendable {
    struct Mist: Decodable, Sendable { let top, from, to: Float; let clearAt, fullAt: Double }
    struct Cap: Decodable, Sendable { let full, none, distance: Float; let top, from: [Float] }
    struct Near: Decodable, Sendable { let trees, shore, shoreSeen: Float }
    struct Lamp: Decodable, Sendable { let at, colour: [Float] }
    struct Filter: Decodable, Sendable { let colour, edge: [Float] }
    /// How the true sun and moon are brought into the picture: half the view in degrees, how far round the light
    /// swings, above which height the sun climbs less than it does and by how much, and the same for the moon.
    struct Path: Decodable, Sendable { let view, side, knee, above, moon: Double }

    public let size: [Float]
    public let horizonY: Float
    public let tangent: Float
    let eye: Float
    let band: [Float]
    /// The baked maps' width and height.
    public let map: [Int]
    let mist: Mist
    let haze: [Double]
    let cap: Cap
    let near: Near
    let lamp: Lamp
    let chimney: [Float]
    let moonRadius: Float
    let stars, rock, snow: [Float]
    let wood: [[Float]]
    let deep, chartWater: [Float]
    let filter: Filter
    let sun: Path
    /// The marks of a trail up the mountain, foot first, in the picture's own points.
    public let way: [[Double]]?

    public static func decode(_ data: Data) -> TarnPlace? { try? JSONDecoder().decode(TarnPlace.self, from: data) }

    public var uniforms: TarnPlaceUniforms {
        func two(_ v: [Float]) -> SIMD2<Float> { SIMD2(v[0], v[1]) }
        func three(_ v: [Float]) -> SIMD3<Float> { SIMD3(v[0], v[1], v[2]) }
        var u = TarnPlaceUniforms()
        u.size = two(size); u.band = two(band); u.horizonY = horizonY; u.k = tangent; u.eye = eye
        u.mistTop = mist.top; u.mistFrom = mist.from; u.mistTo = mist.to
        u.capEdge = SIMD2(cap.full, cap.none); u.capTop = two(cap.top); u.capFrom = two(cap.from); u.capDist = cap.distance
        u.nearTrees = near.trees; u.shore = near.shore; u.shoreSeen = near.shoreSeen
        u.lampAt = two(lamp.at); u.chimney = two(chimney); u.stars = two(stars); u.filterEdge = two(filter.edge)
        u.moonRadius = moonRadius; u.lampColour = three(lamp.colour); u.rock = three(rock); u.snow = three(snow)
        u.woodA = three(wood[0]); u.woodB = three(wood[1]); u.deep = three(deep); u.chartWater = three(chartWater)
        u.filter = three(filter.colour)
        return u
    }

    /// The picture at `date` in a picture `width` by `height` points, with the air `recovery` brings.
    public func moment(date: Date, recovery: Double?, nightsLearned: Int, width: Float, height: Float, scale: Float,
                       time: Float) -> TarnSceneUniforms {
        let s = TarnSky().state(date)
        var u = TarnSceneUniforms()
        u.size = SIMD2(width, height); u.scale = scale; u.time = time; u.offsetX = (size[0] - width) / 2
        func stand(_ part: Double, _ alt: Double) -> (SIMD3<Float>, Float) {
            let c = min(1.25, max(-0.25, part)) * 2 - 1                     // -1 left edge, +1 right edge
            let az = sun.view * .pi / 180 * c
            let d = SIMD3<Double>(tan(az), tan(min(alt, 0.60)), 1)
            let length = (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot()
            let side = (c < 0 ? -1.0 : 1.0) * pow(abs(c), 0.6) * sun.side * .pi / 180
            return (SIMD3<Float>(Float(d.x / length), Float(d.y / length), Float(d.z / length)), Float(side))
        }
        // Above a few degrees the sun climbs less than it does, so a high one still stands in the picture and not
        // behind the figures. The moon stands lower than it is for the same reason.
        let knee = sun.knee * Double.pi / 180
        let seen = s.sunAlt < knee ? s.sunAlt : knee + (s.sunAlt - knee) * sun.above
        (u.sunDir, u.sunAz) = stand(s.dayPart, seen)
        (u.moonDir, u.moonAz) = stand(s.moonPart, s.moonAlt * sun.moon)
        u.sunAlt = Float(s.sunAlt); u.moonAlt = Float(s.moonAlt); u.moonLit = Float(s.moonLit)
        u.moonWax = s.waxing ? 1 : -1
        let air = TarnWeather.air(recovery: recovery, nightsLearned: nightsLearned)
        u.mist = Float(air.mist); u.haze = Float(haze[0] + haze[1] * air.mist); u.cap = Float(air.cloud)
        let dusk = min(1, max(0, (s.sunAlt + 0.02) / 0.07))
        u.lamp = Float(1 - dusk * dusk * (3 - 2 * dusk))
        u.starTurn = Float(s.turn)
        return u
    }
}

public extension TarnPlace {
    /// A trail through `marks` as single points, eight to a stretch, so a share of the way has a place on it
    /// (Catmull-Rom, through every mark). Fewer than four marks come back as they are.
    static func trail(_ marks: [[Double]]) -> [[Double]] {
        let marks = marks.filter { $0.count == 2 }
        guard marks.count > 3, let last = marks.last else { return marks }
        var out: [[Double]] = []
        for i in 0..<(marks.count - 1) {
            let a = marks[max(0, i - 1)], b = marks[i], c = marks[i + 1], d = marks[min(marks.count - 1, i + 2)]
            for k in 0..<8 {
                let t = Double(k) / 8
                out.append((0...1).map { (n: Int) -> Double in
                    let line: Double = 2 * b[n] + (c[n] - a[n]) * t
                    let bent: Double = 2 * a[n] - 5 * b[n] + 4 * c[n] - d[n], turned: Double = 3 * b[n] - a[n] - 3 * c[n] + d[n]
                    let bend: Double = bent * t * t, turn: Double = turned * t * t * t
                    return 0.5 * (line + bend + turn)
                })
            }
        }
        return out + [last]
    }

    /// The name of the bundled still (`stills/<name>.heic`) closest to `date` and the air `recovery` brings, for a
    /// phone that keeps the place still.
    static func still(date: Date, recovery: Double?) -> String {
        let s = TarnSky().state(date)
        let degrees = s.sunAlt * 180 / .pi
        let hour = degrees < -7 ? "night" : degrees < 4.5 ? (s.dayPart < 0.5 ? "dawn" : "dusk")
            : s.dayPart < 0.37 ? "morning" : s.dayPart > 0.62 ? "afternoon" : "noon"
        return "\(hour)-\((recovery ?? 100) < 52 ? "mist" : "clear")"
    }
}
