"""
Step 4 - Statistics of the hourly series per historical wind speed / direction bin
(input for Figs. 3, S.5 and S.6).

The hourly series written by step 2 (data/intermediate/hourly_series_<dir>.csv) are grouped
into bins of --ws-bin m/s (default 2) and --wd-bin degrees (default 15) of the hourly wind
speed (PECD) and wind direction (ERA5) at the Belgian cluster, and per bin the number of
hours and the mean of several quantities are written to
results/wind_binned_statistics_<dir>_ws<..>_wd<..>.csv:

  freq                   number of hours in the bin
  av_abs_en_loss_2430    mean power loss of the cluster due to the PEZ [MW]
                         (= mean(cf_without_pez - cf_with_pez) * cluster capacity)
  av_norm_price          mean normalized price [-]
  av_PEZ_price           mean PEZ-adjusted normalized price [-]
  av_av_dir_price        mean directionally averaged normalized price [-]
  av_fit_price           mean fitted normalized price [-]
  av_price               mean day-ahead price [EUR/MWh]
  av_load                mean load [MW]
  av_rload               mean residual load [MW]
  av_cf                  mean capacity factor of the cluster without PEZ [-]

Usage:
  python scripts/04_wind_binned_statistics.py
  python scripts/04_wind_binned_statistics.py --pez-direction NW --ws-bin 1 --wd-bin 10
"""
import argparse
from pathlib import Path

import numpy as np
import pandas as pd

REPO = Path(__file__).resolve().parents[1]

COLUMNS = {  # output column: (hourly column, scale)
    "av_abs_en_loss_2430": ("delta_cf", None),
    "av_norm_price": ("normalized_price", 1),
    "av_PEZ_price": ("pez_adjusted_price", 1),
    "av_av_dir_price": ("directionally_averaged_price", 1),
    "av_fit_price": ("fitted_price", 1),
    "av_price": ("price", 1),
    "av_load": ("load", 1),
    "av_rload": ("residual_load", 1),
    "av_cf": ("cf_without_pez", 1),
}


def wind_binned_statistics(hourly, ws_bin, wd_bin, cluster_capacity):
    h = hourly.copy()
    h["ws_low"] = np.floor(h.wind_speed / ws_bin) * ws_bin
    h["wd_low"] = np.floor(h.wind_direction / wd_bin) * wd_bin
    h["delta_cf"] = h.delta_cf * cluster_capacity   # power loss [MW] per hour
    g = h.groupby(["ws_low", "wd_low"], sort=True)
    out = pd.DataFrame({"freq": g.size()})
    for name, (col, _) in COLUMNS.items():
        out[name] = g[col].mean()
    return out.reset_index()


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--pez-direction", default="SW")
    p.add_argument("--ws-bin", type=float, default=2.0, help="wind speed bin width [m/s]")
    p.add_argument("--wd-bin", type=float, default=15.0, help="wind direction bin width [deg]")
    p.add_argument("--cluster-capacity", type=float, default=2262.0, help="capacity of the existing cluster [MW]")
    p.add_argument("--hourly", type=Path, default=None, help="hourly series (default: from step 2)")
    p.add_argument("--output-dir", type=Path, default=REPO / "results")
    a = p.parse_args()
    hourly_path = a.hourly or REPO / "data" / "intermediate" / f"hourly_series_{a.pez_direction}.csv"
    stats = wind_binned_statistics(pd.read_csv(hourly_path), a.ws_bin, a.wd_bin, a.cluster_capacity)
    a.output_dir.mkdir(parents=True, exist_ok=True)
    out = a.output_dir / f"wind_binned_statistics_{a.pez_direction}_ws{a.ws_bin:g}_wd{a.wd_bin:g}.csv"
    stats.to_csv(out, index=False, float_format="%.17g")
    print(f"written {out.relative_to(REPO)} ({len(stats)} bins)")


if __name__ == "__main__":
    main()
