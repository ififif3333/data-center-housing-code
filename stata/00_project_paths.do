* Stata packages and the random-number seed, read by every program.
* ADO_BASE   (optional) a folder with plus/ and personal/ that holds the user-written packages
* BUNDLE_ADO (optional) a folder of packages that take precedence
* The analysis used reghdfe 6.13.1, ftools 2.50.0, csdid 1.81, drdid 1.37 and did_imputation (22 Nov 2023).
local ado : environment ADO_BASE
if "`ado'" != "" {
    sysdir set PLUS "`ado'/plus"
    sysdir set PERSONAL "`ado'/personal"
    adopath ++ "`ado'/plus"
    adopath ++ "`ado'/personal"
}
local bundle_ado : environment BUNDLE_ADO
if "`bundle_ado'" != "" {
    adopath ++ "`bundle_ado'"
    mata: mata mlib index
}
foreach pkg in ftools reghdfe csdid drdid did_imputation {
    which `pkg'
}
local seed : environment SEED
if "`seed'" == "" local seed 20261013
set seed `seed'
