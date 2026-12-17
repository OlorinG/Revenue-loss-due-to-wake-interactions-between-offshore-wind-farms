"""
Step 6 - Two-dimensional histograms: Fig. S.7 and Fig. S.4 (a, b).

  Fig. S.7   normalized price versus residual load, 2016-2024, with the least-squares line
             over the whole period and its R^2. This full-period fit gives the fitted and
             PEZ-adjusted prices in the hourly series and in the full-period columns of the
             results tables; the yearly columns use a separate fit per year (step 2).
  Fig. S.4a  hourly production of the existing cluster (without PEZ) versus wind speed
  Fig. S.4b  hourly production loss due to the PEZ versus wind speed (hours with a loss only)

Input: data/intermediate/hourly_series_SW.csv (step 2). Hours with wind speeds of 25 m/s and
more are left out of Fig. S.4.

Usage:
  python scripts/06_figures_S4_S7.py
"""
import argparse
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

REPO = Path(__file__).resolve().parents[1]
FZ = 16


def heatmap(x, y, bins, xlabel, ylabel, out, xticks=None, xlim=None, ylim=None, fit=None):
    """2D histogram of (x, y); empty cells are white."""
    hist, xedges, yedges = np.histogram2d(x, y, bins=bins)
    cmap = plt.cm.viridis.copy()
    cmap.set_bad(color="white")
    plt.figure()
    plt.imshow(np.ma.masked_where(hist == 0, hist).T, origin="lower",
               extent=[xedges[0], xedges[-1], yedges[0], yedges[-1]], aspect="auto", cmap=cmap)
    if fit is not None:
        y_pred, r2 = fit
        plt.plot(x, y_pred, color="white", linewidth=3)
        plt.text(0, 4, "$R^2$ = {:.2f}".format(r2), fontsize=FZ, color="black")
    cbar = plt.colorbar()
    cbar.ax.tick_params(labelsize=FZ)
    cbar.set_label("Frequency", fontsize=FZ)
    plt.xlabel(xlabel, fontsize=FZ)
    plt.ylabel(ylabel, fontsize=FZ)
    plt.xticks(xticks, fontsize=FZ) if xticks is not None else plt.xticks(fontsize=FZ)
    plt.yticks(fontsize=FZ)
    if xlim is not None:
        plt.xlim(*xlim)
    if ylim is not None:
        plt.ylim(*ylim)
    plt.tight_layout()
    plt.savefig(out, dpi=100)
    plt.close()


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--hourly", type=Path, default=REPO / "data" / "intermediate" / "hourly_series_SW.csv")
    p.add_argument("--cluster-capacity", type=float, default=2262.0, help="capacity of the existing cluster [MW]")
    p.add_argument("--output-dir", type=Path, default=REPO / "figures")
    a = p.parse_args()
    a.output_dir.mkdir(parents=True, exist_ok=True)
    h = pd.read_csv(a.hourly)

    # Fig. S.7: normalized price vs residual load with least-squares line
    norm_price = h.normalized_price.to_numpy()
    rload = h.residual_load.to_numpy()
    m, q = np.polyfit(rload, norm_price, 1)
    pred = m * rload + q
    r2 = 1 - np.sum((norm_price - pred) ** 2) / np.sum((norm_price - np.mean(norm_price)) ** 2)
    print(f"Fig. S.7: normalized price = {q:.4f} + {m:.4e} * residual load, R^2 = {r2:.3f}")
    heatmap(rload, norm_price, (50, 100), "Residual Load [MW]", "Normalized Price [-]",
            a.output_dir / "figS7_normalized_price_vs_residual_load.png", xticks=[0, 4000, 8000, 12000],
            ylim=(0, 5), fit=(pred, r2))

    # Fig. S.4: production and wake loss vs wind speed (ws < 25 m/s)
    ws = h.wind_speed.to_numpy()
    power = h.cf_without_pez.to_numpy() * a.cluster_capacity
    wake = h.delta_cf.to_numpy() * a.cluster_capacity
    keep = ws < 25
    ws, power, wake = ws[keep], power[keep], wake[keep]
    heatmap(ws, power, (25, 25), "Wind Speed [m/s]", "Power [MW]",
            a.output_dir / "figS4a_power_curve.png", xlim=(0, 25))
    pos = wake > 0
    heatmap(ws[pos], wake[pos], (25, 25), "Wind Speed [m/s]", "Power deficit [MW]",
            a.output_dir / "figS4b_wake_loss.png", xlim=(0, 25))
    print("Figs. S.4 and S.7 done")


if __name__ == "__main__":
    main()
