* Grid stacked DiD (all cohorts, -5..+10, year-by-stack FE, adjusted price) with the estimation sample fixed BEFORE the
* corrective weights are computed. Same stacks, outcome, clocks and clusters as grid_stacked_v3_20260918 (raw) and
* grid_outlier_radius_v3_20260919 (WINS1); the only changes are:
*   1. stable_sample.do: singletons under the actual fixed-effect structure and stack-years without both arms are removed
*      iteratively until the sample no longer changes (previously reghdfe dropped singletons AFTER the weights were set);
*   2. the corrective weights are computed on that stable sample;
*   3. after each regression e(sample) is checked against the sample (no further rows may disappear), the weighted cohort
*      shares of treated and control rows are verified to be equal at every event time, and all support counts
*      (treated cells, cells observed before and after, counties, stacks) are taken from e(sample).
version 18
clear all
set more off
set maxvar 32767
do 00_project_paths.do
do stable_sample.do
do inference_checks.do
local out : environment OUTDIR
local spec : environment TYPE_SPEC
assert inlist("`spec'","L40","L40SQ")
local kpre 5
local kpost 10
local ymin 2005
local ymax 2025
do load_panel.do
keep grid_id sale_year state_county_num qadj_ln_price ln_price_mean g_first
compress
tempfile base stacks
save `base'

* ---------------------------------------------------------------- build the stacks (unchanged)
quietly levelsof g_first if g_first>0, local(cohorts)
local have 0
local used_cohorts ""
foreach a of local cohorts {
    local lo=max(`a'-`kpre',`ymin')
    local hi=min(`a'+`kpost',`ymax')
    use `base', clear
    keep if inrange(sale_year,`lo',`hi')
    gen byte treat=g_first==`a'
    keep if treat | g_first==0 | g_first>`hi'
    gen int stack=`a'
    gen int event_time=sale_year-`a'
    bysort event_time: egen byte __ht=max(treat)
    bysort event_time: egen byte __hc=max(!treat)
    keep if __ht & __hc
    drop __ht __hc
    quietly count if treat
    if r(N)>0 {
        if `have' append using `stacks'
        save `stacks', replace
        local have 1
        local used_cohorts "`used_cohorts' `a'"
    }
}
assert `have'==1
use `stacks', clear
di "Stacks used: `used_cohorts'"
egen long cell_stack=group(grid_id stack)
egen long year_stack=group(sale_year stack)
quietly count
local rows_assembled=r(N)
egen byte __tt=tag(grid_id stack) if treat
quietly count if __tt==1
local treated_assembled=r(N)
drop __tt

* ---------------------------------------------------------------- 1. final estimable sample, 2. weights on it
stable_sample, timefe(year_stack) supportby(stack event_time) logfile("`out'/sample_iterations.csv")
bysort event_time: egen double __nt=total(treat)
bysort event_time: egen double __nc=total(1-treat)
bysort stack event_time: egen double __st=total(treat)
bysort stack event_time: egen double __sc=total(1-treat)
gen double stack_weight=1
replace stack_weight=(__st/__nt)/(__sc/__nc) if !treat
assert stack_weight>0 & !missing(stack_weight)
drop __nt __nc __st __sc
local evs ""
forvalues k=-`kpre'/`kpost' {
    if `k'!=-1 {
        local nm=cond(`k'<0,"d_m"+string(abs(`k')),cond(`k'==0,"d_0","d_p"+string(`k')))
        gen byte `nm'=treat & event_time==`k'
        local evs "`evs' `nm'"
    }
}
gen byte h_short=treat & inrange(event_time,1,5)
gen byte h_long=treat & inrange(event_time,6,10)
quietly count
local rows_stable=r(N)

tempfile coef tests supp
postfile B str16 outcome str8 model str16 term str16 status double b double se double p double lb double ub double N double N_clusters using `coef'
postfile T str16 outcome str24 hypothesis int requested tested double F double df double df_r double p using `tests'
postfile S str16 outcome str8 model double rows_assembled double treated_cells_assembled double rows_stable double rows_esample double treated_cells double treated_cells_pre_and_post double treated_counties double stacks double control_cell_years double max_share_gap using `supp'
capture program drop post_lincom
program define post_lincom
    args outcome model term expr n nclu
    quietly contrast_ok "`expr'"
    local eligible=r(ok)
    capture lincom `expr'
    if !_rc & `eligible' & r(se)>0 & !missing(r(se)) post B ("`outcome'") ("`model'") ("`term'") ("estimated") (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (`n') (`nclu')
    else post B ("`outcome'") ("`model'") ("`term'") ("not_estimable") (.) (.) (.) (.) (.) (`n') (`nclu')
