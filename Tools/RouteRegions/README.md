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

### The first regions to publish

`example/first.json` is a plan of twelve boxes around the largest cities of Germany, each about 60 by 60 km, the size that was measured. A box holds the
city and the day trips around it, stays a small download, and one that turns out wrong is replaced alone. Neighbouring boxes may overlap.

| Measured | Box | File | Zipped |
|---|---|---|---|
| Heidelberg | 58 by 61 km | 4.5 MB | 3.3 MB |
| Bremen | 67 by 61 km | 2.5 MB | 1.8 MB |

So the twelve come to roughly 30 to 70 MB together (an estimate from those two; the finished `regions.json` has the exact bytes). All of Germany would be
about 220 to 450 MB.

### Publishing, once the owner has said yes

1. `python3 -I scripts/make_regions.py example/first.json ~/regions-work ~/regions`, and read the output for `NO WAY AT ALL`.
2. Check one region with `routeregions-cli plan` and `scripts/check_loops.py` (see "Measuring").
3. Upload **the whole output folder** to one public folder with HTTPS: `regions.json` and every `<id>.ways` it names, side by side. Beside them a `LICENSE.txt` with:

   > Map data © OpenStreetMap contributors, Overture Maps Foundation. These region files are made from it and are available under the Open Database License (ODbL) 1.0,
   > https://opendatacommons.org/licenses/odbl/1-0/. Heights: the sources named in `attribution` in `regions.json`.

4. Set `RouteRegionHost.list` (StrandCore) to the address of that `regions.json`. Nothing else changes: both phones then show the regions, ask before each download and check
   size and SHA-256. The route planner uses the same files, so its line follows paths without asking anybody.

A new release of the map data means new files and a new `regions.json` in the same folder; the app says when map data is older than a year.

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
