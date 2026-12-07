* Twenty-state distance-band model (added 23 November 2026). The model of the ten-state ring_model.do (FULL25):
*     ln_price = sum_k beta_k x (number of operating sites in distance band k) + property FE + time FE,
* county clusters, on the common sample of ring20_common.do, with the sites counted on the corrected inventory.
* RING_SPEC chooses whose sites are counted:
*   ALL    all dated sites in 25 bands (the specification of the ten-state Fig. 3)
*   L40SQ  large sites (at least 40 MW and 100,000 sq ft) in 25 bands, and all other sites in the same 25 bands
*   HYP    large sites of category HYPERSCALE in 25 bands, and all other sites in the same 25 bands (the headline treatment)
*   HSO    large hyperscaler-owned sites in 25 bands, and all other sites in the same 25 bands
*   COLO   (added 30 November 2026) large sites of category COLOCATION in 25 bands, and all other sites in the same 25 bands. Their
*          counts are not in ring20_common.dta: ring_counts_colo.py wrote them (ring20_counts_colo.dta) for the rows of
*          ring20_counts.dta, of which the common sample is a part, and they are merged onto the common sample here.
* In the split specifications the two sets of counts add up to the ALL counts, so the 'target' coefficients are the price
* change per additional site of that type holding the number of other sites in every band fixed.
* RING_FE = zip (ZIP-by-year, default) | county (county-by-year), the two versions of Fig. 3.
* Outputs: coefficients.csv (group target / other), joint_tests.csv (bands 1-10 'close', 11-25 'outer', all 25, per
* group), support.csv, status.csv, model.ster.
* RING_WIDE = 1 (added 30 November 2026): the same model with three wide bands in place of the 25. The file,
* the rows and the counts are those of the 25-band model of the RING_SPEC. Just before the model is estimated the 25 counts of
* each group are added up:
*     band 1   0-1 km   = bands 1-2      (terms <g>w_1 and ow_1)
*     band 2   1-5 km   = bands 3-10     (<g>w_2, ow_2)
*     band 3   5-20 km  = bands 11-25    (<g>w_3, ow_3)
* The 5-20 km band stays in the model, so the sales that the coefficients are measured against are those of the 25-band
* model: sales with no site of the group within 20 km. sample_signature in status.csv is taken before the counts are added
* up, on the data of the 25-band model; it therefore equals the signature of the 25-band task of the same RING_SPEC exactly
* when the rows, the prices, the fixed-effect groups and the 25 counts are the same. Outputs as above with three rows per
* group in coefficients.csv and support.csv; joint_tests.csv holds within_5km (bands 1 and 2), all_three, and
* band1_eq_band2 (0-1 km against 1-5 km). Two more files: wide_bands.csv (which bands were added up, the totals of the summed
* counts against the totals of the 25) and coef_covariance.csv (the covariance matrix of the coefficients, which the 25-band
* tasks did not write). The numbers of these tasks are written as doubles. RING_WIDE_DUMP=1 (tests only)
* also saves the summed counts of every row (wide_counts.dta).
* Without RING_WIDE, or with RING_WIDE=0, the data, the regression and every result file are those of the program as it was
* before this switch: the added lines that run then only set macros (the full local test compares the files byte for byte).
clear all
set more off
set maxvar 32767
do 00_project_paths.do
local ring : environment RING_DIR
local out : environment OUTDIR
local spec : environment RING_SPEC
local fe : environment RING_FE
if "`fe'" == "" local fe zip
assert inlist("`spec'", "ALL", "L40SQ", "HYP", "HSO", "COLO")
assert inlist("`fe'", "zip", "county")
local wide : environment RING_WIDE
if "`wide'" == "" local wide 0
assert inlist("`wide'", "0", "1")
capture erase "`out'/task.complete"
local g = cond("`spec'" == "ALL", "a", cond("`spec'" == "L40SQ", "l", cond("`spec'" == "HYP", "h", cond("`spec'" == "COLO", "c", "s"))))
local alist ""
local glist ""
forvalues k = 1/25 {
    local alist "`alist' a_`k'"
    local glist "`glist' `g'_`k'"
}
local target ""
local other ""
if "`spec'" == "ALL" {
    use ring_row property_id state sale_year ln_price zip_year_num county_year_num state_county_num `alist' using "`ring'/ring20_common.dta", clear
    local target "`alist'"
}
else {
    if "`spec'" == "COLO" {
        use ring_row property_id state sale_year ln_price zip_year_num county_year_num state_county_num `alist' using "`ring'/ring20_common.dta", clear
        local common_rows = _N
        merge 1:1 ring_row using "`ring'/ring20_counts_colo.dta", keepusing(`glist') keep(master match)
        * every row of the common sample must find its counts, and no row may be added or lost
        assert _merge == 3
        assert _N == `common_rows'
        drop _merge
        foreach v of local glist {
            assert !missing(`v') & `v' >= 0 & `v' == floor(`v')
        }
    }
    else {
        use ring_row property_id state sale_year ln_price zip_year_num county_year_num state_county_num `alist' `glist' using "`ring'/ring20_common.dta", clear
    }
    forvalues k = 1/25 {
        gen int o_`k' = a_`k' - `g'_`k'
        assert o_`k' >= 0
        local other "`other' o_`k'"
    }
    drop `alist'
    local target "`glist'"
}
local time_fe = cond("`fe'" == "zip", "zip_year_num", "county_year_num")
local fe_label = cond("`fe'" == "zip", "zip_year", "county_year")
local candidate_N = _N
sort ring_row
quietly _datasignature
local before "`r(datasignature)'"
* the signature that the estimation must leave unchanged: the data in memory (the 25-band data unless RING_WIDE=1)
local before_est "`before'"
if `wide' {
    * ---- RING_WIDE=1: the 25 counts of each group are added up into three wide bands. Until here the data were read and
    * prepared by the commands of the 25-band model, so the rows, the counts and `before' are those of the 25-band task of
    * this RING_SPEC. ----
    unab vars25 : *
    local w_first "1 3 11"
    local w_last "2 10 25"
    local w_lower "0 1 5"
    local w_upper "1 5 20"
    tempfile widebands
    tempname W
    postfile `W' str8 spec str8 time_fe str8 group str12 term int band double(lower_km upper_km) int(first_fine_band last_fine_band) str12(first_fine_term last_fine_term) double(rows sum_wide sum_of_fine_bands rows_where_they_differ largest_count) using `widebands', replace
    local dropped ""
    foreach grp in target other {
        if "``grp''" == "" continue
        local fine "``grp''"
        local stub = cond("`grp'" == "target", "`g'", "o")
        local nfine : word count `fine'
        assert `nfine' == 25
        local new ""
        forvalues j = 1/3 {
            local k0 : word `j' of `w_first'
            local k1 : word `j' of `w_last'
            local lower : word `j' of `w_lower'
            local upper : word `j' of `w_upper'
            local w "`stub'w_`j'"
            gen long `w' = 0
            scalar sum_fine = 0
            local members ""
            forvalues k = `k0'/`k1' {
                local v : word `k' of `fine'
                assert "`v'" == "`stub'_`k'"
                quietly replace `w' = `w' + `v'
                quietly summarize `v', meanonly
                scalar sum_fine = scalar(sum_fine) + r(sum)
                local members "`members' `v'"
            }
            * the same sum made a second way and compared in every row
            egen long __check = rowtotal(`members')
            quietly count if __check != `w'
            local differ = r(N)
            drop __check
            quietly summarize `w', meanonly
            scalar sum_wide = r(sum)
            scalar max_wide = r(max)
            scalar min_wide = r(min)
            scalar n_wide = r(N)
            assert `differ' == 0 & scalar(sum_wide) == scalar(sum_fine) & scalar(min_wide) >= 0 & scalar(n_wide) == _N
            post `W' ("`spec'") ("`fe'") ("`grp'") ("`w'") (`j') (`lower') (`upper') (`k0') (`k1') ("`stub'_`k0'") ("`stub'_`k1'") (_N) (scalar(sum_wide)) (scalar(sum_fine)) (`differ') (scalar(max_wide))
            local new "`new' `w'"
        }
        * each of the 25 bands is in exactly one wide band: the three add up to the 25 in every row
        egen long __all = rowtotal(`fine')
        assert `stub'w_1 + `stub'w_2 + `stub'w_3 == __all
        drop __all
        local dropped "`dropped' `fine'"
        local `grp' "`new'"
    }
    postclose `W'
    * the data of the 25-band model were not changed by the additions
    sort ring_row
    quietly _datasignature `vars25'
    assert "`r(datasignature)'" == "`before'"
    drop `dropped'
    local dump : environment RING_WIDE_DUMP
    if "`dump'" == "1" {
        * local test only: the summed counts of every row, for a comparison with sums made outside this program
        preserve
        keep ring_row `target' `other'
        save "`out'/wide_counts.dta", replace
        restore
    }
    sort ring_row
    quietly _datasignature
    local before_est "`r(datasignature)'"
}

* ---- the model: only the counted sites and the time effect differ across tasks ----
reghdfe ln_price `target' `other', absorb(property_id `time_fe') vce(cluster state_county_num)
assert e(converged) == 1
assert e(N) == `candidate_N'
local n = e(N)
local nc = e(N_clust)
assert `nc' >= 2 & e(df_r) > 0
sort ring_row
quietly _datasignature
assert "`r(datasignature)'" == "`before_est'"
estimates save "`out'/model.ster", replace
matrix B = e(b)
matrix V = e(V)
_ms_omit_info e(b)
matrix O = r(omit)
tempfile coefficients joints support
tempname C J S
if !`wide' postfile `C' str8 spec str8 time_fe str8 group str12 term int band double lower_km upper_km b se p lb ub N clusters str32 status using `coefficients', replace
if !`wide' postfile `J' str8 spec str8 time_fe str8 group str8 hypothesis str32 status int requested estimable double F df df_r p using `joints', replace
if `wide' postfile `C' str8 spec str8 time_fe str8 group str12 term int band double(lower_km upper_km b se p lb ub N clusters) str32 status using `coefficients', replace
if `wide' postfile `J' str8 spec str8 time_fe str8 group str24 hypothesis str32 status int(requested estimable) double(F df df_r p) using `joints', replace
foreach grp in target other {
    if "`grp'" == "other" & "`other'" == "" continue
    local terms "``grp''"
    local idx 0
    foreach term of local terms {
        local ++idx
        local lower = cond(`idx' <= 10, (`idx' - 1)*.5, `idx' - 6)
        local upper = cond(`idx' <= 10, `idx'*.5, `idx' - 5)
        if `wide' {
            local lower : word `idx' of `w_lower'
            local upper : word `idx' of `w_upper'
        }
        local status "not_in_model"
        local pos = colnumb("B", "`term'")
        if missing(`pos') local pos = colnumb("B", "o.`term'")
        if !missing(`pos') {
            local status "omitted_or_collinear"
            if !O[1, `pos'] {
                local status "variance_not_estimable"
                if V[`pos', `pos'] > 0 & !missing(V[`pos', `pos']) local status "estimated"
            }
        }
        if "`status'" == "estimated" {
            lincom `term'
            post `C' ("`spec'") ("`fe'") ("`grp'") ("`term'") (`idx') (`lower') (`upper') (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (`n') (`nc') ("`status'")
        }
        else post `C' ("`spec'") ("`fe'") ("`grp'") ("`term'") (`idx') (`lower') (`upper') (.) (.) (.) (.) (.) (`n') (`nc') ("`status'")
    }
    local hyps "close outer all"
    if `wide' local hyps "within_5km all_three"
    foreach hyp of local hyps {
        local requested = cond("`hyp'" == "close", 10, cond("`hyp'" == "outer", 15, 25))
        if `wide' local requested = cond("`hyp'" == "within_5km", 2, 3)
        local test_terms ""
        local positions ""
        local q 0
        local idx 0
        foreach term of local terms {
            local ++idx
            local in_hyp = "`hyp'" == "all" | ("`hyp'" == "close" & `idx' <= 10) | ("`hyp'" == "outer" & `idx' > 10)
            if `wide' local in_hyp = "`hyp'" == "all_three" | `idx' <= 2
            if `in_hyp' {
                local pos = colnumb("B", "`term'")
                if !missing(`pos') {
                    if !O[1, `pos'] & V[`pos', `pos'] > 0 & !missing(V[`pos', `pos']) {
                        local ++q
                        local test_terms "`test_terms' `term'"
                        local positions "`positions' `pos'"
                    }
                }
            }
        }
        local status "no_estimable_terms"
        if `q' > 0 {
            local status "insufficient_covariance_rank"
            mata: st_numscalar("vrank", rank(st_matrix("V")[strtoreal(tokens(st_local("positions"))), strtoreal(tokens(st_local("positions")))]))
            if scalar(vrank) == `q' & `q' < `nc' {
                test `test_terms'
                local status = cond(`q' == `requested', "estimated", "estimable_subset_only")
                post `J' ("`spec'") ("`fe'") ("`grp'") ("`hyp'") ("`status'") (`requested') (`q') (r(F)) (r(df)) (r(df_r)) (r(p))
            }
        }
        if !inlist("`status'", "estimated", "estimable_subset_only") post `J' ("`spec'") ("`fe'") ("`grp'") ("`hyp'") ("`status'") (`requested') (`q') (.) (.) (.) (.)
    }
    if `wide' {
        * the first wide band against the second (0-1 km against 1-5 km): one restriction
        local t1 : word 1 of `terms'
        local t2 : word 2 of `terms'
        local p1 = colnumb("B", "`t1'")
        local p2 = colnumb("B", "`t2'")
        local status "a_band_is_not_estimated"
        if !missing(`p1') & !missing(`p2') {
            if !O[1, `p1'] & !O[1, `p2'] & V[`p1', `p1'] > 0 & V[`p2', `p2'] > 0 & !missing(V[`p1', `p1']) & !missing(V[`p2', `p2']) {
                local status "insufficient_covariance_rank"
                if V[`p1', `p1'] + V[`p2', `p2'] - 2*V[`p1', `p2'] > 0 & `nc' > 1 {
                    test `t1' = `t2'
                    local status "estimated"
                    post `J' ("`spec'") ("`fe'") ("`grp'") ("band1_eq_band2") ("`status'") (1) (1) (r(F)) (r(df)) (r(df_r)) (r(p))
                }
            }
        }
        if "`status'" != "estimated" post `J' ("`spec'") ("`fe'") ("`grp'") ("band1_eq_band2") ("`status'") (1) (0) (.) (.) (.) (.)
    }
}
postclose `C'
postclose `J'
* ---- support of the target counts: rows with a site in the band, properties and counties whose count changes over time ----
postfile `S' str12 term int band double positive_rows positive_properties changing_properties changing_counties using `support', replace
sort property_id
local idx 0
foreach term of local target {
    local ++idx
    quietly count if `term' > 0
    local rows = r(N)
    by property_id: egen int __lo = min(`term')
    by property_id: egen int __hi = max(`term')
    egen byte __p = tag(property_id) if __hi > 0
    quietly count if __p == 1
    local pp = r(N)
    drop __p
    egen byte __p = tag(property_id) if __lo < __hi
    egen byte __c = tag(state_county_num) if __lo < __hi
    quietly count if __p == 1
    local cp = r(N)
    quietly count if __c == 1
    post `S' ("`term'") (`idx') (`rows') (`pp') (`cp') (r(N))
    drop __p __c __lo __hi
    sort property_id
}
postclose `S'
use `coefficients', clear
export delimited using "`out'/coefficients.csv", replace
use `joints', clear
export delimited using "`out'/joint_tests.csv", replace
use `support', clear
format positive_rows positive_properties changing_properties changing_counties %14.0f
export delimited using "`out'/support.csv", replace
if `wide' {
    use `widebands', clear
    export delimited using "`out'/wide_bands.csv", replace
    * the covariance matrix of the coefficients in the order of coefficients.csv (the bands of the target group, then those of
    * the other sites), with 17 significant digits; the cells of a term that was not estimated are empty
    local allterms "`target' `other'"
    local nt : word count `allterms'
    matrix VW = J(`nt', `nt', .)
    local i 0
    foreach ti of local allterms {
        local ++i
        local ri = colnumb("B", "`ti'")
        local j 0
        foreach tj of local allterms {
            local ++j
            local rj = colnumb("B", "`tj'")
            if !missing(`ri') & !missing(`rj') {
                if !O[1, `ri'] & !O[1, `rj'] matrix VW[`i', `j'] = V[`ri', `rj']
            }
        }
    }
    matrix colnames VW = `allterms'
    clear
    set obs `nt'
    svmat double VW, names(col)
    gen str12 term = ""
    forvalues i = 1/`nt' {
        local ti : word `i' of `allterms'
        replace term = "`ti'" in `i'
    }
    order term
    format `allterms' %23.16e
    export delimited using "`out'/coef_covariance.csv", replace datafmt
}
clear
set obs 1
gen str8 spec = "`spec'"
gen str12 time_FE = "`fe_label'"
gen str100 sample_signature = "`before'"
gen double N = `n'
gen double clusters = `nc'
gen byte all_common_rows_used = 1
format N clusters %14.0f
export delimited using "`out'/status.csv", replace
file open M using "`out'/task.complete", write replace
file write M "complete" _n
file close M
