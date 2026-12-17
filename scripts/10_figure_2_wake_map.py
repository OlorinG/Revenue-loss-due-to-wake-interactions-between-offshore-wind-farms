"""
Fig. 2: relative change in mean wind speed caused by the PEZ.

The map shows, for each COSMO-CLM grid cell around the Belgian offshore zone,

    (V_2030 - V_2024) / V_2024 * 100 %,

where V_2024 is the mean 110 m wind speed with the 2024 wind farm layout
(existing Belgian cluster, no PEZ), and V_2030 is the same with the 2030
layout (including the Princess Elisabeth Zone). Both are averaged only over
the 10-minute steps of 2000-2009 when the no-wind-farm wind direction at the
Belgian cluster is between 240 and 260 degrees, as in Borgers et al. (2025),
Fig. 4 (the "disturbed mws" maps; see preprocessing/README.md). The period
in the map file names (2000-2009, 1991-2020) is the simulated period of each
COSMO-CLM run (see COSMO-CLM_simulation_output.docx); both maps cover only
2000-2009.

The overlays are:
* the 2024 wind farm layout (thin black lines; this includes the Dutch farms),
* the existing Belgian cluster (thick black line),
* the Princess Elisabeth Zone (dashed, light fill),
* exclusive economic zones (light grey) and land (grey).

Inputs (all in the repository):
    data/raw/cosmo_clm/maps/WF_BE_disturbed_mws_<experiment>.nc
    data/raw/shapefiles/*.shp

Requires cartopy. The published figure was made with matplotlib 3.4.3 and
cartopy 0.18.0, which reproduce it pixel for pixel. With matplotlib 3.9.1 and
cartopy 0.23.0 the map looks the same, but about 1 % of the pixels differ.

Usage
-----
    python scripts/10_figure_2_wake_map.py
    python scripts/10_figure_2_wake_map.py --output figures/fig2_wake_map.png --dpi 400
"""

import argparse
from pathlib import Path

import numpy as np
import xarray as xr
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
import cartopy.crs as ccrs
from cartopy.io.shapereader import Reader
from cartopy.feature import ShapelyFeature

REPO = Path(__file__).resolve().parents[1]
MAPS = REPO / "data" / "raw" / "cosmo_clm" / "maps"
SHP = REPO / "data" / "raw" / "shapefiles"

MAP_FILE = "WF_BE_disturbed_mws_{experiment}.nc"
EXPERIMENT_2024 = "exp_borgers_L-2024_ERA5_2000-2009"
EXPERIMENT_2030 = "exp_borgers_L-2030_ERA5_1991-2020"


def get_cmap(name):
    try:                                    # matplotlib >= 3.5
        return matplotlib.colormaps[name].copy()
    except AttributeError:                  # matplotlib 3.4
        return plt.get_cmap(name).copy()


