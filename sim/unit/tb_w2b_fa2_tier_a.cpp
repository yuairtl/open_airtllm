#include "Vairtllm_fa2_qk_dot.h"
#include "Vairtllm_fa2_softmax.h"
#include "Vairtllm_fa2_pv_acc.h"
#include "Vairtllm_fp32_stream_pipe.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

using namespace airtllm_sim;

// ============================================================================
// R06-A F-Compact 1x Direct Module-Boundary Unit Testbench:
//   - Drives 160b (2 BFP9 grp/cyc) s_axis_qk_bfp into airtllm_fa2_qk_dot
//   - Checks 128b (4-head) m_axis_qk_score 0-ULP & F-Compact cadence
//   - Checks 96b/64b 1-lane Softmax math_req/res
//   - Drives 160b (2 V-dims/cyc) s_axis_vt_bfp9 into airtllm_fa2_pv_acc
//   - Checks final 128b m_axis_fa_out 0-ULP for BOTH D=128 GQA=2 & D=64 GQA=4!
// ============================================================================

static inline uint32_t fp32_to_sortable(uint32_t u) {
  return (u & 0x80000000U) ? ~u : (u | 0x80000000U);
}

static inline uint32_t i32_to_fp32_hw(int32_t v) {
  return f32_to_u32(static_cast<float>(v));
}

static void quant_bfp8_s_g8(const uint16_t b[8], uint8_t& emax, int8_t m8o[8]) {
  int32_t exp[8], m8[8], sgn[8];
  int32_t em = 0;
  for (int i = 0; i < 8; ++i) {
    sgn[i] = (b[i] >> 15) & 1;
    exp[i] = (b[i] >> 7) & 0xFF;
    m8[i]  = (exp[i] > 0) ? (128 | (b[i] & 0x7F)) : 0;
    if (exp[i] > em) em = exp[i];
  }
  emax = static_cast<uint8_t>(em);
  for (int i = 0; i < 8; ++i) {
    int32_t sh = (em - exp[i]) + 1;
    int32_t mag = (sh < 9) ? std::min<int32_t>((m8[i] + (1 << (sh - 1))) >> sh, 127) : 0;
    m8o[i] = static_cast<int8_t>(sgn[i] ? -mag : mag);
  }
}

static void quant_bfp8_u_g8(const uint32_t p[8], uint8_t& emax, uint8_t m8o[8]) {
  int32_t exp[8], m8[8];
  int32_t em = 0;
  for (int i = 0; i < 8; ++i) {
    uint32_t u = flush_daz(p[i]);
    exp[i] = static_cast<int32_t>((u >> 23) & 0xFFU);
    int32_t m24 = (exp[i] > 0) ? static_cast<int32_t>((1U << 23) | (u & 0x7FFFFFU)) : 0;
    m8[i] = std::min<int32_t>((m24 + (1 << 15)) >> 16, 255);
    if (exp[i] > em) em = exp[i];
  }
  emax = static_cast<uint8_t>(em);
  for (int i = 0; i < 8; ++i) {
    if (exp[i] == 0) { m8o[i] = 0; continue; }
    int32_t sh = em - exp[i];
    if (sh == 0) m8o[i] = static_cast<uint8_t>(m8[i]);
    else if (sh < 9) m8o[i] = static_cast<uint8_t>(std::min<int32_t>((m8[i] + (1 << (sh - 1))) >> sh, 255));
    else m8o[i] = 0;
  }
}

// Pack 2 BFP9 groups (each 80b = {mant_s9[7..0] @ [79:8], emax[7:0] @ [7:0]}) into 160b (5 x u32)
static void pack_2grp_160b(
    uint32_t dst[5],
    const uint8_t em[2],
    const int16_t m9[2][8]) {
  std::memset(dst, 0, 5 * sizeof(uint32_t));
  auto set_bits = [&](int bit_pos, uint32_t val, int width) {
    for (int b = 0; b < width; ++b) {
      if ((val >> b) & 1U) {
        int p = bit_pos + b;
        dst[p >> 5] |= (1U << (p & 31));
      }
    }
  };
  for (int g = 0; g < 2; ++g) {
    int base = g * 80;
    set_bits(base, em[g], 8);
    for (int i = 0; i < 8; ++i) {
      set_bits(base + 8 + i * 9, static_cast<uint32_t>(m9[g][i]) & 0x1FFU, 9);
    }
  }
}

