import Foundation
import RoutePlan
import RouteTrial
import StrandTraining
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

// Command line of the trial. Every path is an argument; nothing is read or written anywhere else and nothing goes online.
//
//   routetrial-cli pack  <region.raw> <folder of .hgt> <out.ways> [noDeadEnds]
//   routetrial-cli info  <region.ways>
//   routetrial-cli bench <region.ways> <lat> <lon> <starts> <run|ride|climb>
//   routetrial-cli plan  <region.ways> <lat> <lon> <starts>
//   routetrial-cli loop  <region.ways> <lat> <lon> <running|cycling> <km> <climb or -> <out.geojson>

func peakMB() -> Double {
    var u = rusage()
    #if canImport(Glibc)
    getrusage(__rusage_who_t(RUSAGE_SELF.rawValue), &u)
    return Double(u.ru_maxrss) / 1_024
    #else
    getrusage(RUSAGE_SELF, &u)
    return Double(u.ru_maxrss) / 1_048_576
    #endif
}
func timed<T>(_ work: () throws -> T) rethrows -> (T, Double) {
    let start = Date()
    let out = try work()
    return (out, Date().timeIntervalSince(start))
}
func f(_ v: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f", v) }
func pad(_ s: String, _ n: Int) -> String { String(repeating: " ", count: max(0, n - s.count)) + s }
func quantile(_ v: [Double], _ q: Double) -> Double {
    let s = v.sorted()
    return s.isEmpty ? .nan : s[min(s.count - 1, Int((Double(s.count - 1) * q).rounded()))]
}
func load(_ path: String) throws -> Region { try Region(try Data(contentsOf: URL(fileURLWithPath: path))) }

/// Starts on a spiral around the middle, so town and country both have their share.
func spiral(_ middle: WayPoint, _ count: Int) -> [WayPoint] {
    (0..<count).map { i in
        let turn = Double(i) * 2.399963, far = 9_000 * (Double(i) / Double(max(1, count - 1))).squareRoot()
        return WayPoint(lat: middle.lat + Int32(cos(turn) * far / 1.112), lon: middle.lon + Int32(sin(turn) * far / 1.112 / 0.65))
    }
}

/// One session of each kind, as the plan writes them.
func week() -> [(String, StudioSession, Double)] {
    func step(_ role: StudioStep.Role, _ minutes: Double, _ effort: StudioEffort, cue: String? = nil) -> StudioStep {
        StudioStep(role: role, length: .seconds(Int(minutes * 60)), target: .effort(effort), cue: cue)
    }
    func group(_ n: Int, _ children: [StudioStep]) -> StudioStep { StudioStep(role: .work, length: .seconds(0), children: children, repeats: n) }
    func session(_ family: PlannedDay.Family, _ steps: [StudioStep], _ reasons: [StudioReason] = []) -> StudioSession {
        StudioSession(family: family, effort: .easy, title: "", weekday: .monday, minutes: 0, content: .endurance(.init(steps: steps)), reasons: reasons)
    }
    let warm = step(.warmup, 15, .easy), cool = step(.cooldown, 10, .easy), run = 2.8, ride = 6.5
    return [
        ("run recovery 30", session(.running, [step(.steady, 30, .recovery)], [.recoveryDay]), run),
        ("run easy 45", session(.running, [step(.steady, 45, .easy)]), run),
        ("run long 100", session(.running, [step(.steady, 100, .easy)], [.keyLongSession]), run),
        ("run 2 x 12 even", session(.running, [warm, group(2, [step(.work, 12, .threshold), step(.recover, 2, .easy)]), cool]), run),
        ("run 5 x 3 fast", session(.running, [warm, group(5, [step(.work, 3, .hard), step(.recover, 2, .easy)]), cool]), run),
        ("run 10 x 1 up", session(.running, [warm, group(10, [step(.work, 1, .hard, cue: StudioCue.uphill), step(.recover, 2, .easy)]), cool]), run),
        ("ride easy 90", session(.cycling, [step(.steady, 90, .easy)]), ride),
        ("ride long 180", session(.cycling, [step(.steady, 180, .easy)], [.keyLongSession]), ride),
        ("ride 3 x 12 even", session(.cycling, [warm, group(3, [step(.work, 12, .threshold), step(.recover, 5, .easy)]), cool]), ride),
    ]
}

let a = CommandLine.arguments
guard a.count > 2 else { print("pack, info, bench or loop; see the README"); exit(2) }
switch a[1] {
case "pack":
    let raw = try RegionBuilder.raw(try Data(contentsOf: URL(fileURLWithPath: a[2])))
    let tiles = try HeightTiles(folder: URL(fileURLWithPath: a[3]))
    let (made, seconds) = timed { RegionBuilder.build(raw, withoutDeadEnds: a.count > 5, height: tiles.smooth) }
    let data = made.region.encoded()
    try data.write(to: URL(fileURLWithPath: a[4]))
    print("\(made.report)\n\(made.region.nodeCount) junctions, \(made.region.edgeCount) ways, \(f(made.region.kilometers, 0)) km, \(f(Double(data.count) / 1e6)) MB, packed in \(f(seconds)) s")
case "info":
    let (region, reading) = try timed { try load(a[2]) }
    print("read in \(f(reading, 2)) s, \(region.nodeCount) junctions, \(region.edgeCount) ways, \(f(region.kilometers, 0)) km, \(f(Double(region.memory) / 1e6)) MB in memory")
    for sport in LoopSport.allCases {
        let (finder, making) = timed { LoopFinder(region, sport: sport) }
        print("\(sport.rawValue): ready in \(f(making, 2)) s, \(f(Double(finder.memory) / 1e6)) MB beside it")
    }
    print("peak \(f(peakMB(), 0)) MB")
case "bench":
    let region = try load(a[2]), middle = WayPoint(Double(a[3])!, Double(a[4])!), count = Int(a[5])!, what = a[6]
    let sport: LoopSport = what == "ride" ? .cycling : .running
    let finder = LoopFinder(region, sport: sport)
    let starts = spiral(middle, count)
    print("wish             found  length off  twice  beside  big roads  firm  soft  climb m/km   climb off   turns/km  best three s (worst)  junctions seen")
    var wishes: [(String, (WayPoint) -> LoopWish)] = []
    switch what {
    case "climb":
        for perKm in [4.0, 10, 20, 30] { wishes.append(("10 km \(Int(perKm * 10)) m up", { _ in LoopWish(.running, meters: 10_000, climb: perKm * 10) })) }
    case "ground":
        for g in LoopWish.Ground.allCases { wishes.append(("10 km \(g.rawValue)", { _ in LoopWish(.running, meters: 10_000, ground: g) })) }
        wishes.append(("8 km flat 1 km", { _ in LoopWish(.running, meters: 8_000, climb: 32, ground: .firm, feature: .flat(1_000)) }))
        wishes.append(("8 km hill 200 m", { _ in LoopWish(.running, meters: 8_000, feature: .hill(200)) }))
    default:
        for km in what == "ride" ? [20.0, 40, 60, 80] : [5.0, 10, 15, 20] { wishes.append(("\(Int(km)) km", { _ in LoopWish(sport, meters: km * 1_000, ground: sport == .cycling ? .firm : .any) })) }
    }
    for (name, wish) in wishes {
        var best: [Loop] = [], times: [Double] = [], seen: [Double] = [], off: [Double] = []
        for s in starts {
            let w = wish(s)
            let (loops, seconds) = timed { finder.loops(from: s, w) }
            times.append(seconds); seen.append(Double(finder.work.settled))
            if let l = loops.first { best.append(l); if let c = w.climb { off.append(abs(l.climb - c)) } }
        }
        func two(_ v: [Double], _ scale: Double = 100, _ unit: String = "%") -> String { "\(f(quantile(v, 0.5) * scale, 0))/\(f(quantile(v, 0.9) * scale, 0))\(unit)" }
        let w = wish(starts[0])
        print(name.padding(toLength: 16, withPad: " ", startingAt: 0), pad("\(best.count)/\(count)", 6), pad(two(best.map { abs($0.meters / w.meters - 1) }), 11), pad(two(best.map(\.twice)), 7), pad(two(best.map(\.beside)), 7),
              pad(two(best.map(\.bigRoad)), 9), pad(two(best.map(\.firm)), 8), pad(two(best.map(\.soft)), 8), pad(two(best.map { $0.climb / $0.meters * 1_000 }, 1, ""), 8),
              pad(off.isEmpty ? "" : two(off, 1, " m"), 10), pad("\(f(quantile(best.map { Double($0.turns) / $0.meters * 1_000 }, 0.5)))", 8), pad("\(f(quantile(times, 0.5), 2)) (\(f(times.max() ?? 0, 2)))", 14), pad(f(quantile(seen, 0.5), 0), 12),
              off.isEmpty || what == "ground" ? "" : "  met by \(zip(off, best).filter { $0 <= max(30, 0.2 * (w.climb ?? 0)) && abs($1.meters / w.meters - 1) < 0.05 }.count)",
              what == "ground" ? "  flat \(two(best.map(\.flat), 1, " m")) hill \(two(best.map(\.hill), 1, " m"))" : "")
    }
    let walk = starts.compactMap { s in finder.nearest(s)?.meters }
    print("to the first junction \(f(quantile(walk, 0.5), 0))/\(f(quantile(walk, 0.9), 0)) m; middle and ninth tenth of \(count) starts; peak \(f(peakMB(), 0)) MB")
case "plan":
    let region = try load(a[2]), starts = spiral(WayPoint(Double(a[3])!, Double(a[4])!), Int(a[5])!)
    let finders = [LoopSport.running: LoopFinder(region, sport: .running), .cycling: LoopFinder(region, sport: .cycling)]
    print("session            kind        km    climb   ground  needs        length fits  climb fits  stretch fits  firm  soft   all fit")
    for (name, session, easy) in week() {
        guard let kind = SessionRoute.kind(of: session), let w = SessionRoute.wish(for: session, easyMetersPerSecond: easy) else { continue }
        let best = starts.compactMap { finders[w.sport]!.loops(from: $0, w).first }
        func fits(_ test: (Loop) -> Bool) -> String { "\(best.filter(test).count)/\(starts.count)" }
        let length = { (l: Loop) in abs(l.meters / w.meters - 1) < 0.05 }
        // An easy day may be flatter than wished, never hillier; a climb nobody wished for is no miss.
        let climb = { (l: Loop) in w.climb.map { l.climb <= $0 + max(30, 0.25 * $0) } ?? true }
        let stretch = { (l: Loop) -> Bool in
            switch w.feature { case .none: true; case .flat(let m): l.flat >= m; case .hill(let m): l.hill >= m }
        }
        let need = switch w.feature { case .none: "nothing"; case .flat(let m): "flat \(Int(m)) m"; case .hill(let m): "hill \(Int(m)) m" }
        print(name.padding(toLength: 18, withPad: " ", startingAt: 0), kind.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0), pad(f(w.meters / 1_000), 5), pad(w.climb.map { "\(f($0, 0)) m" } ?? "any", 7),
              pad(w.ground.rawValue, 7), pad(need, 13), pad(fits(length), 10), pad(fits(climb), 11), pad(fits(stretch), 12),
              pad("\(f(quantile(best.map(\.firm), 0.5) * 100, 0))%", 6), pad("\(f(quantile(best.map(\.soft), 0.5) * 100, 0))%", 5), pad(fits { length($0) && climb($0) && stretch($0) }, 8))
    }
case "loop":
    let region = try load(a[2]), finder = LoopFinder(region, sport: LoopSport(rawValue: a[5])!)
    let loops = finder.loops(from: WayPoint(Double(a[3])!, Double(a[4])!), LoopWish(LoopSport(rawValue: a[5])!, meters: Double(a[6])! * 1_000, climb: Double(a[7])))
    let features = loops.map { l -> String in
        print("\(f(l.meters / 1_000)) km, \(f(l.climb, 0)) m up, twice \(f(l.twice * 100))%, beside \(f(l.beside * 100))%, big roads \(f(l.bigRoad * 100))%, flat \(f(l.flat, 0)) m, hill \(f(l.hill, 0)) m, score \(f(l.score, 2))")
        let line = finder.line(l).map { "[\(f(Double($0.lon) * 1e-5, 5)),\(f(Double($0.lat) * 1e-5, 5))]" }.joined(separator: ",")
        return #"{"type":"Feature","properties":{"km":\#(f(l.meters / 1_000))},"geometry":{"type":"LineString","coordinates":[\#(line)]}}"#
    }
    try Data(#"{"type":"FeatureCollection","features":[\#(features.joined(separator: ","))]}"#.utf8).write(to: URL(fileURLWithPath: a[8]))
default:
    print("pack, info, bench or loop; see the README"); exit(2)
}
