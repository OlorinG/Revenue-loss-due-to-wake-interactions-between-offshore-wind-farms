# Revenue loss due to wake interactions between offshore wind farms — code and data

This repository contains all code and data needed to reproduce the results and figures of

> Winters et al. (2026), *Revenue loss due to wake interactions between offshore wind farms
> scales at least proportionally with the energy loss*.

The paper estimates how much revenue the existing Belgian offshore wind farm cluster
(2262 MW) loses because of wakes from the new Princess Elisabeth Zone (PEZ), located
to the south-west. Hourly weather, price, load and production data for 2016-2024 are
used. The steps are:

1. A lookup table of the relative power loss caused by the PEZ is built from COSMO-CLM
   simulations with and without the PEZ (2000-2009, 10-minute data). The table is indexed by
   wind speed and wind direction at the existing cluster.
2. The lookup table is applied to hourly data for 2016-2024: the offshore capacity factor
   and wind speed from the Pan-European Climate Database (PECD), and wind direction from
   ERA5. Before that, the PECD offshore capacity factor is bias-corrected with measured Elia
   production data.
3. The production with and without the PEZ is combined with Belgian day-ahead prices to give
   the revenue loss, the energy loss and value factors. Several price variants are used:
   normalised, directionally averaged, fitted on residual load, and PEZ-adjusted. Repeating
   the analysis with the PEZ rotated to the north-west, north-east and south-east gives
   hypothetical positions for comparison. A Monte Carlo analysis gives confidence intervals.

Running the code in this repository gives the numbers in the paper.
It also reproduces the published figures, provided the plotting library
versions listed below are used. The exceptions are small differences in some wind roses,
and changes made to some figures after plotting, such as cropping (see "Reproducibility").

---

## Quick start

Requirements:

