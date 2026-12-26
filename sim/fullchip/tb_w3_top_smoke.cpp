#include "airtllm_3ch_top_env.hpp"

using namespace airtllm_sim;

// Pure-integer bit-exact FP32 -> INT32 RNE (matching airtllm_v3_golden.py::fp32_to_i32_rne)
static inline int32_t fp32_to_i32_rne_hw(uint32_t x) {
  uint32_t u = flush_daz(x);
  if (fp32_is_nan(u)) return 0;
  uint32_t s = (u >> 31) & 1U;
  uint32_t e = (u >> 23) & 0xFFU;
  if (e == 0U) return 0;
  if (e == 0xFFU) return s ? -2147483520 : 2147483520;
  int32_t exp = static_cast<int32_t>(e) - 127;
  if (exp < -1) return 0;
  if (exp >= 31) return s ? -2147483520 : 2147483520;
  uint32_t mant = (1U << 23) | (u & 0x7FFFFFU);
  int32_t mag = 0;
  if (exp >= 23) {
    mag = static_cast<int32_t>(mant << (exp - 23));
  } else {
    int32_t sh = 23 - exp;
    uint32_t q = (sh >= 25) ? 0U : (mant >> sh);
    uint32_t g = (mant >> (sh - 1)) & 1U;
    uint32_t r = (sh >= 2) && ((mant & ((1U << (sh - 1)) - 1U)) != 0U) ? 1U : 0U;
    mag = static_cast<int32_t>(q + ((g && (r || (q & 1U))) ? 1U : 0U));
  }
  return s ? -mag : mag;
}

static inline uint32_t fp8_e4m3fn_to_fp32_u32(uint8_t b) {
  uint32_t sign = (b >> 7) & 1U;
  uint32_t exp  = (b >> 3) & 0xFU;
  uint32_t mant = b & 0x7U;
  if (exp == 0xFU && mant == 0x7U) return FP32_QNAN;
  if (exp == 0U) {
    if (mant == 0U) return sign << 31;
    float val = (static_cast<float>(mant) / 8.0f) * (1.0f / 64.0f);
    return f32_to_u32(sign ? -val : val);
  }
  float val = (1.0f + static_cast<float>(mant) / 8.0f) * std::ldexp(1.0f, static_cast<int>(exp) - 7);
  return f32_to_u32(sign ? -val : val);
}

