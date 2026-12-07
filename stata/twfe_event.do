* Two-way fixed-effects event study with cell (or ZIP) and county-by-year fixed effects on the Table 2 hedonic
* first-stage residual: the direct "transaction-level hedonic DiD with cell FE + county x year FE". With 483 treated
* cells among 532 thousand the fixed effects are pinned down by the never-treated cells, so the staggered-adoption
* contamination of TWFE event studies is negligible here; the point of the task is the BASE option:
*   BASE = gm1    : reference year = the year before the opening (g-1), as in Table 2 (csdid, long2): indicators for
*                   <= -6 (binned), -5..-2, 0..10, >= 11 (binned); the joint test of -5..-2 is the Table 2 pre-test.
*   BASE = allpre : reference = every pre-opening year, as in the imputation (BJS) estimator: indicators 0..10, >= 11.
* TREATED_SAMPLE = all | gm1obs (keep only the treated cells observed in the year before the opening, the cells that
*   enter Table 2's pair-balanced within-cell changes; never-treated cells always kept).
* LEVEL = panel (the Table 2 cell-year panel, COMMON_PANEL_DTA; WEIGHTING none or sales)
*       | txn   (the transactions, PREP_DIR/txn_panel.dta, first stage re-estimated as in txn_bjs.do OUTCOME=resid;
*                WEIGHTING none = each transaction weighted equally, cellyear = aweight 1/transactions in the cell-year,
*                which matches the panel regression with each cell-year weighted equally up to the re-estimated first stage).
* FE_LEVEL (the unit fixed effect beside county x year):
*   grid          cell FE for every observation (the within-cell design; panel or txn)
*   zip           ZIP FE for every transaction and no treated-cell effect (txn only): the event coefficients then also
*                 carry the treated cells' pre-opening level relative to their ZIP (the -6..-2 coefficients show it),
*                 so this is not a difference-in-differences; kept for reference only
*   zip_tcell     each treated cell keeps its own FE, never-treated transactions get a ZIP FE (txn only): a ZIP-level
*                 comparison group that still removes the treated cells' own pre-opening level
*   zip_tgroup    ZIP FE for every transaction plus one indicator for the treated cells (a common premium; txn only)
*   county_tcell  each treated cell keeps its own FE, never-treated units get a county FE (redundant with county x year):
*                 the treated cells against the rest of their county (panel or txn)
* CONTROL_SHARE (txn only, default 1): random share of never-treated cells kept.
* TURNOVER_TERCILE (panel only, default none): 1 | 2 | 3 keeps only the treated cells in that third of sales per
*   calendar year over 2005-2025 (thirds of equal size among the treated cells after the 2005 rule, ties broken by
*   cell id; never-treated cells all kept). Whether the effect differs by turnover is what separates the
*   transaction-equal from the cell-year-equal estimates.
* SPEC = L40SQ (default) | HYP40SQ | COLO40SQ | HSO40SQ | NHO40SQ (added 6 November 2026): the L40SQ clock restricted to
*   one facility type, exactly as panel_rc.do (type-pure comparison: cells whose first large opening within 1 km is of
*   another type are dropped; the kept treated cells keep their opening year; never-L40SQ cells are the controls). The
*   transaction file carries only g_first, so the type clocks are merged in from the cell-year panel (COMMON_PANEL_DTA).
*   Also HYPLT100 | HYPGE100 | COLOLT100 | COLOGE100 (added 24 November 2026): the type clock split at
*   100 MW of reported capacity, same rule (cells whose first large opening is of another type or band are dropped).
* STATE_SUBSET = all (default) | old (the states in OLD_STATES) | new (the other states of the pool); applied before the
*   transaction first stage, so that stage is re-estimated on the subset.
* COHORTS = "" (default: every opening cohort) | "lo-hi" (added 24 November 2026, the rule of panel_rc.do):
*   only the cells whose first opening falls in lo..hi stay treated; the cells first treated in another year through 2025
*   leave the sample, the never-treated cells are unchanged. At the transaction level the rule is applied after the hedonic
*   first stage, so the adjusted prices are those of the task without COHORTS. Event years with no observation (years 5-10
*   for cohorts 2021-2025) are omitted by reghdfe and left out of the window averages.
* STATE_SUBSET also takes only:XX and drop:XX (added 25 November 2026, Supplementary Note N4: one state removed at a time).
* SPEC = HRAW40 (added 25 November 2026): HYPERSCALE sites of at least 40 MW whatever their floor area; the type-pure rule and
*   the clock then use L40 (all sites of at least 40 MW) in place of L40SQ, as in panel_rc.do.
* NEW_HOMES = "" (default) | drop (added 25 November 2026, Supplementary Note N4, the rule of Table N4-C3; LEVEL=txn only): the
*   sales of homes less than two years old at the time of sale are removed before the hedonic first stage; sales with an
*   unknown building age are kept.
* COVARIATES = "" (default) | none | lin | q5 (added 26 November 2026; Supplementary Note N4, the check of Table N4-C18 in this
*   design): year effects that differ with the Census 2000 characteristics of the tract that contains the cell centre (the four
*   of panel_rc.do: log population density, minority share, renter share, log median household income; COVARIATES_CSV, cells
*   with all four only). The rule is applied after the hedonic first stage, so the adjusted prices are those of the task
*   without COVARIATES; the cell and county-by-year effects stay.
*     none  no covariates, on the rows of cells with complete characteristics (what the sample restriction alone does)
*     lin   a separate linear effect of each characteristic in every sale year (absorbed slopes, i.sale_year#c.x)
*     q5    a separate year effect for each fifth of each characteristic (fifths of the cells of the sample; absorbed)
* SOURCE_ONLY = "" (default: every sale) | corelogic (added 24 November 2026: the data source; LEVEL=txn
*   only): only the sales recorded by CoreLogic stay (its records end in October 2024); the sales taken from ATTOM
*   (November 2024 onward) are dropped BEFORE the hedonic first stage, so the adjusted prices, the fixed effects and the
*   event study are all built from CoreLogic records. The cells keep their recorded opening year: a cell that opens after
*   the last CoreLogic sale has pre-opening sales only.
* ONE_STEP = "" (default) | 1 (added 1 December 2026; LEVEL=txn, FE_LEVEL=grid, WEIGHTING=none, BASE=gm1, no COVARIATES): the two
*   stages in one regression. By default the outcome is the residual of the hedonic first stage (ln_price on the housing
*   characteristics with month, data-source-by-year and county-by-year effects), and the event study of that residual has cell
*   and county-by-year effects; the housing characteristics and the month and data-source-by-year effects are not in the second
*   regression. A residual used as the outcome in this way can bias the coefficients and the standard errors of the second
*   regression (Chen, Hribar and Melessa 2018, Journal of Accounting Research). With ONE_STEP=1 the event-time indicators, the
*   housing characteristics and the four sets of effects (cell, county-by-year, month, data-source-by-year) enter one regression
*   of ln_price. The first stage is still run before it, exactly as in every other task, so the rows offered to the regression
*   are those of the two-step task; its coefficients on the housing characteristics are written beside those of the one
*   regression (onestep_hedonic.csv). outcome in status.csv is then "onestep". Without ONE_STEP the program runs as before.
*   ONESTEP_CHECK = 1 (the local test only): two more regressions on the rows of the one regression. (a) the month and
*   data-source-by-year effects written out as regressors instead of absorbed; (b) the residual of a first stage estimated on
*   these rows, regressed on the event-time indicators and the housing characteristics with the four sets of effects (the
*   first-stage regressors added to the second stage, which is the same estimate by the Frisch-Waugh-Lovell theorem). The
*   event coefficients of both must agree with the one regression (onestep_check.txt).
* HET_GROUP = "" (default) | urban | rural (added 2 December 2026; LEVEL=txn, FE_LEVEL=grid, WEIGHTING=none, CONTROL_SHARE=1, no
*   COVARIATES, no ONE_STEP): only the sales of the cells of one group of het_csdid.do HET_VAR=urban stay, treated and comparison
*   cells alike. urban = the tract that contains the cell centre had at least 1,000 persons per square mile in 2000
*   (ln_pop_density_2000 of COVARIATES_CSV, the log of persons per square kilometre); rural = fewer; the sales of cells without
*   the value leave. The rule is applied after the hedonic first stage, so the adjusted prices are those of the task without
*   HET_GROUP; the cell and county-by-year effects are estimated on the sales of the group. het_group.csv records the sales, the
*   cells and the treated cells on each side of the rule. In status.csv the rows, the cells, the treated cells and the two counts
*   of comparison cells are those of the group; its columns are unchanged. Without HET_GROUP the program runs as before.
* HET_SPLIT = "" (default) | income | homevalue | minority | urban (added 6 December 2026; LEVEL=txn, FE_LEVEL=grid, WEIGHTING=none,
*   BASE=gm1, TREATED_SAMPLE=all, every state): the two groups of cells of het_csdid.do (Supplementary Note N8) in the
*   individual-sales design, in ONE regression. The cells are split as in the grid task of the same run, whose folder is
*   HET_GRID_DIR (<run>/HET_HYP_<SPLIT>): its cutoff is read from het_groups.csv and status.csv, not computed again, and it is
*   compared with the Census 2000 characteristic of the cell (COVARIATES_CSV) in the way het_csdid.do compares it: "hi" = above
*   the cutoff, "lo" = at or below it; urban: "hi" = at least the cutoff. The cutoff enters the comparison as the text that the
*   grid task wrote (16 significant digits), because that is the number het_csdid.do itself compared with; cells whose value
*   equals the median fall on the side on which that task put them. The sales of cells without the value leave. The rule is
*   applied after the hedonic first stage, so the adjusted prices are those of the task without HET_SPLIT.
*   The regression: every event-time indicator enters once for each group, and the county-by-year effect is taken by group (the
*   cell effect needs nothing, a cell belongs to one group). The coefficients of a group are therefore those of the event study
*   on the sales of that group alone, and the county-clustered covariance of the one regression gives the standard error of
*   the difference between the groups (two groups can share a county, so their variances cannot simply be added).
*   Files: het_groups.csv, het_estimates.csv, het_events.csv and het_differences.csv with the columns of het_csdid.do and a few
*   more at the end; het_event_covariance.csv (the covariance of the event coefficients of both groups); twfe.ster; status.csv
*   with het_split, het_variable, het_cutoff and het_dropped_rows (written only with HET_SPLIT; its rows, cells and treated
*   cells are those of the two groups together). aggregates.csv, events.csv and pretests.csv are not written. Not with ONE_STEP,
*   ANN_CLOCK, COHORTS, COVARIATES, COV_SET, HET_GROUP, NEW_HOMES, SOURCE_ONLY, a state subset or a CONTROL_SHARE below 1.
*   Without HET_SPLIT the program runs as before.
clear all
set more off
set maxvar 32767
set linesize 220
do 00_project_paths.do
capture program drop keep_state_subset
program define keep_state_subset
    * keep_state_subset <all|old|new|only:XX|drop:XX> "<OLD_STATES>" ; needs the string variable state
    args subset old_states
    if "`subset'" == "all" exit
    confirm string variable state
    if regexm("`subset'", "^(only|drop):([A-Z][A-Z])$") {
        local kind = regexs(1)
        local st = regexs(2)
        quietly count if state == "`st'"
        if r(N) == 0 {
            di as error "STATE_SUBSET `subset': the sample has no row of state `st'"
            exit 2000
        }
        if "`kind'" == "only" keep if state == "`st'"
        else drop if state == "`st'"
        exit
    }
    assert "`old_states'" != ""
    tempvar old
    gen byte `old' = strpos(" `old_states' ", " " + state + " ") > 0
    if "`subset'" == "old" keep if `old'
    else keep if !`old'
    drop `old'
    if _N == 0 {
        di as error "STATE_SUBSET `subset' leaves no rows"
        exit 2000
    }
end
local out : environment OUTDIR
local level : environment LEVEL
if "`level'" == "" local level panel
assert inlist("`level'", "panel", "txn")
local base : environment BASE
if "`base'" == "" local base gm1
assert inlist("`base'", "gm1", "allpre")
local tsample : environment TREATED_SAMPLE
if "`tsample'" == "" local tsample all
assert inlist("`tsample'", "all", "gm1obs")
local weighting : environment WEIGHTING
if "`weighting'" == "" local weighting none
local fe_level : environment FE_LEVEL
if "`fe_level'" == "" local fe_level grid
local share : environment CONTROL_SHARE
if "`share'" == "" local share 1
local tercile : environment TURNOVER_TERCILE
if "`tercile'" == "" local tercile 0
assert inlist(`tercile', 0, 1, 2, 3)
if `tercile' > 0 assert "`level'" == "panel"
local spec : environment SPEC
if "`spec'" == "" local spec L40SQ
assert inlist("`spec'", "L40SQ", "HYP40SQ", "COLO40SQ", "HSO40SQ", "NHO40SQ") | inlist("`spec'", "HYPLT100", "HYPGE100", "COLOLT100", "COLOGE100", "HRAW40")
* the clock of all large sites that the type clock is compared with: L40SQ, or L40 for the capacity-only definition (HRAW40)
local allclock "L40SQ"
if "`spec'" == "HRAW40" local allclock "L40"
local subset : environment STATE_SUBSET
if "`subset'" == "" local subset all
assert inlist("`subset'", "all", "old", "new") | regexm("`subset'", "^(only|drop):[A-Z][A-Z]$")
local old_states : environment OLD_STATES
local common : environment COMMON_PANEL_DTA
local type_dropped_rows = 0
local source_dropped_rows = 0
local source_last_year = .
local src_only : environment SOURCE_ONLY
if "`src_only'" != "" assert "`level'" == "txn"
local new_home_dropped_rows = 0
local new_homes : environment NEW_HOMES
if "`new_homes'" != "" assert "`level'" == "txn"
local onestep : environment ONE_STEP
if "`onestep'" == "" local onestep 0
assert inlist("`onestep'", "0", "1")
if `onestep' assert "`level'" == "txn" & "`fe_level'" == "grid" & "`weighting'" == "none" & "`base'" == "gm1" & "`tsample'" == "all"
capture erase "`out'/task.complete"
* ---- HET_SPLIT: the switch and the grid task that it follows are checked before any data are read ----
local hetsplit : environment HET_SPLIT
local het_dropped_rows = 0
if "`hetsplit'" != "" {
    if !inlist("`hetsplit'", "income", "homevalue", "minority", "urban") {
        di as error "HET_SPLIT must be empty, income, homevalue, minority or urban; got `hetsplit'"
        exit 198
    }
    local hetx1 : environment COHORTS
    local hetx2 : environment COVARIATES
    local hetx3 : environment COV_SET
    local hetx4 : environment HET_GROUP
    local hetx5 : environment ANN_CLOCK
    if "`level'" != "txn" | "`fe_level'" != "grid" | "`weighting'" != "none" | "`base'" != "gm1" | "`tsample'" != "all" | "`subset'" != "all" | `share' != 1 | `onestep' | "`src_only'`new_homes'`hetx1'`hetx2'`hetx3'`hetx4'`hetx5'" != "" {
        di as error "HET_SPLIT needs LEVEL=txn, FE_LEVEL=grid, WEIGHTING=none, BASE=gm1, TREATED_SAMPLE=all, STATE_SUBSET=all and CONTROL_SHARE=1, without ONE_STEP, ANN_CLOCK, COHORTS, COVARIATES, COV_SET, HET_GROUP, NEW_HOMES or SOURCE_ONLY"
        exit 198
    }
    local hetdir : environment HET_GRID_DIR
    local hetcsv : environment COVARIATES_CSV
    foreach f in het_groups.csv status.csv task.complete {
        capture confirm file "`hetdir'/`f'"
        if _rc {
            di as error "HET_SPLIT `hetsplit' follows the grid task of the same run, which was not found (run it first); missing: `hetdir'/`f'"
            exit 601
        }
    }
    confirm file "`hetcsv'"
    local hetv = cond("`hetsplit'" == "income", "ln_med_income_2000", cond("`hetsplit'" == "homevalue", "med_home_value_2000", cond("`hetsplit'" == "minority", "minority_share_2000", "ln_pop_density_2000")))
    * the cutoff is read as text, so that the comparison below uses the very number that het_csdid.do compared with
    frame create __hetg
    frame __hetg {
        import delimited using "`hetdir'/status.csv", clear varnames(1) case(lower) stringcols(_all)
        if _N != 1 {
            di as error "HET_SPLIT `hetsplit': status.csv of the grid task should have one row: `hetdir'"
            exit 459
        }
        if spec[1] != "`spec'" | het_var[1] != "`hetsplit'" | variable[1] != "`hetv'" {
            di as error "HET_SPLIT `hetsplit' with SPEC `spec': the grid task describes another task (" spec[1] ", " het_var[1] ", " variable[1] "): `hetdir'"
            exit 459
        }
        local hetcut_status = cutoff[1]
        import delimited using "`hetdir'/het_groups.csv", clear varnames(1) case(lower) stringcols(_all)
        if _N != 2 {
            di as error "HET_SPLIT `hetsplit': het_groups.csv of the grid task should have two rows: `hetdir'"
            exit 459
        }
        if group[1] != "hi" | group[2] != "lo" | cutoff[1] != cutoff[2] | cutoff[1] != "`hetcut_status'" | skipped[1] != "0" | skipped[2] != "0" {
            di as error "HET_SPLIT `hetsplit': het_groups.csv of the grid task should hold the groups hi and lo, both estimated, with the cutoff of status.csv (`hetcut_status'): `hetdir'"
            exit 459
        }
        local hetcut = cutoff[1]
        forvalues j = 1/2 {
            local hetgn = group[`j']
            local grid_cells_`hetgn' = real(cells[`j'])
            local grid_treated_`hetgn' = real(treated_cells[`j'])
        }
    }
    frame drop __hetg
    if !regexm("`hetcut'", "^-?[0-9]*[.]?[0-9]+([eE][-+]?[0-9]+)?$") {
        di as error "HET_SPLIT `hetsplit': the cutoff of the grid task is not a number (`hetcut'): `hetdir'"
        exit 459
    }
    if "`hetsplit'" == "urban" {
        * the rule of het_csdid.do: at least 1,000 persons per square mile (1 square mile = 2.589988110336 square kilometres)
        if reldif(`hetcut', ln(1000 / 2.589988110336)) > 1e-12 {
            di as error "HET_SPLIT urban: the cutoff of the grid task (`hetcut') is not the log of 1,000 persons per square mile"
            exit 459
        }
    }
    di "HET_SPLIT `hetsplit' (`hetv'): cutoff `hetcut' of the grid task, which has " `grid_treated_hi' " treated cells in the group hi and " `grid_treated_lo' " in the group lo"
    di "  grid task: `hetdir'"
}