* [Julia](https://julialang.org/downloads/) 1.11. The exact package versions are in
  `Project.toml` / `Manifest.toml` and are installed automatically.
* Python 3.12 or newer (tested with 3.13), with `pip install -r requirements.txt`.
* Optional, only for the map in Fig. 2: cartopy (see `requirements-map.txt`).

Then, from the repository root:

```bash
bash run_all.sh                                          # Linux / macOS
powershell -ExecutionPolicy Bypass -File run_all.ps1     # Windows
```

This runs every step below. The first run also installs the Julia packages. To skip the Monte Carlo analysis, use
`MC_SAMPLES=0 bash run_all.sh` or `run_all.ps1 -McSamples 0`.

Tested platforms: steps 1-9 were run on Windows 11, and the checks described under
"Reproducibility" were made with that run. Fig. 2 (step 10) was made on Linux. On Linux,
`run_all.sh` was only checked without running the steps: its syntax, and that it calls the
same commands as `run_all.ps1`. Steps 1-9 have not been run on Linux, and nothing has been
tested on macOS.

All results are already included in `results/`, `figures/` and `data/intermediate/`, so you
can also look at them without running anything.

---

## Repository layout

```
├── README.md                this file
├── LICENSE                  MIT licence for the code (data: see "Licence and data terms")
├── COSMO-CLM_simulation_output.docx   description of the COSMO-CLM simulations
├── run_all.sh / run_all.ps1 run the whole pipeline
├── Project.toml             Julia environment (packages and exact versions)
├── Manifest.toml
├── requirements.txt         Python packages
├── requirements-map.txt     extra Python packages for Fig. 2
├── scripts/                 the analysis, one script per step (run in numerical order)
├── src/julia/               Julia module WakeRevenue (used by the Julia scripts)
├── src/python/roses.py      wind rose plotting functions (Figs. 1, 3, S.5, S.6)
├── data/
│   ├── raw/                 input data (see "Data" below)
│   └── intermediate/        lookup table and hourly series made by steps 1 and 2
├── results/                 numerical results (CSV)
├── figures/                 all figures of the paper
└── preprocessing/           how data/raw was made (documentation; see its README)
```

---

## The pipeline

Every script has a description at the top and a `--help` option. All settings (PEZ
position, PEZ capacity, period, bin widths, bias correction on/off, treatment of negative
prices, …) are command-line options. The defaults are the settings of the paper.

| Step | Script | What it does | Main output |
|---|---|---|---|
| 1 | `scripts/01_build_lookup_table.py` | Builds the lookup table of the relative power loss of the existing cluster caused by the PEZ, from COSMO-CLM. There are 5° direction bins, and each wind speed bin holds 500 samples (Section 2.1). | `data/intermediate/lookup_table_n500_wd5_{bins,samples}.csv` |
| 2 | `scripts/02_wake_revenue_analysis.jl --pez-direction SW` (and NW, NE, SE) | Bias correction, applying the lookup table, prices, all metrics per year and for the full period, and the Monte Carlo confidence intervals (Sections 2.1-2.4, Supplementary note 3). | `results/wake_revenue_metrics_{dir}_3500MW.csv`, `results/monte_carlo_*`, `results/bias_correction_factors.csv`, `data/intermediate/hourly_series_{dir}.csv` |
| 3 | `scripts/03_figures_4_5_and_tests.jl` | Figs. 4 and 5, and the t-tests on the value factors (Section 3.2). | `figures/fig4*.png`, `figures/fig5*.png`, `results/t_tests.csv` |
| 4 | `scripts/04_wind_binned_statistics.py` | Per wind speed (2 m/s) × direction (15°) bin: the number of hours and the mean power loss, prices, load, residual load and capacity factor. | `results/wind_binned_statistics_SW_ws2_wd15.csv` |
| 5 | `scripts/05_rose_figures.py` | Wind roses. | Figs. 1, 3, S.5, S.6 |
| 6 | `scripts/06_figures_S4_S7.py` | Power curve and wake loss against wind speed (S.4), and normalised price against residual load with a linear fit (S.7). | Figs. S.4, S.7 |
| 7 | `scripts/07_supplementary_notes_1_2.jl` (`--bias-corrected-pecd`) | Missing energy (Supplementary note 1), and comparison of PECD, lookup table and COSMO-CLM with Elia: mean, bias, correlation, PSS (Supplementary note 2). A second run with `--bias-corrected-pecd` gives the same statistics for the bias-corrected PECD (not in the paper) and no figure. | Figs. S.1, S.2, `results/supplementary_note_2_statistics*.csv` |
| 8 | `scripts/08_figure_S3_bias_rose.py` | Bias of PECD against Elia per wind bin (Supplementary note 2). | Fig. S.3, `results/supplementary_note_2_bias_per_bin.csv` |
| 9 | `scripts/09_cluster_pez_correlation.py` | Correlation between the COSMO-CLM wind speeds at the cluster and at the PEZ (r = 0.95, Section 2.4). | `results/cluster_pez_correlation.csv` |
| 10 | `scripts/10_figure_2_wake_map.py` | Map of the wind speed reduction caused by the PEZ (needs cartopy). | Fig. 2 |

### Where each result in the paper comes from

| In the paper | File | Made by |
|---|---|---|
| Fig. 1 | `figures/fig1_lookup_table_relative_power_loss.png` | step 5 |
| Fig. 2 | `figures/fig2_wake_map.png` | step 10 |
| Fig. 3a-f | `figures/fig3{ab,cd,ef}_*.png` | step 5 |
| Fig. 4a, 4b | `figures/fig4a_value_factors.png`, `figures/fig4b_revenue_energy_loss.png` | step 3 |
| Fig. 5a-d | `figures/fig5{a,b,c,d}_*.png` | step 3 |
| Tables 1 and 2, and the energy loss, revenue loss and value factors in the text | `results/wake_revenue_metrics_{SW,NW,NE,SE}_3500MW.csv` (Table 2: columns `full period normalized` and `full period PEZ adj normalized`) | step 2 |
| Confidence intervals (Supplementary note 3) | `results/monte_carlo_{dir}_3500MW_summary.csv` | step 2 |
| t-tests (Section 3.2) | `results/t_tests.csv` | step 3 |
| r = 0.95 (Section 2.4) | `results/cluster_pez_correlation.csv` | step 9 |
| Fig. S.1 | `figures/figS1_missing_energy.png` | step 7 |
| Statistics in Supplementary note 2 | `results/supplementary_note_2_statistics.csv` | step 7 |
| Fig. S.2 | `figures/figS2_capacity_factor_distributions.png` | step 7 |
| Fig. S.3 | `figures/figS3_pecd_bias_rose.png` | step 8 |
| Fig. S.4a, S.4b | `figures/figS4a_power_curve.png`, `figures/figS4b_wake_loss.png` | step 6 |
| Fig. S.5 | `figures/figS5_directionally_averaged_price.png` | step 5 |
| Fig. S.6 | `figures/figS6_load.png` | step 5 |
| Fig. S.7 (R² = 0.33) | `figures/figS7_normalized_price_vs_residual_load.png` | step 6 |

### Results files

* **`wake_revenue_metrics_{dir}_{cap}MW.csv`**. Rows are the metrics:
  * `Cost [%]` (the relative revenue loss) and `Energy loss [%]`;
  * the wake-averaged price (weighted by the production lost to the PEZ), the wind-averaged
    price (weighted by the cluster production without the PEZ), the energy-averaged price
    (weighted by the load) and the time-averaged price;
  * `VF_wake` (wake-averaged / energy-averaged price), `VF_cluster` (wind-averaged /
    energy-averaged price) and `RL/EL` (revenue loss divided by energy loss, minus 1, in %).

  For each year there are four price variants (historical, `directionally averaged`,
  `fitted`, `PEZ adj`), each with raw and normalised prices (for example `2016 fitted` and
  `2016 fitted normalized`). The full-period columns use normalised prices only. `{dir}` is
  the PEZ position, and `{cap}` is the PEZ capacity used for the PEZ-adjusted prices.
* **`monte_carlo_{dir}_{cap}MW_samples.csv` / `_summary.csv`**. The 1000 Monte Carlo samples,
  and the point estimate, bootstrap mean and 2.5 % / 97.5 % quantiles. Every sample
  resamples the lookup table and the bias-correction factors (Supplementary note 3). All of
  them use normalised prices over the full period. The samples file also has the revenue
  and energy loss without bias correction.
* **`bias_correction_factors.csv`**. The Elia-based correction factor for each 1 m/s × 45°
  bin (5-20 m/s). Bins with 5 or fewer hours of Elia data in 2022-2024 get a factor of 1.
* **`t_tests.csv`**. The t-tests of Section 3.2 on the nine yearly values (2016-2024). For
  each PEZ position, the yearly wake value factor is compared with 1, with the yearly
  cluster value factor and with the yearly wake value factors of the other positions; the
  yearly cluster value factor is also compared with 1. For normalised and for directionally
  averaged normalised prices, each row has the paired t-statistic, its degrees of freedom
  (n − 1 = 8) and the two-sided p-value, plus a Welch-type t-statistic and degrees of
  freedom (no p-value).
* **`data/intermediate/hourly_series_{dir}.csv`**. The main hourly series of the analysis
  (2016-2024, UTC):
  * wind speed and direction;
  * the offshore capacity factor from the PECD (`cf_pecd`), measured by Elia (`cf_elia`),
    and bias-corrected without and with the PEZ (`cf_without_pez`, `cf_with_pez`, and the
    difference `delta_cf`);
  * the observed, normalised, directionally averaged, fitted and PEZ-adjusted prices, with
    negative prices kept. The fitted and PEZ-adjusted prices use one fit over the whole
    period. `directionally_averaged_price` is computed once over the whole period and is
    the price shown in Fig. S.5. The results tables compute their own directionally
    averaged prices, per year and for the full period;
  * load, residual load, and the solar, onshore wind and offshore wind production used for
    the residual load [MW] (see Section 2.4).

---

## Data

### `data/raw/`: inputs

| Folder / file | Content | Source |
|---|---|---|
| `cosmo_clm/borgers_NOWF_ws_BE_…`, `…_wd_BE_…`, `…_ws_PEZ_…` | COSMO-CLM run without wind farms: wind speed at turbine nacelle height, averaged over the grid cells of the existing cluster and of the PEZ, and wind direction at the cluster's mean nacelle height. 10-minute data, 2000-2009, one value per line. | COSMO-CLM simulations by R. Borgers (KU Leuven), see "The COSMO-CLM simulations" below |
| `cosmo_clm/borgers_{NOWF,2024,2030}_cf_BE_2000_2009.txt` | Capacity factor of the existing cluster in the run without wind farms (NOWF), in the run with the 2024 layout, and in the run with the 2030 layout (with the PEZ). A few 10-minute steps are missing in some of the files; step 1 keeps only the time steps present in all files (526,014 samples). | idem |
| `cosmo_clm/maps/WF_BE_disturbed_mws_*.nc` | Mean 110 m wind speed maps, 2024 and 2030 layout, over the 2000-2009 time steps with a wind direction of 240-260° at the Belgian cluster, as in Borgers et al. (2025), Fig. 4 (Fig. 2; see `preprocessing/README.md`). The years in the file names are the simulated period of each run (L-2030: 1991-2020); both maps cover only 2000-2009. | idem |
| `era5_pecd/PECDv42_ws_BE_average_of_four_ERA5_grid_cells_2000_2024.txt` | Hourly 100 m wind speed: PECD v4.2 (ERA5-based), mean of the 4 ERA5 cells around the cluster. | Copernicus C3S, Pan-European Climate Database v4.2 |
| `era5_pecd/ERA5_wd_BE_average_of_four_ERA5_grid_cells_2000_2024.txt` | Hourly 100 m wind direction from the mean ERA5 u/v components of the same cells. | Copernicus C3S, ERA5 |
| `era5_pecd/PECDv42_ts_2015_2024.csv` | Hourly, 2015-2024: PECD capacity factors of Belgian solar (`LFS`), onshore wind (`LFW`) and offshore zone BE012_OFF (`LFWO`), and Elia total load (`Load`, MW). | PECD v4.2, Elia |
| `entsoe/Belgian_DAM_prices_2016_2024.csv` | Hourly Belgian day-ahead prices [EUR/MWh], local time (CET/CEST). | ENTSO-E Transparency Platform |
| `elia/elia_{offshore,onshore}_wind_2016_2024.csv`, `elia/elia_solar_2020_2024.csv` | Hourly measured and upscaled production, monitored capacity and load factor, local time (CET/CEST). | Elia Open Data |
| `shapefiles/` | Wind farm layout of the COSMO-CLM L-2024 run, outlines of the existing cluster and the PEZ, plus the EEZ boundaries and land, clipped to the southern North Sea (Fig. 2). | R. Borgers; Flanders Marine Institute EEZ v12 (CC BY 4.0); Natural Earth (public domain) |

Time conventions: ERA5/PECD are in UTC. The Elia and ENTSO-E files are in local time
(CET/CEST), with one row per consecutive hour (also across the clock changes). The code
moves them one row earlier, which puts them on UTC. `preprocessing/README.md` describes how each raw file was made from the
original downloads and model output.

### The COSMO-CLM simulations

The files in `data/raw/cosmo_clm/` come from the climate simulations of the FREEWIND
project by R. Borgers (KU Leuven). `COSMO-CLM_simulation_output.docx` describes these
simulations and where their output can be downloaded. COSMO-CLM was run for the whole
North Sea with a grid spacing of 2.8 km and 10-minute output, forced by the ERA5
reanalysis, with the Fitch wind farm parameterisation. The model setup and its evaluation
are described in Borgers et al. (2024). This study uses three of the runs:

| Run (name in the document) | Wind farms | Installed capacity in the North Sea | Simulated period |
|---|---|---|---|
| NOWF (CONTROL) | none | - | 1991-2020 |
| L-2024 (L_2024) | all wind farms existing in 2024, with turbine properties and capacity density per farm | 25 GW | 2000-2009 |
| L-2030 (L_2030) | the L-2024 farms plus the farms expected to operate before 2030 (Ostend Declaration, 2023), including the PEZ. The added farms use the IEA 15 MW reference turbine. | 91 GW | 1991-2020 |

All COSMO-CLM data in this repository cover 2000-2009, the period simulated in all three
runs. The full model output is available from the public Globus endpoint "KU Leuven
FREEWIND – Big Data Volume" (see the document). The experiment names in the file names of
this repository (`exp_borgers_…`) were renamed; the original directory names are given in
the document.

### `data/intermediate/`

The lookup table (step 1) and the hourly series (step 2). The lookup table has two files.
`…_bins.csv` has one row per bin: speed range, direction bin, number of samples, mean wind
speed and direction, the mean capacity factors of the three runs, and the absolute and
relative losses between them (`av_rel_loss_2430` is the lookup table used in the analysis).
`…_samples.csv` has all COSMO-CLM samples per bin (wind speed, wind direction and the three
capacity factors), which the Monte Carlo bootstrap uses.

---

## Reproducibility

With the Julia environment in `Manifest.toml`, the lookup table, the results tables of the
four PEZ positions and the hourly normalised price and residual load are bit-identical to
the output of the original code behind the paper. The hourly production and wake loss
agree with that output to within a relative difference of 1e-12. The Monte
Carlo analysis uses a fixed random seed (`--seed 20240101`). The run behind the paper was
unseeded, so its confidence intervals agree only to within Monte Carlo noise (for example
SW energy loss [9.430, 9.546] % here against [9.433, 9.548] % in that run).

The figures were compared with the published files. The table gives the plotting library
versions with which each figure is pixel-identical to the published file. Other versions
can give small pixel differences (for Fig. 2 with matplotlib 3.9.1 and cartopy 0.23.0,
about 1 % of the pixels differ).

| Figures | Pixel-identical with |
|---|---|
| 4, 5, S.1, S.2 (Julia) | the versions in `Manifest.toml` (Plots 1.41.1 / GR) |
| 1 | matplotlib 3.10.1 |
| 3, S.5, S.6 | none (see below) |
| S.4, S.7 | matplotlib 3.11.0 |
| 2 | matplotlib 3.4.3 + cartopy 0.18.0 (the paper shows the figure cropped to the map and colour bar) |
| S.3 | none: the published version had its title cropped off by hand after rendering |

The wind roses of Figs. 3, S.5 and S.6 in the paper were made from an earlier version of
the wind-binned statistics (step 4). The roses made here show the same patterns, but in
some bins the values differ slightly (power loss in Fig. 3a,b, normalised and PEZ-adjusted
price in Fig. 3e,f, and the directionally averaged price in Fig. S.5). The values of the
wind frequency (Fig. 3c,d) and the load (Fig. S.6) are the same. In the paper, the two
panels of each figure made here (a and b, c and d, e and f) are shown as separate images,
and an arrow (Fig. 3a) and an axis label (Fig. 3f) were added. All numbers in the paper
(tables, text, Figs. 4 and 5) come from the current analysis.

---

## Licence and data terms

* **Code** (`scripts/`, `src/`, `run_all.sh`, `run_all.ps1`): MIT licence, see `LICENSE`.
* **Data and figures produced for this study** (`data/raw/cosmo_clm/`, the wind farm
  layout and outline shapefiles `data/raw/shapefiles/exp_borgers_*`, `wf2024_selection.*`
  and `wf2030_selection_V2.*`, `data/intermediate/`, `results/` and `figures/`): Creative
  Commons Attribution 4.0 International (CC BY 4.0,
  https://creativecommons.org/licenses/by/4.0/). Please cite the paper when you use them.
  Where these are derived from third-party data, the terms of that data also apply.
* **`COSMO-CLM_simulation_output.docx`**: CC BY 4.0.

Third-party data included in this repository remain subject to their own terms:
Copernicus C3S data (ERA5, PECD) under the Copernicus licence; ENTSO-E Transparency
Platform data and Elia Open Data under their respective terms of use; EEZ boundaries
© Flanders Marine Institute (2023), Maritime Boundaries Geodatabase v12,
doi:10.14284/632, CC BY 4.0; Natural Earth (public domain).
