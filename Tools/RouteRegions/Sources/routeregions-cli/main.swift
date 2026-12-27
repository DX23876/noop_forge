import Foundation
import RegionBuild
import StrandTraining
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

// Makes and measures region files. Every path is an argument; nothing is read or written anywhere else and nothing goes online.
//
//   routeregions-cli pack  <region.raw> <folder of .hgt> <id> <date of the map data> <out.ways>
//   routeregions-cli info  <region.ways>
//   routeregions-cli bench <region.ways> <lat> <lon> <starts> <run|ride|wish>
//   routeregions-cli plan  <region.ways> <lat> <lon> <starts>
//   routeregions-cli loop  <region.ways> <lat> <lon> <running|cycling> <km> <any|flat|hilly> <out.geojson>
//
// The list of regions the app reads is made from the files by `scripts/region_list.py`.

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
func open(_ path: String) throws -> WayRegionFile { try WayRegionFile(try Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe)) }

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

/// What the app does for one wish: read the blocks around the start, prepare the search, search.
func answer(_ file: WayRegionFile, _ start: WayPoint, _ wish: LoopWish) throws -> (loops: [LoopRoute], finder: LoopFinder, region: WayRegion, reading: Double, searching: Double) {
    let ((region, finder), reading) = try timed { () -> (WayRegion, LoopFinder) in
        let region = try file.region(around: start, reach: wish.reach)
        return (region, LoopFinder(region, sport: wish.sport))
    }
    let (loops, searching) = timed { finder.loops(from: start, wish) }
    return (loops, finder, region, reading, searching)
}

