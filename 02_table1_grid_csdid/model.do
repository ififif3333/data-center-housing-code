version 18
clear all
set more off
set maxvar 32767
do 00_project_paths.do
local out : environment OUTDIR
local prep : environment PREP_DIR
local spec : environment TYPE_SPEC
local outcome : environment OUTCOME
assert inlist("`spec'","L40","L40SQ","HRAW","COLO","HRAW40","COLO40")
assert inlist("`outcome'","qadj_ln_price","ln_price_mean")
import delimited using "`prep'/admission.csv", clear stringcols(1)
keep if spec=="`spec'"
assert _N==1
export delimited using "`out'/admission.csv", replace
local expected_rows=panel_rows[1]
local expected_never=never_grids[1]
local short_cells=short_grids[1]
local long_cells=long_grids[1]
local long_cohorts=long_cohorts[1]
if admitted[1]!=1 {
 file open F using "`out'/sample_signature.txt", write replace
 file write F "not_estimated:`spec'" _n
 file close F
 file open F using "`out'/task.complete", write replace
 file write F "skipped_insufficient_support" _n
 file close F
 exit
}
use "`prep'/common_panel.dta", clear
local gsource "g_`spec'"
drop if inrange(`gsource',1,2005)
gen int g_first=`gsource'
replace g_first=0 if missing(g_first) | g_first>2025
assert _N==`expected_rows'
assert !missing(qadj_ln_price,ln_price_mean,state_county_num)
isid grid_id sale_year
sort grid_id sale_year
quietly _datasignature grid_id sale_year g_first n_sales state_county_num
local sig "`r(datasignature)'"
assert "`sig'"!=""
file open F using "`out'/sample_signature.txt", write replace
file write F "`sig'" _n
file close F
* Original L40_R1_TOTAL estimator: TOTAL, notyet, long2, unweighted grid-year.
csdid `outcome', ivar(grid_id) time(sale_year) gvar(g_first) method(reg) cluster(state_county_num) notyet long2
estimates store MAIN
estimates save "`out'/group_time.ster", replace
local N=e(N)
preserve
 gen byte used=e(sample)
 quietly _datasignature grid_id sale_year g_first n_sales state_county_num used
 file open F using "`out'/estimation_signature.txt", write replace
 file write F "`r(datasignature)'" _n
 file close F
 gen long rows=1
 gen byte after_later_target=later_`spec'<=sale_year & !missing(later_`spec')
 collapse (sum) rows used n_sales after_later_target, by(g_first sale_year state_county_num)
 export delimited using "`out'/estimation_support.csv", replace
restore
preserve
 gen byte used=e(sample)
 gen long rows=1
 collapse (sum) rows used, by(grid_id g_first state_county_num)
 export delimited using "`out'/estimation_grid_support.csv", replace
restore
tempname H
tempfile hs
postfile `H' str30 statistic double b se p lb ub N byte estimable using `hs', replace
foreach horizon in short13 short long {
 estimates restore MAIN
 local lo=cond("`horizon'"=="long",6,1)
 local hi=cond("`horizon'"=="short13",3,cond("`horizon'"=="short",5,10))
 local allowed=("`horizon'"!="long" | (`long_cells'>=10 & `long_cohorts'>=3))
 local ok=0
 if `allowed' {
  capture noisily estat cevent, window(`lo' `hi')
  if !_rc {
   matrix T=r(table)
   local ok=!missing(T[1,1],T[2,1],T[4,1]) & T[2,1]>0
  }
 }
 if `ok' post `H' ("`horizon'") (T[1,1]) (T[2,1]) (T[4,1]) (T[5,1]) (T[6,1]) (`N') (1)
 else post `H' ("`horizon'") (.) (.) (.) (.) (.) (`N') (0)
}
estimates restore MAIN
capture noisily estat pretrend, window(-5 -2)
local pre_p=.
if !_rc local pre_p=r(pchi2)
post `H' ("pre_group_time_original") (.) (.) (`pre_p') (.) (.) (`N') (!missing(`pre_p'))
postclose `H'
preserve
 use `hs', clear
 format N %18.0f
 export delimited using "`out'/horizons.csv", replace
restore
* Export the exact full pre block for independent numerical and multiplicity review.
estimates restore MAIN
matrix B=e(b_attgt)
matrix V=e(V_attgt)
mata:
b=st_matrix("B");v=st_matrix("V")
g=strtoreal(tokens(st_global("e(glev)")));t=strtoreal(tokens(st_global("e(tlev)")))
idx=J(1,0,.);gg=J(0,1,.);tt=J(0,1,.);k=0
for(i=1;i<=cols(g);i++) {
 for(j=1;j<=cols(t);j++) {
  k++
  if(g[i]>t[j] & b[k]!=0) {
   idx=idx,k
   gg=gg\g[i]
   tt=tt\t[j]
  }
 }
}
st_numscalar("pre_block_n",cols(idx))
end
if scalar(pre_block_n)>0 {
mata: st_matrix("PV",v[idx,idx]);st_matrix("PB",b[idx]');st_matrix("PG",gg);st_matrix("PT",tt)
preserve
 clear
 svmat double PV
 svmat double PB
 svmat double PG
 svmat double PT
 format _all %24.17g
 export delimited using "`out'/pre_block.csv", replace
restore
}
else {
 file open Z using "`out'/pre_block.csv", write replace
 file write Z "PG1,PT1,PB1" _n
 file close Z
}
estimates restore MAIN
estat event, window(-5 10) estore(EVENT)
matrix EB=r(b)
matrix EV=r(V)
estimates restore EVENT
estimates save "`out'/event.ster", replace

local preterms ""
local eventnames : colnames EB
foreach name of local eventnames {
 if regexm("`name'","^Tm([0-9]+)$") {
  local k=real(regexs(1))
  if inrange(`k',2,5) local preterms "`preterms' `name'"
 }
}
local pre_n : word count `preterms'
local pre_p=.
local pre_df=.
if `pre_n'>0 {
 capture test `preterms'
 if !_rc {
  local pre_p=r(p)
  local pre_df=r(df)
 }
}
preserve
 clear
 set obs 1
 gen double event_pre_joint_p=`pre_p'
 gen double restrictions_requested=`pre_n'
 gen double restrictions_tested=`pre_df'
 export delimited using "`out'/event_pre_test.csv", replace
restore

local names : colnames EB
tempname E
tempfile ev
postfile `E' str30 term double event_time b se p lb ub using `ev', replace
local j=0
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
export delimited using "`out'/events.csv", replace
clear
svmat double EV, names(v)
gen str30 term=""
local j=0
foreach name of local names {
 local ++j
 replace term="`name'" in `j'
}
ds, has(type numeric)
format `r(varlist)' %24.17g
export delimited using "`out'/event_covariance.csv", replace
file open F using "`out'/task.complete", write replace
file write F "complete" _n
file close F
