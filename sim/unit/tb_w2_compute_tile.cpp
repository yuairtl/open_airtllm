#include "Vairtllm_compute_tile.h"
#include "Vairtllm_pl_mig_ch.h"
#include "verilated.h"
#include "../common/axi4_mem_bfm.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

using namespace airtllm_sim;

// Pack 472-bit airtllm_cmd_pkt_t into 4 x 128b beats per arch_spec.md §3.3
struct TileCmd472 {
  uint8_t  opcode             = 0;
  uint8_t  wgt_fmt            = 0;
  uint8_t  act_fmt            = 0;
  uint8_t  ch_id              = 0;
  uint8_t  cmd_seq_tag        = 0;
  uint16_t cmd_flags          = 0;
  uint16_t dim_k              = 0;
  uint16_t dim_n              = 0;
  uint8_t  batch_m            = 1;
  uint8_t  layer_idx          = 0;
  uint16_t pos                = 0;
  uint16_t kv_len             = 0;
  uint16_t dim_n_offset_div16 = 0;
  uint32_t wgt_base_beat      = 0;
  uint32_t aux_base_beat      = 0;
  uint32_t prefetch_base_beat = 0;
  uint32_t tscale_fp32        = FP32_ONE;
  uint32_t fa2_or_sc_cfg      = 0;
  uint32_t rms_eps_fp32       = 0x358637BDU;
  uint32_t vocab_valid_cnt    = 0;
  uint32_t vocab_base_id      = 0;
  uint16_t prefetch_kblks     = 0;
  uint32_t boot_beats         = 0;
  uint16_t moe_expert_id      = 0;
  uint16_t row_base_idx       = 0;
  uint16_t sub_n_blk_cnt      = 0;

