# Course cards and field references

Each of the six courses has two tee sets, 18 holes and a par of 72. We checked the yardages against the cards below on 16 December 2026. Tournament setups and daily tee or flag positions can differ.

| Course | Longer tees | Shorter tees | Featured holes | Pin Challenge |
| --- | ---: | ---: | --- | --- |
| [Augusta National](https://pgatourmedia.pgatourhq.com/static-assets/page/files/tours/2026/pgatour/masterstournament/eventMediaGuide/2026%20Media%20Guide.pdf#page=23) | Masters 7,565 | Member 6,365 | 11–13 | 6, 12, 16 |
| [St Andrews Old Course](https://assets-eu-01.kc-usercontent.com/faf6531c-2af4-0128-bed9-496b32f5822b/871d8536-7513-409e-8c38-11f7d4ecb2a4/Old%20Course%20Scorecard_2026.pdf) | Black 6,670 | Green 6,044 | 16–18 | 8, 11, 8 |
| [Pebble Beach Golf Links](https://www.pebblebeach.com/content/uploads/PebbleBeach-Scorecard.pdf) | Blue 6,801 | Gold 6,471 | 6–8 | 5, 7, 17 |
| [Torrey Pines South](https://www.sandiego.gov/sites/default/files/torreyscorecardsouth_1.pdf) | Black 7,802 | Green 6,635 | 2–4 | 3, 11, 16 |
| [TPC Sawgrass Stadium](https://tpc.com/sawgrass/wp-content/uploads/sites/51/2025/01/TPC_Sawgrass-Scorecard.pdf#page=2) | The Players 7,352 | Blue 6,670 | 16–18 | 3, 13, 17 |
| [Pinehurst No. 2](https://www.pinehurst.com/wp-content/uploads/2025/10/Scorecard_No2_yardage26-1.pdf) | Blue 6,961 | White 6,307 | 16–18 | 6, 9, 17 |

Each row of `holes` in [the course catalogue](../game/courses.json) holds the display name, par, longer yardage, shorter yardage and stroke index. Both tees share one stroke index per hole, using the men's row where the card distinguishes them. The `challenge` and `trio` lists use zero-based indexes. Hole numbers in this guide start at 1. Augusta National and St Andrews use the courses' own names. The other four courses use short in-game descriptions, and the featured stretches have game labels.

## Card choices and visual checks

The photographs, illustrated guides and YouTube footage below informed the course details. The game does not redistribute those images or videos.

### Augusta National

The [2026 Masters Media Guide](https://pgatourmedia.pgatourhq.com/static-assets/page/files/tours/2026/pgatour/masterstournament/eventMediaGuide/2026%20Media%20Guide.pdf#page=23) supplies the botanical names, pars and Masters yardages, including 450 yards on 17. The nines measure 3,775 and 3,790 yards. The internal ID remains `magnolia` for compatibility.

The Masters guide ranks holes by tournament scoring average. We used the handicap row and Member yardages from the [club card reproduced by Golf News Net](https://thegolfnewsnet.com/ryan_ballengee/2019/04/11/augusta-national-golf-club-scorecard-pictures-total-yardage-masters-member-tees-101392/). [Golf Compendium's transcription](https://www.golfcompendium.com/2019/03/augusta-national-scorecard.html) agrees on all 18 values in both rows. [An April 2026 account in The Irish Times](https://www.irishtimes.com/sport/golf/2026/04/17/i-played-augusta-the-day-after-the-masters-this-is-how-it-went/) confirms the 6,365-yard Member total. We could not verify a newly issued 2026 private card, so the individual Member lengths and stroke indexes reflect the published club card.

We aligned the [April 12 final-round pin sheet](https://pgatourmedia.pgatourhq.com/static-assets/page/files/tours/2026/pgatour/masterstournament/roundInfo/R4%20hole%20locations.pdf) to each mapped green. The sheet shows the depth and lateral inset on a grid with five-yard spacing. Its four par fives use second-shot approach angles. We matched the rotation, size and position of each outline independently, then converted the hole marker to local metres in `AUGUSTA_SUNDAY` in [the map builder](../tools/build_course_maps.py). Choosing a different fringe line or scale changed the estimates by up to about 0.8 m. These are approximate playing positions. Both tees aim for the same Sunday flags. Only the fixed short-game drills use a central practice cup on 14.

The [Masters Media Guide’s clubhouse photographs and history](https://pgatourmedia.pgatourhq.com/static-assets/page/files/tours/2026/pgatour/masterstournament/eventMediaGuide/2026%20Media%20Guide.pdf#page=50) guided the verandas, shutters and roof lantern. The white panels, green supports and scoring grid take their proportions from the [photograph of the board beside 17](https://golfcoursegurus.com/photos/georgia/augustanational/large/Augusta-National-17th-green-leaderboard.jpg). The game plots the nine mapped scoring towers visible from nearby holes. Each uses a common model. Temporary tournament structures, spectators and additional boards are omitted.

The following notes summarize visual and strategic checks against the [official course map](https://www.masters.com/pdf/2026%20Masters%20Course%20Map.pdf), the Masters guide's hole illustrations, [Golf Course Gurus' gallery of all 18 holes](https://golfcoursegurus.com/photos/georgia/augustanational/), [GOLF's elevation profiles](https://golf.com/travel/understanding-augusta-nationals-insane-elevation-changes/) and [Scottie Scheffler's hole-by-hole tour](https://www.youtube.com/watch?v=rzn9beZEG_g). Daily setups vary. For example, the [2026 Masters replay of round three](https://www.youtube.com/watch?v=Xh6LoFNUu50&t=335s) shows 505 yards on 11. The game uses the scorecard's 520 yards.

| Hole | Visual cue and line of play |
| --- | --- |
| 1 · Tea Olive | The fairway dips and bends right. Drive between the left pines and right bunker for an uphill approach. |
| 2 · Pink Dogwood | A steep descent turns left. Two large greenside bunkers leave a narrow running approach. |
| 3 · Flowering Peach | Four fairway bunkers cluster on the left. A layup leaves a fuller shot into the shallow left end of the green. |
| 4 · Flowering Crab Apple | A long downhill par three with sand left and short right. The putting surface falls toward the tee. |
| 5 · Magnolia | The fairway climbs around two left bunkers. The Masters guide gives a 313-yard carry over them. Sand also catches long approaches. |
| 6 · Juniper | From the high tee, choose a landing tier on the broad green. A single large bunker guards the front left. |
| 7 · Pampas | A narrow lane between pines leads to a small green with three bunkers in front and two behind. |
| 8 · Yellow Jasmine | Stay left of the right fairway bunker on the climb. Mounds obscure parts of the green. |
| 9 · Carolina Cherry | Drive down the right to open the angle past two left bunkers. A short approach can roll back down the steep apron. |
| 10 · Camellia | The fairway drops about 100 feet toward an irregular central bunker. The green breaks left. |
| 11 · White Dogwood | The right half offers a flatter lie. A pond borders the green on the left and a bunker sits on the right. |
| 12 · Golden Bell | Cross Rae's Creek beside Hogan Bridge. A narrow diagonal green sits between one front bunker and two behind. |
| 13 · Azalea | The fairway curves left beyond Nelson Bridge. A creek tributary crosses the approach, with four bunkers and azaleas beyond the green. |
| 14 · Chinese Fir | The course's only bunkerless hole demands precise distance control on a green that steps down from left to right. |
| 15 · Firethorn | The second shot descends toward a pond. A bunker on the right narrows the safe landing area beyond the water. |
| 16 · Redbud | The tee shot carries the pond. Three bunkers flank the green, whose slope feeds balls toward the left. |
| 17 · Nandina | Reach the crest for a view of the two greenside bunkers. The former Eisenhower Tree was removed in 2014. |
| 18 · Holly | Drive through a tight opening in the pines. The uphill dogleg turns right opposite two left fairway bunkers. Two more guard the green. |

### St Andrews Old Course

The [St Andrews Links visitor card](https://standrews.com/courses/old-course) supplies the tee lengths, including 263 yards from the Green tee on 9. The course has just two par threes. Pin Challenge returns to 8 with a different flag after playing 11.

[The Open's illustrated guide](https://www.theopen.com/latest/st-andrews-old-course-guide) shows the outbound and returning holes sharing seven double greens. On each shared green the two hole numbers add up to 18. [Golf Digest's Road Hole analysis](https://www.youtube.com/watch?v=4_4JlbV9GHc&t=145s) illustrates the contour of 17 and the position of its pot bunker.

### Pebble Beach Golf Links

The 2026 card has 314 yards from Gold on 4 and 392/368 on 15. Hole 2 plays as a par five. The name “Cliffside Fade” on 5 refers to [the shot favored by Jack Nicklaus's design](https://www.pebblebeach.com/insidepebblebeach/the-pebble-beach-resorts-dream-18-the-front-nine/). [The resort's hole photographs](https://www.pebblebeach.com/golf/pebble-beach-golf-links/) and [the Golf Digest flyover](https://www.youtube.com/watch?v=6YrmRSEqOTo&t=201s) show the climb on 6, the exposed seventh green and the forced carry over the inlet on 8.

A second cypress [returned to the 18th fairway in 2026](https://golf.com/news/pebble-beach-links-cypress-tree-18th-hole/). Its position uses the former tree's crown from [the 2010 California Coastal Project, Zone 4](https://www.fisheries.noaa.gov/inport/item/49648), before the 2014 storm. Its 9.1 m height follows [the Carmel Pine Cone's account of the transplant, pages 1A and 29A](https://carmelpinecone.com/260508PC.pdf).

### Torrey Pines South

The Black hole lengths add to 7,802 yards. The [city's overview](https://www.sandiego.gov/torrey-pines/about) gives a different total, so the game follows the individual entries on the South card. [The city map](https://www.sandiego.gov/park-and-recreation/golf/torreypines/course/south), [the downhill third](https://www.torreypines.com/torrey-pines-south-course/hole3/), [the pond at 18](https://www.torreypines.com/torrey-pines-south-course/hole18/) and [the Golf Digest flyover](https://www.youtube.com/watch?v=KxJ-RpF8yU0) show where the open fairways meet coastal bluffs and where trees narrow the approach.

### TPC Sawgrass Stadium

Page 2 of the club's two-course card covers [The Players Stadium Course](https://tpc.com/sawgrass/the-players-stadium-course/). Page 1 covers Dye's Valley. The game uses the Stadium scorecard for all distances, including 141 yards on 17. The [illustrated yardage guide](https://tpc.com/sawgrass/wp-content/uploads/sites/51/2025/07/207-b6d2408d1fcfca6d19523f5606ff2498_2025_PS_Yardage_Guide.pdf), [club gallery](https://tpc.com/sawgrass/the-players-stadium-course-photo-gallery/) and [Golf Digest flyover of the finish](https://www.youtube.com/watch?v=GgOb7N7pY80&t=567s) show the two oaks by the approach bunker on 16, the small bunker beside 17's island green and the lake bordering 18.

### Pinehurst No. 2

The [resort](https://www.pinehurst.com/golf/courses/no-2/) plays 8 and 16 as par fives for regular play. The printed card supplies all 18 distinct stroke indexes. The [restoration photographs](https://www.pinehurst.com/news/the-pinehurst-no-2-restoration-a-hole-by-hole-tour/) and [Golf Digest's aerial tour](https://www.youtube.com/watch?v=o-e6617kfbU&t=314s) show the crowned greens, sandy margins, wiregrass and tall pines.

## Map, elevation and tree data

Horizontal geometry uses map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Our game maps are approximations. Public maps and surveys have different dates. The course builder samples and smooths the ground, adjusts hazards and places tees along the line of play. Small green breaks, bunker edges and individual tree trunks can differ from today's course.

The optional [elevation fetcher](../tools/fetch_course_elevations.py) records the tile names and crop bounds for each site. It writes one-metre, north-up GeoTIFFs with heights in metres and missing values marked `-9999`.

* **St Andrews** uses tiles NO41 and NO51 of the [LiDAR for Scotland Phase 2 digital terrain model](https://www.data.gov.uk/dataset/98ea775e-ca28-4378-b6ab-bd6f70511da2/lidar-for-scotland-phase-2-dtm), EPSG:27700. Copyright Scottish Government and SEPA (2014). The [Scottish Public Sector LiDAR Dataset](https://registry.opendata.aws/scottish-lidar/) was accessed on 16 December 2026. These DTM GeoTIFFs are available under the [Open Government Licence v3.0](https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/).
* **Augusta National, Pebble Beach, Torrey Pines and Sawgrass** use [USGS 3DEP](https://www.usgs.gov/3d-elevation-program/about-3dep-products-services) one-metre bare-earth grids from [The National Map](https://www.usgs.gov/the-national-map-data-delivery/gis-data-download). Augusta and Sawgrass use EPSG:26917, Pebble Beach uses EPSG:26910 and Torrey Pines uses EPSG:26911.
* **Pinehurst** uses [NC OneMap's three-foot terrain model](https://services.gis.nc.gov/secure/rest/services/Elevation/DEM03/ImageServer/info/iteminfo), resampled to a one-metre grid in EPSG:26917. Elevations are converted from US survey feet to metres.

The [tree fetcher](../tools/fetch_course_trees.py) estimates canopy peaks above these grids. Multiple laser returns help distinguish branches from roofs. Crowns can overlap or lean away from their trunks. The resulting positions and heights are game estimates. [USGS 3DEP LiDAR Point Clouds](https://registry.opendata.aws/usgs-lidar/) and [NOAA Coastal Lidar Data](https://registry.opendata.aws/noaa-coastal-lidar/) were accessed on 16 December 2026. Augusta National, Pebble Beach and Sawgrass use 2018 projects, Torrey Pines uses the 2014 San Diego survey, and Pinehurst uses [North Carolina's 2015 Phase 3 survey](https://www.fisheries.noaa.gov/inport/item/49838) via NOAA. Augusta's canopy survey predates [Hurricane Helene and subsequent replanting](https://www.golfdigest.com/post/augusta-national-pines-2026).

To refresh the terrain and tree inputs, run the following commands from the repository root, using the same external directory as the course builder. These Python dependencies are only needed when rebuilding the maps.

```sh
python3 -m pip install numpy rasterio pyproj scipy requests laspy lazrs
python3 tools/fetch_course_elevations.py /path/to/extracts
python3 tools/fetch_course_trees.py /path/to/extracts
```

Both tools accept `--course` with an ID such as `pebble_beach`. The tree tool covers the five US courses and writes `<id>_trees.csv` with longitude, latitude and height in metres above ground.
