# Verilator simulation Makefile for airtllm_v3
VERILATOR ?= verilator
CXX       ?= g++
RTL_DIR   ?= ../rtl
BUILD_DIR ?= ./build
VEC_DIR   ?= ./vectors

# Note: Verilator 5.020 predefines VERILATOR=1; do NOT pass bare -DVERILATOR (REDEFMACRO).
VFLAGS := --cc --exe --build -j 4 -Wall --Wno-DECLFILENAME \
          --x-assign unique --x-initial unique \
          -I$(RTL_DIR)/pkg -I$(RTL_DIR)/mem -I$(RTL_DIR)/cdc -I$(RTL_DIR)/tile -I$(RTL_DIR)/hub -I$(RTL_DIR)/top \
          -CFLAGS "-std=c++17 -O3 -I$(CURDIR)/common"

PKG_SV := $(RTL_DIR)/pkg/airtllm_pkg.sv

.PHONY: all clean wave1 w1a w1b w1c wave2 w2a w2b w2b_200k w2b_pipe w2b_tier_a w2c w2d_fused_mlp w2_tile wave3 w3a w3b w3_top_smoke w4_signoff w4_lfm25 w5_lfm25_real

clean:
	rm -rf $(BUILD_DIR)

# ==============================================================================
# Wave 1A: FP32 Primitives & 3:1 Stream Pipe
# ==============================================================================
W1A_RTL := $(PKG_SV) $(wildcard $(RTL_DIR)/pkg/airtllm_fp32_*.sv)

$(BUILD_DIR)/tb_w1a_fp32_add/Vairtllm_fp32_add_p3: $(PKG_SV) $(RTL_DIR)/pkg/airtllm_fp32_add_p3.sv unit/tb_w1a_fp32_add.cpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_fp32_add_p3 $(PKG_SV) $(RTL_DIR)/pkg/airtllm_fp32_add_p3.sv $(CURDIR)/unit/tb_w1a_fp32_add.cpp

$(BUILD_DIR)/tb_w1a_fp32_mul/Vairtllm_fp32_mul_p2: $(PKG_SV) $(RTL_DIR)/pkg/airtllm_fp32_mul_p2.sv unit/tb_w1a_fp32_mul.cpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_fp32_mul_p2 $(PKG_SV) $(RTL_DIR)/pkg/airtllm_fp32_mul_p2.sv $(CURDIR)/unit/tb_w1a_fp32_mul.cpp

$(BUILD_DIR)/tb_w1a_bf16_mul/Vairtllm_fp32_bf16_mul_1dsp: $(PKG_SV) $(RTL_DIR)/pkg/airtllm_fp32_bf16_mul_1dsp.sv unit/tb_w1a_bf16_mul.cpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_fp32_bf16_mul_1dsp $(PKG_SV) $(RTL_DIR)/pkg/airtllm_fp32_bf16_mul_1dsp.sv $(CURDIR)/unit/tb_w1a_bf16_mul.cpp

$(BUILD_DIR)/tb_w1a_stream_pipe/Vairtllm_fp32_stream_pipe: $(W1A_RTL) unit/tb_w1a_stream_pipe.cpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_fp32_stream_pipe $(W1A_RTL) $(CURDIR)/unit/tb_w1a_stream_pipe.cpp

w1a: $(BUILD_DIR)/tb_w1a_fp32_add/Vairtllm_fp32_add_p3 \
     $(BUILD_DIR)/tb_w1a_fp32_mul/Vairtllm_fp32_mul_p2 \
     $(BUILD_DIR)/tb_w1a_bf16_mul/Vairtllm_fp32_bf16_mul_1dsp \
     $(BUILD_DIR)/tb_w1a_stream_pipe/Vairtllm_fp32_stream_pipe
	$(BUILD_DIR)/tb_w1a_fp32_add/Vairtllm_fp32_add_p3 --vec-dir $(VEC_DIR)
	$(BUILD_DIR)/tb_w1a_fp32_mul/Vairtllm_fp32_mul_p2 --vec-dir $(VEC_DIR)
	$(BUILD_DIR)/tb_w1a_bf16_mul/Vairtllm_fp32_bf16_mul_1dsp --vec-dir $(VEC_DIR)
	$(BUILD_DIR)/tb_w1a_stream_pipe/Vairtllm_fp32_stream_pipe --vec-dir $(VEC_DIR)

# ==============================================================================
# Wave 1B: PL MIG & PS 4xHP Memory Frontends
# ==============================================================================
W1B_PS_RTL := $(PKG_SV) $(wildcard $(RTL_DIR)/mem/airtllm_ps_*.sv) $(RTL_DIR)/mem/airtllm_hp0_rw_join.sv

