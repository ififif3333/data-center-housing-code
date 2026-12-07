* Step 3 of the twenty-state distance-band model (added 23 November 2026): the common estimation sample.
* Merges the band counts of ring_counts.py (rows that pass R30, the 2-km veto around undated operational sites and the
* veto around excluded sites, all on the corrected inventory) into the main-sample transactions of ring20_base.do and
* applies the rules of ring_sample.do of the ten-state package: complete data, then property, ZIP-by-year and
* county-by-year singletons removed iteratively, so that every model of ring20_model.do uses the same rows.
* Writes OUTDIR/ring20_common.dta, ring20_sample_flow.csv, ring20_sample_by_state.csv.
clear all
set more off
set maxvar 32767
do 00_project_paths.do
local out : environment OUTDIR
capture erase "`out'/ring20_common.complete"
tempfile flow
tempname F
postfile `F' str60 stage double rows using `flow', replace
use "`out'/ring20_base.dta", clear
post `F' ("calendar_main_sample") (_N)
merge 1:1 ring_row using "`out'/ring20_counts.dta", keep(match) nogenerate
post `F' ("R30_and_vetoes_on_the_corrected_inventory") (_N)
* the property effect: the pool's property_id within the state (ids from numeric state files could repeat across states)
egen long __pid = group(state property_id)
drop property_id
rename __pid property_id
local allterms ""
foreach g in a l h s {
    forvalues k = 1/25 {
        local allterms "`allterms' `g'_`k'"
    }
}
egen long zip_year_num = group(zip5 sale_year) if zip5 != ""
drop if missing(property_id, sale_year, ln_price, zip_year_num, state_county_num) | state == ""
foreach v of local allterms {
    assert !missing(`v') & `v' >= 0 & `v' == floor(`v')
}
post `F' ("complete_data") (_N)
egen long county_year_num = group(state_county_num sale_year)
* common support for every model: iterate the three fixed-effect dimensions (county-year is not nested in ZIP-year)
local previous = -1
while `previous' != _N {
    local previous = _N
    bysort property_id: gen long __n = _N
    drop if __n == 1
    drop __n
    bysort zip_year_num: gen long __n = _N
    drop if __n == 1
    drop __n
    bysort county_year_num: gen long __n = _N
    drop if __n == 1
    drop __n
}
assert _N > 0
post `F' ("common_FE_sample") (_N)
postclose `F'
keep ring_row property_id state sale_year ln_price zip_year_num county_year_num state_county_num `allterms'
sort ring_row
compress
save "`out'/ring20_common.dta", replace
preserve
    gen long transactions = 1
    egen byte property_tag = tag(property_id)
    egen byte county_tag = tag(state_county_num)
    gen byte hyp_1km = (h_1 + h_2 > 0)
    gen byte large_1km = (l_1 + l_2 > 0)
    gen byte any_1km = (a_1 + a_2 > 0)
    collapse (sum) transactions properties = property_tag counties = county_tag sales_any_site_1km = any_1km ///
        sales_large_site_1km = large_1km sales_hyperscale_site_1km = hyp_1km, by(state)
    export delimited using "`out'/ring20_sample_by_state.csv", replace
restore
use `flow', clear
format rows %14.0f
export delimited using "`out'/ring20_sample_flow.csv", replace
file open M using "`out'/ring20_common.complete", write replace
file write M "complete" _n
file close M
