#!/usr/bin/env python3
"""Locate likely tree crowns from public LiDAR relative to the course DEMs.

Run fetch_course_elevations.py first. Requires laspy, lazrs, numpy, pyproj,
rasterio, requests and scipy. See references/courses.md for source details.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
from pathlib import Path

import laspy
import numpy as np
import rasterio
import requests
from pyproj import Transformer
from requests.adapters import HTTPAdapter
from scipy.ndimage import gaussian_filter, maximum_filter, uniform_filter
from urllib3.util.retry import Retry

USGS = "https://s3-us-west-2.amazonaws.com/usgs-lidar-public"
SOURCES = {
    "magnolia": f"{USGS}/GA_Statewide_B8_2018",
    "pebble_beach": f"{USGS}/CA_FEMA_Z4_B1_2018",
    "torrey_south": f"{USGS}/CA_SanDiegoQL2_2014",
    "sawgrass": f"{USGS}/FL_Peninsular_FDEM_StJohns_2018",
    "pinehurst_2": "https://noaa-nos-coastal-lidar-pds.s3.amazonaws.com/entwine/geoid18/6209",
}


def tile_keys(get, bounds, window, root="0-0-0-0"):
    """Select intersecting octree cells from the Entwine Point Tile index."""
    for key, count in get(f"ept-hierarchy/{root}.json").json().items():
        depth, x, y, _ = map(int, key.split("-"))
        width = (bounds[3] - bounds[0]) / 2**depth
        left = bounds[0] + x * width
        bottom = bounds[1] + y * width
        # Skip the sparsest levels and stop near one sample per metre.
        if width < 128 or left > window[2] or left + width < window[0]:
            continue
        if bottom > window[3] or bottom + width < window[1]:
            continue
        if count == -1:
            yield from tile_keys(get, bounds, window, key)
        elif width <= 2048 and count > 0:
            yield key


def canopy(site, dem):
    ground = dem.read(1)
    upper = np.zeros_like(ground)
    multi = np.zeros(ground.shape, dtype=np.uint8)
    with requests.Session() as http:
        retry = Retry(total=3, status_forcelist=(429, 500, 502, 503, 504), backoff_factor=0.5)
        http.mount("https://", HTTPAdapter(max_retries=retry))

        def get(path):
            response = http.get(f"{SOURCES[site]}/{path}", timeout=45)
            response.raise_for_status()
            return response

        meta = get("ept.json").json()
        projection = int(meta["srs"]["horizontal"])
        to_grid = Transformer.from_crs(projection, dem.crs, always_xy=True)
        to_source = Transformer.from_crs(dem.crs, projection, always_xy=True)
        west, south, east, north = dem.bounds
        window = to_source.transform_bounds(west + 150, south + 150, east - 150, north - 150)
        keys = list(tile_keys(get, meta["bounds"], window))

        def samples(key):
            data = get(f"ept-data/{key}.laz").content
            cloud = laspy.read(BytesIO(data), laz_backend=laspy.LazBackend.Lazrs)
            x, y = to_grid.transform(np.asarray(cloud.x), np.asarray(cloud.y))
            # Course DEMs are north-up with one-metre pixels. Reject ground,
            # water, buildings and noise while retaining unclassified returns.
            row = (north - y).astype(int)
            col = (x - west).astype(int)
            inside = (row >= 0) & (col >= 0) & (row < dem.height) & (col < dem.width)
            keep = inside & np.isin(np.asarray(cloud.classification), [0, 1, 3, 4, 5])
            row, col = row[keep], col[keep]
            height = np.asarray(cloud.z)[keep] - ground[row, col]
            multiple = np.asarray(cloud.number_of_returns)[keep] > 1
            valid = (height >= 3) & (height < 48)
            return row[valid], col[valid], height[valid], multiple[valid]

        # Decode tiles in memory. Only the per-pixel maxima are retained.
        with ThreadPoolExecutor(max_workers=4) as pool:
            for row, col, height, multiple in pool.map(samples, keys):
                np.maximum.at(upper, (row, col), height)
                np.maximum.at(multi, (row, col), multiple)
    return np.rint(upper * 10) / 10, multi


def treetops(height, multi):
    # Close small gaps in the scan, then find distinct crowns. Several laser
    # pulses should have penetrated the crown to distinguish it from a roof.
    smooth = gaussian_filter(maximum_filter(height, size=3), sigma=1.45)
    peaks = smooth == maximum_filter(smooth, size=11)
    branches = uniform_filter(multi.astype("float32"), size=9) * 81
    row, col = np.nonzero(peaks & (smooth > 4) & (branches > 4.5))
    return row, col, maximum_filter(height, size=5)[row, col]


def fetch(site, extracts):
    with rasterio.open(extracts / f"{site}.tif") as dem:
        row, col, height = treetops(*canopy(site, dem))
        if not len(row):
            raise ValueError(f"No crowns located for {site}")
        to_degrees = Transformer.from_crs(dem.crs, 4326, always_xy=True)
        lon, lat = to_degrees.transform(dem.bounds.left + col + 0.5, dem.bounds.top - row - 0.5)
    trees = np.column_stack([lon, lat, height])
    if site == "pebble_beach":
        # In 2026 a 30-foot cypress replaced the one lost on 18 in 2014.
        # The 2010 ARRA-CA_CentralCoast-Z4_2010 scan locates the old crown.
        trees = np.vstack([trees, [-121.94715819, 36.56723233, 9.1]])
    path = extracts / f"{site}_trees.csv"
    np.savetxt(
        path,
        trees,
        fmt=["%.8f", "%.8f", "%.1f"],
        delimiter=",",
        header="longitude,latitude,height",
        comments="",
    )
    print(f"{path}  {len(trees)} canopy peaks", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("extracts", type=Path, help="Directory containing the course GeoTIFFs")
    parser.add_argument(
        "--course",
        choices=SOURCES,
        action="append",
        help="Fetch only this course (repeatable). Defaults to all wooded courses.",
    )
    args = parser.parse_args()
    for site in args.course or SOURCES:
        fetch(site, args.extracts)


if __name__ == "__main__":
    main()
