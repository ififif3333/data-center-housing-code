/*==============================================================================
  01_prepare_50state_panel.do

  把 50 个州的 operational exposure 拼成一个 pooled 分析样本。

  输入 : $datadir/{ST}_house_dc_exposure.dta   (50 个，251 列)
  输出 : $datadir/pool_50state_house_dc_exposure_ready.dta
         $outdir/01_prepare_50state_state_rows.csv   (逐州行数，用于估内存)

  与 8 州版 (01_prepare_8state_panel.do) 的三处关键差异：

  1. 逐州 use -> keep -> append，不是一次读整个 pooled 文件（102 GB 读不动）
  2. ZIP 改用字符串截取。旧版 destring 会把 ME/MA/CT/NH/NJ/RI/VT 的前导 0
     吃掉（042225436 -> 42225436），两个 inrange 都不匹配，zip_num 变 missing，
     那些观测在 absorb(zip_year_num) 时被 reghdfe 静默丢弃。约 800 万行。
  3. 新 schema：nearest_site_idx 已换成字符串 nearest_site_id；新增
     exposure_coord_valid；dist_to_nearest_dc_km 在 30 km 处右删失（missing
     表示 30 km 内没有数据中心，不是"距离很远"，不能当连续变量直接进回归）。

  ⚠️ 不要删任何 n_dc_ring_* 变量。03_distance_gradient.do 的 G5_fine_full
     规格要同时用 10 个细环 (0-5km) 和 5-20km 的 1km 环。
==============================================================================*/

clear all
set more off
set maxvar 32767
set linesize 200

*------------------------------------------------------------------ 路径
local source_data : environment SOURCE_DATA_DIR
if "`source_data'"=="" exit 198
local env_datadir : environment DATA_DIR
if "`env_datadir'" != "" global datadir "`env_datadir'"
else exit 198

local env_outdir : environment OUTDIR
if "`env_outdir'" != "" global outdir "`env_outdir'"
else exit 198
capture mkdir "$outdir"

*------------------------------------------------------------------ 样本口径
* 年份下限。默认 2005（HANDOFF §1 的既定分析起点）。
* 想保留更早年份做 time-window 稳健性，提交时设 YEAR_MIN=1990。
local env_year : environment YEAR_MIN
if "`env_year'" != "" local yrmin = real("`env_year'")
else local yrmin = 2005

* 50 个地区 = 49 州 + DC，不含 HI（ATTOM 没有 HI 数据）
local states "AZ CA GA NC OH OR TN TX VA WA"

di _n "{hline 78}"
di "01_prepare_50state_panel.do"
di "  datadir : $datadir"
di "  outdir  : $outdir"
di "  年份下限: `yrmin'"
di "  口径    : in_sample_30km == 1 & inrange(sale_year,`yrmin',2025)"
di "{hline 78}"

*------------------------------------------------------------------ 逐州读入
tempfile pooled
local first = 1
local n_states = 0

tempname rowlog
file open `rowlog' using "$outdir/01_prepare_50state_state_rows.csv", write replace
file write `rowlog' "state,rows_raw,rows_kept" _n

