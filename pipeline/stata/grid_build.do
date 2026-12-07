/*==============================================================================
  grid_build.do (20-state run; unchanged from the ten-state 11a_build_grid_year_hedonic.do except the pool path)

  Build fixed geographic grid x year quality-adjusted price panels from every
  eligible transaction.  This is the first stage of the geographic CSDID
  validation.  Treatment is NOT assigned here and therefore cannot depend on
  which houses happened to transact in a given year.

  Main grid       : 0.01 degree latitude/longitude cells (about 1.1 km N-S)
  Fine robustness: 0.005 degree cells (about 0.55 km N-S)

  The hedonic first stage removes observed housing quality, month-of-year,
  source x calendar-year effects, and county x calendar-year market shocks.
  CSDID later differences the fixed grid units over time, so identification is
  from local grid deviations rather than comparisons of national price cycles.
==============================================================================*/

clear all
set more off
set maxvar 32767
set linesize 220

do 00_project_paths.do

local env_datadir : environment DATA_DIR
if "`env_datadir'" != "" global datadir "`env_datadir'"
else exit 198

local env_outdir : environment OUTDIR
if "`env_outdir'" != "" global outdir "`env_outdir'"
else exit 198
capture mkdir "$outdir"

local infile : environment POOL_DTA
if "`infile'" == "" local infile "$datadir/pool_20state_house_dc_exposure_ready.dta"
capture confirm file "`infile'"
if _rc exit 601
capture erase "$outdir/11a_build_grid_year_hedonic.complete"

use state state_num county_fips_num state_county_num sale_year sale_month ///
    ln_price source in_main_sample_50 exposure_coord_valid lat lon ///
    building_age BUILDINGAREASQUAREFEET TOTALLANDSQUAREFOOTAGE ///
    TOTALNUMBEROFBEDROOMSALLBUILDIN TOTALNUMBEROFBATHROOMS ///
    TOTALNUMBEROFROOMSALLBUILDINGS TOTALNUMBEROFSTORIES ///
    TOTALNUMBEROFUNITSALLBUILDINGS ///
    using "`infile'", clear

keep if in_main_sample_50 == 1
keep if inrange(sale_year, 2005, 2025)
keep if exposure_coord_valid == 1
drop if missing(ln_price, sale_year, lat, lon, state_county_num)
drop if !inrange(lat, -90, 90) | !inrange(lon, -180, 180)
local transaction_rows = _N
if `transaction_rows' < 1000 exit 459

*------------------------------------------------------------------ Hedonic controls; missing attributes never delete a sale
gen double h_age = building_age
replace h_age = . if !inrange(h_age, 0, 200)
gen byte hm_age = missing(h_age)
replace h_age = 0 if hm_age
gen double h_age2 = (h_age/10)^2

gen double h_lnbldg = ln(BUILDINGAREASQUAREFEET) if BUILDINGAREASQUAREFEET > 0
gen byte hm_bldg = missing(h_lnbldg)
replace h_lnbldg = 0 if hm_bldg
gen double h_lnland = ln(TOTALLANDSQUAREFOOTAGE) if TOTALLANDSQUAREFOOTAGE > 0
gen byte hm_land = missing(h_lnland)
replace h_lnland = 0 if hm_land

foreach spec in beds baths rooms stories units {
    local raw = cond("`spec'"=="beds", "TOTALNUMBEROFBEDROOMSALLBUILDIN", ///
        cond("`spec'"=="baths", "TOTALNUMBEROFBATHROOMS", ///
        cond("`spec'"=="rooms", "TOTALNUMBEROFROOMSALLBUILDINGS", ///
        cond("`spec'"=="stories", "TOTALNUMBEROFSTORIES", ///
        "TOTALNUMBEROFUNITSALLBUILDINGS"))))
    local hi = cond("`spec'"=="rooms", 50, cond("`spec'"=="units", 100, ///
        cond("`spec'"=="stories", 10, 20)))
    gen double h_`spec' = `raw'
    replace h_`spec' = . if h_`spec' < 0 | h_`spec' > `hi'
    gen byte hm_`spec' = missing(h_`spec')
    replace h_`spec' = 0 if hm_`spec'
}

local hedonic "h_age h_age2 h_lnbldg h_lnland h_beds h_baths h_rooms h_stories h_units"
local hedonic "`hedonic' hm_age hm_bldg hm_land hm_beds hm_baths hm_rooms hm_stories hm_units"

capture confirm string variable source
if !_rc {
    replace source = "UNKNOWN" if source == ""
    encode source, gen(source_num)
}
else {
    gen long source_num = source
    replace source_num = 0 if missing(source_num)
}
egen long source_year_fe = group(source_num sale_year)
egen long county_year_fe = group(state_county_num sale_year)
gen byte month_clean = sale_month
replace month_clean = 0 if missing(month_clean) | !inrange(month_clean, 1, 12)
egen long month_fe = group(month_clean)

