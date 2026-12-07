/*==============================================================================
  build_pool.do  (20 states)

  Pools the per-state exposure files of the 3 September 2026 release (v3) for the
  states in STATES: 2005-2025, transactions within 30 km of a dated site
  (in_sample_30km == 1). The rules are those of the ten-state build_pool.do
  (pipeline_10states_v3_20260909): ln_price from the CPI-deflated hp, ZIP as a
  5-character string (leading zeros of NJ, NY etc. kept), county_fips_num from
  FIPSCODE when absent, building_age from YEARBUILT when absent, and
  in_main_sample_50 = 30 km & IS_CLEAN_SAMPLE & valid coordinates & price.
  Only the variables that grid_build.do and txn_prep.do use are read (the
  ten-state pool carried all 251 columns), so the pool stays small.

  Environment: SOURCE_DATA_DIR (release folder with {ST}_house_dc_exposure.dta),
               STATES (space-separated), DATA_DIR (pool written here), OUTDIR (csv, marker).
  Writes: DATA_DIR/pool_20state_house_dc_exposure_ready.dta
          OUTDIR/01_prepare_state_rows.csv, OUTDIR/pool_by_state.csv, OUTDIR/pool.complete
==============================================================================*/
clear all
set more off
set maxvar 32767
set linesize 200
do 00_project_paths.do

local source_data : environment SOURCE_DATA_DIR
local states : environment STATES
local datadir : environment DATA_DIR
local outdir : environment OUTDIR
if "`source_data'" == "" | "`states'" == "" | "`datadir'" == "" | "`outdir'" == "" {
    di as error "SOURCE_DATA_DIR, STATES, DATA_DIR and OUTDIR must be set"
    exit 198
}
capture mkdir "`datadir'"
capture mkdir "`outdir'"
capture erase "`outdir'/pool.complete"
local yrmin 2005
local n_wanted : word count `states'

* Variables read from each state file: those used downstream plus the inputs of the derived ones.
local want "property_id hp sale_amount ln_price IS_CLEAN_SAMPLE in_sample_30km exposure_coord_valid SITUSZIPCODE FIPSCODE county_fips_num state state_num sale_year sale_month source lat lon building_age YEARBUILT BUILDINGAREASQUAREFEET TOTALLANDSQUAREFOOTAGE TOTALNUMBEROFBEDROOMSALLBUILDIN TOTALNUMBEROFBATHROOMS TOTALNUMBEROFROOMSALLBUILDINGS TOTALNUMBEROFSTORIES TOTALNUMBEROFUNITSALLBUILDINGS dist_to_nearest_dc_km ever_within_1km"
local core "property_id state state_num sale_year IS_CLEAN_SAMPLE in_sample_30km exposure_coord_valid lat lon source BUILDINGAREASQUAREFEET TOTALLANDSQUAREFOOTAGE TOTALNUMBEROFBEDROOMSALLBUILDIN TOTALNUMBEROFBATHROOMS TOTALNUMBEROFROOMSALLBUILDINGS TOTALNUMBEROFSTORIES TOTALNUMBEROFUNITSALLBUILDINGS"

di _n "{hline 78}"
di "build_pool.do (20 states)"
di "  source : `source_data'"
di "  states : `states'"
di "  rule   : in_sample_30km == 1 & inrange(sale_year, `yrmin', 2025)"
di "{hline 78}"

tempfile pooled
local first 1
local n_states 0
local readlist_ref ""
tempname rowlog
file open `rowlog' using "`outdir'/01_prepare_state_rows.csv", write replace
file write `rowlog' "state,rows_raw,rows_kept" _n
foreach st of local states {
    local f "`source_data'/`st'_house_dc_exposure.dta"
    capture confirm file "`f'"
    if _rc {
        di as error "missing: `f'"
        file close `rowlog'
        exit 601
    }
    quietly describe using "`f'", varlist
    local have `r(varlist)'
    local read : list want & have
    local miss : list core - have
    if "`miss'" != "" {
        di as error "`st': required variables missing: `miss'"
        file close `rowlog'
        exit 459
    }
    if "`readlist_ref'" == "" local readlist_ref "`read'"
    else {
        local same : list read === readlist_ref
        if !`same' {
            di as error "`st': variable list differs from the first state (`readlist_ref' vs `read')"
            file close `rowlog'
            exit 459
        }
    }
    quietly use `read' using "`f'", clear
    local raw = _N
    quietly keep if in_sample_30km == 1 & inrange(sale_year, `yrmin', 2025)
    local kept = _N
    di as text "  `st': " as result %12.0fc `raw' as text " -> " as result %12.0fc `kept'
    file write `rowlog' "`st',`raw',`kept'" _n
    if `kept' > 0 {
        if `first' {
            quietly save "`pooled'", replace
            local first 0
        }
        else {
            quietly append using "`pooled'"
            quietly save "`pooled'", replace
        }
        local ++n_states
    }
}
file close `rowlog'

quietly use "`pooled'", clear
if `n_states' != `n_wanted' {
    di as error "`n_states' states had rows, `n_wanted' were requested"
    exit 459
}
assert inrange(sale_year, 2005, 2025)
assert !missing(property_id)
quietly count if in_sample_30km != 1
assert r(N) == 0
quietly levelsof state, local(statelist) clean
foreach st of local states {
    if `: list posof "`st'" in statelist' == 0 {
        di as error "state `st' is not in the pooled data"
        exit 459
    }
}
local nst : word count `statelist'
assert `nst' == `n_states'
di _n "pooled: " %14.0fc _N " rows from `n_states' states"

