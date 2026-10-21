clear all
set more off
set maxvar 32767
do 00_project_paths.do
do ring_terms.do
local data : environment DATA_DIR
local out : environment OUTDIR
use property_id sale_year ln_price state state_num state_county_num county_fips_num zip5 zip_year_num in_main_sample_50 lat lon dist_to_nearest_dc_km n_dc_within_0p5km n_dc_within_1km first_exposure_year_1km second_exposure_year_1km ever_within_1km is_post_second_exp_1km ever_within_30km dist_to_nearest_undated_dc_km $ALL_RINGS using "`data'/pool_50state_house_dc_exposure_ready.dta", clear
local pool_N = _N
keep if in_main_sample_50 == 1
local main_N = _N
keep if inrange(sale_year,2005,2025)
local window_N = _N
assert inlist(state,"AZ","CA","GA","NC","OH","OR","TN","TX","VA") | state == "WA"
levelsof state, local(states) clean
assert "`states'" == "AZ CA GA NC OH OR TN TX VA WA"
gen byte in_main_sample=in_main_sample_50
capture confirm string variable zip5
if !_rc gen double zip_num=real(zip5)
else gen double zip_num=zip5
assert is_post_second_exp_1km == (!missing(second_exposure_year_1km) & sale_year >= second_exposure_year_1km)
preserve
    do ring_sample.do
restore
drop ever_within_30km dist_to_nearest_undated_dc_km $ALL_RINGS
compress
save "`out'/legacy_pool.dta", replace
preserve
    gen long transactions=1
    collapse (sum) transactions, by(state sale_year)
    export delimited using "`out'/pool_by_state_year.csv", replace
restore
clear
set obs 3
gen str30 stage="pool" in 1
replace stage="in_main_sample_50" in 2
replace stage="calendar_2005_2025" in 3
gen double rows=`pool_N' in 1
replace rows=`main_N' in 2
replace rows=`window_N' in 3
export delimited using "`out'/sample_flow.csv", replace
file open done using "`out'/prep.complete", write replace
file write done "complete" _n
file close done
