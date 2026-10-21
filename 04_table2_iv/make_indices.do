* ZIP-level linear suitability indices that leave out the substation count (and, in two variants, more).
* The original index is the ZIP mean over homes of normal(x'b) from the cell-level probit (REP fit of the
* 29 September leave-one-state-out run). Because x'b is linear, the ZIP mean of x'b is x_bar'b, which the
* panel's component means give exactly; the indices here are therefore linear indices, not probabilities.
*   idx_full         all terms, original coefficients (check: should track z_score closely)
*   idx_nonsub       original coefficients with the n_sub_5km term dropped
*   idx_refit_nonsub cell probit refitted on the local cell file without n_sub_5km (no climate terms:
*                    the local cell file carries no climate); terms ln_hv, ln_sub_dist, water, in_wsa, state
*   idx_phys         refitted with ln_hv, ln_sub_dist, water, state only (no substation count, no service area)
* Writes zip_indices.dta (one row per ZIP) and refit_coefs.csv next to this file. Nothing existing is modified.
clear all
set more off
local here "/Users/irenefeng/Downloads/corelogic_data/pipeline_10states_v3_zip_large_20261004/local"
local fits "/Users/irenefeng/Downloads/corelogic_data/results_10state_v3_iv_loso_20260929/run_20260929_221955_g84NLw/prep/probit_fits.csv"
local cells "/Users/irenefeng/Downloads/corelogic_data/pipeline_10states_v3_zip_large_20261004/inputs/cell_suitability.csv"
local panel "/Users/irenefeng/Downloads/corelogic_data/pipeline_10states_v3_iv_loso_20260929/inputs/panel.dta"

* ---- 1. original coefficients (REP fit) --------------------------------------------------
import delimited using "`fits'", clear varnames(1) case(preserve) stringcols(2)
keep if fit == "REP"
* state_cell codes are the pool's state_num: alphabetical over the 50 states and DC
gen str2 st = ""
foreach pair in 3:AZ 5:CA 11:GA 34:NC 36:OH 38:OR 43:TN 44:TX 47:VA 48:WA {
    gettoken code ab : pair, parse(":")
    local ab = subinstr("`ab'", ":", "", .)
    replace st = "`ab'" if term == "`code'.state_cell" | term == "`code'b.state_cell"
}
foreach v in ln_hv_km_2km ln_sub_dist n_sub_5km water_supply_ln in_wsa heat_magnitude_2000_f wassi_2015 drought_rating climate_miss _cons {
    quietly levelsof coef if term == "`v'", local(c)
    assert `: word count `c'' == 1
    local b_`v' `c'
}
foreach ab in AZ CA GA NC OH OR TN TX VA WA {
    quietly levelsof coef if st == "`ab'", local(c)
    assert `: word count `c'' == 1
    local s_`ab' `c'
}

* ---- 2. refits on the local cell file -----------------------------------------------------
import delimited using "`cells'", clear varnames(1) case(preserve)
assert !missing(ln_hv_km_2km, ln_sub_dist, water_supply_ln, in_wsa, site_within_1km_by_2025)
encode state, gen(st)
levelsof st, local(codes)
foreach c of local codes {
    local lab : label (st) `c'
    local rcode_`lab' `c'
}
tempname R
postfile `R' str16 fit double cells pseudo_r2 str40 term double coef using "`here'/refit_coefs.dta", replace
probit site_within_1km_by_2025 ln_hv_km_2km ln_sub_dist water_supply_ln in_wsa i.st, iterate(200)
assert e(converged) == 1
matrix PB = e(b)
foreach nm in `: colnames PB' {
    post `R' ("REFIT_NONSUB") (e(N)) (e(r2_p)) ("`nm'") (PB[1, colnumb("PB", "`nm'")])
}
foreach v in ln_hv_km_2km ln_sub_dist water_supply_ln in_wsa _cons {
    local r_`v' = _b[`v']
}
foreach c of local codes {
    local r_st_`c' = _b[`c'.st]
}
probit site_within_1km_by_2025 ln_hv_km_2km ln_sub_dist water_supply_ln i.st, iterate(200)
assert e(converged) == 1
matrix PB = e(b)
foreach nm in `: colnames PB' {
    post `R' ("PHYS") (e(N)) (e(r2_p)) ("`nm'") (PB[1, colnumb("PB", "`nm'")])
}
foreach v in ln_hv_km_2km ln_sub_dist water_supply_ln _cons {
    local q_`v' = _b[`v']
}
foreach c of local codes {
    local q_st_`c' = _b[`c'.st]
}
postclose `R'

* ---- 3. ZIP-level indices from the panel's component means --------------------------------
use zip5 state z_score z_ln_hv z_ln_sub z_nsub z_water z_wsa z_heat z_wassi z_drought z_climmiss using "`panel'", clear
duplicates drop
bysort zip5: gen long __k = _N
quietly count if __k > 1
di "ZIP codes appearing under more than one state in the panel: " r(N)
bysort zip5 (state): keep if _n == 1
drop __k
isid zip5
gen double idx_full = `b_ln_hv_km_2km'*z_ln_hv + `b_ln_sub_dist'*z_ln_sub + `b_n_sub_5km'*z_nsub + `b_water_supply_ln'*z_water ///
    + `b_in_wsa'*z_wsa + `b_heat_magnitude_2000_f'*z_heat + `b_wassi_2015'*z_wassi + `b_drought_rating'*z_drought ///
    + `b_climate_miss'*z_climmiss + `b__cons'
gen double idx_nonsub = idx_full - `b_n_sub_5km'*z_nsub
gen double idx_refit_nonsub = `r_ln_hv_km_2km'*z_ln_hv + `r_ln_sub_dist'*z_ln_sub + `r_water_supply_ln'*z_water + `r_in_wsa'*z_wsa + `r__cons'
gen double idx_phys = `q_ln_hv_km_2km'*z_ln_hv + `q_ln_sub_dist'*z_ln_sub + `q_water_supply_ln'*z_water + `q__cons'
foreach ab in AZ CA GA NC OH OR TN TX VA WA {
    replace idx_full = idx_full + `s_`ab'' if state == "`ab'"
    replace idx_nonsub = idx_nonsub + `s_`ab'' if state == "`ab'"
    local c `rcode_`ab''
    replace idx_refit_nonsub = idx_refit_nonsub + `r_st_`c'' if state == "`ab'"
    replace idx_phys = idx_phys + `q_st_`c'' if state == "`ab'"
}
assert !missing(idx_full, idx_nonsub, idx_refit_nonsub, idx_phys)
gen double phi_full = normal(idx_full)
di _n "Correlations with the original ZIP index (ZIP mean of the cell probabilities):"
correlate z_score phi_full idx_full idx_nonsub idx_refit_nonsub idx_phys
keep zip5 idx_full idx_nonsub idx_refit_nonsub idx_phys
save "`here'/zip_indices.dta", replace
use "`here'/refit_coefs.dta", clear
export delimited using "`here'/refit_coefs.csv", replace
