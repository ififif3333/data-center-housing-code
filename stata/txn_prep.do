* Transaction-level sample for the Table 1 design (20-state run): every transaction of the panel cells, with the cell's
* L40SQ treatment year and the housing characteristics of the hedonic first stage (grid_build.do).
* Nothing existing is modified.
clear all
set more off
set maxvar 32767
set linesize 220
do 00_project_paths.do
local pool : environment POOL_DTA
local cells : environment CELLS_CSV
local common : environment COMMON_PANEL_DTA
local out : environment OUTDIR
local expect_cells : environment EXPECTED_PANEL_CELLS
local expect_treated : environment EXPECTED_TREATED_CELLS
foreach f in "`pool'" "`cells'" "`common'" {
    confirm file "`f'"
}
capture erase "`out'/txn_prep.complete"

* ---- 1. Cells of the Table 2 panel and their treatment year ---------------------------------
use grid_id sale_year g_L40SQ n_sales state_county_num using "`common'", clear
isid grid_id sale_year
local panel_rows = _N
quietly summarize n_sales
local panel_sales = r(sum)
* the treatment year and the county are properties of the cell
bysort grid_id (sale_year): assert g_L40SQ == g_L40SQ[1]
bysort grid_id (sale_year): assert state_county_num == state_county_num[1]
collapse (first) g_L40SQ state_county_num (sum) panel_sales = n_sales (count) panel_years = sale_year, by(grid_id)
local panel_cells_all = _N
tempfile cellg
save `cellg'

* ---- 2. Cell key: grid_id <-> state, county and 0.005-degree bins (grid_build.do) ------------
import delimited using "`cells'", clear varnames(1) case(preserve)
keep grid_id state_num county_fips_num state_county_num lat_bin lon_bin
isid grid_id
isid state_num county_fips_num lat_bin lon_bin
rename state_county_num key_state_county_num
merge 1:1 grid_id using `cellg', keep(match) nogen
assert _N == `panel_cells_all'
assert key_state_county_num == state_county_num
drop key_state_county_num
* the panel after the 2005 rule, for the checks below
quietly count if !inrange(g_L40SQ, 1, 2005)
local panel_cells_rule = r(N)
quietly summarize panel_years if !inrange(g_L40SQ, 1, 2005)
local panel_cellyears_rule = r(sum)
quietly summarize panel_sales if !inrange(g_L40SQ, 1, 2005)
local panel_sales_rule = r(sum)
tempfile key
save `key'

* ---- 3. Transactions: the filters of grid_build.do, then the cell key -----------------------
* The ZIP code (for the ZIP fixed-effect variant of the BJS task): zip5 as built by the release preparation,
* else the raw SITUSZIPCODE. zip5 is a string, so the leading zeros of NJ and NY ZIP codes are kept.
quietly describe using "`pool'", varlist
local poolvars `r(varlist)'
local zipvar ""
if `: list posof "zip5" in poolvars' > 0 local zipvar zip5
else if `: list posof "SITUSZIPCODE" in poolvars' > 0 local zipvar SITUSZIPCODE
use state state_num county_fips_num state_county_num sale_year sale_month ///
    ln_price source in_main_sample_50 exposure_coord_valid lat lon ///
    building_age BUILDINGAREASQUAREFEET TOTALLANDSQUAREFOOTAGE ///
    TOTALNUMBEROFBEDROOMSALLBUILDIN TOTALNUMBEROFBATHROOMS ///
    TOTALNUMBEROFROOMSALLBUILDINGS TOTALNUMBEROFSTORIES ///
    TOTALNUMBEROFUNITSALLBUILDINGS `zipvar' ///
    using "`pool'", clear
