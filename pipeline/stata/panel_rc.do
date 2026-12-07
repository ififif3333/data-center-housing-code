* The Table 1 estimator on the cell-year panel (common_panel.dta) of this run, as in the ten-state check, but
*   PANEL_MODE = rc    : no ivar(), i.e. the repeated-cross-section estimator used for the transactions
*                        (cross-sectional means of the cells selling in each year);
*   PANEL_MODE = panel : ivar(grid_id) as in Table 2; csdid then keeps, for each cohort-year, the cells observed
*                        both in the base year and in that year ("pair balanced") and uses within-cell changes.
* WEIGHTING = none (each cell-year weighted equally, as Table 2) or sales (iweight = sales in the cell-year, as N4-C3).
* If rc on the cell panel reproduces the transaction-level csdid and panel reproduces Table 2, the gap between the
* two is the estimator (within-cell change versus cross-sectional comparison), not the unit of observation.
* WINSOR = 0 (default) | 1: the cell-year adjusted price is winsorised at the 1st and 99th percentiles of its sale
* year before the estimator; the percentiles come from the whole estimation panel of the chosen state subset
* (treated and comparison cells, every year), the WINS1 rule of the 19 September outlier run (SI Figure N4-C2).
clear all
set more off
set maxvar 32767
set linesize 220
do 00_project_paths.do
local common : environment COMMON_PANEL_DTA
local out : environment OUTDIR
local weighting : environment WEIGHTING
local mode : environment PANEL_MODE
local share : environment CONTROL_SHARE
if "`share'" == "" local share 1
if "`weighting'" == "" local weighting none
if "`mode'" == "" local mode rc
assert inlist("`weighting'", "none", "sales")
assert inlist("`mode'", "rc", "panel")
* CONTROL_GROUP (added 23 November 2026: site selection) chooses the comparison cells:
*   all    (default) every cell with no large opening by 2025, plus the not-yet-treated cells (Table 1).
*   future only cells that are also chosen for a large data centre: cells within 1 km of a large site of the same
*          type with no data centre operating by the end of 2025 (planned, under construction, opening after 2025,
*          or found not operating in the site audit; the flags fs_<spec> of FUTURE_CELLS_CSV, written by
*          future_cells.py), cells whose own recorded large opening is after 2025, and the not-yet-treated cells that
*          the notyet option uses anyway. Cells that are never near a large site are dropped.
*   notyet only cells with a recorded large opening: by 2025 (treated; comparison cells while not yet treated) or
*          after 2025 (comparison cells in every year). No planned or under-construction sites.
*   local25 / local15 (added 25 November 2026; Supplementary Note N4, the rule of Table N4-C1): only comparison cells in the
*          neighbourhood of the sites of this type. local25 keeps the treated cells and the untreated cells 2-5 km from the
*          nearest site of the type with a recorded opening year through 2025 (the 1-2 km band is a buffer); local15 keeps the
*          untreated cells within 5 km. Distances from the cell centre: LOCAL_CELLS_CSV, written by local_cells.py.
local cg : environment CONTROL_GROUP
if "`cg'" == "" local cg all
assert inlist("`cg'", "all", "future", "notyet", "local25", "local15")
capture erase "`out'/task.complete"