end
* 3. checks on e(sample): nothing dropped, weighted cohort shares aligned, support counts
capture program drop esample_checks
program define esample_checks
    args outcome model outdir
    quietly count
    local nall=r(N)
    quietly count if e(sample)
    local nes=r(N)
    assert `nes'==`nall'
    assert e(N)==`nall'
    preserve
        keep if e(sample)
        * weighted share of each stack among treated rows and among (weighted) control rows, per event time
        gen double wt=stack_weight*treat
        gen double wc=stack_weight*(1-treat)
        bysort event_time: egen double __wt=total(wt)
        bysort event_time: egen double __wc=total(wc)
        bysort stack event_time: egen double __swt=total(wt)
        bysort stack event_time: egen double __swc=total(wc)
        gen double gap=abs(__swt/__wt-__swc/__wc)
        quietly summarize gap
        local maxgap=r(max)
        assert `maxgap'<1e-9
        egen byte __tt=tag(grid_id stack) if treat
        quietly count if __tt==1
        local tcells=r(N)
        bysort grid_id stack: egen byte has_pre=max(treat & event_time<0)
        bysort grid_id stack: egen byte has_post=max(treat & event_time>0)
        quietly count if __tt==1 & has_pre & has_post
        local tpp=r(N)
        egen byte __ct=tag(state_county_num) if treat
        quietly count if __ct==1
        local tcty=r(N)
        egen byte __st=tag(stack)
        quietly count if __st==1
        local nst=r(N)
        quietly count if !treat
        local ncy=r(N)
        keep if treat
        keep grid_id stack event_time sale_year state_county_num has_pre has_post
        export delimited using "`outdir'/`outcome'_`model'_treated_cell_years_esample.csv", replace
    restore
    post S ("`outcome'") ("`model'") (`nall') (.) (.) (`nes') (`tcells') (`tpp') (`tcty') (`nst') (`ncy') (`maxgap')
end
foreach y in qadj_ln_price {
    reghdfe `y' `evs' [aw=stack_weight], absorb(cell_stack year_stack) vce(cluster state_county_num)
    assert e(converged)==1
    local n=e(N)
    local nclu=e(N_clust)
    esample_checks `y' event "`out'"
    estimates save "`out'/`y'_event.ster", replace
    matrix BB=e(b)
    matrix VV=e(V)
    local pres ""
    local okterms ""
    foreach term of local evs {
        local pos=colnumb("BB","`term'")
        local ok 0
        if !missing(`pos') {
            quietly contrast_ok "`term'"
            local ok=r(ok)
        }
        if `ok' {
            local okterms "`okterms' `term'"
            post_lincom `y' event `term' `term' `n' `nclu'
            if inlist("`term'","d_m5","d_m4","d_m3","d_m2") local pres "`pres' `term'"
        }
        else post B ("`y'") ("event") ("`term'") ("not_estimable") (.) (.) (.) (.) (.) (`n') (`nclu')
    }
    local npre : word count `pres'
    capture test `pres'
    if !_rc & `npre'==4 & r(df)==4 & !missing(r(F),r(p)) post T ("`y'") ("pre_joint_m5_m2") (4) (`npre') (r(F)) (r(df)) (r(df_r)) (r(p))
    else post T ("`y'") ("pre_joint_m5_m2") (4) (`npre') (.) (.) (.) (.)
    preserve
        matrix VV2=e(V)
        local vnames : colnames VV2
        clear
        svmat double VV2, names(v)
        gen str32 term=""
        local j 0
        foreach nm of local vnames {
            local ++j
            local safe=cond("`nm'"=="_cons","cons","`nm'")
            replace term="`safe'" in `j'
            rename v`j' `safe'
        }
        order term
        quietly ds, has(type numeric)
        format `r(varlist)' %24.17g
        export delimited using "`out'/`y'_event_V.csv", replace
    restore
    foreach avg in pre_mean_m5_m2 short13 short long {
        if "`avg'"=="pre_mean_m5_m2" local parts "d_m5 d_m4 d_m3 d_m2"
        if "`avg'"=="short13" local parts "d_p1 d_p2 d_p3"
        if "`avg'"=="short" local parts "d_p1 d_p2 d_p3 d_p4 d_p5"
        if "`avg'"=="long" local parts "d_p6 d_p7 d_p8 d_p9 d_p10"
        local all_ok 1
        foreach part of local parts {
            local found : list part in okterms
            if !`found' local all_ok 0
        }
        if `all_ok' {
            local expr : subinstr local parts " " "+", all
            local nparts : word count `parts'
            post_lincom `y' event `avg' "(`expr')/`nparts'" `n' `nclu'
        }
        else post B ("`y'") ("event") ("`avg'") ("not_estimable") (.) (.) (.) (.) (.) (`n') (`nclu')
    }
    reghdfe `y' d_0 h_short h_long [aw=stack_weight], absorb(cell_stack year_stack) vce(cluster state_county_num)
    assert e(converged)==1
    local n=e(N)
    local nclu=e(N_clust)
    esample_checks `y' static "`out'"
    post_lincom `y' static short h_short `n' `nclu'
    post_lincom `y' static long h_long `n' `nclu'
}
postclose B
postclose T
postclose S
local outlier : environment OUTLIER
use `coef', clear
gen str8 spec="`spec'"
gen str8 outlier="`outlier'"
format N %18.0f
export delimited using "`out'/coefficients.csv", replace
use `tests', clear
gen str8 spec="`spec'"
gen str8 outlier="`outlier'"
export delimited using "`out'/joint_tests.csv", replace
use `supp', clear
replace rows_assembled=`rows_assembled'
replace treated_cells_assembled=`treated_assembled'
replace rows_stable=`rows_stable'
gen str8 spec="`spec'"
gen str8 outlier="`outlier'"
format rows_* control_cell_years %18.0f
export delimited using "`out'/support_esample.csv", replace
file open F using "`out'/task.complete", write replace
file write F "complete `spec' `outlier' cohorts:`used_cohorts'" _n
file close F
