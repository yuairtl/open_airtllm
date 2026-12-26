#include "Vairtllm_fa2_pipe.h"
#include "Vairtllm_fp32_stream_pipe.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

using namespace airtllm_sim;

static inline uint32_t fp32_to_sortable(uint32_t u) {
  return (u & 0x80000000U) ? ~u : (u | 0x80000000U);
}

static inline uint32_t i32_to_fp32_hw(int32_t v) {
  return f32_to_u32(static_cast<float>(v));
}

static void quant_bfp9_g8(const uint16_t b[8], uint8_t& emax, int16_t m9[8]) {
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
    int32_t sh = em - exp[i];
    int32_t mag = 0;
    if (sh == 0) mag = m8[i];
    else if (sh < 9) mag = std::min<int32_t>((m8[i] + (1 << (sh - 1))) >> sh, 255);
    m9[i] = static_cast<int16_t>(sgn[i] ? -mag : mag);
  }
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

// Hardware-exact single-head FA-2 reference (0-ULP vs airtllm_v3_golden.py::fa2_dual_head_u32)
static std::vector<uint32_t> fa2_ref_head(
    int D, int q_pos,
    const uint16_t* q_bf16,
    const std::vector<std::vector<uint16_t>>& k_hist,
    const std::vector<std::vector<uint16_t>>& v_hist) {
  const int n_grps = D / 8;
  const uint32_t inv_sqrt_d = (D == 128) ? 0x3DB504F3U : 0x3E000000U; // 1/sqrt(128), 1/sqrt(64)=0.125
  constexpr uint32_t LOG2E = 0x3FB8AA3BU;

  std::vector<uint8_t> q_emax(n_grps);
  std::vector<std::array<int8_t, 8>> q_s8(n_grps);
  for (int g = 0; g < n_grps; ++g) quant_bfp8_s_g8(q_bf16 + g * 8, q_emax[g], q_s8[g].data());

  uint32_t m_cur = FP32_NEG_INF;
  uint32_t l_cur = FP32_POS_ZERO;
  std::vector<uint32_t> o_cur(D, FP32_POS_ZERO);

  const int n_tiles = (q_pos / 8) + 1;
  for (int t = 0; t < n_tiles; ++t) {
    uint8_t k_em[8][16]{};
    int16_t k_m9[8][16][8]{};
    uint8_t vt_em[128]{};
    int16_t vt_m9[128][8]{};

    for (int j = 0; j < 8; ++j) {
      int tp = t * 8 + j;
      for (int g = 0; g < n_grps; ++g) {
        uint16_t kb[8]{};
        if (tp <= q_pos) {
          for (int i = 0; i < 8; ++i) kb[i] = k_hist[tp][g * 8 + i];
        }
        quant_bfp9_g8(kb, k_em[j][g], k_m9[j][g]);
      }
    }
    for (int d = 0; d < D; ++d) {
      uint16_t vb[8]{};
      for (int j = 0; j < 8; ++j) {
        int tp = t * 8 + j;
        vb[j] = (tp <= q_pos) ? v_hist[tp][d] : 0U;
      }
      quant_bfp9_g8(vb, vt_em[d], vt_m9[d]);
    }

    uint32_t sc[8];
    for (int j = 0; j < 8; ++j) {
      uint32_t dot = FP32_POS_ZERO;
      for (int g = 0; g < n_grps; ++g) {
        int32_t acc = 0;
        for (int i = 0; i < 8; ++i) acc += static_cast<int32_t>(q_s8[g][i]) * static_cast<int32_t>(k_m9[j][g][i]);
        int32_t sh = (static_cast<int32_t>(q_emax[g]) - 133) + (static_cast<int32_t>(k_em[j][g]) - 134);
        dot = fp32_add_hw_ref(dot, fp32_ldexp_hw_ref(i32_to_fp32_hw(acc), sh));
      }
      uint32_t s = fp32_mul_hw_ref(dot, inv_sqrt_d);
      sc[j] = (t * 8 + j > q_pos) ? FP32_NEG_INF : s;
    }

    uint32_t m_tile = sc[0];
    for (int j = 1; j < 8; ++j) {
      if (fp32_to_sortable(sc[j]) > fp32_to_sortable(m_tile)) m_tile = sc[j];
    }
    uint32_t m_new = (fp32_to_sortable(m_tile) > fp32_to_sortable(m_cur)) ? m_tile : m_cur;
    uint32_t alpha = (m_cur == FP32_NEG_INF)
                   ? FP32_POS_ZERO
                   : fp32_exp2_hw_ref(fp32_mul_hw_ref(fp32_add_hw_ref(m_cur, fp32_neg_hw(m_new)), LOG2E));

    uint32_t p[8];
    uint32_t p_sum = FP32_POS_ZERO;
    for (int j = 0; j < 8; ++j) {
      if (t * 8 + j > q_pos) {
        p[j] = FP32_POS_ZERO;
      } else {
        uint32_t diff = fp32_add_hw_ref(sc[j], fp32_neg_hw(m_new));
        p[j] = fp32_exp2_hw_ref(fp32_mul_hw_ref(diff, LOG2E));
      }
      p_sum = fp32_add_hw_ref(p_sum, p[j]);
    }
    l_cur = fp32_add_hw_ref(fp32_mul_hw_ref(l_cur, alpha), p_sum);
    m_cur = m_new;

    uint8_t p_em = 0, p_u8[8]{};
    quant_bfp8_u_g8(p, p_em, p_u8);
    for (int d = 0; d < D; ++d) {
      int32_t acc = 0;
      for (int j = 0; j < 8; ++j) acc += static_cast<int32_t>(p_u8[j]) * static_cast<int32_t>(vt_m9[d][j]);
      int32_t sh = (static_cast<int32_t>(p_em) - 134) + (static_cast<int32_t>(vt_em[d]) - 134);
      uint32_t pv = fp32_ldexp_hw_ref(i32_to_fp32_hw(acc), sh);
      o_cur[d] = fp32_add_hw_ref(fp32_mul_hw_ref(o_cur[d], alpha), pv);
    }
  }

  uint32_t inv_l = fp32_rcp_hw_ref(l_cur);
  for (int d = 0; d < D; ++d) o_cur[d] = fp32_mul_hw_ref(o_cur[d], inv_l);
  return o_cur;
}

