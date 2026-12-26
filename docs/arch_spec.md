# airtllm_v3 — 唯一权威架构规格书 (`arch_spec.md`, Rev `R07`)

> **文档性质**：本文件为 `airtllm_v3`（AMD XCZU11EG `xczu11eg-ffvc1760-2-i` 纯速度 LLM 加速器）现行架构规格书，基于 Airtl 正向架构画布导出并与当前交付 RTL（`R19B-0PB` 实硅闭合基线 + `embed_src/`）及冻结公共包 [airtllm_pkg.sv](../rtl/pkg/airtllm_pkg.sv) 保持 100% 逐位同源。
> **更新日期**：2026-12-22

| 修订版 | 日期 | 核心变更摘要 | 基线说明 |
| :---: | :---: | :--- | :--- |
| **`R01`** | 2026-12-18 | Wave 0–4 初版全同构 `16:16:16` 架构冻结、FA-2 `68 MIGc/Page-8`、链式 `PREFETCH_HINT`、MoE `M=64` 双切片 | `R01` 初版冻结 |
| **`R02`** | 2026-12-18 | 双真全模型（28L `Qwen3-0.6B` + 24L `LFM2.5-8B-A1B` 4.88 GB）全芯片 `672/672 0-ULP` 签收 | `R02` 全芯片签收 |
| **`R03`** | 2026-12-18 | **20-bit（1M Token）软件可配长上下文升级**（`0x0078 STEP_POS_HI` / `0x007C KV_HEAD_STRIDE` / `512b cmd_pkt`） | `R03` 长上下文升级 |
| **`R04`** | 2026-12-18 | 性能优先 Tier-A 架构升级 + 洁净室 RTL 质量根治 + LFM2.5 MoE `3:3:2` 均衡打包（OOC `WNS>=0`） | `R04` Tier-A 升级 |
| **`R05`** | 2026-12-19 | 人类工程师级 LUT/FF 均衡（`add_p8` + DSP48E2 卸载 + 清零微型 BRAM）+ 连续 **`4×128-bit` 空间条带切片** | `R05` 资源均衡 |
| **`R06`** | 2026-12-19 | **R06-A Prefill `3×–5×` 解锁（48-lane BFP41 Post-Fuse + 零停顿 GEMM + 分块 Dense-MLP）+ F-Compact FA-2 再平衡** + `40b CH2_BASE` (`0x0030/34`) DDR_HIGH 重定位 + M3 Pareto 减法 | `R06` Prefill 再平衡 |
| **`R07`** | 2026-12-22 | **`R19B-0PB` 洁净减法去补丁 + 真 `0` 自研综合告警 + 严格 `0-Pblock` 整片单轮时序闭合 + F002 全量 6 大套实硅闭环**：① 清除全部 238 处 `max_fanout`、微复位 `keep`、冗余 `fp32_mul` `keep` 及死逻辑 `wsc_flags_q`/`o_pf_wr_en_q`；② `u_pf_deq_lo/hi` 折叠为单套共享 4-lane `u_pf_deq` + `short_k_guard_q`（`-24 DSP`）；③ `u_fa2_kv_bfp` 拆包转分布式 LUTRAM、`tail_flush` 压缩至 `2× RAMB18`（`-18 RAMB18`）、`topk_mirror_mem` 转 LUTRAM、恢复深度 `>=7` SRL16E 链；④ `clk_hp = 225.00 MHz` 设为主签收默认（保留 `250M` Tcl 参数），实硅布线后 `224,232 LUT (75.10%) / 358,953 FF (60.11%) / 441.5 BRAM (73.58%) / 56 URAM (70.00%) / 2,071 DSP (70.73%)`，`WNS=+0.001 / WHS=+0.006 / WPWS=0.000 ns`，`0` DRC Error，`0` 自研 RTL 综合告警；⑤ 配套洁净室 `embed_src/` F002 ZynqMP C11 运行时与全量 6 大套实硅验证（含 24L 8B `LFM2.5-8B-A1B` `4.88 GB` 真权重，`1,024/1,024 0-ULP`） | `R19B-0PB` 实硅基线 |

---

## 1. 顶层系统架构与 `airtllm_3ch_top` 边界端口契约

### 1.1 系统总览（`u_airtllm_sys` / `airtllm_3ch_top.sv`）
`airtllm_v3` 采用全同构 **`16:16:16` 三通道计算核 + 中央星型向量中枢** 架构（`R19B-0PB` 实硅布线资源：`224,232 / 298,560 LUT [75.10%]`、`358,953 / 597,120 FF [60.11%]`、`441.5 / 600 BRAM36 [73.58%, 388 RAMB36 + 107 RAMB18]`、`56 / 80 URAM288 [70.00%]`、`2,071 / 2,928 DSP48E2 [70.73%]`），零历史向后兼容包袱：

| 顶层实例 | RTL 模块名 | 时钟域 | 复位源 | 关键资源与角色 |
| :--- | :--- | :--- | :--- | :--- |
| `u_hp_rst_tree` | `airtllm_hp_rst_tree` | `clk_hp` (250M/225M) | `i_rst_hp_n` | Stage-A `xpm_cdc_sync_rst` → Stage-B 非 `ASYNC_REG` `rst_root_q` → 6 口等深叶复位（2 个 Stage-1 根 + 4 个 Stage-2 叶） |
| `u_ch0_rst_sync` | `airtllm_mig_rst_sync` | `clk_mig0` (300.12M) | `i_rst_mig0_n` | Stage-1 `rst_tile` + Stage-2 `rst_mem` / `rst_cdc` |
| `u_ch1_rst_sync` | `airtllm_mig_rst_sync` | `clk_mig1` (300.12M) | `i_rst_mig1_n` | Stage-1 `rst_tile` + Stage-2 `rst_mem` / `rst_cdc` |
| `u_cdc_ch0` | `airtllm_ch_cdc` | `clk_hp` ↔ `clk_mig0` | `rst_cdc0_hp` / `rst_cdc0_mig` | 4.0 BRAM (`2× 512×133b` `xpm_fifo_async`) + 16-deep LUTRAM `cmd(128b)/evt(64b)` |
| `u_cdc_ch1` | `airtllm_ch_cdc` | `clk_hp` ↔ `clk_mig1` | `rst_cdc1_hp` / `rst_cdc1_mig` | 4.0 BRAM (`2× 512×133b` `xpm_fifo_async`) + 16-deep LUTRAM `cmd(128b)/evt(64b)` |
| `u_ch2_sync_fifo` | `airtllm_ch2_sync_fifo` | `clk_hp` | `rst_ch2_fifo` | 4.0 BRAM (`2× 512×133b` SDP 同步 FIFO，与 CH0/CH1 等深匹配) |
| `u_pl_mig_ch0` | `airtllm_pl_mig_ch` | `clk_mig0` | `rst_ch0_mem` | 0 BRAM，16-OS，3 并行微机（4 KiB 预寄存切分 + `addr[15]<->addr[12]` + 4-entry RAW/WAR CAM） |
| `u_pl_mig_ch1` | `airtllm_pl_mig_ch` | `clk_mig1` | `rst_ch1_mem` | 同 `u_pl_mig_ch0` |
| `u_ps_hp_ch2` | `airtllm_ps_hp_ch` | `clk_hp` | `rst_ps_hp` | `8+2=10` BRAM，严守 `{HP0..HP3}`，Mode A `16 KiB` 超块交织 + Mode C `ARID=1` 隔离 + `168 KiB` OCM 护栏 |
| `u_ch0_tile` | `airtllm_compute_tile` | `clk_mig0` | `rst_ch0_tile` (Stage-1) | 16-Col 全同构计算核（CH0/CH1/CH2 100% 同一模块） |
| `u_ch1_tile` | `airtllm_compute_tile` | `clk_mig1` | `rst_ch1_tile` (Stage-1) | 16-Col 全同构计算核 |
| `u_ch2_tile` | `airtllm_compute_tile` | `clk_hp` | `rst_ch2_tile` (Stage-1) | 16-Col 全同构计算核（与 Hub/PS 同频 0 CDC） |
| `u_vec_hub` | `airtllm_vec_hub` | `clk_hp` | `rst_hub` (Stage-1) | 56-URAM (`CH=4+OREG`) + 4-BRAM 常驻宏描述符 + 0-FSM CSR + 7 态调度 + AllReduce/TopK-16 + NQ + MoE + Xbar |

*(注：Airtl 画布中 `u_mxrq9nrh_x0b` / `u_mod_14` 为无端口空白草稿框，不对应任何 RTL 实例。)*

### 1.2 `airtllm_3ch_top.sv` 精确边界端口表（供 `airtllm_3ch_bd_v.v` 100% 对齐）

> **`airtllm_3ch_bd_v.v` 职责**：在 Verilog-2001 Vivado BD 封装壳内实例化 `airtllm_3ch_top`，并对 `o_irq`（`clk_hp` 域电平保持）经 `(* ASYNC_REG = "TRUE" *)` 2FF 同步至 `clk_pl_100m` 后接 `u_axi_intc`；不保留任何历史死端口。

| 端口组 | 精确 RTL 端口名 | 方向 | 位宽 | 时钟域 | 协议与说明 |
| :--- | :--- | :---: | :---: | :--- | :--- |
| **时钟** | `i_clk_hp` | `input` | `1` | `clk_hp` | 250 MHz 默认（Tcl 可退守 225 MHz） |
| | `i_clk_mig0` | `input` | `1` | `clk_mig0` | 300.12 MHz DDR4 MIG0 UI 时钟 |
| | `i_clk_mig1` | `input` | `1` | `clk_mig1` | 300.12 MHz DDR4 MIG1 UI 时钟 |
| **复位** | `i_rst_hp_n` | `input` | `1` | `clk_hp` | 低有效复位源（入 `u_hp_rst_tree` 同步） |
| | `i_rst_mig0_n` | `input` | `1` | `clk_mig0` | 低有效 MIG0 复位源（入 `u_ch0_rst_sync`） |
| | `i_rst_mig1_n` | `input` | `1` | `clk_mig1` | 低有效 MIG1 复位源（入 `u_ch1_rst_sync`） |
| **中断** | `o_irq` | `output` | `1` | `clk_hp` | 电平保持中断（BD 壳内 2FF 同步到 `100 MHz`） |
| **CSR 从口** | `s_axi_ctrl_awaddr` | `input` | `16` | `clk_hp` | AXI4-Lite 统一 CSR（基址 `0xA000_0000`，SmartConnect 原生 100M→250M 桥接） |
| | `s_axi_ctrl_awprot` | `input` | `3` | `clk_hp` | |
| | `s_axi_ctrl_awvalid` / `s_axi_ctrl_awready` | `in`/`out` | `1` | `clk_hp` | |
| | `s_axi_ctrl_wdata` / `s_axi_ctrl_wstrb` | `input` | `32` / `4` | `clk_hp` | |
| | `s_axi_ctrl_wvalid` / `s_axi_ctrl_wready` | `in`/`out` | `1` | `clk_hp` | |
| | `s_axi_ctrl_bresp` / `s_axi_ctrl_bvalid` / `s_axi_ctrl_bready` | `out`/`out`/`in` | `2`/`1`/`1` | `clk_hp` | |
| | `s_axi_ctrl_araddr` / `s_axi_ctrl_arprot` | `input` | `16` / `3` | `clk_hp` | |
| | `s_axi_ctrl_arvalid` / `s_axi_ctrl_arready` | `in`/`out` | `1` | `clk_hp` | |
| | `s_axi_ctrl_rdata` / `s_axi_ctrl_rresp` | `output` | `32` / `2` | `clk_hp` | |
| | `s_axi_ctrl_rvalid` / `s_axi_ctrl_rready` | `out`/`in` | `1` | `clk_hp` | |
| **PL MIG0/1 主口** | `m_axi_mig0_*` / `m_axi_mig1_*` | Master | `ID=4, ADDR=34, DATA=512, STRB=64` | `clk_mig0` / `clk_mig1` | 全通道 AXI4：`awid/awaddr/awlen/awsize/awburst/awlock/awcache/awprot/awqos/awvalid/awready`, `wdata/wstrb/wlast/wvalid/wready`, `bid/bresp/bvalid/bready`, `arid/araddr/arlen/arsize/arburst/arlock/arcache/arprot/arqos/arvalid/arready`, `rid/rdata/rresp/rlast/rvalid/rready` |
| **PS HP0..3 主口** | `m_axi_hp0_*` .. `m_axi_hp3_*` | Master | `ID=6, ADDR=40, DATA=128, STRB=16` | `clk_hp` | 严守 `{S_AXI_HP0..3_FPD}`（无 `HPC0`）；HP0 全双工 R/W 物理拼线；HP1..3 含完整 AXI4 口（写通道常置空闲、`bready=1'b1`）以便 BD 直接绑定 |

