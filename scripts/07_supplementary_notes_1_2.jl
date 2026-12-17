# Step 7 - Supplementary note 1 (Fig. S.1) and Supplementary note 2 (statistics and Fig. S.2).
#
#   Fig. S.1  schematic of the energy lost in the market merit order due to wakes
#             (no data; figures/figS1_missing_energy.png)
#   Note 2    comparison of the offshore capacity factor of PECD v4.2 and of the COSMO-CLM
#             lookup table (2024 layout) with Elia measurements, 2022-2024 (hours with Elia
#             data): mean, bias, correlation and Perkins skill score (PSS, 10 bins)
#   Fig. S.2  histogram of the Elia and the uncorrected PECD capacity factors, 2022-2024
#             (figures/figS2_capacity_factor_distributions.png)
#
# Usage:
#   julia --project=. scripts/07_supplementary_notes_1_2.jl                         # Figs. S.1 and S.2 and statistics, uncorrected PECD
#   julia --project=. scripts/07_supplementary_notes_1_2.jl --bias-corrected-pecd   # statistics only, bias-corrected PECD

const REPO = normpath(joinpath(@__DIR__, ".."))
include(joinpath(REPO, "src", "julia", "WakeRevenue.jl"))
using .WakeRevenue
ENV["GKSwstype"] = "100"   # draw off-screen (no plot windows)
using CSV, DataFrames, LaTeXStrings, Printf, Statistics, StatsBase
using Plots, Plots.PlotMeasures
gr()

const SPEC = [
    Option("years", [2022, 2024], "comparison period (first and last year)"),
    Flag("bias-corrected-pecd", "compare the bias-corrected instead of the uncorrected PECD capacity factor (statistics only)"),
    Option("cosmo-cf-2024", joinpath(REPO, "data", "raw", "cosmo_clm", "borgers_2024_cf_BE_2000_2009.txt"),
           "COSMO-CLM 10-min capacity factor, 2024 layout, 2000-2009"),
    Option("figure-dir", joinpath(REPO, "figures"), "directory for the figures"),
    Option("results-dir", joinpath(REPO, "results"), "directory for the statistics table"),
]

"Perkins skill score: overlap of the two empirical distributions on `nbins` common bins."
function perkins_skill_score(a, b, nbins)
    edges = collect(range(min(minimum(a), minimum(b)), max(maximum(a), maximum(b)); length=nbins + 1))
    ha = StatsBase.fit(Histogram, a, edges)
    hb = StatsBase.fit(Histogram, b, edges)
    return sum(min.(ha.weights / sum(ha.weights), hb.weights / sum(hb.weights)))
end

function figure_S1(path)
    fz = 16
    f(x) = 0.5 * x^2 + 0.5 * x          # stylised merit order curve
    x, xb, x_miss = 0:0.01:1, 0.05:0.1:0.95, 0.65:0.1:0.75
    pl = plot(x, f.(x), lw=3, color=:blue, guidefontsize=fz, legendfontsize=fz, label="", top_margin=10mm,
              bottom_margin=5mm, right_margin=30mm)
    bar!(pl, xb, f.(xb), alpha=0.1, color=:blue, label="", bar_width=0.1)
    vline!(pl, [0.65], lw=3, color=:blue, label="")       # load L_t
    vline!(pl, [0.75], lw=3, color=:red, label="")        # load + wake loss
    plot!(pl, [0.65 0.75]', [0.1 0.1]', lw=3, color=:red, arrow=true, label="")
    plot!(pl, x_miss, f.(x_miss), fillrange=0, color=:red, label="", alpha=0.3)
    xlims!(pl, 0, 1)
    ylims!(pl, 0, 1)
    xticks!(pl, [0.65], [L"\textnormal{L_t}"], tickfontsize=fz)
    annotate!(pl, 0.7, 0.16, L"\textnormal{\Delta P_t}", textcolor=:black, fontsize=fz)
    plot!(pl, x_miss, f.(x_miss), fillrange=f.(0.65), lw=3, color=:red, label="", fillstyle=:\)
    plot!(pl, [0 0.65]', [f(0.65) f(0.65)]', lw=3, color=:blue, ls=:dash, label="")
    yticks!(pl, [f(0.65)], [L"\textnormal{p_t}"], tickfontsize=fz)
    annotate!(pl, 0.1, 1.05, L"\textnormal{Price \ \ [€/MWh]}", fontsize=fz)
    annotate!(pl, 1, -0.10, L"\textnormal{Energy \ \ [MWh]}", fontsize=fz)
    savefig(pl, path)
