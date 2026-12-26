#include "airtllm_bfp41_ref.h"

#include <limits.h>
#include <string.h>

/* ============================================================================
 * Frozen 128-entry RSQRT_SEED_LUT verbatim from rtl/pkg/airtllm_pkg.sv
 * Guarantees 100% bit-exact 0-ULP parity across x86_64 & aarch64 (0 libm drift).
 * ============================================================================ */
static const uint32_t AIRTLLM_RSQRT_SEED_LUT[128] = {
  0x3F7F017Eu, 0x3F7D0D3Eu, 0x3F7B2452u, 0x3F79464Eu,
  0x3F7772CBu, 0x3F75A969u, 0x3F73E9CBu, 0x3F723399u,
  0x3F708681u, 0x3F6EE232u, 0x3F6D4660u, 0x3F6BB2C5u,
  0x3F6A271Au, 0x3F68A31Du, 0x3F672691u, 0x3F65B139u,
  0x3F6442DBu, 0x3F62DB41u, 0x3F617A36u, 0x3F601F87u,
  0x3F5ECB04u, 0x3F5D7C7Fu, 0x3F5C33CCu, 0x3F5AF0BFu,
  0x3F59B330u, 0x3F587AF7u, 0x3F5747EEu, 0x3F5619F2u,
  0x3F54F0DFu, 0x3F53CC93u, 0x3F52ACEEu, 0x3F5191D1u,
  0x3F507B1Du, 0x3F4F68B6u, 0x3F4E5A7Fu, 0x3F4D505Eu,
  0x3F4C4A38u, 0x3F4B47F4u, 0x3F4A497Au, 0x3F494EB3u,
  0x3F485787u, 0x3F4763E2u, 0x3F4673ACu, 0x3F4586D3u,
  0x3F449D42u, 0x3F43B6E6u, 0x3F42D3ADu, 0x3F41F383u,
  0x3F411659u, 0x3F403C1Cu, 0x3F3F64BDu, 0x3F3E902Cu,
  0x3F3DBE58u, 0x3F3CEF34u, 0x3F3C22B1u, 0x3F3B58C0u,
  0x3F3A9154u, 0x3F39CC60u, 0x3F3909D6u, 0x3F3849AAu,
  0x3F378BD0u, 0x3F36D03Du, 0x3F3616E4u, 0x3F355FBAu,
  0x3F3450FCu, 0x3F32EF41u, 0x3F319589u, 0x3F304387u,
  0x3F2EF8F2u, 0x3F2DB587u, 0x3F2C7904u, 0x3F2B432Au,
  0x3F2A13C0u, 0x3F28EA8Cu, 0x3F27C759u, 0x3F26A9F4u,
  0x3F25922Cu, 0x3F247FD3u, 0x3F2372BDu, 0x3F226ABEu,
  0x3F2167AFu, 0x3F206968u, 0x3F1F6FC4u, 0x3F1E7AA0u,
  0x3F1D89D9u, 0x3F1C9D4Eu, 0x3F1BB4E1u, 0x3F1AD073u,
  0x3F19EFE6u, 0x3F191320u, 0x3F183A05u, 0x3F17647Cu,
  0x3F16926Cu, 0x3F15C3BCu, 0x3F14F857u, 0x3F143026u,
  0x3F136B13u, 0x3F12A90Bu, 0x3F11E9F9u, 0x3F112DCAu,
  0x3F10746Du, 0x3F0FBDCEu, 0x3F0F09DDu, 0x3F0E5889u,
  0x3F0DA9C2u, 0x3F0CFD79u, 0x3F0C539Fu, 0x3F0BAC25u,
  0x3F0B06FDu, 0x3F0A641Au, 0x3F09C36Du, 0x3F0924ECu,
  0x3F088889u, 0x3F07EE37u, 0x3F0755EDu, 0x3F06BF9Eu,
  0x3F062B40u, 0x3F0598C7u, 0x3F05082Au, 0x3F04795Fu,
  0x3F03EC5Cu, 0x3F036117u, 0x3F02D788u, 0x3F024FA6u,
  0x3F01C967u, 0x3F0144C4u, 0x3F00C1B4u, 0x3F004030u
};