keep if in_main_sample_50 == 1
keep if inrange(sale_year, 2005, 2025)
keep if exposure_coord_valid == 1
drop if missing(ln_price, sale_year, lat, lon, state_county_num)
drop if !inrange(lat, -90, 90) | !inrange(lon, -180, 180)
local txn_rows = _N
gen long lat_bin = floor((lat + 90)/.005)
gen long lon_bin = floor((lon + 180)/.005)
merge m:1 state_num county_fips_num lat_bin lon_bin using `key', keep(master match)
quietly count if _merge == 1
local txn_unmatched = r(N)
keep if _merge == 3
drop _merge
local txn_in_cells = _N

* ---- 4. Treatment year as in the Table 2 estimation (inf_csdid.do) --------------------------
drop if inrange(g_L40SQ, 1, 2005)
gen int g_first = g_L40SQ
replace g_first = 0 if missing(g_first) | g_first > 2025
label var g_first "First L40SQ opening within 1 km of the cell centroid (0 = none through 2025)"
local txn_after_rule = _N

* ---- 5. Housing characteristics, month, source-year and county-year groups (grid_build.do) ---
gen double h_age = building_age
replace h_age = . if !inrange(h_age, 0, 200)
gen byte hm_age = missing(h_age)
replace h_age = 0 if hm_age
gen double h_age2 = (h_age/10)^2
gen double h_lnbldg = ln(BUILDINGAREASQUAREFEET) if BUILDINGAREASQUAREFEET > 0
gen byte hm_bldg = missing(h_lnbldg)
replace h_lnbldg = 0 if hm_bldg
gen double h_lnland = ln(TOTALLANDSQUAREFOOTAGE) if TOTALLANDSQUAREFOOTAGE > 0
gen byte hm_land = missing(h_lnland)
replace h_lnland = 0 if hm_land
foreach spec in beds baths rooms stories units {
    local raw = cond("`spec'"=="beds", "TOTALNUMBEROFBEDROOMSALLBUILDIN", ///
        cond("`spec'"=="baths", "TOTALNUMBEROFBATHROOMS", ///
        cond("`spec'"=="rooms", "TOTALNUMBEROFROOMSALLBUILDINGS", ///
        cond("`spec'"=="stories", "TOTALNUMBEROFSTORIES", ///
        "TOTALNUMBEROFUNITSALLBUILDINGS"))))
    local hi = cond("`spec'"=="rooms", 50, cond("`spec'"=="units", 100, ///
        cond("`spec'"=="stories", 10, 20)))
    gen double h_`spec' = `raw'
    replace h_`spec' = . if h_`spec' < 0 | h_`spec' > `hi'
    gen byte hm_`spec' = missing(h_`spec')
    replace h_`spec' = 0 if hm_`spec'
}
local hedonic "h_age h_age2 h_lnbldg h_lnland h_beds h_baths h_rooms h_stories h_units"
local hedonic "`hedonic' hm_age hm_bldg hm_land hm_beds hm_baths hm_rooms hm_stories hm_units"
capture confirm string variable source
if !_rc {
    replace source = "UNKNOWN" if source == ""
    encode source, gen(source_num)
}
else {
    gen long source_num = source
    replace source_num = 0 if missing(source_num)
}
egen long source_year_fe = group(source_num sale_year)
egen long county_year_fe = group(state_county_num sale_year)
gen byte month_clean = sale_month
replace month_clean = 0 if missing(month_clean) | !inrange(month_clean, 1, 12)
egen long month_fe = group(month_clean)

