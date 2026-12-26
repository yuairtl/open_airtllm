#include "Vairtllm_fp32_stream_pipe.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

using namespace airtllm_sim;

struct Req96 {
  uint8_t  op;
  uint16_t tag;
  uint16_t imm;
  uint32_t arg_a;
  uint32_t arg_b;
  uint8_t  last;
  uint32_t exp_res;
  size_t   vec_idx;
};

struct Fa2Req192 {
  Req96 lane0{};
  bool  lane1_valid = false;
  Req96 lane1{};
};

struct QknReq256 {
  uint16_t gamma_addr;
  bool     gamma_wr_en;
  uint32_t xe;
  uint32_t xo;
  uint32_t inv_rms;
  uint32_t cos_v;
  uint32_t sin_v;
  uint64_t wr_gamma_4xbf16;
  uint8_t  last;
  uint32_t exp_ye;
  uint32_t exp_yo;
  size_t   vec_idx;
};

static void drive_req96(VlWide<3>& dst, const Req96& r) {
  uint32_t w0 = (static_cast<uint32_t>(r.op & 0x7U))
              | (static_cast<uint32_t>(r.tag & 0x1FFFU) << 3)
              | (static_cast<uint32_t>(r.imm) << 16);
  dst[0] = w0;
  dst[1] = r.arg_a;
  dst[2] = r.arg_b;
}

// Tier-A 2-lane Client 0 request (192b = {lane1_req[95:0], lane0_req[95:0]}):
// lane1_req[31] (aux_imm_bf16[15]) = lane1_valid (1 = 2-lane EXP2/SUB_SCALE, 0 = 1-lane)
static void drive_fa2_req192(VlWide<6>& dst, const Fa2Req192& r) {
  dst[0] = (static_cast<uint32_t>(r.lane0.op & 0x7U))
         | (static_cast<uint32_t>(r.lane0.tag & 0x1FFFU) << 3)
         | (static_cast<uint32_t>(r.lane0.imm) << 16);
  dst[1] = r.lane0.arg_a;
  dst[2] = r.lane0.arg_b;
  if (r.lane1_valid) {
    dst[3] = (static_cast<uint32_t>(r.lane1.op & 0x7U))
           | (static_cast<uint32_t>(r.lane1.tag & 0x1FFFU) << 3)
           | (static_cast<uint32_t>(r.lane1.imm & 0x7FFFU) << 16)
           | (1U << 31);
    dst[4] = r.lane1.arg_a;
    dst[5] = r.lane1.arg_b;
  } else {
    dst[3] = 0U;
    dst[4] = 0U;
    dst[5] = 0U;
  }
}

