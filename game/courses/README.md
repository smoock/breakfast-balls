# Course map data

The six course geometry files and matching `*_context.png` maps contain data © OpenStreetMap contributors.
The adapted geometry database is available under the
[Open Data Commons Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
See [OpenStreetMap copyright and contributors](https://www.openstreetmap.org/copyright).

| Geometry file | Course |
| --- | --- |
| `magnolia.json` | Augusta National |
| `st_andrews.json` | St Andrews Old Course |
| `pebble_beach.json` | Pebble Beach Golf Links |
| `torrey_south.json` | Torrey Pines (South) |
| `sawgrass.json` | TPC Sawgrass (Stadium) |
| `pinehurst_2.json` | Pinehurst No. 2 |

The game adapts the geometry for play. Shapes and positions are approximate.
The browser edition offers these files and this notice in `course-data.zip` through the Controls menu and map previews.
The ODbL notice covers these JSON files and their surrounding land maps. The game code,
artwork and separate scorecards and elevation data have their own sources.

## Terrain data

The game uses separate elevation grids for the following courses.

- St Andrews uses [LiDAR for Scotland Phase 2 DTM](https://www.data.gov.uk/dataset/98ea775e-ca28-4378-b6ab-bd6f70511da2/lidar-for-scotland-phase-2-dtm).
  Copyright Scottish Government and SEPA (2014).
  [Open Government Licence v3.0](https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/)
- Augusta National, Pebble Beach, Torrey Pines and TPC Sawgrass use the [USGS 3D Elevation Program (3DEP)](https://www.usgs.gov/3d-elevation-program).
  USGS makes [3DEP products available in the public domain](https://data.usgs.gov/datacatalog/data/USGS%3Ab7e353d2-325f-4fc6-8d95-01254705638a).
- Pinehurst uses the [NC OneMap elevation service](https://services.gis.nc.gov/secure/rest/services/Elevation/DEM03/ImageServer) from North Carolina Emergency Management.

Estimated tree locations use [USGS 3DEP LiDAR point clouds](https://registry.opendata.aws/usgs-lidar/),
[NOAA's 2010 California Coastal Project](https://www.fisheries.noaa.gov/inport/item/49648) and
the [2015 North Carolina Floodplain Mapping Program, Phase 3](https://www.fisheries.noaa.gov/inport/item/49838)
from NOAA Coastal Lidar Data.

## Augusta National

The `magnolia` files combine an OpenStreetMap extract downloaded December 16, 2026,
with terrain and tree estimates from the [Georgia LiDAR survey](https://rockyweb.usgs.gov/vdelivery/Datasets/Staged/Elevation/metadata/GA_Statewide_2018_B18_DRRA/GA_Statewide_B8_2018/reports/18066_Project%20Report_Blk05.pdf#page=7).
Flights across this survey area ran from November 28, 2018 through January 28, 2019.
USGS published the [one-metre terrain tile](https://www.sciencebase.gov/catalog/item/629ae9b1d34ec53d276f4ec2) on May 31, 2022.
The game fits Masters and Member tee positions to the scorecards and estimates tree locations from canopy peaks.
Later changes to tees, watercourses, slopes and woodland may be missing.
