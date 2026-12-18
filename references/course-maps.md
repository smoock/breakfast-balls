# Course map authoring and checks

Breakfast Balls loads an individual hole from the selected course. Its scorecard, aiming view, height, lie, terrain and yardage book use the same hole and tee selection. All runtime data ships with the project. The game makes no calls to map or elevation services.

For tee choices, hole-by-hole photographs, video tours and scorecard sources, see [Course cards and field references](courses.md). All six courses use the same mapping process. The [course catalogue](../game/courses.json) supplies the same IDs and scorecards to Godot, the online lobby and the server. Keep Augusta National first with the ID `magnolia` so existing saves, rooms and records still resolve to that course.

## From public maps to playable holes

1. The [builder](../tools/build_course_maps.py) selects 18 numbered hole ways for each course from [OpenStreetMap](https://www.openstreetmap.org/copyright). It projects them into local metres, preserving the positions of hazards, coastlines, fairways and greens. Public map edits can change the way IDs and shapes.
2. Each hole faces down the negative Z axis. A nine-point line follows its fairway. The builder adjusts the length along that line to match the longer card, then advances the forward tee to match the shorter card. Some Augusta tees also shift sideways. Greens and hazards keep their mapped dimensions. The game levels the tee deck and keeps the cup away from the green edge. Direct distances to a flag and the scorecard distance can differ.
3. The elevation builder samples bare ground on a 2.5 m grid and stores the height difference between adjacent samples along each row in centimetres. It flattens ponds, reinforces shallow bunkers and softens steep edges on greens. A 10 m grid continues beyond the playable hole for scenery. Both grids are compressed in the course's `.bin` file.
4. The [Godot map loader](../game/course_map.gd) builds one quarter-metre texture for the current hole. Near each cut, the [rasterizer](../game/course_mask.gd) stores distance to the edge so the shader, ball and yardage book can locate the boundary between texel centers. Even-odd filling keeps islands dry. The lower-resolution `*_context.png` supplies the neighboring ground for the rest of the page and the distant 3D terrain. The numbered `.png` shows the full course in the selector and the online lobby.
5. Canopy peaks are estimates of tree positions. Nearby trees share their rendered positions with collision checks and the book. More distant trees use inexpensive silhouettes. St Andrews stays open and carries a second, opposite-colored flag on each double green. Only the current pin scores.

The game approximates the courses. Survey dates, tee decks, temporary structures, foliage, sand faces, day-to-day hole locations, green speeds and fine breaks can differ from present conditions. Bounds are per hole. Do not use these drawings for navigation.

## Augusta National

| Source | How the game uses it |
| --- | --- |
| [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), extract downloaded December 16, 2026 | All 18 hole paths, tee outlines, fairways, greens, sand, water, stone bridge footprints, clubhouse site and leader board positions. The extract date records when we downloaded the data. Individual features can be older. |
| [USGS 3DEP one-metre terrain tile](https://www.sciencebase.gov/catalog/item/629ae9b1d34ec53d276f4ec2), published May 31, 2022 | The [elevation tool](../tools/fetch_course_elevations.py) crops tile `x40y371` from `GA_Statewide_2018_B18_DRRA` in NAD83 / UTM zone 17N (EPSG:26917). The game uses this bare-earth surface for elevation changes and slopes. |
| [USGS Georgia survey report, page 7](https://rockyweb.usgs.gov/vdelivery/Datasets/Staged/Elevation/metadata/GA_Statewide_2018_B18_DRRA/GA_Statewide_B8_2018/reports/18066_Project%20Report_Blk05.pdf#page=7), regional flights November 28, 2018 through January 28, 2019 | The [tree tool](../tools/fetch_course_trees.py) subtracts ground elevations from the `GA_Statewide_B8_2018` LiDAR returns. It looks for local peaks with several returns nearby to estimate tree crowns. |

**Cup placement.** See the [Sunday hole locations and their alignment](courses.md#augusta-national). The course builder checks that each flag remains inside the green. The practice cup has a separate placement on 14 to preserve the 8, 22 and 55 yard shots.

**Tee alignment.** The [Masters and Member cards](courses.md#augusta-national) measure 7,565 and 6,365 yards. On holes 2 and 13, the line follows the dogleg through the landing areas shown on the Masters plans. This keeps the route out of the pines and clear of the tributary inside the bend on 13.

On holes 4, 7, 8, 10, 14, 15 and 17, advancing along the Masters line alone misses the nearer mapped tee deck. The builder uses that deck's centre for lateral alignment, blends the Member line back into the fairway and recalculates how far forward to place the tee to match the card. The hole's `member_x` values describe the adjusted line and `advance` stores the forward offset in metres. The exact tee markers can move from day to day.

**Water and trees.** Long channels such as the tributary on 13 follow the local valley slope. On 15 the pond extends beneath Sarazen Bridge. The map also locates Hogan and Nelson bridges at Rae's Creek. Tree placement favours taller crowns, leaves clearance around tees and greens and thins dense stands. A crown can cover several trunks, and later removals, plantings or earthworks may be absent. The survey gives the broad contours of a hole. Smoothing and the grid spacing limit the detail of individual putts.

## Rebuilding the maps

Use an external scratch directory. A normal Godot import or web export uses the checked-in data and does not need these Python packages. The sample commands use a Python 3.11+ virtual environment.

```sh
extracts="$(mktemp -d)"
python3 -m venv "$extracts/env"
. "$extracts/env/bin/activate"
python3 -m pip install numpy scipy rasterio pyproj shapely pillow requests laspy lazrs

fetch_course_geometry() {
  curl --fail --location --retry 2 --max-time 120 \
    "https://api.openstreetmap.org/api/0.6/map?bbox=$2" --output "$extracts/$1.osm"
}
fetch_course_geometry magnolia '-82.034,33.491,-82.006,33.512'
fetch_course_geometry st_andrews '-2.841,56.339,-2.797,56.368'
fetch_course_geometry pebble_beach '-121.953,36.557,-121.923,36.574'
fetch_course_geometry torrey_south '-117.260,32.888,-117.238,32.906'
fetch_course_geometry sawgrass '-81.408,30.181,-81.380,30.207'
fetch_course_geometry pinehurst_2 '-79.490,35.177,-79.453,35.204'
python3 tools/fetch_course_elevations.py "$extracts"
python3 tools/fetch_course_trees.py "$extracts"
python3 tools/build_course_maps.py "$extracts"
```

Keep a copy of the original extracts if an identical future bake matters. Public data is mutable. The elevation and tree tools specify the source projects and coordinates. To rebuild just Augusta, fetch only `magnolia.osm` and append `--course magnolia` to each of the three Python commands. Use the corresponding ID for another course and skip the tree step for St Andrews. When refreshing, inspect changes to tee alignments, strategic trees, ponds, greens and bunker counts.

See [geometry and elevation notices](../game/courses/README.md). The browser export bundles all six adapted OSM geometry files and their surrounding land maps under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/) in `course-data.zip`. The separate USGS [3DEP products are public domain](https://data.usgs.gov/datacatalog/data/USGS%3Ab7e353d2-325f-4fc6-8d95-01254705638a).

## Landmark sources

The [landmark builder](../tools/build_course_landmarks.py) writes [the editable Blender file](../game/assets/source_blender/course_landmarks.blend) and individual GLBs into `game/assets/models`. Use `blender -b --python-exit-code 1 -P tools/build_course_landmarks.py` to rebuild them. This replaces the generated Blender source and GLBs, so preserve manual edits first.

[Course scenery](../game/course_scenery.gd) places the buildings relative to the appropriate green and constructs the stone wall, timber bulkheads and shore rocks. Mapped building footprints guide the placement. Models are simplified original drawings of the structures. References include the [Old Course Hotel and railway sheds](https://www.geograph.org.uk/photo/1447467), [Old Course flag colors](https://www.scottishgolfhistory.org/origin-of-golf-terms/coloured-colored-flags/), [Lodge at Pebble Beach](https://www.pebblebeach.com/accommodations/the-lodge-at-pebble-beach/photos/), [Torrey Pines South 18](https://www.torreypines.com/torrey-pines-south-course/hole18/), [TPC Sawgrass clubhouse](https://tpc.com/sawgrass/clubhouse/) and [Pinehurst restoration tour](https://www.pinehurst.com/news/the-pinehurst-no-2-restoration-a-hole-by-hole-tour/).

## Mowing lines and sand

Short tangent arcs round off the corners left by map simplification. At a vertex the maximum trim is 12 cm on greens, 14 cm on bunkers, 35 cm on fairways and 45 cm along the outside of the first cut. Roads and shorelines keep their original outlines. The 90 cm collar follows the putting surface, including on double greens. It is a mowing detail on the surrounding lie. Pinehurst retains native sand directly beside the fairway.

The red channel distinguishes second cut, first cut and fairway. Green and blue independently locate the putting surface and sand. Alpha distinguishes road, dry land and water. Keep the distance ranges in `CourseMask.EDGE_RADIUS` in sync with the physical width of the collar and lip. The shader receives these ranges from the course. The ball samples the same four texels as a close view of the ground.

## Checking the result

Run these from the repository root with Godot 4.7.2. The first three suites also run in `tools/verify_cloud.py`.

```sh
godot --headless --path . --script res://tests/course_picker_tests.gd
godot --headless --path . --script res://tests/course_maps_tests.gd
godot --headless --path . --script res://tests/augusta_course_tests.gd
godot --headless --path . --resolution 390x844 --script res://tests/course_picker_tests.gd -- --mobile-layout
godot --path . --disable-vsync --resolution 1280x800 \
  --script res://tests/course_maps_visual_qa.gd -- --measure --output=/tmp/breakfast-course-review
```

The map suite plays all 108 holes from both tees, checks the published lengths, alternates, record isolation and landmark lies, and finishes all six Pin Challenges. The Augusta suite also checks individual slopes, carries and hazards. The visual pass takes tee and approach captures and measures stationary tee views after warmup. Compare frame rates on the same renderer at the same resolution. Headless results measure gameplay logic only.

Run the following checks for edge changes. The first samples lies a centimeter to either side of diagonal cuts. The second captures close views on all six courses, including putting addresses on Pebble Beach 5 and 17. Append `--course=pebble_beach` to limit the visual pass to that course.

```sh
godot --headless --path . --script res://tests/course_surface_tests.gd
godot --path . --disable-vsync --fixed-fps 60 --resolution 1280x800 --audio-driver Dummy \
  --script res://tests/course_maps_visual_qa.gd -- --edges --measure --output=/tmp/breakfast-edges
```

For a hole-by-hole review, replace `--measure` with `--all-holes` in the visual pass and keep the 1280 × 800 resolution. Add `--course=magnolia` to limit the review to Augusta. Godot saves a tee view, enlarged yardage book and overhead view of every green as WebP files. The course ID and hole number in the filenames match the catalogue.

After exporting and starting the [local online server](../CLOUD.md), run `npm run test:courses` in addition to the normal desktop, phone and online journeys. It browses the selector and plays a shot from a featured stretch on desktop and emulated mobile. Use `npm run test:courses -- --all` to play the first shot and check the book on all six courses on both devices.
