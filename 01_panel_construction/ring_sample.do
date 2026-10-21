* Called within preserve by prep.do; uses the SAME accepted pool, not old dates.
do ring_terms.do
local ringout : environment OUTDIR
tempfile flow
tempname F
postfile `F' str32 stage double rows using `flow', replace
gen long ring_row_id=_n
post `F' ("calendar_main_sample") (_N)
keep if ever_within_30km==1
post `F' ("R30") (_N)
drop if !missing(dist_to_nearest_undated_dc_km) & dist_to_nearest_undated_dc_km<=2
post `F' ("undated_2km_veto") (_N)
drop if missing(property_id,state,sale_year,ln_price,zip_year_num,state_county_num)
foreach v of global ALL_RINGS {
    drop if missing(`v')
    assert `v'>=0 & `v'==floor(`v')
}
post `F' ("all_25_counts_complete") (_N)
egen long county_year_num=group(state_county_num sale_year)
* Common support for all FOUR models; iterate all three FE dimensions.
* County-year can cross ZIP boundaries, so do not assume it is nested.
local previous=-1
while `previous'!=_N {
    local previous=_N
    bysort property_id: gen long __n=_N
    drop if __n==1
    drop __n
    bysort zip_year_num: gen long __n=_N
    drop if __n==1
    drop __n
    bysort county_year_num: gen long __n=_N
    drop if __n==1
    drop __n
}
assert _N>0
post `F' ("common_FE_sample") (_N)
postclose `F'
keep ring_row_id county_year_num property_id state sale_year ln_price zip_year_num state_county_num $ALL_RINGS
sort ring_row_id
compress
save "`ringout'/ring_common.dta", replace
preserve
    gen long transactions=1
    egen byte property_tag=tag(property_id state)
    egen byte county_tag=tag(state_county_num state)
    collapse (sum) transactions properties=property_tag counties=county_tag, by(state)
    export delimited using "`ringout'/ring_sample_by_state.csv", replace
restore
use `flow', clear
export delimited using "`ringout'/ring_sample_flow.csv", replace