// Pack 4-beat 96b command word for airtllm_fa2_pipe (matching u_tile_cmd_fsm -> u_fa_macro_fsm ABI)
static std::array<std::array<uint32_t, 3>, 4> pack_fa2_cmd(
    uint8_t opcode, uint16_t cmd_flags, uint16_t dim_k, uint16_t dim_n,
    uint8_t batch_m, uint8_t layer_idx, uint16_t pos, uint8_t row_base,
    uint32_t wgt_base_beat, uint32_t aux_base_beat, uint16_t kv_len, uint16_t sub_nblk,
    uint32_t tscale_fp32, uint32_t fa2_geom, uint32_t rms_eps_fp32) {
  std::array<std::array<uint32_t, 3>, 4> b{};
  // Beat 0: [4:0]=op, [6:5]=wgt_fmt(0), [8:7]=act_fmt(0), [21:9]=flags, [37:22]=dim_k,
  //         [53:38]=dim_n, [61:54]=M, [69:62]=layer, [85:70]=pos, [93:86]=row_base, [95:94]=0
  uint64_t b0_lo = static_cast<uint64_t>(opcode & 0x1FU)
                 | (static_cast<uint64_t>(cmd_flags & 0x1FFFU) << 9)
                 | (static_cast<uint64_t>(dim_k) << 22)
                 | (static_cast<uint64_t>(dim_n) << 38)
                 | (static_cast<uint64_t>(batch_m) << 54)
                 | (static_cast<uint64_t>(layer_idx & 0x3U) << 62);
  uint32_t b0_hi = static_cast<uint32_t>((layer_idx >> 2) & 0x3FU)
                 | (static_cast<uint32_t>(pos) << 6)
                 | (static_cast<uint32_t>(row_base) << 22)
                 | (0U << 30);
  b[0] = {static_cast<uint32_t>(b0_lo & 0xFFFFFFFFULL), static_cast<uint32_t>(b0_lo >> 32), b0_hi};

  // Beat 1: [31:0]=wgt_base, [63:32]=aux_base, [79:64]=kv_len, [93:80]=sub_nblk, [95:94]=1
  b[1] = {wgt_base_beat, aux_base_beat,
          static_cast<uint32_t>(kv_len) | (static_cast<uint32_t>(sub_nblk & 0x3FFFU) << 16) | (1U << 30)};

  // Beat 2: [31:0]=tscale, [63:32]=fa2_geom, [95:94]=2
  b[2] = {tscale_fp32, fa2_geom, (2U << 30)};

  // Beat 3: [31:0]=rms_eps, [63:32]=pf_base(0), [79:64]=pf_kblks(0), [95:94]=3
  b[3] = {rms_eps_fp32, 0U, (3U << 30)};
  return b;
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_fa2_page8/";

  auto q_bf16   = load_bin_vec<uint16_t>(base + "q_bf16_19x2x128.bin");
  auto k_bf16   = load_bin_vec<uint16_t>(base + "k_bf16_19x128.bin");
  auto v_bf16   = load_bin_vec<uint16_t>(base + "v_bf16_19x128.bin");
  auto k_p0_exp = load_bin_vec<uint8_t>(base + "k_page0_soa14.bin");
  auto v_p0_exp = load_bin_vec<uint8_t>(base + "vt_page0_soa14.bin");
  auto fa2_exp  = load_bin_vec<uint32_t>(base + "fa2_out_19x2x128_u32.bin");

  assert(q_bf16.size() == 19 * 2 * 128);
  assert(k_bf16.size() == 19 * 128 && v_bf16.size() == 19 * 128);
  assert(k_p0_exp.size() == 1280 && v_p0_exp.size() == 1280);
  assert(fa2_exp.size() == 19 * 2 * 128);

  Vairtllm_fa2_pipe         fa2;
  Vairtllm_fp32_stream_pipe fp;

  fa2.i_clk = 0; fa2.i_rst_n = 0;
  fa2.i_fa2_cmd_valid = 0; wide_zero(fa2.i_fa2_cmd_word, 3);
  fa2.i_fa2_sub_ready = 1; fa2.i_fa2_sub_done = 0; fa2.i_fa2_sub_err = 0;
  fa2.i_fa2_mem_req_ready = 1;
  fa2.i_kv_rd_valid = 0; wide_zero(fa2.i_kv_rd_data, 16); fa2.i_kv_rd_last = 0;
  fa2.i_kv_wr_ready = 1;
  wide_zero(fa2.i_bf16_qkv_rd_data, 4); fa2.i_bf16_qkv_rd_valid = 0;
  fa2.i_pf_row_rd_data = 0; fa2.i_pf_row_rd_valid = 0;
  fa2.m_axis_fa_out_tready = 1;

  fp.i_clk = 0; fp.i_rst_n = 0;
  fp.s_axis_fu_tvalid = 0; wide_zero(fp.s_axis_fu_tdata, 3); fp.s_axis_fu_tlast = 0; fp.m_axis_fu_tready = 1;

  auto wire_comb = [&]() {
    // R06-A F-Compact 1-lane Softmax math interface (96b req -> 64b res)
    fp.s_axis_fa2_tvalid = fa2.m_axis_math_req_tvalid;
    for (int i = 0; i < 3; ++i) fp.s_axis_fa2_tdata[i] = fa2.m_axis_math_req_tdata[i];
    fp.s_axis_fa2_tlast  = fa2.m_axis_math_req_tlast;
    fa2.m_axis_math_req_tready = fp.s_axis_fa2_tready;

    fa2.s_axis_math_res_tvalid = fp.m_axis_fa2_tvalid;
    fa2.s_axis_math_res_tdata  = fp.m_axis_fa2_tdata;
    fa2.s_axis_math_res_tlast  = fp.m_axis_fa2_tlast;
    fp.m_axis_fa2_tready = fa2.s_axis_math_res_tready;

    fp.s_axis_qkn_tvalid = fa2.m_axis_qkn_req_tvalid;
    for (int i = 0; i < 8; ++i) fp.s_axis_qkn_tdata[i] = fa2.m_axis_qkn_req_tdata[i];
    fp.s_axis_qkn_tlast  = fa2.m_axis_qkn_req_tlast;
    fa2.m_axis_qkn_req_tready = fp.s_axis_qkn_tready;

    fa2.s_axis_qkn_res_tvalid = fp.m_axis_qkn_tvalid;
    fa2.s_axis_qkn_res_tdata  = fp.m_axis_qkn_tdata;
    fa2.s_axis_qkn_res_tlast  = fp.m_axis_qkn_tlast;
    fp.m_axis_qkn_tready = fa2.s_axis_qkn_res_tready;
  };
  auto eval_all = [&]() { for (int it = 0; it < 3; ++it) { wire_comb(); fa2.eval(); fp.eval(); } };

  // Emulated 4096 x 128b BF16 QKV RAM (2-cycle DOA_REG=1 latency) + KV DDR backing (64B beats)
  std::vector<std::array<uint32_t, 4>> bf16_ram(4096);
  std::deque<std::pair<uint64_t, std::array<uint32_t, 4>>> bf16_pipe;

  constexpr uint32_t KV_BASE_BEAT = 0x1000U; // byte addr 0x4_0000
  constexpr size_t   KV_DDR_BEATS = 4096;
  std::vector<std::array<uint32_t, 16>> kv_ddr(KV_DDR_BEATS);
  struct KvBeatRet { uint64_t ready_cyc; std::array<uint32_t, 16> data; bool last; };
  std::deque<KvBeatRet> kv_rd_q;

  uint64_t cyc = 0;
  uint64_t wr_cur_beat = 0;
  uint32_t wr_sub = 0;
  uint32_t wr_burst_sub_cnt = 0;
  uint32_t wr_burst_exp_subs = 0;
  bool     wr_in_burst = false;

  auto tick = [&]() {
    eval_all();
    // Capture BF16 RAM read request (2-cycle latency)
    if (fa2.o_bf16_qkv_rd_en) {
      bf16_pipe.push_back({cyc + 2, bf16_ram[fa2.o_bf16_qkv_rd_addr & 0xFFFU]});
    }
    // Capture KV DDR read request (16-cycle latency to emulate realistic prefetch overlap)
    if (fa2.o_fa2_mem_req_valid && fa2.i_fa2_mem_req_ready) {
      uint64_t addr = static_cast<uint64_t>(fa2.o_fa2_mem_req_pkt[0])
                    | (static_cast<uint64_t>(fa2.o_fa2_mem_req_pkt[1] & 0xFFU) << 32);
      uint16_t nbeats = static_cast<uint16_t>((fa2.o_fa2_mem_req_pkt[1] >> 8) & 0xFFFFU);
      uint64_t beat_idx = (addr >> 6) - KV_BASE_BEAT;
      for (uint16_t b = 0; b < nbeats; ++b) {
        assert(beat_idx + b < KV_DDR_BEATS);
        kv_rd_q.push_back({cyc + 12 + b, kv_ddr[beat_idx + b], (b + 1 == nbeats)});
      }
    }
    // Capture KV DDR write beat (R05-SLICE: 4x128b contiguous sub-beats per 512b DDR beat)
    if (fa2.o_kv_wr_valid && fa2.i_kv_wr_ready) {
      if (!wr_in_burst) {
        assert(fa2.o_kv_wr_len > 0 && "o_kv_wr_len must be >= 1 (512b beats)");
        wr_cur_beat       = static_cast<uint64_t>(fa2.o_kv_wr_beat) - KV_BASE_BEAT;
        wr_sub            = 0;
        wr_burst_sub_cnt  = 0;
        wr_burst_exp_subs = static_cast<uint32_t>(fa2.o_kv_wr_len) * 4U;
        wr_in_burst       = true;
      }
      assert(wr_cur_beat < KV_DDR_BEATS);
      for (int i = 0; i < 4; ++i) kv_ddr[wr_cur_beat][wr_sub * 4 + i] = fa2.o_kv_wr_data[i];
      ++wr_burst_sub_cnt;
      if (fa2.o_kv_wr_last) {
        assert(wr_sub == 3 && "o_kv_wr_last must assert on 4th 128b sub-beat (sub==3)");
        assert(wr_burst_sub_cnt == wr_burst_exp_subs &&
               "o_kv_wr_last 128b sub-beat count must equal 4 * o_kv_wr_len");
        wr_in_burst = false;
        wr_sub      = 0;
        ++wr_cur_beat;
      } else if (wr_sub == 3) {
        wr_sub = 0;
        ++wr_cur_beat;
      } else {
        ++wr_sub;
      }
    }
    if (fa2.i_kv_rd_valid && fa2.o_kv_rd_ready) kv_rd_q.pop_front();

    fa2.i_clk = 1; fp.i_clk = 1; eval_all();
    fa2.i_clk = 0; fp.i_clk = 0;
    ++cyc;

    // Update registered memory returns for next cycle
    if (!bf16_pipe.empty() && bf16_pipe.front().first == cyc) {
      fa2.i_bf16_qkv_rd_valid = 1;
      for (int i = 0; i < 4; ++i) fa2.i_bf16_qkv_rd_data[i] = bf16_pipe.front().second[i];
      bf16_pipe.pop_front();
    } else {
      fa2.i_bf16_qkv_rd_valid = 0;
    }

    if (!kv_rd_q.empty() && kv_rd_q.front().ready_cyc <= cyc) {
      fa2.i_kv_rd_valid = 1;
      for (int i = 0; i < 16; ++i) fa2.i_kv_rd_data[i] = kv_rd_q.front().data[i];
      fa2.i_kv_rd_last  = kv_rd_q.front().last ? 1 : 0;
    } else {
      fa2.i_kv_rd_valid = 0; fa2.i_kv_rd_last = 0;
    }
    eval_all();
  };

  for (int i = 0; i < 10; ++i) tick();
  fa2.i_rst_n = 1; fp.i_rst_n = 1;
  for (int i = 0; i < 6; ++i) tick();

  bool ok = true;
  Fp32Checker all_chk("fa2_pipe.pos0_18_dual_head");
  uint64_t pos18_cyc = 0;

  // Step through pos=0..18:
  //   - D=128, n_q_heads=2, n_kv_heads=1, GQA=2 (fa2_geom: [7:4]=8 (D=128), [10:8]=2 (GQA=2))
  //   - skip_qkv_gemm=1 (sub_nblk=0), kv_write_en=1 (cmd_flags bit 3)
  //   - At pos=7: automatically flushes Page-0 SoA 1+4 (k_page0 + vt_page0) into KV DDR at beat +256!
  //   - At pos=15: flushes Page-1 into KV DDR at beat +296!
  for (int pos = 0; pos < 19; ++pos) {
    // Load Q[pos] (2 heads x 128 BF16 -> row slot 0, beats 0..31)
    for (int h = 0; h < 2; ++h) {
      for (int g = 0; g < 16; ++g) {
        std::array<uint32_t, 4> w{};
        std::memcpy(w.data(), &q_bf16[(pos * 2 + h) * 128 + g * 8], 16);
        bf16_ram[(0 << 8) | (h << 4) | g] = w;
      }
    }
    // Load K[pos] (slot 12, beats 0..15) and V[pos] (slot 14, beats 0..15)
    for (int g = 0; g < 16; ++g) {
      std::array<uint32_t, 4> wk{}, wv{};
      std::memcpy(wk.data(), &k_bf16[pos * 128 + g * 8], 16);
      std::memcpy(wv.data(), &v_bf16[pos * 128 + g * 8], 16);
      bf16_ram[(12 << 8) | g] = wk;
      bf16_ram[(14 << 8) | g] = wv;
    }

    uint32_t fa2_geom = (8U << 4) | (2U << 8); // D=128 (8*16), GQA=2
    auto beats = pack_fa2_cmd(
        7 /*OP_FA2_ATTN*/, (1U << 3) /*kv_write_en*/ | (1U << 10) /*skip_qkv_gemm per #136*/,
        128, 256 /*dim_n = 2*128 -> 2 Q heads*/,
        1 /*batch_m*/, 0 /*layer*/, static_cast<uint16_t>(pos), 0 /*row_base*/,
        0, KV_BASE_BEAT, static_cast<uint16_t>(pos + 1), 0 /*sub_nblk*/,
        FP32_ONE, fa2_geom, 0x358637BDU);

    uint64_t t0 = cyc;
    for (int b = 0; b < 4; ++b) {
      int g = 0;
      while (g++ < 500) {
        fa2.i_fa2_cmd_valid = 1;
        for (int i = 0; i < 3; ++i) fa2.i_fa2_cmd_word[i] = beats[b][i];
        eval_all();
        bool hs = fa2.o_fa2_cmd_ready != 0;
        tick();
        if (hs) break;
      }
      assert(g < 500 && "fa2 cmd timeout");
    }
    fa2.i_fa2_cmd_valid = 0;

    std::vector<uint32_t> rx;
    bool done = false, err = false;
    for (int s = 0; s < 30000 && !done; ++s) {
      eval_all();
      if (fa2.m_axis_fa_out_tvalid && fa2.m_axis_fa_out_tready) {
        for (int i = 0; i < 4; ++i) rx.push_back(fa2.m_axis_fa_out_tdata[i]);
      }
      if (fa2.o_fa2_cmd_done) { done = true; err = (fa2.o_fa2_cmd_err != 0); }
      tick();
    }
    uint64_t dt = cyc - t0;
    if (pos == 18) pos18_cyc = dt;

    if (!done || err || rx.size() != 256) {
      std::fprintf(stderr, "[FAIL][fa2_pipe:pos=%d] done=%d err=%d rx=%zu/256 cyc=%llu\n",
                   pos, done ? 1 : 0, err ? 1 : 0, rx.size(), static_cast<unsigned long long>(dt));
      ok = false;
      break;
    }
    for (size_t i = 0; i < 256; ++i) {
      all_chk.check(static_cast<size_t>(pos) * 256 + i, rx[i], fa2_exp[pos * 256 + i]);
    }

    // At pos=7, verify Page-0 SoA 1+4 raw wire bytes flushed to KV DDR at offset +256 beats!
    if (pos == 7) {
      size_t k_mm = 0, v_mm = 0;
      uint8_t k_got[1280], v_got[1280];
      for (int b = 0; b < 20; ++b) {
        std::memcpy(k_got + b * 64, kv_ddr[256 + b].data(), 64);
        std::memcpy(v_got + b * 64, kv_ddr[256 + 20 + b].data(), 64);
      }
      for (size_t i = 0; i < 1280; ++i) {
        if (k_got[i] != k_p0_exp[i]) ++k_mm;
        if (v_got[i] != v_p0_exp[i]) ++v_mm;
      }
      bool p8_ok = (k_mm == 0 && v_mm == 0);
      std::printf("[%s][fa2_pipe:Page0_SoA14_Flush] k_mm=%zu/1280 vt_mm=%zu/1280\n",
                  p8_ok ? "PASS" : "FAIL", k_mm, v_mm);
      ok &= p8_ok;
    }
  }

  all_chk.summary();
  std::printf("[PERF][fa2_pipe:D128_GQA2_pos18] %llu cyc\n",
              static_cast<unsigned long long>(pos18_cyc));
  if (!all_chk.passed()) ok = false;

  // ============================================================================
  // Test 2: Tier-A D=64, GQA=4 (LFM2.5) pos=0..18 0-ULP Verification (4 heads/KV)
  // ============================================================================
  {
    // Clean KV DDR & BF16 RAM for D=64 GQA=4 test
    assert(!wr_in_burst && wr_sub == 0 && "D128_GQA2 ended mid KV-write burst");
    for (auto& b : kv_ddr) b.fill(0U);
    for (auto& b : bf16_ram) b.fill(0U);
    kv_rd_q.clear();
    bf16_pipe.clear();

    std::mt19937 rng(0xFA264004U);
    auto rand_bf16 = [&]() -> uint16_t {
      float v = -1.5f + static_cast<float>(rng() % 3000U) * 0.001f;
      return fp32_to_bf16_hw(f32_to_u32(v));
    };

    std::vector<std::vector<uint16_t>> k64_hist(19, std::vector<uint16_t>(64));
    std::vector<std::vector<uint16_t>> v64_hist(19, std::vector<uint16_t>(64));
    Fp32Checker gqa4_chk("fa2_pipe.D64_GQA4_pos0_18");

    for (int pos = 0; pos < 19; ++pos) {
      std::vector<uint16_t> q4(4 * 64);
      for (int i = 0; i < 4 * 64; ++i) q4[i] = rand_bf16();
      for (int i = 0; i < 64; ++i) {
        k64_hist[pos][i] = rand_bf16();
        v64_hist[pos][i] = rand_bf16();
      }
      // Load Q[pos]: 4 heads x 64 BF16 -> row slot 0, 8 beats/head
      for (int h = 0; h < 4; ++h) {
        for (int g = 0; g < 8; ++g) {
          std::array<uint32_t, 4> w{};
          std::memcpy(w.data(), &q4[h * 64 + g * 8], 16);
          bf16_ram[(0 << 8) | (h << 3) | g] = w;
        }
      }
      // Load K[pos] (slot 12, beats 0..7) and V[pos] (slot 14, beats 0..7)
      for (int g = 0; g < 8; ++g) {
        std::array<uint32_t, 4> wk{}, wv{};
        std::memcpy(wk.data(), &k64_hist[pos][g * 8], 16);
        std::memcpy(wv.data(), &v64_hist[pos][g * 8], 16);
        bf16_ram[(12 << 8) | g] = wk;
        bf16_ram[(14 << 8) | g] = wv;
      }

      uint32_t fa2_geom = (4U << 4) | (4U << 8); // D=64 (4*16), GQA=4
      auto beats = pack_fa2_cmd(
          7 /*OP_FA2_ATTN*/, (1U << 3) /*kv_write_en*/ | (1U << 10) /*skip_qkv_gemm*/,
          64, 256 /*dim_n = 4*64 -> 4 Q heads*/,
          1 /*batch_m*/, 0 /*layer*/, static_cast<uint16_t>(pos), 0 /*row_base*/,
          0, KV_BASE_BEAT, static_cast<uint16_t>(pos + 1), 0 /*sub_nblk*/,
          FP32_ONE, fa2_geom, 0x358637BDU);

      for (int b = 0; b < 4; ++b) {
        int guard = 0;
        while (guard++ < 500) {
          fa2.i_fa2_cmd_valid = 1;
          for (int i = 0; i < 3; ++i) fa2.i_fa2_cmd_word[i] = beats[b][i];
          eval_all();
          bool hs = fa2.o_fa2_cmd_ready != 0;
          tick();
          if (hs) break;
        }
        assert(guard < 500 && "fa2 D64 GQA4 cmd timeout");
      }
      fa2.i_fa2_cmd_valid = 0;

      std::vector<uint32_t> rx;
      bool done = false, err = false;
      for (int s = 0; s < 30000 && !done; ++s) {
        eval_all();
        if (fa2.m_axis_fa_out_tvalid && fa2.m_axis_fa_out_tready) {
          for (int i = 0; i < 4; ++i) rx.push_back(fa2.m_axis_fa_out_tdata[i]);
        }
        if (fa2.o_fa2_cmd_done) { done = true; err = (fa2.o_fa2_cmd_err != 0); }
        tick();
      }
      if (!done || err || rx.size() != 256) {
        std::fprintf(stderr, "[FAIL][fa2_pipe:D64_GQA4 pos=%d] done=%d err=%d rx=%zu/256\n",
                     pos, done ? 1 : 0, err ? 1 : 0, rx.size());
        ok = false;
        break;
      }
      for (int h = 0; h < 4; ++h) {
        auto exp_h = fa2_ref_head(64, pos, &q4[h * 64], k64_hist, v64_hist);
        for (int d = 0; d < 64; ++d) {
          gqa4_chk.check(static_cast<size_t>(pos) * 256 + h * 64 + d, rx[h * 64 + d], exp_h[d]);
        }
      }
    }
    gqa4_chk.summary();
    assert(!wr_in_burst && wr_sub == 0 && "D64_GQA4 ended mid KV-write burst");
    if (!gqa4_chk.passed()) ok = false;
  }

  // ============================================================================
  // Test 3: Tier-A 16-Page Tile-Cadence Benchmark (D=128 GQA=2 & D=64 GQA=4)
  //         Measures (dt_16pages - dt_0pages) / 16 -> proves <= 32-36 c/tile!
  // ============================================================================
  {
    auto bench_mode = [&](const char* label, int D, int gqa) {
      for (auto& b : kv_ddr) b.fill(0U);
      uint32_t fa2_geom = (static_cast<uint32_t>(D / 16) << 4) | (static_cast<uint32_t>(gqa) << 8);
      auto run_pos = [&](uint16_t pos) -> uint64_t {
        auto beats = pack_fa2_cmd(
            7 /*OP_FA2_ATTN*/, (1U << 10) /*skip_qkv_gemm, kv_write_en=0*/,
            static_cast<uint16_t>(D), static_cast<uint16_t>(gqa * D),
            1, 0, pos, 0, 0, KV_BASE_BEAT, static_cast<uint16_t>(pos + 1), 0,
            FP32_ONE, fa2_geom, 0x358637BDU);
        uint64_t t0 = cyc;
        for (int b = 0; b < 4; ++b) {
          int guard = 0;
          while (guard++ < 500) {
            fa2.i_fa2_cmd_valid = 1;
            for (int i = 0; i < 3; ++i) fa2.i_fa2_cmd_word[i] = beats[b][i];
            eval_all();
            bool hs = fa2.o_fa2_cmd_ready != 0;
            tick();
            if (hs) break;
          }
          assert(guard < 500);
        }
        fa2.i_fa2_cmd_valid = 0;
        bool done = false, err = false;
        size_t rx_cnt = 0;
        for (int s = 0; s < 50000 && !done; ++s) {
          eval_all();
          if (fa2.m_axis_fa_out_tvalid && fa2.m_axis_fa_out_tready) rx_cnt += 4;
          if (fa2.o_fa2_cmd_done) { done = true; err = (fa2.o_fa2_cmd_err != 0); }
          tick();
        }
        if (!done || err || rx_cnt != static_cast<size_t>(gqa * D)) {
          std::fprintf(stderr, "[FAIL][fa2_bench:%s pos=%u] done=%d err=%d rx=%zu\n",
                       label, pos, done ? 1 : 0, err ? 1 : 0, rx_cnt);
          ok = false;
        }
        return cyc - t0;
      };
      uint64_t dt0  = run_pos(0);
      uint64_t dt16 = run_pos(128); // 16 full historical pages + 1 tail token
      double c_per_tile = static_cast<double>(dt16 - dt0) / 16.0;
      std::printf("[PERF][fa2_pipe:TierA_%s] pos0=%llu cyc, pos128(16pg)=%llu cyc -> %.2f cyc/tile\n",
                  label, static_cast<unsigned long long>(dt0),
                  static_cast<unsigned long long>(dt16), c_per_tile);
    };
    bench_mode("D128_GQA2", 128, 2);
    bench_mode("D64_GQA4",   64, 4);
  }

  return ok ? 0 : 1;
}
