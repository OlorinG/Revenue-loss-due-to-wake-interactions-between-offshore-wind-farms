# Step 3 - Figs. 4 and 5 and the t-tests of Section 3.2, from the results tables of step 2.
#
#   Fig. 4a  VF_wake and VF_cluster per year (SW), dashed: full period         -> fig4a_value_factors.png
#   Fig. 4b  revenue and energy loss per year (SW), dashed: full period        -> fig4b_revenue_energy_loss.png
#   Fig. 5a  VF_wake - 1 for the four PEZ positions (box: years, diamond: full period)
#   Fig. 5b  VF_wake - VF_cluster
#   Fig. 5c,d  as a,b with directionally averaged normalized prices
#
# t-tests (printed and written to results/t_tests.csv), once with normalized prices and once
# with directionally averaged normalized prices, on the nine yearly values 2016-2024: VF_cluster
# is compared with 1, and for each PEZ position VF_wake is compared with 1, with VF_cluster
# (same year) and with VF_wake of the other positions (same year): 15 comparisons. VF = 1 means
# a price equal to the energy-averaged (load-weighted) price.
# The tests in the paper are paired (two-sided, alpha = 0.05): t = mean(d) / sqrt(var(d)/n), with
# d the yearly differences and n - 1 degrees of freedom; p_paired is the two-sided p-value.
# A Welch-type statistic is printed as well (no p-value).
#
# Usage:
#   julia --project=. scripts/03_figures_4_5_and_tests.jl
#   julia --project=. scripts/03_figures_4_5_and_tests.jl --pez-capacity 3500 --figure-dir figures

const REPO = normpath(joinpath(@__DIR__, ".."))
include(joinpath(REPO, "src", "julia", "cli.jl"))
using CSV, DataFrames, Distributions, LaTeXStrings, Printf, Statistics
ENV["GKSwstype"] = "100"   # draw off-screen (no plot windows)
using Plots, StatsPlots
gr()

const SPEC = [
    Option("pez-capacity", 3500, "PEZ capacity [MW] in the names of the results tables"),
    Option("years", [2016, 2024], "first and last year"),
    Option("results-dir", joinpath(REPO, "results"), "directory with the results tables of step 2"),
    Option("figure-dir", joinpath(REPO, "figures"), "directory for the figures"),
]

const DIRS = ["SW", "NW", "NE", "SE"]
const COLORS = Dict("SW" => "#F08080", "NW" => "#228B22", "NE" => "#6A5ACD", "SE" => "#D2B48C")
const C_REVENUE, C_ENERGY, C_CLUSTER = "#FF8C00", "#008B8B", "#ADD8E6"
const TICKFZ, LABELFZ, LEGENDFZ = 16, 16, 16

value(df, metric, col) = df[findfirst(==(metric), df.Metric), col]
yearly(df, metric, years, suffix) = [value(df, metric, "$y $suffix") for y in years]

"Welch-type and paired t statistics: (nu, t0, nu_paired, t0_paired)."
function t_tests(ts1, ts2, n)
    var1, var2 = var(ts1), var(ts2)
    ν = (var1 / n + var2 / n)^2 / ((var1 / n)^2 / (n + 1) + (var2 / n)^2 / (n + 1)) - 2
    t0 = (mean(ts1) - mean(ts2)) / sqrt((var1 + var2) / n)
    d = ts1 .- ts2
    return ν, t0, n - 1, mean(d) / sqrt(var(d) / n)
end

two_sided_p(t, ν) = isfinite(t) ? 2 * ccdf(TDist(ν), abs(t)) : NaN