// Bit-exact R06-A BFP41 Golden reference for smoke pipeline:
//   EMB_LOOKUP(BF16) -> RMSNORM_QUANT(8-way SoS, PURE_A8) -> 3-ch NVFP4 LM_HEAD_TOPK -> Global TopK-16
static std::vector<std::pair<uint32_t, uint32_t>> compute_smoke_golden_topk16(
    const std::vector<uint16_t>& emb_bf16,
    const std::vector<uint16_t>& gamma_bf16,
    const std::array<std::vector<uint8_t>, 3>& w_dp_ch,
    uint32_t tscale_u32,
    uint32_t vocab_size) {
  constexpr size_t K = 1024;
  constexpr size_t G = K / 16; // 64
  constexpr uint32_t EPS_U32      = 0x358637BDU; // 1e-6
  constexpr uint32_t INV_K_1024   = 0x3A800000U; // 1/1024
  constexpr uint32_t FP32_INV_127 = 0x3C010204U; // 1/127
  static const int8_t NVFP4_2X[16] = {0, 1, 2, 3, 4, 6, 8, 12, 0, -1, -2, -3, -4, -6, -8, -12};

  // 1. EMB BF16 -> FP32 + 8-way interleaved SoS + 3-stage tree
  std::array<uint32_t, K> x{};
  uint32_t acc8[8] = {};
  for (size_t k = 0; k < K; ++k) {
    x[k] = bf16_to_fp32_hw(emb_bf16[k]);
    acc8[k & 7U] = fp32_add_hw_ref(acc8[k & 7U], fp32_mul_hw_ref(x[k], x[k]));
  }
  uint32_t s01 = fp32_add_hw_ref(acc8[0], acc8[1]);
  uint32_t s23 = fp32_add_hw_ref(acc8[2], acc8[3]);
  uint32_t s45 = fp32_add_hw_ref(acc8[4], acc8[5]);
  uint32_t s67 = fp32_add_hw_ref(acc8[6], acc8[7]);
  uint32_t sos = fp32_add_hw_ref(fp32_add_hw_ref(s01, s23), fp32_add_hw_ref(s45, s67));
  uint32_t inv_rms = fp32_rsqrt_hw_ref(fp32_add_hw_ref(fp32_mul_hw_ref(sos, INV_K_1024), EPS_U32));

  // 2. RMSNorm + Group-16 PURE_A8 Quant
  std::array<int8_t, K>   aq{};
  std::array<uint16_t, G> asc{};
  for (size_t g = 0; g < G; ++g) {
    uint32_t y_grp[16];
    uint32_t amax = 0U;
    for (size_t i = 0; i < 16; ++i) {
      size_t k = g * 16 + i;
      uint32_t yv = fp32_bf16_mul_hw_ref(fp32_mul_hw_ref(x[k], inv_rms), gamma_bf16[k]);
      y_grp[i] = yv;
      uint32_t av = yv & 0x7FFFFFFFU;
      if (av > amax) amax = av;
    }
    uint16_t sc_bf = fp32_to_bf16_hw(fp32_mul_hw_ref(amax, FP32_INV_127));
    asc[g] = sc_bf;
    uint32_t sc_u32 = bf16_to_fp32_hw(sc_bf);
    uint32_t inv_sc = ((sc_u32 & 0x7F800000U) != 0U) ? fp32_rcp_hw_ref(sc_u32) : FP32_POS_ZERO;
    for (size_t i = 0; i < 16; ++i) {
      int32_t qi = fp32_to_i32_rne_hw(fp32_mul_hw_ref(y_grp[i], inv_sc));
      if (qi > 127) qi = 127;
      if (qi < -127) qi = -127;
      aq[g * 16 + i] = static_cast<int8_t>(qi);
    }
  }

  // 3. DirectPack NVFP4 unpack + R06-A BFP41 GEMM across all 3 channels (N=32/ch)
  std::vector<std::pair<uint32_t, uint32_t>> all_logits;
  all_logits.reserve(96);
  for (uint32_t ch = 0; ch < 3; ++ch) {
    const auto& buf = w_dp_ch[ch];
    uint8_t w_nib[32][K]{};
    uint8_t w_sc[32][G]{};
    for (size_t kb = 0; kb < 8; ++kb) {
      const uint8_t* blk = buf.data() + kb * 36 * 64;
      for (size_t step = 0; step < 16; ++step) {
        for (size_t h = 0; h < 2; ++h) {
          const uint8_t* bt = blk + (step * 2 + h) * 64;
          for (size_t c = 0; c < 8; ++c) {
            for (size_t dk = 0; dk < 8; ++dk) {
              uint8_t b = bt[c * 8 + dk];
              size_t k_idx = kb * 128 + step * 8 + dk;
              w_nib[h * 8 + c][k_idx]      = b & 0x0FU;
              w_nib[16 + h * 8 + c][k_idx] = (b >> 4) & 0x0FU;
            }
          }
        }
      }
      for (size_t gh = 0; gh < 2; ++gh) {
        for (size_t h = 0; h < 2; ++h) {
          const uint8_t* bt = blk + (32 + gh * 2 + h) * 64;
          for (size_t c = 0; c < 8; ++c) {
            for (size_t dg = 0; dg < 4; ++dg) {
              size_t g_idx = kb * 8 + gh * 4 + dg;
              w_sc[h * 8 + c][g_idx]      = bt[(c * 4 + dg) * 2 + 0];
              w_sc[16 + h * 8 + c][g_idx] = bt[(c * 4 + dg) * 2 + 1];
            }
          }
        }
      }
    }

    for (uint32_t n = 0; n < 32; ++n) {
      uint32_t gid = ch * 32U + n;
      if (gid >= vocab_size) {
        all_logits.push_back({gid, FP32_NEG_INF});
        continue;
      }
      int64_t m_acc = 0;
      int32_t e_acc = 0;
      bool vld = false;
      for (size_t g = 0; g < G; ++g) {
        int32_t dot = 0;
        for (size_t i = 0; i < 16; ++i) {
          dot += static_cast<int32_t>(aq[g * 16 + i]) * static_cast<int32_t>(NVFP4_2X[w_nib[n][g * 16 + i]]);
        }
        uint16_t u16 = asc[g];
        uint32_t a_sgn = (u16 >> 15) & 1U;
        int32_t  e_a   = static_cast<int32_t>((u16 >> 7) & 0xFFU);
        int32_t  m_a   = static_cast<int32_t>(128U | (u16 & 0x7FU));
        uint32_t wu    = fp8_e4m3fn_to_fp32_u32(w_sc[n][g]);
        int32_t  e_w   = static_cast<int32_t>((wu >> 23) & 0xFFU);
        int32_t  m_w   = static_cast<int32_t>(8U | ((wu >> 20) & 7U));
        if (dot == 0 || e_a == 0 || e_w == 0) continue;
        int64_t p28 = static_cast<int64_t>(a_sgn ? -dot : dot) * static_cast<int64_t>(m_a * m_w);
        int32_t e_sum = e_a + e_w;
        int64_t p_al = 0;
        int32_t e_term = 0;
        if (p28 >= -4096 && p28 <= 4095) {
          p_al = p28 << 20; e_term = e_sum - 20;
        } else if (p28 >= -1048576 && p28 <= 1048575) {
          p_al = p28 << 12; e_term = e_sum - 12;
        } else {
          p_al = p28 << 4;  e_term = e_sum - 4;
        }
        if (!vld) {
          m_acc = p_al; e_acc = e_term; vld = true;
        } else {
          int32_t diff = e_term - e_acc;
          if (diff > 0) {
            m_acc = p_al + ((diff >= 32) ? 0LL : (m_acc >> diff));
            e_acc = e_term;
          } else {
            int32_t sh = -diff;
            m_acc = m_acc + ((sh >= 32) ? 0LL : (p_al >> sh));
          }
        }
      }
      uint32_t acc_u32 = 0U;
      if (vld && m_acc != 0) {
        uint32_t sgn = (m_acc < 0) ? 1U : 0U;
        uint64_t mag = static_cast<uint64_t>(sgn ? -m_acc : m_acc);
        int32_t msb = 63 - __builtin_clzll(mag);
        int32_t exp = e_acc + msb - 137;
        uint64_t mant = 0;
        if (msb <= 23) {
          mant = mag << (23 - msb);
        } else {
          int32_t rsh = msb - 23;
          mant = mag >> rsh;
          uint64_t gb = (mag >> (rsh - 1)) & 1ULL;
          uint64_t rs = ((mag & ((1ULL << (rsh - 1)) - 1ULL)) != 0ULL) ? 1ULL : 0ULL;
          if (gb && (rs || (mant & 1ULL))) {
            ++mant;
            if (mant == (1ULL << 24)) { mant >>= 1; ++exp; }
          }
        }
        if (exp <= 0) acc_u32 = sgn << 31;
        else if (exp >= 255) acc_u32 = (sgn << 31) | 0x7F800000U;
        else acc_u32 = (sgn << 31) | (static_cast<uint32_t>(exp) << 23) | static_cast<uint32_t>(mant & 0x7FFFFFULL);
      }
      uint32_t score = fp32_mul_hw_ref(acc_u32, tscale_u32);
      all_logits.push_back({gid, score});
    }
  }

  std::stable_sort(all_logits.begin(), all_logits.end(),
                   [](const std::pair<uint32_t, uint32_t>& a, const std::pair<uint32_t, uint32_t>& b) {
                     if (fp32_gt_hw(a.second, b.second)) return true;
                     if (fp32_gt_hw(b.second, a.second)) return false;
                     return a.first < b.first;
                   });
  all_logits.resize(16);
  return all_logits;
}

