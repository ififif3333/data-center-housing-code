* Loads the Table 3 L40SQ cell-year panel and replaces the opening clock by an announcement clock from inputs/mapping_ann.csv.
* VARIANT  ANNKNOWN  g = g_ann_known,  cells with drop_known==1 removed
*          ANNSOLID  g = g_ann_solid,  cells with drop_solid==1 removed
*          ANNIMPUTE g = g_ann_impute, cells with drop_impute==1 removed
*          OPENSAME  g = opening clock (g_L40SQ of the panel), cells with drop_known==1 removed
* Everything else is the Table 3 rule set: clock in 1..2005 dropped, clock after 2025 untreated.
local out : environment OUTDIR
local spec : environment TYPE_SPEC
local variant : environment VARIANT
assert "`spec'"=="L40SQ"
assert inlist("`variant'","ANNKNOWN","ANNSOLID","ANNIMPUTE","OPENSAME")
local panel : environment COMMON_PANEL
local admission : environment ADMISSION_CSV
local mapping : environment MAPPING_ANN
import delimited using "`admission'", clear stringcols(1) case(preserve)
keep if spec=="`spec'"
assert _N==1
local expected_rows_all=panel_rows[1]
import delimited using "`mapping'", clear case(preserve)
keep grid_id g_open g_ann_known g_ann_solid g_ann_impute drop_known drop_solid drop_impute
isid grid_id
tempfile map
save `map'
use grid_id sale_year state_county_num qadj_ln_price ln_price_mean n_sales g_`spec' using "`panel'", clear
merge m:1 grid_id using `map', keep(master match)
assert _merge==3
drop _merge
* the mapping's opening clock must agree with the panel's
assert (g_open==g_`spec') | (missing(g_open) & missing(g_`spec'))
if "`variant'"=="ANNKNOWN" {
    local gcol g_ann_known
    local dcol drop_known
}
if "`variant'"=="ANNSOLID" {
    local gcol g_ann_solid
    local dcol drop_solid
}
if "`variant'"=="ANNIMPUTE" {
    local gcol g_ann_impute
    local dcol drop_impute
}
if "`variant'"=="OPENSAME" {
    local gcol g_`spec'
    local dcol drop_known
}
quietly count
local rows_all=r(N)
drop if `dcol'==1
quietly count
local rows_kept=r(N)
gen double g_clock=`gcol'
drop if inrange(g_clock,1,2005)
gen int g_first=g_clock
replace g_first=0 if missing(g_clock) | g_clock>2025
drop g_clock g_open g_ann_known g_ann_solid g_ann_impute drop_known drop_solid drop_impute g_`spec'
assert !missing(qadj_ln_price,ln_price_mean,state_county_num,n_sales)
isid grid_id sale_year
egen byte __t=tag(grid_id) if g_first>0
quietly count if __t==1
local treated_cells_task=r(N)
drop __t
quietly count
local rows_task=r(N)
di "panel rows `rows_all'; after dropping cells with unknown announcement years: `rows_kept'; after the 2005 rule: `rows_task' (treated cells `treated_cells_task')"
