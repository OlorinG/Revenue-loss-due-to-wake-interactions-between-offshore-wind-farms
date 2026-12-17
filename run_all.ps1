# Reproduce all results and figures of the paper.
#
# Usage:  powershell -ExecutionPolicy Bypass -File run_all.ps1      (from the repository root)
# Needs:  julia (1.11) and python (3.12 or newer, tested with 3.13) on the PATH; see README.md for the packages.
#         Fig. 2 also needs cartopy; it is skipped if cartopy is not installed.
# Takes:  about 6 minutes in our test run (plus the one-time Julia package installation).
#         Use  run_all.ps1 -McSamples 0  to skip the Monte Carlo analysis.

param(
    [string]$Python = "python",
    [string]$Julia = "julia",
    [int]$McSamples = 1000
)

# Failures are detected through the exit codes ($LASTEXITCODE). "Stop" is not used, because
# Windows PowerShell 5.1 would then treat any text a program writes to stderr as an error.
$ErrorActionPreference = "Continue"
Set-Location $PSScriptRoot

function Invoke-Step([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "failed: $exe $($arguments -join ' ')" }
}

Write-Host "== 0. Julia packages"
Invoke-Step $Julia @("--project=.", "-e", "using Pkg; Pkg.instantiate()")

Write-Host "== 1. Lookup table (Section 2.1)"
Invoke-Step $Python @("scripts/01_build_lookup_table.py")

Write-Host "== 2. Wake/revenue analysis for the real (SW) and three hypothetical PEZ positions"
foreach ($dir in "SW", "NW", "NE", "SE") {
    & $Julia --project=. scripts/02_wake_revenue_analysis.jl --pez-direction $dir --mc-samples $McSamples
    if ($LASTEXITCODE -ne 0) { throw "step 2 failed for $dir" }
}

Write-Host "== 3. Figures 4 and 5, t-tests"
Invoke-Step $Julia @("--project=.", "scripts/03_figures_4_5_and_tests.jl")

Write-Host "== 4. Wind-binned statistics"
Invoke-Step $Python @("scripts/04_wind_binned_statistics.py")

Write-Host "== 5. Wind roses: Figs. 1, 3, S.5, S.6"
Invoke-Step $Python @("scripts/05_rose_figures.py")

Write-Host "== 6. Figs. S.4 and S.7"
Invoke-Step $Python @("scripts/06_figures_S4_S7.py")

Write-Host "== 7. Supplementary notes 1 and 2 (Figs. S.1, S.2)"
Invoke-Step $Julia @("--project=.", "scripts/07_supplementary_notes_1_2.jl")
Invoke-Step $Julia @("--project=.", "scripts/07_supplementary_notes_1_2.jl", "--bias-corrected-pecd")

Write-Host "== 8. Fig. S.3"
Invoke-Step $Python @("scripts/08_figure_S3_bias_rose.py")

Write-Host "== 9. Correlation between the cluster and the PEZ wind speed"
Invoke-Step $Python @("scripts/09_cluster_pez_correlation.py")

Write-Host "== 10. Fig. 2 (map)"
& $Python -c "import cartopy" 2>$null
if ($LASTEXITCODE -eq 0) {
    Invoke-Step $Python @("scripts/10_figure_2_wake_map.py")
} else {
    Write-Host "cartopy not installed: Fig. 2 skipped"
}

Write-Host "== Done: results in results/, figures in figures/"