---

## 2. 全局时钟规划、等深 2 级同步复位与跨时钟域（CDC）规范

### 2.1 时钟域定义（`clock_get_plan` 权威口径）

| `clockId` | 频率 | 来源类型 | 默认复位 | `isAsync` | 归属子系统 |
| :--- | :---: | :--- | :--- | :---: | :--- |
| `clk_hp` | `225.00 MHz` 实硅默认 (`250M` 可选) | `derived_pll` (`clk_wiz_hp`) | `rst_hp_n` | **`false`** | `u_vec_hub`, `u_ch2_tile`, `u_ch2_sync_fifo`, `u_ps_hp_ch2`, `u_hp_rst_tree`, `u_cdc_ch0/1` HP 侧 |
| `clk_mig0` | `300.12 MHz` | `interface_recovered` (`ddr4_0`) | `rst_mig0_n` | **`false`** | `u_pl_mig_ch0`, `u_ch0_tile`, `u_ch0_rst_sync`, `u_cdc_ch0` MIG0 侧 |
| `clk_mig1` | `300.12 MHz` | `interface_recovered` (`ddr4_1`) | `rst_mig1_n` | **`false`** | `u_pl_mig_ch1`, `u_ch1_tile`, `u_ch1_rst_sync`, `u_cdc_ch1` MIG1 侧 |
| `clk_pl_100m` | `100 MHz` | `external_osc` (`pl_clk0`) | `rst_100_n` | `true` | `u_ctrl_ic`, `u_axi_uartlite`, `u_axi_intc`, `u_diag_axil`, `o_irq` BD 2FF 同步目的域 |
| `clk_tx_125m` | `125 MHz` | `derived_pll` (`clk_wiz_lvds`) | `rst_125_n` | `true` | `u_rgmii_lvds_bridge` TX 路径（白名单原样复用） |
| `clk_rx_125m` | `125 MHz` | `interface_recovered` | `rst_rx_n` | `true` | `u_rgmii_lvds_bridge` RX 路径（白名单原样复用） |

### 2.2 等深 2 级同步复位树与硬核复位纪律
1. **等深 2 级释放（0 Multicycle、0 `BUFGCE`、0 `TIMING-46`）**：
   - `u_hp_rst_tree`（`clk_hp`）：Stage-A `xpm_cdc_sync_rst`（3 级同步、低有效输出）→ Stage-B 单级非 `ASYNC_REG` 寄存 `rst_root_q`（避 `Physopt 32-723`）→
     - `o_rst_hub_root_n`、`o_rst_ch2_root_n` 直接输出 Stage-1 根复位，由 `u_vec_hub` 与 `u_ch2_tile` 内每个含复位子模块在入口各自打 1 拍 Stage-2 `local_rst_n_q`（`fo <= 400`）；
     - `o_rst_ps_hp_n`、`o_rst_ch2_fifo_n`、`o_rst_cdc0_hp_n`、`o_rst_cdc1_hp_n` 在树内直接打 Stage-2 叶寄存送往平级模块（`u_cdc_ch0` 南侧与 `u_cdc_ch1` 北侧物理独立成叶）；
   - `u_ch0/1_rst_sync`（`clk_mig0/1`）：同构 Stage-A `xpm_cdc_sync_rst` → Stage-B `rst_root_q` → Stage-1 `o_rst_tile_root_n` + Stage-2 `o_rst_mem_n` / `o_rst_cdc_n`；
   - 所有复位树根/叶寄存标注 `(* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no", keep = "true" *)`。
2. **Control-FF / Datapath-FF 彻底拆块与硬核保护**：
   - 仅 FSM、valid 标志、FIFO 指针接同步 `local_rst_n_q`；数据通路、流水级、侧带元数据置于无复位 `always_ff` 块；
   - 带业务清零（`fa_init`、`acc_clr`、`sos_clr`）的无复位寄存必须双标 `(* direct_reset = "no", extract_reset = "no" *)`；
   - 全部 `DSP48E2`、`RAMB36E2`、`RAMB18E2`、`URAM288` `RST*` 脚直绑 `1'b0`（DSP 清零走 `OPMODE[6:4]=3'b000`）。

### 2.3 跨时钟域清单（0 未规划 CDC）
- `u_cdc_ch0`（`clk_hp` ↔ `clk_mig0`）与 `u_cdc_ch1`（`clk_hp` ↔ `clk_mig1`）：
  - `act_bcast` / `res_up`：`512×133b` block `xpm_fifo_async`（`READ_MODE="fwft"`, `MEMORY_TYPE="block"`, 读口增 1 级无复位输出切片寄存，每通道 `2+2=4` BRAM，全片 `8.0` BRAM）；
  - `cmd`（`128b` 4-beat 串行化 `472b`）/ `evt`（`64b` 3-beat 串行化 `186b`）：`16`-deep distributed `xpm_fifo_async`（0 BRAM）。
- `o_irq`（`clk_hp` → `clk_pl_100m`）：`airtllm_3ch_bd_v.v` 内 2FF `(* ASYNC_REG = "TRUE" *)` 同步器。
- `i_rst_hp_n`（PS `pl_resetn0` → `clk_hp`）：`u_hp_rst_tree` 内 `xpm_cdc_sync_rst`。

---

## 3. 冻结 ABI、CSR 寄存器表与存储/数据布局（与 `airtllm_pkg.sv` 100% 同步）

### 3.1 统一 AXI4-Lite CSR 映射（基址 `0xA000_0000`）

| 偏移地址 | 寄存器名 | 读写 | 位域说明 |
| :--- | :--- | :---: | :--- |
| `0x0000` | `CSR_ADDR_VERSION` | RO | `32'hA303_0001` (`airtllm_v3` v3.0.1) |
| `0x0004` | `CSR_ADDR_CTRL` | RW | `[0]=start(W1P)`, `[1]=soft_rst(W1P)`, `[2]=irq_en`, `[3]=irq_clr(W1P)`, `[4]=perf_clr(W1P)`, `[5]=spec_rollback(W1P)` |
| `0x0008` | `CSR_ADDR_STATUS` | RO | `[0]=busy`, `[1]=done`, `[2]=err_sticky`, `[3]=irq_level`, `[7:4]=dbg_seq_state_q`（隔离打拍），`[15:8]=err_code`, `[31:16]=cur_desc_idx` |
| `0x000C` | `CSR_ADDR_DESC_CFG` | RW | `[15:0]=desc_start_idx`, `[31:16]=desc_count` |
| `0x0010` | `CSR_ADDR_STEP_TOK_ID` | RW | `[31:0]=tok_id`（每步覆盖） |
| `0x0014` | `CSR_ADDR_STEP_POS` | RW | `[15:0]=pos[15:0]`, `[31:16]=kv_len[15:0]`（与 `0x0078` 拼成 20-bit 全长位置/KV 长度） |
| `0x0018` | `CSR_ADDR_STEP_BATCH` | RW | `[7:0]=batch_m(1..64)`, `[15:8]=act_fmt_default`, `[16]=is_prefill`, `[17]=is_lfm25`, `[18]=use_nvfp4_lmh` |
| `0x001C` | `CSR_ADDR_RMS_EPS` | RW | FP32 `rms_eps`（默认 `32'h3586_37BD` = `1e-6`） |
| `0x0020/24` | `CSR_ADDR_EMB_BASE_LO/HI` | RW | 40-bit PS-DDR4 Embedding 基址 |
| `0x0028/2C` | `CSR_ADDR_OCM_BASE_LO/HI` | RW | 40-bit OCM 基址（默认 `40'h00_FFFC_0000`，硬件钳位 `< 40'h00_FFFE_A000`） |
| `0x0030/34` | `CSR_ADDR_CH2_BASE_LO/HI` | RW | 40-bit CH2 PS-DDR4 物理重定位基址（`16 KiB` 对齐，`{HI[7:0], LO[31:14], 14'd0}`，硬件复位 `40'd0`，面向 ZynqMP `DDR_HIGH 0x08_0000_0000+`）。纯寄存器 `o_ch2_base[39:0]` 端到端连线至 `u_desc_seq`、`u_ps_rd_ctrl` 与 `u_ps_wr_eng`：CH2 Tile 读写（`!iss_is_hub` / `!wr_is_hub`）以及描述符 `base_ch2_beat` 寻址项（`OP_BOOT_WGT_LOAD` 或 `base_ch2_beat!=0` 的 `OP_LOAD_HUB_GAMMA` / `OP_LOAD_QKN_GAMMA` / MoE Bias）零额外周期叠加 `[39:14]`；`base_ch2_beat==0` 的 `csr_dma_src`（`DESC_DDR`/`GAMMA_DDR`）、`EMB_BASE` 与 `OCM_BASE` 保持绝对 40-bit 物理地址直通 |
| `0x0038/3C` | `CSR_ADDR_DESC_DDR_LO/HI` | RW | Boot DMA 装入 4-BRAM 描述符表基址 + `[23:8]=boot_desc_cnt` + `[31]=load_go(W1P)` |
| `0x0040/44` | `CSR_ADDR_LMH_SPLIT_LO/HI` | RW | `LO`: `[15:0]=ch0_n_cols, [31:16]=ch1_n_cols`; `HI`: `[15:0]=ch2_n_cols`（32 对齐覆盖） |
| `0x0048` | `CSR_ADDR_VOCAB_SIZE` | RW | `[17:0]=vocab_size`（越界列强置 `32'hFF80_0000 -inf`） |
| `0x004C` | `CSR_ADDR_WDT_LIMIT` | RW | 看门狗周期阈值（默认 `32'h0200_0000`） |
| `0x0050..64` | `CSR_ADDR_PERF_*` | RO | `CYC_LO/HI`, `DSP_ACT`, `DMA_STALL`, `CH2_WAIT`, `NQ_CYC` |
| `0x0068` | `CSR_ADDR_ERR_DETAIL` | RO | `[7:0]=err_src`, `[15:8]=ch0_err`, `[23:16]=ch1_err`, `[31:24]=ch2_err` |
| `0x006C` | `CSR_ADDR_HW_CAPS` | RO | `32'h1018_4020` (`N_COLS=16, N_DSP=24, MAX_BATCH=64, WBUF_SLOTS=32`) |
| `0x0070/74` | `CSR_ADDR_GAMMA_DDR_LO/HI` | RW | Boot DMA 装入 8-URAM 常驻 BF16 `gamma` 表基址 + `[23:8]=beats_128b` + `[31]=load_go(W1P)` |
| `0x0078` | `CSR_ADDR_STEP_POS_HI` | RW | `[3:0]=pos[19:16]`, `[19:16]=kv_len[19:16]`（硬件复位 `32'd0`，跨 `soft_rst` 保持；与 `0x0014` 组成 20-bit 1M Token 寻址） |
| `0x007C` | `CSR_ADDR_KV_HEAD_STRIDE` | RW | `[31:0]=kv_head_stride_beats`（64B 拍计、16 KiB Mode-A 对齐 = `256` 整数倍；硬件复位 `32'd0`，跨 `soft_rst` 保持；`0` 回退 8K 硬件默认 `41,216` [`D=128`] / `20,736` [`D=64`]；参考值：Qwen3-64K = `327,936`，LFM2.5-256K = `655,616`） |
| `0x0080..FC` | `CSR_ADDR_TOPK_BASE..END` | RO | Global TopK-16 镜像读回：`0x80+8*i = score_fp32`, `0x84+8*i = vocab_id_u32` |
| `0x4000..7FFC` | `CSR_ADDR_DESC_RAM_*` | RW | 4-BRAM 常驻 256b 宏描述符 RAM 直接读写窗口（最多 512 条 × 32B） |

