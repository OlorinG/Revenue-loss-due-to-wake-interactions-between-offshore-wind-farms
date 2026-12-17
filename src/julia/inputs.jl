# Load and prepare all hourly input series (Sections 2.1-2.4 of the paper).
#
# Everything is put on one hourly axis from 1 January `first_year` 00:00 to 31 December
# `last_year` 23:00 (2016-2024 in the paper, 78 912 hours).
#
# NOTE ON EXACT REPRODUCIBILITY: the order of floating point operations below is chosen so
# that the results are bit-identical to those reported in the paper. Some steps therefore
# look more convoluted than necessary.

"""
Default locations of the input files, relative to the repository root.
"""
const DEFAULT_PATHS = Dict(
    "ws"        => joinpath("data", "raw", "era5_pecd", "PECDv42_ws_BE_average_of_four_ERA5_grid_cells_2000_2024.txt"),
    "wd"        => joinpath("data", "raw", "era5_pecd", "ERA5_wd_BE_average_of_four_ERA5_grid_cells_2000_2024.txt"),
    "pecd"      => joinpath("data", "raw", "era5_pecd", "PECDv42_ts_2015_2024.csv"),
    "price"     => joinpath("data", "raw", "entsoe", "Belgian_DAM_prices_2016_2024.csv"),
    "solar"     => joinpath("data", "raw", "elia", "elia_solar_2020_2024.csv"),
    "onshore"   => joinpath("data", "raw", "elia", "elia_onshore_wind_2016_2024.csv"),
    "offshore"  => joinpath("data", "raw", "elia", "elia_offshore_wind_2016_2024.csv"),
    "lut_bins"    => joinpath("data", "intermediate", "lookup_table_n500_wd5_bins.csv"),
    "lut_samples" => joinpath("data", "intermediate", "lookup_table_n500_wd5_samples.csv"),
)

# First calendar year contained in each input file (all files start on 1 January).
const FILE_START_YEAR = Dict("ws" => 2000, "wd" => 2000, "pecd" => 2015, "price" => 2016,
                             "solar" => 2020, "onshore" => 2016, "offshore" => 2016)

# Solar capacity [MW] assumed before the Elia solar file starts (2020).
const SOLAR_CAPACITY_BEFORE_2020 = 3000.0

"""
    read_shifted_column(path, column, start_year, first_year, last_year)

Read one column of an Elia (or ENTSO-E) file and put it on the hourly axis. These files
are in local time (CET/CEST) with one row per consecutive hour, starting at 00:00 CET on
1 January (23:00 UTC the day before). Dropping the first record and repeating the last one
therefore puts the series on UTC, like the ERA5/PECD series.
"""
function read_shifted_column(path, column, start_year, first_year, last_year)
    df = CSV.read(path, DataFrame)
    select!(df, column)
    df = df[2:end, :]
    push!(df, df[end, :])
    return df[year_range(start_year, first_year, last_year), 1]
end

"""
    directionally_averaged_price(price, ws, wd, ws_bw, wd_bw; skip=:bin_mean)

Remove the dependence of `price` on wind direction while keeping its dependence on wind
speed (Supplementary note 5, equation (11), with `price` = the normalized price p'):

    p''[t] = p'[t] * mean(p' | ws bin of t) / mean(p' | ws bin and wd bin of t)

with wind speed bins of `ws_bw` m/s and direction bins of `wd_bw` degrees. Hours for which
the denominator (`skip=:bin_mean`) or the price itself (`skip=:price`) is zero are left
unchanged.
"""
function directionally_averaged_price(price, ws, wd, ws_bw, wd_bw; skip=:bin_mean)
    p = copy(price)
    ws_bins = floor.(ws / ws_bw) * ws_bw
    wd_bins = floor.(wd / wd_bw) * wd_bw
    # mean over hours in the same wind speed bin, and in the same (speed, direction) bin.
    # Indices are kept in time order, so the means are identical to evaluating
    # mean(p[ws_bins .== ws_bins[i]]) for every hour.
    speed_groups = Dict{Float64,Vector{Int}}()
    bin_groups = Dict{Tuple{Float64,Float64},Vector{Int}}()
    for i in eachindex(p)
        push!(get!(speed_groups, ws_bins[i], Int[]), i)
        push!(get!(bin_groups, (ws_bins[i], wd_bins[i]), Int[]), i)
    end
    speed_mean = Dict(k => mean(p[v]) for (k, v) in speed_groups)
    bin_mean = Dict(k => mean(p[v]) for (k, v) in bin_groups)
    for i in eachindex(p)
        dir_av = speed_mean[ws_bins[i]]
        bin_av = bin_mean[(ws_bins[i], wd_bins[i])]
        test = skip == :price ? p[i] : bin_av
        if !iszero(test)
            p[i] = p[i] * dir_av / bin_av
        end
    end
    return p
