* Large-site exposure of the homes sold, by ZIP code and year, under exactly the sample rules of the
* ZIP-year IV panel (build.do of zip_iv_20260914): main sample, 2005-2025, 2-km veto around undated
* sites, within 30 km of a dated site, complete band counts, cells with suitability measures.
* Output: one row per ZIP-year with the mean number of large (L40SQ) sites within 1 and 5 km of the
* homes sold, the share of homes with at least one, and ZIP-level first-exposure years. Nothing existing is modified.
clear all
set more off
set maxvar 32767
do 00_project_paths.do
local pool : environment POOL_DTA
local cells : environment CELLS_CSV
local out : environment OUTDIR
confirm file "`pool'"
confirm file "`cells'"
global FINE10 "n_dc_ring_fine_0p0_0p5km n_dc_ring_fine_0p5_1p0km n_dc_ring_fine_1p0_1p5km n_dc_ring_fine_1p5_2p0km n_dc_ring_fine_2p0_2p5km n_dc_ring_fine_2p5_3p0km n_dc_ring_fine_3p0_3p5km n_dc_ring_fine_3p5_4p0km n_dc_ring_fine_4p0_4p5km n_dc_ring_fine_4p5_5p0km"
import delimited using "`cells'", clear varnames(1) case(preserve)
keep lat_bin lon_bin ln_hv_km_2km ln_sub_dist n_sub_5km
collapse (mean) ln_hv_km_2km ln_sub_dist n_sub_5km, by(lat_bin lon_bin)
keep if !missing(ln_hv_km_2km, ln_sub_dist, n_sub_5km)
keep lat_bin lon_bin
tempfile cellkeep
save `cellkeep'
use property_id state state_num state_county_num zip5 sale_year ln_price zip_year_num in_main_sample_50 ever_within_30km ///
    dist_to_nearest_undated_dc_km lat lon $FINE10 n_large40sq100k_within_1km n_large40sq100k_within_5km using "`pool'", clear
local rel : char _dta[analysis_release]
assert "`rel'" == "20260903_v3"
keep if in_main_sample_50 == 1 & inrange(sale_year, 2005, 2025)
drop if missing(property_id, state, state_county_num, sale_year, ln_price, zip_year_num)
drop if !missing(dist_to_nearest_undated_dc_km) & dist_to_nearest_undated_dc_km <= 2
keep if ever_within_30km == 1
egen byte missing_counts = rowmiss($FINE10)
drop if missing_counts
drop missing_counts
assert !missing(lat, lon) & inrange(lat, -90, 90) & inrange(lon, -180, 180)
gen long lat_bin = floor((lat + 90)/0.005)
gen long lon_bin = floor((lon + 180)/0.005)
merge m:1 lat_bin lon_bin using `cellkeep', keep(match) nogen
local sample_rows = _N
capture confirm string variable zip5
if _rc {
    gen str5 zip5s = string(zip5, "%05.0f")
    drop zip5
    rename zip5s zip5
}
else replace zip5 = substr("00000" + strtrim(zip5), -5, 5)
assert !missing(zip5) & length(zip5) == 5
assert !missing(n_large40sq100k_within_1km, n_large40sq100k_within_5km)
gen byte L1 = n_large40sq100k_within_1km > 0
gen byte L5 = n_large40sq100k_within_5km > 0
gen long one = 1
collapse (mean) nL1km = n_large40sq100k_within_1km nL5km = n_large40sq100k_within_5km shareL1km = L1 shareL5km = L5 (sum) n_sales_check = one, by(zip5 sale_year)
isid zip5 sale_year
bysort zip5: egen byte everL1km = max(shareL1km > 0)
bysort zip5: egen byte everL5km = max(shareL5km > 0)
bysort zip5: egen int firstL1_year = min(cond(shareL1km > 0, sale_year, .))
bysort zip5: egen int firstL5_year = min(cond(shareL5km > 0, sale_year, .))
gen byte postL1 = !missing(firstL1_year) & sale_year >= firstL1_year
gen byte postL5 = !missing(firstL5_year) & sale_year >= firstL5_year
local zip_years = _N
export delimited using "`out'/zip_large_exposure.csv", replace
clear
set obs 2
gen str24 item = ""
gen double value = .
replace item = "sample_rows" in 1
replace value = `sample_rows' in 1
replace item = "zip_years" in 2
replace value = `zip_years' in 2
format value %14.0f
export delimited using "`out'/prep_checks.csv", replace
file open M using "`out'/zl_prep.complete", write replace
file write M "complete" _n
file close M
