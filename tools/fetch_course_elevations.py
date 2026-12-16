#!/usr/bin/env python3
"""Fetch small, georeferenced terrain extracts for build_course_maps.py.

Optional authoring tool. Requires NumPy and Rasterio. See references/courses.md
for sources and attribution. Raw GeoTIFFs belong outside the Godot project.
"""

import argparse
from contextlib import ExitStack
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen

import numpy as np
import rasterio
from rasterio.merge import merge

USGS = "https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1m/Projects"
SCOTLAND = "https://srsp-open-data.s3.eu-west-2.amazonaws.com/lidar/phase-2/dtm/27700/gridded"
NC = "https://services.gis.nc.gov/secure/rest/services/Elevation/DEM03/ImageServer/exportImage"
NODATA = -9999


def usgs_tiles(project, zone, *tiles):
    return [f"{USGS}/{project}/TIFF/USGS_1M_{zone}_{t}_{project}.tif" for t in tiles]


# EPSG code, bounds (west, south, east, north in metres), source tiles.
# Each box includes a margin for scenery outside the playable corridors.
COURSES = {
    "magnolia": (
        26917,
        (403750, 3705800, 406100, 3708400),
        usgs_tiles("GA_Statewide_2018_B18_DRRA", 17, "x40y371"),
    ),
    "st_andrews": (
        27700,
        (348800, 716700, 350800, 719400),
        [f"{SCOTLAND}/NO{n}_1M_DTM_PHASE2.tif" for n in (41, 51)],
    ),
    "pebble_beach": (
        26910,
        (593650, 4046000, 596200, 4048100),
        usgs_tiles("CA_AZ_FEMA_R9_Lidar_2017_D18", 10, "x59y405"),
    ),
    "torrey_south": (
        26911,
        (476100, 3638800, 477600, 3641000),
        usgs_tiles("CA_SanDiegoCo_D24", 11, "x47y364", "x47y365"),
    ),
    "sawgrass": (
        26917,
        (461200, 3339600, 463200, 3341800),
        usgs_tiles("FL_Peninsular_FDEM_2018_D19_DRRA", 17, "x46y334", "x46y335"),
    ),
    "pinehurst_2": (26917, (639100, 3894200, 641200, 3896500), []),
}


def north_carolina(epsg, bounds):
    # NC OneMap can return a window of the state's 3-foot DEM. Requesting
    # UTM changes horizontal coordinates only, elevations are US survey feet.
    west, south, east, north = bounds
    query = urlencode(
        {
            "bbox": ",".join(map(str, bounds)),
            "bboxSR": epsg,
            "imageSR": epsg,
            "size": f"{east - west},{north - south}",
            "adjustAspectRatio": "false",
            "format": "tiff",
            "pixelType": "F32",
            "interpolation": "RSP_BilinearInterpolation",
            "f": "image",
        }
    )
    with (
        urlopen(f"{NC}?{query}", timeout=120) as response,
        rasterio.io.MemoryFile(response.read()) as mem,
        mem.open() as src,
    ):
        if src.crs.to_epsg() != epsg or not np.allclose(src.bounds, bounds, rtol=0):
            raise ValueError("Unexpected NC OneMap projection or extent")
        values = src.read(1, masked=True)
        metres = values.data * 1200 / 3937
        metres[np.ma.getmaskarray(values)] = NODATA
        return metres, src.transform


def fetch(course, output):
    epsg, bounds, urls = COURSES[course]
    if urls:
        # Read only required blocks of the remote GeoTIFFs using HTTP ranges.
        with ExitStack() as stack:
            tiles = [stack.enter_context(rasterio.open(url)) for url in urls]
            if any(src.crs.to_epsg() != epsg for src in tiles):
                raise ValueError(f"Unexpected source projection for {course}")
            grid, transform = merge(tiles, bounds=bounds, res=1, nodata=NODATA)
            values = grid[0]
    else:
        values, transform = north_carolina(epsg, bounds)
    # Missing values offshore are expected. Low water in Florida can be
    # slightly negative, so test against the explicit sentinel.
    good = values[values != NODATA]
    if good.size < 0.9 * values.size or not np.isfinite(good).all():
        raise ValueError(f"Insufficient elevation data for {course}")
    path = output / f"{course}.tif"
    height, width = values.shape
    with rasterio.open(
        path,
        "w",
        driver="GTiff",
        width=width,
        height=height,
        count=1,
        dtype="float32",
        crs=f"EPSG:{epsg}",
        transform=transform,
        nodata=NODATA,
        compress="deflate",
        predictor=3,
        tiled=True,
    ) as dst:
        dst.write(values, 1)
    print(f"{path}  EPSG:{epsg}  {width} × {height}  {good.min():.1f} to {good.max():.1f} m", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="Directory containing the .osm files")
    parser.add_argument(
        "--course",
        choices=COURSES,
        action="append",
        help="Fetch only this course (repeatable). Defaults to all six.",
    )
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    with rasterio.Env(
        GDAL_DISABLE_READDIR_ON_OPEN="EMPTY_DIR",
        GDAL_HTTP_TIMEOUT=60,
        GDAL_HTTP_MAX_RETRY=3,
        GDAL_HTTP_RETRY_DELAY=1,
    ):
        for course in args.course or COURSES:
            fetch(course, args.output)


if __name__ == "__main__":
    main()
