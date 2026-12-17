"""
Step 8 - Fig. S.3: bias of the PECD offshore capacity factor relative to Elia per wind bin.

For 2022-2024, the hourly PECD v4.2 offshore capacity factor (zone BE012_OFF, column LFWO)
and the Elia measured offshore load factor are grouped by wind speed (PECD, 1 m/s bins) and
wind direction (ERA5, 45 deg bins) at the Belgian cluster. Per bin, the mean PECD capacity
factor minus the mean Elia capacity factor is shown (bins up to 25 m/s; grey: no data). The
PECD mean is over all hours of the bin, the Elia mean over the hours with Elia data. This is
the bin structure used for the bias correction of Section 2.1 and Supplementary note 2.

Outputs:
  results/supplementary_note_2_bias_per_bin.csv   per bin: edges, hours, mean PECD, mean Elia, bias
  figures/figS3_pecd_bias_rose.png                the figure (the published version has no
                                                  title; use --title to add one)

Usage:
  python scripts/08_figure_S3_bias_rose.py
  python scripts/08_figure_S3_bias_rose.py --years 2016 2024 --wd-bin 30
"""
import argparse
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
import pandas as pd  # noqa: E402

plt.rcParams["text.usetex"] = False
plt.rcParams["mathtext.fontset"] = "cm"
plt.rcParams["mathtext.default"] = "rm"
plt.rcParams["font.family"] = "serif"
pi = np.pi
REPO = Path(__file__).resolve().parents[1]
RAW = REPO / "data" / "raw"


def is_leap(y):
    return (y % 4 == 0 and y % 100 != 0) or y % 400 == 0


def cut_period(arr, start_year, year1, year2):
    """Hourly values of years year1..year2 from a series starting on 1 Jan start_year."""
    fh = sum((366 if is_leap(y) else 365) * 24 for y in range(start_year, year1))
    lh = sum((366 if is_leap(y) else 365) * 24 for y in range(start_year, year2 + 1))
    return arr[fh:lh]


def build_lookup_table(ws, wd, cf, wd_bin_width, ws_bin_width):
    """Group cf samples into fixed (ws, wd) bins: {(ws_idx, wd_idx): [samples]} and bin edges."""
    ws = np.asarray(ws)
    wd = np.asarray(wd) % 360
    wd_edges = np.arange(0, 360 + wd_bin_width, wd_bin_width)
    wd_idx = np.digitize(wd, wd_edges) - 1
    ws_edges = np.arange(0, np.nanmax(ws) + ws_bin_width, ws_bin_width)
    ws_idx = np.digitize(ws, ws_edges) - 1
    lut = defaultdict(list)
    cf = np.asarray(cf)
    for i in range(len(ws)):
        lut[(ws_idx[i], wd_idx[i])].append(cf[i])
    return dict(lut), ws_edges, wd_edges


def bias_per_bin(lut, ref, ws_edges, wd_edges, ws_max):
    """Mean(lut) - mean(ref) for every bin of the reference table below ws_max (NaN if empty)."""
    rows = []
    for wd_i, wd_low in enumerate(wd_edges[:-1]):
        for ws_i, ws_low in enumerate(ws_edges[:-1]):
            if not (ws_edges[ws_i + 1] > 0 and ws_low < ws_max):
                continue
            key = (ws_i, wd_i)
            if key not in ref:
                continue
            vals = np.array(lut[key]) if key in lut else np.array([np.nan])
            ref_vals = np.array(ref[key])
            m1 = np.nanmean(vals) if np.any(~np.isnan(vals)) else np.nan
            m2 = np.nanmean(ref_vals) if np.any(~np.isnan(ref_vals)) else np.nan
            rows.append(dict(ws_low=ws_low, ws_high=ws_edges[ws_i + 1], wd_low=wd_low, wd_high=wd_edges[wd_i + 1],
                             hours=len(ref_vals), hours_with_elia=int(np.sum(~np.isnan(ref_vals))),
                             mean_pecd=m1, mean_elia=m2, bias=m1 - m2))
    return pd.DataFrame(rows)