end

"""
    normalized_price(price, first_year, last_year)

Divide every price by the mean price over a centred one-year window (+-182 days) to remove
the effect of inflation, fuel prices and the 2022 energy crisis (Section 2.2). In the first
and last half year, the mean over the first and last calendar year is used instead.
"""
function normalized_price(price, fy, ly)
    norm_price = similar(price)
    first_year_end = last_hour(fy, fy, 12, 31)
    last_year_rng = first_hour(fy, ly, 1, 1):last_hour(fy, ly, 12, 31)
    for i in eachindex(price)
        if i < first_year_end / 2
            norm_price[i] = price[i] / mean(price[1:first_year_end])
        elseif i > (first(last_year_rng) + last(last_year_rng)) / 2
            norm_price[i] = price[i] / mean(price[last_year_rng])
        else
            norm_price[i] = price[i] / mean(price[i-182*24:i+182*24])
        end
    end
    return norm_price
end

"""
    load_inputs(; kwargs...)

Load all inputs and construct the hourly series used in the analysis. Keyword arguments:

  * `paths`               Dict with file locations (see `DEFAULT_PATHS`), relative to `root`
  * `root`                repository root
  * `first_year`, `last_year`   analysis period (paper: 2016, 2024)
  * `pez_direction`       "SW" (real position), "NW", "NE" or "SE" (Section 2.3)
  * `pez_capacity`        PEZ capacity [MW] for the PEZ-adjusted prices (default 3500, as in the paper)
  * `bias_correction`     apply the Elia-based bias correction (paper: true)
  * `bias_years`          calibration period of the bias correction (paper: 2022-2024)
  * `negative_revenue`    allow negative prices in revenue calculations (paper: false)
  * `negative_reference`  allow negative prices in energy/time averaged prices (paper: true)
  * `dir_ws_bin`, `dir_wd_bin`  bins for the directionally averaged price (paper: 1 m/s, 5 deg)
  * `wake_ws_range`       wind speeds for which wakes are applied (paper: 5-20 m/s)

Returns a NamedTuple with the hourly series and the objects needed for the Monte Carlo
analysis.
"""
function load_inputs(; paths=DEFAULT_PATHS, root=".", first_year=2016, last_year=2024,
                     pez_direction="SW", pez_capacity=3500.0, bias_correction=true,
                     bias_years=(2022, 2024), negative_revenue=false, negative_reference=true,
                     dir_ws_bin=1.0, dir_wd_bin=5.0, wake_ws_range=(5.0, 20.0), verbose=true)
    fy, ly = first_year, last_year
    P(k) = joinpath(root, paths[k])
    rng(k) = year_range(FILE_START_YEAR[k], fy, ly)
    haskey(WAKE_SECTORS, pez_direction) || error("unknown PEZ direction $pez_direction (use SW, NW, NE or SE)")

    # --- weather: 100 m wind speed (PECD v4.2, ERA5-based) and ERA5 100 m wind direction,
    #     both averaged over 4 ERA5 grid cells at the existing cluster
    ws = CSV.read(P("ws"), DataFrame)[rng("ws"), "ws"]
    wd = CSV.read(P("wd"), DataFrame)[rng("wd"), "wd"]

    # --- installed capacities [MW] from Elia
    on_cap = read_shifted_column(P("onshore"), "Monitored capacity", FILE_START_YEAR["onshore"], fy, ly)
    solar_cap = read_shifted_column(P("solar"), "Monitored capacity", FILE_START_YEAR["solar"], max(fy, 2020), ly)
    solar_cap = vcat(ones(length(on_cap) - length(solar_cap)) * SOLAR_CAPACITY_BEFORE_2020, solar_cap)
    off_cap = read_shifted_column(P("offshore"), "Monitored capacity", FILE_START_YEAR["offshore"], fy, ly)

    # --- PECD v4.2 capacity factors (solar, onshore, offshore) and Elia total load
    #     (the load was already shifted from CET to UTC when this file was built)
    pecd = CSV.read(P("pecd"), DataFrame)
    scf = pecd[rng("pecd"), "LFS"]
    ocf = pecd[rng("pecd"), "LFW"]
    load = pecd[rng("pecd"), "Load"]
    ucf = pecd[rng("pecd"), "LFWO"]          # offshore CF of the existing cluster (no PEZ)

    # --- Belgian day-ahead prices [EUR/MWh] (ENTSO-E)
    price = read_shifted_column(P("price"), "Day-ahead Price (EUR/MWh)", FILE_START_YEAR["price"], fy, ly)

    # --- measured offshore capacity factor (Elia), with missing values
    elia_cf = read_shifted_column(P("offshore"), "Load factor", FILE_START_YEAR["offshore"], fy, ly)

    # --- lookup table, rotated for hypothetical PEZ positions
    lt = read_lookup_table(P("lut_bins"), P("lut_samples"))
    lt = rotate(lt, ROTATIONS[pez_direction])
    bin_index = assign_bins(lt, ws, wd)
    sector = WAKE_SECTORS[pez_direction]
    verbose && println("  $(count(==(0), bin_index)) of $(length(ws)) hours fall outside the lookup table")

    ucf_pecd = copy(ucf)       # uncorrected PECD capacity factor

    # --- bias correction with Elia data over the calibration period
    cal = year_range(fy, bias_years[1], bias_years[2])
    ok = .!ismissing.(elia_cf[cal])
    cal_ws, cal_wd, cal_cf, cal_elia = ws[cal][ok], wd[cal][ok], ucf[cal][ok], elia_cf[cal][ok]
    corr = bias_correction ? correction_factors(cal_ws, cal_wd, cal_cf, cal_elia; verbose=verbose) : nothing

    # --- capacity factor without (ucf) and with (ccf) the PEZ, equation (1)
    ccf, ucf = apply_lookup_table(ucf_pecd, ws, wd, lt, bin_index, corr, sector; ws_range=wake_ws_range)
    Δcf = ucf - ccf

    # --- residual load [MW]: load minus solar, onshore and offshore wind production
    solar = scf .* solar_cap
    on = ocf .* on_cap
    off = ucf .* off_cap
    rload = load - solar - on - off

    # --- prices
    if !negative_reference
        price = max.(price, 0)
    end
    norm_price = normalized_price(price, fy, ly)
    capped_price = negative_revenue ? copy(price) : max.(price, 0)
    capped_norm_price = negative_revenue ? copy(norm_price) : max.(norm_price, 0)
    av_dir_price = directionally_averaged_price(norm_price, ws, wd, dir_ws_bin, dir_wd_bin; skip=:price)

    # --- fitted and PEZ-adjusted prices: linear fit of normalized price on residual load,
    #     evaluated at the residual load without and with the PEZ production (Section 2.4)
    p = Polynomials.fit(rload, norm_price, 1)
    fit_price = p.(rload)
    PEZ_price = p.(rload - ucf .* pez_capacity)
    if !negative_reference
        fit_price = max.(fit_price, 0)
        PEZ_price = max.(PEZ_price, 0)
    end

    return (; first_year=fy, last_year=ly, pez_direction, pez_capacity, ws, wd, ucf, ccf, Δcf,
            ucf_pecd, elia_cf, scf, ocf, load, solar, on, off, solar_cap, on_cap, off_cap, rload,
            price, norm_price, capped_price, capped_norm_price, av_dir_price, fit_price, PEZ_price,
            lookup_table=lt, bin_index, sector, corr, cal_ws, cal_wd, cal_cf, cal_elia,
            negative_revenue, negative_reference, dir_ws_bin, dir_wd_bin, wake_ws_range)
end
