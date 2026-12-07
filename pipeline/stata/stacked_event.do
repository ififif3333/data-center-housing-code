* Stacked event study (Cengiz, Dube, Lindner and Zipperer 2019) on the Table 2 cell-year panel. One data set ("stack")
* per opening cohort g holds the cohort's treated cells and the never-treated cells over the years g-WINDOW_PRE ..
* g+WINDOW_POST; the stacks are appended and the regression has cell-by-stack and county-by-year-by-stack fixed
* effects, indicators for the event years -WINDOW_PRE..-2 and 0..WINDOW_POST (reference g-1, as Table 2), county
* clusters, each cell-year weighted equally (WEIGHTING=sales: by sales). Never-treated cells are the only controls, so
* every stack's comparison is clean by construction. CONTROL_SHARE (default 1) keeps a random share of the never-treated
* cells, the same cells in every stack. TREATED_SAMPLE = all | gm1obs as in twfe_event.do. WINDOW_PRE default 6,
* WINDOW_POST default 10. Outputs as twfe_event.do: aggregates.csv, events.csv, pretests.csv, status.csv, stacked.ster.
* LEVEL = panel (the Table 2 cell-year panel, the default) | txn (the transactions, PREP_DIR/txn_panel.dta, Table 2 hedonic
* first stage re-estimated as in twfe_event.do; WEIGHTING none = each transaction weighted equally, cellyear = aweight
* 1/transactions in the cell-year). At the transaction level every never-treated transaction is copied into each stack
* whose window holds its year, so CONTROL_SHARE < 1 (0.2 in the manuscript) keeps the stacked data within memory.
* STACK_WEIGHTS = none (default) | wing: the corrective stack weights of Wing, Freedman and Hollingsworth (2024),
*   by stack and event time: a treated row keeps its weight, a control row's weight is scaled so that at each event
*   time every cohort has the same share of the control weight as of the treated weight (control rows at a
*   stack-by-event-time without treated rows get weight 0 and are dropped).
* STACK_FE = county_year (default; county-by-year-by-stack) | year (year-by-stack, as the manuscript's Figure 4).
clear all
set more off
set maxvar 32767
set linesize 220
do 00_project_paths.do
local out : environment OUTDIR
local level : environment LEVEL
if "`level'" == "" local level panel
assert inlist("`level'", "panel", "txn")
local tsample : environment TREATED_SAMPLE
if "`tsample'" == "" local tsample all
assert inlist("`tsample'", "all", "gm1obs")
local weighting : environment WEIGHTING
if "`weighting'" == "" local weighting none
if "`level'" == "panel" assert inlist("`weighting'", "none", "sales")
else assert inlist("`weighting'", "none", "cellyear")
local share : environment CONTROL_SHARE
if "`share'" == "" local share 1
local wpre : environment WINDOW_PRE
if "`wpre'" == "" local wpre 6
local wpost : environment WINDOW_POST
if "`wpost'" == "" local wpost 10
assert `wpre' >= 2 & `wpost' >= 1
local sw : environment STACK_WEIGHTS
if "`sw'" == "" local sw none
assert inlist("`sw'", "none", "wing")
local sfe : environment STACK_FE
if "`sfe'" == "" local sfe county_year
assert inlist("`sfe'", "county_year", "year")
* SPEC = L40SQ (default) | HYP40SQ | COLO40SQ | HSO40SQ | NHO40SQ (added 23 November 2026): the L40SQ
*   clock restricted to one facility type exactly as in panel_rc.do and twfe_event.do (type-pure comparison: cells
*   whose first large opening within 1 km is of another type are dropped; the kept treated cells keep their opening
*   year; never-L40SQ cells are the controls). The transaction file carries only g_first, so at the transaction level
*   the type clocks are merged in from the cell-year panel (COMMON_PANEL_DTA), before the hedonic first stage.
local spec : environment SPEC
if "`spec'" == "" local spec L40SQ
assert inlist("`spec'", "L40SQ", "HYP40SQ", "COLO40SQ", "HSO40SQ", "NHO40SQ") | inlist("`spec'", "HYPLT100", "HYPGE100", "COLOLT100", "COLOGE100")
* COHORTS = "" (default: every opening cohort) | "lo-hi" (added 24 November 2026, the rule of panel_rc.do
*   and twfe_event.do): only the cells whose first opening falls in lo..hi stay treated, so only those cohorts get a stack;
*   the never-treated cells are unchanged. Applied after the hedonic first stage at the transaction level.
* SOURCE_ONLY = "" (default: every sale) | corelogic (added 24 November 2026, the rule of twfe_event.do;
*   LEVEL=txn only): only the sales recorded by CoreLogic stay (through October 2024), dropped BEFORE the hedonic first stage.
local common : environment COMMON_PANEL_DTA
local type_dropped_rows = 0
local source_dropped_rows = 0
local source_last_year = .
local src_only : environment SOURCE_ONLY
if "`src_only'" != "" assert "`level'" == "txn"
capture erase "`out'/task.complete"

local first_stage_N = .
local first_stage_dropped = 0
if "`level'" == "panel" {
    if "`spec'" == "L40SQ" use grid_id sale_year g_L40SQ n_sales state_county_num qadj_ln_price using "`common'", clear
    else {
        use grid_id sale_year g_L40SQ g_`spec' n_sales state_county_num qadj_ln_price using "`common'", clear
        quietly count if !missing(g_L40SQ) & (missing(g_`spec') | g_`spec' != g_L40SQ)
        local type_dropped_rows = r(N)
        di "SPEC `spec': " r(N) " cell-years whose first large opening is of another type are dropped"
        drop if !missing(g_L40SQ) & (missing(g_`spec') | g_`spec' != g_L40SQ)
        replace g_L40SQ = g_`spec'
        drop g_`spec'
    }
    isid grid_id sale_year
    drop if inrange(g_L40SQ, 1, 2005)
    gen int g_first = g_L40SQ
    replace g_first = 0 if missing(g_first) | g_first > 2025
    gen long txn_id = _n
    local w ""
    if "`weighting'" == "sales" local w "[aw = n_sales]"
}
else {
    local prep : environment PREP_DIR
    use "`prep'/txn_panel.dta", clear
    if "`spec'" != "L40SQ" {
        * the type clocks are properties of the cell, taken from the cell-year panel (as twfe_event.do)
        preserve
            use grid_id g_L40SQ g_`spec' using "`common'", clear
            bysort grid_id (g_L40SQ g_`spec'): keep if _n == 1
            tempfile cellspec
            save `cellspec'
        restore
        merge m:1 grid_id using `cellspec', keep(master match)
        quietly count if _merge == 1
        assert r(N) == 0
        drop _merge
        quietly count if !missing(g_L40SQ) & (missing(g_`spec') | g_`spec' != g_L40SQ)
        local type_dropped_rows = r(N)
        di "SPEC `spec': " r(N) " transactions of cells whose first large opening is of another type are dropped"
        drop if !missing(g_L40SQ) & (missing(g_`spec') | g_`spec' != g_L40SQ)
        * the kept treated cells have g_`spec' == g_L40SQ, so g_first (txn_prep.do) already is the `spec' clock
        assert g_first == cond(missing(g_`spec') | g_`spec' > 2025, 0, g_`spec')
        drop g_L40SQ g_`spec'
    }
    * SOURCE_ONLY (transactions only): the sales of one data source, before the hedonic first stage
    local src_only : environment SOURCE_ONLY
    if "`src_only'" != "" {
        assert "`src_only'" == "corelogic"
        local srclab : value label source_num
        if "`srclab'" == "" {
            di as error "SOURCE_ONLY needs the value label of source_num (the source names); txn_panel.dta has none"
            exit 198
        }
        decode source_num, gen(__src)
        gen byte __cl = strpos(lower(__src), "corelogic") > 0
        tab __src __cl, missing
        quietly count if __cl
        if r(N) == 0 {
            di as error "SOURCE_ONLY corelogic: no row has a source name containing corelogic"
            exit 2000
        }
        quietly count if !__cl
        local source_dropped_rows = r(N)
        quietly summarize sale_year if __cl
        local source_last_year = r(max)
        di "SOURCE_ONLY `src_only': " `source_dropped_rows' " transactions of other sources are dropped; the kept sales end in " `source_last_year'
        drop if !__cl
        drop __src __cl
    }
    local hedonic "h_age h_age2 h_lnbldg h_lnland h_beds h_baths h_rooms h_stories h_units hm_age hm_bldg hm_land hm_beds hm_baths hm_rooms hm_stories hm_units"
    * the Table 2 hedonic first stage on every transaction of the panel, before any sampling (as twfe_event.do)
    reghdfe ln_price `hedonic', absorb(month_fe source_year_fe county_year_fe) residuals(qadj_ln_price)
    local first_stage_N = e(N)
    quietly count if !e(sample)
    local first_stage_dropped = r(N)
    drop if !e(sample)
    assert !missing(qadj_ln_price)
    keep txn_id grid_id sale_year g_first state_county_num qadj_ln_price w_cell
    local w ""
    if "`weighting'" == "cellyear" local w "[aw = w_cell]"
}
local rows_in = _N

* ---- treated cells observed in the year before the opening; cell and cluster counts ----
gen byte __gm1 = (g_first > 0 & sale_year == g_first - 1)
bysort grid_id: egen byte has_gm1 = max(__gm1)
drop __gm1
preserve
    bysort grid_id: keep if _n == 1
    local cells = _N
    quietly count if g_first > 0
    local treated_cells = r(N)
    quietly count if g_first > 0 & has_gm1
    local treated_cells_gm1 = r(N)
    quietly tab state_county_num
    local clusters = r(r)
    quietly tab state_county_num if g_first > 0
    local treated_clusters = r(r)
restore
if "`tsample'" == "gm1obs" drop if g_first > 0 & !has_gm1

* ---- random share of the never-treated cells (one draw; the same cells in every stack) ----
bysort grid_id (txn_id): gen byte __first = (_n == 1)
quietly count if __first & g_first == 0
local control_cells_in = r(N)
if `share' < 1 {
    gen double __u = runiform() if __first
    bysort grid_id (txn_id): replace __u = __u[1]
    drop if g_first == 0 & __u > `share'
    drop __u
}
quietly count if __first & g_first == 0
local control_cells = r(N)
drop __first
* ---- COHORTS: after the draw above, so that the comparison cells are exactly those of the task without COHORTS ----
local cohort_range : environment COHORTS
local cohort_dropped_rows = 0
if "`cohort_range'" != "" {
    if !regexm("`cohort_range'", "^([0-9][0-9][0-9][0-9])-([0-9][0-9][0-9][0-9])$") {
        di as error "COHORTS must look like 2006-2020; got `cohort_range'"
        exit 198
    }
    local c_lo = real(regexs(1))
    local c_hi = real(regexs(2))
    assert `c_lo' <= `c_hi'
    quietly count if g_first > 0 & !inrange(g_first, `c_lo', `c_hi')
    local cohort_dropped_rows = r(N)
    di "COHORTS `cohort_range': " r(N) " rows of cells first treated in another year are dropped"
    drop if g_first > 0 & !inrange(g_first, `c_lo', `c_hi')
    quietly count if g_first > 0
    if r(N) == 0 {
        di as error "COHORTS `cohort_range' leaves no treated row"
        exit 2000
    }
    * the counts of the status file describe the sample that is estimated
    preserve
        bysort grid_id: keep if _n == 1
        local cells = _N
        quietly count if g_first > 0
        local treated_cells = r(N)
        quietly count if g_first > 0 & has_gm1
        local treated_cells_gm1 = r(N)
        quietly tab state_county_num
        local clusters = r(r)
        quietly tab state_county_num if g_first > 0
        local treated_clusters = r(r)
    restore
}
local rows = _N
quietly count if g_first > 0
local treated_rows = r(N)
quietly count if g_first > 0 & sale_year >= g_first
local treated_rows_post = r(N)

* ---- stacks: a treated row goes to its cohort's stack, a never-treated row to every stack whose window holds its year ----
quietly levelsof g_first if g_first > 0, local(cohorts)
local stacks : word count `cohorts'
gen int stack = g_first if g_first > 0
drop if g_first > 0 & !inrange(sale_year, g_first - `wpre', g_first + `wpost')
expand `stacks' if g_first == 0
bysort txn_id: replace stack = real(word("`cohorts'", _n)) if g_first == 0
assert !missing(stack)
drop if g_first == 0 & !inrange(sale_year, stack - `wpre', stack + `wpost')
local rows_stacked = _N
quietly count if g_first > 0 & sale_year >= g_first
local treated_rows_post_stacked = r(N)
gen int rel = sale_year - stack if g_first > 0
gen int rel_all = sale_year - stack
egen long cell_stack_fe = group(stack grid_id)
if "`sfe'" == "county_year" egen long time_stack_fe = group(stack state_county_num sale_year)
else egen long time_stack_fe = group(stack sale_year)

* ---- event-time indicators (never-treated: all zero; reference g-1) ----
local evars ""
forvalues k = `wpre'(-1)2 {
    gen byte ev_m`k' = (rel == -`k') if g_first > 0
    local evars "`evars' ev_m`k'"
}
forvalues k = 0/`wpost' {
    gen byte ev_`k' = (rel == `k') if g_first > 0
    local evars "`evars' ev_`k'"
}
foreach v of local evars {
    replace `v' = 0 if g_first == 0
}

* ---- corrective stack weights (Wing, Freedman and Hollingsworth 2024), by stack and event time ----
local rows_zero_w = 0
local w_min = .
local w_max = .
if "`sw'" == "wing" {
    gen double base_w = 1
    if "`weighting'" == "sales" replace base_w = n_sales
    if "`weighting'" == "cellyear" replace base_w = w_cell
    gen byte __tr = (g_first > 0)
    bysort stack rel_all: egen double __nT = total(base_w * __tr)
    bysort stack rel_all: egen double __nC = total(base_w * (1 - __tr))
    bysort rel_all: egen double __NT = total(base_w * __tr)
    bysort rel_all: egen double __NC = total(base_w * (1 - __tr))
    * the total control weight at each event time is unchanged; only its split across cohorts changes
    gen double w_stack = cond(__tr, 1, cond(__nT > 0 & __NT > 0 & __nC > 0, (__nT / __NT) / (__nC / __NC), 0))
    quietly count if w_stack == 0
    local rows_zero_w = r(N)
    quietly summarize w_stack if !__tr & w_stack > 0
    local w_min = r(min)
    local w_max = r(max)
    drop if w_stack == 0
    gen double reg_w = base_w * w_stack
    local w "[aw = reg_w]"
    drop __tr __nT __nC __NT __NC
}

* ---- The estimator ------------------------------------------------------------------------------------
reghdfe qadj_ln_price `evars' `w', absorb(cell_stack_fe time_stack_fe) cluster(state_county_num)
estimates store STACKED
local N = e(N)
local singletons = e(N_singletons)
if missing(`singletons') local singletons = 0
local names : colnames e(b)
tempname A E P
tempfile agg ev pre
postfile `A' str12 window double b se p lb ub terms using `agg', replace
postfile `E' str12 term double event_time b se p lb ub using `ev', replace
postfile `P' str40 statistic double value using `pre', replace
foreach rng in "1 3" "1 5" "6 10" "0 10" {
    tokenize `rng'
    local a `1'
    local b `2'
    local expr ""
    local n 0
    forvalues h = `a'/`b' {
        if `: list posof "ev_`h'" in names' > 0 & !missing(_b[ev_`h']) & _b[ev_`h'] != 0 {
            if "`expr'" == "" local expr "ev_`h'"
            else local expr "`expr' + ev_`h'"
            local ++n
        }
    }
    local wname "years_`a'_`b'"
    if "`rng'" == "0 10" local wname "simple"
    if `n' > 0 {
        lincom (`expr')/`n'
        post `A' ("`wname'") (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (`n')
    }
    else post `A' ("`wname'") (.) (.) (.) (.) (.) (0)
}
foreach term of local names {
    local k = .
    if regexm("`term'", "^ev_([0-9]+)$") local k = real(regexs(1))
    if regexm("`term'", "^ev_m([0-9]+)$") local k = -real(regexs(1))
    if missing(`k') continue
    lincom `term'
    post `E' ("`term'") (`k') (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub))
}
* the Table 2 pre-test: joint tests of the -5..-2, -3..-2 and -6..-2 indicators (-6 is the year here, not a bin)
foreach rng in "5 2" "3 2" "6 2" {
    local hi : word 1 of `rng'
    local lo : word 2 of `rng'
    if `hi' > `wpre' continue
    local terms ""
    forvalues k = `lo'/`hi' {
        local terms "`terms' ev_m`k'"
    }
    local p = .
    local chi = .
    capture test `terms'
    if !_rc {
        local p = r(p)
        local chi = r(F)
    }
    post `P' ("event_pre_p_m`hi'_m`lo'") (`p')
    post `P' ("event_pre_F_m`hi'_m`lo'") (`chi')
}
postclose `A'
postclose `E'
postclose `P'
estimates save "`out'/stacked.ster", replace
use `agg', clear
export delimited using "`out'/aggregates.csv", replace
use `ev', clear
export delimited using "`out'/events.csv", replace
use `pre', clear
export delimited using "`out'/pretests.csv", replace
clear
set obs 1
gen str8 level = "`level'"
gen str8 estimator = "stacked"
gen str12 weighting = "`weighting'"
gen str12 fe_level = "grid"
gen str8 base = "gm1"
gen str8 treated_sample = "`tsample'"
gen str12 spec = "`spec'"
gen double type_dropped_rows = `type_dropped_rows'
gen str12 cohorts = "`cohort_range'"
gen double cohort_dropped_rows = `cohort_dropped_rows'
gen str12 source_only = "`src_only'"
gen double source_dropped_rows = `source_dropped_rows'
gen double source_last_year = `source_last_year'
gen str12 stack_weights = "`sw'"
gen str12 stack_fe = "`sfe'"
gen byte skipped = 0
gen str8 outcome = "resid"
gen double first_stage_N = `first_stage_N'
gen double first_stage_dropped = `first_stage_dropped'
gen double control_share = `share'
gen str8 control_sampling = "cell"
gen double control_cells_in = `control_cells_in'
gen double control_cells = `control_cells'
gen double stacks = `stacks'
gen double rows_zero_weight = `rows_zero_w'
gen double wing_w_min = `w_min'
gen double wing_w_max = `w_max'
gen double window_pre = `wpre'
gen double window_post = `wpost'
gen double rows_in = `rows_in'
gen double dropped_missing_zip = 0
gen double rows = `rows'
gen double rows_stacked = `rows_stacked'
gen double treated_rows = `treated_rows'
gen double treated_rows_post = `treated_rows_post'
gen double treated_rows_post_stacked = `treated_rows_post_stacked'
gen double cells = `cells'
gen double treated_cells = `treated_cells'
gen double treated_cells_gm1 = `treated_cells_gm1'
gen double clusters = `clusters'
gen double treated_clusters = `treated_clusters'
gen double N_used = `N'
gen double singletons_dropped = `singletons'
format rows_in dropped_missing_zip rows rows_stacked rows_zero_weight treated_rows treated_rows_post treated_rows_post_stacked cells treated_cells treated_cells_gm1 clusters treated_clusters N_used control_cells_in control_cells first_stage_N first_stage_dropped singletons_dropped stacks window_pre window_post type_dropped_rows cohort_dropped_rows %12.0f
export delimited using "`out'/status.csv", replace
file open M using "`out'/task.complete", write replace
file write M "complete" _n
file close M