$(BUILD_DIR)/tb_w1b_pl_mig_ch/Vairtllm_pl_mig_ch: $(PKG_SV) $(RTL_DIR)/mem/airtllm_pl_mig_ch.sv unit/tb_w1b_pl_mig_ch.cpp common/axi4_mem_bfm.hpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_pl_mig_ch $(PKG_SV) $(RTL_DIR)/mem/airtllm_pl_mig_ch.sv $(CURDIR)/unit/tb_w1b_pl_mig_ch.cpp

$(BUILD_DIR)/tb_w1b_ps_hp_ch/Vairtllm_ps_hp_ch: $(W1B_PS_RTL) unit/tb_w1b_ps_hp_ch.cpp common/axi4_mem_bfm.hpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_ps_hp_ch $(W1B_PS_RTL) $(CURDIR)/unit/tb_w1b_ps_hp_ch.cpp

w1b: $(BUILD_DIR)/tb_w1b_pl_mig_ch/Vairtllm_pl_mig_ch \
     $(BUILD_DIR)/tb_w1b_ps_hp_ch/Vairtllm_ps_hp_ch
	$(BUILD_DIR)/tb_w1b_pl_mig_ch/Vairtllm_pl_mig_ch --vec-dir $(VEC_DIR)
	$(BUILD_DIR)/tb_w1b_ps_hp_ch/Vairtllm_ps_hp_ch --vec-dir $(VEC_DIR)

# ==============================================================================
# Wave 1C: Reset Trees, Async CDC & CH2 Sync FIFO
# ==============================================================================
$(BUILD_DIR)/tb_w1c_rst_tree/tb_w1c_rst_tree: $(PKG_SV) $(RTL_DIR)/cdc/airtllm_hp_rst_tree.sv $(RTL_DIR)/cdc/airtllm_mig_rst_sync.sv unit/tb_w1c_rst_tree.cpp common/airtllm_sim_common.hpp
	mkdir -p $(BUILD_DIR)/tb_w1c_rst_tree/hp $(BUILD_DIR)/tb_w1c_rst_tree/mig
	$(VERILATOR) --cc -Wall --x-assign unique --x-initial unique --Mdir $(BUILD_DIR)/tb_w1c_rst_tree/hp --top-module airtllm_hp_rst_tree $(PKG_SV) $(RTL_DIR)/cdc/airtllm_hp_rst_tree.sv
	$(VERILATOR) --cc -Wall --x-assign unique --x-initial unique --Mdir $(BUILD_DIR)/tb_w1c_rst_tree/mig --top-module airtllm_mig_rst_sync $(PKG_SV) $(RTL_DIR)/cdc/airtllm_mig_rst_sync.sv
	$(MAKE) -C $(BUILD_DIR)/tb_w1c_rst_tree/hp -f Vairtllm_hp_rst_tree.mk Vairtllm_hp_rst_tree__ALL.a
	$(MAKE) -C $(BUILD_DIR)/tb_w1c_rst_tree/mig -f Vairtllm_mig_rst_sync.mk Vairtllm_mig_rst_sync__ALL.a
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common -I$(BUILD_DIR)/tb_w1c_rst_tree/hp -I$(BUILD_DIR)/tb_w1c_rst_tree/mig \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  unit/tb_w1c_rst_tree.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/tb_w1c_rst_tree/hp/Vairtllm_hp_rst_tree__ALL.a \
	  $(BUILD_DIR)/tb_w1c_rst_tree/mig/Vairtllm_mig_rst_sync__ALL.a \
	  -lpthread -o $@

$(BUILD_DIR)/tb_w1c_ch_cdc/Vairtllm_ch_cdc: $(PKG_SV) $(RTL_DIR)/cdc/airtllm_ch_cdc.sv unit/tb_w1c_ch_cdc.cpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_ch_cdc $(PKG_SV) $(RTL_DIR)/cdc/airtllm_ch_cdc.sv $(CURDIR)/unit/tb_w1c_ch_cdc.cpp

$(BUILD_DIR)/tb_w1c_ch2_sync_fifo/Vairtllm_ch2_sync_fifo: $(PKG_SV) $(RTL_DIR)/cdc/airtllm_ch2_sync_fifo.sv unit/tb_w1c_ch2_sync_fifo.cpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_ch2_sync_fifo $(PKG_SV) $(RTL_DIR)/cdc/airtllm_ch2_sync_fifo.sv $(CURDIR)/unit/tb_w1c_ch2_sync_fifo.cpp

