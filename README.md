# open_airtllm (`airtllm_v3`)

**面向 AMD Zynq UltraScale+ XCZU11EG 的三通道全同构大语言模型 FPGA 加速器** —— 完整开放 RTL 源码（151 个 SystemVerilog/Verilog 文件，100% 符合 [Airtl Verilog/SystemVerilog 扩展规范](https://github.com/yuairtl/Airtl/blob/main/VERILOG_EXTENSIONS.md)）、Vivado 2025.2 工程、Verilator 全芯片仿真套件、零依赖 C11 嵌入式 Linux 运行时与 OpenAI 兼容流式推理服务。

> **English Summary**: `open_airtllm` (`airtllm_v3`) is an open-source 3-channel symmetric LLM FPGA accelerator targeting AMD **Zynq UltraScale+ XCZU11EG** (`xczu11eg-ffvc1760-2-i`), designed and verified with [Airtl](https://github.com/yuairtl/Airtl). It achieves single-pass **0-Pblock timing closure at 225 MHz** (`WNS = +0.001 ns`, `WHS = +0.006 ns`, `0` custom-RTL synthesis warnings, `0` DRC errors) and real-silicon **0-ULP bit-exact** inference across full 28-layer `Qwen3-0.6B` (NVFP4/INT8, up to 64K context) and full 24-layer 8B `LFM2.5-8B-A1B` (`4.88 GB` real weights, Hybrid ShortConv + GQA + 32-expert MoE). Open `vivado/zu11eg_airtllm_v3.xpr` directly in [Airtl](https://github.com/yuairtl/Airtl) to inspect the full `system_wrapper -> system -> airtllm_v3` hierarchy, clock/reset domains, CDC boundaries, and FSMs without needing Vivado installed.

---

## 核心架构与 `R19B-0PB` 实硅签收基线

- **三通道全同构计算核 + 中央向量中枢**：`16:16:16` 三通道对称计算核（CH0/CH1 对接双路 `300.12 MHz` PL DDR4 MIG，CH2 对接 `225.00 MHz` PS 4×HP DDR4，与中央 Vector Hub 同频零 CDC），统一支持 **NVFP4 (`BFP41`) / W8 INT8** 权重量化、**FlashAttention-2**、**ShortConv**、**32 专家 Top-4 MoE** 与 **20-bit（最高 1M Token）软件可配长上下文**。
- **Vivado 2025.2 严格 `0-Pblock` 单轮时序闭合（`clk_hp = 225.00 MHz`, `clk_mig0/1 = 300.12 MHz`）**：
  - 资源占用：`224,232 LUT (75.10%)` ｜ `358,953 FF (60.11%)` ｜ `441.5 BRAM36 (73.58%)` ｜ `56 URAM288 (70.00%)` ｜ `2,071 DSP48E2 (70.73%)`
  - 时序与洁净度：`WNS = +0.001 ns` ｜ `WHS = +0.006 ns` ｜ `WPWS = 0.000 ns` ｜ `0` 自研 RTL 综合告警 ｜ `0` DRC Error ｜ `0` Unsafe CDC ｜ `Power = 14.619 W`
- **XCZU11EG 实硅验证（`1,024/1,024 0-ULP`）**：
  - **Qwen3-0.6B (28L, NVFP4)**：Decode `pos=14/272/4096 = 105.29 / 101.33 / 54.45 tok/s`，Prefill `M=16/32 = 404.55 / 402.04 tok/s`，64K 长上下文实测通过（`pos=64K = 6.41 tok/s`）。
  - **Qwen3-0.6B (28L, INT8)**：Decode `pos=14/272/4096 = 73.83 / 71.72 / 44.52 tok/s`，Prefill `M=16/32 = 277.26 / 276.08 tok/s`。
  - **LFM2.5-8B-A1B (24L, 4.88 GB 真权重, Hybrid ShortConv + GQA + 32-Expert MoE)**：Decode `pos=14/272/4096 = 41.40 / 41.26 / 38.37 tok/s`，Prefill `M=10/32 = 107.42 / 150.75 tok/s`。

详细硬件架构、CSR/描述符 ABI 与数据流说明见 [`docs/arch_spec.md`](docs/arch_spec.md)。

---

## 目录结构 / Repository Structure

| 路径 / Path | 说明 / Description |
| :--- | :--- |
| `rtl/` | 151 个核心 RTL 源文件（`pkg/`、`mem/`、`cdc/`、`tile/`、`hub/`、`top/`、`lvds_eth/`），100% 逐端口标注 `(* airtl_clk/airtl_rstn/airtl_cdc *)` |
| `vivado/` | 洁净 Vivado 2025.2 工程（`zu11eg_airtllm_v3.xpr` + `*.srcs/` + 最小 BD/IP `system.v` / `*_stub.v`），可直接用 Airtl 或 Vivado 打开 |
| `tcl/` | 一键重建 Vivado BD、IP、综合与实现工程的 Tcl 脚本（`build_zu11eg_airtllm_v3.tcl` 等） |
| `xdc/` | XCZU11EG 引脚、时钟、CDC 与物理约束文件 |
| `tools/` | 逐位黄金参考模型（`airtllm_v3_golden.py`）与权重/指令打包器（`pack_airtllm_v3.py`） |
| `sim/` | Verilator 单元（Wave 1–3）与全芯片（Wave 4–5，含长上下文真实模型）仿真测试平台与 AXI4 DDR4 BFM |
| `embed_src/` | 零依赖纯 C11 ZynqMP 嵌入式 Linux 运行时、驱动 HAL（`/dev/mem` + `udmabuf`）、Host Mock 单元测试与板端推理程序 |
| `hostgui_src/` | 板端零框架 HTTP/SSE 流式推理服务、Dark-Mode Chat WebUI、OpenAI 兼容 API（`/v1/chat/completions`）与验收测试 |
| `docs/` | 完整硬件架构与 ABI 规格书（[`docs/arch_spec.md`](docs/arch_spec.md)） |

---

## 快速上手 / Quick Start

### 1. 在 Airtl 中直接浏览完整架构、Blockview 时钟域与 CDC（无需安装 Vivado）

1. 安装 VS Code 扩展 **[Airtl](https://marketplace.visualstudio.com/items?itemName=yuairtl.airtl)**（亦可在 [yuairtl/Airtl](https://github.com/yuairtl/Airtl) 下载 Windows x64 / Linux x64 / Linux ARM64 VSIX）。
2. 在 VS Code 打开本仓库，在左侧 **Airtl** 侧边栏的 **工程选择** 中选择 `vivado/zu11eg_airtllm_v3.xpr`。
3. 即可立即可视化浏览完整 `system_wrapper -> system -> airtllm_v3` 层次树、**Blockview** 时钟/复位域着色与 Planned CDC 边界、模块 FSM 状态机以及 **Architecture Design** 反向提取架构图。

### 2. 使用 Vivado 2025.2 打开或从零重建工程

- **直接打开**：在 Vivado 2025.2 中打开 `vivado/zu11eg_airtllm_v3.xpr`（所有相对路径已指向仓库根目录 `rtl/`、`xdc/`）。
- **脚本重建**：
  ```bash
  vivado -mode batch -source tcl/build_zu11eg_airtllm_v3.tcl -tclargs . ./build
  ```

### 3. 编译并运行 C11 嵌入式运行时与主机 Mock 单元测试（无需硬件）

```bash
# 编译 host 版本并运行全部 C11 ABI / Arena / Mock E2E 单元测试
make -C embed_src test

# 交叉编译 ZynqMP aarch64 静态可执行文件
make -C embed_src aarch64
```

详见 [`embed_src/README.md`](embed_src/README.md) 与 [`hostgui_src/README.md`](hostgui_src/README.md)。

### 4. 运行 Verilator RTL 仿真

```bash
# 需要 Verilator 5.020+ 与 g++ (C++17)
make -C sim wave1
make -C sim w3_top_smoke
```

---

## 相关链接 / Links

- **Airtl VS Code Extension**: https://github.com/yuairtl/Airtl
- **Airtl Verilog/SystemVerilog Extensions Spec**: https://github.com/yuairtl/Airtl/blob/main/VERILOG_EXTENSIONS.md
- **Contact**: yuairtl@outlook.com ｜ WeChat Official Account: Airtl ｜ X: @yuairtl
