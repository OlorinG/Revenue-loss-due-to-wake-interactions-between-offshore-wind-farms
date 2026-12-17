# -*- coding: utf-8 -*-
"""
Step 1 - Build the inter-farm wake-loss lookup table (Section 2.1 of the paper).

The COSMO-CLM simulations of Borgers et al. (2025) provide, for the existing
Belgian offshore cluster ("BE") and for 2000-2009 at 10-minute resolution:

  * the undisturbed (no wind farms, "NOWF") hub-height wind speed and direction,
    averaged over all model cells that contain turbines of the cluster;
  * the cluster capacity factor (CF) in three layouts:
      - NOWF : no wind farms at all (reference run)
      - 2024 : wind farms built by 2024 (existing cluster, no PEZ)
      - 2030 : 2030 layout, including the Princess Elisabeth Zone (PEZ).

These samples are binned by background wind direction (fixed width, default 5 deg)
and, within every direction bin, by background wind speed with a *fixed number of
samples per bin* (default 500). Consecutive speed bins share one edge sample
(the last sample of a bin is the first sample of the next one). For each bin the
means of the wind speed, the wind direction and the CF in every layout are stored,
together with the absolute and relative losses between the layouts. The lookup table
of the paper is the relative loss between 2024 and 2030,

    av_rel_loss_2430 = mean(CF_2024 - CF_2030) / mean(CF_2024).

Bins are identified by ((ws_low, ws_high), wd_low).

Outputs (in --output-dir):
  lookup_table_n{N}_wd{W}_bins.csv     one row per bin (bin edges, number of samples,
                                       bin means and losses)
  lookup_table_n{N}_wd{W}_samples.csv  the individual samples of every bin (wind speed,
                                       wind direction, CF_NOWF, CF_2024, CF_2030); the
                                       CF_2024/CF_2030 pairs are used by the bootstrap
                                       (Supplementary note 3)

All floats are written with full (round-trip) precision, so reading the CSV files
back gives bit-identical numbers.

Usage:
  python scripts/01_build_lookup_table.py                  # paper settings
  python scripts/01_build_lookup_table.py --samples-per-bin 300 --wd-bin-width 10
"""

import argparse
import csv
from collections import defaultdict
from pathlib import Path

import numpy as np

REPO = Path(__file__).resolve().parents[1]
RAW = REPO / "data" / "raw" / "cosmo_clm"

# The five raw files are not perfectly aligned: a few 10-minute time stamps are missing
# in some of them. These are the 0-based positions (in the *full* 2000-2009 10-minute time
# axis of 526 032 steps) that are missing in the three NOWF files (wind speed, wind
# direction, capacity factor) and in the 2024-layout capacity factor file respectively.
# Removing them from the files that do contain them aligns all series (526 014 samples
# each). Hard-coded because they are a property of the data files.
MISSING_IN_NOWF_WIND = np.array([654, 655, 656, 657, 658, 659,
                                 473466, 473467, 473468, 473469, 473470, 473471])
MISSING_IN_2024_POWER = np.array([526026, 526027, 526028, 526029, 526030, 526031])


def parse_args():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--ws-file", type=Path, default=RAW / "borgers_NOWF_ws_BE_hub_averaged_over_cells_2000_2009.txt",
                   help="background (NOWF) hub-height wind speed, 10-min, 2000-2009")
    p.add_argument("--wd-file", type=Path, default=RAW / "borgers_NOWF_wd_BE_hub_averaged_over_cells_2000_2009.txt",
                   help="background (NOWF) hub-height wind direction, 10-min, 2000-2009")
    p.add_argument("--cf-nowf-file", type=Path, default=RAW / "borgers_NOWF_cf_BE_2000_2009.txt")
    p.add_argument("--cf-2024-file", type=Path, default=RAW / "borgers_2024_cf_BE_2000_2009.txt")
    p.add_argument("--cf-2030-file", type=Path, default=RAW / "borgers_2030_cf_BE_2000_2009.txt")
    p.add_argument("--samples-per-bin", type=int, default=500, help="samples per wind speed bin (paper: 500)")
    p.add_argument("--wd-bin-width", type=float, default=5, help="wind direction bin width in degrees (paper: 5)")
    p.add_argument("--output-dir", type=Path, default=REPO / "data" / "intermediate")
    return p.parse_args()