w1c: $(BUILD_DIR)/tb_w1c_rst_tree/tb_w1c_rst_tree \
     $(BUILD_DIR)/tb_w1c_ch_cdc/Vairtllm_ch_cdc \
     $(BUILD_DIR)/tb_w1c_ch2_sync_fifo/Vairtllm_ch2_sync_fifo
	$(BUILD_DIR)/tb_w1c_rst_tree/tb_w1c_rst_tree
	$(BUILD_DIR)/tb_w1c_ch_cdc/Vairtllm_ch_cdc
	$(BUILD_DIR)/tb_w1c_ch2_sync_fifo/Vairtllm_ch2_sync_fifo

wave1: w1a w1b w1c

# ==============================================================================
# Wave 2A: Reset-Free DSP Bank, DirectPack 32-Slot WBuf & 44-BRAM ActRAM
# ==============================================================================
W2A_DSP_RTL  := $(PKG_SV) $(RTL_DIR)/tile/airtllm_dsp48e2_cell.sv $(RTL_DIR)/tile/airtllm_dsp_col.sv $(RTL_DIR)/tile/airtllm_dsp_bank.sv
W2A_WBUF_RTL := $(PKG_SV) $(wildcard $(RTL_DIR)/tile/airtllm_wbuf_*.sv)
W2A_ACT_RTL  := $(PKG_SV) $(wildcard $(RTL_DIR)/tile/airtllm_act_*.sv)

$(BUILD_DIR)/tb_w2a_dsp_bank/Vairtllm_dsp_bank: $(W2A_DSP_RTL) unit/tb_w2a_dsp_bank.cpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_dsp_bank $(W2A_DSP_RTL) $(CURDIR)/unit/tb_w2a_dsp_bank.cpp

$(BUILD_DIR)/tb_w2a_wbuf_replay/Vairtllm_wbuf_replay: $(W2A_WBUF_RTL) unit/tb_w2a_wbuf_replay.cpp common/airtllm_sim_common.hpp common/airtllm_fp32_hw_ref.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_wbuf_replay $(W2A_WBUF_RTL) $(CURDIR)/unit/tb_w2a_wbuf_replay.cpp

$(BUILD_DIR)/tb_w2a_act_ram/Vairtllm_act_ram: $(W2A_ACT_RTL) unit/tb_w2a_act_ram.cpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_act_ram $(W2A_ACT_RTL) $(CURDIR)/unit/tb_w2a_act_ram.cpp

w2a: $(BUILD_DIR)/tb_w2a_dsp_bank/Vairtllm_dsp_bank \
     $(BUILD_DIR)/tb_w2a_wbuf_replay/Vairtllm_wbuf_replay \
     $(BUILD_DIR)/tb_w2a_act_ram/Vairtllm_act_ram
	$(BUILD_DIR)/tb_w2a_dsp_bank/Vairtllm_dsp_bank --vec-dir $(VEC_DIR)
	$(BUILD_DIR)/tb_w2a_wbuf_replay/Vairtllm_wbuf_replay --vec-dir $(VEC_DIR)
	$(BUILD_DIR)/tb_w2a_act_ram/Vairtllm_act_ram --vec-dir $(VEC_DIR)

# ==============================================================================
# Wave 2C: Symmetric 8+8 Post-Fuse + RowBuf + Monotonic TopK-16
# ==============================================================================
W2C_RTL := $(W1A_RTL) $(wildcard $(RTL_DIR)/tile/airtllm_pf_*.sv) $(RTL_DIR)/tile/airtllm_post_fuse.sv

$(BUILD_DIR)/tb_w2c_post_fuse/Vairtllm_post_fuse: $(W2C_RTL) unit/tb_w2c_post_fuse.cpp common/airtllm_sim_common.hpp common/airtllm_fp32_hw_ref.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_post_fuse $(W2C_RTL) $(CURDIR)/unit/tb_w2c_post_fuse.cpp

w2c: $(BUILD_DIR)/tb_w2c_post_fuse/Vairtllm_post_fuse
	$(BUILD_DIR)/tb_w2c_post_fuse/Vairtllm_post_fuse --vec-dir $(VEC_DIR)

# ==============================================================================
# Wave 2B 200K Dual-Head Packing Stress + Full Single airtllm_compute_tile + MIG0
# ==============================================================================
$(BUILD_DIR)/tb_w2b_fa2_pack200k/Vairtllm_fa2_da_mac_pair: $(PKG_SV) $(RTL_DIR)/tile/airtllm_fa2_da_mac_pair.sv unit/tb_w2b_fa2_pack200k.cpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) -GOP_A_UNSIGNED="1'b0" --Mdir $(dir $@) --top-module airtllm_fa2_da_mac_pair $(PKG_SV) $(RTL_DIR)/tile/airtllm_fa2_da_mac_pair.sv $(CURDIR)/unit/tb_w2b_fa2_pack200k.cpp