static void drive_qkn256(VlWide<8>& dst, const QknReq256& r) {
  for (int i = 0; i < 8; ++i) dst[i] = 0;
  if (r.gamma_wr_en) {
    // w1a_fp32.md §3.1: [127:64] holds 4xBF16 gamma words written to gamma_addr ([207:192]), [208]=1
    dst[2] = static_cast<uint32_t>(r.wr_gamma_4xbf16 & 0xFFFFFFFFULL);
    dst[3] = static_cast<uint32_t>((r.wr_gamma_4xbf16 >> 32) & 0xFFFFFFFFULL);
    dst[6] = static_cast<uint32_t>(r.gamma_addr) | (1U << 16);
  } else {
    dst[0] = static_cast<uint32_t>(MATH_OP_QKN_ROPE) | (static_cast<uint32_t>(r.vec_idx & 0x1FFFU) << 3);
    dst[1] = r.xe;
    dst[2] = r.xo;
    dst[3] = r.inv_rms;
    dst[4] = r.cos_v;
    dst[5] = r.sin_v;
    dst[6] = static_cast<uint32_t>(r.gamma_addr); // bit[16] (global bit 208) = 0
  }
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_fp32_ops/";

  auto exp2_in   = load_bin_vec<uint32_t>(base + "exp2_in.bin");
  auto exp2_out  = load_bin_vec<uint32_t>(base + "exp2_out.bin");
  auto rsqrt_in  = load_bin_vec<uint32_t>(base + "rsqrt_in.bin");
  auto rsqrt_out = load_bin_vec<uint32_t>(base + "rsqrt_out.bin");
  auto rcp_out   = load_bin_vec<uint32_t>(base + "rcp_out.bin");
  auto silu_gate = load_bin_vec<uint32_t>(base + "silu_gate.bin");
  auto silu_up   = load_bin_vec<uint32_t>(base + "silu_up.bin");
  auto silu_out  = load_bin_vec<uint32_t>(base + "silu_out.bin");
  auto qkn_xe    = load_bin_vec<uint32_t>(base + "qkn_xe.bin");
  auto qkn_xo    = load_bin_vec<uint32_t>(base + "qkn_xo.bin");
  auto qkn_irms  = load_bin_vec<uint32_t>(base + "qkn_inv_rms.bin");
  auto qkn_ge    = load_bin_vec<uint32_t>(base + "qkn_ge_bf16.bin");
  auto qkn_go    = load_bin_vec<uint32_t>(base + "qkn_go_bf16.bin");
  auto qkn_cos   = load_bin_vec<uint32_t>(base + "qkn_cos.bin");
  auto qkn_sin   = load_bin_vec<uint32_t>(base + "qkn_sin.bin");
  auto qkn_ye    = load_bin_vec<uint32_t>(base + "qkn_ye_out.bin");
  auto qkn_yo    = load_bin_vec<uint32_t>(base + "qkn_yo_out.bin");

  Vairtllm_fp32_stream_pipe dut;
  dut.i_clk = 0;
  dut.i_rst_n = 0;
  dut.s_axis_fa2_tvalid = 0; dut.s_axis_fa2_tlast = 0; dut.m_axis_fa2_tready = 1;
  dut.s_axis_fu_tvalid  = 0; dut.s_axis_fu_tlast  = 0; dut.m_axis_fu_tready  = 1;
  dut.s_axis_qkn_tvalid = 0; dut.s_axis_qkn_tlast = 0; dut.m_axis_qkn_tready = 1;
  wide_zero(dut.s_axis_fa2_tdata, 3);
  wide_zero(dut.s_axis_fu_tdata, 3);
  wide_zero(dut.s_axis_qkn_tdata, 8);
  dut.eval();

  auto tick = [&]() {
    dut.i_clk = 1;
    dut.eval();
    dut.i_clk = 0;
    dut.eval();
  };

  for (int i = 0; i < 8; ++i) tick();
  dut.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) tick();

  // Build client queues:
  // Client 0 (FA2, R06-A F-Compact 1-lane 96b->64b): EXP2, RSQRT, RCP, SUB_SCALE
  std::deque<Req96> fa2_tx, fa2_exp;
  for (size_t i = 0; i < exp2_in.size(); ++i) {
    fa2_tx.push_back({MATH_OP_EXP2, static_cast<uint16_t>(i & 0x1FFFU), 0, exp2_in[i], 0,
                      static_cast<uint8_t>(i + 1 == exp2_in.size()), exp2_out[i], i});
  }
  for (size_t i = 0; i < rsqrt_in.size(); ++i) {
    fa2_tx.push_back({MATH_OP_RSQRT, static_cast<uint16_t>((0x400 + i) & 0x1FFFU), 0, rsqrt_in[i], 0,
                      static_cast<uint8_t>(i + 1 == rsqrt_in.size()), rsqrt_out[i], i});
  }
  for (size_t i = 0; i < rsqrt_in.size(); ++i) {
    fa2_tx.push_back({MATH_OP_RCP, static_cast<uint16_t>((0x800 + i) & 0x1FFFU), 0, rsqrt_in[i], 0,
                      static_cast<uint8_t>(i + 1 == rsqrt_in.size()), rcp_out[i], i});
  }
  // MATH_OP_SUB_SCALE: exp2((arg_a - arg_b) * LOG2E) — 128 ops
  {
    std::mt19937 srng(0x50B5CA1EU);
    for (size_t i = 0; i < 128; ++i) {
      float a = -20.0f + static_cast<float>(srng() % 4000U) * 0.01f;
      float b = a + static_cast<float>(srng() % 2000U) * 0.01f; // a - b <= 0 typical softmax
      uint32_t au = f32_to_u32(a), bu = f32_to_u32(b);
      uint32_t diff = fp32_add_hw_ref(au, fp32_neg_hw(bu));
      uint32_t scaled = fp32_mul_hw_ref(diff, 0x3FB8AA3BU); // FP32_LOG2E
      uint32_t exp_v = fp32_exp2_hw_ref(scaled);
      fa2_tx.push_back({MATH_OP_SUB_SCALE, static_cast<uint16_t>((0xC00 + i) & 0x1FFFU), 0, au, bu,
                        static_cast<uint8_t>(i == 127), exp_v, i});
    }
  }

  // Client 1 (Fused MLP): SILU_MUL + SC_MAC
  std::deque<Req96> fu_tx, fu_exp;
  for (size_t i = 0; i < silu_gate.size(); ++i) {
    fu_tx.push_back({MATH_OP_SILU_MUL, static_cast<uint16_t>((0x1000 + i) & 0x1FFFU), 0,
                     silu_gate[i], silu_up[i], static_cast<uint8_t>(i + 1 == silu_gate.size()),
                     silu_out[i], i});
  }
  // MATH_OP_SC_MAC: add(bf16_mul(arg_a, aux_imm_bf16), arg_b) per #55
  {
    std::mt19937 mrng(0x5C3AC001U);
    for (size_t i = 0; i < 128; ++i) {
      uint32_t au = f32_to_u32(-5.0f + static_cast<float>(mrng() % 10000U) * 0.001f);
      uint32_t bu = f32_to_u32(-5.0f + static_cast<float>(mrng() % 10000U) * 0.001f);
      uint16_t w_bf16 = fp32_to_bf16_hw(f32_to_u32(-2.0f + static_cast<float>(mrng() % 4000U) * 0.001f));
      uint32_t exp_v = fp32_add_hw_ref(fp32_bf16_mul_hw_ref(au, w_bf16), bu);
      fu_tx.push_back({MATH_OP_SC_MAC, static_cast<uint16_t>((0x1400 + i) & 0x1FFFU), w_bf16,
                       au, bu, static_cast<uint8_t>(i == 127), exp_v, i});
    }
  }

  // Phase 1: Boot-load 4-BRAM resident BF16 QKN-gamma for all 256 pairs (4 pairs = 2x2 per 64b write or 1 pair per addr)
  // Note: gamma_addr[11:0] = {layer_idx[4:0], is_k[0], pair_idx[5:0]} -> 256 pairs = 4 layers x 64 pairs.
  // Each 64b write packs 4xBF16 = 2 pairs (pair 2k and 2k+1) or 1 pair at low 32b.
  // We load pairs sequentially; write addr = i (where bit[0] pairs or 2-pair word aligned).
  // Wait: let's write 4xBF16 at aligned addresses i = 0, 2, 4, ... (and also verify both conventions in run)!
  for (size_t i = 0; i < qkn_xe.size(); i += 2) {
    uint64_t g0_e = qkn_ge[i] & 0xFFFFULL;
    uint64_t g0_o = qkn_go[i] & 0xFFFFULL;
    uint64_t g1_e = (i + 1 < qkn_xe.size()) ? (qkn_ge[i + 1] & 0xFFFFULL) : 0ULL;
    uint64_t g1_o = (i + 1 < qkn_xe.size()) ? (qkn_go[i + 1] & 0xFFFFULL) : 0ULL;
    QknReq256 wr{};
    wr.gamma_addr = static_cast<uint16_t>(i);
    wr.gamma_wr_en = true;
    wr.wr_gamma_4xbf16 = g0_e | (g0_o << 16) | (g1_e << 32) | (g1_o << 48);
    drive_qkn256(dut.s_axis_qkn_tdata, wr);
    dut.s_axis_qkn_tvalid = 1;
    dut.s_axis_qkn_tlast = 0;
    int guard = 0;
    do {
      dut.eval();
      bool acc = dut.s_axis_qkn_tready != 0;
      tick();
      if (acc) break;
    } while (++guard < 100);
    assert(guard < 100 && "Timeout during QKN gamma boot write!");
  }
  dut.s_axis_qkn_tvalid = 0;
  for (int i = 0; i < 4; ++i) tick();

  // Client 2 (QKN+RoPE) compute queue
  std::deque<QknReq256> qkn_tx, qkn_exp;
  for (size_t i = 0; i < qkn_xe.size(); ++i) {
    QknReq256 r{};
    r.gamma_addr = static_cast<uint16_t>(i);
    r.gamma_wr_en = false;
    r.xe = qkn_xe[i];
    r.xo = qkn_xo[i];
    r.inv_rms = qkn_irms[i];
    r.cos_v = qkn_cos[i];
    r.sin_v = qkn_sin[i];
    r.last = static_cast<uint8_t>(i + 1 == qkn_xe.size());
    r.exp_ye = qkn_ye[i];
    r.exp_yo = qkn_yo[i];
    r.vec_idx = i;
    qkn_tx.push_back(r);
  }

  // Phase 2: Concurrent 3-client stress with randomized output backpressure!
  Fp32Checker chk_exp2("stream_pipe.EXP2");
  Fp32Checker chk_rsqrt("stream_pipe.RSQRT");
  Fp32Checker chk_rcp("stream_pipe.RCP");
  Fp32Checker chk_subsc("stream_pipe.SUB_SCALE");
  Fp32Checker chk_silu("stream_pipe.SILU_MUL");
  Fp32Checker chk_scmac("stream_pipe.SC_MAC");
  Fp32Checker chk_qkn("stream_pipe.QKN_ROPE");

  std::mt19937 rng(0x57EA3101U);
  uint64_t cyc = 0;
  const uint64_t MAX_CYC = 200000ULL;
  uint64_t tag_errors = 0;

  while ((!fa2_tx.empty() || !fa2_exp.empty() ||
          !fu_tx.empty()  || !fu_exp.empty()  ||
          !qkn_tx.empty() || !qkn_exp.empty()) && cyc < MAX_CYC) {
    // Random output backpressure (~20% stall)
    dut.m_axis_fa2_tready = ((rng() % 5U) != 0U) ? 1 : 0;
    dut.m_axis_fu_tready  = ((rng() % 5U) != 0U) ? 1 : 0;
    dut.m_axis_qkn_tready = ((rng() % 5U) != 0U) ? 1 : 0;

    // Drive client inputs (hold valid steady if previous beat not yet accepted)
    if (!fa2_tx.empty()) {
      dut.s_axis_fa2_tvalid = 1;
      drive_req96(dut.s_axis_fa2_tdata, fa2_tx.front());
      dut.s_axis_fa2_tlast = fa2_tx.front().last;
    } else {
      dut.s_axis_fa2_tvalid = 0;
      dut.s_axis_fa2_tlast = 0;
    }
    if (!fu_tx.empty()) {
      dut.s_axis_fu_tvalid = 1;
      drive_req96(dut.s_axis_fu_tdata, fu_tx.front());
      dut.s_axis_fu_tlast = fu_tx.front().last;
    } else {
      dut.s_axis_fu_tvalid = 0;
      dut.s_axis_fu_tlast = 0;
    }
    if (!qkn_tx.empty()) {
      dut.s_axis_qkn_tvalid = 1;
      drive_qkn256(dut.s_axis_qkn_tdata, qkn_tx.front());
      dut.s_axis_qkn_tlast = qkn_tx.front().last;
    } else {
      dut.s_axis_qkn_tvalid = 0;
      dut.s_axis_qkn_tlast = 0;
    }

    dut.eval();
    bool acc_fa2 = dut.s_axis_fa2_tvalid && dut.s_axis_fa2_tready;
    bool acc_fu  = dut.s_axis_fu_tvalid  && dut.s_axis_fu_tready;
    bool acc_qkn = dut.s_axis_qkn_tvalid && dut.s_axis_qkn_tready;

    bool rx_fa2  = dut.m_axis_fa2_tvalid && dut.m_axis_fa2_tready;
    uint64_t d_fa2 = dut.m_axis_fa2_tdata;
    bool rx_fu   = dut.m_axis_fu_tvalid  && dut.m_axis_fu_tready;
    uint64_t d_fu  = dut.m_axis_fu_tdata;
    bool rx_qkn  = dut.m_axis_qkn_tvalid && dut.m_axis_qkn_tready;
    uint64_t d_qkn = dut.m_axis_qkn_tdata;

    tick();
    ++cyc;

    if (acc_fa2) { fa2_exp.push_back(fa2_tx.front()); fa2_tx.pop_front(); }
    if (acc_fu)  { fu_exp.push_back(fu_tx.front());   fu_tx.pop_front(); }
    if (acc_qkn) { qkn_exp.push_back(qkn_tx.front()); qkn_tx.pop_front(); }

    if (rx_fa2) {
      if (fa2_exp.empty()) { std::fprintf(stderr, "[FAIL] Spurious FA2 resp!\n"); return 1; }
      auto e = fa2_exp.front(); fa2_exp.pop_front();
      uint32_t res = static_cast<uint32_t>(d_fa2 & 0xFFFFFFFFULL);
      uint32_t tag = static_cast<uint32_t>((d_fa2 >> 32) & 0x1FFFULL);
      if (tag != e.tag) {
        if (++tag_errors <= 10)
          std::fprintf(stderr, "[FAIL][FA2] tag mismatch exp=0x%x got=0x%x\n", e.tag, tag);
      }
      if (e.op == MATH_OP_EXP2) chk_exp2.check(e.vec_idx, res, e.exp_res);
      else if (e.op == MATH_OP_RSQRT) chk_rsqrt.check(e.vec_idx, res, e.exp_res);
      else if (e.op == MATH_OP_RCP) chk_rcp.check(e.vec_idx, res, e.exp_res);
      else if (e.op == MATH_OP_SUB_SCALE) chk_subsc.check(e.vec_idx, res, e.exp_res);
    }
    if (rx_fu) {
      if (fu_exp.empty()) { std::fprintf(stderr, "[FAIL] Spurious FU resp!\n"); return 1; }
      auto e = fu_exp.front(); fu_exp.pop_front();
      uint32_t res = static_cast<uint32_t>(d_fu & 0xFFFFFFFFULL);
      uint32_t tag = static_cast<uint32_t>((d_fu >> 32) & 0x1FFFULL);
      if (tag != e.tag) {
        if (++tag_errors <= 10)
          std::fprintf(stderr, "[FAIL][FU] tag mismatch exp=0x%x got=0x%x\n", e.tag, tag);
      }
      if (e.op == MATH_OP_SILU_MUL) chk_silu.check(e.vec_idx, res, e.exp_res);
      else if (e.op == MATH_OP_SC_MAC) chk_scmac.check(e.vec_idx, res, e.exp_res);
    }
    if (rx_qkn) {
      if (qkn_exp.empty()) { std::fprintf(stderr, "[FAIL] Spurious QKN resp!\n"); return 1; }
      auto e = qkn_exp.front(); qkn_exp.pop_front();
      uint32_t ye = static_cast<uint32_t>(d_qkn & 0xFFFFFFFFULL);
      uint32_t yo = static_cast<uint32_t>((d_qkn >> 32) & 0xFFFFFFFFULL);
      chk_qkn.check(e.vec_idx * 2,     ye, e.exp_ye, "(ye)");
      chk_qkn.check(e.vec_idx * 2 + 1, yo, e.exp_yo, "(yo)");
    }
  }

  std::printf("[INFO][airtllm_fp32_stream_pipe] completed in %llu cycles, tag_errors=%llu\n",
              static_cast<unsigned long long>(cyc), static_cast<unsigned long long>(tag_errors));
  chk_exp2.summary();
  chk_rsqrt.summary();
  chk_rcp.summary();
  chk_subsc.summary();
  chk_silu.summary();
  chk_scmac.summary();
  chk_qkn.summary();

  bool ok = (cyc < MAX_CYC) && (tag_errors == 0) &&
            chk_exp2.passed() &&
            chk_rsqrt.passed() && chk_rcp.passed() &&
            chk_subsc.passed() &&
            chk_silu.passed() && chk_scmac.passed() && chk_qkn.passed();
  return ok ? 0 : 1;
}
