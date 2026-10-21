clear all
set more off
set maxvar 32767
do 00_project_paths.do
do ring_terms.do
local prep : environment PREP_DIR
local out : environment OUTDIR
local spec : environment RING_SPEC
assert inlist("`spec'","RING_OLD10","RING_FULL25","RING_OLD10_COUNTY","RING_FULL25_COUNTY")
use "`prep'/ring_common.dta", clear
local candidate_N=_N
local terms "$CLOSE_RINGS"
if strpos("`spec'","FULL25")>0 local terms "$ALL_RINGS"
local time_fe "zip_year_num"
local fe_label "zip_year"
if strpos("`spec'","COUNTY")>0 {
    local time_fe "county_year_num"
    local fe_label "county_year"
}
sort ring_row_id
quietly _datasignature
local before "`r(datasignature)'"
assert "`before'"!=""
* Only ring range and time FE differ; property FE and county clustering fixed.
reghdfe ln_price `terms', absorb(property_id `time_fe') vce(cluster state_county_num)
assert e(converged)==1
assert e(N)==`candidate_N'
assert e(sample)==1
local n=e(N)
local nc=e(N_clust)
local df=e(df_r)
sort ring_row_id
quietly _datasignature
assert "`r(datasignature)'"=="`before'"
assert `nc'>=2 & `df'>0
estimates save "`out'/model.ster", replace
matrix B=e(b)
matrix V=e(V)
_ms_omit_info e(b)
matrix O=r(omit)
tempfile coefficients joints support
tempname C J S
postfile `C' str32 spec str40 term double lower_km upper_km b se p lb ub N clusters str32 status using `coefficients', replace
local idx=0
foreach term of global ALL_RINGS {
    local ++idx
    local lower=cond(`idx'<=10,(`idx'-1)*.5,`idx'-6)
    local upper=cond(`idx'<=10,`idx'*.5,`idx'-5)
    local status "not_in_model"
    local pos=colnumb("B","`term'")
    if missing(`pos') local pos=colnumb("B","o.`term'")
    if !missing(`pos') {
        local status "omitted_or_collinear"
        if !O[1,`pos'] {
            local status "variance_not_estimable"
            if V[`pos',`pos']>0 & !missing(V[`pos',`pos']) local status "estimated"
        }
    }
    if "`status'"=="estimated" {
        lincom `term'
        post `C' ("`spec'") ("`term'") (`lower') (`upper') (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (`n') (`nc') ("`status'")
    }
    else post `C' ("`spec'") ("`term'") (`lower') (`upper') (.) (.) (.) (.) (.) (`n') (`nc') ("`status'")
}
postclose `C'
postfile `J' str32 spec str24 hypothesis str32 status int requested estimable double F df df_r p using `joints', replace
foreach group in close outer all {
    local requested=cond("`group'"=="close",10,cond("`group'"=="outer",15,25))
    local test_terms ""
    local positions ""
    local q=0
    local idx=0
    foreach term of global ALL_RINGS {
        local ++idx
        if "`group'"=="all" | ("`group'"=="close" & `idx'<=10) | ("`group'"=="outer" & `idx'>10) {
            local pos=colnumb("B","`term'")
            if !missing(`pos') {
                if !O[1,`pos'] & V[`pos',`pos']>0 & !missing(V[`pos',`pos']) {
                    local ++q
                    local test_terms "`test_terms' `term'"
                    local positions "`positions' `pos'"
                }
            }
        }
    }
    local status "no_estimable_terms"
    if strpos("`spec'","OLD10")>0 & "`group'"=="all" local requested=10
    if strpos("`spec'","OLD10")>0 & "`group'"=="outer" local status "not_in_model"
    if `q'>0 {
        local status "insufficient_covariance_rank"
        mata: st_numscalar("vrank",rank(st_matrix("V")[strtoreal(tokens(st_local("positions"))),strtoreal(tokens(st_local("positions")))]))
        if scalar(vrank)==`q' & `q'<`nc' {
            test `test_terms'
            local status=cond(`q'==`requested',"estimated","estimable_subset_only")
            post `J' ("`spec'") ("`group'") ("`status'") (`requested') (`q') (r(F)) (r(df)) (r(df_r)) (r(p))
        }
    }
    if !inlist("`status'","estimated","estimable_subset_only") post `J' ("`spec'") ("`group'") ("`status'") (`requested') (`q') (.) (.) (.) (.)
}
postclose `J'
postfile `S' str40 term double positive_rows positive_properties changing_properties changing_counties using `support', replace
foreach term of global ALL_RINGS {
    quietly count if `term'>0
    local rows=r(N)
    egen byte __p=tag(property_id) if `term'>0
    quietly count if __p
    local pp=r(N)
    drop __p
    bysort property_id: egen double __lo=min(`term')
    bysort property_id: egen double __hi=max(`term')
    egen byte __p=tag(property_id) if __lo<__hi
    egen byte __c=tag(state_county_num) if __lo<__hi
    quietly count if __p
    local cp=r(N)
    quietly count if __c
    post `S' ("`term'") (`rows') (`pp') (`cp') (r(N))
    drop __p __c __lo __hi
}
postclose `S'
use `coefficients', clear
export delimited using "`out'/coefficients.csv", replace
use `joints', clear
export delimited using "`out'/joint_tests.csv", replace
use `support', clear
export delimited using "`out'/support.csv", replace
clear
set obs 1
gen str32 spec="`spec'"
gen str16 time_FE="`fe_label'"
gen str100 sample_signature="`before'"
gen double N=`n'
gen double clusters=`nc'
gen byte all_common_rows_used=1
export delimited using "`out'/status.csv", replace
file open done using "`out'/task.complete", write replace
file write done "complete" _n
file close done
