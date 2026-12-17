# Bias correction of the PECD offshore capacity factor with Elia measurements (Section 2.1 and
# Supplementary note 2).
#
# The PECD capacity factor is a model product that over-estimates the measured Belgian
# offshore production (Supplementary note 2). For every 1 m/s x 45 deg bin of the wind speed (PECD) and
# wind direction (ERA5) between 5 and 20 m/s, a multiplicative correction factor
#
#     c = mean(CF_Elia) / mean(CF_PECD)
#
# is computed over the hours of the calibration period (2022-2024) with Elia data that fall in
# the bin. Bins with 5 hours or fewer, or with a mean PECD capacity factor of zero, get c = 1,
# and so does every hour outside 5-20 m/s.

"""
Correction factors keyed by ((ws_low, ws_high), wd_low).
"""
const CorrectionFactors = Dict{Tuple{Tuple{Float64,Float64},Float64},Float64}

const CORR_WS_BINS = 5.0:1.0:20.0     # lower edges 5, 6, ..., 19 are used
const CORR_WD_BINS = 0.0:45.0:315.0
const CORR_MIN_HOURS = 5              # a bin needs more than this many hours

"""
    correction_key(ws, wd)

Key of the correction-factor bin containing (ws, wd).
"""
function correction_key(ws, wd)
    ws_low = floor(ws)
    wd_low = 45.0 * floor(wd / 45.0)
    wd_low >= 360 && (wd_low = 315.0)
    return ((Float64(ws_low), Float64(ws_low + 1.0)), Float64(wd_low))
end

correction_factor(::Nothing, ws, wd) = 1.0
correction_factor(cfs::CorrectionFactors, ws, wd) = get(cfs, correction_key(ws, wd), 1.0)

"""
    correction_factors(ws, wd, cf_model, cf_ref; rng=nothing, verbose=true)

Compute the correction factors from hourly wind speed `ws`, direction `wd`, modelled
capacity factor `cf_model` (PECD) and reference capacity factor `cf_ref` (Elia). All inputs
must already be restricted to the calibration hours without missing Elia data.

If `rng` is given, the hours within every bin are resampled with replacement first (one
bootstrap replicate, Supplementary note 3).
"""
function correction_factors(ws, wd, cf_model, cf_ref; rng=nothing, verbose=true)
    cfs = CorrectionFactors()
    accepted = 0
    rejected = 0
    for ws_low in CORR_WS_BINS[1:end-1]
        ws_high = ws_low + 1.0
        for wd_low in CORR_WD_BINS
            idx = findall(i -> ws_low <= ws[i] < ws_high && wd_low <= wd[i] < wd_low + 45, eachindex(ws))
            key = ((ws_low, ws_high), wd_low)
            if length(idx) > CORR_MIN_HOURS
                rng === nothing || (idx = rand(rng, idx, length(idx)))
                m = mean(cf_model[idx])
                if m > 0
                    cfs[key] = mean(cf_ref[idx]) / m
                    accepted += 1
                else
                    cfs[key] = 1.0
                    rejected += 1
                end
            else
                cfs[key] = 1.0
                rejected += 1
            end
        end
    end
    verbose && println("  correction factors: $accepted bins accepted, $rejected bins set to 1 (too few hours or zero mean PECD CF)")
    return cfs
end

"""
    write_correction_factors(path, cfs)

Write the correction factors as a CSV table (ws_low, ws_high, wd_low, factor).
"""
function write_correction_factors(path, cfs::CorrectionFactors)
    ks = sort(collect(keys(cfs)))
    df = DataFrame(ws_low=[k[1][1] for k in ks], ws_high=[k[1][2] for k in ks],
                   wd_low=[k[2] for k in ks], factor=[cfs[k] for k in ks])
    CSV.write(path, df)
end
