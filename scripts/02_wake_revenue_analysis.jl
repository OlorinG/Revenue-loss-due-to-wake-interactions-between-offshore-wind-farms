# Step 2 - Revenue and energy loss of the existing Belgian cluster due to the PEZ
#           (Sections 2.1-2.4, Supplementary note 3; results in Figs. 4-5 and Tables 1 and 2).
#
# For one (real or hypothetical) position of the PEZ this script
#   1. loads the hourly PECD wind speed and ERA5 wind direction, PECD capacity factors, Elia
#      data and day-ahead prices,
#   2. bias-corrects the PECD offshore capacity factor with Elia measurements (2022-2024),
#   3. applies the wake-loss lookup table to obtain the capacity factor with the PEZ,
#   4. computes revenue loss, energy loss and value factors for every year and for the full
#      period, for observed, normalized, directionally averaged, fitted and PEZ-adjusted prices,
#   5. optionally runs the Monte Carlo (bootstrap) uncertainty analysis of Supplementary note 3.
#
# Outputs (in --output-dir, default results/):
#   wake_revenue_metrics_<dir>_<cap>MW[_<variant>].csv   results table (rows: metrics, columns:
#                                                        period and price definition)
#   bias_correction_factors.csv                         the Elia correction factors (not written
#                                                        with --no-bias-correction)
#   monte_carlo_<dir>_<cap>MW[_<variant>]_samples.csv   one row per bootstrap sample
#   monte_carlo_<dir>_<cap>MW[_<variant>]_summary.csv   point estimate, bootstrap mean, 95% interval
# and in data/intermediate/:
#   hourly_series_<dir>[_<variant>].csv                 the main hourly series (used by later steps)
# <variant> is empty for the paper settings. The flags --no-bias-correction,
# --negative-revenue-prices and --no-negative-reference-prices add _nobiascorrection,
# _negativerevenueprices and _positivereferenceprices; other options do not change the names.
#
# Examples (run from the repository root):
#   julia --project=. scripts/02_wake_revenue_analysis.jl                         # SW, as in the paper
#   julia --project=. scripts/02_wake_revenue_analysis.jl --pez-direction NW
#   julia --project=. scripts/02_wake_revenue_analysis.jl --pez-capacity 3500 --mc-samples 0
#   julia --project=. scripts/02_wake_revenue_analysis.jl --help

const REPO = normpath(joinpath(@__DIR__, ".."))
include(joinpath(REPO, "src", "julia", "WakeRevenue.jl"))
using .WakeRevenue
using CSV, DataFrames, Dates, Printf, Random, Statistics

const SPEC = [
    Option("pez-direction", "SW", "position of the PEZ relative to the cluster: SW (real), NW, NE or SE"),
    Option("pez-capacity", 3500.0, "PEZ capacity [MW] used for the PEZ-adjusted prices"),
    Option("cluster-capacity", 2262.0, "capacity of the existing Belgian cluster [MW]"),
    Option("years", [2016, 2024], "first and last year of the analysis period"),
    Option("bias-years", [2022, 2024], "first and last year used to calibrate the bias correction"),
    Flag("no-bias-correction", "do not bias-correct the PECD capacity factor with Elia data"),
    Flag("negative-revenue-prices", "keep negative prices in revenue calculations (paper: set to 0)"),
    Flag("no-negative-reference-prices", "also set negative prices to 0 in load/time-averaged prices"),
    Option("dir-bins", [1.0, 5.0], "wind speed [m/s] and direction [deg] bin width for directionally averaged prices"),
    Option("wake-ws-range", [5.0, 20.0], "wind speed range [m/s] in which wake losses are applied"),
    Option("mc-samples", 1000, "number of Monte Carlo samples (0 = skip the Monte Carlo analysis)"),
    Option("seed", 20240101, "random seed for the Monte Carlo analysis"),
    Option("output-dir", joinpath(REPO, "results"), "directory for the results"),
    Option("intermediate-dir", joinpath(REPO, "data", "intermediate"), "directory for the hourly series"),
    Flag("no-hourly-export", "do not write the hourly series"),
]