static inline int32_t clz32_portable(uint32_t v) {
#if defined(__GNUC__) || defined(__clang__)
  return (int32_t)__builtin_clz(v);
#else
  int32_t n = 0;
  for (uint32_t mask = 0x80000000u; mask != 0u; mask >>= 1) {
    if ((v & mask) != 0u) break;
    ++n;
  }
  return n;
#endif
}

static inline int32_t clz64_portable(uint64_t v) {
#if defined(__GNUC__) || defined(__clang__)
  return (int32_t)__builtin_clzll(v);
#else
  int32_t n = 0;
  for (uint64_t mask = 0x8000000000000000ull; mask != 0ull; mask >>= 1) {
    if ((v & mask) != 0ull) break;
    ++n;
  }
  return n;
#endif
}

static inline int64_t ashr64_portable(int64_t v, int32_t sh) {
  if (sh <= 0) return v;
  if (sh >= 64) return (v < 0) ? -1 : 0;
  if (v < 0) {
    return (int64_t)(~((~(uint64_t)v) >> sh));
  }
  return (int64_t)((uint64_t)v >> sh);
}

static inline uint32_t fp32_to_ordered(uint32_t u) {
  return ((u & 0x80000000u) != 0u) ? (~u) : (u ^ 0x80000000u);
}

static inline uint32_t fp32_ldexp_hw(uint32_t x, int32_t shift) {
  uint32_t u = airtllm_fp32_flush_daz(x);
  uint32_t s = u & 0x80000000u;
  uint32_t e = (u >> 23) & 0xFFu;
  uint32_t m = u & 0x7FFFFFu;
  if (e == 0u || e == 0xFFu) return u;
  int32_t en = (int32_t)e + shift;
  if (en >= 0xFF) return s | 0x7F800000u;
  if (en <= 0) return s;
  return s | ((uint32_t)en << 23) | m;
}

uint32_t airtllm_fp32_flush_daz(uint32_t u) {
  return ((u & 0x7F800000u) == 0u) ? (u & 0x80000000u) : u;
}

bool airtllm_fp32_is_nan(uint32_t u) {
  return ((u & 0x7F800000u) == 0x7F800000u) && ((u & 0x007FFFFFu) != 0u);
}

uint32_t airtllm_fp32_ulp_diff(uint32_t a, uint32_t b) {
  if (a == b) return 0u;
  if (airtllm_fp32_is_nan(a) && airtllm_fp32_is_nan(b)) return 0u;
  if (airtllm_fp32_is_nan(a) || airtllm_fp32_is_nan(b)) return UINT32_MAX;
  uint32_t oa = fp32_to_ordered(a);
  uint32_t ob = fp32_to_ordered(b);
  return (oa >= ob) ? (oa - ob) : (ob - oa);
}

bool airtllm_fp32_gt_hw(uint32_t lhs, uint32_t rhs) {
  bool lhs_neg = (lhs >> 31) != 0u;
  bool rhs_neg = (rhs >> 31) != 0u;
  uint32_t lhs_mag = lhs & 0x7FFFFFFFu;
  uint32_t rhs_mag = rhs & 0x7FFFFFFFu;
  if (lhs_mag == 0u && rhs_mag == 0u) return false;
  if (lhs_neg != rhs_neg) return rhs_neg;
  return lhs_neg ? (lhs_mag < rhs_mag) : (lhs_mag > rhs_mag);
}

uint32_t airtllm_bf16_to_fp32(uint16_t b) {
  return airtllm_fp32_flush_daz((uint32_t)b << 16);
}

uint16_t airtllm_fp32_to_bf16_rne(uint32_t x) {
  uint32_t u = airtllm_fp32_flush_daz(x);
  uint32_t exp = (u >> 23) & 0xFFu;
  uint32_t mant = u & 0x7FFFFFu;
  if (exp == 0xFFu) return (mant != 0u) ? 0x7FC0u : (uint16_t)(u >> 16);
  if (exp == 0u) return (uint16_t)((u >> 16) & 0x8000u);
  uint32_t bias = 0x7FFFu + ((u >> 16) & 1u);
  return (uint16_t)((u + bias) >> 16);
}

