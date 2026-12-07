# Code for *The price of living near a hyperscale data center*

Stata and Python code for the analysis samples and the main-text estimates, tables and figures. Code for the supplementary analyses is available from the corresponding author on reasonable request.

All estimates are produced by the Stata programs in `stata/`. The Python programs prepare inputs for them (`pipeline/`: site types, distances and treatment years of the grid cells), count the homes near the sites for Figure 4 (`incidence/`) and draw the figures (`figures/`).

**Data.** Housing transactions are from CoreLogic (Cotality) and ATTOM Data (via Dewey Data) under licenses that do not permit redistribution. Data center sites come from the Aterio data center database, obtained under a license that does not permit redistribution, supplemented with public records; the 2,507-site panel assembled from them is available from the corresponding author on reasonable request. No data are in this repository.

**Software.** Stata 18.0 MP with `reghdfe`, `ftools`, `csdid`, `drdid` and `did_imputation`; Python 3.10 with numpy, pandas, scikit-learn, pyarrow, matplotlib and geopandas. The options of each program are described at the top of its file. Inputs and outputs are read from environment variables or command-line arguments.

| Display item | Folder | Files |
|---|---|---|
| Analysis sample: pooled sales of the twenty states, price adjustment (Eq. 2), cell-year panel, treatment year of each cell | `stata`, `pipeline` | `stata/build_pool.do`, `stata/grid_build.do`, `stata/txn_prep.do`; `pipeline/map_types.py`, definitions in `pipeline/design.json` |
| Table 1 and Figure 2, grid design: Callaway–Sant’Anna estimator on the cell-year panel | `stata` | `stata/panel_rc.do`; `pipeline/future_cells.py` (comparison cells near future sites) |
| Table 1 and Figure 2, individual-sales design: two-way fixed effects and stacked difference-in-differences | `stata` | `stata/twfe_event.do`, `stata/stacked_event.do` |
| Table 2: distance-band model (Eq. 1) | `stata` | `stata/ring20_base.do`, `stata/ring20_common.do`, `stata/ring20_model.do`; `pipeline/ring_counts.py` |
| Figure 3: robustness checks | `stata` | the three estimation programs above with other options; `stata/support_summary.do`, `pipeline/local_cells.py` |
| Figure 4: homes near large hyperscale sites, setbacks, loss and data center revenue | `incidence` | `01_extract_properties_near_sites.py`, `02_homes_by_distance.py`, `03b_distance_to_buildings.py`, `05_home_values.py`, `07_fig4c_loss_vs_revenue.py` |
| Figures 1–4 (drawing) | `figures` | `figure1_map_schematic.py`, `figure2_event_study.py`, `figure3_robustness.py`, `figure4_incidence.py` |
