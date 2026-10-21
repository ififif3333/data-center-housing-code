# Replication code: *The Hidden Cost of Large Data Centers for Nearby Homeowners*

Code for the estimates, tables and figures in the main text. Supplementary-material code will be added later.

## Data

The analysis uses licensed, non-redistributable data:

- Housing transactions: CoreLogic (Cotality) Owner Transfer and Property files (1990–October 2024) and ATTOM Data Recorder, Tax Assessor and Assessor History datasets accessed through the Dewey Data platform (November 2024–December 2025). Both are available from the vendors under license.
- Data center sites: the site records come from the Aterio data center database, obtained under a license that does not permit redistribution, supplemented with public operator, press and local-government records. The 2,507-site panel assembled from them (coordinates, opening years, reported capacity and floor area, status) is available from the corresponding author on reasonable request.
- Census and ACS tract characteristics and TIGER/Line boundaries are public (downloaded by the figure scripts).

No data are included in this repository. The scripts expect the server release used in the paper (`releases/20260903_v3`) and the run directories named below; paths are set in each `00_project_paths.do` and at the top of the Python scripts.

## Software

- Stata 18.0 (MP) on a Linux Slurm cluster, with `reghdfe`, `ftools`, `csdid`, `drdid` and `ivreghdfe` from SSC.
- Python 3.10 (pandas 2.3, matplotlib 3.10, geopandas 1.1) for figures and collection scripts.

## How the Stata files are run

Each `.do` file reads its inputs, settings and output folder from environment variables and is run as
`env VAR=value ... stata-mp -b do file.do` (the cluster job scripts that set them are not included). Variables by folder:

| Folder | Variables |
|---|---|
| all | `ADO_BASE` (folder with the SSC packages), `OUTDIR` (output folder of the run) |
| `01_panel_construction` | `DATA_DIR` (release folder with the state exposure files), `PREP_DIR` (prep output), `GRID_DIR` (grid-panel output), `OUTCOME` (`qadj_ln_price` or `ln_price_mean`), `RADIUS`, `YEAR_MIN` |
| `02_table1_grid_csdid` | `PREP_DIR`, `TYPE_SPEC` (`L40SQ` main definition or `L40` capacity only), `OUTCOME` |
| `03_figure5_distance_bands` | `PREP_DIR`, `RING_SPEC` (`RING_FULL25` ZIP-by-year, `RING_FULL25_COUNTY` county-by-year) |
| `04_table2_iv` | `POOL_DTA` (pooled transactions), `CELLS_CSV` (grid cells with county), `STAGE`; the `local/*.do` files run on the exported ZIP-year panel |
| `05_figure6_stacked` | `COMMON_PANEL` (grid panel), `ADMISSION_CSV` (first qualifying opening per cell), `MAPPING_CSV`, `SOURCE_PANEL`, `TYPE_SPEC`, `R`/`RADIUS` (1 km), `OUTLIER` (`NONE` or `WINS1`) |
| `06_figure7_announcement` | `COMMON_PANEL`, `ADMISSION_CSV`, `MAPPING_ANN` (announcement dates), `TYPE_SPEC`, `VARIANT` |

`design.json` in folders 02, 05 and 06 lists the specifications that were run; `collect.py` and `build_mapping_ann.py` are the Python helpers those runs used.

## Map from display items to code

| Display item | Folder | Estimation | Figure drawing |
|---|---|---|---|
| Grid panel (adjusted log price by 0.005° cell and year; distance-band sample) | `01_panel_construction` | `stata/prep.do`, `build_pool.do` (pooled transactions), `grid_build.do` (hedonic adjustment, Eq. 2, and cell means), `ring_sample.do` (distance-band sample) | — |
| Table 1: first-opening CSDID on grid cells (years 1–5, 6–10; both size definitions) | `02_table1_grid_csdid` | `stata/model.do` (`csdid, method(reg) notyet long2`, county clusters); `design.json` lists the size definitions | — |
| Figure 1: national site map and schematic of bands and cells | `07_figures` | — | `maps/build_national.py`, `maps/build_comparison.py`; panel b in `make_figures.py` (`fig3_map_schematic`) |
| Figure 2: capacity-only vs main size definition | `07_figures` | — | `maps/build_l40sq_comparison.py` |
| Figure 3: selected clusters and owner-occupied home values | `07_figures` | — | `maps/build_revised.py` (with `download_boundaries.py`) |
| Figure 4: yearly CSDID estimates of Table 1 | `02_table1_grid_csdid` | `stata/model.do` (event-time aggregation) | `make_figures.py` (`fig1_event_study`) |
| Figure 5: distance-band coefficients, ZIP-by-year and county-by-year FE (Eq. 1) | `03_figure5_distance_bands` | `stata/ring_model.do` (`RING_FULL25`, `RING_FULL25_COUNTY`), `ring_sample.do` | `make_figures.py` (`ed_fig2_bands`) |
| Table 2: suitability × trend instrumental-variable estimates on ZIP-level prices | `04_table2_iv` | `stata/zl_prep.do` (ZIP-year exposure), `local/make_indices.do` (suitability index), `local/all_attempts.do` (2SLS rows; Table 2 uses the county + year, county × year and ZIP + year rows for the baseline index) | — |
| Figure 6: stacked difference-in-differences on the grid cells | `05_figure6_stacked` | `stata/grid_stacked_fix.do` (design `WIDE`, `FE=YEAR`, corrective stack weights), `stable_sample.do` | `make_figures.py` (`fig2_stacked_wins1`) |
| Figure 7: price paths by first operation and by public announcement | `06_figure7_announcement` | `stata/csdid_run.do` with `build_mapping_ann.py` (announcement dates) | `make_timing_figure.py` (panel a from the Table 1 sample, panel b from the announcement-dated run) |

Run order: `01` (prep and grid) → `02`, `03`, `05`, `06` (each reads the grid panel or the pooled transactions written by `01`) → `04` (its own ZIP-year prep) → `07`.

The run directories referenced inside the scripts are the ones reported in the paper: `run_20260909_130709_uDqJUe` (panel and distance bands), `run_20260910_085641_pX78u4` (Table 1, Figure 4), `run_20260922_211725_531nM0` (Figure 6), `run_20260925_151103_xY3P6X` (Figure 7), `run_20261004_102904_FCjU2A` (Table 2 inputs).