### 3.2 256-bit 宏描述符 ABI（`airtllm_desc_t`，8 × 32-bit Words）

| Word | 位区间 | 字段布局（LSB 到 MSB） |
| :---: | :---: | :--- |
| **W0** | `[31:0]` | `[4:0]=opcode`, `[6:5]=wgt_fmt`, `[8:7]=act_fmt`, `[10:9]=hub_reduce_mode`, `[13:11]=ch_mask`, `[14]=flag_res_add`, `[15]=flag_direct_stream`, `[16]=flag_qkn_en`, `[17]=flag_rope_en`, `[18]=flag_prefetch_hint`, `[19]=flag_push_ocm`, `[20]=flag_last_desc`, `[21]=flag_kv_write_en`, `[22]=flag_moe_asym_split`, `[23]=flag_use_csr_step`, `[29:24]=layer_idx`, `[31:30]=gamma_sub_idx` |
| **W1** | `[63:32]` | `[47:32]=dim_k`, `[63:48]=dim_n_ch0` |
| **W2** | `[95:64]` | `[79:64]=dim_n_ch1`, `[95:80]=dim_n_ch2` |
| **W3** | `[127:96]` | `base_ch0_beat[31:0]`（64B 拍索引） |
| **W4** | `[159:128]` | `base_ch1_beat[31:0]`（64B 拍索引） |
| **W5** | `[191:160]` | `base_ch2_beat[31:0]`（相对 `CSR_ADDR_CH2_BASE` 的 64B 拍偏移：CH2 PS Mode A 权重/KV，以及 `OP_BOOT_WGT_LOAD` / 非零 `OP_LOAD_HUB_GAMMA` / `OP_LOAD_QKN_GAMMA` / MoE Bias 源拍址） |
| **W6** | `[223:192]` | `aux_word_lo`（按 `opcode` 精确定义，见下表 §3.2.1） |
| **W7** | `[255:224]` | `aux_word_hi`（按 `opcode` 精确定义，见下表 §3.2.1） |

#### §3.2.1 `aux_word_lo` (W6) / `aux_word_hi` (W7) 按 Opcode 冻结语义表

| Opcode | `aux_word_lo` (W6 `[223:192]`) | `aux_word_hi` (W7 `[255:224]`) |
| :--- | :--- | :--- |
| `OP_BOOT_WGT_LOAD` | `boot_total_beats_64b[31:0]`（双通道方案 A 灌入总 64B 拍数，CH0/CH1 交替 128b 流） | `{16'h0, boot_dst_ch_mask[15:0]}`（`[0]=CH0, [1]=CH1`，默认 `16'h0003` 双通道并行） |
| `OP_LOAD_HUB_GAMMA` | `gamma_total_beats_128b[31:0]`（PS Mode C 装入 8-URAM 的 128b 拍数，每拍 `8×BF16`；当 `flag_moe_asym_split=1` 时复用为按层装入 32×FP32 MoE `exp_bias` 拍数，默认 `8` 拍） | `{16'h0, gamma_dst_slot_base[15:0]}`（起始 `gamma` 槽位索引 `0..63`；当 `flag_moe_asym_split=1` 时走 `HUB_AUX_BIAS` / `MOE_CMD_LOAD_BIAS`，40b 字节源址 `CH2_BASE + {2'd0, base_ch2_beat, 6'd0}`） |
| `OP_LOAD_QKN_GAMMA` | `qkn_total_beats_128b[31:0]`（广播至 3 Tile 4-BRAM 的 128b 拍数，`28L=14 KiB=896 beats`） | `{16'h0, qkn_dst_layer_base[15:0]}`（起始层号 `0..27`） |
| `OP_EMB_LOOKUP` | `emb_stride_beats_128b[31:0]`（单 token Embedding 长度，以 128b 拍计：`H*2/16` BF16 或 `H*4/16` FP32） | `{16'h0, emb_is_bf16[0], 15'h0}`（`bit[15]=1` 表示 BF16 Embedding 零成本扩 FP32） |
| `OP_RMSNORM_QUANT` | `thresh_l1_fp32[31:0]`（`MIXED_A4A8` L1 量化阈值；`PURE_A8` 填 `32'h0`） | `{16'h0, gamma_slot_id[7:0], batch_m_override[7:0]}`（`flag_use_csr_step=0` 时使用） |
| `OP_GEMM` | `tscale_fp32[31:0]`（全张量跨 3 通道共享 FP32 `tscale`，在 `u_pf_deq_half` K 末统一乘一次；`W_INT8` 填 `32'h3F80_0000`） | `{prefetch_nxt_kblks[15:0], ch2_dim_k_override[15:0]}`（`flag_moe_asym_split=1` 且低 `16b != 0` 时覆盖 CH2 `dim_k`，如 `W_o` CH2 `K=512`；高 `16b` 保留 `prefetch_kblks`） |
| `OP_FA2_ATTN` | `airtllm_fa2_geom_t`（`{qkn_gamma_slot[6:0], rope_theta_sel[1:0], n_kv_heads_ch2[3:0], n_kv_heads_ch1[3:0], n_kv_heads_ch0[3:0], gqa_ratio[2:0], head_dim_div16[3:0], rsvd[3:0]}`） | `{tscale_qkv_bf16[15:0], kv_base_64k_idx[15:0]}`（`tscale_fp32 = bf16_to_fp32([31:16])`，为 `0` 退回 `FP32_ONE`；64 KiB 对齐 KV 基址 `aux_base_beat = {6'd0, [15:0], 10'd0}` 覆盖 `0..4 GiB`；`W_q/W_k/W_v` 步长由 `u_fa_macro_fsm` 本地按各通道头数精确计算） |
| `OP_FUSED_MLP` | `wdown_base_delta_beat[31:0]`（**填 `0` 时由 `u_fu_ctrl` 本地按 `wgt_base + mlp_num_nblks * mlp_pair_stride` 精确推导，自动适配 CH0/1/2 非对称 `dim_n`**；非 `0` 时作单元测试覆盖偏移） | `{tscale_wdown_bf16[15:0], tscale_wgu_bf16[15:0]}`（全张量跨 3 通道共享 BF16 对齐 `tscale`，零扩展 `{bf16, 16'h0}`） |
| `OP_FUSED_SHORTCONV` | `sc_state_base_beat[31:0]`（ShortConv `k=3` 2-tap 状态在 DDR 中的 64B 拍基址） | `{tscale_out_bf16[15:0], tscale_in_bf16[15:0]}`（输入/输出投影 `tscale`；`u_desc_seq` 下发每通道 `fa2_or_sc_cfg = {7'd0, (eff_pos==20'd0), dim_n_chX[10:3], dim_n_chX}` 与 `prefetch_base_beat=0`，20-bit 判零保证 `pos=65536` 不误清 ShortConv 状态；`u_fu_ctrl` 本地零 DSP 推导 `W_out_base`） |
| `OP_MOE_LAYER` | `wdown_base_delta_beat[31:0]`（单专家 `W_down` 相对其 `W_g/W_u` 的 64B 拍偏移；专家步长由 `dim_k/dim_n` 计算） | `{tscale_wdown_bf16[15:0], tscale_wgu_bf16[15:0]}`（Router 偏置表地址紧随 `base_ch2_beat` 前置或经 Mode C 预载） |
| `OP_LM_HEAD_TOPK` | `tscale_fp32[31:0]`（`W_INT8 LMH` 填 `32'h3F80_0000`；`NVFP4 LMH` 填真实 FP32 `tscale`） | `{14'h0, vocab_size_override[17:0]}`（为 `0` 时读取 `CSR_ADDR_VOCAB_SIZE`） |
| `OP_OCM_FLUSH` | `ocm_telem_flags[31:0]`（`[0]=write_topk, [1]=write_telem, [2]=write_doorbell`） | `doorbell_magic[31:0]`（写入 `OCM_DBELL_OFFSET` 的 32b 步号/魔数） |

### 3.3 4-Beat `cmd` (`512b`, R03 零外扩满格) 与 3-Beat `evt` (`186b`) 串行帧格式
- **Tile Command (`airtllm_cmd_pkt_t`, `CMD_PAYLOAD_W = 512` → 精确 `4 × 128b` AXI4-Stream，`[471:0]` 逐位兼容)**：
  - Beat 0 `[127:0]`：`{dim_n_offset_div16[15:0], kv_len[15:0], pos[15:0], layer_idx[7:0], batch_m[7:0], dim_n[15:0], dim_k[15:0], cmd_flags[12:0], cmd_seq_tag[7:0], ch_id[1:0], act_fmt[1:0], wgt_fmt[1:0], opcode[4:0]}`
  - Beat 1 `[255:128]`：`{tscale_fp32[31:0], prefetch_base_beat[31:0], aux_base_beat[31:0], wgt_base_beat[31:0]}`
  - Beat 2 `[383:256]`：`{boot_beats_lo[11:0], prefetch_kblks[15:0], vocab_base_id[17:0], vocab_valid_cnt[17:0], rms_eps_fp32[31:0], fa2_or_sc_cfg[31:0]}`
  - Beat 3 (`tlast=1`, `[127:0]` = `[511:384]`)：`{kv_head_stride_beats[31:0] ([511:480]), kv_len_hi[3:0] ([479:476]), pos_hi[3:0] ([475:472]), reserved_cmd[19:0], sub_n_blk_cnt[15:0], row_base_idx[15:0], moe_expert_id[15:0], boot_beats_hi[19:0]}`（复用原 `[511:472]` 40b 零填充位，`0x0078=0`/`0x007C=0` 时 100% 向后等价）