function boxplot_figure(series, full, ylabel_text, path; white_bg=true)
    bg = white_bg ? (; background_color=:white) : (;)
    p = hline([0], color=:black, linewidth=3, linestyle=:solid, label="", tickfontsize=TICKFZ, guidefontsize=LABELFZ,
              legendfontsize=LEGENDFZ, foreground_color_legend=:white; bg...)
    colors = permutedims([COLORS[d] for d in DIRS])
    boxplot!(collect(1:4)', reduce(hcat, series), ylabel="", title="", label="", color=colors, outliers=true)
    scatter!(p, collect(1:4)', permutedims(full), label="", ms=8, marker=:diamond, color=colors)
    plot!(p; xticks=(1:4, [L"\textnormal{SW}", L"\textnormal{NW}", L"\textnormal{NE}", L"\textnormal{SE}"]),
          yticks=(-0.2:0.1:0.3, [L"-0.2", L"-0.1", L"0", L"0.1", L"0.2", L"0.3"]), ylims=(-0.29, 0.34), ylabel=ylabel_text)
    savefig(p, path)
end

function main()
    a = parse_cli(SPEC; description="Figs. 4-5 and t-tests (step 3 of the pipeline).")
    years = a["years"][1]:a["years"][2]
    n = length(years)
    mkpath(a["figure-dir"])
    fig(name) = joinpath(a["figure-dir"], name)
    df = Dict(d => CSV.read(joinpath(a["results-dir"], "wake_revenue_metrics_$(d)_$(a["pez-capacity"])MW.csv"), DataFrame) for d in DIRS)
    sw = df["SW"]
    FP, FPD = "full period normalized", "full period directionally averaged, normalized"

    # ---- t-tests
    rows = DataFrame(prices=String[], comparison=String[], nu_welch=Float64[], t_welch=Float64[],
                     nu_paired=Float64[], t_paired=Float64[], p_paired=Float64[])
    for (suffix, label) in [("normalized", "normalized"), ("directionally averaged, normalized", "directionally averaged, normalized")]
        vf = Dict(d => yearly(df[d], "VF_wake", years, suffix) for d in DIRS)
        vf["en"] = ones(n)                                  # VF of the load-averaged price
        vf["wi"] = yearly(sw, "VF_cluster", years, suffix)  # yearly VF_cluster (same for every PEZ position)
        name = Dict("en" => "VF=1", "wi" => "VF_cluster")
        pairs = [("en", "wi")]
        for d in DIRS
            append!(pairs, [(d, "en"), (d, "wi")])
        end
        append!(pairs, [("SW", "SE"), ("SW", "NW"), ("SW", "NE"), ("NW", "SE"), ("NW", "NE"), ("NE", "SE")])
        println("t-tests, VF_wake with $label prices, $(first(years))-$(last(years)):")
        for (x, y) in pairs
            ν, t0, νd, t0d = t_tests(vf[x], vf[y], n)
            pd = two_sided_p(t0d, νd)
            nx, ny = get(name, x, x), get(name, y, y)
            @printf("  %-10s vs %-10s ν = %.3f, t0 = %.3f, ν_diff = %.3f, t0_diff = %.3f, p_diff = %.2g\n", nx, ny, ν, t0, νd, t0d, pd)
            push!(rows, (label, "$nx vs $ny", ν, t0, νd, t0d, pd))
        end
        for d in DIRS
            println("  VF_wake $d: ", round.(vf[d], digits=4))
        end
    end
    CSV.write(joinpath(a["results-dir"], "t_tests.csv"), rows)

    # ---- Fig. 4b: revenue and energy loss per year (SW)
    xt = (2016:2:2024, [L"2016", L"2018", L"2020", L"2022", L"2024"])
    cost = yearly(sw, "Cost [%]", years, "normalized")
    energy = yearly(sw, "Energy loss [%]", years, "normalized")
    p = plot(years, cost, color=C_REVENUE, label=L"\textnormal{Revenue \ loss}", ylabel=L"\textnormal{Loss \ [\%]}", xlabel="",
             title="", legend=:bottomright, lw=3, tickfontsize=TICKFZ, guidefontsize=LABELFZ, legendfontsize=LEGENDFZ,
             foreground_color_legend=:white, xticks=xt, yticks=(7:1:11, [L"7", L"8", L"9", L"10", L"11"]), background_color=:white)
    scatter!(p, years, cost, color=C_REVENUE, markerstrokewidth=0, ms=5, label="")
    plot!(p, years, energy, color=C_ENERGY, label=L"\textnormal{Energy \ loss}", lw=3)
    scatter!(p, years, energy, color=C_ENERGY, label="", ms=5, markerstrokewidth=0)
    hline!(p, [value(sw, "Cost [%]", FP)], color=C_REVENUE, linewidth=3, linestyle=:dash, label="")
    hline!(p, [value(sw, "Energy loss [%]", FP)], color=C_ENERGY, linewidth=3, linestyle=:dash, label="")
    savefig(p, fig("fig4b_revenue_energy_loss.png"))

    # ---- Fig. 4a: value factors per year (SW)
    wa = yearly(sw, "VF_wake", years, "normalized")
    wi = yearly(sw, "VF_cluster", years, "normalized")
    p = plot(years, [wa wi], color=[COLORS["SW"] C_CLUSTER], label=[L"\textnormal{VF_{wake}}" L"\textnormal{VF_{cluster}}"],
             ylabel=L"\textnormal{Value \ factor [-]}", xlabel="", title="", legend=:bottomleft, lw=3, tickfontsize=TICKFZ,
             guidefontsize=LABELFZ, legendfontsize=LEGENDFZ, foreground_color_legend=:white, xticks=xt,
             yticks=(0.8:0.05:0.95, [L"0.8", L"0.85", L"0.9", L"0.95"]), background_color=:white)
    scatter!(p, years, [wa wi], color=[COLORS["SW"] C_CLUSTER], markerstrokewidth=0, ms=5, label=["" ""])
    hline!(p, [value(sw, "VF_wake", FP)], color=COLORS["SW"], linewidth=3, linestyle=:dash, label="")
    hline!(p, [value(sw, "VF_cluster", FP)], color=C_CLUSTER, linewidth=3, linestyle=:dash, label="")
    savefig(p, fig("fig4a_value_factors.png"))

    # ---- Fig. 5: distributions over the years of the value factor differences
    for (suffix, fullcol, tag, white_bg) in [("normalized", FP, "", true), ("directionally averaged, normalized", FPD, "_directionally_averaged", false)]
        p_en = yearly(sw, "Energy averaged price [€/MWh]", years, suffix)
        p_wi = yearly(sw, "Wind averaged price [€/MWh]", years, suffix)
        f_en = value(sw, "Energy averaged price [€/MWh]", fullcol)
        f_wi = value(sw, "Wind averaged price [€/MWh]", fullcol)
        p_wa = Dict(d => yearly(df[d], "Wake averaged price [€/MWh]", years, suffix) for d in DIRS)
        f_wa = Dict(d => value(df[d], "Wake averaged price [€/MWh]", fullcol) for d in DIRS)
        boxplot_figure([p_wa[d] ./ p_en .- 1 for d in DIRS], [f_wa[d] / f_en - 1 for d in DIRS],
                       L"\textnormal{VF_{wake}-1}", fig("fig5$(tag == "" ? "a" : "c")_vf_wake_minus_1$(tag).png"); white_bg)
        boxplot_figure([p_wa[d] ./ p_en .- p_wi ./ p_en for d in DIRS], [f_wa[d] / f_en - f_wi / f_en for d in DIRS],
                       L"\textnormal{VF_{wake}-VF_{cluster}}", fig("fig5$(tag == "" ? "b" : "d")_vf_wake_minus_vf_cluster$(tag).png"); white_bg)
    end
    println("Figures 4 and 5 written to ", relpath(a["figure-dir"], REPO))
end

main()
