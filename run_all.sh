#!/usr/bin/env bash
# Reproduce all results and figures of the paper.
#
# Usage:  bash run_all.sh            (from the repository root)
# Needs:  julia (1.11) and python (3.12 or newer, tested with 3.13) on the PATH; see README.md for the packages.
#         Fig. 2 also needs cartopy; it is skipped if cartopy is not installed.
# Takes:  about 6 minutes in our test run (plus the one-time Julia package installation).
#         Use MC_SAMPLES=0 bash run_all.sh to skip the Monte Carlo analysis.

set -euo pipefail
cd "$(dirname "$0")"

PYTHON=${PYTHON:-python}
JULIA=${JULIA:-julia}
MC_SAMPLES=${MC_SAMPLES:-1000}

echo "== 0. Julia packages"
$JULIA --project=. -e 'using Pkg; Pkg.instantiate()'

echo "== 1. Lookup table (Section 2.1)"
$PYTHON scripts/01_build_lookup_table.py

echo "== 2. Wake/revenue analysis for the real (SW) and three hypothetical PEZ positions"
for dir in SW NW NE SE; do
    $JULIA --project=. scripts/02_wake_revenue_analysis.jl --pez-direction $dir --mc-samples $MC_SAMPLES
done

echo "== 3. Figures 4 and 5, t-tests"
$JULIA --project=. scripts/03_figures_4_5_and_tests.jl

echo "== 4. Wind-binned statistics"
$PYTHON scripts/04_wind_binned_statistics.py

echo "== 5. Wind roses: Figs. 1, 3, S.5, S.6"
$PYTHON scripts/05_rose_figures.py

echo "== 6. Figs. S.4 and S.7"
$PYTHON scripts/06_figures_S4_S7.py

echo "== 7. Supplementary notes 1 and 2 (Figs. S.1, S.2)"
$JULIA --project=. scripts/07_supplementary_notes_1_2.jl
$JULIA --project=. scripts/07_supplementary_notes_1_2.jl --bias-corrected-pecd

echo "== 8. Fig. S.3"
$PYTHON scripts/08_figure_S3_bias_rose.py

echo "== 9. Correlation between the cluster and the PEZ wind speed"
$PYTHON scripts/09_cluster_pez_correlation.py

echo "== 10. Fig. 2 (map)"
if $PYTHON -c "import cartopy" 2>/dev/null; then
    $PYTHON scripts/10_figure_2_wake_map.py
else
    echo "cartopy not installed: Fig. 2 skipped"
fi

echo "== Done: results in results/, figures in figures/"
