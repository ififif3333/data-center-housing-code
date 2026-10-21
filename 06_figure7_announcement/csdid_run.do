* Table 3 CSDID (csdid, method(reg), not-yet-treated, long2, county clusters, reference year -1 relative to the clock) on the panel prepared by
* load_panel.do: the announcement clocks (ANNKNOWN, ANNSOLID, ANNIMPUTE) or the opening clock on the same cells (OPENSAME);
* no weights. No covariates. Event paths are exported for -7..+10; pre-tests -5..-2 and -7..-2. Support counts are taken from
* the estimation panel: treated cells, treated cells with a price in year -1 and in at least one of years 1-5 / 6-10.
version 18
clear all
set more off
set maxvar 32767
do 00_project_paths.do
local out : environment OUTDIR
local spec : environment TYPE_SPEC
local variant : environment VARIANT
do load_panel.do
keep grid_id sale_year state_county_num qadj_ln_price n_sales g_first
sort grid_id sale_year
quietly count
local n_rows=r(N)
* support and sales-density description of the estimation panel
gen int rel=sale_year-g_first if g_first>0
bysort grid_id: egen byte has_m1=max(rel==-1) if g_first>0
bysort grid_id: egen byte has_p15=max(inrange(rel,1,5)) if g_first>0
bysort grid_id: egen byte has_p610=max(inrange(rel,6,10)) if g_first>0
egen byte __t=tag(grid_id) if g_first>0
quietly count if __t==1
local treated_cells=r(N)
quietly count if __t==1 & has_m1 & has_p15
local treated_short=r(N)
quietly count if __t==1 & has_m1 & has_p610
local treated_long=r(N)
egen byte __c=tag(state_county_num) if g_first>0
quietly count if __c==1
local treated_counties=r(N)
quietly summarize n_sales
local sales_mean=r(mean)
quietly count if n_sales==1
local share_single=r(N)/`n_rows'
quietly summarize n_sales if g_first>0
local sales_mean_treated=r(mean)
drop rel has_m1 has_p15 has_p610 __t __c

local w ""
capture noisily csdid qadj_ln_price `w', ivar(grid_id) time(sale_year) gvar(g_first) method(reg) cluster(state_county_num) notyet long2
local rc=_rc
if `rc' {
    file open F using "`out'/task.failed", write replace
    file write F "csdid returned error `rc' for `spec' `variant'" _n
    file close F
    exit `rc'
}
estimates store MAIN
estimates save "`out'/group_time.ster", replace
local N=e(N)
preserve
    matrix GB=e(b)
    matrix GV=e(V)
    local gnames : colfullnames GB
    local gn=colsof(GB)
    clear
    set obs `gn'
    gen str40 term=""
    gen double b=.
    gen double se=.
    local j 0
    foreach nm of local gnames {
        local ++j
        quietly replace term="`nm'" in `j'
        quietly replace b=GB[1,`j'] in `j'
        quietly replace se=sqrt(GV[`j',`j']) in `j'
    }
    export delimited using "`out'/group_time.csv", replace
restore
tempname H
tempfile hs
postfile `H' str12 statistic double b se p lb ub N using `hs', replace
foreach h in short13 short long {
    local lo=cond("`h'"=="long",6,1)
    local hi=cond("`h'"=="short13",3,cond("`h'"=="short",5,10))
    estimates restore MAIN
    capture noisily estat cevent, window(`lo' `hi')
    local ok 0
    if !_rc {
        matrix T=r(table)
        local ok=!missing(T[1,1],T[2,1],T[4,1]) & T[2,1]>0
    }
    if `ok' post `H' ("`h'") (T[1,1]) (T[2,1]) (T[4,1]) (T[5,1]) (T[6,1]) (`N')
    else post `H' ("`h'") (.) (.) (.) (.) (.) (`N')
}
postclose `H'
estimates restore MAIN
estat event, window(-7 10) estore(EVENT)
matrix EB=r(b)
matrix EV=r(V)
estimates restore EVENT
local names : colnames EB
local preterms ""
local pre7terms ""
foreach name of local names {
    if regexm("`name'","^Tm([0-9]+)$") {
        if inrange(real(regexs(1)),2,5) local preterms "`preterms' `name'"
        if inrange(real(regexs(1)),2,7) local pre7terms "`pre7terms' `name'"
    }
}
local pre_p=.
local pre_n : word count `preterms'
if `pre_n'>0 {
    capture test `preterms'
    if !_rc local pre_p=r(p)
}
local pre7_p=.
local pre7_n : word count `pre7terms'
if `pre7_n'>0 {
    capture test `pre7terms'
    if !_rc local pre7_p=r(p)
}
preserve
    use `hs', clear
    gen str8 spec="`spec'"
    gen str8 variant="`variant'"
    gen double pre_joint_p=`pre_p'
    gen int pre_joint_terms=`pre_n'
    gen double pre_joint_m7_m2_p=`pre7_p'
    gen int pre_joint_m7_m2_terms=`pre7_n'
    gen double panel_rows=`n_rows'
    gen double treated_cells=`treated_cells'
    gen double treated_cells_short=`treated_short'
    gen double treated_cells_long=`treated_long'
    gen double treated_counties=`treated_counties'
    gen double sales_per_cell_year=`sales_mean'
    gen double sales_per_treated_cell_year=`sales_mean_treated'
    gen double share_single_sale_cell_years=`share_single'
    format N panel_rows %18.0f
    export delimited using "`out'/horizons.csv", replace
restore
tempname E
tempfile ev
postfile `E' str30 term double event_time b se p lb ub using `ev', replace
local j 0
foreach term of local names {
    local ++j
    local k=.
    if regexm("`term'","^Tm([0-9]+)$") local k=-real(regexs(1))
    if regexm("`term'","^Tp([0-9]+)$") local k=real(regexs(1))
    local b=EB[1,`j']
    local se=sqrt(EV[`j',`j'])
    local p=.
    local lb=.
    local ub=.
    if `se'>0 & !missing(`se') {
        local p=2*normal(-abs(`b'/`se'))
        local lb=`b'-invnormal(.975)*`se'
        local ub=`b'+invnormal(.975)*`se'
    }
    post `E' ("`term'") (`k') (`b') (`se') (`p') (`lb') (`ub')
}
postclose `E'
use `ev', clear
gen str8 spec="`spec'"
gen str8 variant="`variant'"
export delimited using "`out'/events.csv", replace
clear
svmat double EV, names(v)
gen str30 term=""
local j 0
foreach name of local names {
    local ++j
    replace term="`name'" in `j'
}
quietly ds, has(type numeric)
format `r(varlist)' %24.17g
export delimited using "`out'/event_covariance.csv", replace
file open F using "`out'/task.complete", write replace
file write F "complete `spec' `variant'" _n
file close F
