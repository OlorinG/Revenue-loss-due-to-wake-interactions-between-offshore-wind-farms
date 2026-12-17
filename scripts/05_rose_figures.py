"""
Step 5 - Wind-rose figures: Fig. 1, Fig. 3 (a-f), Fig. S.5 and Fig. S.6.

  Fig. 1    relative power loss of the cluster due to the PEZ per lookup-table bin
            (from data/intermediate/lookup_table_n500_wd5_bins.csv, step 1)
  Fig. 3    power loss (a,b), wind frequency (c,d) and normalized + PEZ-adjusted price (e,f)
            per historical wind bin, with the 225-240 deg direction bin on the right
  Fig. S.5  directionally averaged normalized price per wind bin
  Fig. S.6  load per wind bin
            (Figs. 3, S.5, S.6 from results/wind_binned_statistics_SW_ws2_wd15.csv, step 4)

Usage:
  python scripts/05_rose_figures.py
"""
import argparse
import sys
from pathlib import Path

import pandas as pd

REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO / "src" / "python"))
import roses  # noqa: E402


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--lookup-table", type=Path, default=REPO / "data" / "intermediate" / "lookup_table_n500_wd5_bins.csv")
    p.add_argument("--lut-wd-bin", type=int, default=5, help="direction bin width of the lookup table [deg]")
    p.add_argument("--binned-stats", type=Path, default=REPO / "results" / "wind_binned_statistics_SW_ws2_wd15.csv")
    p.add_argument("--ws-bin", type=float, default=2.0, help="speed bin width of --binned-stats [m/s]")
    p.add_argument("--wd-bin", type=int, default=15, help="direction bin width of --binned-stats [deg]")
    p.add_argument("--min-freq", type=int, default=100, help="hide wind bins with fewer hours")
    p.add_argument("--output-dir", type=Path, default=REPO / "figures")
    p.add_argument("--suffix", default="", help="text appended to the figure file names")
    a = p.parse_args()
    a.output_dir.mkdir(parents=True, exist_ok=True)
    out = lambda name: a.output_dir / f"{name}{a.suffix}.png"  # noqa: E731

    lut = pd.read_csv(a.lookup_table)
    roses.lookup_table_rose(lut.ws_low, lut.ws_high, lut.wd_low, lut.av_rel_loss_2430 * 100, a.lut_wd_bin,
                            "Relative power loss [%]", out("fig1_lookup_table_relative_power_loss"))
    print("Fig. 1 done")

    stats = pd.read_csv(a.binned_stats)
    for col, label, name in [("av_abs_en_loss_2430", "Power loss [MW]", "fig3ab_power_loss"),
                             ("freq", "Wind velocity frequency", "fig3cd_wind_frequency"),
                             ("av_norm_price", "Normalized price [-]", "fig3ef_normalized_price")]:
        roses.dual_rose(stats, col, label, a.ws_bin, a.wd_bin, out(name), min_freq=a.min_freq)
    print("Fig. 3 done")
    roses.binned_rose(stats, "av_av_dir_price", "Normalized price [-]", a.ws_bin, a.wd_bin,
                      out("figS5_directionally_averaged_price"), min_freq=a.min_freq)
    print("Fig. S.5 done")
    roses.binned_rose(stats, "av_load", "Load [MW]", a.ws_bin, a.wd_bin, out("figS6_load"), min_freq=a.min_freq)
    print("Fig. S.6 done")


if __name__ == "__main__":
    main()