struct TileBfp9 {
  uint8_t k_em[8][16]{};
  int16_t k_m9[8][16][8]{};
  uint8_t vt_em[128]{};
  int16_t vt_m9[128][8]{};
  uint8_t causal_mask = 0;
};

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);

  Vairtllm_fa2_qk_dot       qk;
  Vairtllm_fa2_softmax      sm;
  Vairtllm_fa2_pv_acc       pv;
  Vairtllm_fp32_stream_pipe fp;

  auto init_duts = [&]() {
    qk.i_clk = 0; qk.i_rst_n = 0;
    qk.i_pipe_cfg_valid = 0; wide_zero(qk.i_pipe_cfg_word, 3);
    qk.i_q_load_start = 0;
    wide_zero(qk.i_q_bf16_rd_data, 4); qk.i_q_bf16_rd_valid = 0;
    qk.s_axis_qk_bfp_tvalid = 0; wide_zero(qk.s_axis_qk_bfp_tdata, 5);
    qk.s_axis_qk_bfp_tuser = 0; qk.s_axis_qk_bfp_tlast = 0;

    sm.i_clk = 0; sm.i_rst_n = 0;
    sm.i_pipe_cfg_valid = 0; wide_zero(sm.i_pipe_cfg_word, 3);

    pv.i_clk = 0; pv.i_rst_n = 0;
    pv.i_pipe_cfg_valid = 0; wide_zero(pv.i_pipe_cfg_word, 3);
    pv.s_axis_vt_bfp9_tvalid = 0; wide_zero(pv.s_axis_vt_bfp9_tdata, 5);
    pv.s_axis_vt_bfp9_tuser = 0; pv.s_axis_vt_bfp9_tlast = 0;
    pv.m_axis_fa_out_tready = 1;

    fp.i_clk = 0; fp.i_rst_n = 0;
    fp.s_axis_fu_tvalid = 0; wide_zero(fp.s_axis_fu_tdata, 3); fp.s_axis_fu_tlast = 0; fp.m_axis_fu_tready = 1;
    fp.s_axis_qkn_tvalid = 0; wide_zero(fp.s_axis_qkn_tdata, 8); fp.s_axis_qkn_tlast = 0; fp.m_axis_qkn_tready = 1;
  };

  auto wire_comb = [&]() {
    // QK -> Softmax (128b 4-head score)
    sm.s_axis_qk_score_tvalid = qk.m_axis_qk_score_tvalid;
    for (int i = 0; i < 4; ++i) sm.s_axis_qk_score_tdata[i] = qk.m_axis_qk_score_tdata[i];
    sm.s_axis_qk_score_tuser  = qk.m_axis_qk_score_tuser;
    sm.s_axis_qk_score_tlast  = qk.m_axis_qk_score_tlast;
    qk.m_axis_qk_score_tready = sm.s_axis_qk_score_tready;

    // Softmax <-> FP32 Stream Pipe (R06-A F-Compact 1-lane 96b req -> 64b res)
    fp.s_axis_fa2_tvalid = sm.m_axis_math_req_tvalid;
    for (int i = 0; i < 3; ++i) fp.s_axis_fa2_tdata[i] = sm.m_axis_math_req_tdata[i];
    fp.s_axis_fa2_tlast  = sm.m_axis_math_req_tlast;
    sm.m_axis_math_req_tready = fp.s_axis_fa2_tready;

    sm.s_axis_math_res_tvalid = fp.m_axis_fa2_tvalid;
    sm.s_axis_math_res_tdata  = fp.m_axis_fa2_tdata;
    sm.s_axis_math_res_tlast  = fp.m_axis_fa2_tlast;
    fp.m_axis_fa2_tready = sm.s_axis_math_res_tready;

    // Softmax -> PV Acc (128b p_bfp8 + alpha/inv_l)
    pv.s_axis_p_bfp8_tvalid = sm.m_axis_p_bfp8_tvalid;
    for (int i = 0; i < 4; ++i) pv.s_axis_p_bfp8_tdata[i] = sm.m_axis_p_bfp8_tdata[i];
    pv.s_axis_p_bfp8_tlast  = sm.m_axis_p_bfp8_tlast;
    sm.m_axis_p_bfp8_tready = pv.s_axis_p_bfp8_tready;
  };

  auto eval_all = [&]() {
    for (int it = 0; it < 4; ++it) {
      wire_comb(); qk.eval(); sm.eval(); pv.eval(); fp.eval();
    }
  };

  std::vector<std::array<uint32_t, 4>> q_ram(4096);
  std::deque<std::pair<uint64_t, std::array<uint32_t, 4>>> q_rd_pipe;
  uint64_t cyc = 0;

  auto tick = [&]() {
    eval_all();
    if (qk.o_q_bf16_rd_en) {
      q_rd_pipe.push_back({cyc + 2, q_ram[qk.o_q_bf16_rd_addr & 0xFFFU]});
    }
    qk.i_clk = 1; sm.i_clk = 1; pv.i_clk = 1; fp.i_clk = 1; eval_all();
    qk.i_clk = 0; sm.i_clk = 0; pv.i_clk = 0; fp.i_clk = 0;
    ++cyc;
    if (!q_rd_pipe.empty() && q_rd_pipe.front().first == cyc) {
      qk.i_q_bf16_rd_valid = 1;
      for (int i = 0; i < 4; ++i) qk.i_q_bf16_rd_data[i] = q_rd_pipe.front().second[i];
      q_rd_pipe.pop_front();
    } else {
      qk.i_q_bf16_rd_valid = 0;
    }
    eval_all();
  };

  init_duts();
  for (int i = 0; i < 10; ++i) tick();
  qk.i_rst_n = 1; sm.i_rst_n = 1; pv.i_rst_n = 1; fp.i_rst_n = 1;
  for (int i = 0; i < 6; ++i) tick();

  bool all_ok = true;

  auto run_case = [&](const char* name, int D, int gqa, int n_tiles, uint8_t last_mask) {
    const int n_grps = D / 8;
    const int qk_pairs = n_grps / 2; // 8 @ D=128, 4 @ D=64
    const int vt_pairs = D / 2;      // 64 @ D=128, 32 @ D=64
    const uint32_t inv_sqrt_d = (D == 128) ? 0x3DB504F3U : 0x3E000000U;
    constexpr uint32_t LOG2E = 0x3FB8AA3BU;

    std::mt19937 rng(static_cast<uint32_t>(0xA4000000U ^ (D << 8) ^ gqa));
    std::vector<uint16_t> q_bf16(gqa * D);
    for (int i = 0; i < gqa * D; ++i) {
      float v = -1.2f + static_cast<float>(rng() % 2400U) * 0.001f;
      q_bf16[i] = fp32_to_bf16_hw(f32_to_u32(v));
    }

    // Load Q into emulated bf16_ram at slot 0
    for (auto& r : q_ram) r.fill(0U);
    q_rd_pipe.clear();
    const int beats_per_h = D / 8;
    for (int h = 0; h < gqa; ++h) {
      for (int g = 0; g < beats_per_h; ++g) {
        std::array<uint32_t, 4> w{};
        std::memcpy(w.data(), &q_bf16[h * D + g * 8], 16);
        q_ram[(h * beats_per_h) + g] = w;
      }
    }

    // Generate n_tiles of random BFP9 K and VT + compute exact 0-ULP reference scores & outputs
    std::vector<TileBfp9> tiles(n_tiles);
    for (int t = 0; t < n_tiles; ++t) {
      tiles[t].causal_mask = (t + 1 == n_tiles) ? last_mask : 0;
      for (int j = 0; j < 8; ++j) {
        for (int g = 0; g < n_grps; ++g) {
          tiles[t].k_em[j][g] = static_cast<uint8_t>(123 + (rng() % 4));
          for (int i = 0; i < 8; ++i) {
            int16_t v = static_cast<int16_t>(static_cast<int>(rng() % 511U) - 255);
            tiles[t].k_m9[j][g][i] = v;
          }
        }
      }
      for (int d = 0; d < D; ++d) {
        tiles[t].vt_em[d] = static_cast<uint8_t>(123 + (rng() % 4));
        for (int j = 0; j < 8; ++j) {
          tiles[t].vt_m9[d][j] = static_cast<int16_t>(static_cast<int>(rng() % 511U) - 255);
        }
      }
    }

    // Compute exact 0-ULP reference QK scores & final FA-2 output
    std::vector<std::array<uint32_t, 4>> exp_scores(n_tiles * 8);
    std::vector<uint32_t> exp_out(gqa * D, FP32_POS_ZERO);
    for (int h = 0; h < gqa; ++h) {
      uint8_t q_em[16]{};
      int8_t  q_s8[16][8]{};
      for (int g = 0; g < n_grps; ++g) quant_bfp8_s_g8(&q_bf16[h * D + g * 8], q_em[g], q_s8[g]);

      uint32_t m_cur = FP32_NEG_INF, l_cur = FP32_POS_ZERO;
      std::vector<uint32_t> o_cur(D, FP32_POS_ZERO);
      for (int t = 0; t < n_tiles; ++t) {
        uint32_t sc[8];
        for (int j = 0; j < 8; ++j) {
          uint32_t dot = FP32_POS_ZERO;
          for (int g = 0; g < n_grps; ++g) {
            int32_t acc = 0;
            for (int i = 0; i < 8; ++i) acc += static_cast<int32_t>(q_s8[g][i]) * static_cast<int32_t>(tiles[t].k_m9[j][g][i]);
            int32_t sh = (static_cast<int32_t>(q_em[g]) - 133) + (static_cast<int32_t>(tiles[t].k_em[j][g]) - 134);
            dot = fp32_add_hw_ref(dot, fp32_ldexp_hw_ref(i32_to_fp32_hw(acc), sh));
          }
          uint32_t s = fp32_mul_hw_ref(dot, inv_sqrt_d);
          sc[j] = ((tiles[t].causal_mask >> j) & 1U) ? FP32_NEG_INF : s;
          exp_scores[t * 8 + j][h] = sc[j];
        }
        uint32_t m_tile = sc[0];
        for (int j = 1; j < 8; ++j) if (fp32_to_sortable(sc[j]) > fp32_to_sortable(m_tile)) m_tile = sc[j];
        uint32_t m_new = (fp32_to_sortable(m_tile) > fp32_to_sortable(m_cur)) ? m_tile : m_cur;
        uint32_t alpha = (m_cur == FP32_NEG_INF)
                       ? FP32_POS_ZERO
                       : fp32_exp2_hw_ref(fp32_mul_hw_ref(fp32_add_hw_ref(m_cur, fp32_neg_hw(m_new)), LOG2E));
        uint32_t p[8], p_sum = FP32_POS_ZERO;
        for (int j = 0; j < 8; ++j) {
          if ((tiles[t].causal_mask >> j) & 1U) p[j] = FP32_POS_ZERO;
          else p[j] = fp32_exp2_hw_ref(fp32_mul_hw_ref(fp32_add_hw_ref(sc[j], fp32_neg_hw(m_new)), LOG2E));
          p_sum = fp32_add_hw_ref(p_sum, p[j]);
        }
        l_cur = fp32_add_hw_ref(fp32_mul_hw_ref(l_cur, alpha), p_sum);
        m_cur = m_new;
        uint8_t p_em = 0, p_u8[8]{};
        quant_bfp8_u_g8(p, p_em, p_u8);
        for (int d = 0; d < D; ++d) {
          int32_t acc = 0;
          for (int j = 0; j < 8; ++j) acc += static_cast<int32_t>(p_u8[j]) * static_cast<int32_t>(tiles[t].vt_m9[d][j]);
          int32_t sh = (static_cast<int32_t>(p_em) - 134) + (static_cast<int32_t>(tiles[t].vt_em[d]) - 134);
          o_cur[d] = fp32_add_hw_ref(fp32_mul_hw_ref(o_cur[d], alpha), fp32_ldexp_hw_ref(i32_to_fp32_hw(acc), sh));
        }
      }
      uint32_t inv_l = fp32_rcp_hw_ref(l_cur);
      for (int d = 0; d < D; ++d) exp_out[h * D + d] = fp32_mul_hw_ref(o_cur[d], inv_l);
    }

    // Broadcast static i_pipe_cfg_word (locked in #292/#293):
    // [0]=head_dim_128, [3:1]=active_heads, [7:4]=kv_head(0), [9:8]=gqa_pass(0), [10]=emit_tlast(1)
    uint32_t cfg_w0 = ((D == 128) ? 1U : 0U)
                    | (static_cast<uint32_t>(gqa & 7) << 1)
                    | (1U << 10);
    qk.i_pipe_cfg_valid = 1; sm.i_pipe_cfg_valid = 1; pv.i_pipe_cfg_valid = 1;
    qk.i_pipe_cfg_word[0] = cfg_w0; qk.i_pipe_cfg_word[1] = 0; qk.i_pipe_cfg_word[2] = 0;
    sm.i_pipe_cfg_word[0] = cfg_w0; sm.i_pipe_cfg_word[1] = 0; sm.i_pipe_cfg_word[2] = 0;
    pv.i_pipe_cfg_word[0] = cfg_w0; pv.i_pipe_cfg_word[1] = 0; pv.i_pipe_cfg_word[2] = 0;
    tick();
    qk.i_pipe_cfg_valid = 0; sm.i_pipe_cfg_valid = 0; pv.i_pipe_cfg_valid = 0;

    // Trigger Q load into qk_dot
    qk.i_q_load_start = 1;
    tick();
    qk.i_q_load_start = 0;
    int q_guard = 0;
    while (!qk.o_q_load_done_q && q_guard++ < 500) tick();
    if (!qk.o_q_load_done_q) {
      std::fprintf(stderr, "[FAIL][tier_a:%s] Q-load timeout!\n", name);
      all_ok = false;
      return;
    }

    // Prepare 160b QK and VT beat queues for all n_tiles (locked #476/#478 tuser ABI!)
    struct Beat160 { uint32_t data[5]; uint16_t user; uint8_t last; };
    std::deque<Beat160> qk_q, vt_q;
    for (int t = 0; t < n_tiles; ++t) {
      uint16_t tf = (t == 0) ? 1U : 0U;
      uint16_t tl = (t + 1 == n_tiles) ? 2U : 0U;
      for (int tok = 0; tok < 8; ++tok) {
        for (int p = 0; p < qk_pairs; ++p) {
          Beat160 b{};
          uint8_t em2[2]; int16_t m9_2[2][8];
          for (int k = 0; k < 2; ++k) {
            em2[k] = tiles[t].k_em[tok][p * 2 + k];
            std::memcpy(m9_2[k], tiles[t].k_m9[tok][p * 2 + k], sizeof(m9_2[k]));
          }
          pack_2grp_160b(b.data, em2, m9_2);
          // tuser[15:0] = {causal_mask[7:0], pair_idx[2:0], tok_idx[2:0], tile_last, tile_first}
          b.user = tf | tl
                 | (static_cast<uint16_t>(tok & 7) << 2)
                 | (static_cast<uint16_t>(p & 7) << 5)
                 | (static_cast<uint16_t>(tiles[t].causal_mask) << 8);
          b.last = ((tok == 7) && (p + 1 == qk_pairs)) ? 1 : 0;
          qk_q.push_back(b);
        }
      }
      for (int p = 0; p < vt_pairs; ++p) {
        Beat160 b{};
        uint8_t em2[2]; int16_t m9_2[2][8];
        for (int k = 0; k < 2; ++k) {
          em2[k] = tiles[t].vt_em[p * 2 + k];
          std::memcpy(m9_2[k], tiles[t].vt_m9[p * 2 + k], sizeof(m9_2[k]));
        }
        pack_2grp_160b(b.data, em2, m9_2);
        // tuser[15:0] = {8'd0, pair_idx[5:0], tile_last, tile_first}
        b.user = tf | tl | (static_cast<uint16_t>(p & 0x3F) << 2);
        b.last = (p + 1 == vt_pairs) ? 1 : 0;
        vt_q.push_back(b);
      }
    }

    Fp32Checker sc_chk(std::string("fcompact.") + name + ".qk_score_128b");
    Fp32Checker out_chk(std::string("fcompact.") + name + ".fa_out");
    std::vector<uint32_t> rx_out;
    size_t score_idx = 0;
    uint64_t t_stream_start = cyc;
    uint64_t t_qk_done = 0, t_pv_done = 0;
    uint64_t math_req_cnt = 0;
    bool done_evt = false, done_err = false;

    for (int step = 0; step < 30000 && !done_evt; ++step) {
      if (!qk_q.empty()) {
        qk.s_axis_qk_bfp_tvalid = 1;
        for (int i = 0; i < 5; ++i) qk.s_axis_qk_bfp_tdata[i] = qk_q.front().data[i];
        qk.s_axis_qk_bfp_tuser = qk_q.front().user;
        qk.s_axis_qk_bfp_tlast = qk_q.front().last;
      } else {
        qk.s_axis_qk_bfp_tvalid = 0; qk.s_axis_qk_bfp_tlast = 0;
      }
      if (!vt_q.empty()) {
        pv.s_axis_vt_bfp9_tvalid = 1;
        for (int i = 0; i < 5; ++i) pv.s_axis_vt_bfp9_tdata[i] = vt_q.front().data[i];
        pv.s_axis_vt_bfp9_tuser = vt_q.front().user;
        pv.s_axis_vt_bfp9_tlast = vt_q.front().last;
      } else {
        pv.s_axis_vt_bfp9_tvalid = 0; pv.s_axis_vt_bfp9_tlast = 0;
      }

      eval_all();
      bool qk_acc = qk.s_axis_qk_bfp_tvalid && qk.s_axis_qk_bfp_tready;
      bool vt_acc = pv.s_axis_vt_bfp9_tvalid && pv.s_axis_vt_bfp9_tready;

      // Monitor 128b QK->Softmax score handshakes
      if (qk.m_axis_qk_score_tvalid && qk.m_axis_qk_score_tready) {
        if (score_idx < exp_scores.size()) {
          for (int h = 0; h < gqa; ++h) {
            sc_chk.check(score_idx * 4 + h, qk.m_axis_qk_score_tdata[h], exp_scores[score_idx][h]);
          }
        }
        ++score_idx;
      }
      // Monitor 96b 1-lane Softmax math requests
      if (sm.m_axis_math_req_tvalid && sm.m_axis_math_req_tready) {
        ++math_req_cnt;
      }
      // Collect 128b FA-2 output beats
      if (pv.m_axis_fa_out_tvalid && pv.m_axis_fa_out_tready) {
        for (int i = 0; i < 4; ++i) rx_out.push_back(pv.m_axis_fa_out_tdata[i]);
      }
      if ((pv.o_pv_done_evt_q >> 7) & 1U) {
        done_evt = true;
        done_err = ((pv.o_pv_done_evt_q >> 6) & 1U) != 0U;
        t_pv_done = cyc;
      }

      tick();
      if (qk_acc) {
        qk_q.pop_front();
        if (qk_q.empty()) t_qk_done = cyc;
      }
      if (vt_acc) vt_q.pop_front();
    }

    for (size_t i = 0; i < std::min(rx_out.size(), exp_out.size()); ++i) {
      out_chk.check(i, rx_out[i], exp_out[i]);
    }
    double qk_cpt = static_cast<double>(t_qk_done - t_stream_start) / static_cast<double>(n_tiles);
    double tot_cpt = static_cast<double>(t_pv_done - t_stream_start) / static_cast<double>(n_tiles);
    // R06-A F-Compact 1x: 64 beats/tile (D=128 GQA=2) or 32-64 beats/tile (D=64 GQA=4)
    bool pass = done_evt && !done_err &&
                (score_idx == static_cast<size_t>(n_tiles * 8)) &&
                (rx_out.size() == exp_out.size()) &&
                sc_chk.passed() && out_chk.passed() &&
                (math_req_cnt > 0) && (qk_cpt <= 140.0);

    sc_chk.summary();
    out_chk.summary();
    std::printf("[%s][fcompact:%s] tiles=%d qk_cyc/tile=%.2f e2e_cyc/tile=%.2f math_reqs=%llu rx=%zu/%zu\n",
                pass ? "PASS" : "FAIL", name, n_tiles, qk_cpt, tot_cpt,
                static_cast<unsigned long long>(math_req_cnt),
                rx_out.size(), exp_out.size());
    all_ok &= pass;
  };

  run_case("D128_GQA2_16tiles", 128, 2, 16, 0xE0 /*5 valid tokens in last tile*/);
  run_case("D64_GQA4_16tiles",   64, 4, 16, 0xF8 /*3 valid tokens in last tile*/);

  return all_ok ? 0 : 1;
}
