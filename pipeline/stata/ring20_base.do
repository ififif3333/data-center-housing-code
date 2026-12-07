* Step 1 of the twenty-state distance-band model (added 23 November 2026): the transactions of the main sample.
* Reads the 20-state pool of this run (POOL_DTA), keeps the main analysis sample of 2005-2025 (in_main_sample_50: within
* 30 km of a dated site on the release's inventory, clean sample, valid coordinates, a price), and writes
*   OUTDIR/ring20_base.dta    ring_row, property_id, state, county, ZIP, sale_year, ln_price
*   OUTDIR/ring20_points.dta  ring_row, lat, lon, sale_year  (input of ring_counts.py, which recounts the sites in
*                             25 distance bands on the corrected inventory, by facility type)
* The rules follow prep.do / ring_sample.do of the ten-state package (pipeline_10states_v3_20260909).
clear all
set more off
set maxvar 32767
do 00_project_paths.do
local pool : environment POOL_DTA
local out : environment OUTDIR
capture erase "`out'/ring20_base.complete"
use property_id state state_num county_fips_num state_county_num sale_year ln_price zip5 in_main_sample_50 lat lon using "`pool'", clear
local pool_N = _N
keep if in_main_sample_50 == 1
local main_N = _N
keep if inrange(sale_year, 2005, 2025)
local window_N = _N
assert !missing(lat, lon, sale_year)
gen long ring_row = _n
compress
preserve
    keep ring_row lat lon sale_year
    save "`out'/ring20_points.dta", replace
restore
drop lat lon in_main_sample_50
save "`out'/ring20_base.dta", replace
clear
set obs 3
gen str40 stage = "pool" in 1
replace stage = "in_main_sample_50" in 2
replace stage = "calendar_2005_2025" in 3
gen double rows = `pool_N' in 1
replace rows = `main_N' in 2
replace rows = `window_N' in 3
format rows %14.0f
export delimited using "`out'/ring20_base_flow.csv", replace
file open M using "`out'/ring20_base.complete", write replace
file write M "complete" _n
file close M
