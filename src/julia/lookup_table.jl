# The inter-farm wake-loss lookup table (Section 2.1 and Supplementary note 3 of the paper).
#
# The table is built by scripts/01_build_lookup_table.py from the COSMO-CLM runs. Every bin
# is identified by a wind speed interval [ws_low, ws_high] and a wind direction interval
# [wd_low, wd_low + wd_bin_width). For every bin the table stores the 2024-layout and
# 2030-layout cluster capacity factor of all COSMO-CLM samples that fall in the bin, their
# means, and the relative loss av_rel_loss_2430 = 1 - mean(CF_2030) / mean(CF_2024).

"""
Lookup table with one entry per (wind speed, wind direction) bin.
"""
struct LookupTable
    ws_low::Vector{Float64}
    ws_high::Vector{Float64}
    wd_low::Vector{Float64}
    wd_bin_width::Float64
    av_CF_2024::Vector{Float64}
    av_CF_2030::Vector{Float64}
    av_rel_loss_2430::Vector{Float64}
    CF_2024::Vector{Vector{Float64}}   # individual samples, used by the bootstrap
    CF_2030::Vector{Vector{Float64}}
end

nbins(lt::LookupTable) = length(lt.ws_low)

"""
    read_lookup_table(bins_csv, samples_csv; wd_bin_width=5.0)

Read the two CSV files written by `scripts/01_build_lookup_table.py`.
"""
function read_lookup_table(bins_csv, samples_csv; wd_bin_width=5.0)
    b = CSV.read(bins_csv, DataFrame)
    s = CSV.read(samples_csv, DataFrame)
    n = nrow(b)
    b.bin_id == 1:n || error("bin_id in $bins_csv must be 1, 2, ..., n")
    CF24 = [Float64[] for _ in 1:n]
    CF30 = [Float64[] for _ in 1:n]
    for (id, c24, c30) in zip(s.bin_id, s.CF_2024, s.CF_2030)
        push!(CF24[id], c24)
        push!(CF30[id], c30)
    end
    all(length.(CF24) .== b.n_samples) || error("samples file does not match bins file")
    return LookupTable(Vector{Float64}(b.ws_low), Vector{Float64}(b.ws_high), Vector{Float64}(b.wd_low),
                       Float64(wd_bin_width), Vector{Float64}(b.av_CF_2024), Vector{Float64}(b.av_CF_2030),
                       Vector{Float64}(b.av_rel_loss_2430), CF24, CF30)
end

"""
    rotate(lt, angle)

Rotate the lookup table clockwise by `angle` degrees: a wake that occurred for wind from
direction `wd` now occurs for wind from `wd + angle`. Used to place the PEZ hypothetically
NW (90 deg), NE (180 deg) or SE (270 deg) of the cluster instead of SW (Section 2.3).
"""
function rotate(lt::LookupTable, angle)
    return LookupTable(lt.ws_low, lt.ws_high, mod.(lt.wd_low .+ angle, 360.0), lt.wd_bin_width,
                       lt.av_CF_2024, lt.av_CF_2030, lt.av_rel_loss_2430, lt.CF_2024, lt.CF_2030)
end

"""
    assign_bins(lt, ws, wd)

For every hour, the index of the lookup-table bin that contains (ws, wd), or 0 if no bin
does. A sample belongs to a bin if ws_low <= ws <= ws_high and wd_low <= wd < wd_low + width.
Because consecutive speed bins share their edge value, a speed exactly on an edge would match
two bins; this does not happen for the PECD wind speeds used here, and an error is raised if it does.
"""
function assign_bins(lt::LookupTable, ws, wd)
    idx = zeros(Int, length(ws))
    w = lt.wd_bin_width
    for i in eachindex(ws)
        for b in 1:nbins(lt)
            if lt.ws_low[b] <= ws[i] <= lt.ws_high[b] && lt.wd_low[b] <= wd[i] < lt.wd_low[b] + w
                idx[i] == 0 || error("hour $i (ws=$(ws[i]), wd=$(wd[i])) matches two lookup-table bins")
                idx[i] = b
            end
        end
    end
    return idx
end

"""
Wind direction sector (degrees, [low, high), may wrap around north) in which the PEZ wakes the
cluster, for each PEZ position. Outside this sector no wake loss is applied.
"""
const WAKE_SECTORS = Dict("SW" => (180, 315), "NW" => (270, 45), "NE" => (0, 135), "SE" => (90, 225))

"""
Rotation (degrees) of the lookup table for each hypothetical PEZ position.
"""
const ROTATIONS = Dict("SW" => 0, "NW" => 90, "NE" => 180, "SE" => 270)

"""
    in_sector(wd, (low, high))

True if `wd` lies in [low, high), taking the wrap-around at 360 deg into account.
"""
function in_sector(wd, lims)
    low, high = lims
    return low <= high ? (low <= wd < high) : (wd >= low || wd < high)
end

"""
    apply_lookup_table(ucf, ws, wd, lt, bin_index, corr, sector; ws_range=(5, 20), min_cf=0.001)

Construct the hourly capacity factor of the existing cluster without (`ucf_corr`) and with
(`ccf`) the PEZ, from the hourly PECD capacity factor `ucf` (equation (1) of the paper):

    ucf_corr[t] = ucf[t] * c(ws[t], wd[t])
    ccf[t]      = (1 - av_rel_loss_2430[bin(t)]) * ucf[t] * c(ws[t], wd[t])

where c is the Elia bias-correction factor (`corr`, a `CorrectionFactors`; use `nothing` for
no correction). The wake loss is only applied if the wind speed is within `ws_range`, the
direction within the wake `sector`, the hour falls in a lookup-table bin, and the bin's mean
2024 capacity factor is at least `min_cf`. Otherwise ccf[t] = ucf_corr[t].

`bin_index` is the output of `assign_bins`. Returns `(ccf, ucf_corr)`.
"""
function apply_lookup_table(ucf, ws, wd, lt::LookupTable, bin_index, corr, sector;
                            ws_range=(5, 20), min_cf=0.001)
    ccf = Float64[]
    ucf_corr = Float64[]
    for i in eachindex(ucf)
        c = correction_factor(corr, ws[i], wd[i])
        b = bin_index[i]
        if b != 0 && ws_range[1] <= ws[i] <= ws_range[2] && in_sector(wd[i], sector) && lt.av_CF_2024[b] >= min_cf
            push!(ccf, (1 - lt.av_rel_loss_2430[b]) * ucf[i] * c)
        else
            push!(ccf, ucf[i] * c)
        end
        push!(ucf_corr, ucf[i] * c)
    end
    return ccf, ucf_corr
end

"""
    bootstrap(lt, rng)

One bootstrap replicate of the lookup table (Supplementary note 3): in every bin, the CF_2024/CF_2030
sample pairs are resampled with replacement and the bin means are recomputed.
"""
function bootstrap(lt::LookupTable, rng)
    n = nbins(lt)
    CF24 = Vector{Vector{Float64}}(undef, n)
    CF30 = Vector{Vector{Float64}}(undef, n)
    av24 = zeros(n); av30 = zeros(n); rel = zeros(n)
    for b in 1:n
        m = length(lt.CF_2024[b])
        idx = rand(rng, 1:m, m)
        CF24[b] = lt.CF_2024[b][idx]
        CF30[b] = lt.CF_2030[b][idx]
        av24[b] = mean(CF24[b])
        av30[b] = mean(CF30[b])
        rel[b] = 1 - av30[b] / av24[b]
    end
    return LookupTable(lt.ws_low, lt.ws_high, lt.wd_low, lt.wd_bin_width, av24, av30, rel, CF24, CF30)
end