local first_stage_N = .
local first_stage_dropped = 0
local control_cells_in = .
local control_cells = .
local dropped_zip = 0
if "`level'" == "panel" {
    assert inlist("`weighting'", "none", "sales")
    assert inlist("`fe_level'", "grid", "county_tcell")
    if "`spec'" == "L40SQ" use grid_id sale_year g_L40SQ n_sales state_county_num qadj_ln_price state using "`common'", clear
    else {
        use grid_id sale_year g_`allclock' g_`spec' n_sales state_county_num qadj_ln_price state using "`common'", clear
        if "`allclock'" != "L40SQ" rename g_`allclock' g_L40SQ
        quietly count if !missing(g_L40SQ) & (missing(g_`spec') | g_`spec' != g_L40SQ)
        local type_dropped_rows = r(N)
        di "SPEC `spec': " r(N) " cell-years whose first large opening is of another type are dropped"
        drop if !missing(g_L40SQ) & (missing(g_`spec') | g_`spec' != g_L40SQ)
        replace g_L40SQ = g_`spec'
        drop g_`spec'
    }
    isid grid_id sale_year
    keep_state_subset `subset' "`old_states'"
    drop if inrange(g_L40SQ, 1, 2005)
    gen int g_first = g_L40SQ
    replace g_first = 0 if missing(g_first) | g_first > 2025
    local rows_in = _N
    egen long county_year_fe = group(state_county_num sale_year)
    local w ""
    if "`weighting'" == "sales" local w "[aw = n_sales]"
}
else {
    assert inlist("`weighting'", "none", "cellyear")
    assert inlist("`fe_level'", "grid", "zip", "zip_tcell", "zip_tgroup", "county_tcell")
    local prep : environment PREP_DIR
    use "`prep'/txn_panel.dta", clear
    if "`spec'" != "L40SQ" {
        * the type clocks are properties of the cell, taken from the cell-year panel
        preserve
            use grid_id g_`allclock' g_`spec' using "`common'", clear
            if "`allclock'" != "L40SQ" rename g_`allclock' g_L40SQ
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
        if "`allclock'" == "L40SQ" {
            * the kept treated cells have g_`spec' == g_L40SQ, so g_first (txn_prep.do) already is the `spec' clock
            assert g_first == cond(missing(g_`spec') | g_`spec' > 2025, 0, g_`spec')
        }
        else {
            * another base clock (L40): the 2005 rule and the clock are set again from it (txn_prep.do used L40SQ)
            quietly count if inrange(g_`spec', 1, 2005)
            di "SPEC `spec': " r(N) " transactions of cells whose opening is in 2005 or earlier are dropped"
            drop if inrange(g_`spec', 1, 2005)
            replace g_first = cond(missing(g_`spec') | g_`spec' > 2025, 0, g_`spec')
        }
        drop g_L40SQ g_`spec'
    }
    keep_state_subset `subset' "`old_states'"
    * NEW_HOMES (transactions only): sales of homes less than two years old leave before the hedonic first stage
    local new_homes : environment NEW_HOMES
    if "`new_homes'" != "" {
        assert "`new_homes'" == "drop"
        confirm numeric variable h_age hm_age
        quietly count if hm_age == 0 & h_age < 2
        local new_home_dropped_rows = r(N)
        quietly count if hm_age == 1
        di "NEW_HOMES drop: " `new_home_dropped_rows' " sales of homes less than two years old are dropped; " r(N) " sales with unknown building age are kept"
        drop if hm_age == 0 & h_age < 2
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
    local rows_in = _N
    local hedonic "h_age h_age2 h_lnbldg h_lnland h_beds h_baths h_rooms h_stories h_units hm_age hm_bldg hm_land hm_beds hm_baths hm_rooms hm_stories hm_units"
    * the Table 2 hedonic first stage on every transaction of the panel, before any sampling (as txn_bjs.do, OUTCOME=resid)
    reghdfe ln_price `hedonic', absorb(month_fe source_year_fe county_year_fe) residuals(qadj_ln_price)
    if `onestep' {
        * ONE_STEP: the first-stage coefficients on the housing characteristics, for onestep_hedonic.csv
        tempname FSB
        matrix `FSB' = e(b)
    }
    local first_stage_N = e(N)
    quietly count if !e(sample)
    local first_stage_dropped = r(N)
    drop if !e(sample)
    assert !missing(qadj_ln_price)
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
    local w ""
    if "`weighting'" == "cellyear" local w "[aw = w_cell]"
}

* ANN_CLOCK = "" (default) | known | solid | impute | opensame (added 6 December 2026; LEVEL=txn, SPEC=HYP40SQ or COLO40SQ): the
*   announcement-year event date of panel_rc.do in the individual-sales design. The event year of a cell becomes the year in which
*   the first large site of the clock within the radius was announced (ANN_CELLS_CSV, written by ann_cells.py; the versions are
*   those of panel_rc.do, and opensame is the opening clock on the cells that known keeps). As in panel_rc.do a cell with a site
*   that has no year is dropped, a clock of 2005 or earlier drops the cell, and a clock after 2025 leaves the cell untreated; cells
*   near sites that were announced but are not operating by 2025 are comparison cells in the opening design and treated here.
*   The rule is applied after the hedonic first stage, so the adjusted prices are those of the task without ANN_CLOCK.
*   ann_clock.csv (one row, the columns of panel_rc.do) counts the cells of the transaction file; status.csv gets the columns
*   ann_clock and ann_dropped_rows (written only with ANN_CLOCK). Not with COVARIATES, HET_GROUP, ONE_STEP or a
*   CONTROL_SHARE below 1.
*   With COHORTS (accepted since 7 December 2026): the COHORTS block below comes after this one and reads its
*   range on g_first, which is then the clock of the task. With ANN_CLOCK=known and COHORTS=2021-2025 the cells whose first large
*   project was announced in 2021-2025 stay treated, the cells announced in another year leave the sample, and the comparison
*   cells are unchanged. ann_clock.csv is written before the range is applied, so it is the file of the task without COHORTS.
local ann : environment ANN_CLOCK
local ann_dropped_rows = 0
if "`ann'" != "" {
    if !inlist("`ann'", "known", "solid", "impute", "opensame") {
        di as error "ANN_CLOCK must be empty, known, solid, impute or opensame; got `ann'"
        exit 198
    }
    local annchk2 : environment COVARIATES
    local annchk3 : environment HET_GROUP
    if "`level'" != "txn" | !inlist("`spec'", "HYP40SQ", "COLO40SQ") | "`fe_level'" != "grid" | `onestep' | `share' < 1 | "`annchk2'`annchk3'" != "" {
        di as error "ANN_CLOCK needs LEVEL=txn, SPEC=HYP40SQ or COLO40SQ, FE_LEVEL=grid and CONTROL_SHARE=1, without ONE_STEP, COVARIATES or HET_GROUP"
        exit 198
    }
    local anncsv : environment ANN_CELLS_CSV
    confirm file "`anncsv'"
    frame create __ann
    frame __ann {
        import delimited using "`anncsv'", clear varnames(1) case(lower) asdouble
        confirm numeric variable g_open g_ann_known g_ann_solid g_ann_impute drop_known drop_solid drop_impute
        keep grid_id g_open g_ann_known g_ann_solid g_ann_impute drop_known drop_solid drop_impute
        isid grid_id
        tempfile annmap
        save `annmap'
    }
    frame drop __ann
    merge m:1 grid_id using `annmap', keep(master match) gen(__am)
    * the opening clock of the announcement file must be the clock of the sales: the same sites, coordinates and radius. (The cells
    * with an opening in 2005 or earlier left the transaction file in txn_prep.do.) A cell without a row has no site of the clock.
    assert g_first == cond(missing(g_open) | g_open > 2025, 0, g_open) if __am == 3
    assert g_first == 0 if __am == 1
    local annv = cond("`ann'" == "opensame", "known", "`ann'")
    gen byte __drop = (drop_`annv' == 1 & __am == 3)
    if "`ann'" == "opensame" gen double __gnew = g_open if __am == 3
    else gen double __gnew = g_ann_`annv' if __am == 3
    bysort grid_id (txn_id): gen byte __tag = (_n == 1)
    * counts in cells, as in panel_rc.do: n1 cells before, n2 dropped, n3 dropped with an opening in 2006-2025, n4 kept, n5 kept with
    * an opening in 2006-2025, n6 kept with the task's clock in 2006-2025, n7 kept with the clock in 2005 or earlier (removed by the
    * 2005 rule below), n8 clock before the opening year, n9 clock in the opening year, n10 treated by the clock but with no opening
    * in 2006-2025, n11 sales dropped with the cells of n2
    quietly count if __tag
    local n1 = r(N)
    quietly count if __tag & __drop
    local n2 = r(N)
    quietly count if __tag & __drop & inrange(g_open, 2006, 2025)
    local n3 = r(N)
    quietly count if __tag & !__drop
    local n4 = r(N)
    quietly count if __tag & !__drop & inrange(g_open, 2006, 2025)
    local n5 = r(N)
    quietly count if __tag & !__drop & inrange(__gnew, 2006, 2025)
    local n6 = r(N)
    quietly count if __tag & !__drop & inrange(__gnew, 1, 2005)
    local n7 = r(N)
    quietly count if __tag & !__drop & inrange(g_open, 2006, 2025) & __gnew < g_open
    local n8 = r(N)
    quietly count if __tag & !__drop & inrange(g_open, 2006, 2025) & __gnew == g_open
    local n9 = r(N)
    quietly count if __tag & !__drop & inrange(__gnew, 2006, 2025) & !inrange(g_open, 2006, 2025)
    local n10 = r(N)
    quietly count if __drop
    local n11 = r(N)
    di "ANN_CLOCK `ann': cells `n1'; dropped (a site without a year) `n2' (`n3' with an opening in 2006-2025); kept cells with a clock in 2006-2025: `n6' (opening clock: `n5'); " ///
       "clock before the opening year `n8', in the opening year `n9'; treated by the clock but not by an opening through 2025: `n10'"
    tempname AC
    file open `AC' using "`out'/ann_clock.csv", write replace
    file write `AC' "ann_clock,cells_before,cells_dropped,dropped_with_opening_2006_2025,cells_kept,kept_opening_2006_2025,kept_clock_2006_2025,kept_clock_2005_or_earlier,"
    file write `AC' "clock_before_opening,clock_in_opening_year,newly_treated,rows_dropped" _n
    file write `AC' "`ann',`n1',`n2',`n3',`n4',`n5',`n6',`n7',`n8',`n9',`n10',`n11'" _n
    file close `AC'
    * the cells without a year leave; then the rules of every task, on the clock of this one
    quietly count if __drop | inrange(__gnew, 1, 2005)
    local ann_dropped_rows = r(N)
    drop if __drop | inrange(__gnew, 1, 2005)
    replace g_first = cond(missing(__gnew) | __gnew > 2025, 0, __gnew) if __am == 3
    drop __am __drop __gnew __tag g_open g_ann_known g_ann_solid g_ann_impute drop_known drop_solid drop_impute
    quietly count if g_first > 0
    if r(N) == 0 {
        di as error "ANN_CLOCK `ann' leaves no sale of a treated cell"
        exit 2000
    }
    * the comparison cells of the task replace the counts taken before the rule
    bysort grid_id (txn_id): gen byte __one = (_n == 1)
    quietly count if __one & g_first == 0
    local control_cells_in = r(N)
    local control_cells = r(N)
    drop __one
}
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
}
* ---- COVARIATES: Census 2000 tract characteristics of the cell, after the first stage ----
local covmode : environment COVARIATES
if `onestep' assert "`covmode'" == ""
local cov_dropped_rows = 0
local cov_absorb ""
* COV_SET = "" (default: the Census 2000 characteristics) | site (added 6 December 2026): with COVARIATES=lin, the year-specific
*   linear terms use the physical siting conditions of the cell in place of the Census 2000 characteristics (ln_hv_km_2km,
*   ln_sub_dist, water_supply_ln of SITE_CSV; see panel_rc.do). The rows stay those of the cells with complete Census 2000
*   characteristics (the rows of COVARIATES=none); the sales of a cell without the three conditions would be dropped
*   (status.csv: site_dropped_rows; the columns cov_set and site_dropped_rows are written only with COV_SET).
local covset : environment COV_SET
local site_dropped_rows = 0
if "`covset'" != "" {
    if "`covset'" != "site" | "`covmode'" != "lin" {
        di as error "COV_SET must be empty or site and needs COVARIATES=lin; got COV_SET=`covset' COVARIATES=`covmode'"
        exit 198
    }
}
if "`covmode'" != "" {
    assert inlist("`covmode'", "none", "lin", "q5")
    local covcsv : environment COVARIATES_CSV
    confirm file "`covcsv'"
    local covX "ln_pop_density_2000 minority_share_2000 renter_share_2000 ln_med_income_2000"
    preserve
        import delimited using "`covcsv'", clear varnames(1) case(lower)
        keep if complete == 1
        keep grid_id state `covX'
        rename state cov_state
        isid grid_id
        tempfile covs
        save `covs'
    restore
    merge m:1 grid_id using `covs', keep(master match) gen(__cm)
    quietly count if __cm == 1
    local cov_dropped_rows = r(N)
    di "COVARIATES `covmode': " r(N) " rows of cells without complete Census 2000 characteristics are dropped"
    drop if __cm == 1
    assert state == cov_state
    drop __cm cov_state
    foreach v of local covX {
        assert !missing(`v')
    }
    if "`covset'" == "site" {
        * the siting conditions of the cell, read in double precision, take the place of the Census 2000 characteristics
        local sitecsv : environment SITE_CSV
        confirm file "`sitecsv'"
        local sitevars "ln_hv_km_2km ln_sub_dist water_supply_ln"
        frame create __site
        frame __site {
            import delimited using "`sitecsv'", clear varnames(1) case(lower) asdouble
            keep grid_id `sitevars'
            foreach v of local sitevars {
                confirm numeric variable `v'
            }
            isid grid_id
            tempfile sitef
            save `sitef'
        }
        frame drop __site
        merge m:1 grid_id using `sitef', keep(master match) gen(__sm)
        gen byte __bad = (__sm == 1)
        foreach v of local sitevars {
            replace __bad = 1 if missing(`v')
        }
        quietly count if __bad
        local site_dropped_rows = r(N)
        di "COV_SET site: " r(N) " rows of cells without the three siting conditions are dropped"
        drop if __bad
        drop __sm __bad `covX'
        local covX "`sitevars'"
        di "COV_SET site: characteristics with a year-specific linear term: `covX' (in place of the Census 2000 characteristics)"
    }
    if "`covmode'" == "lin" {
        foreach v of local covX {
            local cov_absorb "`cov_absorb' i.sale_year#c.`v'"
        }
    }
    if "`covmode'" == "q5" {
        * fifths of the cells of the sample (one value per cell), then one effect per fifth and sale year
        bysort grid_id: gen byte __one = (_n == 1)
        local j = 0
        foreach v of local covX {
            local ++j
            xtile __q`j' = `v' if __one, nquantiles(5)
            bysort grid_id (__q`j'): replace __q`j' = __q`j'[1]
            assert !missing(__q`j')
            quietly tab __q`j'
            di "COVARIATES q5: `v' has " r(r) " groups"
            egen long covq`j'_year = group(__q`j' sale_year)
            local cov_absorb "`cov_absorb' covq`j'_year"
            drop __q`j'
        }
        drop __one
    }
    * the slopes of lin need the characteristics themselves; the other two forms do not
    if "`covmode'" != "lin" drop `covX'
    di "COVARIATES `covmode': absorbed beside the cell and county-by-year effects: `cov_absorb'"
}
* ---- HET_GROUP: the sales of the urban or of the rural cells only (the rule of het_csdid.do HET_VAR=urban), after the first stage ----
local hetgroup : environment HET_GROUP
if "`hetgroup'" != "" {
    assert inlist("`hetgroup'", "urban", "rural")
    assert "`level'" == "txn" & "`fe_level'" == "grid" & "`weighting'" == "none" & "`covmode'" == "" & `onestep' == 0 & `share' == 1
    local hetcsv : environment COVARIATES_CSV
    confirm file "`hetcsv'"
    local het_rows_in = _N
    preserve
        import delimited using "`hetcsv'", clear varnames(1) case(lower)
        confirm numeric variable ln_pop_density_2000
        keep grid_id state ln_pop_density_2000
        rename state cov_state
        isid grid_id
        tempfile hetc
        save `hetc'
    restore
    merge m:1 grid_id using `hetc', keep(master match) gen(__hm)
    quietly count if __hm != 3
    if r(N) > 0 {
        di as error "the characteristics file has no row for the cells of " r(N) " sales: it was built for another grid"
        exit 459
    }
    assert state == cov_state
    drop __hm cov_state
    * 1 square mile = 2.589988110336 square kilometres; "at least", as in het_csdid.do
    local het_cut = ln(1000 / 2.589988110336)
    gen byte __grp = cond(missing(ln_pop_density_2000), 0, cond(ln_pop_density_2000 >= `het_cut', 1, 2))
    bysort grid_id (txn_id): gen byte __one = (_n == 1)
    forvalues k = 0/2 {
        quietly count if __grp == `k'
        local het_rows`k' = r(N)
        quietly count if __grp == `k' & __one
        local het_cells`k' = r(N)
        quietly count if __grp == `k' & __one & g_first > 0
        local het_treated`k' = r(N)
    }
    assert `het_rows0' + `het_rows1' + `het_rows2' == `het_rows_in'
    local het_keep = cond("`hetgroup'" == "urban", 1, 2)
    di "HET_GROUP `hetgroup' (ln_pop_density_2000 >= " %9.5f `het_cut' " is urban): sales urban " `het_rows1' ", rural " `het_rows2' ", without the value " `het_rows0' "; treated cells urban " `het_treated1' ", rural " `het_treated2' ", without the value " `het_treated0'
    keep if __grp == `het_keep'
    quietly count if g_first > 0
    if r(N) == 0 {
        di as error "HET_GROUP `hetgroup' leaves no sale of a treated cell"
        exit 2000
    }
    * the comparison cells of the group replace the counts taken before the rule
    quietly count if __one & g_first == 0
    local control_cells_in = r(N)
    local control_cells = r(N)
    drop __grp __one ln_pop_density_2000
    file open HG using "`out'/het_group.csv", write replace
    file write HG "het_group,variable,cutoff,rows_in,rows_without_value,rows_urban,rows_rural,cells_without_value,cells_urban,cells_rural,treated_cells_without_value,treated_cells_urban,treated_cells_rural" _n
    file write HG "`hetgroup',ln_pop_density_2000," (strtrim(string(`het_cut', "%21.15g"))) "," (strtrim(string(`het_rows_in', "%15.0f"))) ","
    file write HG (strtrim(string(`het_rows0', "%15.0f"))) "," (strtrim(string(`het_rows1', "%15.0f"))) "," (strtrim(string(`het_rows2', "%15.0f"))) ","
    file write HG (strtrim(string(`het_cells0', "%15.0f"))) "," (strtrim(string(`het_cells1', "%15.0f"))) "," (strtrim(string(`het_cells2', "%15.0f"))) ","
    file write HG (strtrim(string(`het_treated0', "%15.0f"))) "," (strtrim(string(`het_treated1', "%15.0f"))) "," (strtrim(string(`het_treated2', "%15.0f"))) _n
    file close HG
}
* ---- HET_SPLIT: the two groups of the grid task (the comparison of het_csdid.do with that task's cutoff), after the first stage ----
if "`hetsplit'" != "" {
    assert "`covmode'" == "" & "`hetgroup'" == "" & "`ann'" == "" & "`cohort_range'" == ""
    local het_rows_in = _N
    preserve
        import delimited using "`hetcsv'", clear varnames(1) case(lower)
        confirm numeric variable `hetv'
        keep grid_id state `hetv'
        rename state cov_state
        isid grid_id
        tempfile hetc
        save `hetc'
    restore
    merge m:1 grid_id using `hetc', keep(master match) gen(__hm)
    quietly count if __hm != 3
    if r(N) > 0 {
        di as error "the characteristics file has no row for the cells of " r(N) " sales: it was built for another grid"
        exit 459
    }
    assert state == cov_state
    drop __hm cov_state
    * __hg: 1 = hi, 2 = lo, 0 = the cell has no value
    if "`hetsplit'" == "urban" gen byte __hg = cond(missing(`hetv'), 0, cond(`hetv' >= `hetcut', 1, 2))
    else gen byte __hg = cond(missing(`hetv'), 0, cond(`hetv' > `hetcut', 1, 2))
    bysort grid_id (txn_id): gen byte __hone = (_n == 1)
    forvalues k = 0/2 {
        quietly count if __hg == `k'
        local het_rows`k' = r(N)
        quietly count if __hg == `k' & g_first > 0
        local het_trows`k' = r(N)
        quietly count if __hg == `k' & __hone
        local het_cells`k' = r(N)
        quietly count if __hg == `k' & __hone & g_first > 0
        local het_treated`k' = r(N)
        * as het_csdid.do: the treated cells with a post-opening year in the data
        quietly count if __hg == `k' & __hone & inrange(g_first, 2006, 2024)
        local het_tpost`k' = r(N)
        local het_clusters`k' = 0
        capture quietly tab state_county_num if __hg == `k' & __hone
        if !_rc local het_clusters`k' = r(r)
        local het_tclusters`k' = 0
        capture quietly tab state_county_num if __hg == `k' & __hone & g_first > 0
        if !_rc local het_tclusters`k' = r(r)
    }
    assert `het_rows0' + `het_rows1' + `het_rows2' == `het_rows_in'
    di "HET_SPLIT `hetsplit': sales hi " `het_rows1' ", lo " `het_rows2' ", without the value " `het_rows0' "; cells hi " `het_cells1' ", lo " `het_cells2' ", without the value " `het_cells0' "; treated cells hi " `het_treated1' ", lo " `het_treated2' ", without the value " `het_treated0' " (grid task: hi " `grid_treated_hi' ", lo " `grid_treated_lo' ")"
    local het_dropped_rows = `het_rows0'
    drop if __hg == 0
    if `het_treated1' == 0 | `het_treated2' == 0 {
        di as error "HET_SPLIT `hetsplit' leaves a group without a treated cell"
        exit 2000
    }
    * the comparison cells of the two groups replace the counts taken before the rule
    quietly count if __hone & g_first == 0
    local control_cells_in = r(N)
    local control_cells = r(N)
    drop __hone `hetv'
}
quietly levelsof state, local(states_in) clean
local n_states_in : word count `states_in'

* ---- the unit fixed effect ----
local xtra ""
if inlist("`fe_level'", "zip", "zip_tgroup") {
    quietly count if missing(zip_num)
    local dropped_zip = r(N)
    drop if missing(zip_num)
    local fe_unit zip_num
    if "`fe_level'" == "zip_tgroup" {
        gen byte treated = (g_first > 0)
        local xtra treated
    }
}
else if "`fe_level'" == "zip_tcell" {
    * never-treated transactions without a ZIP code have no unit effect; treated transactions keep their cell
    quietly count if missing(zip_num) & g_first == 0
    local dropped_zip = r(N)
    drop if missing(zip_num) & g_first == 0
    gen double __key = cond(g_first > 0, grid_id, 1e9 + zip_num)
    egen long unit_fe = group(__key)
    drop __key
    local fe_unit unit_fe
}
else if "`fe_level'" == "county_tcell" {
    gen double __key = cond(g_first > 0, grid_id, 1e9 + state_county_num)
    egen long unit_fe = group(__key)
    drop __key
    local fe_unit unit_fe
}
else local fe_unit grid_id

* ---- turnover thirds of the treated cells (panel only): sales per calendar year 2005-2025 ----
local turn_lo = .
local turn_hi = .
if `tercile' > 0 {
    bysort grid_id: egen double __tot = total(n_sales)
    gen double sales_per_year = __tot / 21
    drop __tot
    preserve
        bysort grid_id: keep if _n == 1
        keep if g_first > 0
        sort sales_per_year grid_id
        gen long __r = _n
        gen byte __q = ceil(3 * __r / _N)
        keep grid_id __q
        tempfile tq
        save `tq'
    restore
    merge m:1 grid_id using `tq', keep(master match) nogenerate
    quietly summarize sales_per_year if __q == `tercile'
    local turn_lo = r(min)
    local turn_hi = r(max)
    drop if g_first > 0 & __q != `tercile'
    drop __q sales_per_year
}

* ---- treated cells observed in the year before the opening ----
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
local rows = _N
quietly count if g_first > 0
local treated_rows = r(N)
quietly count if g_first > 0 & sale_year >= g_first
local treated_rows_post = r(N)
local treated_sales = .
local treated_sales_post = .
if "`level'" == "panel" {
    quietly summarize n_sales if g_first > 0
    local treated_sales = r(sum)
    quietly summarize n_sales if g_first > 0 & sale_year >= g_first
    local treated_sales_post = r(sum)
}

* ---- event-time indicators (never-treated: all zero) ----
gen int rel = sale_year - g_first if g_first > 0
local evars ""
if "`base'" == "gm1" {
    gen byte ev_m6p = (rel <= -6) if g_first > 0
    forvalues k = 5(-1)2 {
        gen byte ev_m`k' = (rel == -`k') if g_first > 0
    }
    local evars "ev_m6p ev_m5 ev_m4 ev_m3 ev_m2"
}
forvalues k = 0/10 {
    gen byte ev_`k' = (rel == `k') if g_first > 0
    local evars "`evars' ev_`k'"
}
gen byte ev_p11 = (rel >= 11) if g_first > 0
local evars "`evars' ev_p11"
foreach v of local evars {
    replace `v' = 0 if g_first == 0
}
* ---- HET_SPLIT: every indicator once for each group (ehi_*, elo_*), and the county-by-year effect by group ----
local hetvars ""
if "`hetsplit'" != "" {
    foreach g in hi lo {
        local k = cond("`g'" == "hi", 1, 2)
        foreach v of local evars {
            local s = substr("`v'", 4, .)
            gen byte e`g'_`s' = `v' * (__hg == `k')
            local hetvars "`hetvars' e`g'_`s'"
        }
    }
    egen long __het_cy = group(__hg county_year_fe)
}

* ---- The estimator ------------------------------------------------------------------------------------
if `onestep' {
    * ONE_STEP=1: ln_price on the event-time indicators and the housing characteristics with the cell, county-by-year, month and
    * data-source-by-year effects, in one regression (the unit effect is the cell: FE_LEVEL=grid was required above)
    assert "`fe_unit'" == "grid_id" & "`xtra'" == "" & "`w'" == "" & "`cov_absorb'" == ""
    reghdfe ln_price `evars' `hedonic', absorb(`fe_unit' county_year_fe month_fe source_year_fe) cluster(state_county_num)
    estimates store TWFE
    file open HF using "`out'/onestep_hedonic.csv", write replace
    file write HF "term,b_first_stage,b_one_step,se_one_step" _n
    foreach v of local hedonic {
        local j = colnumb(`FSB', "`v'")
        local b1 = .
        if !missing(`j') local b1 = `FSB'[1, `j']
        local b2 = _b[`v']
        local s2 = _se[`v']
        file write HF "`v'," (strtrim(string(`b1', "%21.15g"))) "," (strtrim(string(`b2', "%21.15g"))) "," (strtrim(string(`s2', "%21.15g"))) _n
    }
    file close HF
    local onecheck : environment ONESTEP_CHECK
    if "`onecheck'" == "1" {
        tempname b0 V0
        matrix `b0' = e(b)
        matrix `V0' = e(V)
        gen byte __s1 = e(sample)
        local N1 = e(N)
        * (a) the month and data-source-by-year effects as regressors
        reghdfe ln_price `evars' `hedonic' i.month_fe i.source_year_fe if __s1, absorb(`fe_unit' county_year_fe) cluster(state_county_num)
        assert e(N) == `N1'
        local maxa = 0
        local maxsea = 0
        local nchk = 0
        foreach v of local evars {
            local j = colnumb(`b0', "`v'")
            if `b0'[1, `j'] == 0 & _b[`v'] == 0 continue
            local maxa = max(`maxa', abs(_b[`v'] - `b0'[1, `j']))
            local maxsea = max(`maxsea', reldif(_se[`v'], sqrt(`V0'[`j', `j'])))
            local ++nchk
        }
        * (b) the residual of a first stage on the same rows, with the first-stage regressors added to the second stage
        reghdfe ln_price `hedonic' if __s1, absorb(month_fe source_year_fe county_year_fe) residuals(__u1)
        assert e(N) == `N1'
        reghdfe __u1 `evars' `hedonic' if __s1, absorb(`fe_unit' county_year_fe month_fe source_year_fe) cluster(state_county_num)
        assert e(N) == `N1'
        local maxb = 0
        foreach v of local evars {
            local j = colnumb(`b0', "`v'")
            if `b0'[1, `j'] == 0 & _b[`v'] == 0 continue
            local maxb = max(`maxb', abs(_b[`v'] - `b0'[1, `j']))
        }
        * (c) for the record: the two-step estimate on the same rows (the residual of (b) without the first-stage regressors)
        reghdfe __u1 `evars' if __s1, absorb(`fe_unit' county_year_fe) cluster(state_county_num)
        local maxc = 0
        foreach v of local evars {
            local j = colnumb(`b0', "`v'")
            if `b0'[1, `j'] == 0 & _b[`v'] == 0 continue
            local maxc = max(`maxc', abs(_b[`v'] - `b0'[1, `j']))
        }
        di "ONESTEP_CHECK: " `nchk' " event coefficients; (a) effects written out: largest difference " %12.3e `maxa' ", standard errors " %12.3e `maxsea' "; (b) first-stage regressors added to the second stage: " %12.3e `maxb' "; (c) two-step on the same rows differs by up to " %12.3e `maxc'
        assert `nchk' >= 10 & `maxa' < 1e-6 & `maxsea' < 0.01 & `maxb' < 1e-6
        file open C using "`out'/onestep_check.txt", write replace
        file write C "`nchk' event coefficients; (a) month and data-source-by-year effects written out: largest difference " %12.3e (`maxa') ", largest relative difference of a standard error " %12.3e (`maxsea') "; (b) first-stage regressors added to the second stage: largest difference " %12.3e (`maxb') "; (c) the two-step estimate on the same rows differs from the one regression by up to " %12.3e (`maxc') _n
        file close C
        drop __s1 __u1
        estimates restore TWFE
    }
}
else if "`hetsplit'" != "" {
    * HET_SPLIT: the two groups in one regression (see the head of the file)
    assert "`fe_unit'" == "grid_id" & "`xtra'" == "" & "`w'" == "" & "`cov_absorb'" == ""
    reghdfe qadj_ln_price `hetvars', absorb(`fe_unit' __het_cy) cluster(state_county_num)
    estimates store TWFE
}
else {
reghdfe qadj_ln_price `xtra' `evars' `w', absorb(`fe_unit' county_year_fe `cov_absorb') cluster(state_county_num)
estimates store TWFE
}
* COV_CHECK = 1 (the local test only): the same model with the year-specific terms written out as regressors instead of
* absorbed; the event coefficients must agree. Not run on the server (about a hundred regressors on every sale).
local covcheck : environment COV_CHECK
if "`covcheck'" == "1" & inlist("`covmode'", "lin", "q5") {
    tempname b0 V0
    matrix `b0' = e(b)
    matrix `V0' = e(V)
    local explicit ""
    if "`covmode'" == "lin" {
        foreach v of local covX {
            local explicit "`explicit' i.sale_year#c.`v'"
        }
    }
    else {
        forvalues j = 1/4 {
            local explicit "`explicit' i.covq`j'_year"
        }
    }
    reghdfe qadj_ln_price `xtra' `evars' `explicit' `w', absorb(`fe_unit' county_year_fe) cluster(state_county_num)
    local maxb = 0
    local maxse = 0
    local nchk = 0
    foreach v of local evars {
        local j = colnumb(`b0', "`v'")
        if `b0'[1, `j'] == 0 & _b[`v'] == 0 continue
        local maxb = max(`maxb', abs(_b[`v'] - `b0'[1, `j']))
        local maxse = max(`maxse', reldif(_se[`v'], sqrt(`V0'[`j', `j'])))
        local ++nchk
    }
    di "COV_CHECK `covmode': " `nchk' " event coefficients, largest difference " %12.3e `maxb' ", largest relative difference of a standard error " %12.3e `maxse'
    assert `nchk' >= 10 & `maxb' < 1e-6 & `maxse' < 0.01
    file open C using "`out'/cov_check.txt", write replace
    file write C "`covmode': `nchk' event coefficients; largest difference from the model with explicit regressors " %12.3e (`maxb') "; largest relative difference of a standard error " %12.3e (`maxse') _n
    file close C
    estimates restore TWFE
}
local N = e(N)
local singletons = e(N_singletons)
if missing(`singletons') local singletons = 0
local names : colnames e(b)
if "`hetsplit'" != "" {
    * ---- HET_SPLIT: the estimates of each group and the differences between the groups, all from the one regression ----
    estimates save "`out'/twfe.ster", replace
    gen byte __es = e(sample)
    tempname HA HE HD HG VV
    tempfile hagg hev hdif hgrp
    postfile `HA' str4 group str12 window double(b se p lb ub terms) using `hagg', replace
    postfile `HE' str4 group str12 term double(event_time b se p lb ub) str12 coef using `hev', replace
    postfile `HD' str12 window double(b_hi b_lo diff se p counties_hi counties_lo counties_both lb ub terms_hi terms_lo) using `hdif', replace
    postfile `HG' str4 group double(cutoff cells treated_cells treated_cells_post clusters treated_clusters N_used event_pre_p_m5_m2 skipped rows treated_rows grid_cells grid_treated_cells) using `hgrp', replace
    * the counties of the estimation sample: in each group, and in both
    frame put state_county_num __hg if __es, into(__hetc)
    frame __hetc {
        duplicates drop
        bysort state_county_num: gen byte __nb = _N
        quietly count if __hg == 1
        local c_hi = r(N)
        quietly count if __hg == 2
        local c_lo = r(N)
        quietly count if __hg == 1 & __nb == 2
        local c_both = r(N)
    }
    frame drop __hetc
    foreach g in hi lo {
        local k = cond("`g'" == "hi", 1, 2)
        * the window averages: the equal-weight average of the annual coefficients that exist, as for every other task
        foreach rng in "1 3" "1 5" "6 10" {
            tokenize `rng'
            local a `1'
            local b `2'
            local expr ""
            local n 0
            forvalues h = `a'/`b' {
                if `: list posof "e`g'_`h'" in names' > 0 & !missing(_b[e`g'_`h']) & _b[e`g'_`h'] != 0 {
                    if "`expr'" == "" local expr "e`g'_`h'"
                    else local expr "`expr' + e`g'_`h'"
                    local ++n
                }
            }
            local x_`g'_`a'_`b' "`expr'"
            local n_`g'_`a'_`b' = `n'
            scalar __b_`g'_`a'_`b' = .
            if `n' > 0 {
                lincom (`expr')/`n'
                scalar __b_`g'_`a'_`b' = r(estimate)
                post `HA' ("`g'") ("years_`a'_`b'") (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (`n')
            }
            else post `HA' ("`g'") ("years_`a'_`b'") (.) (.) (.) (.) (.) (0)
        }
        * the annual coefficients
        foreach term of local names {
            if !regexm("`term'", "^e`g'_(m6p|m[0-9]+|[0-9]+|p11)$") continue
            local s = regexs(1)
            local kk = .
            if regexm("`s'", "^[0-9]+$") local kk = real("`s'")
            if regexm("`s'", "^m([0-9]+)$") local kk = -real(regexs(1))
            if "`s'" == "m6p" local kk = -6
            if "`s'" == "p11" local kk = 11
            lincom `term'
            post `HE' ("`g'") ("ev_`s'") (`kk') (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) ("`term'")
        }
        * the pre-opening test of the group: event years -5 to -2 jointly
        scalar __prep = .
        capture test e`g'_m5 e`g'_m4 e`g'_m3 e`g'_m2
        if !_rc scalar __prep = r(p)
        quietly count if __es & __hg == `k'
        post `HG' ("`g'") (`hetcut') (`het_cells`k'') (`het_treated`k'') (`het_tpost`k'') (`het_clusters`k'') (`het_tclusters`k'') (r(N)) (scalar(__prep)) (0) (`het_rows`k'') (`het_trows`k'') (`grid_cells_`g'') (`grid_treated_`g'')
    }
    * hi minus lo, with the covariance between the two groups that the one regression holds
    foreach rng in "1 3" "1 5" "6 10" {
        tokenize `rng'
        local a `1'
        local b `2'
        if `n_hi_`a'_`b'' > 0 & `n_lo_`a'_`b'' > 0 {
            lincom (`x_hi_`a'_`b'')/`n_hi_`a'_`b'' - (`x_lo_`a'_`b'')/`n_lo_`a'_`b''
            post `HD' ("years_`a'_`b'") (scalar(__b_hi_`a'_`b')) (scalar(__b_lo_`a'_`b')) (r(estimate)) (r(se)) (r(p)) (`c_hi') (`c_lo') (`c_both') (r(lb)) (r(ub)) (`n_hi_`a'_`b'') (`n_lo_`a'_`b'')
        }
        else post `HD' ("years_`a'_`b'") (scalar(__b_hi_`a'_`b')) (scalar(__b_lo_`a'_`b')) (.) (.) (.) (`c_hi') (`c_lo') (`c_both') (.) (.) (`n_hi_`a'_`b'') (`n_lo_`a'_`b'')
    }
    postclose `HA'
    postclose `HE'
    postclose `HD'
    postclose `HG'
    * the covariance of the event coefficients of both groups, so that every number above can be made again without this program
    matrix `VV' = e(V)
    local hnames ""
    foreach term of local names {
        if regexm("`term'", "^e(hi|lo)_(m6p|m[0-9]+|[0-9]+|p11)$") local hnames "`hnames' `term'"
    }
    file open HCV using "`out'/het_event_covariance.csv", write replace
    file write HCV "coef_i,coef_j,cov" _n
    foreach ti of local hnames {
        local i = colnumb(`VV', "`ti'")
        foreach tj of local hnames {
            local j = colnumb(`VV', "`tj'")
            file write HCV "`ti',`tj'," (strtrim(string(`VV'[`i', `j'], "%21.15g"))) _n
        }
    }
    file close HCV
    local het_df_r = e(df_r)
    use `hagg', clear
    export delimited using "`out'/het_estimates.csv", replace
    use `hgrp', clear
    export delimited using "`out'/het_groups.csv", replace
    use `hev', clear
    export delimited using "`out'/het_events.csv", replace
    use `hdif', clear
    export delimited using "`out'/het_differences.csv", replace
}
else {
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
    if "`term'" == "ev_m6p" local k = -6
    if "`term'" == "ev_p11" local k = 11
    if missing(`k') continue
    lincom `term'
    post `E' ("`term'") (`k') (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub))
}
if "`base'" == "gm1" {
    * the Table 2 pre-test: joint test of the -5..-2 indicators (and -3..-2); -6 is a bin (<= -6), tested separately
    foreach rng in "5 2" "3 2" "6 2" {
        local hi : word 1 of `rng'
        local lo : word 2 of `rng'
        local terms ""
        forvalues k = `lo'/`hi' {
            if `k' == 6 local terms "`terms' ev_m6p"
            else local terms "`terms' ev_m`k'"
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
}
else post `P' ("event_pre_p_m5_m2") (.)
if "`fe_level'" == "zip_tgroup" {
    * the treated cells' level relative to their ZIP in the reference year (the common premium)
    post `P' ("treated_premium_b") (_b[treated])
    post `P' ("treated_premium_se") (_se[treated])
}
postclose `A'
postclose `E'
postclose `P'
estimates save "`out'/twfe.ster", replace
use `agg', clear
export delimited using "`out'/aggregates.csv", replace
use `ev', clear
export delimited using "`out'/events.csv", replace
use `pre', clear
export delimited using "`out'/pretests.csv", replace
}
clear
set obs 1
gen str8 level = "`level'"
gen str12 weighting = "`weighting'"
gen str12 fe_level = "`fe_level'"
gen str8 base = "`base'"
gen str8 treated_sample = "`tsample'"
gen str12 spec = "`spec'"
gen str8 state_subset = "`subset'"
gen double states = `n_states_in'
gen double type_dropped_rows = `type_dropped_rows'
gen str12 cohorts = "`cohort_range'"
gen double cohort_dropped_rows = `cohort_dropped_rows'
gen str12 source_only = "`src_only'"
gen double source_dropped_rows = `source_dropped_rows'
gen double source_last_year = `source_last_year'
gen str8 new_homes = "`new_homes'"
gen double new_home_dropped_rows = `new_home_dropped_rows'
gen str8 covariates = "`covmode'"
gen double cov_dropped_rows = `cov_dropped_rows'
if "`ann'" != "" {
    gen str8 ann_clock = "`ann'"
    gen double ann_dropped_rows = `ann_dropped_rows'
}
if "`covset'" != "" {
    gen str8 cov_set = "`covset'"
    gen double site_dropped_rows = `site_dropped_rows'
}
if "`hetsplit'" != "" {
    gen str12 het_split = "`hetsplit'"
    gen str24 het_variable = "`hetv'"
    gen double het_cutoff = `hetcut'
    gen double het_dropped_rows = `het_dropped_rows'
    gen double het_df_r = `het_df_r'
}
gen byte skipped = 0
gen str8 outcome = cond(`onestep', "onestep", "resid")
gen double first_stage_N = `first_stage_N'
gen double first_stage_dropped = `first_stage_dropped'
gen double control_share = `share'
gen str8 control_sampling = "cell"
gen double control_cells_in = `control_cells_in'
gen double control_cells = `control_cells'
gen double rows_in = `rows_in'
gen double dropped_missing_zip = `dropped_zip'
gen double rows = `rows'
gen double treated_rows = `treated_rows'
gen double treated_rows_post = `treated_rows_post'
gen double treated_sales = `treated_sales'
gen double treated_sales_post = `treated_sales_post'
gen double turnover_tercile = `tercile'
gen double turnover_lo = `turn_lo'
gen double turnover_hi = `turn_hi'
gen double cells = `cells'
gen double treated_cells = `treated_cells'
gen double treated_cells_gm1 = `treated_cells_gm1'
gen double clusters = `clusters'
gen double treated_clusters = `treated_clusters'
gen double N_used = `N'
gen double singletons_dropped = `singletons'
format rows_in dropped_missing_zip rows treated_rows treated_rows_post treated_sales treated_sales_post cells treated_cells treated_cells_gm1 clusters treated_clusters N_used control_cells_in control_cells first_stage_N first_stage_dropped singletons_dropped states type_dropped_rows cohort_dropped_rows %12.0f
export delimited using "`out'/status.csv", replace
file open M using "`out'/task.complete", write replace
file write M "complete" _n
file close M
