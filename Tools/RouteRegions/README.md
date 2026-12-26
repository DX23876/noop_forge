# RouteRegions

Makes the region files in which the app finds loops, and measures the search on them. Runs on a computer, never on a phone. What the app does with
them, the numbers and what is still open are in [`core-training-care.md`](../../docs/fork/handoff/core-training-care.md), "Loops from a region". It began as the trial in
[`core-year-routes.md`](../../docs/fork/handoff/core-year-routes.md).

| Part | What it does |
|---|---|
| `Sources/RegionBuild` | Turns raw ways and height tiles into a region |
| `Sources/routeregions-cli` | Command line for packing and measuring |
| `scripts/region_from_overture.py` | Fetches the ways of a box and writes them raw |
| `scripts/region_list.py` | Writes the list of regions the app reads |
| `scripts/check_loops.py` | Checks loops against the source data without our own code |

The search and the file format are in `Packages/StrandTraining`, folder `Loops`. `swift test` here needs neither map data nor network: it runs on an invented town. No
workflow runs these tests. `Tools/test_route_region_list.py` runs with the other Python tests.

**Nothing here publishes anything.** Where the files will lie is the owner's decision.

## Making a region

The scripts need Python with `numpy`, `pyarrow` and `requests`. Height tiles of one degree (`N49E008.hgt`, 3601 rows) lie under `skadi` in the public bucket
`elevation-tiles-prod`. Keep all of it outside the repository. An Overture release stays online for about 60 days; its name stands at the top of the script.

```bash
python3 -I scripts/region_from_overture.py fetch 8.30 49.10 9.10 49.65 heidelberg.parquet
python3 -I scripts/region_from_overture.py raw heidelberg.parquet heidelberg.raw
swift build -c release
.build/release/routeregions-cli pack heidelberg.raw tiles heidelberg 2026-12-16 regions/heidelberg.ways
python3 scripts/region_list.py names.json regions regions/regions.json
```

`fetch` names every tenth of the box without a single way. At the coast that is the sea. Anywhere else data is missing: fetch again.

## Measuring

```bash
.build/release/routeregions-cli bench regions/heidelberg.ways 49.409 8.70 24 run      # or ride, wish
.build/release/routeregions-cli plan regions/heidelberg.ways 49.409 8.70 24
.build/release/routeregions-cli loop regions/heidelberg.ways 49.409 8.70 running 10 any loops.geojson
python3 -I scripts/check_loops.py heidelberg.parquet tiles loops.geojson
```

The other boxes: 8.35 52.80 9.35 53.35 with its middle at 53.076 8.81 (Bremen), 8.90 54.55 10.05 55.10 with 54.785 9.435 (Flensburg), and 7.50 47.50 10.50 49.80 (large).

Map data: © OpenStreetMap contributors, Overture Maps Foundation, Open Database License (ODbL). A region file is made from it and falls under the same licence. No map data is
committed here.
