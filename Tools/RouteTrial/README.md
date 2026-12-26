# RouteTrial

A trial: can a phone find a loop that fits today's training, from open map data and without network? The numbers, the
recommendation and what is still open are in [`core-year-routes.md`](../../docs/fork/handoff/core-year-routes.md).
Nothing in `Packages/` or in either app depends on this folder. It has no dependency from outside the repository.

| Part | What it does |
|---|---|
| `Sources/RouteTrial/Region.swift` | The ways of a region as a graph, and its file |
| `Sources/RouteTrial/RegionBuilder.swift` | Makes the file from raw ways and height tiles. Runs on a computer, never on a phone |
| `Sources/RouteTrial/LoopFinder.swift` | Finds and judges loops |
| `Sources/RoutePlan/SessionRoute.swift` | Turns a session of the plan into a wish: length, climb, ground, one stretch |
| `Sources/routetrial-cli` | Command line for packing and measuring |
| `scripts/region_from_overture.py` | Fetches the ways of a box and writes them raw |
| `scripts/check_loops.py` | Checks loops against the source data without the trial's own code |

`swift test` needs neither map data nor network: it runs on an invented town. No workflow runs these tests.

## Measuring again

The scripts need Python with `numpy`, `pyarrow` and `requests`. Height tiles of one degree (`N49E008.hgt`, 3601 rows) lie
under `skadi` in the public bucket `elevation-tiles-prod`. Keep all of it outside the repository.

```bash
python3 -I scripts/region_from_overture.py fetch 8.30 49.10 9.10 49.65 heidelberg.parquet
python3 -I scripts/region_from_overture.py raw heidelberg.parquet heidelberg.raw
swift build -c release
.build/release/routetrial-cli pack heidelberg.raw tiles heidelberg.ways
.build/release/routetrial-cli bench heidelberg.ways 49.409 8.70 24 run      # or ride, climb, ground
.build/release/routetrial-cli plan heidelberg.ways 49.409 8.70 24
.build/release/routetrial-cli loop heidelberg.ways 49.409 8.70 running 10 - loops.geojson
python3 -I scripts/check_loops.py heidelberg.parquet tiles loops.geojson
```

The second region is the box 8.35 52.80 9.35 53.35 with its middle at 53.076 8.81.

Map data: © OpenStreetMap contributors, Overture Maps Foundation, Open Database License (ODbL). A region file is made from
it and falls under the same licence. No map data is committed here.