def load_aligned_series(args):
    """Load the five raw series and remove the time stamps that are not present in all of them."""
    ws = np.loadtxt(args.ws_file)
    wd = np.loadtxt(args.wd_file)
    cf_nowf = np.loadtxt(args.cf_nowf_file)
    cf_2024 = np.loadtxt(args.cf_2024_file)
    cf_2030 = np.loadtxt(args.cf_2030_file)

    # The NOWF wind and NOWF power files lack the NOWF gaps already, so only the 2024 gap is
    # removed from them (shifted by the 12 NOWF gaps that precede it).
    ws = np.delete(ws, MISSING_IN_2024_POWER - 12)
    wd = np.delete(wd, MISSING_IN_2024_POWER - 12)
    cf_nowf = np.delete(cf_nowf, MISSING_IN_2024_POWER - 12)
    # The 2024 power file ends before the 2024 gap, so only the NOWF gaps are removed.
    cf_2024 = np.delete(cf_2024, MISSING_IN_NOWF_WIND)
    # The 2030 power file is complete, so both gaps are removed.
    cf_2030 = np.delete(cf_2030, np.concatenate((MISSING_IN_NOWF_WIND, MISSING_IN_2024_POWER)))

    lengths = {len(x) for x in (ws, wd, cf_nowf, cf_2024, cf_2030)}
    if len(lengths) != 1:
        raise ValueError(f"series are not aligned, lengths: {lengths}")
    return ws, wd, cf_nowf, cf_2024, cf_2030


def build_lookup_table(ws, wd, cf_nowf, cf_2024, cf_2030, samples_per_bin, wd_bin_width):
    """Bin the samples (see module docstring). Returns {((ws_low, ws_high), wd_low): {...}}."""
    names = ["wind_speed", "wind_dir", "CF_NOWF", "CF_2024", "CF_2030"]
    samples = list(zip(ws, wd, cf_nowf, cf_2024, cf_2030))

    # Group the samples by wind direction bin (lower edge of the bin)
    by_direction = defaultdict(list)
    for s in samples:
        by_direction[(s[1] // wd_bin_width) * wd_bin_width].append(s)

    table = {}
    for wd_low, group in by_direction.items():
        group.sort(key=lambda s: s[0])  # stable sort on wind speed
        i = 0
        while i + samples_per_bin <= len(group):
            points = group[i:i + samples_per_bin]
            key = ((points[0][0], points[-1][0]), wd_low)
            table[key] = {name: np.array([p[j] for p in points]) for j, name in enumerate(names)}
            i += samples_per_bin - 1  # overlap: last point of this bin is first point of the next
        # samples left over at the high-speed end of a direction (< samples_per_bin) get no bin

    # Derived quantities per bin
    for v in table.values():
        v["abs_loss_N24"] = v["CF_NOWF"] - v["CF_2024"]
        v["abs_loss_N30"] = v["CF_NOWF"] - v["CF_2030"]
        v["abs_loss_2430"] = v["CF_2024"] - v["CF_2030"]
        for name in ["wind_speed", "wind_dir", "CF_NOWF", "CF_2024", "CF_2030",
                     "abs_loss_N24", "abs_loss_N30", "abs_loss_2430"]:
            v["av_" + name] = np.mean(v[name])
        v["av_rel_loss_N24"] = v["av_abs_loss_N24"] / v["av_CF_NOWF"]
        v["av_rel_loss_N30"] = v["av_abs_loss_N30"] / v["av_CF_NOWF"]
        v["av_rel_loss_2430"] = v["av_abs_loss_2430"] / v["av_CF_2024"]
    return table


BIN_COLUMNS = ["av_wind_speed", "av_wind_dir", "av_CF_NOWF", "av_CF_2024", "av_CF_2030",
               "av_abs_loss_N24", "av_abs_loss_N30", "av_abs_loss_2430",
               "av_rel_loss_N24", "av_rel_loss_N30", "av_rel_loss_2430"]


def write_csv(table, bins_path, samples_path):
    keys = list(table.keys())  # insertion order of the binning algorithm
    with open(bins_path, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["bin_id", "ws_low", "ws_high", "wd_low", "n_samples"] + BIN_COLUMNS)
        for i, k in enumerate(keys):
            v = table[k]
            w.writerow([i + 1, repr(float(k[0][0])), repr(float(k[0][1])), repr(float(k[1])), len(v["CF_2024"])]
                       + [repr(float(v[c])) for c in BIN_COLUMNS])
    with open(samples_path, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["bin_id", "wind_speed", "wind_dir", "CF_NOWF", "CF_2024", "CF_2030"])
        for i, k in enumerate(keys):
            v = table[k]
            for j in range(len(v["CF_2024"])):
                w.writerow([i + 1] + [repr(float(v[c][j])) for c in ["wind_speed", "wind_dir", "CF_NOWF", "CF_2024", "CF_2030"]])


def main():
    args = parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    print(f"Building lookup table: {args.samples_per_bin} samples per speed bin, {args.wd_bin_width} deg direction bins")

    series = load_aligned_series(args)
    print(f"  {len(series[0])} aligned 10-minute samples")
    table = build_lookup_table(*series, args.samples_per_bin, args.wd_bin_width)
    print(f"  {len(table)} bins")

    tag = f"n{args.samples_per_bin}_wd{args.wd_bin_width:g}"
    bins_path = args.output_dir / f"lookup_table_{tag}_bins.csv"
    samples_path = args.output_dir / f"lookup_table_{tag}_samples.csv"
    write_csv(table, bins_path, samples_path)
    print(f"  written {bins_path} and {samples_path}")


if __name__ == "__main__":
    main()