- **Tile Event (`airtllm_evt_pkt_t`, `186b` → `3 × 64b` AXI4-Stream)**：
  - Beat 0 `[63:0]`：`{cyc_total[31:0], tile_dbg_flags[7:0], opcode_done[4:0], err_code[7:0], evt_err, ch_id[1:0], cmd_seq_tag[7:0]}`
  - Beat 1 `[127:64]`：`{cyc_dma_stall[31:0], cyc_dsp_active[31:0]}`
  - Beat 2 (`tlast=1`, `[63:0]`)：`{6'd0, status_ext[9:0], beats_transferred[15:0], cyc_pf_stall[31:0]}`

### 3.4 四大关键内存与量化格式冻结
1. **PS-DDR4 Mode A `16 KiB` 超块页交织与 `CH2_BASE` 重定位**：`hp_addr[k] = base + {2'd0, beat[31:8], k[1:0], beat[7:0], 4'd0}`（`lane = addr[13:12]`）；CH2 Tile 读写由 `u_ps_rd_ctrl` / `u_ps_wr_eng` 零额外周期在高 26 位 `[39:14]` 叠加 16 KiB 对齐 `CH2_BASE`（默认复位 `0`，ZynqMP 实机典型值 `40'h08_0000_0000` `DDR_HIGH`），Hub Mode C 绝对地址与 BL31 保护 OCM 写入直通不叠加；单笔突发 `burst = min3(rem_beats, 64, 256 - beat[7:0])`，`ARLEN <= 63`，信用守恒 `res_beats + burst <= 512`。
2. **DirectPackMode=1 权重与 Scale 槽布局（32 槽满用 `512×64b` SDP，零旧 `.pack` 兼容）**：
   - 权重拍交替直写低 8 DSP 列 (`cols 0..7`) / 高 8 DSP 列 (`cols 8..15`)，每拍 `512b = 8 × 64b` 零 MUX 散写进 16 颗 `512×64b SDP RAMB36E2`（每槽 `16 words × 64b/col = 32 beats × 64B`）：
     - **`WGT_FMT_NVFP4`**：每 DSP 列打包 **2 个输出列**（每 `n_blk = 32` 输出列）：`32` 权重拍（`32 cols × 128 K × 4b = 2,048 B`）+ **`4` Scale 拍**（`2 output cols × 8 K-groups × 8b UE4M3 = 128b = 4 × 32b` 写入每列 `128×32b wsc_ram`，交替 2 拍低 8 列 / 2 拍高 8 列）= **`36 × 64B / slot`**（`DP_SLOT_BEATS_NVFP4 = 36`）；
     - **`WGT_FMT_W_INT8`**：每 DSP 列承载 **1 个输出列**（每 `n_blk = 16` 输出列）：`32` 权重拍（`16 cols × 128 K × 8b = 2,048 B`）+ **每个 `n_blk` 的 `kb0` 附带 `1` 拍 Per-Channel FP32 Scale**（`16 cols × 32b = 512b = 1 × 64B`，`DP_WSC_BEATS_WINT8_KB0 = 1`，直写每列 `128×32b wsc_ram` 槽字 0）；
   - `W_g/W_u` 在 Fused MLP 中按 `n_blk`（NVFP4 为 32 列、W_INT8 为 16 列）交替排布（先 `W_g[n]` 后 `W_u[n]`）。
3. **Page-8 BFP9 (`SoA 1+4`) + 32 槽 BF16 尾环 KV Cache**：
   - 每 `32` 组 BFP9（每组 8 维有符号 9b 尾数 + 共享 8b IEEE 指数 `emax`）占 `5 × 64B`：
     - **Beat 0 (`512b`) Header**：`32 × 16b`，`entry[g] = {mant_msb[7:0], emax[7:0]}`；
     - **Beats 1..4 (`4 × 512b`) Payload**：Beat `1+(g>>3)` 偏移 `(g&7)*64` 存 `8 × 8b` 尾数低位 `mant_lo[7:0]`，`mant9[i] = {mant_msb[i], mant_lo[i]}`；
   - `D=128`：`K_page8 = 20×64B` + `VT_page8 = 20×64B` = `40×64B/head/8tok`；`D=64`：`10+10 = 20×64B`；`VT_page8` 始终按整页 8 token 求 `emax`，因果掩码仅在 Softmax 置 `P=0`；
   - 32 槽活跃尾环按 `pos[4:0]` 存原始 BF16（`D=128`: `4×64B` K + `4×64B` V），`pos[2:0]==3'd7` 时刷页进历史 Page-8；
   - **软件可配长上下文与 F002 `4 GiB/ch` DDR4 容量规划（R03，20-bit = 最高 1M Token 寻址）**：

     | 档位 / 模型 | `D` | `CSR 0x007C` `kv_head_stride_beats`（16 KiB 对齐） | 单头容量（3 头/层） | 全层 KV 占用 / 通道 | F002 `4 GiB/ch` 总计（权重 + KV） |
     | :--- | :---: | :---: | :---: | :---: | :---: |
     | 默认 8K 兜底（`0x007C=0`） | `128` / `64` | `41,216` / `20,736` (`1024` 页 = `8,192+32` tok) | `2.52 MiB` (`8 MiB/L`) / `1.27 MiB` (`4 MiB/L`) | `224 MiB` (28L) / `24 MiB` (6L) | 充足裕量 |
     | **Qwen3-0.6B 64K** | `128` | **`327,936`** (`1281×256`, `8192` 页) | `20.02 MiB` (`60.06 MiB/L`, `0x03C1×64K`) | **`1.64 GiB/ch`** (28L) | `~1.79 GiB/ch` (`< 4 GiB`) |
     | **LFM2.5-8B 256K** | `64` | **`655,616`** (`2561×256`, `32768` 页) | `40.02 MiB` (`120.06 MiB/L`, `0x0781×64K`) | **`720 MiB/ch`** (6 AttnL) | **`720 MiB KV + 1.63 GiB wgt = 2.33 GiB/ch`** (`< 4 GiB`) |
4. **OCM 安全写窗与 `0-ULP` 数学查找表及 `1/x` 冻结口径**：
   - OCM 合法写区间硬钳位 `[0x00_FFFC_0000, 0x00_FFFE_A000)`（`168 KiB`），越界立刻进 `S_ERR` 并保护 EL3 BL31；
   - `INV_K_LUT[0:63]`（索引 `dim_k[12:6] - 1`）、`EXP2_C0/C1/C2_LUT[0:127]`（2 阶泰勒 Horner `c0 + df*(c1 + df*c2)`）、`RSQRT_SEED_LUT[0:127]`（索引 `{exp_unbiased[0], mant[22:17]}` + 2 步 NR：`yy = mul(y,y); prod = mul(half_x, yy); diff = add(1.5, -prod); y = mul(y, diff)`）与 `NVFP4_MAG_2X_LUT[0:7]` 均在 `airtllm_pkg.sv` 逐位冻结；
   - **所有正数倒数 `1/x`（FA-2 Softmax `1/l`、SwiGLU/Sigmoid `1/(1+exp(-x))`、MoE Router `1/sum_top4`）统一冻结为复用 2 步 NR `rsqrt` 平方**：`r = rsqrt_nr2(x); rcp = fp32_mul(r, r)`（`MATH_OP_RCP`，零额外 ROM，最大误差 `<= 4 ULP`，RTL 与 `airtllm_v3_golden.py` 严格逐位 `0-ULP` 一致）。

### 3.5 Tile 内部逐位互连 ABI 冻结（`w2a` / `w2b` / `w2c` / `w2d` / `w0-golden` 统一口径）