end

function main()
    a = parse_cli(SPEC; description="Supplementary notes 1 and 2 (step 7 of the pipeline).")
    mkpath(a["figure-dir"]); mkpath(a["results-dir"])
    if !a["bias-corrected-pecd"]   # with --bias-corrected-pecd only the statistics are made
        figure_S1(joinpath(a["figure-dir"], "figS1_missing_energy.png"))
        println("Fig. S.1 done")
    end

    # hourly data 2016-2024; the bias correction only matters with --bias-corrected-pecd
    d = load_inputs(; root=REPO, bias_correction=a["bias-corrected-pecd"], verbose=false)
    rng = year_range(d.first_year, a["years"][1], a["years"][2])
    # capacity factor according to the lookup table (2024 layout, bin mean; 0.95 outside the table)
    lt = d.lookup_table
    cf_lut = [b == 0 ? 0.95 : lt.av_CF_2024[b] for b in d.bin_index]

    ok = .!ismissing.(d.elia_cf[rng])
    elia = float.(d.elia_cf[rng][ok])
    pecd = float.(d.ucf[rng][ok])
    lut = float.(cf_lut[rng][ok])
    cosmo24 = CSV.read(a["cosmo-cf-2024"], DataFrame; header=false)[:, 1]

    stats = DataFrame(statistic=String[], value=Float64[])
    for (name, v) in [("hours compared", length(elia)), ("mean CF Elia", mean(elia)), ("mean CF PECD", mean(pecd)),
                      ("mean CF lookup table", mean(lut)), ("bias PECD (PECD - Elia)", -mean(elia - pecd)),
                      ("bias lookup table (LUT - Elia)", -mean(elia - lut)),
                      ("bias raw COSMO-CLM 2000-2009 (COSMO - Elia)", mean(cosmo24) - mean(elia)),
                      ("correlation Elia-PECD", cor(elia, pecd)), ("correlation Elia-lookup table", cor(elia, lut)),
                      ("PSS Elia-PECD", perkins_skill_score(elia, pecd, 10)),
                      ("PSS Elia-lookup table", perkins_skill_score(elia, lut, 10))]
        push!(stats, (name, v))
        @printf("  %-45s %.4f\n", name, v)
    end
    tag = a["bias-corrected-pecd"] ? "_bias_corrected_pecd" : ""
    CSV.write(joinpath(a["results-dir"], "supplementary_note_2_statistics$(tag).csv"), stats)
    a["bias-corrected-pecd"] && return   # Fig. S.2 in the paper shows the uncorrected PECD

    tickfz, labelfz, legendfz = 12, 16, 16
    xt = (0:0.25:1, [L"0.0", L"0.25", L"0.5", L"0.75", L"1.0"])
    hg = stephist([elia, pecd], bins=0:0.05:1, xlabel=L"\textnormal{CF \ [-]}", ylabel=L"\textnormal{Frequency}",
                  label=[L"\textnormal{Elia}" L"\textnormal{PECD}"], lw=4, color=[:orange "#483D8B"], tickfontsize=tickfz,
                  guidefontsize=labelfz, titlefontsize=16, legendfontsize=legendfz, foreground_color_legend=:transparent)
    xticks!(xt...)
    yticks!([0, 1000, 2000, 3000, 4000, 5000, 6000], [L"0", L"1000", L"2000", L"3000", L"4000", L"5000", L"6000"])
    savefig(hg, joinpath(a["figure-dir"], "figS2_capacity_factor_distributions.png"))
    println("Fig. S.2 done")
end

main()
