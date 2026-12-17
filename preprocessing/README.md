# Preprocessing

This folder documents how the files in `data/raw/` were made. They are not needed to
reproduce the paper. Every input file is already in `data/raw/`, and the pipeline in
`scripts/` starts from there. The original climate model output and downloads are not included.

## Map layers → `data/raw/shapefiles/`

`eez_v12_southern_north_sea.*` and `ne_10m_land_southern_north_sea.*` are the global
Flanders Marine Institute EEZ v12 (doi:10.14284/632) and Natural Earth 1:10m land
shapefiles, clipped to the box 1°W-7°E, 49°N-54°N. This box is much larger than the map
in Fig. 2.

## COSMO-CLM (10-minute, 2000-2009) → `data/raw/cosmo_clm/`

The simulations are described in `COSMO-CLM_simulation_output.docx` (in the repository
root), in Borgers et al. (2024, 2025) and in "The COSMO-CLM simulations" in the main
README. Three runs are used: **NOWF** (no wind farms; called CONTROL in the document),
**L-2024** (the wind farms existing in 2024) and **L-2030** (the 2030 layout, which
includes the Princess Elisabeth Zone, PEZ). Only 2000-2009 is used, the period simulated
in all three runs. The text files below were computed from the model output with
post-processing scripts; they are not among the output products listed in the document.
The maps were made from the postprocessed 10-minute wind speed at 110 m (`out04/timeseries/`
in Table 2 of the document).

| File | How it was made |
|---|---|
| `borgers_NOWF_ws_{BE,PEZ}_hub_averaged_over_cells_2000_2009.txt` | NOWF run: wind speed at turbine nacelle height in every grid cell of the existing Belgian cluster (`BE`, 24 cells, nacelle heights 71-109 m from the L-2024 layout) or of the PEZ (40 cells, 150 m from the L-2030 layout). It is interpolated with a power law between the two model levels around the nacelle height (77.6, 104.7, 135.1, 169.1, 207.3 m). Below the lowest level a fixed shear exponent of 0.07 is used. The result is the plain mean over the cells. |
| `borgers_NOWF_wd_BE_hub_averaged_over_cells_2000_2009.txt` | NOWF run: wind direction at the mean nacelle height of the 24 cluster cells (97.1 m). In each cluster cell the u and v components are interpolated linearly between the two model levels around that height. They are then averaged over the cells, and the direction is taken from the mean (u, v) vector. |
| `borgers_NOWF_cf_BE_2000_2009.txt` | NOWF run: capacity factor of the existing cluster. In each cell the power is ½ρπr²·C<sub>p</sub>(v)·v³ per turbine (ρ = 1.225 kg/m³), using the turbine C<sub>p</sub> curves and the nacelle-height wind speed, times the turbine density and the cell area of the L-2024 layout. The maximum power of a cell is the peak of the same C<sub>p</sub>-based power curve times the number of turbines. Capacity factor = total power over the cluster cells / total maximum power. |
| `borgers_{2024,2030}_cf_BE_2000_2009.txt` | L-2024 and L-2030 runs: the same C<sub>p</sub>-based power calculation as for NOWF, done after the simulation on the hub-height wind speed simulated in each wind farm run, so it includes the wakes from the wind farm parameterisation. It uses that run's own layout. The result is limited to the cells of the existing cluster. Capacity factor = total power / total maximum power. |
| `maps/WF_BE_disturbed_mws_*.nc` | Each map is the 110 m wind speed of the L-2024 or L-2030 run, averaged over only those 10-minute steps of 2000-2009 when the NOWF wind direction at the existing Belgian cluster is between 240° and 260°. The years in the file names (`2000-2009`, `1991-2020`) are the simulated period of each run; both maps cover only 2000-2009. |

## ERA5 / PECD (hourly, 2000-2024) → `data/raw/era5_pecd/`

* The PECD v4.2 100 m wind speed and the ERA5 100 m u/v wind components were downloaded
  from the Copernicus Climate Data Store.
* Both were averaged over the four ERA5 grid cells around the existing cluster
  (51.50/51.75 N, 2.75/3.00 E): for the speed, the mean of the PECD wind speed; for the
  direction, the direction of the mean u and v vector. The yearly files were concatenated
  into `PECDv42_ws_BE_average_of_four_ERA5_grid_cells_2000_2024.txt` and
  `ERA5_wd_BE_average_of_four_ERA5_grid_cells_2000_2024.txt`.
* `PECDv42_ts_2015_2024.csv` combines hourly PECD v4.2 capacity factors (2015-2024) with the
  Elia load. Columns:
  * `LFS` and `LFW`: solar and onshore wind capacity factor of Belgium, the unweighted mean
    of PECD zones BE01, BE02 and BE03.
  * `LFWO`: offshore wind capacity factor of PECD zone BE012_OFF. This is the only Belgian
    offshore zone with data. The values are as published, without the bias correction.
  * `Load`: Elia "Total Load" [MW]. This is the 15-minute value on the hour, not an hourly
    mean. The series is moved one row (one hour) earlier to go from CET to UTC, and the
    last value is repeated. This gives the right UTC hour except at the 10 autumn
    clock changes: in the repeated 02:00-03:00 hour, Elia's file alternates the quarter-hours
    of the summer-time (+02:00) and winter-time (+01:00) copies, so in each of those years 2 hours hold a value from 30 or 60 minutes
    later (20 of 87,672 hours).

## Elia and ENTSO-E (hourly, 2016-2024) → `data/raw/elia/`, `data/raw/entsoe/`

* Offshore wind: the Elia Open Data file (one row per 15-minute step) was put in
  chronological order and reduced to hourly values by keeping every fourth record (on the
  hour). The same 912 hours as for onshore wind (see below) were inserted as missing
  values, with a monitored capacity of 877.2 MW. The monitored capacity was also filled in
  22 other hours where the file has none.
* Onshore wind: the Elia Open Data file has four rows per 15-minute time step, one each for
  Flanders and Wallonia, Elia-grid and DSO-grid connected. The file was put in
  chronological order, the four rows were summed into a Belgian total, and every fourth
  15-minute value (on the hour) was kept. The 912 hours missing from the file
  (6-30 Nov 2017, 19-28 Feb 2018, 28-30 Apr 2018) were inserted as missing values, and gaps in the
  monitored capacity were filled with fixed values set by hand. The load factor was then recomputed
  as "Measured & Upscaled" / "Monitored capacity".
* Solar (2020-2024): the Elia Open Data file (one row per 15-minute step for Belgium) was
  put in chronological order and every fourth record (on the hour) was kept. The load
  factor was recomputed as "Measured & Upscaled" / "Monitored capacity" (the original
  column is a rounded percentage).
* The analysis uses the "Monitored capacity" column of all three files, to scale the PECD
  capacity factors to production for the residual load (for solar before 2020, which the
  file does not cover, a fixed 3000 MW is assumed). It also uses the offshore
  "Load factor" for the bias correction and Supplementary note 2.
* The ENTSO-E day-ahead prices for Belgium were downloaded from the ENTSO-E Transparency
  Platform.