1. **64-bit 节拍控制字（`i_wbuf_ctrl_word`, `i_act_ctrl_word`, `i_pf_ctrl_word`，`valid=1` 拍有效）**：
   - **`i_wbuf_ctrl_word[63:0]`**：`[0]=op_start, [1]=beat_fire, [2]=w8_mode, [3]=subcol_pass, [4]=grp_start, [5]=grp_last, [6]=k_last, [7]=kb_is_zero, [8]=prefetch_hint_en, [9]=sw_soft_rst, [12:10]=band_en, [16:13]=k_beat_in_slot(0..15), [21:17]=rd_slot_idx(0..31), [37:22]=total_k_blks, [53:38]=total_n_blks, [63:54]=prefetch_quota_slots`。
   - **`i_act_ctrl_word[63:0]`**：`[0]=op_start, [1]=beat_fire, [2]=clear_act_rows, [3]=use_scratch_rows, [4]=w8_mode, [5]=sw_soft_rst, [8:6]=band_en, [14:9]=row_base(0..42), [27:15]=k_beat_abs(13b), [39:28]=dim_k_div16, [47:40]=batch_m, [63:48]=0`。
   - **`i_pf_ctrl_word[63:0]`（非重叠头 `[3:0]`）**：
     - 静态配置拍 0（`[0]=op_start=1, [1]=beat_fire=0, [2]=cfg_phase=0`）：`[3]=sw_soft_rst, [4]=w8_mode, [6:5]=drain_mode(0=ROW_BUF_STORE,1=DIRECT_STREAM,2=LMH_TOPK16,3=FA2_2TO1_PASS), [7]=rmw_acc_en, [10:8]=band_en, [16:11]=row_base(0..42), [28:17]=total_n_blks(12b), [29]=row_drain_en(0=仅存row_buf静默,1=末n_blk自动排空), [30]=row_drain_now(独立排空脉冲), [31]=res_is_moe_gate(1=TUSER_MOE_GATE,0=TUSER_RES_FP32), [63:32]=tscale_fp32`；
     - 静态配置拍 1（`[0]=op_start=1, [1]=beat_fire=0, [2]=cfg_phase=1`）：`[3]=sw_soft_rst, [21:4]=vocab_base_id[17:0], [39:22]=vocab_valid_cnt[17:0], [55:40]=n_blk_idx[15:0], [63:56]=batch_m[7:0]`；
     - 节拍运行拍（`[0]=op_start=0, [1]=beat_fire=1`）：`[2]=w8_mode, [3]=subcol_pass, [4]=grp_last, [5]=k_last, [7:6]=drain_mode, [8]=rmw_acc_en, [9]=sw_soft_rst, [12:10]=band_en, [18:13]=row_base, [34:19]=n_blk_idx[15:0], [63:35]=0`；
   - **`airtllm_cmd_pkt_t.cmd_flags[12:0]`**：`[0]=direct_stream, [1]=qkn_en, [2]=rope_en, [3]=kv_write_en, [4]=prefetch_hint, [5]=lmh_topk, [6]=boot_load, [7]=is_moe, [8]=is_prefill, [9]=clear_act_rows, [10]=rmw_acc`（在 `OP_FA2_ATTN` 中兼作 **`skip_qkv_gemm`**，`0`=正常跑 Q/K/V 子 GEMM，`1`=单元测试跳过），`[11]=sw_soft_rst, [12]=res_add`（在 `OP_FA2_ATTN` 中兼作 **`attn_local_quant_en`**：`1`=经空闲 `u_fused_mlp.u_fu_quant_wr` 将 `m_axis_fa_out` 本地 `PURE_A8` 量化回写 `u_act_ram` 行 `0..M-1` (`is_scratch=0`) 供 `W_o` 直读，`0`=直通 `u_post_fuse.s_axis_fa_in`）。
   - **统一 4-Beat `96b` 子命令包（`gemm_cmd`, `fa2_cmd`, `fused_cmd`, `fa2_sub_req`, `fu_sub_req`，`[95:94]=beat_idx 0..3`）**：
     - Beat 0：`[4:0]=opcode, [6:5]=wgt_fmt, [8:7]=act_fmt, [21:9]=cmd_flags, [37:22]=dim_k, [53:38]=dim_n, [61:54]=batch_m, [69:62]=layer_idx, [85:70]=pos, [93:86]=row_base_idx`；
     - Beat 1：`[31:0]=wgt_base_beat, [63:32]=aux_base_beat, [79:64]=kv_len, [93:80]=sub_n_blk_cnt[13:0]`；
     - Beat 2：`[31:0]=tscale_fp32, [63:32]=fa2_or_sc_cfg, [67:64]=pos_hi[3:0] (原子锁存), [71:68]=kv_len_hi[3:0], [93:72]=0`；
     - Beat 3（GEMM/LMH）：`[31:0]=prefetch_base_beat, [49:32]=vocab_base_id, [67:50]=vocab_valid_cnt, [83:68]=prefetch_kblks, [85:84]=drain_mode, [86]=use_scratch_rows, [87]=rmw_acc_en`；Beat 3（FA2/KV）：`[31:0]=rms_eps_fp32, [63:32]=kv_head_stride_beats[31:0], [79:64]=prefetch_kblks`（`OP_FUSED_MLP/SHORTCONV` `[63:32]` 保持 `prefetch_base_beat`）。
   - **`u_pf_row_buf` 寻址与读延迟**：`addr[12:0] = {row_slot[2:0], pair_idx[9:0]}`（`64b = 2×FP32`，`[31:0]=偶`, `[63:32]=奇`，6 行 × 2048 FP32），`DOA_REG=1` 固定 **2 拍读延迟**（`rd_en @ T -> rd_valid @ T+2`）。
   - **Fused MLP / ShortConv / NVFP4 共享 `tscale` 布局与 64B 拍址**：`*_base_beat` 与 `boot_beats` 统一以 **64B (`512b`) 拍** 计（`byte_addr={2'd0, base_beat, 6'd0}`）；`o_mem_wr_len` 为 **1-based** 512b 拍数（`o_sc_wr_len` 为 1-based 128b 拍数）；**所有 NVFP4 权重张量（联合 `[Wq,Wk,Wv]`、联合 `[Wg,Wu]`、`W_down`、`W_o`）在 Golden 与 Packer 中均按全张量跨 3 通道统一求单一共享 `tscale`**（16b 槽位作 BF16 对齐）；`OP_FUSED_MLP` 中 `W_g/W_u` 按 `n_blk` 交替排布于 `wgt_base_beat`，`aux_base_beat==0` 时 `W_down` 由 `u_fu_ctrl` 本地零 DSP 迭代 `auto_wgt_base_q` 按 `wgt_base + mlp_num_nblks * mlp_pair_stride` 计算（非零保留覆盖）；`OP_FUSED_SHORTCONV` 严格按 `bx=B*x -> conv_out=((s0*w0)+(s1*w1))+(bx*w2) -> y=C*conv_out -> new_state=[s1, bx]`，DDR 状态 `[s0, s1]` 与紧随 `conv_w [w0, w1, w2]` 均以 `4×FP32 / 128b` 拍存储于 `aux_base_beat`，`prefetch_base_beat==0` 时由 `u_fu_ctrl` 复用零 DSP `auto_wgt_base_q` 自动推导 `W_out_base = wgt_base + sc_in_nblks * beats_per_nb`（非零保留 `wgt_base_beat + prefetch_base_beat` 覆盖），且 `cmd_dim_n_q == sc_h_tile` 时 `sc_out_dim_n = cmd_dim_k_q`。
2. **DirectPackMode=1 逐拍/逐字布局（与 `airtllm_v3_golden.py` / `pack_airtllm_v3.py` 100% 同源）与 `o_wscale_bus[767:0]`**：
   - 权重 `32` 拍/槽（`step = 0..15`，`k_grp = step[3:1]`，`half = step[0]`，BRAM 地址 `{slot[4:0], step[3:0]}`；拍 `2*step+0` 写低 8 DSP 列 `0..7`，拍 `2*step+1` 写高 8 DSP 列 `8..15`）：
     - **`NVFP4`（`32` 列/`n_blk` = 16 DSP 列 × 2 subcol，`36` 拍/`k_blk`）**：权重拍 `0..31` 中每 `64b` 的第 `i` 字节（`0..7`）为 `{sub1_nib[3:0], sub0_nib[3:0]}`（连续子列映射：`sub0`=输出列 `c` (`0..15`, `pass=0`)，`sub1`=输出列 `16+c` (`16..31`, `pass=1`)，保证 `row_buf` 线性寻址与 `TopK-16` 严格单调递增 `0..7->8..15->16..23->24..31`）；解码 `mag = NVFP4_MAG_2X_LUT[nib[2:0]]`，`w_s8 = nib[3] ? -mag : +mag`（`[-12..+12]`，`0.5×` 已折入 `tscale_fp32`）。紧随 Scale 拍 `32..35`：`grp_half=0..1`（K-grp `0..3`/`4..7`）、`half_idx=0..1`（列 `0..7`/`8..15`），每 `64b` 含 8 字节标准无符号 `UE4M3 (bias=7)` `[g0_s0, g0_s1, g1_s0, g1_s1, g2_s0, g2_s1, g3_s0, g3_s1]` 写入 `wsc_ram` `{slot, grp_half, 1'b0/1'b1}`；读出 `wsc_raddr = {slot, k_grp[2:1]}` 选字节 `{k_grp[0], subcol_pass}` 直接按 `bias=7` 转标准 FP32（不扣减指数）。
     - **`W_INT8`（`16` 列/`n_blk` = 1 列/DSP 列，`kb0` 首拍 `1` 拍 Scale + 每槽 `32` 拍权重）**：`kb==0` 第 0 拍 `dma[32*c +: 32]` 为 Per-Channel `w_scale_fp32[c]` 直写 `wsc_ram[c][{slot, 2'd0}]`；其后 32 拍权重（`kb>0` 直接 32 拍），每 `64b` 为 `8×INT8`（偶 `step`=lo-8 `acc_sub[0]`，奇 `step`=hi-8 `acc_sub[1]`）。
   - **`o_wscale_bus[767:0]` (`16 × 48b`)**：每列 `[31:0]=wscale_fp32`（NVFP4 为标准 `UE4M3 bias=7` 解码 FP32，W_INT8 为 Per-Channel FP32），`[39:32]={k_grp[3:0], k_last, grp_last, subcol_pass, w8_mode}`，`[47:40]=0`。
3. **DSP48E2 精确 `t0+13` 流水与级联 `OPMODE`**：
   - `u_act_qbank`（BRAM 1c + 每 Bank `4:1` 本地 FF 1c + 外层 `6:1` & `FG=4` FF 1c = 3c）与 `u_wbuf_replay`（`u_wb_ctrl FG=4` 读址 FF 1c + BRAM 1c + `u_wb_dec` FF 1c = 3c）均在 **`t0+3`** 寄存送到 DSP stage 0；`DSP48E2` 配置 **`AREG=0, DREG=0, ADREG=1, BREG=1, MREG=1, PREG=1`**（外部全寄存驱动，`t0+3 -> AD/B t0+4 -> M t0+5 -> P t0+6`）；stage `s=1..7` 借 `u_act_skew_tree` / `u_wb_dec` 本地 `s` 拍斜坡与 `PCIN->PCOUT` 级联，stage 7 精确在 **`t0+13`** 输出 `P` 至 `u_post_fuse`（`u_act_scale_bank` 本地 `SRL16E` 延时至 `t0+10` 读、`u_wbuf_slot_bram` 延时至 `t0+12` 读 `wsc_ram`、`u_post_fuse` 延时 13 拍捕获，全线 `<= 2` LUT 级 @ `300.12M`）！
   - `opmode_z_vec[s*3 +: 3]` 编码 `{w_acc_p, z_use_pcin, m_en}`：`s=0` `W=0, Z=0`；`s=1..6` `W=0, Z=PCIN`；`s=7` 在 `NVFP4 && half==1` 时置 `W=P, Z=PCIN`（单拍 4 输入 ALU 完成 `P_prev + PCIN + M` = 完整 16 元素和），其余置 `W=0, Z=PCIN`（8 元素和）。
   - **32 槽环弹出与 `W_INT8` `kb0` Scale 锁存**：`o_wbuf_slot_ready = (wr_ptr_q != rd_ptr_q)`（写完整槽 36 拍或 32/+1 拍后递增 `wr_ptr_q`）；每完成一个 `K_BLK=128` 槽即弹出 `rd_ptr_q`（`beat_fire && (k_beat_in_slot == 4'd15) && (w8_mode || subcol_pass)`）；`W_INT8` 在 `kb_is_zero` 读出该 `n_blk` 的 `16×32b` Per-Channel FP32 Scale 后锁存至无复位寄存器 `w8_ch_scale_q[0:15]` 供后续 `kb > 0` 槽复用（免疫任意 `dim_k` 环回覆盖）。
4. **`airtllm_act_ram` 133b 流布局、`o_ascale_bus[95:0]` 与 `bf16` 寻址**：
   - `TUSER_ACT_META`：`[7:0]=row_idx, [23:8]=dim_k`（本次写入切片元素数）, `[25:24]=act_fmt, [26]=is_scratch, [27]=has_a4_mask`, **`[35:28]=k_grp_base[7:0]`（R06 分块写起始 K-group 偏移，须为 8 的整数倍，默认 `0` 向后兼容）**, **`[51:36]=total_dim_k[15:0]`（R06 整行总维数，非 0 时优先用于判定 `scratch_wide_k_q = (total_dim_k > 2048)`，默认 `0` 回退 `dim_k`）**（仅 `MIXED_A4A8` 紧随 `ceil(dim_k_div16/128)` 拍 `tuser=TUSER_ACT_META` 的 `128b a4_mask`）；`TUSER_ACT_SCALES`：`8×BF16/拍`；`TUSER_ACT_A8_DATA`：`16×INT8/拍`；`TUSER_ACT_A4_DATA`：统一 **1 组/拍**（`16×signed INT4 [-7..+7]` 置低 `64b [63:0]`、`[127:64]=0`，写进 `qbank` 符号扩 8b，Scale 为精确 `amax/7.0`，消除 `MIXED_A4A8` 奇偶拼包冲突）；`TUSER_ACT_BF16_META`：`[3:0]=row_slot, [19:4]=dim_k`；`TUSER_ACT_BF16_DATA`：`8×BF16/拍`。
   - **Scratch 行物理映射**：`is_scratch=1` / `use_scratch_rows=1` 时，`META.row_idx` / `row_base` 保持逻辑 `0..5`，由 `u_act_ram` 内部统一加偏置 **`+ 6'd42`** 映射至物理行 `42..47`。
   - `o_ascale_bus[95:0]`：`{b2_r1, b2_r0, b1_r1, b1_r0, b0_r1, b0_r0}`（6×16b BF16，`t0+10` 读 -> `t0+13` 到达）。
   - `u_act_bf16_buf` 寻址：`addr[11:0] = {row_slot[3:0], beat_in_row[7:0]}`（`8×BF16/拍`，16 行 × 128 拍/行 = 2,048×128b = `8.0 RAMB36E2`，`DOA_REG=1` 固定 **2 拍读延迟** `rd_en @ T -> rd_valid @ T+2`）。