$(BUILD_DIR)/tb_w2b_fa2_pack200k_pv/Vairtllm_fa2_da_mac_pair: $(PKG_SV) $(RTL_DIR)/tile/airtllm_fa2_da_mac_pair.sv unit/tb_w2b_fa2_pack200k.cpp common/airtllm_sim_common.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) -GOP_A_UNSIGNED="1'b1" -CFLAGS "-DPV_UNSIGNED=1" --Mdir $(dir $@) --top-module airtllm_fa2_da_mac_pair $(PKG_SV) $(RTL_DIR)/tile/airtllm_fa2_da_mac_pair.sv $(CURDIR)/unit/tb_w2b_fa2_pack200k.cpp

w2b_200k: $(BUILD_DIR)/tb_w2b_fa2_pack200k/Vairtllm_fa2_da_mac_pair \
          $(BUILD_DIR)/tb_w2b_fa2_pack200k_pv/Vairtllm_fa2_da_mac_pair
	$(BUILD_DIR)/tb_w2b_fa2_pack200k/Vairtllm_fa2_da_mac_pair
	$(BUILD_DIR)/tb_w2b_fa2_pack200k_pv/Vairtllm_fa2_da_mac_pair

W2B_FA2_RTL := $(W1A_RTL) $(wildcard $(RTL_DIR)/tile/airtllm_fa*.sv)

$(BUILD_DIR)/tb_w2b_fa2_pipe/tb_w2b_fa2_pipe: $(W2B_FA2_RTL) unit/tb_w2b_fa2_pipe.cpp common/airtllm_sim_common.hpp common/airtllm_fp32_hw_ref.hpp
	mkdir -p $(BUILD_DIR)/tb_w2b_fa2_pipe/fa2 $(BUILD_DIR)/tb_w2b_fa2_pipe/fp
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique -I$(RTL_DIR)/pkg -I$(RTL_DIR)/tile --Mdir $(BUILD_DIR)/tb_w2b_fa2_pipe/fa2 --top-module airtllm_fa2_pipe $(W2B_FA2_RTL)
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique -I$(RTL_DIR)/pkg --Mdir $(BUILD_DIR)/tb_w2b_fa2_pipe/fp --top-module airtllm_fp32_stream_pipe $(W1A_RTL)
	$(MAKE) -j 4 -C $(BUILD_DIR)/tb_w2b_fa2_pipe/fa2 -f Vairtllm_fa2_pipe.mk Vairtllm_fa2_pipe__ALL.a
	$(MAKE) -j 4 -C $(BUILD_DIR)/tb_w2b_fa2_pipe/fp  -f Vairtllm_fp32_stream_pipe.mk Vairtllm_fp32_stream_pipe__ALL.a
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common \
	  -I$(BUILD_DIR)/tb_w2b_fa2_pipe/fa2 -I$(BUILD_DIR)/tb_w2b_fa2_pipe/fp \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  unit/tb_w2b_fa2_pipe.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/tb_w2b_fa2_pipe/fa2/Vairtllm_fa2_pipe__ALL.a \
	  $(BUILD_DIR)/tb_w2b_fa2_pipe/fp/Vairtllm_fp32_stream_pipe__ALL.a \
	  -lpthread -o $@

w2b_pipe: $(BUILD_DIR)/tb_w2b_fa2_pipe/tb_w2b_fa2_pipe
	$(BUILD_DIR)/tb_w2b_fa2_pipe/tb_w2b_fa2_pipe --vec-dir $(VEC_DIR)