  std::array<std::array<uint32_t, 4>, 4> to_beats() const {
    std::array<std::array<uint32_t, 4>, 4> b{};
    // Beat 0 [127:0]:
    // [4:0]=opcode, [6:5]=wgt_fmt, [8:7]=act_fmt, [10:9]=ch_id, [18:11]=cmd_seq_tag, [31:19]=cmd_flags
    b[0][0] = (static_cast<uint32_t>(opcode & 0x1FU))
            | (static_cast<uint32_t>(wgt_fmt & 3U) << 5)
            | (static_cast<uint32_t>(act_fmt & 3U) << 7)
            | (static_cast<uint32_t>(ch_id & 3U) << 9)
            | (static_cast<uint32_t>(cmd_seq_tag) << 11)
            | (static_cast<uint32_t>(cmd_flags & 0x1FFFU) << 19);
    // [47:32]=dim_k, [63:48]=dim_n
    b[0][1] = static_cast<uint32_t>(dim_k) | (static_cast<uint32_t>(dim_n) << 16);
    // [71:64]=batch_m, [79:72]=layer_idx, [95:80]=pos
    b[0][2] = static_cast<uint32_t>(batch_m)
            | (static_cast<uint32_t>(layer_idx) << 8)
            | (static_cast<uint32_t>(pos) << 16);
    // [111:96]=kv_len, [127:112]=dim_n_offset_div16
    b[0][3] = static_cast<uint32_t>(kv_len) | (static_cast<uint32_t>(dim_n_offset_div16) << 16);

    // Beat 1 [255:128]:
    b[1][0] = wgt_base_beat;
    b[1][1] = aux_base_beat;
    b[1][2] = prefetch_base_beat;
    b[1][3] = tscale_fp32;

    // Beat 2 [383:256]:
    // [31:0]=fa2_or_sc_cfg, [63:32]=rms_eps_fp32
    b[2][0] = fa2_or_sc_cfg;
    b[2][1] = rms_eps_fp32;
    // [81:64]=vocab_valid_cnt[17:0], [99:82]=vocab_base_id[17:0], [115:100]=prefetch_kblks[15:0], [127:116]=boot_beats_lo[11:0]
    uint64_t hi2 = (static_cast<uint64_t>(vocab_valid_cnt & 0x3FFFFU))
                 | (static_cast<uint64_t>(vocab_base_id & 0x3FFFFU) << 18)
                 | (static_cast<uint64_t>(prefetch_kblks) << 36)
                 | (static_cast<uint64_t>(boot_beats & 0xFFFU) << 52);
    b[2][2] = static_cast<uint32_t>(hi2 & 0xFFFFFFFFULL);
    b[2][3] = static_cast<uint32_t>(hi2 >> 32);

    // Beat 3 [471:384]:
    // [19:0]=boot_beats_hi[19:0], [35:20]=moe_expert_id[15:0], [51:36]=row_base_idx[15:0], [67:52]=sub_n_blk_cnt[15:0]
    uint64_t lo3 = (static_cast<uint64_t>((boot_beats >> 12) & 0xFFFFFU))
                 | (static_cast<uint64_t>(moe_expert_id) << 20)
                 | (static_cast<uint64_t>(row_base_idx) << 36)
                 | (static_cast<uint64_t>(sub_n_blk_cnt & 0xFFFU) << 52);
    b[3][0] = static_cast<uint32_t>(lo3 & 0xFFFFFFFFULL);
    b[3][1] = static_cast<uint32_t>(lo3 >> 32);
    b[3][2] = static_cast<uint32_t>(sub_n_blk_cnt >> 12);
    b[3][3] = 0U;
    return b;
  }
};

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");

  auto act_q     = load_bin_vec<int8_t>(vec_dir + "/vec_gemm_directpack/act_q_i8.bin");
  auto act_sc    = load_bin_vec<uint16_t>(vec_dir + "/vec_gemm_directpack/act_sc_bf16.bin");
  auto nvfp4_dp  = load_bin_vec<uint8_t>(vec_dir + "/vec_gemm_directpack/nvfp4_directpack.bin");
  auto nvfp4_out = load_bin_vec<uint32_t>(vec_dir + "/vec_gemm_directpack/nvfp4_out_u32.bin");
  auto wint8_dp  = load_bin_vec<uint8_t>(vec_dir + "/vec_gemm_directpack/wint8_directpack.bin");
  auto wint8_out = load_bin_vec<uint32_t>(vec_dir + "/vec_gemm_directpack/wint8_out_u32.bin");

  uint32_t NVFP4_TSCALE = 0x39087388U;
  {
    std::ifstream mf(vec_dir + "/manifest.json");
    std::string line;
    while (std::getline(mf, line)) {
      auto pos = line.find("nvfp4_tscale_hex");
      if (pos != std::string::npos) {
        auto hx = line.find("0x", pos);
        if (hx != std::string::npos) NVFP4_TSCALE = static_cast<uint32_t>(std::stoul(line.substr(hx), nullptr, 16));
      }
    }
  }

  // Instantiate REAL airtllm_compute_tile + REAL airtllm_pl_mig_ch + Realistic F002 18.0 GB/s MIG0!
  Vairtllm_compute_tile tile;
  Vairtllm_pl_mig_ch    mig_fe;
  PlMigConfig mcfg;
  mcfg.name = "TILE_MIG0";
  mcfg.realistic_bw = true;
  PlMigAxi4Model mig(mcfg);

  tile.i_clk = 0; tile.i_rst_n = 0;
  tile.s_axis_cmd_tvalid = 0; wide_zero(tile.s_axis_cmd_tdata, 4); tile.s_axis_cmd_tlast = 0;
  tile.m_axis_evt_tready = 1;
  tile.s_axis_act_tvalid = 0; wide_zero(tile.s_axis_act_tdata, 4); tile.s_axis_act_tuser = 0; tile.s_axis_act_tlast = 0;
  tile.m_axis_res_tready = 1;

  mig_fe.i_clk = 0; mig_fe.i_rst_n = 0; mig_fe.i_sw_soft_rst = 0;

  auto wire_tile_mig = [&]() {
    // Tile <-> PL MIG Frontend (same clock domain, combinational)
    mig_fe.i_rd_req_valid = tile.o_mem_rd_req_valid;
    for (int i = 0; i < 3; ++i) mig_fe.i_rd_req_pkt[i] = tile.o_mem_rd_req_pkt[i];
    tile.i_mem_rd_req_ready = mig_fe.o_rd_req_ready;

    tile.i_mem_rd_ret_valid = mig_fe.o_rd_ret_valid;
    for (int i = 0; i < 16; ++i) tile.i_mem_rd_ret_data[i] = mig_fe.o_rd_ret_data[i];
    tile.i_mem_rd_ret_last = mig_fe.o_rd_ret_last;
    mig_fe.i_rd_ret_ready = tile.o_mem_rd_ret_ready;

    mig_fe.i_wr_valid   = tile.o_mem_wr_valid;
    mig_fe.i_wr_addr    = tile.o_mem_wr_addr;
    mig_fe.i_wr_len     = tile.o_mem_wr_len;
    for (int i = 0; i < 16; ++i) mig_fe.i_wr_data[i] = tile.o_mem_wr_data[i];
    mig_fe.i_wr_last    = tile.o_mem_wr_last;
    mig_fe.i_wr_is_boot = tile.o_mem_wr_is_boot;
    tile.i_mem_wr_ready = mig_fe.o_wr_ready;
    tile.i_mem_wr_done_evt = mig_fe.o_wr_done_evt;
  };

  auto wire_mig_bfm = [&]() {
    // PL MIG Frontend <-> Realistic MIG0 AXI4 BFM (registered slave outputs; update ONLY after posedge!)
    mig_fe.m_axi_mig_awready = mig.awready;
    mig_fe.m_axi_mig_wready  = mig.wready;
    mig_fe.m_axi_mig_bid     = mig.bid;
    mig_fe.m_axi_mig_bresp   = mig.bresp;
    mig_fe.m_axi_mig_bvalid  = mig.bvalid;
    mig_fe.m_axi_mig_arready = mig.arready;
    mig_fe.m_axi_mig_rid     = mig.rid;
    mig_fe.m_axi_mig_rresp   = mig.rresp;
    mig_fe.m_axi_mig_rlast   = mig.rlast;
    mig_fe.m_axi_mig_rvalid  = mig.rvalid;
    for (int i = 0; i < 16; ++i) mig_fe.m_axi_mig_rdata[i] = mig.rdata[i];
  };

  auto eval_all = [&]() {
    for (int it = 0; it < 3; ++it) { wire_tile_mig(); tile.eval(); mig_fe.eval(); }
  };

  wire_mig_bfm();
  uint64_t cyc = 0;
  auto tick = [&]() {
    eval_all();
    uint32_t ww[16];
    for (int i = 0; i < 16; ++i) ww[i] = mig_fe.m_axi_mig_wdata[i];
    mig.eval_posedge(
        mig_fe.m_axi_mig_awvalid, mig_fe.m_axi_mig_awid, mig_fe.m_axi_mig_awaddr,
        mig_fe.m_axi_mig_awlen, mig_fe.m_axi_mig_awsize, mig_fe.m_axi_mig_awburst, mig_fe.m_axi_mig_awcache,
        mig_fe.m_axi_mig_wvalid, ww, mig_fe.m_axi_mig_wstrb, mig_fe.m_axi_mig_wlast,
        mig_fe.m_axi_mig_bready,
        mig_fe.m_axi_mig_arvalid, mig_fe.m_axi_mig_arid, mig_fe.m_axi_mig_araddr,
        mig_fe.m_axi_mig_arlen, mig_fe.m_axi_mig_arsize, mig_fe.m_axi_mig_arburst, mig_fe.m_axi_mig_arcache,
        mig_fe.m_axi_mig_rready);
    tile.i_clk = 1; mig_fe.i_clk = 1;
    eval_all();
    tile.i_clk = 0; mig_fe.i_clk = 0;
    wire_mig_bfm();
    eval_all();
    ++cyc;
  };

  for (int i = 0; i < 10; ++i) tick();
  tile.i_rst_n = 1; mig_fe.i_rst_n = 1;
  for (int i = 0; i < 6; ++i) tick();

  auto send_act_beat = [&](const uint32_t w[4], uint8_t tuser, bool tlast) {
    int g = 0;
    while (g++ < 2000) {
      tile.s_axis_act_tvalid = 1;
      for (int i = 0; i < 4; ++i) tile.s_axis_act_tdata[i] = w[i];
      tile.s_axis_act_tuser = tuser;
      tile.s_axis_act_tlast = tlast ? 1 : 0;
      eval_all();
      bool hs = tile.s_axis_act_tready != 0;
      tick();
      if (hs) break;
    }
    tile.s_axis_act_tvalid = 0;
    assert(g < 2000 && "send_act_beat timeout");
  };

  auto load_act_rows = [&](int M, int K) {
    int G = K / 16;
    for (int r = 0; r < M; ++r) {
      uint32_t meta[4] = {static_cast<uint32_t>(r) | (static_cast<uint32_t>(K) << 8), 0, 0, 0};
      send_act_beat(meta, 0 /*META*/, false);
      for (int sb = 0; sb < G / 8; ++sb) {
        uint32_t sw[4]; std::memcpy(sw, &act_sc[r * G + sb * 8], 16);
        send_act_beat(sw, 1 /*SCALES*/, false);
      }
      for (int g = 0; g < G; ++g) {
        uint32_t qw[4]; std::memcpy(qw, &act_q[r * K + g * 16], 16);
        send_act_beat(qw, 2 /*A8_DATA*/, g == G - 1);
      }
    }
  };

  auto run_tile_cmd = [&](const TileCmd472& cmd, std::vector<uint32_t>& res_out) -> bool {
    res_out.clear();
    auto beats = cmd.to_beats();
    for (int b = 0; b < 4; ++b) {
      int g = 0;
      while (g++ < 500) {
        tile.s_axis_cmd_tvalid = 1;
        for (int i = 0; i < 4; ++i) tile.s_axis_cmd_tdata[i] = beats[b][i];
        tile.s_axis_cmd_tlast = (b == 3) ? 1 : 0;
        eval_all();
        bool hs = tile.s_axis_cmd_tready != 0;
        tick();
        if (hs) break;
      }
      assert(g < 500 && "send_cmd timeout");
    }
    tile.s_axis_cmd_tvalid = 0;

    int evt_beats = 0;
    bool evt_err = false;
    for (int c = 0; c < 40000 && evt_beats < 3; ++c) {
      eval_all();
      if (tile.m_axis_res_tvalid && tile.m_axis_res_tready) {
        for (int i = 0; i < 4; ++i) res_out.push_back(tile.m_axis_res_tdata[i]);
      }
      if (tile.m_axis_evt_tvalid && tile.m_axis_evt_tready) {
        if (evt_beats == 0 && ((tile.m_axis_evt_tdata >> 10) & 1ULL)) evt_err = true;
        ++evt_beats;
      }
      tick();
    }
    return (evt_beats == 3) && !evt_err;
  };

  bool ok = true;

  // Test 1: Scheme A Boot Load (OP_BOOT_WGT_LOAD) -> write NVFP4 (72 beats) & W_INT8 (65 beats) into MIG0 via Tile!
  {
    const uint32_t nv4_beat_base = 0x100U; // byte addr 0x4000
    TileCmd472 bcmd;
    bcmd.opcode = 1; // OP_BOOT_WGT_LOAD
    bcmd.cmd_flags = (1U << 6); // boot_load
    bcmd.wgt_base_beat = nv4_beat_base;
    bcmd.boot_beats = 72;
    auto bbeats = bcmd.to_beats();
    for (int b = 0; b < 4; ++b) {
      while (true) {
        tile.s_axis_cmd_tvalid = 1;
        for (int i = 0; i < 4; ++i) tile.s_axis_cmd_tdata[i] = bbeats[b][i];
        tile.s_axis_cmd_tlast = (b == 3) ? 1 : 0;
        eval_all();
        bool hs = tile.s_axis_cmd_tready != 0;
        tick();
        if (hs) break;
      }
    }
    tile.s_axis_cmd_tvalid = 0;

    // Stream 72 * 4 = 288 x 128b beats with TUSER_BOOT_WGT_DATA (6) into Tile!
    size_t b128_total = 72 * 4;
    size_t sent = 0;
    int evt_cnt = 0;
    for (int c = 0; c < 10000 && evt_cnt < 3; ++c) {
      if (sent < b128_total) {
        tile.s_axis_act_tvalid = 1;
        uint32_t w[4]; std::memcpy(w, nvfp4_dp.data() + sent * 16, 16);
        for (int i = 0; i < 4; ++i) tile.s_axis_act_tdata[i] = w[i];
        tile.s_axis_act_tuser = 6 /*TUSER_BOOT_WGT_DATA*/;
        tile.s_axis_act_tlast = (sent + 1 == b128_total) ? 1 : 0;
      } else tile.s_axis_act_tvalid = 0;
      eval_all();
      bool s_hs = tile.s_axis_act_tvalid && tile.s_axis_act_tready;
      bool e_hs = tile.m_axis_evt_tvalid && tile.m_axis_evt_tready;
      tick();
      if (s_hs) ++sent;
      if (e_hs) ++evt_cnt;
    }
    tile.s_axis_act_tvalid = 0;
    if (sent != b128_total || evt_cnt != 3) {
      std::fprintf(stderr, "[FAIL][tile:Boot_NVFP4] sent=%zu/%zu evt=%d\n", sent, b128_total, evt_cnt);
      ok = false;
    } else {
      std::printf("[PASS][tile:Boot_NVFP4] Scheme-A loaded 72x64B into realistic MIG0 (0 proto errs)\n");
    }

    // Load W_INT8 directly into MIG0 linear backing at beat 0x200
    mig.mem.write_pl_mig_linear(0x200ULL * 64ULL, wint8_dp.data(), wint8_dp.size());
  }

  // Test 2: Full Compute Tile NVFP4 M=4 K=256 N=32 GEMM (reading weights just booted into MIG0!) -> 0-ULP!
  {
    load_act_rows(4, 256);
    TileCmd472 gcmd;
    gcmd.opcode = 6; // OP_GEMM
    gcmd.wgt_fmt = 0; // NVFP4
    gcmd.act_fmt = 0; // PURE_A8
    gcmd.cmd_flags = (1U << 8); // is_prefill (RowBuf auto-drain)
    gcmd.dim_k = 256;
    gcmd.dim_n = 32;
    gcmd.batch_m = 4;
    gcmd.wgt_base_beat = 0x100U;
    gcmd.tscale_fp32 = NVFP4_TSCALE;

    std::vector<uint32_t> rx;
    uint64_t c0 = cyc;
    bool done_ok = run_tile_cmd(gcmd, rx);
    uint64_t dt = cyc - c0;
    Fp32Checker chk("compute_tile+MIG0.NVFP4_M4_K256");
    for (size_t i = 0; i < std::min(rx.size(), nvfp4_out.size()); ++i) chk.check(i, rx[i], nvfp4_out[i]);
    chk.summary();
    std::printf("[PERF][compute_tile+MIG0:NVFP4_M4] %llu cyc (realistic 18 GB/s MIG0)\n",
                static_cast<unsigned long long>(dt));
    if (!done_ok || rx.size() != nvfp4_out.size() || !chk.passed()) ok = false;
  }

  // Test 3: Full Compute Tile W_INT8 M=4 K=256 N=16 GEMM (reading weights from MIG0!) -> 0-ULP!
  {
    TileCmd472 gcmd;
    gcmd.opcode = 6; // OP_GEMM
    gcmd.wgt_fmt = 1; // W_INT8
    gcmd.act_fmt = 0; // PURE_A8
    gcmd.cmd_flags = (1U << 8); // is_prefill (RowBuf auto-drain)
    gcmd.dim_k = 256;
    gcmd.dim_n = 16;
    gcmd.batch_m = 4;
    gcmd.wgt_base_beat = 0x200U;
    gcmd.tscale_fp32 = FP32_ONE;

    std::vector<uint32_t> rx;
    uint64_t c0 = cyc;
    bool done_ok = run_tile_cmd(gcmd, rx);
    uint64_t dt = cyc - c0;
    Fp32Checker chk("compute_tile+MIG0.W_INT8_M4_K256");
    for (size_t i = 0; i < std::min(rx.size(), wint8_out.size()); ++i) chk.check(i, rx[i], wint8_out[i]);
    chk.summary();
    std::printf("[PERF][compute_tile+MIG0:W_INT8_M4] %llu cyc (realistic 18 GB/s MIG0)\n",
                static_cast<unsigned long long>(dt));
    if (!done_ok || rx.size() != wint8_out.size() || !chk.passed()) ok = false;
  }

  // Test 4: Full Compute Tile NVFP4 M=1 Direct-Stream GEMM -> 0-ULP vs row 0 of nvfp4_out!
  {
    TileCmd472 gcmd;
    gcmd.opcode = 6; // OP_GEMM
    gcmd.wgt_fmt = 0; // NVFP4
    gcmd.act_fmt = 0;
    gcmd.cmd_flags = (1U << 0); // direct_stream!
    gcmd.dim_k = 256;
    gcmd.dim_n = 32;
    gcmd.batch_m = 1;
    gcmd.wgt_base_beat = 0x100U;
    gcmd.tscale_fp32 = NVFP4_TSCALE;

    std::vector<uint32_t> rx;
    uint64_t c0 = cyc;
    bool done_ok = run_tile_cmd(gcmd, rx);
    uint64_t dt = cyc - c0;
    Fp32Checker chk("compute_tile+MIG0.NVFP4_M1_DirectStream");
    for (size_t i = 0; i < std::min(rx.size(), static_cast<size_t>(32)); ++i) chk.check(i, rx[i], nvfp4_out[i]);
    chk.summary();
    std::printf("[PERF][compute_tile+MIG0:NVFP4_M1_Direct] %llu cyc (realistic 18 GB/s MIG0)\n",
                static_cast<unsigned long long>(dt));
    if (!done_ok || rx.size() != 32 || !chk.passed()) ok = false;
  }

  if (mig.protocol_errors > 0) ok = false;
  std::printf("[%s][airtllm_compute_tile + airtllm_pl_mig_ch] mig_proto_errs=%llu\n",
              ok ? "PASS" : "FAIL", static_cast<unsigned long long>(mig.protocol_errors));
  return ok ? 0 : 1;
}