---

## 4. 全片子系统微架构、模块层次与 FSM 清单

### 4.1 存储前端与 CDC 子系统（Wave 1，总计 `22.0 BRAM`）
- **`airtllm_pl_mig_ch`（×2，`0 BRAM`，`clk_mig0/1`）**：3 个独立并行微机（3 态 AR + 3 态 AW/W + 2 态 4-entry 统一地址域 RAW/WAR CAM；逻辑视图对应 5 态 `pl_mig_hazard_fsm`: `IDLE/HAZ_CHK/WAIT_HAZ/ISSUE/ERR`）；先按 4 KiB 预寄存切分突发，再行 `addr[15]<->addr[12]` 交织；2-entry FWFT 读环 + `rready` 反压；方案 A 写突发 `AWLEN=min(16,rem)-1`；输出 `o_wr_done`。
- **`airtllm_ps_hp_ch`（×1，`10.0 BRAM`，`clk_hp`，5 子模块）**：
  - `airtllm_ps_rd_ctrl`：双微机分离（4 态 `fsm_ps_rd_issue`: `ISSUE_IDLE/ISSUE_CMD/WAIT_CREDIT/ISSUE_ERR` → 8-entry `issue_fifo` → 4 态 `fsm_ps_rd_drain`: `DRAIN_IDLE/WAIT_ALIGN/POP_512_STREAM/DRAIN_ERR`），保住 `8-OS` 满速 Mode A；`m_hub_rd_ret` 锁定 `256b`（方案 A `2×128b/cyc`，Mode C 低 `128b` 零齿轮箱）；
  - `airtllm_ps_rd_lanes`：1 个 3 态 `ar_16k_splitter`（`lane=addr[13:12]`，对 `need_fence` 在 `s_wr_fence` 高时队首阻塞，严禁 AR 重排）+ 4 个同构 3 态 `gen_hp_lane[0..3]` + `ARID=1` Mode C 分流至 `64×128b` LUTRAM FIFO `m_modec_ret`；
  - `airtllm_ps_rd_bram_bank`：纯无复位 `8.0 BRAM`（`4 × 512×128b SDP RAMB36E2`，`RSTRAM/RSTREG=1'b0`）；
  - `airtllm_ps_wr_eng`（`2.0 BRAM`，6 态 `ps_wr_hp0_fsm`: `IDLE/WAIT_FILL/STREAM_W/WAIT_BRESP/DOORBELL/ERR`）：`512→128b` 4:1，CH2 KV 拆 4 笔 Mode A 子页写且**全部 4 笔 `AWCACHE=4'b0010`**，全程拉高 `o_wr_fence` 直至 `wr_os_cnt==0` 再脉冲 `o_ch2_wr_done`；强制 `ocm_addr_is_safe()` 硬件钳位；
  - `airtllm_hp0_rw_join`：0-LUT 纯拼线，合并 HP0 读 (`AR/R`) 与 HP0 写 (`AW/W/B`)。
- **`airtllm_ch_cdc`（×2，`8.0 BRAM`）** 与 **`airtllm_ch2_sync_fifo`（×1，`4.0 BRAM`）** + 复位树 `airtllm_hp_rst_tree` / `airtllm_mig_rst_sync`。

### 4.2 100% 同构 16-Col 计算核 `airtllm_compute_tile`（Wave 2，×3 实例）

`airtllm_compute_tile` 包含 **10 个一级子模块**（`55` 条内部连线）：
1. **`airtllm_tile_cmd_fsm`**（7 态 `one_hot`: `IDLE/CMD_RX_4B/WAIT_GEMM/WAIT_FA2_OR_FU/WAIT_BOOT_WT/EVT_TX_3B/CMD_ERR`）：解 4-beat `512b` `s_cmd`（`cmd_beat3_q[127:0]` 满拍捕获 `pos_hi`/`kv_len_hi`/`kv_head_stride_beats`）、发 3-beat `m_evt`、管理 `s_mem_wr_done` 屏障（`OP_FA2_ATTN` 20-bit `fa2_chunk_pos_q` 按 6 行切片并通过原子锁存 `sub_b2_pos_hi_q` 免疫 `65535->65536` 跨切片回绕，在 `cmd_flags[12]=1` 时武装 `u_fused_mlp` 本地 `PURE_A8` 量化；`exec_sub_rollover` 门控于 `exec_sub_barrier_ok = i_mem_wr_idle && (wr_bvalid_seen_q || i_mem_wr_done_evt[0])` 杜绝跨切片 AXI4 RAW；**`OP_GEMM` 的 `flag_direct_stream` (`cmd_flags[0]`) 强制门控于 `&& (cmd_pkt.batch_m == 8'd1)`**，`M > 1` Prefill 自动回退至 RowBuf Auto-Drain `2'd0`，对 `M=1` Decode 0 周期影响），0 根 512b 线；
2. **`airtllm_tile_gemm_sched`**（6 态 `one_hot`: `IDLE/GEOM_PRECALC/SYSTOLIC_K_LOOP/DRAIN_PIPE/DONE_PULSE/GEMM_ERR`）：3:1 仲裁 `tile_cmd | fa2_sub | fu_sub` 消灭重入，发 `m_wbuf_req` 与 beat-0 令牌（`t0+9/11/12` 由接收端本地 `SRL16E` 延时）；**R06-A 零停顿 `II=1` 满速 Prefill**：由于 `u_post_fuse` 升级为 48-lane 点对点 `BFP40` 累加器 + 1 拍乒乓快照，彻底移除 `geom_nvfp4_pause_q = 2*R-2`、`geom_w8_pause_q = 2*R-1` 及 `geom_ktail_pause_q = 6+6*R`（全 `R=1..6` 均置 **`pause = 0`**），释放 `100%` DSP 脉动阵占空比与 `100%` DDR4 权重线速；
3. **`airtllm_tile_mem_mux`**（R05 连续 `4×128-bit` 空间条带切片，纯连线壳 + `u_mem_mux_ctrl` + 4× `airtllm_mem_mux_slice128[0..3]`，0 业务 FSM）：
   - DDR4 `512b` 读回与写口在边界按连续 **`C0=[127:0], C1=[255:128], C2=[383:256], C3=[511:384]`** 直分 4 条独立 `128b` 数据片；
   - `u_mem_mux_ctrl` 负责读 3:1 仲裁、`16×2b dest_tag` FIFO、Boot/ShortConv/FA2-KV 统一 3:1 突发锁定写仲裁与 `o_mem_wr_idle` BVALID 屏障，并输出 **4 份独立 `(* keep = "true" *)` 局部片控制寄存**（扇出降 4×，消除 Placer 8× 克隆）；
   - 每个 `airtllm_mem_mux_slice128[s]` 独占本片 `128b` `rd_ret_q / rd_ret_skid_q`、`pack_hold_q`（按 `sub_cnt == s` 直接写入，**彻底删除 `384b` 横向移位拼接器 `pack_shift_q` 及 `pack_out_data_q[511:0]`**）与 `wr_out_q / wr_skid_q`；其中仅 `s=0` 处理 `128b` `TUSER_QKN_GAMMA` 旁路注入；
   - **全部写口统一为原生 `128b`**：`i_kv_wr_data[127:0]`（来自 `u_fa_kv_writer`）、`i_sc_wr_data[127:0]` 与 `s_axis_act_tdata[127:0]`（Boot）共用 4 片 `128b` 直接拼包，零 `512b` 跨模块写总线、零 `512b` 2:1 写 MUX；
   - 保持静态 1:2 `s_axis_fa_out` 分流（`0 -> u_post_fuse` 零延迟，`1 -> u_fused_mlp` 本地量化）与 `512b/cyc (19.2 GB/s)` 满线速读/写，**0 周期性能损失**；