uint32_t airtllm_fp32_add_hw(uint32_t a, uint32_t b) {
  a = airtllm_fp32_flush_daz(a);
  b = airtllm_fp32_flush_daz(b);
  uint32_t sa = (a >> 31) & 1u;
  uint32_t ea = (a >> 23) & 0xFFu;
  uint32_t fa = a & 0x7FFFFFu;
  uint32_t sb = (b >> 31) & 1u;
  uint32_t eb = (b >> 23) & 0xFFu;
  uint32_t fb = b & 0x7FFFFFu;

  if ((ea == 0xFFu && fa != 0u) || (eb == 0xFFu && fb != 0u)) return AIRTLLM_FP32_QNAN;
  if (ea == 0xFFu && eb == 0xFFu) return (sa != sb) ? AIRTLLM_FP32_QNAN : a;
  if (ea == 0xFFu) return a;
  if (eb == 0xFFu) return b;
  if (ea == 0u && eb == 0u) return (sa & sb) << 31;
  if (ea == 0u) return b;
  if (eb == 0u) return a;

  if ((a & 0x7FFFFFFFu) < (b & 0x7FFFFFFFu)) {
    uint32_t ts = sa; sa = sb; sb = ts;
    uint32_t te = ea; ea = eb; eb = te;
    uint32_t tf = fa; fa = fb; fb = tf;
  }

  uint32_t ma = (1u << 23) | fa;
  uint32_t mb = (1u << 23) | fb;
  uint32_t diff = ea - eb;

  uint32_t ma_ext = ma << 3;
  uint32_t mb_ext = 0u;
  if (diff == 0u) {
    mb_ext = mb << 3;
  } else if (diff >= 27u) {
    mb_ext = 1u;
  } else {
    uint32_t mb_sh = mb << 3;
    uint32_t sticky = ((mb_sh & ((1u << diff) - 1u)) != 0u) ? 1u : 0u;
    mb_ext = (mb_sh >> diff) | sticky;
  }

  uint32_t m_sum = 0u;
  int32_t exp_out = (int32_t)ea;
  if (sa == sb) {
    m_sum = ma_ext + mb_ext;
    if ((m_sum & (1u << 27)) != 0u) {
      uint32_t st = m_sum & 1u;
      m_sum = (m_sum >> 1) | st;
      ++exp_out;
    }
  } else {
    m_sum = ma_ext - mb_ext;
    if (m_sum == 0u) return 0u;
    int32_t msb_pos = 31 - clz32_portable(m_sum);
    int32_t lz = 26 - msb_pos;
    if (lz > 0) {
      m_sum <<= lz;
      exp_out -= lz;
    }
  }

  uint32_t lsb = (m_sum >> 3) & 1u;
  uint32_t g   = (m_sum >> 2) & 1u;
  uint32_t r   = (m_sum >> 1) & 1u;
  uint32_t s   = m_sum & 1u;
  uint32_t mant_rnd = (m_sum >> 3) + ((g != 0u && (r != 0u || s != 0u || lsb != 0u)) ? 1u : 0u);
  if ((mant_rnd & (1u << 24)) != 0u) {
    mant_rnd >>= 1;
    ++exp_out;
  }
  if (exp_out >= 0xFF) return (sa << 31) | 0x7F800000u;
  if (exp_out <= 0) return sa << 31;
  return (sa << 31) | ((uint32_t)exp_out << 23) | (mant_rnd & 0x7FFFFFu);
}