let a = CommandLine.arguments
guard a.count > 2 else { print("pack, info, bench, plan or loop; see the README"); exit(2) }
switch a[1] {
case "pack":
    let raw = try RegionBuilder.raw(try Data(contentsOf: URL(fileURLWithPath: a[2])))
    let tiles = try HeightTiles(folder: URL(fileURLWithPath: a[3]))
    let (made, seconds) = timed { RegionBuilder.build(raw, height: tiles.smooth) }
    let data = WayRegionFile.encode(made.region, id: a[4], date: a[5])
    try WayRegionFile(data).check()
    try data.write(to: URL(fileURLWithPath: a[6]))
    print("\(made.report)\n\(made.region.nodeCount) junctions, \(made.region.edgeCount) ways, \(f(made.region.kilometers, 0)) km, \(f(Double(data.count) / 1e6)) MB, packed in \(f(seconds)) s, peak \(f(peakMB(), 0)) MB")
case "info":
    let (file, opening) = try timed { try open(a[2]) }
    let (_, checking) = try timed { try file.check() }
    print("\(file.id), \(file.date), \(file.box), \(file.blockCount) blocks, opened in \(f(opening * 1_000)) ms, checked in \(f(checking, 2)) s, peak \(f(peakMB(), 0)) MB")
case "bench":
    let file = try open(a[2]), starts = spiral(WayPoint(Double(a[3])!, Double(a[4])!), Int(a[5])!), what = a[6]
    let sport: LoopWish.Sport = what == "ride" ? .cycling : .running
    let wishes: [(String, LoopWish)] = switch what {
    case "wish": LoopWish.Hills.allCases.map { ("10 km \($0.rawValue)", LoopWish(.running, meters: 10_000, hills: $0)) } + LoopWish.Hills.allCases.map { ("40 km \($0.rawValue)", LoopWish(.cycling, meters: 40_000, ground: .firm, hills: $0)) }
        + LoopWish.Ground.allCases.map { ("10 km \($0.rawValue) ground", LoopWish(.running, meters: 10_000, ground: $0)) }
    default: (what == "ride" ? [10.0, 20, 40, 60, 80, 100] : [3.0, 5, 10, 15, 20, 25]).map { ("\(Int($0)) km", LoopWish(sport, meters: $0 * 1_000, ground: sport == .cycling ? .firm : .any)) }
    }
    print("wish                 found  length off  twice  beside  big roads  firm  soft  climb m/km  turns/km  read s (worst)  search s (worst)  MB held")
    for (name, w) in wishes {
        var best: [LoopRoute] = [], reading: [Double] = [], searching: [Double] = [], held: [Double] = []
        for s in starts {
            let r = try answer(file, s, w)
            reading.append(r.reading); searching.append(r.searching); held.append(Double(r.region.memory + r.finder.memory) / 1e6)
            if let l = r.loops.first { best.append(l) }
        }
        func two(_ v: [Double], _ scale: Double = 100, _ unit: String = "%") -> String { "\(f(quantile(v, 0.5) * scale, 0))/\(f(quantile(v, 0.9) * scale, 0))\(unit)" }
        func time(_ v: [Double]) -> String { "\(f(quantile(v, 0.5), 2)) (\(f(v.max() ?? 0, 2)))" }
        print(name.padding(toLength: 19, withPad: " ", startingAt: 0), pad("\(best.count)/\(starts.count)", 6), pad(two(best.map { abs($0.meters / w.meters - 1) }), 11), pad(two(best.map(\.twice)), 7), pad(two(best.map(\.beside)), 7),
              pad(two(best.map(\.bigRoad)), 9), pad(two(best.map(\.firm)), 8), pad(two(best.map(\.soft)), 8), pad(two(best.map(\.climbPerKm), 1, ""), 8), pad(f(quantile(best.map { Double($0.turns) / $0.meters * 1_000 }, 0.5)), 8),
              pad(time(reading), 14), pad(time(searching), 15), pad(two(held, 1, ""), 8))
    }
    print("middle and ninth tenth of \(starts.count) starts; peak of the process \(f(peakMB(), 0)) MB")
case "plan":
    let file = try open(a[2]), starts = spiral(WayPoint(Double(a[3])!, Double(a[4])!), Int(a[5])!)
    print("session            kind         km  ground  hills  found  climb m/km  firm  soft")
    for (name, session, easy) in week() {
        guard let way = SessionWay(session, easyMetersPerSecond: easy), let w = LoopWish(way) else { continue }
        let best = try starts.compactMap { try answer(file, $0, w).loops.first }
        func two(_ v: [Double], _ scale: Double) -> String { "\(f(quantile(v, 0.5) * scale, 0))/\(f(quantile(v, 0.9) * scale, 0))" }
        print(name.padding(toLength: 18, withPad: " ", startingAt: 0), way.kind.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0), pad(f(w.meters / 1_000), 5), pad(w.ground.rawValue, 7), pad(w.hills.rawValue, 6),
              pad("\(best.count)/\(starts.count)", 6), pad(two(best.map(\.climbPerKm), 1), 8), pad(two(best.map(\.firm), 100), 8), pad(two(best.map(\.soft), 100), 8))
    }
case "loop":
    let file = try open(a[2]), wish = LoopWish(LoopWish.Sport(rawValue: a[5])!, meters: Double(a[6])! * 1_000, hills: LoopWish.Hills(rawValue: a[7])!)
    let r = try answer(file, WayPoint(Double(a[3])!, Double(a[4])!), wish)
    let features = r.loops.map { l -> String in
        print("\(f(l.meters / 1_000)) km, \(f(l.climb, 0)) m up, twice \(f(l.twice * 100))%, beside \(f(l.beside * 100))%, big roads \(f(l.bigRoad * 100))%, score \(f(l.score, 2))")
        let line = r.finder.line(l).map { "[\(f($0.fix.lon, 5)),\(f($0.fix.lat, 5))]" }.joined(separator: ",")
        return #"{"type":"Feature","properties":{"km":\#(f(l.meters / 1_000))},"geometry":{"type":"LineString","coordinates":[\#(line)]}}"#
    }
    try Data(#"{"type":"FeatureCollection","features":[\#(features.joined(separator: ","))]}"#.utf8).write(to: URL(fileURLWithPath: a[8]))
default:
    print("pack, info, bench, plan or loop; see the README"); exit(2)
}
