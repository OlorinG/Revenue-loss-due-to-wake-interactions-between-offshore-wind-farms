# Revenue loss, energy loss and value factors (Section 2.2 of the paper).
#
# Notation (per hour t, over a period T):
#   P_ref[t] = ucf[t] * C    production of the existing cluster without the PEZ [MW]
#   P_PEZ[t] = ccf[t] * C    production of the existing cluster with the PEZ    [MW]
#   p[t]                     price used for revenues
#
#   revenue loss  RL = 1 - sum(P_PEZ p) / sum(P_ref p)                 (row "Cost [%]")
#   energy loss   EL = 1 - sum(P_PEZ)   / sum(P_ref)                   (row "Energy loss [%]")
#   wake-averaged price     p_wake    = sum((ucf - ccf) p) / sum(ucf - ccf)  (row "Wake averaged price")
#   cluster-averaged price  p_cluster = sum(ucf p)         / sum(ucf)        (row "Wind averaged price")
#   load-averaged price     p_load    = sum(load p)        / sum(load)       (row "Energy averaged price")
#   time-averaged price     p_time    = mean(p)                              (row "Time averaged price")
#   VF_wake = p_wake / p_load,  VF_cluster = p_cluster / p_load
#   RL/EL (reported as a percentage difference) = (RL / EL - 1) * 100
#   p_load and p_time use a separate reference price in which negative prices are kept (paper
#   settings); p is capped at zero (see `metrics` and `results_table`).

"Names of the rows of the results table, in order."
const METRIC_NAMES = ["Cost [%]", "Energy loss [%]", "Wake averaged price [€/MWh]", "Wind averaged price [€/MWh]",
                      "Energy averaged price [€/MWh]", "Time averaged price [€/MWh]", "VF_wake", "VF_cluster", "RL/EL"]

revenue(ts, price, rng) = dot(ts[rng], price[rng])
relative_energy_loss(ts1, ts2, rng) = 1 - sum(ts2[rng]) / sum(ts1[rng])
relative_revenue_loss(ts1, ts2, price, rng) = 1 - revenue(ts2, price, rng) / revenue(ts1, price, rng)
time_averaged_price(price, rng) = mean(price[rng])
weighted_price(weights, price, rng) = dot(price[rng], weights[rng]) / sum(weights[rng])

"""
    metrics(ucf, ccf, load, p_rev, p_ref, rng, capacity)

Vector with the values of `METRIC_NAMES` over hours `rng`. `p_rev` is the price used for the
revenues and the wake-/cluster-averaged prices (negative prices set to zero in the paper),
`p_ref` the price used for the load- and time-averaged prices (negative prices kept).
"""
function metrics(ucf, ccf, load, p_rev, p_ref, rng, capacity)
    rl = relative_revenue_loss(ucf * capacity, ccf * capacity, p_rev, rng)
    el = relative_energy_loss(ucf * capacity, ccf * capacity, rng)
    p_time = time_averaged_price(p_ref, rng)
    p_load = weighted_price(load, p_ref, rng)
    p_cluster = weighted_price(ucf, p_rev, rng)
    p_wake = weighted_price(ucf .- ccf, p_rev, rng)
    return [rl * 100, el * 100, p_wake, p_cluster, p_load, p_time, p_wake / p_load, p_cluster / p_load, (rl / el - 1) * 100]
end

cap_negative(p, allow_negative) = allow_negative ? p : max.(p, 0)

"""
    linear_price_model(x, y)

Least-squares line y = a + b x (Polynomials.fit).
"""
linear_price_model(x, y) = Polynomials.fit(x, y, 1)