// Wave 3 Full-Chip Integration Smoke Test for airtllm_3ch_top:
//   1. CSR VERSION / HW_CAPS + 3-domain equal-depth reset release
//   2. Dual-Channel Scheme-A Boot Load (PS-DDR4 DDR_HIGH Mode A -> CH0 MIG0 + CH1 MIG1 simultaneously)
//   3. OP_LOAD_HUB_GAMMA (Mode C ARID=1 -> 8 URAM Hub gamma table)
//   4. OP_EMB_LOOKUP -> OP_RMSNORM_QUANT (SRC_RES_BUF) -> OP_LM_HEAD_TOPK (3-ch distinct weights @ CH2_BASE=0x08_0000_0000)
//   5. Exact 0-ULP Golden TopK-16 verification (all 16 IDs + scores) + OCM Flush + Doorbell + IRQ!
//   6. Zero AXI4 protocol errors, zero DECERR & zero BL31 OCM violations across all 6 AXI4 master ports!
int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  double clk_hp_mhz   = 250.0;
  bool   random_stall = false;
  for (int i = 1; i < argc; ++i) {
    std::string a = argv[i];
    if (a == "--clk-hp" && i + 1 < argc) clk_hp_mhz = std::stod(argv[++i]);
    else if (a == "--random-stall") random_stall = true;
  }

  // Load Wave 2/3 Golden vectors for bit-exact smoke check
  auto nvfp4_dp  = load_bin_vec<uint8_t>(vec_dir + "/vec_gemm_directpack/nvfp4_directpack.bin");
  auto wint8_dp  = load_bin_vec<uint8_t>(vec_dir + "/vec_gemm_directpack/wint8_directpack.bin");
  auto res_in    = load_bin_vec<uint32_t>(vec_dir + "/vec_vechub_nq_moe/nq_res_in.bin");
  auto gamma_bf  = load_bin_vec<uint16_t>(vec_dir + "/vec_vechub_nq_moe/nq_gamma_bf16.bin");

  uint32_t NVFP4_TSCALE = 0x39087388U;
  {
    std::ifstream mf(vec_dir + "/manifest.json");
    std::string line;
    while (std::getline(mf, line)) {
      auto pos = line.find("nvfp4_tscale_hex");
      if (pos != std::string::npos) {
        auto hx = line.find("0x", pos);
        if (hx != std::string::npos)
          NVFP4_TSCALE = static_cast<uint32_t>(std::stoul(line.substr(hx), nullptr, 16));
      }
    }
  }

  uint64_t hp_period_ps = Airtllm3ChTopEnv::hp_mhz_to_period_ps(clk_hp_mhz);
  Airtllm3ChTopEnv env(/*realistic_bw=*/true, /*ps_agg_gbps=*/13.0, hp_period_ps, random_stall);
  env.release_resets();
  std::printf("[CFG][top_smoke] clk_hp=%.2f MHz (%llu ps) random_stall=%d CH2_BASE=0x08_0000_0000\n",
              env.hp_clk_mhz(), static_cast<unsigned long long>(hp_period_ps), random_stall ? 1 : 0);

  bool ok = true;

  // 1. CSR VERSION / HW_CAPS check
  uint32_t ver  = env.csr_read32(csr::VERSION);
  uint32_t caps = env.csr_read32(csr::HW_CAPS);
  if (ver != 0xA3030001U || caps != 0x10184020U) {
    std::fprintf(stderr, "[FAIL][top_smoke:CSR] VERSION=0x%08x HW_CAPS=0x%08x\n", ver, caps);
    ok = false;
  } else {
    std::printf("[PASS][top_smoke:CSR] VERSION=0x%08x HW_CAPS=0x%08x\n", ver, caps);
  }

  // Configure legal ZynqMP PS8 physical memory map (DDR_HIGH 0x08_0000_0000.. + Safe OCM 0x00_FFFC_0000)
  const uint64_t PS_CH2_BASE   = 0x0800000000ULL; // ZynqMP DDR_HIGH base (16 KiB aligned)
  const uint64_t PS_BOOT_BASE  = 0x0800200000ULL; // +2 MiB relative to CH2_BASE (16 KiB aligned)
  const uint64_t PS_GAMMA_BASE = 0x0800400000ULL; // +4 MiB relative to CH2_BASE
  const uint64_t PS_EMB_BASE   = 0x0800500000ULL; // 40-bit absolute EMB_BASE
  const uint64_t OCM_SAFE_BASE = 0x00FFFC0000ULL; // Safe OCM (< 0x00_FFFE_A000 BL31 guard!)

  env.csr_write32(csr::CH2_BASE_LO,   static_cast<uint32_t>(PS_CH2_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::CH2_BASE_HI,   static_cast<uint32_t>(PS_CH2_BASE >> 32));
  env.csr_write32(csr::EMB_BASE_LO,   static_cast<uint32_t>(PS_EMB_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::EMB_BASE_HI,   static_cast<uint32_t>(PS_EMB_BASE >> 32));
  env.csr_write32(csr::OCM_BASE_LO,   static_cast<uint32_t>(OCM_SAFE_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::OCM_BASE_HI,   static_cast<uint32_t>(OCM_SAFE_BASE >> 32));
  env.csr_write32(csr::GAMMA_DDR_LO,  static_cast<uint32_t>(PS_GAMMA_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::GAMMA_DDR_HI,  static_cast<uint32_t>(PS_GAMMA_BASE >> 32));
  env.csr_write32(csr::RMS_EPS,       0x358637BDU);
  env.set_step_csr(/*tok_id=*/3U, /*pos=*/0U, /*kv_len=*/1U, /*batch_m=*/1U, /*is_prefill=*/false);
  env.csr_write32(csr::VOCAB_SIZE,    90U);
  env.csr_write32(csr::LMH_SPLIT_LO,  32U | (32U << 16));
  env.csr_write32(csr::LMH_SPLIT_HI,  32U);
  env.csr_write32(csr::WDT_LIMIT,     2000000U);

  // 2. Build Dual-Channel Scheme A boot blob: 72 beats of NVFP4 to CH0 + 72 beats of distinct pattern to CH1!
  const size_t n_beats_per_ch = 72; // 4608 B each -> 144 linear beats (9216 B) interleaved
  std::vector<uint8_t> ch0_img = nvfp4_dp;
  std::vector<uint8_t> ch1_img(n_beats_per_ch * 64);
  for (size_t i = 0; i < ch1_img.size(); ++i) ch1_img[i] = static_cast<uint8_t>(nvfp4_dp[i] ^ 0x5AU);

  std::vector<uint8_t> boot_linear(2 * n_beats_per_ch * 64, 0);
  for (size_t b = 0; b < n_beats_per_ch; ++b) {
    for (int q = 0; q < 4; ++q) {
      size_t dst_beat = b * 2 + (q / 2);
      size_t dst_half = (q % 2) * 32;
      std::memcpy(&boot_linear[dst_beat * 64 + dst_half],      &ch0_img[b * 64 + q * 16], 16);
      std::memcpy(&boot_linear[dst_beat * 64 + dst_half + 16], &ch1_img[b * 64 + q * 16], 16);
    }
  }
  env.ps_hp.mem.write_ps_modea_linear(PS_BOOT_BASE, boot_linear.data(), 2 * n_beats_per_ch);

  // Load Hub gamma (1024 BF16 = 2048 B = 128 x 128b beats) into PS DDR4
  env.ps_hp.mem.write_bytes(PS_GAMMA_BASE, reinterpret_cast<const uint8_t*>(gamma_bf.data()), gamma_bf.size() * 2);

  // Load BF16 embedding table row #3 (1024 BF16 = 2048 B = 128 x 128b beats)
  std::vector<uint16_t> emb_row3(1024);
  for (int i = 0; i < 1024; ++i) emb_row3[i] = static_cast<uint16_t>(res_in[i] >> 16);
  env.ps_hp.mem.write_bytes(PS_EMB_BASE + 3ULL * 2048ULL,
                            reinterpret_cast<const uint8_t*>(emb_row3.data()), emb_row3.size() * 2);

  // Build DISTINCT 3-channel K=1024 (8 k_blks) x N=32 NVFP4 weights on CH0, CH1, CH2 at beat 0x100:
  //   CH0: base nvfp4_dp; CH1: swapped k_blk + odd-beat sign flip; CH2: sign-flipped nibbles -> CH2 wins TopK ranks!
  const uint32_t GEMM_BEAT = 0x100U;
  std::array<std::vector<uint8_t>, 3> w_k1024;
  for (int c = 0; c < 3; ++c) w_k1024[c].resize(288 * 64);
  for (int kb = 0; kb < 8; ++kb) {
    size_t src0 = static_cast<size_t>(kb & 1) * 36 * 64;
    size_t src1 = static_cast<size_t>((kb + 1) & 1) * 36 * 64;
    std::memcpy(&w_k1024[0][kb * 36 * 64], &nvfp4_dp[src0], 36 * 64);
    std::memcpy(&w_k1024[1][kb * 36 * 64], &nvfp4_dp[src1], 36 * 64);
    std::memcpy(&w_k1024[2][kb * 36 * 64], &nvfp4_dp[src0], 36 * 64);
    for (int bt = 0; bt < 32; ++bt) {
      if ((bt & 1) == 0) {
        for (int b = 0; b < 64; ++b) w_k1024[1][(kb * 36 + bt) * 64 + b] ^= 0x88U;
      }
      for (int b = 0; b < 64; ++b) w_k1024[2][(kb * 36 + bt) * 64 + b] ^= 0x88U;
    }
  }
  env.mig0.mem.write_pl_mig_linear(static_cast<uint64_t>(GEMM_BEAT) * 64ULL, w_k1024[0].data(), w_k1024[0].size());
  env.mig1.mem.write_pl_mig_linear(static_cast<uint64_t>(GEMM_BEAT) * 64ULL, w_k1024[1].data(), w_k1024[1].size());
  env.ps_hp.mem.write_ps_modea_linear(PS_CH2_BASE + static_cast<uint64_t>(GEMM_BEAT) * 64ULL, w_k1024[2].data(), 288);

  // Compute exact 0-ULP Golden TopK-16 across ALL 3 channels (CH0/CH1/CH2)
  auto exp_tk = compute_smoke_golden_topk16(emb_row3, gamma_bf, w_k1024, NVFP4_TSCALE, 90U);

  // Program 5-descriptor smoke sequence in DESC_RAM:
  //   [0] OP_BOOT_WGT_LOAD (Dual-Ch Scheme A: base_ch2_beat relative to PS_CH2_BASE!)
  //   [1] OP_LOAD_HUB_GAMMA (base_ch2_beat relative to PS_CH2_BASE!)
  //   [2] OP_EMB_LOOKUP (tok_id=3, K=1024 BF16 -> Hub res_buf via 40b abs EMB_BASE)
  //   [3] OP_RMSNORM_QUANT (SRC_RES_BUF, K=1024, PURE_A8 -> broadcast to CH0/CH1/CH2)
  //   [4] OP_LM_HEAD_TOPK (K=1024, N=32/32/32 NVFP4 -> Local TopK-16 -> Global TopK-16 -> OCM Flush + IRQ!)
  std::vector<Desc256Pack> prog;
  {
    Desc256Pack d;
    d.opcode = 1; d.ch_mask = 0x3;
    d.base_ch0_beat = 0; d.base_ch1_beat = 0;
    d.base_ch2_beat = static_cast<uint32_t>((PS_BOOT_BASE - PS_CH2_BASE) >> 6);
    d.aux_word_lo   = static_cast<uint32_t>(2 * n_beats_per_ch);
    d.aux_word_hi   = 0x0003;
    prog.push_back(d);
  }
  {
    Desc256Pack d;
    d.opcode = 2; d.ch_mask = 0x7; d.dim_k = 1024;
    d.base_ch2_beat = static_cast<uint32_t>((PS_GAMMA_BASE - PS_CH2_BASE) >> 6);
    d.aux_word_lo   = 128; // 128 x 128b beats
    prog.push_back(d);
  }
  {
    Desc256Pack d;
    d.opcode = 4; d.act_fmt = 3; d.ch_mask = 0x7; d.flag_use_csr_step = true; d.dim_k = 1024;
    d.aux_word_lo = 128; // 1024 * 2B / 16B
    d.aux_word_hi = (1U << 15); // emb_is_bf16
    prog.push_back(d);
  }
  {
    Desc256Pack d;
    d.opcode = 5; d.act_fmt = 0; d.ch_mask = 0x7; d.flag_res_add = false; d.flag_use_csr_step = true;
    d.dim_k = 1024; d.layer_idx = 0; d.gamma_sub_idx = 0;
    prog.push_back(d);
  }
  {
    Desc256Pack d;
    d.opcode = 11; d.wgt_fmt = 0; d.act_fmt = 0; d.hub_reduce_mode = 3; d.ch_mask = 0x7;
    d.flag_direct_stream = true; d.flag_push_ocm = true; d.flag_last_desc = true;
    d.dim_k = 1024; d.dim_n_ch0 = 32; d.dim_n_ch1 = 32; d.dim_n_ch2 = 32;
    d.base_ch0_beat = GEMM_BEAT; d.base_ch1_beat = GEMM_BEAT; d.base_ch2_beat = GEMM_BEAT;
    d.aux_word_lo = NVFP4_TSCALE;
    prog.push_back(d);
  }

  std::vector<uint32_t> desc_words;
  for (const auto& d : prog) {
    auto w = d.pack();
    desc_words.insert(desc_words.end(), w.begin(), w.end());
  }
  env.write_desc_table(desc_words, 0);

  auto rr = env.start_and_wait_irq(0, static_cast<uint16_t>(prog.size()), false, random_stall ? 2000000ULL : 500000ULL);
  env.print_bw_summary("W3_TOP_SMOKE", rr);

  // Verify Scheme-A Boot wrote CH0 MIG0 & CH1 MIG1 bit-for-bit identically!
  std::vector<uint8_t> got_c0(ch0_img.size()), got_c1(ch1_img.size());
  env.mig0.mem.read_pl_mig_linear(0, got_c0.data(), got_c0.size());
  env.mig1.mem.read_pl_mig_linear(0, got_c1.data(), got_c1.size());
  size_t c0_mm = 0, c1_mm = 0;
  for (size_t i = 0; i < ch0_img.size(); ++i) {
    if (got_c0[i] != ch0_img[i]) ++c0_mm;
    if (got_c1[i] != ch1_img[i]) ++c1_mm;
  }
  bool boot_ok = (c0_mm == 0 && c1_mm == 0);
  std::printf("[%s][top_smoke:SchemeA_DualBoot] ch0_mm=%zu/%zu ch1_mm=%zu/%zu\n",
              boot_ok ? "PASS" : "FAIL", c0_mm, ch0_img.size(), c1_mm, ch1_img.size());
  ok &= boot_ok;

  // Verify OCM TopK-16 matches CSR TopK-16 + Doorbell + EXACT 0-ULP Golden across ALL 16 entries (incl. CH2)!
  auto csr_tk = env.read_csr_topk16();
  uint32_t ocm_tk_raw[32];
  env.ps_hp.mem.read_bytes(OCM_SAFE_BASE, reinterpret_cast<uint8_t*>(ocm_tk_raw), 128);
  uint32_t ocm_dbell = 0;
  env.ps_hp.mem.read_bytes(OCM_SAFE_BASE + 0x200ULL, reinterpret_cast<uint8_t*>(&ocm_dbell), 4);
  size_t ocm_mm = 0, id_mm = 0, ch2_hits = 0;
  Fp32Checker tk_chk("W3_TOP_SMOKE_TopK16_0ULP");
  for (int i = 0; i < 16; ++i) {
    uint32_t ocm_id = ocm_tk_raw[i * 2];
    uint32_t ocm_sc = ocm_tk_raw[i * 2 + 1];
    if (ocm_sc != csr_tk[i].second || ocm_id != csr_tk[i].first) ++ocm_mm;
    if (csr_tk[i].first != exp_tk[i].first) {
      std::fprintf(stderr, "  [ID-MISMATCH][top_smoke] rank=%d got_id=%u (0x%08x) exp_id=%u (0x%08x)\n",
                   i, csr_tk[i].first, csr_tk[i].second, exp_tk[i].first, exp_tk[i].second);
      ++id_mm;
    }
    tk_chk.check(static_cast<uint64_t>(i), csr_tk[i].second, exp_tk[i].second);
    if (csr_tk[i].first >= 64U && csr_tk[i].first < 90U) ++ch2_hits;
  }
  tk_chk.summary();
  bool dbell_ok = ((ocm_dbell & 0xFFFFFF00U) == 0xA303DB00U);
  bool topk_ok = (ocm_mm == 0) && dbell_ok && (id_mm == 0) && tk_chk.passed() && (ch2_hits > 0);
  std::printf("[%s][top_smoke:TopK16_0ULP_OCM_Sync] ocm_mm=%zu/16 id_mm=%zu/16 ch2_in_topk=%zu dbell=0x%08x top0=(id=%u, score=0x%08x)\n",
              topk_ok ? "PASS" : "FAIL", ocm_mm, id_mm, ch2_hits, ocm_dbell, csr_tk[0].first, csr_tk[0].second);
  ok &= topk_ok;

  if (!rr.ok) {
    std::fprintf(stderr, "[FAIL][top_smoke:Exec] timeout=%d status=0x%08x err_detail=0x%08x axi_err=%llu\n",
                 rr.timeout ? 1 : 0, rr.status, rr.err_detail,
                 static_cast<unsigned long long>(env.total_axi_errors()));
    ok = false;
  }
  env.print_ddr_physics_summary("W3_TOP_SMOKE");
  std::printf("[%s][airtllm_3ch_top SMOKE] mig0_err=%llu mig1_err=%llu ps_err=%llu decerr=%llu bl31_err=%llu\n",
              ok ? "PASS" : "FAIL",
              static_cast<unsigned long long>(env.mig0.protocol_errors),
              static_cast<unsigned long long>(env.mig1.protocol_errors),
              static_cast<unsigned long long>(env.ps_hp.protocol_errors),
              static_cast<unsigned long long>(env.ps_hp.decerr_count),
              static_cast<unsigned long long>(env.ps_hp.bl31_ocm_violations));
  return ok ? 0 : 1;
}