def plot_bias_rose(table, label, title, out_path, ws_max=25):
    fig, ax = plt.subplots(subplot_kw={"projection": "polar"}, figsize=(10, 8))
    ax.bar(x=0, height=40, width=np.deg2rad(360), bottom=0, color="grey", zorder=-2)
    lim = max(abs(np.nanmin(table.bias)), abs(np.nanmax(table.bias)))
    q_min, q_max = -lim, lim
    cmap = plt.get_cmap("coolwarm", 11)
    cbar = plt.colorbar(plt.cm.ScalarMappable(cmap=cmap, norm=plt.Normalize(vmin=q_min, vmax=q_max)), ax=ax,
                        pad=0.1, extend="neither")
    cbar.ax.tick_params(labelsize=16)
    cbar.set_label(label, fontsize=16, color="black")
    for r in table.itertuples():
        ws_w, wd_w = r.ws_high - r.ws_low, r.wd_high - r.wd_low
        ax.bar(x=np.deg2rad(r.wd_low + 0.5 * wd_w), height=min(ws_w, ws_max - r.ws_low), width=np.deg2rad(wd_w),
               bottom=max(r.ws_low, 0), color=cmap((r.bias - q_min) / (q_max - q_min)))
    ax.set_theta_zero_location("N")
    ax.set_theta_direction(-1)
    ax.set_rlim(0, 25)
    ax.set_xlim(0, 2 * pi)
    xticks = [0, pi / 4, pi / 2, 3 * pi / 4, pi, 5 * pi / 4, 3 * pi / 2, 7 * pi / 4]
    ax.set_xticks(xticks)
    ax.set_xticklabels(["N", "NE", "E", "SE", "S", "SW", "W", "NW"])
    ax.set_rticks([0, 5, 10, 15, 20, 25])
    ax.set_yticklabels(["", "5", "", "15", "", "25 m/s"])
    ax.set_rlabel_position(22.5)
    ax.tick_params(axis="x", labelsize=16)
    ax.tick_params(axis="y", labelsize=16)
    ax.yaxis.grid(True, color="black")
    ax.xaxis.grid(False)
    for tick in xticks:
        ax.plot([tick, tick], [0, 40], color="black", linewidth=1)
    if title:
        ax.set_title(title, pad=20, fontsize=16, color="black")
    plt.savefig(out_path, dpi=300, bbox_inches="tight")
    plt.close(fig)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--years", type=int, nargs=2, default=[2022, 2024])
    p.add_argument("--ws-bin", type=float, default=1.0, help="wind speed bin width [m/s]")
    p.add_argument("--wd-bin", type=float, default=45.0, help="wind direction bin width [deg]")
    p.add_argument("--ws-file", type=Path, default=RAW / "era5_pecd" / "PECDv42_ws_BE_average_of_four_ERA5_grid_cells_2000_2024.txt")
    p.add_argument("--wd-file", type=Path, default=RAW / "era5_pecd" / "ERA5_wd_BE_average_of_four_ERA5_grid_cells_2000_2024.txt")
    p.add_argument("--pecd-file", type=Path, default=RAW / "era5_pecd" / "PECDv42_ts_2015_2024.csv",
                   help="PECD file with the offshore capacity factor in column LFWO, starting in 2015")
    p.add_argument("--elia-file", type=Path, default=RAW / "elia" / "elia_offshore_wind_2016_2024.csv")
    p.add_argument("--title", default=None, help='e.g. "PECD data 2022-2024 versus Elia data 2022-2024"')
    p.add_argument("--results-dir", type=Path, default=REPO / "results")
    p.add_argument("--output-dir", type=Path, default=REPO / "figures")
    a = p.parse_args()
    y1, y2 = a.years

    ws = cut_period(np.loadtxt(a.ws_file, skiprows=1), 2000, y1, y2)     # files have a one-line header
    wd = cut_period(np.loadtxt(a.wd_file, skiprows=1), 2000, y1, y2)
    pecd = cut_period(pd.read_csv(a.pecd_file)["LFWO"].to_numpy(), 2015, y1, y2)
    elia = pd.read_csv(a.elia_file)["Load factor"].to_numpy()
    elia = cut_period(np.concatenate([elia[1:], [elia[-1]]]), 2016, y1, y2)  # CET -> UTC shift, see step 2

    lut_pecd, ws_edges, wd_edges = build_lookup_table(ws, wd, pecd, a.wd_bin, a.ws_bin)
    lut_elia, _, _ = build_lookup_table(ws, wd, elia, a.wd_bin, a.ws_bin)
    table = bias_per_bin(lut_pecd, lut_elia, ws_edges, wd_edges, ws_max=25)
    a.results_dir.mkdir(parents=True, exist_ok=True)
    a.output_dir.mkdir(parents=True, exist_ok=True)
    table.to_csv(a.results_dir / "supplementary_note_2_bias_per_bin.csv", index=False, float_format="%.17g")
    plot_bias_rose(table, "Mean normalized power bias [-]", a.title, a.output_dir / "figS3_pecd_bias_rose.png")
    print(f"Fig. S.3 done ({len(table)} bins, bias between {np.nanmin(table.bias):.3f} and {np.nanmax(table.bias):.3f})")


if __name__ == "__main__":
    main()
