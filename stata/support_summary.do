* Support of the first-opening estimates and prices in the treated cells (added 23 November 2026).
* No estimation. For each facility-type clock this applies the sample rule of panel_rc.do (the 2005 rule and, for the
* type clocks, the type-pure rule) to the cell-year panel of the run and reports, for the treated cells:
*   the numbers of cells, counties, states, opening cohorts and trigger sites;
*   how many cells have a price in the year before the opening and in at least one of years 1-5 ('short': the cells that
*   identify the years 1-5 average of the panel estimator, which compares a cell with itself in year -1) or in at
*   least one of years 6-10 ('long'), with their counties, cohorts and trigger sites;
*   the numbers of sales by period and the sale prices before the opening (2024 dollars: exp(ln_price), ln_price being
*   the log of the CPI-deflated price of the pool).
* Outputs: support_by_spec.csv (one row per clock), support_cells.csv (one row per treated cell and clock),
*          support_sites.csv (one row per trigger site and clock), support_by_state.csv.
* The figure notes and the loss calculation of the manuscript read these files; nothing here enters an estimate.
clear all
set more off
set linesize 220
do 00_project_paths.do
local common : environment COMMON_PANEL_DTA
local prep : environment PREP_DIR
local out : environment OUTDIR
confirm file "`common'"
confirm file "`prep'/txn_panel.dta"
confirm file "`prep'/trigger_sites.csv"
capture erase "`out'/task.complete"

