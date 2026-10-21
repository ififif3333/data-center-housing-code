* Every ZIP-year IV combination: treatment x instrument x fixed effects x outcome x time shifter.
* Runs locally on the Table 3 panel (inputs/panel.dta of the leave-one-state-out bundle) merged with the
* downloaded ZIP-year large-site exposure. Writes all_attempts.csv next to this file.
clear all
set more off
local here "/Users/irenefeng/Downloads/corelogic_data/pipeline_10states_v3_zip_large_20261004/local"
adopath ++ "/Users/irenefeng/Downloads/corelogic_data/pipeline_10states_v3_iv_loso_20260929/ado"
* Without the server output (STAGE=panel_only) the treatments are limited to those already in the panel.
local stage : environment STAGE
local run ""
local res ""
capture local res : dir "/Users/irenefeng/Downloads/corelogic_data/results_10state_v3_zip_large_20261004" dirs "run_*"
foreach r of local res {
    capture confirm file "/Users/irenefeng/Downloads/corelogic_data/results_10state_v3_zip_large_20261004/`r'/prep/zl_prep.complete"
    if !_rc local run "`r'"
}
use "/Users/irenefeng/Downloads/corelogic_data/pipeline_10states_v3_iv_loso_20260929/inputs/panel.dta", clear
local treatments "n5km n1km"
if "`stage'" != "panel_only" {
    assert "`run'" != ""
    preserve
        import delimited using "/Users/irenefeng/Downloads/corelogic_data/results_10state_v3_zip_large_20261004/`run'/prep/zip_large_exposure.csv", clear varnames(1) case(preserve) stringcols(2)
        replace zip5 = substr("00000" + strtrim(zip5), -5, 5)
        isid zip5 sale_year
        tempfile zl
        save `zl'
    restore
    merge 1:1 zip5 sale_year using `zl', keep(master match) gen(zm)
    quietly count if zm == 1
    di "panel rows without large-site exposure: " r(N) " of " _N
    assert r(N) < 0.005 * _N
    gen double __d = abs(n_sales - n_sales_check) if zm == 3
    quietly count if __d > 0 & !missing(__d)
    di "ZIP-years whose sales count differs from the panel's: " r(N) " of " _N
    assert r(N) < 0.01 * _N
    drop __d zm
    local treatments "n5km n1km nL5km nL1km shareL5km shareL1km postL5 postL1"
}
local outfile = cond("`stage'" == "panel_only", "all_attempts_panel_only", "all_attempts")
capture drop county_id
capture drop cy
capture drop zip_id
capture drop sy
egen long county_id = group(state_county_num)
egen long cy = group(state_county_num sale_year)
egen long zip_id = group(zip5)
egen long sy = group(state sale_year)
* linear indices without the substation count, from make_indices.do
merge m:1 zip5 using "`here'/zip_indices.dta", keep(master match) assert(match) nogen
foreach v in z_score z_ln_hv z_nsub z_water z_wsa idx_full idx_nonsub idx_refit_nonsub idx_phys {
    gen double b_`v' = `v' * boom
    gen double t_`v' = `v' * trend
}
tempname R
postfile `R' str12 treat str24 instrument str4 shock str16 outcome str4 fe str20 statistic double b se p F N clusters using "`here'/`outfile'.dta", replace
local sets `" "score|z_score|" "water|z_water|" "hv|z_ln_hv|" "water+hv|z_water z_ln_hv|" "score less nsub|z_score|z_nsub" "index full|idx_full|" "index no nsub|idx_nonsub|" "refit no nsub|idx_refit_nonsub|" "physical only|idx_phys|" "'
foreach x of local treatments {
    local placebo = cond(inlist("`x'", "n1km", "nL1km", "shareL1km", "postL1"), "everL1km == 0", "ever5km == 0")
    foreach shock in b t {
        foreach s of local sets {
            tokenize "`s'", parse("|")
            local name "`1'"
            local inst ""
            foreach v in `3' {
                local inst "`inst' `shock'_`v'"
            }
            local ctrl ""
            foreach v in `5' {
                local ctrl "`ctrl' `shock'_`v'"
            }
            local inst1 : word 1 of `inst'
            foreach y in ln_price_mean qadj_mean {
                foreach fe in C_Y CY Z_Y ZSY ZCY {
                    if "`fe'" == "C_Y" local absorb "county_id sale_year"
                    if "`fe'" == "CY" local absorb "cy"
                    if "`fe'" == "Z_Y" local absorb "zip_id sale_year"
                    if "`fe'" == "ZSY" local absorb "zip_id sy"
                    if "`fe'" == "ZCY" local absorb "zip_id cy"
                    local extra = cond(inlist("`fe'", "C_Y", "Z_Y"), "boom", "")
                    capture noisily reghdfe `x' `inst' `ctrl' `extra' [aw=n_sales] if !missing(`y'), absorb(`absorb') vce(cluster state_county_num)
                    if _rc continue
                    quietly test `inst'
                    post `R' ("`x'") ("`name'") ("`shock'") ("`y'") ("`fe'") ("first_stage_F") (.) (.) (r(p)) (r(F)) (e(N)) (e(N_clust))
                    capture noisily reghdfe `y' `inst' `ctrl' `extra' [aw=n_sales] if `placebo', absorb(`absorb') vce(cluster state_county_num)
                    if !_rc {
                        quietly test `inst'
                        post `R' ("`x'") ("`name'") ("`shock'") ("`y'") ("`fe'") ("placebo") (_b[`inst1']) (_se[`inst1']) (r(p)) (r(F)) (e(N)) (e(N_clust))
                    }
                    capture noisily ivreghdfe `y' `ctrl' `extra' (`x' = `inst') [aw=n_sales], absorb(`absorb') cluster(state_county_num)
                    if !_rc post `R' ("`x'") ("`name'") ("`shock'") ("`y'") ("`fe'") ("iv") (_b[`x']) (_se[`x']) (2*normal(-abs(_b[`x']/_se[`x']))) (e(rkf)) (e(N)) (e(N_clust))
                }
            }
        }
    }
}
postclose `R'
use "`here'/`outfile'.dta", clear
export delimited using "`here'/`outfile'.csv", replace