$(BUILD_DIR)/tb_w2b_fa2_tier_a/tb_w2b_fa2_tier_a: $(W2B_FA2_RTL) unit/tb_w2b_fa2_tier_a.cpp common/airtllm_sim_common.hpp common/airtllm_fp32_hw_ref.hpp
	mkdir -p $(BUILD_DIR)/tb_w2b_fa2_tier_a/qk $(BUILD_DIR)/tb_w2b_fa2_tier_a/sm $(BUILD_DIR)/tb_w2b_fa2_tier_a/pv $(BUILD_DIR)/tb_w2b_fa2_tier_a/fp
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique -I$(RTL_DIR)/pkg -I$(RTL_DIR)/tile --Mdir $(BUILD_DIR)/tb_w2b_fa2_tier_a/qk --top-module airtllm_fa2_qk_dot $(W2B_FA2_RTL)
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique -I$(RTL_DIR)/pkg -I$(RTL_DIR)/tile --Mdir $(BUILD_DIR)/tb_w2b_fa2_tier_a/sm --top-module airtllm_fa2_softmax $(W2B_FA2_RTL)
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique -I$(RTL_DIR)/pkg -I$(RTL_DIR)/tile --Mdir $(BUILD_DIR)/tb_w2b_fa2_tier_a/pv --top-module airtllm_fa2_pv_acc $(W2B_FA2_RTL)
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique -I$(RTL_DIR)/pkg --Mdir $(BUILD_DIR)/tb_w2b_fa2_tier_a/fp --top-module airtllm_fp32_stream_pipe $(W1A_RTL)
	$(MAKE) -j 4 -C $(BUILD_DIR)/tb_w2b_fa2_tier_a/qk -f Vairtllm_fa2_qk_dot.mk Vairtllm_fa2_qk_dot__ALL.a
	$(MAKE) -j 4 -C $(BUILD_DIR)/tb_w2b_fa2_tier_a/sm -f Vairtllm_fa2_softmax.mk Vairtllm_fa2_softmax__ALL.a
	$(MAKE) -j 4 -C $(BUILD_DIR)/tb_w2b_fa2_tier_a/pv -f Vairtllm_fa2_pv_acc.mk Vairtllm_fa2_pv_acc__ALL.a
	$(MAKE) -j 4 -C $(BUILD_DIR)/tb_w2b_fa2_tier_a/fp -f Vairtllm_fp32_stream_pipe.mk Vairtllm_fp32_stream_pipe__ALL.a
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common \
	  -I$(BUILD_DIR)/tb_w2b_fa2_tier_a/qk -I$(BUILD_DIR)/tb_w2b_fa2_tier_a/sm \
	  -I$(BUILD_DIR)/tb_w2b_fa2_tier_a/pv -I$(BUILD_DIR)/tb_w2b_fa2_tier_a/fp \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  unit/tb_w2b_fa2_tier_a.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/tb_w2b_fa2_tier_a/qk/Vairtllm_fa2_qk_dot__ALL.a \
	  $(BUILD_DIR)/tb_w2b_fa2_tier_a/sm/Vairtllm_fa2_softmax__ALL.a \
	  $(BUILD_DIR)/tb_w2b_fa2_tier_a/pv/Vairtllm_fa2_pv_acc__ALL.a \
	  $(BUILD_DIR)/tb_w2b_fa2_tier_a/fp/Vairtllm_fp32_stream_pipe__ALL.a \
	  -lpthread -o $@

w2b_tier_a: $(BUILD_DIR)/tb_w2b_fa2_tier_a/tb_w2b_fa2_tier_a
	$(BUILD_DIR)/tb_w2b_fa2_tier_a/tb_w2b_fa2_tier_a

w2b: w2b_200k w2b_tier_a w2b_pipe

wave2: w2a w2b w2c w2d_fused_mlp w2_tile

W2D_FU_RTL := $(W1A_RTL) $(wildcard $(RTL_DIR)/tile/airtllm_fu_*.sv) $(RTL_DIR)/tile/airtllm_fused_mlp.sv

$(BUILD_DIR)/tb_w2d_fused_mlp/tb_w2d_fused_mlp: $(W2D_FU_RTL) unit/tb_w2d_fused_mlp.cpp common/airtllm_sim_common.hpp common/airtllm_fp32_hw_ref.hpp
	mkdir -p $(BUILD_DIR)/tb_w2d_fused_mlp/fu $(BUILD_DIR)/tb_w2d_fused_mlp/fp
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique -I$(RTL_DIR)/pkg -I$(RTL_DIR)/tile --Mdir $(BUILD_DIR)/tb_w2d_fused_mlp/fu --top-module airtllm_fused_mlp $(W2D_FU_RTL)
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique -I$(RTL_DIR)/pkg --Mdir $(BUILD_DIR)/tb_w2d_fused_mlp/fp --top-module airtllm_fp32_stream_pipe $(W1A_RTL)
	$(MAKE) -j 4 -C $(BUILD_DIR)/tb_w2d_fused_mlp/fu -f Vairtllm_fused_mlp.mk Vairtllm_fused_mlp__ALL.a
	$(MAKE) -j 4 -C $(BUILD_DIR)/tb_w2d_fused_mlp/fp -f Vairtllm_fp32_stream_pipe.mk Vairtllm_fp32_stream_pipe__ALL.a
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common \
	  -I$(BUILD_DIR)/tb_w2d_fused_mlp/fu -I$(BUILD_DIR)/tb_w2d_fused_mlp/fp \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  unit/tb_w2d_fused_mlp.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/tb_w2d_fused_mlp/fu/Vairtllm_fused_mlp__ALL.a \
	  $(BUILD_DIR)/tb_w2d_fused_mlp/fp/Vairtllm_fp32_stream_pipe__ALL.a \
	  -lpthread -o $@

