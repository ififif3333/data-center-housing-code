# Code for *The Hidden Cost of Large Data Centers for Nearby Homeowners*

Stata and Python code for the main-text tables and figures.

**Data.** Housing transactions are from CoreLogic (Cotality) and ATTOM Data (via Dewey Data) under licenses that do not permit redistribution. Data center sites come from the Aterio data center database, obtained under a license that does not permit redistribution, supplemented with public records; the 2,507-site panel assembled from them is available from the corresponding author on reasonable request. No data are included here.

**Software.** Stata 18.0 MP with `reghdfe`, `ftools`, `csdid`, `drdid` and `ivreghdfe`; Python 3.10 with pandas, matplotlib and geopandas for the figures. Each `.do` file reads its input and output paths from the environment variables named at the top of the file.

| Display item | Folder | Files |
|---|---|---|
| Grid panel: pooled transactions, hedonic adjustment (Eq. 2), cell-year means, distance-band sample | `01_panel_construction` | `prep.do`, `build_pool.do`, `grid_build.do`, `ring_sample.do`, `ring_terms.do` |
| Table 1 and Figure 4: first-opening CSDID on grid cells | `02_table1_grid_csdid` | `model.do` |
| Figure 5: distance-band model (Eq. 1), ZIP-by-year and county-by-year fixed effects | `03_figure5_distance_bands` | `ring_model.do`, `ring_sample.do`, `ring_terms.do` |
| Table 2: suitability × trend instrumental-variable estimates | `04_table2_iv` | `zl_prep.do` (ZIP-year exposure), `make_indices.do` (suitability index), `all_attempts.do` (2SLS) |
| Figure 6: stacked difference-in-differences | `05_figure6_stacked` | `grid_stacked_fix.do`, `load_panel.do`, `stable_sample.do` |
| Figure 7: estimates dated by first operation and by announcement | `06_figure7_announcement` | `csdid_run.do`, `load_panel.do` |
| Figures 1–7 (drawing) | `07_figures` | `build_national.py`, `build_comparison.py` (Figure 1), `build_l40sq_comparison.py` (Figure 2), `build_revised.py`, `download_boundaries.py` (Figure 3), `make_figures.py` (Figures 1b, 4, 5, 6), `make_timing_figure.py` (Figure 7) |