uint32_t airtllm_fp32_mul_hw(uint32_t a, uint32_t b) {
  a = airtllm_fp32_flush_daz(a);
  b = airtllm_fp32_flush_daz(b);
  uint32_t sa = (a >> 31) & 1u;
  uint32_t ea = (a >> 23) & 0xFFu;
  uint32_t fa = a & 0x7FFFFFu;
  uint32_t sb = (b >> 31) & 1u;
  uint32_t eb = (b >> 23) & 0xFFu;
  uint32_t fb = b & 0x7FFFFFu;
  uint32_t s_out = sa ^ sb;

  if ((ea == 0xFFu && fa != 0u) || (eb == 0xFFu && fb != 0u)) return AIRTLLM_FP32_QNAN;
  if ((ea == 0xFFu && eb == 0u) || (eb == 0xFFu && ea == 0u)) return AIRTLLM_FP32_QNAN;
  if (ea == 0xFFu || eb == 0xFFu) return (s_out << 31) | 0x7F800000u;
  if (ea == 0u || eb == 0u) return s_out << 31;

  uint64_t ma = (1ull << 23) | (uint64_t)fa;
  uint64_t mb = (1ull << 23) | (uint64_t)fb;
  uint64_t prod = ma * mb;
  int32_t exp_out = (int32_t)ea + (int32_t)eb - 127;

  uint32_t mant_pre = 0u;
  uint32_t g = 0u;
  uint32_t rs = 0u;
  if ((prod & (1ull << 47)) != 0ull) {
    ++exp_out;
    mant_pre = (uint32_t)(prod >> 24);
    g  = (uint32_t)((prod >> 23) & 1ull);
    rs = ((prod & 0x7FFFFFull) != 0ull) ? 1u : 0u;
  } else {
    mant_pre = (uint32_t)(prod >> 23);
    g  = (uint32_t)((prod >> 22) & 1ull);
    rs = ((prod & 0x3FFFFFull) != 0ull) ? 1u : 0u;
  }

  uint32_t lsb = mant_pre & 1u;
  uint32_t mant_rnd = mant_pre + ((g != 0u && (rs != 0u || lsb != 0u)) ? 1u : 0u);
  if ((mant_rnd & (1u << 24)) != 0u) {
    mant_rnd >>= 1;
    ++exp_out;
  }
  if (exp_out >= 0xFF) return (s_out << 31) | 0x7F800000u;
  if (exp_out <= 0) return s_out << 31;
  return (s_out << 31) | ((uint32_t)exp_out << 23) | (mant_rnd & 0x7FFFFFu);
}

uint32_t airtllm_fp32_bf16_mul_hw(uint32_t a_fp32, uint16_t b_bf16) {
  return airtllm_fp32_mul_hw(a_fp32, airtllm_bf16_to_fp32(b_bf16));
}

uint32_t airtllm_fp32_rsqrt_hw(uint32_t x) {
  uint32_t u = airtllm_fp32_flush_daz(x);
  uint32_t s = (u >> 31) & 1u;
  uint32_t e = (u >> 23) & 0xFFu;
  uint32_t m = u & 0x7FFFFFu;
  if (e == 0xFFu && m != 0u) return AIRTLLM_FP32_QNAN;
  if (s != 0u && e != 0u) return AIRTLLM_FP32_QNAN;
  if (e == 0u) return AIRTLLM_FP32_POS_INF;
  if (e == 0xFFu) return AIRTLLM_FP32_ZERO;

  int32_t eu = (int32_t)e - 127;
  uint32_t idx = (((uint32_t)(eu & 1)) << 6) | ((m >> 17) & 0x3Fu);
  int32_t q = (eu >= 0) ? (eu >> 1) : -((-eu + 1) >> 1);
  uint32_t y = fp32_ldexp_hw(AIRTLLM_RSQRT_SEED_LUT[idx], -q);
  uint32_t neg_half_x = fp32_ldexp_hw(u, -1) ^ 0x80000000u;
  const uint32_t fp32_1p5 = 0x3FC00000u;
  for (int it = 0; it < 2; ++it) {
    uint32_t y2 = airtllm_fp32_mul_hw(y, y);
    uint32_t term = airtllm_fp32_add_hw(fp32_1p5, airtllm_fp32_mul_hw(neg_half_x, y2));
    y = airtllm_fp32_mul_hw(y, term);
  }
  return y;
}

uint32_t airtllm_fp32_rcp_hw(uint32_t x) {
  uint32_t u = airtllm_fp32_flush_daz(x);
  uint32_t s = u & 0x80000000u;
  uint32_t r = airtllm_fp32_rsqrt_hw(u & 0x7FFFFFFFu);
  uint32_t rcp = airtllm_fp32_mul_hw(r, r);
  return airtllm_fp32_is_nan(rcp) ? AIRTLLM_FP32_QNAN : (rcp | s);
}

