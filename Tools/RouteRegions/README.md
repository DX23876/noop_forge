# RouteRegions

Makes the region files in which the app finds loops, and measures the search on them. Runs on a computer, never on a phone. What the app does with
them, the numbers and what is still open are in [`core-training-care.md`](../../docs/fork/handoff/core-training-care.md), "Loops from a region". It began as the trial in
[`core-year-routes.md`](../../docs/fork/handoff/core-year-routes.md).

| Part | What it does |
|---|---|
| `scripts/make_regions.py` | Makes region files and their list from a plan, in one go |
| `scripts/region_from_overture.py` | Its steps: newest release, ways of a box, height tiles, raw file |
| `scripts/region_list.py` | Writes `regions.json`, the list the app reads |
| `Sources/RegionBuild` | Turns raw ways and height tiles into a region |
| `Sources/routeregions-cli` | Command line for packing and measuring |
| `scripts/check_loops.py` | Checks loops against the source data without our own code |
| `example/` | A plan with real regions, and an invented town as the tool writes it: `invented-town.ways` and `regions.json` |

The search and the file format are in `Packages/StrandTraining`, folder `Loops`.

**Nothing here publishes anything.** Where the files will lie is the owner's decision.

## Making regions

Needs Swift, and Python with `pip install pyarrow numpy requests`. Keep the work folder and the finished files outside the repository.

```bash
python3 -I scripts/make_regions.py example/plan.json ~/regions-work ~/regions
```

The plan names each region: an id (small letters, digits, hyphens), its country, its name in English and other languages, and its box as west, south, east, north. An id at the
end of the command makes only that one anew. What was loaded stays in the work folder, so a run that broke off goes on where it was. A new release of the map data is loaded anew.

Watch for **`NO WAY AT ALL`** in the output: it names every tenth of the box without a single way. At the coast that is the sea. Anywhere else data is missing: delete the `.parquet` file and run again.

Flensburg takes 15 seconds, with 19 MB of loaded ways and six height tiles. A box as large as Baden-Württemberg loads 650 MB and needs about 2.5 GB of memory.

The list names the sources of the heights **for Europe**. A region elsewhere needs the sentences of its own sources first (`ATTRIBUTION` in `region_list.py`, `RouteCredits.sources` in the app).

### Without map data

```bash
python3 -I scripts/make_regions.py --invented /tmp/town example
```

makes the invented town again. `git diff` must show nothing. If the file format was changed on purpose, commit the new files with it.

### The list

`regions.json` has `format` and, for each region, `id`, `names`, `country`, `box`, `date` (of the map data), `file`, `bytes`, `sha256`, `version` (of the file format) and `attribution`. What the
app checks before it uses a file is in the handoff, "Before a file is used".

## Tests

`swift test` here needs neither map data nor network. No workflow runs it. `Tools/test_route_region_list.py` runs with the other Python tests: the invented town from segments to raw file, who may
use a way, the list, and its attribution against the app's. `LoopRoutesTests` in StrandCore reads `example/` from the list to a loop.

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