w2d_fused_mlp: $(BUILD_DIR)/tb_w2d_fused_mlp/tb_w2d_fused_mlp
	$(BUILD_DIR)/tb_w2d_fused_mlp/tb_w2d_fused_mlp --vec-dir $(VEC_DIR)

ALL_TILE_RTL := $(W1A_RTL) $(wildcard $(RTL_DIR)/tile/airtllm_*.sv)

$(BUILD_DIR)/tb_w2_compute_tile/tb_w2_compute_tile: $(ALL_TILE_RTL) $(RTL_DIR)/mem/airtllm_pl_mig_ch.sv unit/tb_w2_compute_tile.cpp common/axi4_mem_bfm.hpp common/airtllm_fp32_hw_ref.hpp
	mkdir -p $(BUILD_DIR)/tb_w2_compute_tile/tile $(BUILD_DIR)/tb_w2_compute_tile/mig
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique -I$(RTL_DIR)/pkg -I$(RTL_DIR)/tile --Mdir $(BUILD_DIR)/tb_w2_compute_tile/tile --top-module airtllm_compute_tile $(ALL_TILE_RTL)
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique -I$(RTL_DIR)/pkg --Mdir $(BUILD_DIR)/tb_w2_compute_tile/mig --top-module airtllm_pl_mig_ch $(PKG_SV) $(RTL_DIR)/mem/airtllm_pl_mig_ch.sv
	$(MAKE) -j 4 -C $(BUILD_DIR)/tb_w2_compute_tile/tile -f Vairtllm_compute_tile.mk Vairtllm_compute_tile__ALL.a
	$(MAKE) -j 4 -C $(BUILD_DIR)/tb_w2_compute_tile/mig  -f Vairtllm_pl_mig_ch.mk Vairtllm_pl_mig_ch__ALL.a
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common \
	  -I$(BUILD_DIR)/tb_w2_compute_tile/tile -I$(BUILD_DIR)/tb_w2_compute_tile/mig \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  unit/tb_w2_compute_tile.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/tb_w2_compute_tile/tile/Vairtllm_compute_tile__ALL.a \
	  $(BUILD_DIR)/tb_w2_compute_tile/mig/Vairtllm_pl_mig_ch__ALL.a \
	  -lpthread -o $@

w2_tile: $(BUILD_DIR)/tb_w2_compute_tile/tb_w2_compute_tile
	$(BUILD_DIR)/tb_w2_compute_tile/tb_w2_compute_tile --vec-dir $(VEC_DIR)

# ==============================================================================
# Wave 3A: VecHub AllReduce / Global TopK-16 / CSR / DescSeq / Xbar
# ==============================================================================
W3A_AR_RTL := $(PKG_SV) $(RTL_DIR)/pkg/airtllm_fp32_add_p3.sv $(RTL_DIR)/pkg/airtllm_fp32_add_p8.sv $(RTL_DIR)/hub/airtllm_ar_fp32_bank.sv $(wildcard $(RTL_DIR)/hub/airtllm_hub_allreduce*.sv)

$(BUILD_DIR)/tb_w3a_allreduce/Vairtllm_hub_allreduce: $(W3A_AR_RTL) unit/tb_w3a_allreduce.cpp common/airtllm_sim_common.hpp common/airtllm_fp32_hw_ref.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_hub_allreduce $(W3A_AR_RTL) $(CURDIR)/unit/tb_w3a_allreduce.cpp