4. **`airtllm_dsp_bank`**（无 `rst_n` 口，16×`airtllm_dsp_col` × 24 `airtllm_dsp48e2_cell` = 384 DSP/tile，全 `RST*=0`，`OPMODE[6:4]=3'b000` 清零）；
5. **`airtllm_wbuf_replay`**（`16 BRAM/tile`，3 子模块：`airtllm_wbuf_prefetch_ctrl` 内部拆 4 态写 + 4 态读 + `FG=4` 扇出树，支持 `S_WR_WGT`/`S_WR_WSC` 同拍 `ctrl_op_start` 预取交接修复（`eff_total_k/n_blks`/`eff_pf_hint/quota` + `wr_in_prefetch_d` 判据）与 `S_WR_IDLE` 整算子链式预取；`airtllm_wbuf_slot_bram` `16×512×64b SDP` + 每列 `128×32b wsc_ram` 16–32× 复制 `wsc_raddr`；`airtllm_wbuf_col_dec` 32–64× 复制 `d1_w8_q/d1_pass_q/d1_valid_nz_q`）；
6. **`airtllm_act_ram`**（`44 BRAM/tile`，5 子模块：`airtllm_act_ingress` 5 态 `one_hot` `fo<=16`，**拆分独立 `op_wide_k_q`（主行 `0..41`）与 `scratch_wide_k_q`（Scratch 行 `42..47`）并由 `ctrl_use_scratch` 在 `u_ar_qbank` 选择**，杜绝 `LFM2.5` `M=10` `dim_k=2048/2688` 重叠写破坏主行槽位，同时以 **`data_kgrp_is_last && scl_kblk_is_done`** 保护交错尾拍 `TUSER_ACT_SCALES`；`airtllm_act_qbank` 24 BRAM `MaxRows=48` 每 Bank `4:1` 后插本地无复位寄存再 `6:1`；`airtllm_act_scale_bank` 12 BRAM UG573 原生非对称 `512×72b` 写 / `2048×18b` 读 `{a4_flag, bf16}` 织物 `2:1`；`airtllm_act_skew_tree` `0..7 SRL16E` + `FG=4` 无复位；`airtllm_act_bf16_buf` 8 BRAM 16 行含 2:1 `fa2_wr`）；
7. **`airtllm_fp32_stream_pipe`**（R06-A 1 路精简版，`4 BRAM/tile` 常驻 28L BF16 `QKN-gamma`）：删除 R04 冗余第 2 路 Softmax（`airtllm_fp32_fast_stage_l1`，`s_axis_fa2` 回调至 `96b->64b` 1 路），独立 3:1 tag 仲裁器（`<32` FF 接叶复位）共享 `airtllm_fp32_add_p3`/`add_p8`、`airtllm_fp32_mul_p2`、128 项泰勒 `exp2`、2 步 NR `rsqrt`、RoPE；在纯固定长度侧带延时链恢复 `(* srl_style = "srl_reg" *)`（末端保留 FDRE）；全部 FP32 算子入口隔离寄存 + 数据级 0 复位 + `direct_reset="no", extract_reset="no"`；
8. **`airtllm_fa2_pipe`**（**R06-A `F-Compact` `1×` 真流水架构**，保留 R05 `4×128-bit` 空间条带切片与原生 `128b` KV 写总线，释放全片 `~40K LUT / ~58K FF / ~43 BRAM36 / ~240 DSP`，同时保持 Qwen3 5K `~48 tok/s [>=42]`、LFM2.5 5K `~38.2 tok/s`）：
   - `airtllm_fa_macro_fsm`（6 态 `one_hot`，20-bit `cmd_pos_q`/`cmd_kv_len_q`/`cur_q_pos`/`qkv_row_pos_d`，由 Beat 3 锁存 `o_kv_head_stride_q[31:0]` [`0` 回退 8K `41216`/`20736`] 经 `airtllm_fa2_pipe` 纯连线送 `u_fa_kv_prefetch`/`u_fa_kv_writer`；本地按通道头数推导 Q/K/V 权重步长，`skip_qkv_gemm=cmd_flags[10]`）；
   - `airtllm_fa_qkn_rope_eng`（5 态 `one_hot`，256b 直连 `fp32_pipe`；20-bit `q_pos_q` 精确 `mod 2^32` 相位，6 级 `II=1` 1/4 周期泰勒 RoPE，内置 `1e6`/`1e4`/`5e6` 三套 ROM）；
   - `airtllm_fa_kv_writer`（5 态 `one_hot`，R05 原生 `128b` 输出，17-bit 页号 `q_pos_q[19:3]`）与 `airtllm_fa_kv_prefetch`（5 态 `one_hot`，17-bit `n_hist_pages_q`/`tile_idx_q`）；
   - `airtllm_fa2_kv_bfp`（保留 R05 `4×128-bit` 空间条带切片 `u_kv_ctrl` + 4× `airtllm_fa2_kv_slice128[0..3]` + 分布式 LUTRAM `u_kv_unpack_out` + `2× RAMB18` 原生 `128b` `u_kv_tail_flush`，`160b` 2-group/cyc BFP9 K/VT 匹配 `F-Compact 16+16` QK/PV，回收 `-18 RAMB18` 与拆包 FF/MUX）；
   - `airtllm_fa2_qk_dot`（`F-Compact` `16` MAC DSP，`160b` 2-group/cyc BFP9 K 摄入，精简单组累加与紧凑分数输出）；
   - `airtllm_fa2_softmax`（`F-Compact` 1 路在线 Softmax，驱动单路 `96b->64b` `u_fp32_pipe`，删第 2 路 `u_add_l`/`u_mul_l`）；
   - `airtllm_fa2_pv_acc`（`F-Compact` `16` MAC DSP，`160b` 2-group/cyc BFP9 VT 摄入，精简单组 O 累加 RAM）；
9. **`airtllm_post_fuse`**（**R06-A 48-lane (`16 col × 3 band`) 点对点 `1-DSP + BFP40` `II=1` 后融合**，`12 BRAM/tile` [`-24 BRAM36` 全片]，`u_pf_row_buf` 与 `u_pf_drain_topk` 外部接口与行为 100% 保持不变）：
   - `airtllm_pf_bfp_bank` ×2（`lo: cols 0..7`, `hi: cols 8..15`，每半区例化 `24` 颗 `airtllm_pf_lane_bfp` = 全核 `48` 路，**0 跨 band `cap` MUX、0 `acc/tail` BRAM36**）：
     * 单路 `airtllm_pf_lane_bfp` 直连对应 `(col, band)` DSP 输出，偶拍处理 `r0`、奇拍处理 `r1`（精确 `II=1`）；`W_INT8` 在入口做 `k_half=0` 锁存 + `19b` 整数预加 `dot16 = dot8_lo + dot8_hi`（彻底消除 `W_INT8` 双分支尾折叠）；
     * `NVFP4` 提取 `m_a = {1'b1, a_bf16[6:0]}` (`8b`)、`m_w = {1'b1, w_fp32[22:20]}` (`4b`，全部 127 个正 UE4M3 值在 FP32 中低 20 位恒 0 精确无损)，`W_INT8` 取 `m_w = 4'd1, e_w = 8'd127`；计算 `s_m12 = m_a * m_w` (`~20 LUT`)，**1 颗 `DSP48E2` (`MREG=1, PREG=1`)** 完成 `p28 = signed_dot_s19 * unsigned_s_m12` (`|p28| < 2^{27}`)；
     * 3:1 字节预对齐（`<< 4, << 12, << 20` 至 `33b` 有符号 `p_al`，保证非零项 MSB 恒在 `[32:24]` = 至少 `25` 位有效精度 `> FP32 24b`），随后进入 2 级流水 **`41-bit` 有符号 `BFP41` 累加环**（`S4` 指数差+大小交换+粗字节右移 → `S5` 细位右移 0..7 + 41b 加法写回，精确 2 拍反馈环严格满足 `W_INT8` 2 拍周期与 `NVFP4` 4 拍周期，`K<=4096` 零溢出）；
     * `k_last` 当拍将完成槽位写入 4 槽（`NVFP4`）/ 2 槽（`W_INT8`）乒乓快照寄存 `M_snap_q / E_snap_q` 并立即清空累加器供下一 `n_blk` 零气泡启动；
   - `airtllm_pf_drain_deq` ×1（`R19B` 将 `lo`/`hi` 双份反量化器折叠为 **1 套共享 4-lane K 末 `BFP41 -> FP32` + `mul(w8 ? w_scale : tscale)`** [`-24 DSP` 全片]，辅以 `dim_k <= 256` 的 `short_k_guard_q` 防覆盖保护，对 Decode 0.00% 影响、Prefill <= 0.14% 影响，直驱既有 `u_pf_row_buf` 与 `u_pf_drain_topk`）；
   - `airtllm_pf_row_buf`（`12 BRAM36`，原生 `256b/cyc = 8 FP32/cyc` 写、`>2048` 溢出 `row+3`、RMW `add_p8`）与 `airtllm_pf_drain_topk`（6 态排空 + FA-2 2:1 直通 + 2 级 `II=2` TopK-16）保持 100% 兼容不变；
10. **`airtllm_fused_mlp`**（3 一级子模块 + 2 `*_core` 拆分）：`airtllm_fu_ctrl`（互斥 5 态 MLP + 5 态 ShortConv；**R06-A 解锁 `dim_n > 1024` 分块 `n_blk` 多行 Mode-B**：移除 `cmd_dim_n_q <= 16'd1024` 退回单行限制，当 `dim_n > 1024` 且 `chunk_rows > 1` 时将 `W_g+W_u` 按 `<= 32` `n_blk`（`1,024` 列/块）分片执行 `R=6` 满行宽 GEMM + SwiGLU 量化，通过 `TUSER_ACT_META[35:28]=k_grp_base` / `[51:36]=total_dim_k` 写入 `u_act_ram` Scratch 对应列段，末片完成后统一执行 1 次 `R=6` `W_down`，消除 `LFM2.5` Dense MLP `L00/L01` `dim_n=2688` 的 `9×` DDR4 权重重复读取；ShortConv 保持 `sc_max_chunk_rows=3` 锁步）、`airtllm_fu_math_stage`、`airtllm_fu_quant_wr`（增加 `i_qwr_k_grp_base` / `i_qwr_total_dim_k` 写入 `TUSER_ACT_META[51:28]`）。

### 4.3 中央星型向量中枢 `airtllm_vec_hub`（Wave 3，`56/80 URAM` `CH=4+OREG`）

`airtllm_vec_hub` 包含 **7 个一级子模块**（6 个核心功能子系统 + 纯组合汇合胶水 `u_hub_stat_join`，含 7 处 `*_core` 拆分后 `rtl/hub/` 共 29 文件，`44` 条主数据/控制连线）：
1. **`airtllm_hub_csr_axil_reg`**（0 业务 FSM）：独占 `0xA000_0000` AXI4-Lite CSR（含 R03 新增 `0x0078 STEP_POS_HI` 与 `0x007C KV_HEAD_STRIDE`，跨 `soft_rst` 保持）、4.0 BRAM 开机常驻宏描述符 RAM、每步覆盖寄存（内部 **`o_csr_step_bus[295:0]`** 由 `256b` 扩至 `296b` 送入 `u_desc_seq`：`[259:256]=pos_hi, [263:260]=kv_len_hi, [295:264]=kv_head_stride`）、性能计数器、电平保持 `o_irq`（单拍 `err_rise` 防中断风暴，**`soft_clr_hold = wr_ctrl_soft_clr || soft_rst_pulse_q`** 跨 T/T+1 两拍彻底清除 `S_ERR` 恢复时的 `err_sticky_q`/`irq_pending_q` 防重锁）、只读 `u_desc_seq` 独立打拍的 `dbg_state_q`；
2. **`airtllm_desc_seq`**（7 态 `one_hot`: `IDLE/FETCH_DESC/BOOT_LOAD_SCH_A/DISPATCH_3CH/WAIT_BARRIER/WAIT_OCM_DB/SEQ_ERR`）：接收 `i_csr_step_bus[295:0]` 组装 **20-bit `eff_pos`/`eff_kv_len`** 与 `kv_head_stride_beats`（装满 `512b` `airtllm_cmd_pkt_t`，ShortConv 强制 **`eff_pos == 20'd0`** 防 `pos=65536` 误清状态）、内部 4-beat `cmd` / 3-beat `evt` 串并计数器、`TileMaxRows=42` MoE 切片与 **`M > 42` Gate 双切片调度**（`1b moe_gate_c1_q`：Chunk 0 派发 CH0 `OP_GEMM(min(M,42))` + CH1/CH2 `OP_NOP`；若 `M > 42`，Chunk 0 过障后置 `moe_gate_c1_q=1` 并脉冲 `hub_cfg_valid` `{gather_mode=1 [15]=1, moe_cmd=MOE_CMD_GATE_GATH(2'd3) [23:22]=3, ch_mask=3'b001}` 派发 Chunk 1 `M-42` 行）、**`OP_LOAD_HUB_GAMMA` + `flag_moe_asym_split=1` 按层 MoE `exp_bias` Mode-C 加载**（经 `HUB_AUX_BIAS` / `MOE_CMD_LOAD_BIAS` / `PS_DST_BIAS_DESC` 装入 8 拍 `32×FP32` 路由偏置，并通过 `u_hub_stat_join` 汇入的精确末拍握手 `o_seq_moe_evt[30] = bias_valid && bias_ready && bias_last` 判毕，与 PS DDR4 延迟无关）、**`S_BARRIER` 错误快退**（在等待 `i_ar_tlast_idle`/`nq_wait_done` 之前优先检查 `(evt_rcvd_mask_q == armed_ch_mask_q) && (evt_err_mask_q != 3'b000) && cmd_all_drained` 立即转入 `S_ERR` 上报中断）、`u_allreduce tlast` 屏障 + **`i_nq_busy` 完备等待屏障**、双通道方案 A 灌权重、`OP_FUSED_SHORTCONV` 独立通道 `fa2_or_sc_cfg`/`prefetch_base_beat=0` 与广播 `m_hub_cfg (128b)`；
3. **`airtllm_hub_allreduce`**：3 路 `!empty` 锁步 `II=1` FP32 AllReduce + 非锁步 Concat + **3 路已排序队头归并 Global TopK-16**（16 拍，`u32` 全局 ID，同值小 ID 胜）；
4. **`airtllm_hub_xbar`**：接收 `256b` `s_ps_rd_ret`（方案 A `2×128b/cyc` 并行灌 CH0/CH1；Mode C 低 `128b` 零齿轮箱分流 Emb/Gamma/Bias/Desc），在 `gather_mode` / `MOE_CMD_RUN_EXP` 下直接广播 `s_axis_norm_act`，对 `m_act_ch0/1/2` 各自独立加 1 级无复位切片寄存（`3×133 FF`, `keep="true"`）；4 态 `one_hot` OCM 组帧器保持 **粘滞 `topk_stored_q`**（跨连续 `flag_push_ocm -> OP_OCM_FLUSH` 排空不清除，仅在复位/`cfg_soft_clr`/新一轮 `TUSER_RES_TOPK16` 首拍写覆盖时清零，与 Packer `OP_LM_HEAD_TOPK` 置 `flag_push_ocm=0` 协同杜绝 `OCM_TOPK_LIVE` 死锁）；
5. **`airtllm_norm_quant`**（`40 URAM + 4 BRAM`，纯左到右 3 级零冲突）：
   - `airtllm_nq_res_sos`（Stage-1，5 态 `nq_res_sos_fsm`）：`16U res_buf` (`CH=4+OREG`, 提前 5 拍发址) + `4B` 乒乓 `h_buf` + 4 源选择（`0=SRC_AR`, `1=SRC_EMB`, `2=SRC_MOE_DRAIN`, **`3=SRC_RES_BUF` 纯读模式供 `flag_res_add=0` 的 `OP_RMSNORM_QUANT` 直读 `res_buf`**；且在 `OP_GEMM/FUSED_MLP/SHORTCONV` `ALLREDUCE` 时实时 `II=1` 执行 `res_buf <= res_buf + ar_out`）+ 固定 8 路交错累加 `SRL16E`/FF 移位环（0 MUX）+ 3 级二叉树归约；
   - `airtllm_nq_rsqrt_scale`（Stage-2）：64 项 `INV_K_LUT` + 2 步 NR `rsqrt` + `8U` (`CH=4+OREG`) 常驻原生 BF16 `gamma`（`{bf16, 16'h0}`）；
   - `airtllm_nq_quant_bcast`（Stage-3，5 态 `nq_quant_ii1_fsm`）：独占 `16U row_buf` (`CH=4+OREG`) + `s_gather_slot` 64 行 MoE 随机 Gather + `64×32b thresh_l1` LUTRAM；**`M > 42` 全存限发**（非 Gather `OP_RMSNORM_QUANT` 仍将全部 `0..M-1` 归一化行写入 `16U row_buf`，同时通过 `in_row_skip_q` (`row_idx >= 42`) 仅量化并向 Tile 广播行 `0..41`，保住 `wr_ping_q == emit_ping_q` / `y_dly` 指针，0 越界覆盖 Scratch `42..47`）；Decode `M<=4 PURE_A8` 零 Pass-3 直通（实测 `522 HPc <= 620`），Prefill `M=16` 实测 `272.62 c/r`（稳态 `256 c/r <= 280`）；
