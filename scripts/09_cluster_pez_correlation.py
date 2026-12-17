"""
Correlation between the wind speeds at the existing Belgian cluster and the PEZ.

Section 2.4 of the paper says that the hub-height wind speeds at the existing
Belgian cluster and at the Princess Elisabeth Zone (PEZ) are highly
correlated (Pearson r = 0.95). Because of this, the capacity factor of the
existing cluster is used as a proxy for the PEZ production in the PEZ-adjusted
prices.

This script computes Pearson's r (and R^2) between the two 10-minute
COSMO-CLM time series (no-wind-farm run, 2000-2009). Both files hold the
wind speed at turbine nacelle height, averaged over the model grid cells of the zone.

Usage
-----
    python scripts/09_cluster_pez_correlation.py
    python scripts/09_cluster_pez_correlation.py --output results/cluster_pez_correlation.csv
"""

import argparse
from pathlib import Path

import numpy as np

REPO = Path(__file__).resolve().parents[1]
COSMO = REPO / "data" / "raw" / "cosmo_clm"


def main():
    p = argparse.ArgumentParser(description=__doc__,
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--cluster-file", type=Path,
                   default=COSMO / "borgers_NOWF_ws_BE_hub_averaged_over_cells_2000_2009.txt",
                   help="wind speed at the existing Belgian cluster (one value per line)")
    p.add_argument("--pez-file", type=Path,
                   default=COSMO / "borgers_NOWF_ws_PEZ_hub_averaged_over_cells_2000_2009.txt",
                   help="wind speed at the Princess Elisabeth Zone (one value per line)")
    p.add_argument("--output", type=Path, default=REPO / "results" / "cluster_pez_correlation.csv",
                   help="CSV to write r and R^2 to")
    args = p.parse_args()

    x = np.loadtxt(args.cluster_file)
    y = np.loadtxt(args.pez_file)
    if len(x) != len(y):
        raise ValueError(f"Files have different lengths: {len(x)} and {len(y)}")

    r = float(np.corrcoef(x, y)[0, 1])
    print(f"Number of samples:       {len(x)}")
    print(f"Correlation coefficient: {r:.6f}")
    print(f"R^2:                     {r**2:.6f}")

    args.output.parent.mkdir(parents=True, exist_ok=True)
    with open(args.output, "w") as f:
        f.write("n_samples,pearson_r,r_squared\n")
        f.write(f"{len(x)},{r!r},{r**2!r}\n")
    print(f"Written to {args.output}")


if __name__ == "__main__":
    main()
