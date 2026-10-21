* Determines the final estimable sample of a stacked regression BEFORE the corrective weights are computed, and records
* what was removed. Called with the stacked rows in memory. Arguments (locals set by the caller):
*   `timefe'   the time fixed-effect group variable of the regression (year_stack, cty_year_stack or year_stack_group)
*   `supportby' the variables within which both a treated and a control row must exist (stack event_time [G])
*   `logfile'  csv path for the iteration log
* Rule, repeated until nothing changes:
*   (1) rows whose cell-by-stack group or time group has a single row are dropped (they would be dropped by reghdfe as
*       singletons and carry no within-group variation);
*   (2) rows in a `supportby' group without both arms are dropped (no comparison there).
* Removing (2) can create new singletons and vice versa, hence the loop.
capture program drop stable_sample
program define stable_sample
    syntax, timefe(string) supportby(string) logfile(string)
    tempname L
    tempfile lg
    postfile `L' int iteration str12 step double rows_before double rows_dropped double treated_rows_dropped double treated_cells_after using `lg', replace
    assert !missing(cell_stack, `timefe', treat, grid_id, stack)
    assert inlist(treat,0,1)
    if _N==0 exit 2000
    local it 0
    local changed 1
    while `changed' {
        local ++it
        local changed 0
        * (1) singletons under the actual fixed-effect structure
        bysort cell_stack: gen long __n1=_N
        bysort `timefe': gen long __n2=_N
        quietly count
        local before=r(N)
        quietly count if (__n1==1 | __n2==1) & treat
        local tdrop=r(N)
        quietly count if __n1==1 | __n2==1
        local ndrop=r(N)
        if `ndrop'>0 {
            drop if __n1==1 | __n2==1
            local changed 1
        }
        drop __n1 __n2
        if _N==0 {
            post `L' (`it') ("singleton") (`before') (`ndrop') (`tdrop') (0)
            continue, break
        }
        egen byte __tt=tag(grid_id stack) if treat
        quietly count if __tt==1
        post `L' (`it') ("singleton") (`before') (`ndrop') (`tdrop') (r(N))
        drop __tt
        * (2) comparison support within `supportby'
        bysort `supportby': egen byte __ht=max(treat)
        bysort `supportby': egen byte __hc=max(!treat)
        quietly count
        local before=r(N)
        quietly count if !(__ht & __hc) & treat
        local tdrop=r(N)
        quietly count if !(__ht & __hc)
        local ndrop=r(N)
        if `ndrop'>0 {
            drop if !(__ht & __hc)
            local changed 1
        }
        drop __ht __hc
        if _N==0 {
            post `L' (`it') ("support") (`before') (`ndrop') (`tdrop') (0)
            continue, break
        }
        egen byte __tt=tag(grid_id stack) if treat
        quietly count if __tt==1
        post `L' (`it') ("support") (`before') (`ndrop') (`tdrop') (r(N))
        drop __tt
        if _N==0 local changed 0
        assert `it'<10000
    }
    postclose `L'
    preserve
        use `lg', clear
        export delimited using "`logfile'", replace
    restore
    quietly count
    if r(N)==0 {
        di as error "No supported observations remain after sample stabilization."
        exit 2000
    }
    di "stable sample after `it' iteration(s): " r(N) " rows"
end
