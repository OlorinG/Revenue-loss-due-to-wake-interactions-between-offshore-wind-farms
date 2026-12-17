"""
    WakeRevenue

Code for "Revenue loss due to wake interactions between offshore wind farms scales at least
proportionally with the energy loss" (Winters et al.). Computes the revenue and energy loss
that the Princess Elisabeth Zone (PEZ) causes for the existing Belgian offshore wind farm
cluster through inter-farm wakes, using historical prices, weather and production data
for 2016-2024.

Files:
  time_axis.jl        hour indices of calendar dates
  cli.jl              minimal command line parser used by the scripts
  lookup_table.jl     wake-loss lookup table: reading, rotating, applying, bootstrapping
  bias_correction.jl  Elia-based bias correction of the PECD capacity factor
  inputs.jl           loading and preparing all hourly input series
  metrics.jl          revenue/energy loss, value factors, results table, Monte Carlo
"""
module WakeRevenue

using CSV
using DataFrames
using LinearAlgebra
using Polynomials
using Random
using Statistics

include("time_axis.jl")
include("cli.jl")
include("lookup_table.jl")
include("bias_correction.jl")
include("inputs.jl")
include("metrics.jl")

export Option, Flag, parse_cli
export is_leap_year, first_hour, last_hour, year_range, year_of_hours
export LookupTable, read_lookup_table, rotate, assign_bins, apply_lookup_table, bootstrap, in_sector,
       WAKE_SECTORS, ROTATIONS
export CorrectionFactors, correction_factors, correction_factor, write_correction_factors
export DEFAULT_PATHS, load_inputs, normalized_price, directionally_averaged_price
export METRIC_NAMES, metrics, results_table, monte_carlo, revenue, relative_energy_loss,
       relative_revenue_loss, weighted_price, time_averaged_price

end