* SPEC = L40SQ (default, Table 1) | HYP40SQ | COLO40SQ | HSO40SQ | NHO40SQ: the L40SQ clock restricted to one facility type.
*      | HYPLT100 | HYPGE100 | COLOLT100 | COLOGE100 (added 24 November 2026): large HYPERSCALE / COLOCATION
*        sites with a reported capacity below / at or above 100 MW (map_types.py), under the same rule: a cell whose first
*        large opening is of another type or of the other capacity band is dropped. CONTROL_GROUP must be all for these.
*      | HRAW40 (added 25 November 2026, Supplementary Note N4: the size definition without the floor-area rule): HYPERSCALE sites
*        with a reported capacity of at least 40 MW, whatever their floor area. The type-pure rule then uses the clock of all sites of
*        at least 40 MW (L40) in place of L40SQ: a cell whose first such opening is not a HYPERSCALE site is dropped.
* Type-pure comparison: a cell whose first large (L40SQ) opening within 1 km belongs to another type is dropped, so the
* treated cells are those whose first large opening is of this type and the controls are the never-L40SQ cells.
local spec : environment SPEC
if "`spec'" == "" local spec L40SQ
assert inlist("`spec'", "L40SQ", "HYP40SQ", "COLO40SQ", "HSO40SQ", "NHO40SQ") | inlist("`spec'", "HYPLT100", "HYPGE100", "COLOLT100", "COLOGE100", "HRAW40")
* the clock of all large sites that the type clock is compared with: L40SQ, or L40 for the capacity-only definition (HRAW40)
local allclock "L40SQ"
if "`spec'" == "HRAW40" local allclock "L40"
if "`spec'" == "L40SQ" {
    use grid_id sale_year g_L40SQ n_sales state_county_num qadj_ln_price state using "`common'", clear
}
else {
    use grid_id sale_year g_`allclock' g_`spec' n_sales state_county_num qadj_ln_price state using "`common'", clear
    if "`allclock'" != "L40SQ" rename g_`allclock' g_L40SQ      // below, g_L40SQ is the clock of all large sites under the definition in use
    quietly count if !missing(g_L40SQ) & (missing(g_`spec') | g_`spec' != g_L40SQ)
    di "SPEC `spec': " r(N) " cell-years whose first large opening is of another type are dropped"
    drop if !missing(g_L40SQ) & (missing(g_`spec') | g_`spec' != g_L40SQ)
    replace g_L40SQ = g_`spec'
    drop g_`spec'
}
isid grid_id sale_year
* ANN_CLOCK = "" (default) | known | solid | impute | opensame (added 27 November 2026; Supplementary Note N4: the announcement-year
* event date of the ten-state Table N4-C2, for the large HYPERSCALE sample). The event year of a cell becomes the year in which
* the first large HYPERSCALE project within the radius was announced (ANN_CELLS_CSV, written by ann_cells.py):
*   known    collected announcement years (for sites not opened by 2025 also the announcement table of August 2026); a cell with
*            a large HYPERSCALE site within the radius that has no year is dropped
*   solid    as known, with the collected years that lack solid evidence treated as missing
*   impute   as known, with the missing years of opened sites set to the opening year minus the median lag
*   opensame the opening clock on the cells that known keeps (the like-for-like comparison)
* The sample rules are unchanged: the type-pure rule above uses the opening clocks, and the rules below (a clock of 2005 or
* earlier drops the cell, a clock after 2025 leaves it untreated) apply to the clock of the task. Cells near large HYPERSCALE
* sites that were announced but are not operating by 2025 are untreated in the opening design and treated here.
* Needs SPEC=HYP40SQ and CONTROL_GROUP=all. ann_clock.csv (one row) records what the clock changes, in cells.
* 30 November 2026: SPEC=L40SQ (all large sites) and SPEC=COLO40SQ (large COLOCATION sites) are accepted as well.
* ann_cells.py then writes the clocks of those sites by the same rules, and the lines below are the same for every clock: where the
* comments say large HYPERSCALE sites, read the sites of the clock of the task.
local ann : environment ANN_CLOCK
if "`ann'" != "" {
    if !inlist("`ann'", "known", "solid", "impute", "opensame") {
        di as error "ANN_CLOCK must be empty, known, solid, impute or opensame; got `ann'"
        exit 198
    }
    if !inlist("`spec'", "HYP40SQ", "L40SQ", "COLO40SQ") | "`cg'" != "all" {
        di as error "ANN_CLOCK needs SPEC=HYP40SQ, L40SQ or COLO40SQ and CONTROL_GROUP=all"
        exit 198
    }
    local anncsv : environment ANN_CELLS_CSV
    confirm file "`anncsv'"
    preserve
        import delimited using "`anncsv'", clear varnames(1) case(lower) asdouble
        confirm numeric variable g_open g_ann_known g_ann_solid g_ann_impute drop_known drop_solid drop_impute
        keep grid_id g_open g_ann_known g_ann_solid g_ann_impute drop_known drop_solid drop_impute
        isid grid_id
        tempfile annmap
        save `annmap'
    restore
    merge m:1 grid_id using `annmap', keep(master match) gen(__am)
    * the opening clock of the announcement file must be the clock of the panel: the same sites, coordinates and radius
    assert (g_open == g_L40SQ) | (missing(g_open) & missing(g_L40SQ))
    local annv = cond("`ann'" == "opensame", "known", "`ann'")
    gen byte __drop = (drop_`annv' == 1 & __am == 3)
    if "`ann'" == "opensame" gen double __gnew = g_L40SQ
    else gen double __gnew = g_ann_`annv'
    egen byte __tag = tag(grid_id)
    * counts in cells (local names of at most 31 characters): n1 cells before, n2 dropped, n3 dropped with an opening in 2006-2025,
    * n4 kept, n5 kept with an opening in 2006-2025, n6 kept with the task's clock in 2006-2025, n7 kept with the clock in 2005 or
    * earlier (removed by the 2005 rule below), n8 clock before the opening year, n9 clock in the opening year, n10 treated by the
    * clock but with no opening in 2006-2025, n11 cell-years dropped
    quietly count if __tag
    local n1 = r(N)
    quietly count if __tag & __drop
    local n2 = r(N)
    quietly count if __tag & __drop & inrange(g_L40SQ, 2006, 2025)
    local n3 = r(N)
    quietly count if __tag & !__drop
    local n4 = r(N)
    quietly count if __tag & !__drop & inrange(g_L40SQ, 2006, 2025)
    local n5 = r(N)
    quietly count if __tag & !__drop & inrange(__gnew, 2006, 2025)
    local n6 = r(N)
    quietly count if __tag & !__drop & inrange(__gnew, 1, 2005)
    local n7 = r(N)
    quietly count if __tag & !__drop & inrange(g_L40SQ, 2006, 2025) & __gnew < g_L40SQ
    local n8 = r(N)
    quietly count if __tag & !__drop & inrange(g_L40SQ, 2006, 2025) & __gnew == g_L40SQ
    local n9 = r(N)
    quietly count if __tag & !__drop & inrange(__gnew, 2006, 2025) & !inrange(g_L40SQ, 2006, 2025)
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
    drop if __drop
    replace g_L40SQ = __gnew
    drop __am __drop __gnew __tag g_open g_ann_known g_ann_solid g_ann_impute drop_known drop_solid drop_impute
    sort grid_id sale_year
    isid grid_id sale_year
}
* STATE_SUBSET = all (default) | old (the original ten study states, OLD_STATES) | new (the other states of the pool)
*              | only:XX (one state) | drop:XX (all states but XX) | olddrop:XX | newdrop:XX (old / new group without XX)
local subset : environment STATE_SUBSET
if "`subset'" == "" local subset all
local kind "`subset'"
local subset_state ""
if !inlist("`subset'", "all", "old", "new") {
    if regexm("`subset'", "^(only|drop|olddrop|newdrop):([A-Z][A-Z])$") {
        local kind = regexs(1)
        local subset_state = regexs(2)
    }
    else {
        di as error "STATE_SUBSET must be all, old, new, only:XX, drop:XX, olddrop:XX or newdrop:XX; got `subset'"
        exit 198
    }
}
local old_states : environment OLD_STATES
if inlist("`kind'", "old", "new", "olddrop", "newdrop") {
    assert "`old_states'" != ""
    gen byte __old = strpos(" `old_states' ", " " + state + " ") > 0
    if inlist("`kind'", "old", "olddrop") keep if __old
    else keep if !__old
    drop __old
}
if inlist("`kind'", "drop", "olddrop", "newdrop") keep if state != "`subset_state'"
if "`kind'" == "only" keep if state == "`subset_state'"
if _N == 0 {
    di as error "STATE_SUBSET `subset' leaves no cell-years"
    exit 2000
}
quietly levelsof state, local(states_in) clean
local n_states_in : word count `states_in'
local rows_all = _N
drop if inrange(g_L40SQ, 1, 2005)
* YEAR_MAX = "" (default: cell-years through 2025) | yyyy (added 24 November 2026: the data source). The
* cell-years after yyyy are dropped. CoreLogic's records end in October 2024 and the later sales come from ATTOM, so
* YEAR_MAX=2023 leaves cell-years built from CoreLogic sales only (2024 mixes the two sources). A cell whose first opening
* is after yyyy has no treated year left: like the cells with an opening after 2025 it is a comparison cell in every
* remaining year (g_first = 0), and CONTROL_GROUP counts it among the cells with their own later opening.
local year_max : environment YEAR_MAX
local last_year = 2025
local year_dropped_rows = 0
if "`year_max'" != "" {
    if !regexm("`year_max'", "^20[0-9][0-9]$") {
        di as error "YEAR_MAX must be a year such as 2023; got `year_max'"
        exit 198
    }
    local last_year = real("`year_max'")
    assert inrange(`last_year', 2010, 2024)
    quietly count if sale_year > `last_year'
    local year_dropped_rows = r(N)
    di "YEAR_MAX `year_max': " r(N) " cell-years after `year_max' are dropped"
    drop if sale_year > `last_year'
    quietly count
    if r(N) == 0 {
        di as error "YEAR_MAX `year_max' leaves no cell-years"
        exit 2000
    }
}
gen byte __late = (g_L40SQ > `last_year' & !missing(g_L40SQ))
gen int g_first = g_L40SQ
replace g_first = 0 if missing(g_first) | g_first > `last_year'
* COVARIATES = "" (default) | none | reg | dripw (added 25 November 2026; Supplementary Note N4, the rule of Table N4-C11):
* parallel trends conditional on Census 2000 characteristics of the tract that contains the cell centre (log population
* density, minority share, renter share, log median household income; COVARIATES_CSV, complete cells only).
*   none   no covariates, on the cells with complete characteristics (what the sample restriction alone does)
*   reg    outcome-regression adjustment on the four characteristics
*   dripw  doubly robust: logit propensity-score weighting plus outcome regression (Sant'Anna and Zhao 2020); with few
*          treated cells in a cohort the logit may not converge, and the task then ends with task.failed
* COV_VARS = "" (default: all four) | a list of density minority renter income (added 26 November 2026): the characteristics
*   that enter the adjustment, to see which of them moves the estimate. The sample stays the cells with all four.
* With COVARIATES set, covariate_balance.csv is written: the four characteristics of the treated and of the comparison cells
*   of the task (one row per characteristic, cells not cell-years), after every sample rule.
* COV_CENTER = "" (default: the characteristics as recorded) | county (added 26 November 2026, evening): each characteristic
*   enters as its deviation from the mean over the cells of the same county. The outcome has the annual price change of the
*   county removed (the county-by-year effects of the first stage), so a cell's price is measured relative to its county; with
*   COV_CENTER=county the characteristics are measured the same way, as the individual-sales design does when it absorbs the
*   year-specific terms next to county-by-year effects. The county mean is taken over every cell of the run's cell panel
*   that has complete characteristics, each cell counted once, before SPEC, STATE_SUBSET, COHORTS or CONTROL_GROUP remove
*   any cell: it is a property of the county, the same in every task of the run. Needs COVARIATES = reg or dripw.
*   covariate_balance.csv then describes the centred characteristics (status.csv: cov_center).
local covmode : environment COVARIATES
local cov_dropped_rows = 0
local covX ""
local covall "ln_pop_density_2000 minority_share_2000 renter_share_2000 ln_med_income_2000"
local covvars : environment COV_VARS
local covcenter : environment COV_CENTER
local cov_center_counties = .
* COV_SET = "" (default: the Census 2000 characteristics above) | site (added 6 December 2026): the adjustment uses the physical
*   siting conditions of the cell in place of the Census 2000 characteristics: the log length of transmission lines within
*   2 km, the log distance to the nearest substation and the log public water supply (ln_hv_km_2km, ln_sub_dist,
*   water_supply_ln of SITE_CSV, the cell file behind the suitability index of Supplementary Note N7; each is log(1 + x)).
*   The sample rule stays the one above (cells with complete Census 2000 characteristics, the cells of COVARIATES=none), so
*   the task differs from the Census 2000 tasks in the adjustment only; a cell without the three conditions would be dropped
*   (status.csv: site_dropped_rows). Needs COVARIATES = reg or dripw; not with COV_VARS or COV_CENTER. covariate_balance.csv
*   then lists the three conditions first and the four Census 2000 characteristics after them; status.csv gets the columns
*   cov_set and site_dropped_rows (written only with COV_SET, so every other task writes the file it wrote before).
local covset : environment COV_SET
local site_dropped_rows = 0
local covbal "`covall'"
if "`covset'" != "" {
    if "`covset'" != "site" {
        di as error "COV_SET must be empty or site; got `covset'"
        exit 198
    }
    if !inlist("`covmode'", "reg", "dripw") {
        di as error "COV_SET needs COVARIATES = reg or dripw"
        exit 198
    }
    if "`covvars'" != "" | "`covcenter'" != "" {
        di as error "COV_SET cannot be combined with COV_VARS or COV_CENTER"
        exit 198
    }
}
if "`covmode'" == "" & "`covvars'" != "" {
    di as error "COV_VARS needs COVARIATES"
    exit 198
}
if "`covcenter'" != "" {
    if "`covcenter'" != "county" {
        di as error "COV_CENTER must be empty or county; got `covcenter'"
        exit 198
    }
    if !inlist("`covmode'", "reg", "dripw") {
        di as error "COV_CENTER needs COVARIATES = reg or dripw"
        exit 198
    }
}
if "`covmode'" != "" {
    assert inlist("`covmode'", "none", "reg", "dripw")
    local covcsv : environment COVARIATES_CSV
    confirm file "`covcsv'"
    local covX "`covall'"
    if "`covvars'" != "" {
        assert inlist("`covmode'", "reg", "dripw")
        local covX ""
        foreach k of local covvars {
            if "`k'" == "density" local covX "`covX' ln_pop_density_2000"
            else if "`k'" == "minority" local covX "`covX' minority_share_2000"
            else if "`k'" == "renter" local covX "`covX' renter_share_2000"
            else if "`k'" == "income" local covX "`covX' ln_med_income_2000"
            else {
                di as error "COV_VARS: unknown name `k' (density, minority, renter, income)"
                exit 198
            }
        }
        local covX = trim("`covX'")
        local ndup : list dups covX
        assert "`ndup'" == ""
    }
    di "COVARIATES `covmode': characteristics in the adjustment: `covX'" cond("`covcenter'" == "county", " (deviations from the county mean)", "")
    preserve
        * with COV_CENTER the characteristics are read in double precision, so that the deviations are exact; without it the
        * file is read as before (the tasks already run are reproduced bit for bit)
        local asd = cond("`covcenter'" == "county", "asdouble", "")
        import delimited using "`covcsv'", clear varnames(1) case(lower) `asd'
        keep if complete == 1
        keep grid_id state `covall'
        rename state cov_state
        isid grid_id
        tempfile covs
        save `covs'
        if "`covcenter'" == "county" {
            * county means over every cell of the cell panel with complete characteristics (one row per cell), before any sample rule
            use grid_id state_county_num using "`common'", clear
            bysort grid_id (state_county_num): assert state_county_num[1] == state_county_num[_N]
            by grid_id: keep if _n == 1
            assert !missing(state_county_num)
            merge 1:1 grid_id using `covs', keep(match) nogenerate
            local worst = 0
            foreach v of local covall {
                assert !missing(`v')
                confirm double variable `v'
                bysort state_county_num: egen double __m = mean(`v')
                replace `v' = `v' - __m
                drop __m
                bysort state_county_num: egen double __m = mean(`v')
                quietly summarize __m
                local worst = max(`worst', abs(r(min)), abs(r(max)))
                drop __m
            }
            assert `worst' < 1e-8
            bysort state_county_num: gen long __n = _N
            quietly summarize __n
            local cmin = r(min)
            quietly count if __n == 1
            local csingle = r(N)
            quietly tab state_county_num
            local cov_center_counties = r(r)
            di "COV_CENTER county: characteristics centred on the mean of " _N " cells in `cov_center_counties' counties (smallest county: `cmin' cells; counties with one cell: `csingle'); largest county mean after centring " %9.2e `worst'
            local covcheck : environment COV_CHECK
            if "`covcheck'" == "1" {
                * test only: the centred values, for the comparison with the checker's own calculation
                sort grid_id
                export delimited grid_id state_county_num `covall' using "`out'/cov_center_cells.csv", replace
            }
            keep grid_id cov_state `covall'
            sort grid_id
            save `covs', replace
        }
    restore
    merge m:1 grid_id using `covs', keep(master match) gen(__cm)
    quietly count if __cm == 1
    local cov_dropped_rows = r(N)
    di "COVARIATES `covmode': " r(N) " cell-years of cells without complete Census 2000 characteristics are dropped"
    drop if __cm == 1
    assert state == cov_state
    drop __cm cov_state
    sort grid_id sale_year
    if "`covset'" == "site" {
        * the siting conditions of the cell, read in double precision; the Census 2000 characteristics stay in memory for the
        * balance table and do not enter the adjustment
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
        di "COV_SET site: " r(N) " cell-years of cells without the three siting conditions are dropped"
        drop if __bad
        drop __sm __bad
        local covX "`sitevars'"
        local covbal "`sitevars' `covall'"
        di "COV_SET site: characteristics in the adjustment: `covX' (in place of the Census 2000 characteristics)"
        sort grid_id sale_year
    }
}
* COHORTS = "" (default: every opening cohort) | "lo-hi" (added 23 November 2026: timing): only the
* cells whose first opening falls in lo..hi stay treated. The cells first treated in another year through 2025 leave
* the sample: they are treated at some point, so they are neither part of this estimate nor clean comparison cells.
* With ANN_CLOCK (7 December 2026) g_first is the clock of the task, so the range is read on the announcement
* years: the cells announced in lo..hi stay treated, the cells announced in another year leave the sample.
local cohorts : environment COHORTS
local cohort_dropped_rows = 0
if "`cohorts'" != "" {
    if !regexm("`cohorts'", "^([0-9][0-9][0-9][0-9])-([0-9][0-9][0-9][0-9])$") {
        di as error "COHORTS must look like 2006-2020; got `cohorts'"
        exit 198
    }
    local c_lo = real(regexs(1))
    local c_hi = real(regexs(2))
    assert `c_lo' <= `c_hi'
    quietly count if g_first > 0 & !inrange(g_first, `c_lo', `c_hi')
    local cohort_dropped_rows = r(N)
    di "COHORTS `cohorts': " r(N) " cell-years of cells first treated in another year are dropped"
    drop if g_first > 0 & !inrange(g_first, `c_lo', `c_hi')
}
* ---- comparison group (CONTROL_GROUP) ----
local future_cells = .
local late_cells = .
local never_dropped_rows = 0
local local_cells = .
if inlist("`cg'", "local25", "local15") {
    local lcsv : environment LOCAL_CELLS_CSV
    confirm file "`lcsv'"
    local dvar = "d_" + lower("`spec'") + "_km"
    preserve
        import delimited using "`lcsv'", clear varnames(1) case(lower)
        confirm numeric variable `dvar'
        keep grid_id `dvar'
        rename `dvar' __dkm
        isid grid_id
        tempfile loc
        save `loc'
    restore
    merge m:1 grid_id using `loc', keep(master match) nogenerate
    local d_lo = cond("`cg'" == "local25", 2, 0)
    * an untreated cell stays when its distance to the nearest site of the type lies in the band; cells with no such site within 20 km have no distance
    quietly count if g_first == 0 & !(__dkm >= `d_lo' & __dkm <= 5)
    local never_dropped_rows = r(N)
    di "CONTROL_GROUP `cg': " r(N) " cell-years of untreated cells outside the `d_lo'-5 km band are dropped"
    drop if g_first == 0 & !(__dkm >= `d_lo' & __dkm <= 5)
    preserve
        bysort grid_id: keep if _n == 1
        quietly count if g_first == 0
        local local_cells = r(N)
        quietly summarize __dkm if g_first > 0
        di "CONTROL_GROUP `cg': comparison cells in the band " `local_cells' "; treated cells' distance to the nearest site of the type: max " %5.2f r(max) " km"
    restore
    drop __dkm
    sort grid_id sale_year
}
if inlist("`cg'", "future", "notyet") {
    gen byte __fs = 0
    if "`cg'" == "future" {
        local fcsv : environment FUTURE_CELLS_CSV
        confirm file "`fcsv'"
        local fsvar = "fs_" + lower("`spec'")
        preserve
            import delimited using "`fcsv'", clear varnames(1) case(lower)
            confirm numeric variable `fsvar'
            keep grid_id `fsvar'
            rename `fsvar' __fs_in
            isid grid_id
            tempfile fut
            save `fut'
        restore
        merge m:1 grid_id using `fut', keep(master match) nogenerate
        replace __fs = 1 if __fs_in == 1
        drop __fs_in
    }
    quietly count if g_first == 0 & !(__fs | __late)
    local never_dropped_rows = r(N)
    di "CONTROL_GROUP `cg': " r(N) " cell-years of cells that are never near a large site are dropped"
    drop if g_first == 0 & !(__fs | __late)
    preserve
        bysort grid_id: keep if _n == 1
        quietly count if g_first == 0 & __fs
        local future_cells = r(N)
        quietly count if g_first == 0 & __late
        local late_cells = r(N)
    restore
    di "CONTROL_GROUP `cg': comparison cells near a future site " `future_cells' ", comparison cells with their own opening after 2025 " `late_cells'
    drop __fs
    sort grid_id sale_year
}
drop __late
local rows_in = _N
* subsets with too few treated cells that have a post-opening year (g <= 2024, or YEAR_MAX - 1) are skipped, not failed
local min_post : environment MIN_TREATED_POST
if "`min_post'" == "" local min_post 3
preserve
    bysort grid_id: keep if _n == 1
    quietly count if inrange(g_first, 2006, `last_year' - 1)
    local treated_post = r(N)
    quietly count if g_first > 0
    local treated_cells0 = r(N)
    local cells0 = _N
restore
if `treated_post' < `min_post' {
    di "STATE_SUBSET `subset': only `treated_post' treated cells with a post-opening year (minimum `min_post'); task skipped"
    clear
    set obs 1
    gen str12 weighting = "`weighting'"
    gen str8 panel_mode = "`mode'"
    gen str24 state_subset = "`subset'"
    gen str12 spec = "`spec'"
    gen double states = `n_states_in'
    gen byte skipped = 1
    gen double treated_cells_post = `treated_post'
    gen double cells = `cells0'
    gen double treated_cells = `treated_cells0'
    gen double N_used = 0
    gen double clusters = 0
    gen double treated_clusters = 0
    gen double rows_in = `rows_in'
    export delimited using "`out'/status.csv", replace
    file open M using "`out'/task.complete", write replace
    file write M "complete (skipped: too few treated cells with a post-opening year)" _n
    file close M
    exit
}
local winsor : environment WINSOR
if "`winsor'" == "" local winsor 0
assert inlist("`winsor'", "0", "1")
local n_low 0
local n_high 0
local n_low_treated 0
local n_high_treated 0
if `winsor' == 1 {
    assert !missing(qadj_ln_price)
    bysort sale_year: egen double __lo = pctile(qadj_ln_price), p(1)
    bysort sale_year: egen double __hi = pctile(qadj_ln_price), p(99)
    quietly count if qadj_ln_price < __lo
    local n_low = r(N)
    quietly count if qadj_ln_price > __hi
    local n_high = r(N)
    quietly count if qadj_ln_price < __lo & g_first > 0
    local n_low_treated = r(N)
    quietly count if qadj_ln_price > __hi & g_first > 0
    local n_high_treated = r(N)
    replace qadj_ln_price = __lo if qadj_ln_price < __lo
    replace qadj_ln_price = __hi if qadj_ln_price > __hi
    drop __lo __hi
    di "winsorised cell-years: " `n_low' " below the 1st and " `n_high' " above the 99th percentile of their year (treated cells: " `n_low_treated' " / " `n_high_treated' ")"
}
bysort grid_id (sale_year): gen byte __first = (_n == 1)
quietly count if __first & g_first == 0
local control_cells_in = r(N)
if `share' < 1 {
    gen double __u = runiform() if __first
    bysort grid_id (sale_year): replace __u = __u[1]
    drop if g_first == 0 & __u > `share'
    drop __u
}
quietly count if __first & g_first == 0
local control_cells = r(N)
drop __first
local rows = _N
local w ""
if "`weighting'" == "sales" local w "[iw = n_sales]"
local iv ""
if "`mode'" == "panel" local iv "ivar(grid_id)"
preserve
    bysort grid_id: keep if _n == 1
    local cells = _N
    quietly count if g_first > 0
    local treated_cells = r(N)
    quietly tab state_county_num
    local clusters = r(r)
    quietly tab state_county_num if g_first > 0
    local treated_clusters = r(r)
restore
quietly count if g_first > 0
local treated_rows = r(N)

* ---- the characteristics of the treated and of the comparison cells of this task (COVARIATES only) ----
if "`covmode'" != "" {
    preserve
        bysort grid_id: keep if _n == 1
        gen byte __tr = (g_first > 0)
        tempname B
        tempfile bal
        postfile `B' str24 variable double(treated_cells mean_treated sd_treated p10_treated p90_treated min_treated max_treated comparison_cells mean_comparison sd_comparison p10_comparison p90_comparison std_diff comp_share_in_treated_range) using `bal', replace
        foreach v of local covbal {
            assert !missing(`v')
            quietly summarize `v' if __tr, detail
            local nt = r(N)
            local mt = r(mean)
            local st = r(sd)
            local t10 = r(p10)
            local t90 = r(p90)
            local tmin = r(min)
            local tmax = r(max)
            quietly summarize `v' if !__tr, detail
            local nc = r(N)
            local mc = r(mean)
            local sc = r(sd)
            local c10 = r(p10)
            local c90 = r(p90)
            quietly count if !__tr & inrange(`v', `tmin', `tmax')
            local inr = r(N) / `nc'
            post `B' ("`v'") (`nt') (`mt') (`st') (`t10') (`t90') (`tmin') (`tmax') (`nc') (`mc') (`sc') (`c10') (`c90') ((`mt' - `mc') / sqrt((`st'^2 + `sc'^2) / 2)) (`inr')
        }
        postclose `B'
        use `bal', clear
        format treated_cells comparison_cells %12.0f
        export delimited using "`out'/covariate_balance.csv", replace
        list, noobs abbreviate(24)
    restore
}

* ---- The estimator ----
local covs ""
if inlist("`covmode'", "reg", "dripw") local covs "`covX'"
local est = cond("`covmode'" == "dripw", "dripw", "reg")
capture noisily csdid qadj_ln_price `covs' `w', `iv' time(sale_year) gvar(g_first) method(`est') cluster(state_county_num) notyet long2
if _rc {
    local rc = _rc
    file open F using "`out'/task.failed", write replace
    file write F "csdid returned error `rc' (SPEC `spec', COVARIATES `covmode' `covcenter')" _n
    file close F
    exit `rc'
}
estimates store MAIN
local N = e(N)
tempname A E P
tempfile agg ev pre
postfile `A' str12 window double b se p lb ub using `agg', replace
postfile `E' str12 term double event_time b se p lb ub using `ev', replace
postfile `P' str40 statistic double value using `pre', replace
* small state subsets may have no cohort in a window (e.g. no opening before 2020 -> no years 6-10): post missing
foreach w in "1 3" "1 5" "6 10" {
    estimates restore MAIN
    local wl = subinstr("`w'", " ", "_", .)
    capture estat cevent, window(`w')
    if _rc {
        di "estat cevent window(`w') not available (rc=" _rc ")"
        post `A' ("years_`wl'") (.) (.) (.) (.) (.)
        continue
    }
    matrix T = r(table)
    post `A' ("years_`wl'") (T[1,1]) (T[2,1]) (T[4,1]) (T[5,1]) (T[6,1])
}
estimates restore MAIN
capture estat simple
if !_rc {
    matrix T = r(table)
    post `A' ("simple") (T[1,1]) (T[2,1]) (T[4,1]) (T[5,1]) (T[6,1])
}
else post `A' ("simple") (.) (.) (.) (.) (.)
estimates restore MAIN
capture estat pretrend, window(-5 -2)
if !_rc {
    post `P' ("pretrend_chi2_p_window_m5_m2") (r(pchi2))
    capture post `P' ("pretrend_chi2_window_m5_m2") (r(chi2))
}
else post `P' ("pretrend_chi2_p_window_m5_m2") (.)
estimates restore MAIN
capture estat pretrend
if !_rc post `P' ("pretrend_chi2_p_all") (r(pchi2))
else post `P' ("pretrend_chi2_p_all") (.)
* Event-coefficient joint test = the Table 2 pre-test (csdid_cov.do): estat event -> estore -> test Tm5..Tm2.
* csdid's estat pretrend above is a Wald test on the group-time ATT(g,t) matrix; cohorts with 1-2 county
* clusters make its chi2 explode (p = 0 even for the exact Table 2 replication), so only event_pre_p_* is reported.
estimates restore MAIN
capture estat event, window(-6 10) estore(EVENT)
local enames ""
if !_rc {
    matrix EB = r(b)
    local enames : colnames EB
    estimates restore EVENT
}
foreach rng in "5 2" "6 2" "6 4" "3 2" {
    local hi : word 1 of `rng'
    local lo : word 2 of `rng'
    local terms ""
    foreach name of local enames {
        if regexm("`name'", "^Tm([0-9]+)$") {
            if inrange(real(regexs(1)), `lo', `hi') local terms "`terms' `name'"
        }
    }
    local p = .
    if "`terms'" != "" {
        capture test `terms'
        if !_rc local p = r(p)
    }
    post `P' ("event_pre_p_m`hi'_m`lo'") (`p')
}
estimates restore MAIN
capture estat event, window(-5 10)
if !_rc {
    matrix T = r(table)
    local names : colnames r(b)
    local j 0
    foreach term of local names {
        local ++j
        local k = .
        if regexm("`term'", "^Tm([0-9]+)$") local k = -real(regexs(1))
        if regexm("`term'", "^Tp([0-9]+)$") local k = real(regexs(1))
        if missing(`k') continue
        post `E' ("`term'") (`k') (T[1,`j']) (T[2,`j']) (T[4,`j']) (T[5,`j']) (T[6,`j'])
    }
}
postclose `A'
postclose `E'
postclose `P'
estimates save "`out'/group_time.ster", replace
use `agg', clear
export delimited using "`out'/aggregates.csv", replace
use `ev', clear
export delimited using "`out'/events.csv", replace
use `pre', clear
export delimited using "`out'/pretests.csv", replace
clear
set obs 1
gen str12 weighting = "`weighting'"
gen str8 panel_mode = "`mode'"
gen str24 state_subset = "`subset'"
gen str12 spec = "`spec'"
gen double states = `n_states_in'
gen byte skipped = 0
gen double treated_cells_post = `treated_post'
gen byte winsor = `winsor'
gen double winsor_low = `n_low'
gen double winsor_high = `n_high'
gen double winsor_low_treated = `n_low_treated'
gen double winsor_high_treated = `n_high_treated'
gen str8 outcome = "resid"
gen double control_share = `share'
gen str8 control_sampling = "cell"
gen double control_cells_in = `control_cells_in'
gen double control_cells = `control_cells'
gen str8 control_group = "`cg'"
gen double future_cells = `future_cells'
gen double late_cells = `late_cells'
gen double never_dropped_rows = `never_dropped_rows'
gen double local_cells = `local_cells'
gen str12 cohorts = "`cohorts'"
gen double cohort_dropped_rows = `cohort_dropped_rows'
gen str4 year_max = "`year_max'"
gen double year_dropped_rows = `year_dropped_rows'
gen str8 covariates = "`covmode'"
gen str40 cov_vars = "`covvars'"
gen str8 cov_center = "`covcenter'"
gen double cov_center_counties = `cov_center_counties'
gen double cov_dropped_rows = `cov_dropped_rows'
if "`covset'" != "" {
    gen str8 cov_set = "`covset'"
    gen double site_dropped_rows = `site_dropped_rows'
}
gen double rows_all = `rows_all'
gen double rows_in = `rows_in'
gen double rows = `rows'
gen double treated_rows = `treated_rows'
gen double cells = `cells'
gen double treated_cells = `treated_cells'
gen double clusters = `clusters'
gen double treated_clusters = `treated_clusters'
gen double N_used = `N'
format rows_all rows_in rows treated_rows cells treated_cells clusters treated_clusters N_used control_cells_in control_cells future_cells late_cells never_dropped_rows %12.0f
export delimited using "`out'/status.csv", replace
file open M using "`out'/task.complete", write replace
file write M "complete" _n
file close M