$(BUILD_DIR)/tb_w3a_csr_xbar/tb_w3a_csr_xbar: $(PKG_SV) $(RTL_DIR)/hub/airtllm_hub_csr_axil_reg.sv $(RTL_DIR)/hub/airtllm_desc_seq.sv $(RTL_DIR)/hub/airtllm_hub_xbar.sv unit/tb_w3a_csr_xbar.cpp common/airtllm_chip_harness.hpp
	mkdir -p $(BUILD_DIR)/tb_w3a_csr_xbar/csr $(BUILD_DIR)/tb_w3a_csr_xbar/seq $(BUILD_DIR)/tb_w3a_csr_xbar/xbr
	$(VERILATOR) --cc -Wall --x-assign unique --x-initial unique --Mdir $(BUILD_DIR)/tb_w3a_csr_xbar/csr --top-module airtllm_hub_csr_axil_reg $(PKG_SV) $(RTL_DIR)/hub/airtllm_hub_csr_axil_reg.sv
	$(VERILATOR) --cc -Wall --x-assign unique --x-initial unique --Mdir $(BUILD_DIR)/tb_w3a_csr_xbar/seq --top-module airtllm_desc_seq $(PKG_SV) $(RTL_DIR)/hub/airtllm_desc_seq.sv
	$(VERILATOR) --cc -Wall --x-assign unique --x-initial unique --Mdir $(BUILD_DIR)/tb_w3a_csr_xbar/xbr --top-module airtllm_hub_xbar $(PKG_SV) $(RTL_DIR)/hub/airtllm_hub_xbar.sv
	$(MAKE) -C $(BUILD_DIR)/tb_w3a_csr_xbar/csr -f Vairtllm_hub_csr_axil_reg.mk Vairtllm_hub_csr_axil_reg__ALL.a
	$(MAKE) -C $(BUILD_DIR)/tb_w3a_csr_xbar/seq -f Vairtllm_desc_seq.mk Vairtllm_desc_seq__ALL.a
	$(MAKE) -C $(BUILD_DIR)/tb_w3a_csr_xbar/xbr -f Vairtllm_hub_xbar.mk Vairtllm_hub_xbar__ALL.a
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common \
	  -I$(BUILD_DIR)/tb_w3a_csr_xbar/csr -I$(BUILD_DIR)/tb_w3a_csr_xbar/seq -I$(BUILD_DIR)/tb_w3a_csr_xbar/xbr \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  unit/tb_w3a_csr_xbar.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/tb_w3a_csr_xbar/csr/Vairtllm_hub_csr_axil_reg__ALL.a \
	  $(BUILD_DIR)/tb_w3a_csr_xbar/seq/Vairtllm_desc_seq__ALL.a \
	  $(BUILD_DIR)/tb_w3a_csr_xbar/xbr/Vairtllm_hub_xbar__ALL.a \
	  -lpthread -o $@

w3a: $(BUILD_DIR)/tb_w3a_allreduce/Vairtllm_hub_allreduce \
     $(BUILD_DIR)/tb_w3a_csr_xbar/tb_w3a_csr_xbar
	$(BUILD_DIR)/tb_w3a_allreduce/Vairtllm_hub_allreduce --vec-dir $(VEC_DIR)
	$(BUILD_DIR)/tb_w3a_csr_xbar/tb_w3a_csr_xbar --vec-dir $(VEC_DIR)

# ==============================================================================
# Wave 3B: 40U+4B Zero-Conflict NormQuant & 16U MoE Router
# ==============================================================================
W3B_NQ_RTL  := $(W1A_RTL) $(wildcard $(RTL_DIR)/hub/airtllm_nq_*.sv) $(RTL_DIR)/hub/airtllm_norm_quant.sv
W3B_MOE_RTL := $(W1A_RTL) $(wildcard $(RTL_DIR)/hub/airtllm_moe_*.sv)

$(BUILD_DIR)/tb_w3b_norm_quant/Vairtllm_norm_quant: $(W3B_NQ_RTL) unit/tb_w3b_norm_quant.cpp common/airtllm_sim_common.hpp common/airtllm_fp32_hw_ref.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_norm_quant $(W3B_NQ_RTL) $(CURDIR)/unit/tb_w3b_norm_quant.cpp

$(BUILD_DIR)/tb_w3b_moe_router/Vairtllm_moe_router: $(W3B_MOE_RTL) unit/tb_w3b_moe_router.cpp common/airtllm_sim_common.hpp common/airtllm_fp32_hw_ref.hpp
	mkdir -p $(dir $@)
	$(VERILATOR) $(VFLAGS) --Mdir $(dir $@) --top-module airtllm_moe_router $(W3B_MOE_RTL) $(CURDIR)/unit/tb_w3b_moe_router.cpp

w3b: $(BUILD_DIR)/tb_w3b_norm_quant/Vairtllm_norm_quant \
     $(BUILD_DIR)/tb_w3b_moe_router/Vairtllm_moe_router
	$(BUILD_DIR)/tb_w3b_norm_quant/Vairtllm_norm_quant --vec-dir $(VEC_DIR)
	$(BUILD_DIR)/tb_w3b_moe_router/Vairtllm_moe_router --vec-dir $(VEC_DIR)

# ==============================================================================
# Wave 3 / Wave 4: Full-Chip airtllm_3ch_top (3-Domain Multi-Clock + F002 3-Ch DDR4)
# ==============================================================================
FULLCHIP_RTL := $(PKG_SV) \
                $(wildcard $(RTL_DIR)/pkg/airtllm_fp32_*.sv) \
                $(wildcard $(RTL_DIR)/mem/airtllm_*.sv) \
                $(wildcard $(RTL_DIR)/cdc/airtllm_*.sv) \
                $(wildcard $(RTL_DIR)/tile/airtllm_*.sv) \
                $(wildcard $(RTL_DIR)/hub/airtllm_*.sv) \
                $(RTL_DIR)/top/airtllm_3ch_top.sv