6. **`airtllm_moe_router`**（`16 URAM` `CH=4+OREG` + `8c SRL16E` RMW 写址管线，`MaxBatchC=64`，内部拆 6 态 `u_moe_gate_topk` + 4 态 `u_moe_scat_drain`，逻辑映射 6 态 `moe_router_fsm`）：32 专家 Sigmoid + Bias、1-expert/cyc 顺序 4 槽 Top-4、4-lane MAC (8 DSP)、1-cyc 空专家跳过、`5:5:4` 参数化非对称专家切分、`m_res_drain` 回写残差；**0 额外 FSM 状态 Gate Chunk-1 Gather**（`gate_gath_active_q`/`gate_gath_row_q`，收到 `MOE_CMD_GATE_GATH = 2'd3` 且 `op_batch_m_m1_q >= 42` 时无论当前处于 `S_SIG_TOPK` 还是 `S_NORM_WGT` 均向 `u_nq_quant_bcast` 发出 `{seq=0..(M-43), row=42..(M-1)}` 抓取槽位，零周期竞争）。

---

## 5. 静态门禁与编码铁律（全工程强制）

1. **三项静态门禁 `0/0/0` + `verilator --lint-only -Wall` 0 告警**；
2. 严禁 `import airtllm_pkg::*;`（使用 `airtllm_pkg::SYM` 或显式单符号 `import airtllm_pkg::SYM;`）；
3. 严禁信号/端口名以 `_<数字>` 结尾（如 `_0`/`_1`）；协议总线端口用 `m_axi_*`/`s_axi_*`/`m_axis_*`/`s_axis_*`，普通端口用 `i_`/`o_`/`io_` + 语义前缀；
4. 包/模块内定长位宽常量使用 `localparam bit [W-1:0]` 或 `localparam int unsigned`（避免 `localparam logic [...]` 误触可读性检查器 `SIGNAL_DECL_RE`）；
5. 每模块顶部标注 1 行功能注释 + `// RTL_STRUCTURE: behavioral|wiring` + `// RTL_CHILD_INSTANCE_SITES: <N>`；无复位 `always_ff` 块顶部标注 `// rtl-quality: allow sequential-block-without-reset -- <reason>`。

---

## 6. `R19B-0PB` 全树静态门禁、18/18 双机 Verilator、Vivado 2025.2 0-Pblock 闭合与 F002 实硅签收基线（Git `main @ cc0a3cb` / RTL `ec54768`）

- **全树 151 文件静态三门禁与 Airtl 合规（`0/0/0` + `0` `max_fanout`）**：交付仓 `rtl/` 共 **151 文件 / 150 模块**（`92 behavioral` + `58 wiring`），`4,454/4,454 (100%)` 端口标注、`0` 处 `max_fanout`、`0` 处堆叠 `(* *)`、`check_rtl_hierarchy --strict` (`0`)、`check_rtl_readability --fail-on p3` (`0`)、`check_rtl_quality --fail-on p3` (`P0=0, P1=2 [UG573 既批豁免], P2=0, P3=0`)、`9/9` Verilator `-Wall` 全过（含 `-DSYNTHESIS`）。
- **Vivado 2025.2 严格 `0-Pblock` 单轮全片闭合 + 真 `0` 自研综合告警 + 5/5 门级 `funcsim === RTL`**：
  - 全量 `-limit 10000` 综合告警直方图：`CRITICAL_WARNINGS = 0`，**自研 RTL 综合告警 = `0`**（仅剩 Xilinx IP/XPM 及顶层 729 条 AXI4 协议常量）；
  - 严格 `0-Pblock`、`0` 前/后置 `phys_opt`、`0` 过约束，单轮 `AltSpreadLogic_high` + `AlternateCLBRouting` 收敛：**`WNS = +0.001 ns | TNS = 0.000 ns`**（`1,056,857` 端点 `0` 违例）、**`WHS = +0.006 ns | THS = 0.000 ns`**（`1,055,068` 端点 `0` 违例）、**`WPWS = 0.000 ns | TPWS = 0.000 ns`**（`388,853` 端点 `0` 违例），`660,299/660,299` 全布通、`DRC = 0 Error`、`0` Unsafe CDC、`Power = 14.619 W (Tj = 36.0°C)`；
  - 4 态 RTL XSIM（`wave_r19_4state.wdb` `13 MB`）与布线后门级网表 `airtllm_v3_cell_funcsim.v` (`215 MB`) **5/5 `0-ULP` 全过**（`16/16 0-ULP`, `0 X/Z`, `0` AXI/BL31 错）。
- **双机 `18/18` 不缩水真实 DDR4 冲突 + 随机反压 Verilator 签收（`[SIM-PASS][R19B ec54768]`）**：
  - `90/90` Global TopK-16（`1,440/1,440` FP32 logit `0-ULP`, `0` 错），覆盖 `2,392,692` 自动刷新 / `297,488` R↔W 切换 / `50,960,379` Bank 行冲突，`0` AXI/DECERR/BL31 错；
  - `225 MHz` 主签收吞吐：**Qwen3-0.6B NVFP4** `pos=14/272/4096/5K/9K/64K = 98.14 / 94.93 / 52.50 / 46.84 / 33.27 / 6.38 tok/s`、`Prefill M=16/32 = 391.55 / 388.99 tok/s`；**Qwen3 INT8** `pos=14/4096 = 68.56 / 42.66 tok/s`、`PF M=16 = 266.31 tok/s`；**LFM2.5-8B-A1B 24L (3:3:2)** `pos=14/272/4096/5K/9K/256K = 38.38 / 38.27 / 35.76 / 35.15 / 32.98 / 6.59 tok/s`、`Prefill M=10/32 = 101.02 / 143.02 tok/s`。
- **F002 (`XCZU11EG`) 实硅验证与 `embed_src/` 运行时（全量结项）**：洁净室纯 C11 运行时（`embed_src/`, `airtllm_smoke` / `airtllm_run_qwen3` / `airtllm_run_lfm25` 静态 `aarch64`）已在 F002 实板加载 `zu11eg_airtllm_v3.bit.bin` 并全部首次通过 **6 大实硅测试（`768/768` Global TopK-16 + `256/256` ShortConv DDR4 状态 = `1,024/1,024 0-ULP`, `0` 错）**：① `airtllm_smoke` `16/16 0-ULP` + `7.03 GB/s` HW DMA；② 28L `Qwen3-0.6B NVFP4` 16-tok `256/256 0-ULP` + `PF M=4 16/16 0-ULP`、`pos=14/272/4096 = 105.29 / 101.33 / 54.45 tok/s`、`PF M=16/32 = 404.55 / 402.04 tok/s`；③ `Qwen3-0.6B NVFP4` 64K 长上下文（`CSR 0x7C=327936`）`pos=5K/9K/16K/32K/64K = 48.38 / 34.05 / 21.79 / 12.11 / 6.41 tok/s`；④ 28L `Qwen3-0.6B INT8` 16-tok `256/256 0-ULP` + `PF M=4 16/16 0-ULP`、`pos=14/272/4096 = 73.83 / 71.72 / 44.52 tok/s`、`PF M=16/32 = 277.26 / 276.08 tok/s`；⑤ `LFM2.5` ShortConv (`4-step`, `ch2_ddr_state_mm=0/256`) + 32 专家 MoE (`M=64 > TileMax42`, 20 空专家跳过 + `exp_bias`) `32/32 0-ULP`；⑥ **完整 24 层 8B `LFM2.5-8B-A1B`（`4.88 GB` 真权重）** `POS0 16/16` + 8-tok 自回归 `128/128` + `PF M=9+1 16/16` 全部 `0-ULP`、`pos=14/272/4096 = 41.40 / 41.26 / 38.37 tok/s`、`PF M=9/10/32 = 107.44 / 107.42 / 150.75 tok/s`。
