* Loads the cell-year panel for one definition and leaves it in memory with g_first and the outcome treatment applied.
* RADIUS  R1  the Table 3 panel (first qualifying site within 1 km; type-definitions common_panel.dta), unchanged rules
*         R5  first qualifying site within 5 km: the 11a grid panel merged with inputs/mapping_5km.csv, rules of the
*             10 September 0-5 km L40 run (risk set <=30 km, veto on any undated operational site within 5 km)
* OUTLIER NONE   outcome as is
*         WINS1  adjusted price winsorised at the 1st and 99th percentiles of its sale year
*         TRIM1  cell-years outside the 1st-99th percentile range of their sale year are dropped
* The percentiles come from the whole estimation panel of that definition (treated and comparison cells, every year),
* so the rule cannot single out a treated cell or a period. ln_price_mean is left as it is.
local out : environment OUTDIR
local spec : environment TYPE_SPEC
local radius : environment RADIUS
local outlier : environment OUTLIER
assert inlist("`spec'","L40","L40SQ")
assert inlist("`radius'","R1","R5")
assert inlist("`outlier'","NONE","WINS1","TRIM1")
if "`radius'"=="R1" {
    local panel : environment COMMON_PANEL
    local admission : environment ADMISSION_CSV
    import delimited using "`admission'", clear stringcols(1) case(preserve)
    keep if spec=="`spec'"
    assert _N==1
    local expected_rows=panel_rows[1]
    local expected_treated=treated_grids[1]
    use grid_id sale_year state_county_num qadj_ln_price ln_price_mean n_sales g_`spec' using "`panel'", clear
}
else {
    local source : environment SOURCE_PANEL
    local mapping : environment MAPPING_CSV
    local expected_rows : environment R5_EXPECT_ROWS_`spec'
    local expected_treated : environment R5_EXPECT_TREATED_`spec'
    import delimited using "`mapping'", clear case(preserve)
    keep grid_id nearest_dated_distance_km undated_within_5km g_`spec'
    isid grid_id
    tempfile map
    save `map'
    use grid_id sale_year state_county_num qadj_ln_price ln_price_mean n_sales using "`source'", clear
    merge m:1 grid_id using `map', keep(master match)
    assert _merge==3
    drop _merge
    keep if nearest_dated_distance_km<=30 & undated_within_5km!=1 & n_sales>=1
    drop nearest_dated_distance_km undated_within_5km
}
* Same sample rule as the CSDID model.do.
drop if inrange(g_`spec',1,2005)
gen int g_first=g_`spec'
replace g_first=0 if missing(g_first) | g_first>2025
drop g_`spec'
assert !missing(qadj_ln_price,ln_price_mean,state_county_num)
isid grid_id sale_year
egen byte __t=tag(grid_id) if g_first>0
quietly count if __t==1
local treated_cells=r(N)
drop __t
quietly count
local rows=r(N)
if "`expected_rows'"!="" assert `rows'==`expected_rows'
if "`expected_treated'"!="" assert `treated_cells'==`expected_treated'

gen double qadj_raw=qadj_ln_price
gen byte out_low=0
gen byte out_high=0
if "`outlier'"!="NONE" {
    bysort sale_year: egen double __lo=pctile(qadj_ln_price), p(1)
    bysort sale_year: egen double __hi=pctile(qadj_ln_price), p(99)
    replace out_low=qadj_ln_price<__lo
    replace out_high=qadj_ln_price>__hi
    if "`outlier'"=="WINS1" {
        replace qadj_ln_price=__lo if out_low
        replace qadj_ln_price=__hi if out_high
    }
}
else {
    gen double __lo=.
    gen double __hi=.
}
* what the rule touched: by sale year, separately for treated and comparison cells
preserve
    gen byte treated=g_first>0
    gen long cell_years=1
    gen long one_sale=n_sales==1
    collapse (sum) cell_years out_low out_high one_sale (first) cut_low=__lo cut_high=__hi, by(sale_year treated)
    gen str8 spec="`spec'"
    gen str4 radius="`radius'"
    gen str8 outlier="`outlier'"
    export delimited using "`out'/outlier_summary.csv", replace
restore
* every treated cell-year, with the raw and the treated outcome (small)
preserve
    keep if g_first>0
    keep grid_id sale_year state_county_num g_first n_sales qadj_raw qadj_ln_price out_low out_high
    export delimited using "`out'/treated_cell_years_outcome.csv", replace
restore
if "`outlier'"=="TRIM1" drop if out_low | out_high
drop __lo __hi out_low out_high qadj_raw
quietly count
di "Panel `radius' `spec' `outlier': `rows' rows before the outlier rule, " r(N) " after; `treated_cells' treated cells"
compress