* ---- outcome: ln_price from the CPI-deflated hp (as the ten-state pool) ----
capture confirm variable hp
if _rc == 0 {
    assert !missing(hp) & hp > 0 if IS_CLEAN_SAMPLE == 1
    capture confirm variable ln_price
    if _rc == 0 replace ln_price = ln(hp) if hp < . & hp > 0
    else gen double ln_price = ln(hp) if hp < . & hp > 0
    di "  ln_price = ln(hp), CPI-deflated"
}
else {
    capture confirm variable ln_price
    if _rc == 0 replace ln_price = ln(sale_amount) if sale_amount < . & sale_amount > 0
    else gen double ln_price = ln(sale_amount) if sale_amount < . & sale_amount > 0
    di as error "  warning: no hp in the files; ln_price from the nominal sale_amount"
}

* ---- ids ----
capture confirm numeric variable property_id
if _rc {
    egen long property_id_num = group(property_id)
    drop property_id
    rename property_id_num property_id
}
capture confirm variable county_fips_num
if _rc destring FIPSCODE, generate(county_fips_num) force
assert !missing(county_fips_num)
egen long state_county_num = group(state_num county_fips_num)

* ---- ZIP: 5-character string; leading zeros (NJ, NY, MA, ...) are kept ----
capture drop zip5
capture confirm variable SITUSZIPCODE
if _rc == 0 {
    capture confirm string variable SITUSZIPCODE
    if _rc gen str12 __zipstr = string(SITUSZIPCODE, "%12.0f")
    else gen str12 __zipstr = SITUSZIPCODE
    gen str5 zip5 = substr(__zipstr, 1, 5)
    replace zip5 = "" if !regexm(zip5, "^[0-9][0-9][0-9][0-9][0-9]$")
    drop __zipstr
    quietly count if zip5 == ""
    local nzipbad = r(N)
    di "  rows without a parsable ZIP: " %12.0fc `nzipbad' "  (" %5.2f 100*`nzipbad'/_N "%)"
    if `nzipbad'/_N > 0.02 {
        di as error "  more than 2% of the rows have no parsable ZIP; check SITUSZIPCODE before going on"
        exit 459
    }
}
else {
    gen str5 zip5 = ""
    di as error "  warning: no SITUSZIPCODE in the files; the ZIP-based variants will have no ZIP"
}

capture confirm variable sale_month
if _rc gen byte sale_month = 6
capture confirm variable building_age
if _rc {
    gen building_age = sale_year - YEARBUILT if YEARBUILT > 1800 & YEARBUILT < 2030
    replace building_age = . if building_age < 0 | building_age > 200
}

* ---- main-sample flag (as the ten-state pool) ----
capture drop in_main_sample_50
gen byte in_main_sample_50 = (in_sample_30km == 1) & (IS_CLEAN_SAMPLE == 1) & (exposure_coord_valid == 1) & !missing(ln_price)
label variable in_main_sample_50 "main analysis sample: 30 km, clean, valid coordinates, price"

char _dta[analysis_release] "20260903_v3"
char _dta[selected_states] "`states'"
char _dta[pool_note] "20-state pool, 2005-2025, in_sample_30km; variables limited to those used by grid_build.do and txn_prep.do"
compress
save "`datadir'/pool_20state_house_dc_exposure_ready.dta", replace
di _n "saved: `datadir'/pool_20state_house_dc_exposure_ready.dta"

* ---- diagnostics (after the save) ----
quietly count
local n_all = r(N)
quietly count if in_main_sample_50 == 1
local n_main = r(N)
di "  rows                " %14.0fc `n_all'
di "  in_main_sample_50   " %14.0fc `n_main'
capture confirm variable ever_within_1km
if _rc == 0 {
    quietly count if in_main_sample_50 == 1 & ever_within_1km == 1
    di "    of which ever within 1 km of a site " %14.0fc r(N)
}
preserve
    gen long rows = 1
    gen long main_rows = in_main_sample_50
    collapse (sum) rows main_rows, by(state)
    export delimited using "`outdir'/pool_by_state.csv", replace
restore
clear
set obs 2
gen str24 stage = cond(_n == 1, "pool", "in_main_sample_50")
gen double rows = cond(_n == 1, `n_all', `n_main')
format rows %14.0f
export delimited using "`outdir'/sample_flow_pool.csv", replace

file open DONE using "`outdir'/pool.complete", write replace
file write DONE "complete; 20260903_v3; `n_states' states; 2005-2025; rows=`n_all'; main=`n_main'" _n
file close DONE
di _n "build_pool.do done"