capture program drop ndistinct
program define ndistinct, rclass
    syntax varname [if]
    tempvar tag
    quietly egen byte `tag' = tag(`varlist') `if'
    quietly count if `tag' == 1
    return scalar n = r(N)
end

import delimited using "`prep'/trigger_sites.csv", clear varnames(1) case(lower)
keep spec grid_id site_id
capture confirm string variable site_id
if _rc tostring site_id, replace
capture confirm numeric variable grid_id
if _rc destring grid_id, replace
duplicates drop
tempfile trig
save `trig'

tempname S
tempfile summary allcells allsites allstates
postfile `S' str10 spec double(treated_cells treated_counties treated_states cohorts cohort_min cohort_max trigger_sites cells_with_base ///
    short_cells short_counties short_states short_cohorts short_sites short_largest_site_share ///
    long_cells long_counties long_cohorts long_sites cell_years sales_panel ///
    sales_all sales_pre sales_m5_m1 sales_m1 sales_0 sales_1_5 sales_6_10 ///
    price_n_m5_m1 price_median_m5_m1 price_mean_m5_m1 price_p25_m5_m1 price_p75_m5_m1 price_median_m1 price_median_pre price_median_1_5 ///
    price_n_m5_m1_short price_median_m5_m1_short) using `summary', replace
local first 1
foreach spec in L40SQ HYP40SQ HSO40SQ COLO40SQ NHO40SQ {
    * ---- the treated cells of this clock: exactly the rule of panel_rc.do ----
    if "`spec'" == "L40SQ" {
        use grid_id sale_year g_L40SQ n_sales state_county_num state using "`common'", clear
    }
    else {
        use grid_id sale_year g_L40SQ g_`spec' n_sales state_county_num state using "`common'", clear
        drop if !missing(g_L40SQ) & (missing(g_`spec') | g_`spec' != g_L40SQ)
        replace g_L40SQ = g_`spec'
        drop g_`spec'
    }
    isid grid_id sale_year
    drop if inrange(g_L40SQ, 1, 2005)
    gen int g_first = g_L40SQ
    replace g_first = 0 if missing(g_first) | g_first > 2025
    keep if g_first > 0
    if _N == 0 {
        di "SPEC `spec': no treated cells"
        continue
    }
    gen int rel = sale_year - g_first
    gen byte has_base = rel == -1
    gen byte has_15 = inrange(rel, 1, 5)
    gen byte has_610 = inrange(rel, 6, 10)
    gen byte has_pre = inrange(rel, -5, -2)
    collapse (first) g_first state state_county_num (max) has_base has_15 has_610 has_pre (sum) sales_panel = n_sales (count) cell_years = sale_year, by(grid_id)
    gen byte is_short = has_base & has_15
    gen byte is_long = has_base & has_610
    gen str10 spec = "`spec'"
    tempfile cells
    save `cells'
    quietly count
    local treated_cells = r(N)
    ndistinct state_county_num
    local treated_counties = r(n)
    ndistinct state
    local treated_states = r(n)
    ndistinct g_first
    local cohorts = r(n)
    quietly summarize g_first
    local cohort_min = r(min)
    local cohort_max = r(max)
    quietly count if has_base
    local cells_with_base = r(N)
    foreach k in short long {
        quietly count if is_`k'
        local `k'_cells = r(N)
        ndistinct state_county_num if is_`k'
        local `k'_counties = r(n)
        ndistinct g_first if is_`k'
        local `k'_cohorts = r(n)
    }
    ndistinct state if is_short
    local short_states = r(n)
    quietly summarize cell_years
    local cell_years = r(sum)
    quietly summarize sales_panel
    local sales_panel = r(sum)
    * ---- by state ----
    preserve
        gen byte one = 1
        collapse (sum) treated_cells = one short_cells = is_short long_cells = is_long sales_panel, by(state)
        gen str10 spec = "`spec'"
        tempfile st
        save `st'
    restore
    * ---- trigger sites: the sites of this clock that open in the cell's first year within 1 km ----
    use `trig', clear
    keep if spec == "`spec'"
    drop spec
    joinby grid_id using `cells'
    local trigger_sites = 0
    local short_sites = 0
    local long_sites = 0
    local share = .
    if _N > 0 {
        ndistinct site_id
        local trigger_sites = r(n)
        ndistinct site_id if is_short
        local short_sites = r(n)
        ndistinct site_id if is_long
        local long_sites = r(n)
        gen byte one = 1
        collapse (sum) cells = one short_cells = is_short long_cells = is_long (first) state, by(site_id)
        quietly summarize short_cells
        if `short_cells' > 0 local share = r(max)/`short_cells'
        gen str10 spec = "`spec'"
        tempfile si
        save `si'
    }
    * ---- sales and prices of the treated cells ----
    use grid_id sale_year ln_price using "`prep'/txn_panel.dta", clear
    merge m:1 grid_id using `cells', keep(match) nogenerate keepusing(g_first is_short)
    gen int rel = sale_year - g_first
    gen double price = exp(ln_price)
    quietly count
    local sales_all = r(N)
    quietly count if rel < 0
    local sales_pre = r(N)
    quietly count if inrange(rel, -5, -1)
    local sales_m5_m1 = r(N)
    quietly count if rel == -1
    local sales_m1 = r(N)
    quietly count if rel == 0
    local sales_0 = r(N)
    quietly count if inrange(rel, 1, 5)
    local sales_1_5 = r(N)
    quietly count if inrange(rel, 6, 10)
    local sales_6_10 = r(N)
    foreach c in n_m5_m1 median_m5_m1 mean_m5_m1 p25_m5_m1 p75_m5_m1 median_m1 median_pre median_1_5 n_m5_m1_short median_m5_m1_short {
        local price_`c' = .
    }
    local price_n_m5_m1 = 0
    local price_n_m5_m1_short = 0
    if `sales_m5_m1' > 0 {
        quietly summarize price if inrange(rel, -5, -1), detail
        local price_n_m5_m1 = r(N)
        local price_median_m5_m1 = r(p50)
        local price_mean_m5_m1 = r(mean)
        local price_p25_m5_m1 = r(p25)
        local price_p75_m5_m1 = r(p75)
    }
    if `sales_m1' > 0 {
        quietly summarize price if rel == -1, detail
        local price_median_m1 = r(p50)
    }
    if `sales_pre' > 0 {
        quietly summarize price if rel < 0, detail
        local price_median_pre = r(p50)
    }
    if `sales_1_5' > 0 {
        quietly summarize price if inrange(rel, 1, 5), detail
        local price_median_1_5 = r(p50)
    }
    quietly count if inrange(rel, -5, -1) & is_short
    if r(N) > 0 {
        quietly summarize price if inrange(rel, -5, -1) & is_short, detail
        local price_n_m5_m1_short = r(N)
        local price_median_m5_m1_short = r(p50)
    }
    post `S' ("`spec'") (`treated_cells') (`treated_counties') (`treated_states') (`cohorts') (`cohort_min') (`cohort_max') (`trigger_sites') (`cells_with_base') ///
        (`short_cells') (`short_counties') (`short_states') (`short_cohorts') (`short_sites') (`share') ///
        (`long_cells') (`long_counties') (`long_cohorts') (`long_sites') (`cell_years') (`sales_panel') ///
        (`sales_all') (`sales_pre') (`sales_m5_m1') (`sales_m1') (`sales_0') (`sales_1_5') (`sales_6_10') ///
        (`price_n_m5_m1') (`price_median_m5_m1') (`price_mean_m5_m1') (`price_p25_m5_m1') (`price_p75_m5_m1') (`price_median_m1') (`price_median_pre') (`price_median_1_5') ///
        (`price_n_m5_m1_short') (`price_median_m5_m1_short')
    di "SPEC `spec': treated cells `treated_cells' in `treated_counties' counties, trigger sites `trigger_sites'; short cells `short_cells' (`short_counties' counties, `short_sites' sites); median price years -5..-1 " %12.0f `price_median_m5_m1'
    * ---- append the cell, site and state files of this clock ----
    use `cells', clear
    if !`first' append using `allcells'
    save `allcells', replace
    use `st', clear
    if !`first' append using `allstates'
    save `allstates', replace
    if `trigger_sites' > 0 {
        use `si', clear
        capture confirm file `allsites'
        if !_rc append using `allsites'
        save `allsites', replace
    }
    local first 0
}
postclose `S'
assert !`first'
use `summary', clear
format treated_cells-sales_6_10 price_n_m5_m1 price_n_m5_m1_short %14.0f
format price_median_m5_m1 price_mean_m5_m1 price_p25_m5_m1 price_p75_m5_m1 price_median_m1 price_median_pre price_median_1_5 price_median_m5_m1_short %14.2f
format short_largest_site_share %9.4f
export delimited using "`out'/support_by_spec.csv", replace
list spec treated_cells treated_counties trigger_sites short_cells short_counties short_sites long_cells price_median_m5_m1, noobs
use `allcells', clear
order spec grid_id state state_county_num g_first has_base has_15 has_610 has_pre is_short is_long cell_years sales_panel
sort spec grid_id
export delimited using "`out'/support_cells.csv", replace
capture confirm file `allsites'
if !_rc {
    use `allsites', clear
    order spec site_id state cells short_cells long_cells
    sort spec site_id
    export delimited using "`out'/support_sites.csv", replace
}
use `allstates', clear
order spec state treated_cells short_cells long_cells sales_panel
sort spec state
export delimited using "`out'/support_by_state.csv", replace
file open M using "`out'/task.complete", write replace
file write M "complete" _n
file close M