$(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a: $(FULLCHIP_RTL)
	mkdir -p $(dir $@)
	$(VERILATOR) --cc -Wall --Wno-DECLFILENAME --x-assign unique --x-initial unique \
	  -I$(RTL_DIR)/pkg -I$(RTL_DIR)/mem -I$(RTL_DIR)/cdc -I$(RTL_DIR)/tile -I$(RTL_DIR)/hub -I$(RTL_DIR)/top \
	  --Mdir $(dir $@) --top-module airtllm_3ch_top $(FULLCHIP_RTL)
	$(MAKE) -j 4 -C $(dir $@) -f Vairtllm_3ch_top.mk OPT_FAST="-O3 -mcpu=native" OPT_GLOBAL="-O3 -mcpu=native" Vairtllm_3ch_top__ALL.a

$(BUILD_DIR)/tb_w3_top_smoke/tb_w3_top_smoke: $(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a fullchip/airtllm_3ch_top_env.hpp fullchip/tb_w3_top_smoke.cpp common/airtllm_chip_harness.hpp common/axi4_mem_bfm.hpp
	mkdir -p $(dir $@)
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common -I$(CURDIR)/fullchip -I$(BUILD_DIR)/fullchip_lib \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  fullchip/tb_w3_top_smoke.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a -lpthread -o $@

$(BUILD_DIR)/tb_w4_fullchip_signoff/tb_w4_fullchip_signoff: $(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a fullchip/airtllm_3ch_top_env.hpp fullchip/tb_w4_fullchip_signoff.cpp common/airtllm_chip_harness.hpp common/axi4_mem_bfm.hpp
	mkdir -p $(dir $@)
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common -I$(CURDIR)/fullchip -I$(BUILD_DIR)/fullchip_lib \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  fullchip/tb_w4_fullchip_signoff.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a -lpthread -o $@

w3_top_smoke: $(BUILD_DIR)/tb_w3_top_smoke/tb_w3_top_smoke
	$(BUILD_DIR)/tb_w3_top_smoke/tb_w3_top_smoke --vec-dir $(VEC_DIR)

wave3: w3a w3b w3_top_smoke

w4_signoff: $(BUILD_DIR)/tb_w4_fullchip_signoff/tb_w4_fullchip_signoff
	$(BUILD_DIR)/tb_w4_fullchip_signoff/tb_w4_fullchip_signoff --vec-dir $(VEC_DIR)

$(BUILD_DIR)/tb_w4_lfm25_signoff/tb_w4_lfm25_signoff: $(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a fullchip/airtllm_3ch_top_env.hpp fullchip/tb_w4_lfm25_signoff.cpp common/airtllm_chip_harness.hpp common/axi4_mem_bfm.hpp
	mkdir -p $(dir $@)
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common -I$(CURDIR)/fullchip -I$(BUILD_DIR)/fullchip_lib \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  fullchip/tb_w4_lfm25_signoff.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a -lpthread -o $@

w4_lfm25: $(BUILD_DIR)/tb_w4_lfm25_signoff/tb_w4_lfm25_signoff
	$(BUILD_DIR)/tb_w4_lfm25_signoff/tb_w4_lfm25_signoff --vec-dir $(VEC_DIR)

$(BUILD_DIR)/tb_w5_real_lfm25_24l/tb_w5_real_lfm25_24l: $(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a fullchip/airtllm_3ch_top_env.hpp fullchip/tb_w5_real_lfm25_24l.cpp common/airtllm_chip_harness.hpp common/axi4_mem_bfm.hpp
	mkdir -p $(dir $@)
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common -I$(CURDIR)/fullchip -I$(BUILD_DIR)/fullchip_lib \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  fullchip/tb_w5_real_lfm25_24l.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a -lpthread -o $@

w5_lfm25_real: $(BUILD_DIR)/tb_w5_real_lfm25_24l/tb_w5_real_lfm25_24l
	$(BUILD_DIR)/tb_w5_real_lfm25_24l/tb_w5_real_lfm25_24l

$(BUILD_DIR)/tb_w5_5k_ctx/tb_w5_5k_ctx: $(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a fullchip/airtllm_3ch_top_env.hpp fullchip/tb_w5_5k_ctx.cpp common/airtllm_chip_harness.hpp common/axi4_mem_bfm.hpp
	mkdir -p $(dir $@)
	$(CXX) -std=c++17 -O3 -I$(CURDIR)/common -I$(CURDIR)/fullchip -I$(BUILD_DIR)/fullchip_lib \
	  -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
	  fullchip/tb_w5_5k_ctx.cpp /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
	  $(BUILD_DIR)/fullchip_lib/Vairtllm_3ch_top__ALL.a -lpthread -o $@