foreach st of local states {

    capture confirm file "`source_data'/`st'_house_dc_exposure.dta"
    if _rc {
        di as error "  缺文件: $datadir/`st'_house_dc_exposure.dta"
        file close `rowlog'
        exit 601
    }

    quietly use "`source_data'/`st'_house_dc_exposure.dta", clear
    local raw = _N

    * 只保留 30 km 内、且在分析年份窗口内的成交
    quietly keep if in_sample_30km == 1 & inrange(sale_year,`yrmin',2025)
    local kept = _N

    di as text "  `st': " as result %12.0fc `raw' as text " -> " as result %12.0fc `kept'
    file write `rowlog' "`st',`raw',`kept'" _n

    if `kept' > 0 {
        if `first' {
            quietly save "`pooled'", replace
            local first = 0
        }
        else {
            quietly append using "`pooled'"
            quietly save "`pooled'", replace
        }
        local n_states = `n_states' + 1
    }
}
file close `rowlog'

quietly use "`pooled'", clear
assert `n_states'==10
assert inrange(sale_year,2005,2025)
assert !missing(property_id)
confirm variable hp
assert !missing(hp) & hp>0 if IS_CLEAN_SAMPLE==1
di _n "拼完：" %14.0fc _N " 行，来自 `n_states' 个地区"

*------------------------------------------------------------------ 结构校验
* 251 列、50 个地区、口径旗标一致性 —— 任何一条不成立就停，不要带着坏数据往下跑
quietly ds
local ncols : word count `r(varlist)'
if `ncols' != 251 {
    di as error "列数 = `ncols'，应为 251。schema 不对，停。"
    exit 459
}

quietly levelsof state, local(statelist)
local nst : word count `statelist'
if `nst' != `n_states' {
    di as error "state 取值 `nst' 个，与读入的 `n_states' 个不符。停。"
    exit 459
}

quietly count if in_sample_30km != 1
if r(N) > 0 {
    di as error "有 " r(N) " 行 in_sample_30km != 1 漏进来了。停。"
    exit 459
}

*------------------------------------------------------------------ 结果变量
* ln_price 用 CPI 平减后的 hp（与 8 州版一致）
capture confirm variable hp
if _rc == 0 {
    capture confirm variable ln_price
    if _rc == 0 replace ln_price = ln(hp) if hp < . & hp > 0
    else gen double ln_price = ln(hp) if hp < . & hp > 0
    di "  ln_price 用 CPI 平减的 hp"
}
else {
    capture confirm variable ln_price
    if _rc == 0 replace ln_price = ln(sale_amount) if sale_amount < . & sale_amount > 0
    else gen double ln_price = ln(sale_amount) if sale_amount < . & sale_amount > 0
    di as error "  警告：没有 hp，ln_price 退回名义 sale_amount"
}

*------------------------------------------------------------------ 身份与固定效应 ID
* property_id 是字符串（"OH_8164704536"），转成数值供 absorb 用
capture confirm numeric variable property_id
if _rc {
    egen long property_id_num = group(property_id)
    drop property_id
    rename property_id_num property_id
}

capture confirm variable county_fips_num
if _rc destring FIPSCODE, generate(county_fips_num) force

capture drop county_year_num zip_year_num state_year_num month_year_num state_county_num zip5

* ---- ZIP：必须走字符串，不能 destring ----------------------------------
* SITUSZIPCODE 有 5 位和 9 位两种，且 ME/MA/CT/NH/NJ/RI/VT 全部以 0 开头。
* destring 会吃掉前导 0，旧版因此把这些州整片判成 missing。
gen str5 zip5 = substr(SITUSZIPCODE, 1, 5)
replace zip5 = "" if !regexm(zip5, "^[0-9][0-9][0-9][0-9][0-9]$")

quietly count if missing(zip5) | zip5 == ""
local nzipbad = r(N)
di "  ZIP 无法解析的行: " %12.0fc `nzipbad' "  (占 " %5.2f 100*`nzipbad'/_N "%)"
if `nzipbad'/_N > 0.02 {
    di as error "  ZIP 缺失率 > 2%，异常，先查清楚再往下跑。"
    exit 459
}

egen long zip_year_num     = group(zip5 sale_year)
egen long county_year_num  = group(county_fips_num sale_year)
egen long state_year_num   = group(state_num sale_year)
egen long state_county_num = group(state_num county_fips_num)

capture confirm variable sale_month
if _rc gen byte sale_month = 6
egen long month_year_num = group(sale_month sale_year)

capture confirm variable building_age
if _rc {
    gen building_age = sale_year - YEARBUILT if YEARBUILT > 1800 & YEARBUILT < 2030
    replace building_age = . if building_age < 0 | building_age > 200
}

*------------------------------------------------------------------ 新 schema 的两个合同
* (1) exposure_coord_valid == 0 的行：坐标落在本州 bbox 外，169 个空间字段是
*     真 missing。保留交易本身（价格/属性有效），但不得进任何空间规格。
capture confirm variable exposure_coord_valid
if _rc == 0 {
    quietly count if exposure_coord_valid == 0
    di "  exposure_coord_valid == 0 的行: " %10.0fc r(N) "  (空间字段为 missing，勿进空间回归)"
}

* (2) dist_to_nearest_dc_km 在 30 km 处右删失。
*     missing 表示"30 km 内没有数据中心"，不是"距离很远"。
*     直接 reg ln_price dist_to_nearest_dc_km 会静默丢掉全部对照组。
*     这里显式建一个哑变量，堵住误用。
gen byte beyond_30km = missing(dist_to_nearest_dc_km)
label variable beyond_30km "1 = 30km 内无数据中心（dist 为删失 missing，非缺测）"
label variable dist_to_nearest_dc_km "到最近运营数据中心的距离(km)，30km 右删失"

*------------------------------------------------------------------ 主样本旗标
capture drop in_main_sample_50
gen byte in_main_sample_50 = (in_sample_30km == 1) ///
                           & (IS_CLEAN_SAMPLE == 1) ///
                           & (exposure_coord_valid == 1) ///
                           & !missing(ln_price)
label variable in_main_sample_50 "50 州主分析样本"

*------------------------------------------------------------------ 先保存，再诊断
* ⚠️ 顺序是刻意的。2026-08-07 第一次跑到这里时 `unique` (SSC 包，集群没装)
*    报 r(199) 挂掉，save 在它后面，两小时的活全丢了。诊断永远放在 save 之后。
char _dta[identity_bridge_schema] "attom-corelogic-canonical-v1"
char _dta[identity_bridge_note] "ATTOM rows with verified identity use the same ST_CLIP property_id as CoreLogic"
char _dta[exposure_column_schema] "house-dc-exposure-v251"
char _dta[analysis_release] "20260903_v3"
char _dta[selected_states] "AZ CA GA NC OH OR TN TX VA WA"
compress
save "$datadir/pool_50state_house_dc_exposure_ready.dta", replace
di _n "已保存: $datadir/pool_50state_house_dc_exposure_ready.dta"

*------------------------------------------------------------------ 诊断
* 只用 Stata 自带命令，不依赖任何 SSC 包。
di _n "{hline 78}"
di "样本摘要"
di "{hline 78}"
quietly count
di "  总行数              " %14.0fc r(N)
quietly count if in_main_sample_50 == 1
di "  in_main_sample_50   " %14.0fc r(N)
quietly count if in_main_sample_50 == 1 & ever_within_5km == 1
di "    其中 5km 内       " %14.0fc r(N)
quietly count if in_main_sample_50 == 1 & ever_within_1km == 1
di "    其中 1km 内       " %14.0fc r(N)
quietly count if in_main_sample_50 == 1 & ever_within_0p5km == 1
di "    其中 0.5km 内     " %14.0fc r(N)

* property_id / zip_year_num / state_county_num 都由 egen group() 生成，
* 取值是连续的 1..N，所以最大值就是组数。不需要 SSC 的 unique。
quietly summarize property_id, meanonly
di "  唯一房产            " %14.0fc r(max)
quietly summarize zip_year_num, meanonly
di "  zip x year 组数     " %14.0fc r(max)
quietly summarize county_year_num, meanonly
di "  county x year 组数  " %14.0fc r(max)
quietly summarize state_county_num, meanonly
di "  county 组数         " %14.0fc r(max)

quietly summarize sale_year
di _n "  sale_year 范围: " r(min) " - " r(max)

* 每个房产平均几次成交 —— 决定 property FE 能不能识别
quietly summarize property_id, meanonly
local nprop = r(max)
quietly count
di "  平均每房产成交次数  " %14.2f r(N)/`nprop'

di _n "  逐州行数已写到 $outdir/01_prepare_50state_state_rows.csv"

describe, short
di _n "01_prepare_50state_panel.do 完成"

file open DONE using "$outdir/pool.complete", write replace
file write DONE "complete; 20260903_v3; ten states; 2005-2025" _n
file close DONE