di _n "Hedonic first stage on " %14.0fc _N " transactions"
reghdfe ln_price `hedonic', absorb(month_fe source_year_fe county_year_fe) ///
    vce(cluster state_county_num) residuals(qadj_ln_price)
estimates store HEDONIC_FIRST_STAGE
local first_stage_N = e(N)
quietly count if e(sample) & missing(qadj_ln_price)
if r(N) > 0 {
    di as error "Hedonic first stage left " r(N) " missing residuals inside e(sample)."
    exit 459
}

* reghdfe legitimately removes singleton fixed-effect cells.  Those rows were
* not used to estimate the quality adjustment and therefore cannot receive a
* residual.  Record and remove only those out-of-estimation rows; a missing
* residual inside e(sample) remains a hard failure above.
quietly count if !e(sample)
local rows_dropped_hedonic = r(N)
if `rows_dropped_hedonic' > 0 {
    di "Hedonic first stage excluded " %12.0fc `rows_dropped_hedonic' ///
        " singleton/out-of-estimation transaction(s)."
}
drop if !e(sample)
assert !missing(qadj_ln_price)

gen byte one = 1
tempfile transactions
compress
save `transactions', replace

*------------------------------------------------------------------ Two fixed grid scales
foreach scale in 010 005 {
    use `transactions', clear
    if "`scale'" == "010" local step = .01
    if "`scale'" == "005" local step = .005

    gen long lat_bin = floor((lat + 90)/`step')
    gen long lon_bin = floor((lon + 180)/`step')
    gen double cell_lat = -90 + (lat_bin + .5)*`step'
    gen double cell_lon = -180 + (lon_bin + .5)*`step'
    egen long grid_id = group(state_num county_fips_num lat_bin lon_bin)

    collapse (mean) qadj_ln_price ln_price_mean=ln_price ///
             (median) ln_price_median=ln_price ///
             (sd) qadj_sd=qadj_ln_price ///
             (sum) n_sales=one, ///
        by(grid_id state state_num county_fips_num state_county_num ///
           lat_bin lon_bin cell_lat cell_lon sale_year)

    isid grid_id sale_year
    assert n_sales >= 1
    quietly count
    local rows_`scale' = r(N)
    egen byte __gtag = tag(grid_id)
    quietly count if __gtag == 1
    local grids_`scale' = r(N)
    drop __gtag

    bysort grid_id: egen int years_observed = count(sale_year)
    label variable qadj_ln_price "Mean quality-adjusted log price"
    label variable n_sales "Transactions in fixed grid-year"
    label data "Fixed `step'-degree grid-year hedonic price panel"
    compress
    save "$outdir/panel_11_grid`scale'_year_hedonic.dta", replace

    preserve
        bysort grid_id: keep if _n == 1
        keep grid_id state state_num county_fips_num state_county_num ///
            lat_bin lon_bin cell_lat cell_lon
        isid grid_id
        export delimited using "$outdir/grid_11_grid`scale'_cells.csv", replace
    restore

    preserve
        keep if n_sales >= 3
        contract sale_year, freq(grid_years)
        export delimited using "$outdir/table_11a_grid`scale'_year_support.csv", replace
    restore
}

local n_ster = 0
capture estimates restore HEDONIC_FIRST_STAGE
if !_rc {
    capture estimates save "$outdir/est_11a_hedonic_first_stage.ster", replace
    if !_rc local n_ster = 1
}
if `n_ster' != 1 exit 459

tempname done
file open `done' using "$outdir/11a_build_grid_year_hedonic.complete", write replace
file write `done' "status=complete" _n
file write `done' "identity_bridge_schema=attom-corelogic-canonical-v1" _n
file write `done' "exposure_column_schema=house-dc-exposure-v251" _n
file write `done' "transaction_rows=`transaction_rows'" _n
file write `done' "hedonic_first_stage_N=`first_stage_N'" _n
file write `done' "rows_dropped_hedonic_singletons=`rows_dropped_hedonic'" _n
file write `done' "grid010_rows=`rows_010'" _n
file write `done' "grid010_cells=`grids_010'" _n
file write `done' "grid005_rows=`rows_005'" _n
file write `done' "grid005_cells=`grids_005'" _n
file write `done' "ster_files_saved=`n_ster'" _n
file close `done'

di _n "11a completed."
di "  grid010 rows/cells: " %14.0fc `rows_010' " / " %14.0fc `grids_010'
di "  grid005 rows/cells: " %14.0fc `rows_005' " / " %14.0fc `grids_005'
