#include "Vairtllm_fused_mlp.h"
#include "Vairtllm_fp32_stream_pipe.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

using namespace airtllm_sim;

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_fused_mlp_shortconv/";

  auto sw_gate = load_bin_vec<uint32_t>(base + "swiglu_gate_u32.bin");
  auto sw_up   = load_bin_vec<uint32_t>(base + "swiglu_up_u32.bin");
  auto sw_q    = load_bin_vec<int8_t>(base + "swiglu_q_i8.bin");
  auto sw_sc   = load_bin_vec<uint16_t>(base + "swiglu_sc_bf16.bin");

  auto sc_w    = load_bin_vec<uint32_t>(base + "sc_w_planar_3x64_u32.bin");
  auto sc_b    = load_bin_vec<uint32_t>(base + "sc_b_4x64_u32.bin");
  auto sc_c    = load_bin_vec<uint32_t>(base + "sc_c_4x64_u32.bin");
  auto sc_x    = load_bin_vec<uint32_t>(base + "sc_x_4x64_u32.bin");
  auto sc_q    = load_bin_vec<int8_t>(base + "sc_q_4x64_i8.bin");
  auto sc_sc   = load_bin_vec<uint16_t>(base + "sc_sc_4x4_bf16.bin");
  auto sc_f_st = load_bin_vec<uint32_t>(base + "sc_final_state_planar_2x64_u32.bin");

  Vairtllm_fused_mlp       fu;
  Vairtllm_fp32_stream_pipe fp;

  fu.i_clk = 0; fu.i_rst_n = 0; fu.i_sw_soft_rst = 0;
  fu.i_fu_cmd_valid = 0; wide_zero(fu.i_fu_cmd_word, 3);
  fu.i_fu_sub_ready = 1; fu.i_fu_sub_done = 0; fu.i_fu_sub_err = 0;
  fu.i_pf_row_rd_data = 0; fu.i_pf_row_rd_valid = 0;
  fu.m_axis_scratch_wr_tready = 1;
  fu.i_fa_qwr_start = 0; fu.i_fa_qwr_row_base = 0; fu.i_fa_qwr_rows = 0; fu.i_fa_qwr_dim_k = 0;
  fu.s_axis_fa_tvalid = 0; wide_zero(fu.s_axis_fa_tdata, 4); fu.s_axis_fa_tuser = 0; fu.s_axis_fa_tlast = 0;
  fu.i_sc_rd_req_ready = 1; fu.i_sc_rd_valid = 0; wide_zero(fu.i_sc_rd_data, 4); fu.i_sc_rd_last = 0;
  fu.i_sc_wr_ready = 1;

  fp.i_clk = 0; fp.i_rst_n = 0;
  fp.s_axis_fa2_tvalid = 0; wide_zero(fp.s_axis_fa2_tdata, 6); fp.s_axis_fa2_tlast = 0; fp.m_axis_fa2_tready = 1;
  fp.s_axis_qkn_tvalid = 0; wide_zero(fp.s_axis_qkn_tdata, 8); fp.s_axis_qkn_tlast = 0; fp.m_axis_qkn_tready = 1;

  auto wire_comb = [&]() {
    fp.s_axis_fu_tvalid = fu.m_axis_math_req_tvalid;
    for (int i = 0; i < 3; ++i) fp.s_axis_fu_tdata[i] = fu.m_axis_math_req_tdata[i];
    fp.s_axis_fu_tlast  = fu.m_axis_math_req_tlast;
    fu.m_axis_math_req_tready = fp.s_axis_fu_tready;

    fu.s_axis_math_res_tvalid = fp.m_axis_fu_tvalid;
    fu.s_axis_math_res_tdata  = fp.m_axis_fu_tdata;
    fu.s_axis_math_res_tlast  = fp.m_axis_fu_tlast;
    fp.m_axis_fu_tready = fu.s_axis_math_res_tready;
  };
  auto eval_all = [&]() { for (int it = 0; it < 3; ++it) { wire_comb(); fu.eval(); fp.eval(); } };
  auto tick = [&]() {
    eval_all();
    fu.i_clk = 1; fp.i_clk = 1; eval_all();
    fu.i_clk = 0; fp.i_clk = 0; eval_all();
  };

  for (int i = 0; i < 8; ++i) tick();
  fu.i_rst_n = 1; fp.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) tick();

  bool ok = true;

  // Emulate row_buf (2-cycle read latency, 64b word = {odd, even}) and DDR state/weights for ShortConv!
  std::vector<uint64_t> row_buf(8192, 0ULL);
  std::deque<std::pair<int, uint64_t>> rd_pipe;
  auto step_with_rowbuf = [&](int cyc_now) {
    eval_all();
    if (fu.o_pf_row_rd_en) {
      rd_pipe.push_back({cyc_now + 2, row_buf[fu.o_pf_row_rd_addr & 0x1FFFU]});
    }
    if (!rd_pipe.empty() && rd_pipe.front().first == cyc_now) {
      fu.i_pf_row_rd_valid = 1;
      fu.i_pf_row_rd_data  = rd_pipe.front().second;
      rd_pipe.pop_front();
    } else {
      fu.i_pf_row_rd_valid = 0;
    }
    tick();
  };

  // Test 1: OP_FUSED_MLP SwiGLU M=1 N_inter=128 (4 n_blks of 32) -> 0-ULP vs swiglu_q_i8 & swiglu_sc_bf16!
  {
    std::fill(row_buf.begin(), row_buf.end(), 0ULL);
    rd_pipe.clear();
    // Send 4-beat 96b command for OP_FUSED_MLP (opcode=8, NVFP4, M=1, dim_k=128, dim_n=128)
    uint32_t cbeats[4][3] = {};
    // B0: [4:0]=8, [37:22]=128(dim_k), [53:38]=128(dim_n), [61:54]=1(M), [95:94]=0
    cbeats[0][0] = 8U | (128U << 22);
    cbeats[0][1] = (128U >> 10) | (128U << 6) | (1U << 22);
    cbeats[0][2] = 0U;
    cbeats[1][2] = (1U << 30);
    cbeats[2][0] = 0x3F803F80U; // tscales = 1.0
    cbeats[2][2] = (2U << 30);
    cbeats[3][2] = (3U << 30);

    int cyc = 0;
    for (int b = 0; b < 4; ++b) {
      while (true) {
        fu.i_fu_cmd_valid = 1;
        for (int i = 0; i < 3; ++i) fu.i_fu_cmd_word[i] = cbeats[b][i];
        eval_all();
        bool hs = fu.o_fu_cmd_ready != 0;
        step_with_rowbuf(cyc++);
        if (hs) break;
      }
    }
    fu.i_fu_cmd_valid = 0;

    // Respond to sub-GEMMs: interleaved W_g[nb], W_u[nb] (load gate/up into row_buf!), then W_down!
    int sub_cnt = 0;
    int sub_beat = 0;
    int sub_done_delay = -1;
    std::vector<uint16_t> got_sc;
    std::vector<int8_t>   got_q;
    bool done_ok = false;

    for (int step = 0; step < 6000 && !done_ok; ++step) {
      fu.i_fu_sub_done = (sub_done_delay == 0) ? 1 : 0;
      if (sub_done_delay >= 0) --sub_done_delay;

      eval_all();
      if (fu.o_fu_sub_valid && fu.i_fu_sub_ready) {
        if (++sub_beat == 4) {
          sub_beat = 0;
          // Populate row_buf for combined [W_g, W_u] sub-GEMM (sub_cnt = 0..3):
          //   slot = sub_cnt & 1: slot 0 -> gate pairs 0..15, up pairs 16..31
          //                       slot 1 -> gate pairs 32..47, up pairs 48..63
          if (sub_cnt < 4) {
            int nb = sub_cnt;
            int slot_pair_base = (nb & 1) ? 32 : 0;
            for (int p = 0; p < 16; ++p) {
              row_buf[slot_pair_base + p] =
                  static_cast<uint64_t>(sw_gate[nb * 32 + p * 2])
                | (static_cast<uint64_t>(sw_gate[nb * 32 + p * 2 + 1]) << 32);
              row_buf[slot_pair_base + 16 + p] =
                  static_cast<uint64_t>(sw_up[nb * 32 + p * 2])
                | (static_cast<uint64_t>(sw_up[nb * 32 + p * 2 + 1]) << 32);
            }
          }
          ++sub_cnt;
          sub_done_delay = 2;
        }
      }
      if (fu.m_axis_scratch_wr_tvalid && fu.m_axis_scratch_wr_tready) {
        uint8_t u = fu.m_axis_scratch_wr_tuser;
        uint32_t w[4]; for (int i = 0; i < 4; ++i) w[i] = fu.m_axis_scratch_wr_tdata[i];
        if (u == 1) {
          uint16_t s8[8]; std::memcpy(s8, w, 16);
          for (int i = 0; i < 8; ++i) got_sc.push_back(s8[i]);
        } else if (u == 2) {
          int8_t q16[16]; std::memcpy(q16, w, 16);
          for (int i = 0; i < 16; ++i) got_q.push_back(q16[i]);
        }
      }
      if (fu.o_fu_cmd_done) done_ok = true;
      step_with_rowbuf(cyc++);
    }

    size_t sc_mm = 0, q_mm = 0;
    for (size_t i = 0; i < std::min(got_sc.size(), sw_sc.size()); ++i) if (got_sc[i] != sw_sc[i]) ++sc_mm;
    for (size_t i = 0; i < std::min(got_q.size(),  sw_q.size());  ++i) if (got_q[i]  != sw_q[i])  ++q_mm;
    bool p1 = done_ok && (got_sc.size() == sw_sc.size()) && (got_q.size() == sw_q.size()) && (sc_mm == 0) && (q_mm == 0);
    std::printf("[%s][fused_mlp:SwiGLU_M1_N128] done=%d subs=%d sc=%zu/%zu(mm=%zu) q=%zu/%zu(mm=%zu)\n",
                p1 ? "PASS" : "FAIL", done_ok ? 1 : 0, sub_cnt, got_sc.size(), sw_sc.size(), sc_mm, got_q.size(), sw_q.size(), q_mm);
    ok &= p1;
  }

  // Test 2: OP_FUSED_SHORTCONV 4-step causal evolution (H=64) -> 0-ULP vs sc_q_4x64_i8, sc_sc_4x4_bf16, sc_final_state!
  {
    // Linear DDR backing starting at 0x4000:
    //   [0..63]    = s0 (0x4000..0x40FC)
    //   [64..127]  = s1 (0x4100..0x41FC)
    //   [128..319] = w0, w1, w2 (0x4200..0x44FC)
    std::vector<uint32_t> ddr_mem(320, 0U);
    for (size_t i = 0; i < 192; ++i) ddr_mem[128 + i] = sc_w[i];
    size_t tot_sc_mm = 0, tot_q_mm = 0;
    int cyc = 0;
    for (int st = 0; st < 4; ++st) {
      std::fill(row_buf.begin(), row_buf.end(), 0ULL);
      rd_pipe.clear();
      // In-proj writes [B(0..63), C(64..127), x(128..191)] into row 0 (pairs 0..95)
      for (int i = 0; i < 32; ++i) {
        row_buf[i]      = static_cast<uint64_t>(sc_b[st * 64 + i * 2]) | (static_cast<uint64_t>(sc_b[st * 64 + i * 2 + 1]) << 32);
        row_buf[32 + i] = static_cast<uint64_t>(sc_c[st * 64 + i * 2]) | (static_cast<uint64_t>(sc_c[st * 64 + i * 2 + 1]) << 32);
        row_buf[64 + i] = static_cast<uint64_t>(sc_x[st * 64 + i * 2]) | (static_cast<uint64_t>(sc_x[st * 64 + i * 2 + 1]) << 32);
      }

      uint32_t cbeats[4][3] = {};
      // opcode=9 (OP_FUSED_SHORTCONV), dim_k=64, dim_n=64, batch_m=1
      cbeats[0][0] = 9U | (64U << 22);
      cbeats[0][1] = (64U << 6) | (1U << 22);
      cbeats[1][1] = 0x100U; // aux_base_beat = 0x100 (byte 0x4000)
      cbeats[1][2] = (1U << 30);
      cbeats[2][0] = 0x3F803F80U;
      // fa2_or_sc_cfg: [15:0]=H_tile(64), [23:16]=conv_w_off_64b(8), [24]=clear_state_pos0 (1 on step 0)
      cbeats[2][1] = 64U | (8U << 16) | ((st == 0) ? (1U << 24) : 0U);
      cbeats[2][2] = (2U << 30);
      cbeats[3][2] = (3U << 30);

      for (int b = 0; b < 4; ++b) {
        while (true) {
          fu.i_fu_cmd_valid = 1;
          for (int i = 0; i < 3; ++i) fu.i_fu_cmd_word[i] = cbeats[b][i];
          eval_all();
          bool hs = fu.o_fu_cmd_ready != 0;
          step_with_rowbuf(cyc++);
          if (hs) break;
        }
      }
      fu.i_fu_cmd_valid = 0;

      // Serve sub-GEMMs + ShortConv DDR reads (addr-indexed into ddr_mem @ 0x4000) & state writeback!
      int sub_beat = 0, sub_done_delay = -1;
      std::deque<std::pair<std::array<uint32_t, 4>, bool>> sc_rd_q;
      size_t wr_off_in_seg = 0;
      std::vector<uint16_t> got_sc;
      std::vector<int8_t>   got_q;
      bool done_ok = false;

      for (int s = 0; s < 12000 && !done_ok; ++s) {
        fu.i_fu_sub_done = (sub_done_delay == 0) ? 1 : 0;
        if (sub_done_delay >= 0) --sub_done_delay;

        if (!sc_rd_q.empty()) {
          fu.i_sc_rd_valid = 1;
          for (int i = 0; i < 4; ++i) fu.i_sc_rd_data[i] = sc_rd_q.front().first[i];
          fu.i_sc_rd_last = sc_rd_q.front().second ? 1 : 0;
        } else {
          fu.i_sc_rd_valid = 0; fu.i_sc_rd_last = 0;
        }

        eval_all();
        if (fu.o_fu_sub_valid && fu.i_fu_sub_ready) {
          if (++sub_beat == 4) { sub_beat = 0; sub_done_delay = 2; }
        }
        if (fu.o_sc_rd_req_valid && fu.i_sc_rd_req_ready) {
          uint64_t addr = static_cast<uint64_t>(fu.o_sc_rd_req_pkt[0])
                        | (static_cast<uint64_t>(fu.o_sc_rd_req_pkt[1] & 0xFFU) << 32);
          uint16_t nb64 = static_cast<uint16_t>((fu.o_sc_rd_req_pkt[1] >> 8) & 0xFFFFU);
          size_t base_w = static_cast<size_t>((addr - 0x4000ULL) / 4ULL);
          size_t n128 = static_cast<size_t>(nb64) * 4;
          for (size_t bi = 0; bi < n128; ++bi) {
            std::array<uint32_t, 4> beat{};
            for (int k = 0; k < 4; ++k) beat[k] = ddr_mem[base_w + bi * 4 + k];
            sc_rd_q.push_back({beat, (bi + 1 == n128)});
          }
        }
        if (fu.i_sc_rd_valid && fu.o_sc_rd_ready) sc_rd_q.pop_front();
        if (fu.o_sc_wr_valid && fu.i_sc_wr_ready) {
          uint64_t waddr = fu.o_sc_wr_addr;
          size_t base_w = static_cast<size_t>((waddr - 0x4000ULL) / 4ULL);
          for (int i = 0; i < 4; ++i) {
            if (base_w + wr_off_in_seg + i < ddr_mem.size())
              ddr_mem[base_w + wr_off_in_seg + i] = fu.o_sc_wr_data[i];
          }
          wr_off_in_seg += 4;
          if (fu.o_sc_wr_last) wr_off_in_seg = 0;
        }
        if (fu.m_axis_scratch_wr_tvalid && fu.m_axis_scratch_wr_tready) {
          uint8_t u = fu.m_axis_scratch_wr_tuser;
          uint32_t w[4]; for (int i = 0; i < 4; ++i) w[i] = fu.m_axis_scratch_wr_tdata[i];
          if (u == 1) {
            uint16_t s8[8]; std::memcpy(s8, w, 16);
            for (int i = 0; i < 4; ++i) got_sc.push_back(s8[i]);
          } else if (u == 2) {
            int8_t q16[16]; std::memcpy(q16, w, 16);
            for (int i = 0; i < 16; ++i) got_q.push_back(q16[i]);
          }
        }
        if (fu.o_fu_cmd_done) done_ok = true;
        step_with_rowbuf(cyc++);
      }
      if (!done_ok || got_sc.size() != 4 || got_q.size() != 64) {
        std::fprintf(stderr, "  [ShortConv step %d] done=%d got_sc=%zu got_q=%zu\n",
                     st, done_ok ? 1 : 0, got_sc.size(), got_q.size());
        tot_q_mm += 64;
      } else {
        for (size_t i = 0; i < 4; ++i)  if (got_sc[i] != sc_sc[st * 4 + i]) ++tot_sc_mm;
        for (size_t i = 0; i < 64; ++i) if (got_q[i]  != sc_q[st * 64 + i]) ++tot_q_mm;
      }
    }

    size_t st_mm = 0;
    for (size_t i = 0; i < 128; ++i) if (ddr_mem[i] != sc_f_st[i]) ++st_mm;
    bool p2 = (tot_sc_mm == 0 && tot_q_mm == 0 && st_mm == 0);
    std::printf("[%s][fused_mlp:ShortConv_k3_4Step] sc_mm=%zu q_mm=%zu final_state_mm=%zu\n",
                p2 ? "PASS" : "FAIL", tot_sc_mm, tot_q_mm, st_mm);
    ok &= p2;
  }

  return ok ? 0 : 1;
}
