local ado : environment ADO_BASE
if "`ado'" == "" local ado "/data/software-research/mfeng1/stata_ado"
sysdir set PLUS "`ado'/plus"
sysdir set PERSONAL "`ado'/personal"
adopath ++ "`ado'/plus"
adopath ++ "`ado'/personal"
foreach pkg in reghdfe ftools esttab csdid drdid {
    which `pkg'
}
set seed 20260909