"""
    results_table(d, cluster_capacity)

Compute all metrics for every year and for the full period, for the different price
definitions of Section 2.2, from the output `d` of `load_inputs`. The returned DataFrame has
one row per metric and one column per (period, price definition):

  "<year>"                                  observed price
  "<year> normalized"                       normalized price (main results, Fig. 4)
  "<year> directionally averaged"           observed price, direction dependence removed
  "<year> directionally averaged, normalized"  (Fig. 5c,d)
  "<year> fitted"                           price predicted from residual load
  "<year> fitted normalized"
  "<year> PEZ adj"                          predicted price with PEZ production added
  "<year> PEZ adj normalized"
  "full period normalized", "full period directionally averaged, normalized",
  "full period fitted normalized", "full period PEZ adj normalized"

In every column, negative prices are set to zero in the revenues and in the wake- and
cluster-averaged prices (unless `negative_revenue`), and kept in the load- and time-averaged
prices (unless `!negative_reference`). For the directionally averaged columns, the revenue
price is the directionally averaged capped price (cap first, then average).
"""
function results_table(d, C)
    fy, ly = d.first_year, d.last_year
    ucf, ccf, load, rload = d.ucf, d.ccf, d.load, d.rload
    neg, negref = d.negative_revenue, d.negative_reference
    df = DataFrame("Metric" => METRIC_NAMES)

    # Price predicted by a linear fit on residual load over `rng`, evaluated at the residual load
    # without (fitted) or with (PEZ adj) the PEZ production; returns (p_ref, p_rev).
    function predicted(price, rng; with_pez)
        p = linear_price_model(rload[rng], price[rng])
        q = with_pez ? p.(rload - ucf .* d.pez_capacity) : p.(rload)
        negref || (q = max.(q, 0))
        return q, cap_negative(q, neg)
    end

    # Directionally averaged price over `rng` (bins computed from the hours in `rng` only);
    # returns (p_ref, p_rev). For the revenue price, negative prices are set to zero BEFORE the
    # averaging: bins that mix negative and positive prices can have a mean close to zero, which
    # would blow up p * mean(p | ws bin) / mean(p | bin) (with signs flipping) if the cap came after.
    function directional(price, rng)
        dirav(x) = directionally_averaged_price(x, d.ws[rng], d.wd[rng], d.dir_ws_bin, d.dir_wd_bin)
        p_ref = copy(price)
        p_ref[rng] = dirav(price[rng])
        neg && return p_ref, p_ref
        p_rev = max.(price, 0)
        p_rev[rng] = dirav(max.(price[rng], 0))
        return p_ref, p_rev
    end

    for year in fy:ly
        rng = year_range(fy, year, year)
        df[!, "$year"] = metrics(ucf, ccf, load, d.capped_price, d.price, rng, C)
        df[!, "$year normalized"] = metrics(ucf, ccf, load, d.capped_norm_price, d.norm_price, rng, C)

        p, pc = directional(d.price, rng)
        df[!, "$year directionally averaged"] = metrics(ucf, ccf, load, pc, p, rng, C)
        p, pc = directional(d.norm_price, rng)
        df[!, "$year directionally averaged, normalized"] = metrics(ucf, ccf, load, pc, p, rng, C)

        q, qc = predicted(d.price, rng; with_pez=false)
        df[!, "$year fitted"] = metrics(ucf, ccf, load, qc, q, rng, C)
        q, qc = predicted(d.norm_price, rng; with_pez=false)
        df[!, "$year fitted normalized"] = metrics(ucf, ccf, load, qc, q, rng, C)
        q, qc = predicted(d.price, rng; with_pez=true)
        df[!, "$year PEZ adj"] = metrics(ucf, ccf, load, qc, q, rng, C)
        q, qc = predicted(d.norm_price, rng; with_pez=true)
        df[!, "$year PEZ adj normalized"] = metrics(ucf, ccf, load, qc, q, rng, C)
    end

    rng = year_range(fy, fy, ly)
    df[!, "full period normalized"] = metrics(ucf, ccf, load, d.capped_norm_price, d.norm_price, rng, C)

    p, pc = directional(d.norm_price, rng)
    df[!, "full period directionally averaged, normalized"] = metrics(ucf, ccf, load, pc, p, rng, C)

    q, qc = predicted(d.norm_price, rng; with_pez=false)
    df[!, "full period fitted normalized"] = metrics(ucf, ccf, load, qc, q, rng, C)
    q, qc = predicted(d.norm_price, rng; with_pez=true)
    df[!, "full period PEZ adj normalized"] = metrics(ucf, ccf, load, qc, q, rng, C)
    return df
end

"""
    monte_carlo(d, cluster_capacity, n_samples, rng)

Bootstrap uncertainty analysis of Supplementary note 3. In every sample, the lookup table and the
bias-correction factors are resampled (`bootstrap`, `correction_factors(...; rng)`), and the
full-period metrics with normalized prices are recomputed. Also records the losses without
bias correction. Returns a DataFrame with one row per sample.
"""
function monte_carlo(d, C, n_samples, rng)
    full = year_range(d.first_year, d.first_year, d.last_year)
    p_rev, p_ref = d.capped_norm_price, d.norm_price
    p_load = weighted_price(d.load, p_ref, full)
    out = DataFrame(sample=Int[], revenue_loss=Float64[], energy_loss=Float64[], VF_wake=Float64[],
                    VF_cluster=Float64[], RL_EL=Float64[], revenue_loss_uncorrected=Float64[],
                    energy_loss_uncorrected=Float64[])
    for s in 1:n_samples
        lt_s = bootstrap(d.lookup_table, rng)

        ccf0, ucf0 = apply_lookup_table(d.ucf_pecd, d.ws, d.wd, lt_s, d.bin_index, nothing, d.sector; ws_range=d.wake_ws_range)
        rl0 = relative_revenue_loss(ucf0 * C, ccf0 * C, p_rev, full) * 100
        el0 = relative_energy_loss(ucf0 * C, ccf0 * C, full) * 100

        cfs = correction_factors(d.cal_ws, d.cal_wd, d.cal_cf, d.cal_elia; rng=rng, verbose=false)
        ccf_s, ucf_s = apply_lookup_table(d.ucf_pecd, d.ws, d.wd, lt_s, d.bin_index, cfs, d.sector; ws_range=d.wake_ws_range)
        rl = relative_revenue_loss(ucf_s * C, ccf_s * C, p_rev, full) * 100
        el = relative_energy_loss(ucf_s * C, ccf_s * C, full) * 100
        vfw = weighted_price(ucf_s .- ccf_s, p_rev, full) / p_load
        vfc = weighted_price(ucf_s, p_rev, full) / p_load
        push!(out, (s, rl, el, vfw, vfc, (rl / el - 1) * 100, rl0, el0))
        s % 100 == 0 && println("  Monte Carlo sample $s / $n_samples")
    end
    return out
end