int32_t airtllm_fp32_to_i32_rne_hw(uint32_t x) {
  uint32_t u = airtllm_fp32_flush_daz(x);
  if (airtllm_fp32_is_nan(u)) return 0;
  uint32_t s = (u >> 31) & 1u;
  uint32_t e = (u >> 23) & 0xFFu;
  if (e == 0u) return 0;
  if (e == 0xFFu) return (s != 0u) ? -2147483520 : 2147483520;
  int32_t exp = (int32_t)e - 127;
  if (exp < -1) return 0;
  if (exp >= 31) return (s != 0u) ? -2147483520 : 2147483520;

  uint32_t mant = (1u << 23) | (u & 0x7FFFFFu);
  uint32_t mag = 0u;
  if (exp >= 23) {
    mag = mant << (exp - 23);
  } else {
    int32_t sh = 23 - exp;
    uint32_t q = (sh >= 25) ? 0u : (mant >> sh);
    uint32_t g = (mant >> (sh - 1)) & 1u;
    uint32_t r = (sh >= 2 && ((mant & ((1u << (sh - 1)) - 1u)) != 0u)) ? 1u : 0u;
    mag = q + ((g != 0u && (r != 0u || ((q & 1u) != 0u))) ? 1u : 0u);
  }
  return (s != 0u) ? -(int32_t)mag : (int32_t)mag;
}

uint32_t airtllm_fp8_e4m3_to_fp32(uint8_t b) {
  uint32_t sign = ((uint32_t)b >> 7) & 1u;
  uint32_t exp  = ((uint32_t)b >> 3) & 0xFu;
  uint32_t mant = (uint32_t)b & 0x7u;
  if (exp == 0xFu && mant == 0x7u) return AIRTLLM_FP32_QNAN;
  if (exp == 0u) {
    if (mant == 0u) return sign << 31;
    uint32_t e32 = 0u;
    uint32_t f32 = 0u;
    if ((mant & 4u) != 0u) {
      e32 = 120u;
      f32 = (mant & 3u) << 21;
    } else if ((mant & 2u) != 0u) {
      e32 = 119u;
      f32 = (mant & 1u) << 22;
    } else {
      e32 = 118u;
      f32 = 0u;
    }
    return (sign << 31) | (e32 << 23) | f32;
  }
  return (sign << 31) | ((exp + 120u) << 23) | (mant << 20);
}