def main():
    p = argparse.ArgumentParser(description=__doc__,
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--maps-dir", type=Path, default=MAPS,
                   help="folder with the COSMO-CLM mean wind speed maps")
    p.add_argument("--shapefile-dir", type=Path, default=SHP,
                   help="folder with the wind farm, EEZ and land shapefiles")
    p.add_argument("--center", type=int, nargs=2, default=[114, 128], metavar=("I_LON", "J_LAT"),
                   help="grid indices (lon, lat) of the map centre")
    p.add_argument("--half-width", type=int, default=15,
                   help="number of grid cells shown on each side of the centre")
    p.add_argument("--vmin", type=float, default=-30.0, help="lower end of the colour scale (%%)")
    p.add_argument("--vmax", type=float, default=0.0, help="upper end of the colour scale (%%)")
    p.add_argument("--cmap", default="GnBu_r", help="matplotlib colour map")
    p.add_argument("--dpi", type=int, default=400)
    p.add_argument("--output", type=Path, default=REPO / "figures" / "fig2_wake_map.png")
    args = p.parse_args()

    # ---- data: relative change of the mean wind speed ---------------------
    i0, j0 = args.center
    k = args.half_width
    window = dict(lon=slice(i0 - k, i0 + k), lat=slice(j0 - k, j0 + k))
    with xr.open_dataset(args.maps_dir / MAP_FILE.format(experiment=EXPERIMENT_2024)) as ds:
        ws24 = ds.ws.isel(**window).load()
    with xr.open_dataset(args.maps_dir / MAP_FILE.format(experiment=EXPERIMENT_2030)) as ds:
        ws30 = ds.ws.isel(**window).load()
    lon = np.array(ws24.lon)
    lat = np.array(ws24.lat)
    change = (np.array(ws30) - np.array(ws24)) / np.array(ws24) * 100
    mlon, mlat = np.meshgrid(lon, lat)

    # ---- map layers -------------------------------------------------------
    pc = ccrs.PlateCarree()
    layer = lambda name, **kw: ShapelyFeature(Reader(str(args.shapefile_dir / name)).geometries(), pc, **kw)
    land = layer("ne_10m_land_southern_north_sea.shp", facecolor="grey", edgecolor="none", linewidth=0.2)
    eez = layer("eez_v12_southern_north_sea.shp", facecolor="none", edgecolor="lightgrey",
                lw=3, linestyle="solid")
    farms_2024 = layer("exp_borgers_L-2024_ERA5_2000-2009_layout.shp",
                       facecolor="none", edgecolor="black", lw=0.5)
    belgian_cluster = layer("wf2024_selection.shp", facecolor="none", edgecolor="black", lw=1.5)
    pez = layer("wf2030_selection_V2.shp", facecolor="whitesmoke", edgecolor="black",
                lw=1.5, linestyle="dashed")

    cmap = get_cmap(args.cmap)
    cmap.set_over("seashell")

    # ---- figure ------------------------------------------------------------
    # UTM zone 31 (without a latitude band letter, which recent PROJ versions reject)
    fig, ax = plt.subplots(subplot_kw={"projection": ccrs.UTM(zone=31)}, figsize=(13, 6))
    ax.add_feature(eez)
    ax.add_feature(land, zorder=1)
    ax.add_feature(pez)
    ax.add_feature(farms_2024)
    ax.add_feature(belgian_cluster)
    ax.set_extent([lon[1], lon[-2], lat[1], lat[-2]])

    label_style = dict(transform=ax.transAxes, fontsize=12, fontweight="bold", va="bottom", ha="left",
                       bbox=dict(facecolor="none", edgecolor="none", boxstyle="round,pad=0.3"))
    for x, y, text in [(0.325, 0.80, "BE"), (0.37, 0.90, "NL"), (0.25, 0.90, "UK"), (0.06, 0.35, "FR")]:
        ax.text(x=x, y=y, s=text, **label_style)

    mesh = ax.pcolormesh(mlon, mlat, change, vmin=args.vmin, vmax=args.vmax,
                         transform=pc, cmap=cmap, shading="gouraud",
                         # below the land layer (zorder 1), so that the land is drawn on top
                         # with every cartopy version.
                         zorder=0.9)

    cb = fig.colorbar(mesh, ax=[ax], location="bottom", fraction=0.038, pad=0.05, extend="max")
    cb.set_label(label=r"$\Delta\overline{V}_{hub}$ (%)", size=14)
    cb.ax.tick_params(labelsize=12)
    cb.minorticks_on()

    handles = [
        Line2D([0], [0], color="black", linestyle="solid", linewidth=1.5, label="Existing Belgian cluster"),
        Line2D([0], [0], color="black", linestyle="dashed", linewidth=1.5, label="Princess Elisabeth Zone"),
        Line2D([0], [0], color="black", linestyle="solid", linewidth=0.5, label="Dutch wind farms"),
        Line2D([0], [0], color="lightgrey", linestyle="solid", linewidth=3, label="Exclusive economic zones"),
    ]
    legend = ax.legend(handles=handles, loc="lower right", frameon=True, fontsize=14)
    legend.get_frame().set_facecolor("white")
    legend.get_frame().set_alpha(0.7)
    legend.get_frame().set_edgecolor("none")

    args.output.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(args.output, dpi=args.dpi, transparent=True)
    print(f"Figure written to {args.output}")
    print(f"Wind speed change in the window: min {np.nanmin(change):.2f} %, max {np.nanmax(change):.2f} %")


if __name__ == "__main__":
    main()