* ---- 6. ZIP code, row id and cell-year weights -----------------------------------------------
if "`zipvar'" != "" {
    capture confirm string variable `zipvar'
    if _rc {
        gen str12 __zipstr = string(`zipvar', "%12.0f")
    }
    else gen str12 __zipstr = `zipvar'
    gen str5 __zip5 = substr(__zipstr, 1, 5)
    replace __zip5 = "" if !regexm(__zip5, "^[0-9][0-9][0-9][0-9][0-9]$")
    egen long zip_num = group(__zip5)
    drop __zipstr __zip5
    local zip_available 1
}
else {
    gen long zip_num = .
    local zip_available 0
}
label var zip_num "ZIP code of the transaction (coded; missing if unparsable)"
quietly count if missing(zip_num)
local txn_missing_zip = r(N)
sort grid_id sale_year
gen long txn_id = _n
bysort grid_id sale_year: gen long n_cy = _N
gen double w_cell = 1/n_cy
label var n_cy "Transactions in the cell-year"
label var w_cell "1 / transactions in the cell-year (each cell-year weighted equally)"
keep txn_id grid_id state zip_num state_num county_fips_num state_county_num sale_year sale_month month_clean month_fe ///
    source_num source_year_fe county_year_fe ln_price g_first n_cy w_cell `hedonic'
order txn_id grid_id state state_county_num sale_year ln_price g_first n_cy w_cell
compress
save "`out'/txn_panel.dta", replace

* ---- 7. Checks ------------------------------------------------------------------------------
preserve
    bysort grid_id: keep if _n == 1
    local cells = _N
    quietly count if g_first > 0
    local treated_cells = r(N)
    egen byte __c = tag(state_county_num)
    quietly count if __c
    local counties = r(N)
    egen byte __ct = tag(state_county_num) if g_first > 0
    quietly count if __ct == 1
    local treated_counties = r(N)
    quietly tab g_first if g_first > 0
    local cohorts = r(r)
restore
quietly count if g_first > 0
local treated_txn = r(N)
quietly count if g_first > 0 & sale_year >= g_first
local treated_post_txn = r(N)
egen byte __cy = tag(grid_id sale_year)
quietly count if __cy
local cell_years = r(N)
drop __cy
quietly summarize sale_year if g_first > 0
local cohort_min = r(min)
quietly summarize g_first if g_first > 0
local cohort_min = r(min)
local cohort_max = r(max)
if "`expect_cells'" != "" assert `cells' == `expect_cells'
if "`expect_treated'" != "" assert `treated_cells' == `expect_treated'
* The cell-years of the transaction file are those of the Table 2 panel, up to the few rows that the hedonic
* first stage removed as singletons before the panel was built (333 of 24.2 million in the ten-state September 9 run;
* the tolerance is 5,000 rows for the 20-state pool).
assert `cells' == `panel_cells_rule'
assert `cell_years' >= `panel_cellyears_rule'
assert `cell_years' - `panel_cellyears_rule' <= 5000
assert `txn_after_rule' >= `panel_sales_rule'
assert `txn_after_rule' - `panel_sales_rule' <= 5000

clear
set obs 22
gen str40 item = ""
gen double value = .
local i 1
foreach pair in "transactions_after_filters `txn_rows'" "transactions_not_in_a_panel_cell `txn_unmatched'" ///
    "transactions_in_panel_cells `txn_in_cells'" "transactions_after_2005_rule `txn_after_rule'" ///
    "panel_sales_after_2005_rule `panel_sales_rule'" "cells `cells'" "panel_cells_after_2005_rule `panel_cells_rule'" ///
    "treated_cells `treated_cells'" "cell_years `cell_years'" "panel_cell_years_after_2005_rule `panel_cellyears_rule'" ///
    "counties `counties'" "treated_counties `treated_counties'" "cohorts `cohorts'" "cohort_min `cohort_min'" "cohort_max `cohort_max'" ///
    "treated_cell_transactions `treated_txn'" "treated_cell_transactions_post `treated_post_txn'" ///
    "panel_rows_all `panel_rows'" "panel_cells_all `panel_cells_all'" "panel_sales_all `panel_sales'" ///
    "zip_available `zip_available'" "transactions_missing_zip `txn_missing_zip'" {
    tokenize `pair'
    replace item = "`1'" in `i'
    replace value = `2' in `i'
    local ++i
}
format value %18.6g
export delimited using "`out'/prep_checks.csv", replace
file open M using "`out'/txn_prep.complete", write replace
file write M "complete" _n
file close M
