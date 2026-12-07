# Code for *The price of living near a hyperscale data center*

Stata and Python code that builds the analysis samples and produces the main-text estimates, tables and figures. Code for the supplementary analyses is available from the corresponding author on reasonable request.

## Data (not in this repository)

- **Housing transactions.** CoreLogic (Cotality) and ATTOM Data (through Dewey Data), under licenses that do not permit redistribution. The programs read one file per state, `<ST>_house_dc_exposure.dta`, with the sales of 2005–2025 in the twenty study states (AZ, CA, GA, IL, IN, IA, MD, NV, NJ, NY, NC, OH, OK, OR, PA, TN, TX, UT, VA, WA).
- **Data center sites.** The 2,507-site panel was assembled from the Aterio data center database (licensed) and public records, and is available from the corresponding author on reasonable request. The corrections of the site inventory (`site_overrides.csv`, `exclude_sites.csv`) belong to this panel.
- **County tax rolls** (the CoreLogic property file) and the building-level export of the Aterio inventory, for Figure 4.
- **Public data.** Census 2000 tract characteristics (two rows of Figure 3), the Census Bureau's cartographic boundary file of the states (Figure 1), and the data center revenue figures of local governments, taken from the public documents cited in the manuscript (Figure 4c).

## Software

Stata 18.0 MP with `reghdfe` 6.13.1, `ftools` 2.50.0, `csdid` 1.81, `drdid` 1.37 and `did_imputation`; Python 3.10 with numpy, pandas, scikit-learn, pyarrow, matplotlib and geopandas. The figures use the Times New Roman typeface. The programs take their inputs and outputs from environment variables or command-line arguments; no local path is written into the code.