void airtllm_compute_smoke_golden_topk16(const uint16_t *emb_bf16_1024,
                                         const uint16_t *gamma_bf16_1024,
                                         const uint8_t *w_dp_ch0_18432b,
                                         const uint8_t *w_dp_ch1_18432b,
                                         const uint8_t *w_dp_ch2_18432b,
                                         uint32_t tscale_u32,
                                         uint32_t vocab_size,
                                         airtllm_topk_entry_t out_topk16[16]) {
  const size_t K = 1024u;
  const size_t G = 64u;
  const uint32_t eps_u32      = AIRTLLM_FP32_RMS_EPS_QWEN3; /* 0x358637BD (1e-6) */
  const uint32_t inv_k_1024   = 0x3A800000u;                /* 1/1024 */
  const uint32_t fp32_inv_127 = 0x3C010204u;                /* 1/127 */
  static const int8_t nvfp4_2x[16] = {
    0, 1, 2, 3, 4, 6, 8, 12, 0, -1, -2, -3, -4, -6, -8, -12
  };

  /* 1. EMB BF16 -> FP32 + 8-way interleaved SoS + 3-stage binary reduction tree */
  uint32_t x[1024];
  uint32_t acc8[8] = {0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u};
  for (size_t k = 0u; k < K; ++k) {
    x[k] = airtllm_bf16_to_fp32(emb_bf16_1024[k]);
    acc8[k & 7u] = airtllm_fp32_add_hw(acc8[k & 7u], airtllm_fp32_mul_hw(x[k], x[k]));
  }
  uint32_t s01 = airtllm_fp32_add_hw(acc8[0], acc8[1]);
  uint32_t s23 = airtllm_fp32_add_hw(acc8[2], acc8[3]);
  uint32_t s45 = airtllm_fp32_add_hw(acc8[4], acc8[5]);
  uint32_t s67 = airtllm_fp32_add_hw(acc8[6], acc8[7]);
  uint32_t sos = airtllm_fp32_add_hw(airtllm_fp32_add_hw(s01, s23),
                                     airtllm_fp32_add_hw(s45, s67));
  uint32_t inv_rms = airtllm_fp32_rsqrt_hw(
      airtllm_fp32_add_hw(airtllm_fp32_mul_hw(sos, inv_k_1024), eps_u32));

  /* 2. RMSNorm + Group-16 PURE_A8 Quantization */
  int8_t   aq[1024];
  uint16_t asc[64];
  for (size_t g = 0u; g < G; ++g) {
    uint32_t y_grp[16];
    uint32_t amax = 0u;
    for (size_t i = 0u; i < 16u; ++i) {
      size_t k = g * 16u + i;
      uint32_t yv = airtllm_fp32_bf16_mul_hw(
          airtllm_fp32_mul_hw(x[k], inv_rms), gamma_bf16_1024[k]);
      y_grp[i] = yv;
      uint32_t av = yv & 0x7FFFFFFFu;
      if (av > amax) amax = av;
    }
    uint16_t sc_bf = airtllm_fp32_to_bf16_rne(airtllm_fp32_mul_hw(amax, fp32_inv_127));
    asc[g] = sc_bf;
    uint32_t sc_u32 = airtllm_bf16_to_fp32(sc_bf);
    uint32_t inv_sc = ((sc_u32 & 0x7F800000u) != 0u)
                          ? airtllm_fp32_rcp_hw(sc_u32)
                          : AIRTLLM_FP32_ZERO;
    for (size_t i = 0u; i < 16u; ++i) {
      int32_t qi = airtllm_fp32_to_i32_rne_hw(airtllm_fp32_mul_hw(y_grp[i], inv_sc));
      if (qi > 127) qi = 127;
      if (qi < -127) qi = -127;
      aq[g * 16u + i] = (int8_t)qi;
    }
  }

  /* 3. DirectPack NVFP4 unpack + R06-A BFP41 GEMM across all 3 channels (N=32/ch) */
  const uint8_t *w_chs[3] = {w_dp_ch0_18432b, w_dp_ch1_18432b, w_dp_ch2_18432b};
  airtllm_topk_entry_t all_logits[96];
  uint8_t w_nib[32][1024];
  uint8_t w_sc[32][64];

  for (uint32_t ch = 0u; ch < 3u; ++ch) {
    const uint8_t *buf = w_chs[ch];
    memset(w_nib, 0, sizeof(w_nib));
    memset(w_sc, 0, sizeof(w_sc));

    for (size_t kb = 0u; kb < 8u; ++kb) {
      const uint8_t *blk = buf + kb * 36u * 64u;
      for (size_t step = 0u; step < 16u; ++step) {
        for (size_t h = 0u; h < 2u; ++h) {
          const uint8_t *bt = blk + (step * 2u + h) * 64u;
          for (size_t c = 0u; c < 8u; ++c) {
            for (size_t dk = 0u; dk < 8u; ++dk) {
              uint8_t b = bt[c * 8u + dk];
              size_t k_idx = kb * 128u + step * 8u + dk;
              w_nib[h * 8u + c][k_idx]       = b & 0x0Fu;
              w_nib[16u + h * 8u + c][k_idx] = (uint8_t)((b >> 4) & 0x0Fu);
            }
          }
        }
      }
      for (size_t gh = 0u; gh < 2u; ++gh) {
        for (size_t h = 0u; h < 2u; ++h) {
          const uint8_t *bt = blk + (32u + gh * 2u + h) * 64u;
          for (size_t c = 0u; c < 8u; ++c) {
            for (size_t dg = 0u; dg < 4u; ++dg) {
              size_t g_idx = kb * 8u + gh * 4u + dg;
              w_sc[h * 8u + c][g_idx]       = bt[(c * 4u + dg) * 2u + 0u];
              w_sc[16u + h * 8u + c][g_idx] = bt[(c * 4u + dg) * 2u + 1u];
            }
          }
        }
      }
    }

    for (uint32_t n = 0u; n < 32u; ++n) {
      uint32_t gid = ch * 32u + n;
      all_logits[gid].id = gid;
      if (gid >= vocab_size) {
        all_logits[gid].score_u32 = AIRTLLM_FP32_NEG_INF;
        continue;
      }

      int64_t m_acc = 0;
      int32_t e_acc = 0;
      bool vld = false;

      for (size_t g = 0u; g < G; ++g) {
        int32_t dot = 0;
        for (size_t i = 0u; i < 16u; ++i) {
          dot += (int32_t)aq[g * 16u + i] * (int32_t)nvfp4_2x[w_nib[n][g * 16u + i]];
        }
        uint16_t u16 = asc[g];
        uint32_t a_sgn = ((uint32_t)u16 >> 15) & 1u;
        int32_t  e_a   = (int32_t)(((uint32_t)u16 >> 7) & 0xFFu);
        int32_t  m_a   = (int32_t)(128u | ((uint32_t)u16 & 0x7Fu));
        uint32_t wu    = airtllm_fp8_e4m3_to_fp32(w_sc[n][g]);
        int32_t  e_w   = (int32_t)((wu >> 23) & 0xFFu);
        int32_t  m_w   = (int32_t)(8u | ((wu >> 20) & 7u));
        if (dot == 0 || e_a == 0 || e_w == 0) continue;

        int64_t p28 = (int64_t)((a_sgn != 0u) ? -dot : dot) * (int64_t)(m_a * m_w);
        int32_t e_sum = e_a + e_w;
        int64_t p_al = 0;
        int32_t e_term = 0;
        if (p28 >= -4096 && p28 <= 4095) {
          p_al = (int64_t)((uint64_t)p28 << 20);
          e_term = e_sum - 20;
        } else if (p28 >= -1048576 && p28 <= 1048575) {
          p_al = (int64_t)((uint64_t)p28 << 12);
          e_term = e_sum - 12;
        } else {
          p_al = (int64_t)((uint64_t)p28 << 4);
          e_term = e_sum - 4;
        }

        if (!vld) {
          m_acc = p_al;
          e_acc = e_term;
          vld = true;
        } else {
          int32_t diff = e_term - e_acc;
          if (diff > 0) {
            m_acc = p_al + ((diff >= 32) ? 0 : ashr64_portable(m_acc, diff));
            e_acc = e_term;
          } else {
            int32_t sh = -diff;
            m_acc = m_acc + ((sh >= 32) ? 0 : ashr64_portable(p_al, sh));
          }
        }
      }

      uint32_t acc_u32 = 0u;
      if (vld && m_acc != 0) {
        uint32_t sgn = (m_acc < 0) ? 1u : 0u;
        uint64_t mag = (sgn != 0u) ? ((uint64_t)(-(m_acc + 1)) + 1ull) : (uint64_t)m_acc;
        int32_t msb = 63 - clz64_portable(mag);
        int32_t exp = e_acc + msb - 137;
        uint64_t mant = 0ull;
        if (msb <= 23) {
          mant = mag << (23 - msb);
        } else {
          int32_t rsh = msb - 23;
          mant = mag >> rsh;
          uint64_t gb = (mag >> (rsh - 1)) & 1ull;
          uint64_t mask = (rsh >= 2) ? ((1ull << (rsh - 1)) - 1ull) : 0ull;
          uint64_t rs = ((mag & mask) != 0ull) ? 1ull : 0ull;
          if (gb != 0ull && (rs != 0ull || ((mant & 1ull) != 0ull))) {
            ++mant;
            if (mant == (1ull << 24)) {
              mant >>= 1;
              ++exp;
            }
          }
        }
        if (exp <= 0) {
          acc_u32 = sgn << 31;
        } else if (exp >= 255) {
          acc_u32 = (sgn << 31) | 0x7F800000u;
        } else {
          acc_u32 = (sgn << 31) | ((uint32_t)exp << 23) | (uint32_t)(mant & 0x7FFFFFull);
        }
      }
      all_logits[gid].score_u32 = airtllm_fp32_mul_hw(acc_u32, tscale_u32);
    }
  }

  /* 4. Deterministic descending sort (airtllm_fp32_gt_hw, tie-break by smaller id) */
  for (size_t i = 0u; i < 16u; ++i) {
    size_t best = i;
    for (size_t j = i + 1u; j < 96u; ++j) {
      bool j_wins = false;
      if (airtllm_fp32_gt_hw(all_logits[j].score_u32, all_logits[best].score_u32)) {
        j_wins = true;
      } else if (!airtllm_fp32_gt_hw(all_logits[best].score_u32, all_logits[j].score_u32) &&
                 all_logits[j].id < all_logits[best].id) {
        j_wins = true;
      }
      if (j_wins) best = j;
    }
    if (best != i) {
      airtllm_topk_entry_t tmp = all_logits[i];
      all_logits[i] = all_logits[best];
      all_logits[best] = tmp;
    }
    out_topk16[i] = all_logits[i];
  }
}