function main()
    a = parse_cli(SPEC; description="Revenue and energy loss due to the PEZ (step 2 of the pipeline).")
    dir = uppercase(a["pez-direction"])
    cap = a["pez-capacity"]
    C = a["cluster-capacity"]
    fy, ly = a["years"]
    bias = !a["no-bias-correction"]
    println("Wake revenue analysis: PEZ $dir of the cluster, PEZ capacity $(cap) MW, cluster $(C) MW, $fy-$ly")
    println("  bias correction: $(bias ? "yes, calibrated on $(a["bias-years"][1])-$(a["bias-years"][2])" : "no")")

    d = load_inputs(; root=REPO, first_year=fy, last_year=ly, pez_direction=dir, pez_capacity=cap,
                    bias_correction=bias, bias_years=Tuple(a["bias-years"]),
                    negative_revenue=a["negative-revenue-prices"],
                    negative_reference=!a["no-negative-reference-prices"],
                    dir_ws_bin=a["dir-bins"][1], dir_wd_bin=a["dir-bins"][2],
                    wake_ws_range=Tuple(a["wake-ws-range"]))

    mkpath(a["output-dir"])
    variant = (bias ? "" : "_nobiascorrection") * (a["negative-revenue-prices"] ? "_negativerevenueprices" : "") *
              (a["no-negative-reference-prices"] ? "_positivereferenceprices" : "")
    tag = "$(dir)_$(round(Int, cap))MW"

    # ---- results table
    df = results_table(d, C)
    out = joinpath(a["output-dir"], "wake_revenue_metrics_$(tag)$(variant).csv")
    CSV.write(out, df)
    println("  written ", relpath(out, REPO))
    full = df[!, "full period normalized"]
    @printf("  full period (normalized prices): revenue loss %.3f %%, energy loss %.3f %%, VF_wake %.3f, VF_cluster %.3f, RL/EL-1 %.2f %%\n",
            full[1], full[2], full[7], full[8], full[9])
    if d.corr !== nothing
        write_correction_factors(joinpath(a["output-dir"], "bias_correction_factors.csv"), d.corr)
    end

    # ---- hourly series for the figures (Figs. 3, S.4, S.5, S.6, S.7)
    if !a["no-hourly-export"]
        mkpath(a["intermediate-dir"])
        n = length(d.ws)
        hourly = DataFrame(
            time=DateTime(fy, 1, 1) .+ Hour.(0:n-1), year=year_of_hours(fy, ly),
            wind_speed=d.ws, wind_direction=d.wd,
            cf_pecd=d.ucf_pecd, cf_elia=d.elia_cf, cf_without_pez=d.ucf, cf_with_pez=d.ccf, delta_cf=d.Δcf,
            price=d.price, normalized_price=d.norm_price, directionally_averaged_price=d.av_dir_price,
            fitted_price=d.fit_price, pez_adjusted_price=d.PEZ_price,
            load=d.load, residual_load=d.rload, solar=d.solar, onshore_wind=d.on, offshore_wind=d.off)
        out = joinpath(a["intermediate-dir"], "hourly_series_$(dir)$(variant).csv")
        CSV.write(out, hourly)
        println("  written ", relpath(out, REPO))
    end

    # ---- Monte Carlo uncertainty analysis (Supplementary note 3)
    n_mc = a["mc-samples"]
    if n_mc > 0
        println("Monte Carlo analysis with $n_mc samples (seed $(a["seed"]))")
        rng = MersenneTwister(a["seed"])
        mc = monte_carlo(d, C, n_mc, rng)
        CSV.write(joinpath(a["output-dir"], "monte_carlo_$(tag)$(variant)_samples.csv"), mc)
        point = Dict("revenue_loss" => full[1], "energy_loss" => full[2], "VF_wake" => full[7],
                     "VF_cluster" => full[8], "RL_EL" => full[9])
        summary = DataFrame(metric=String[], point_estimate=Float64[], bootstrap_mean=Float64[],
                            q2_5=Float64[], q97_5=Float64[])
        for m in ["energy_loss", "revenue_loss", "VF_wake", "VF_cluster", "RL_EL"]
            q = quantile(mc[!, m], [0.025, 0.975])
            push!(summary, (m, point[m], mean(mc[!, m]), q[1], q[2]))
            @printf("  %-13s %8.3f   bootstrap mean %8.3f   95%% interval [%.3f, %.3f]\n", m, point[m], mean(mc[!, m]), q[1], q[2])
        end
        @printf("  without bias correction: revenue loss %.3f %%, energy loss %.3f %% (bootstrap means)\n",
                mean(mc.revenue_loss_uncorrected), mean(mc.energy_loss_uncorrected))
        out = joinpath(a["output-dir"], "monte_carlo_$(tag)$(variant)_summary.csv")
        CSV.write(out, summary)
        println("  written ", relpath(out, REPO))
    end
end

main()
