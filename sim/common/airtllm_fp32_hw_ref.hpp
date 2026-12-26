#ifndef AIRTLLM_FP32_HW_REF_HPP
#define AIRTLLM_FP32_HW_REF_HPP

#include "airtllm_sim_common.hpp"
#include <cmath>

namespace airtllm_sim {

// ============================================================================
// Pure-Integer Bit-Exact Hardware FP32 Reference (0-ULP vs airtllm_v3_golden.py)
// ============================================================================
inline uint32_t flush_daz(uint32_t u) {
  return ((u & 0x7F800000U) == 0U) ? (u & 0x80000000U) : u;
}

inline uint32_t fp32_neg_hw(uint32_t u) { return u ^ 0x80000000U; }

inline uint32_t bf16_to_fp32_hw(uint16_t b) {
  return flush_daz(static_cast<uint32_t>(b) << 16);
}

inline uint16_t fp32_to_bf16_hw(uint32_t x) {
  uint32_t u = flush_daz(x);
  uint32_t exp = (u >> 23) & 0xFFU;
  uint32_t mant = u & 0x7FFFFFU;
  if (exp == 0xFFU) return (mant != 0U) ? 0x7FC0U : static_cast<uint16_t>(u >> 16);
  if (exp == 0U) return static_cast<uint16_t>((u >> 16) & 0x8000U);
  uint32_t bias = 0x7FFFU + ((u >> 16) & 1U);
  return static_cast<uint16_t>((u + bias) >> 16);
}

inline uint32_t fp32_add_hw_ref(uint32_t a, uint32_t b) {
  a = flush_daz(a);
  b = flush_daz(b);
  uint32_t sa = (a >> 31) & 1U, ea = (a >> 23) & 0xFFU, fa = a & 0x7FFFFFU;
  uint32_t sb = (b >> 31) & 1U, eb = (b >> 23) & 0xFFU, fb = b & 0x7FFFFFU;

  if ((ea == 0xFFU && fa != 0U) || (eb == 0xFFU && fb != 0U)) return FP32_QNAN;
  if (ea == 0xFFU && eb == 0xFFU) return (sa != sb) ? FP32_QNAN : a;
  if (ea == 0xFFU) return a;
  if (eb == 0xFFU) return b;
  if (ea == 0U && eb == 0U) return (sa & sb) << 31;
  if (ea == 0U) return b;
  if (eb == 0U) return a;

  if ((a & 0x7FFFFFFFU) < (b & 0x7FFFFFFFU)) {
    std::swap(sa, sb); std::swap(ea, eb); std::swap(fa, fb);
  }
  uint32_t ma = (1U << 23) | fa;
  uint32_t mb = (1U << 23) | fb;
  uint32_t diff = ea - eb;

  uint32_t ma_ext = ma << 3;
  uint32_t mb_ext = 0;
  if (diff == 0U) {
    mb_ext = mb << 3;
  } else if (diff >= 27U) {
    mb_ext = 1U;
  } else {
    uint32_t mb_sh = mb << 3;
    uint32_t sticky = ((mb_sh & ((1U << diff) - 1U)) != 0U) ? 1U : 0U;
    mb_ext = (mb_sh >> diff) | sticky;
  }

  uint32_t m_sum = 0;
  int32_t exp_out = static_cast<int32_t>(ea);
  if (sa == sb) {
    m_sum = ma_ext + mb_ext;
    if (m_sum & (1U << 27)) {
      uint32_t st = m_sum & 1U;
      m_sum = (m_sum >> 1) | st;
      ++exp_out;
    }
  } else {
    m_sum = ma_ext - mb_ext;
    if (m_sum == 0U) return 0U;
    int32_t msb_pos = 31 - __builtin_clz(m_sum);
    int32_t lz = 26 - msb_pos;
    if (lz > 0) {
      m_sum <<= lz;
      exp_out -= lz;
    }
  }

  uint32_t lsb = (m_sum >> 3) & 1U;
  uint32_t g   = (m_sum >> 2) & 1U;
  uint32_t r   = (m_sum >> 1) & 1U;
  uint32_t s   = m_sum & 1U;
  uint32_t mant_rnd = (m_sum >> 3) + ((g && (r || s || lsb)) ? 1U : 0U);
  if (mant_rnd & (1U << 24)) {
    mant_rnd >>= 1;
    ++exp_out;
  }
  if (exp_out >= 0xFF) return (sa << 31) | 0x7F800000U;
  if (exp_out <= 0) return sa << 31;
  return (sa << 31) | (static_cast<uint32_t>(exp_out) << 23) | (mant_rnd & 0x7FFFFFU);
}

inline uint32_t fp32_mul_hw_ref(uint32_t a, uint32_t b) {
  a = flush_daz(a);
  b = flush_daz(b);
  uint32_t sa = (a >> 31) & 1U, ea = (a >> 23) & 0xFFU, fa = a & 0x7FFFFFU;
  uint32_t sb = (b >> 31) & 1U, eb = (b >> 23) & 0xFFU, fb = b & 0x7FFFFFU;
  uint32_t s_out = sa ^ sb;

  if ((ea == 0xFFU && fa != 0U) || (eb == 0xFFU && fb != 0U)) return FP32_QNAN;
  if ((ea == 0xFFU && eb == 0U) || (eb == 0xFFU && ea == 0U)) return FP32_QNAN;
  if (ea == 0xFFU || eb == 0xFFU) return (s_out << 31) | 0x7F800000U;
  if (ea == 0U || eb == 0U) return s_out << 31;

  uint64_t ma = (1ULL << 23) | fa;
  uint64_t mb = (1ULL << 23) | fb;
  uint64_t prod = ma * mb;
  int32_t exp_out = static_cast<int32_t>(ea) + static_cast<int32_t>(eb) - 127;

  uint32_t mant_pre = 0, g = 0, rs = 0;
  if (prod & (1ULL << 47)) {
    ++exp_out;
    mant_pre = static_cast<uint32_t>(prod >> 24);
    g  = static_cast<uint32_t>((prod >> 23) & 1ULL);
    rs = ((prod & 0x7FFFFFULL) != 0ULL) ? 1U : 0U;
  } else {
    mant_pre = static_cast<uint32_t>(prod >> 23);
    g  = static_cast<uint32_t>((prod >> 22) & 1ULL);
    rs = ((prod & 0x3FFFFFULL) != 0ULL) ? 1U : 0U;
  }
  uint32_t lsb = mant_pre & 1U;
  uint32_t mant_rnd = mant_pre + ((g && (rs || lsb)) ? 1U : 0U);
  if (mant_rnd & (1U << 24)) {
    mant_rnd >>= 1;
    ++exp_out;
  }
  if (exp_out >= 0xFF) return (s_out << 31) | 0x7F800000U;
  if (exp_out <= 0) return s_out << 31;
  return (s_out << 31) | (static_cast<uint32_t>(exp_out) << 23) | (mant_rnd & 0x7FFFFFU);
}

inline uint32_t fp32_bf16_mul_hw_ref(uint32_t a_fp32, uint16_t b_bf16) {
  return fp32_mul_hw_ref(a_fp32, bf16_to_fp32_hw(b_bf16));
}

inline uint32_t fp32_ldexp_hw_ref(uint32_t x, int32_t shift) {
  uint32_t u = flush_daz(x);
  uint32_t s = u & 0x80000000U;
  uint32_t e = (u >> 23) & 0xFFU;
  uint32_t m = u & 0x7FFFFFU;
  if (e == 0U || e == 0xFFU) return u;
  int32_t en = static_cast<int32_t>(e) + shift;
  if (en >= 0xFF) return s | 0x7F800000U;
  if (en <= 0) return s;
  return s | (static_cast<uint32_t>(en) << 23) | m;
}

struct FrozenMathLuts {
  std::array<uint32_t, 128> exp2_c0{};
  std::array<uint32_t, 128> exp2_c1{};
  std::array<uint32_t, 128> exp2_c2{};
  std::array<uint32_t, 128> rsqrt_seed{};

  FrozenMathLuts() {
    const double ln2 = std::log(2.0);
    for (int i = 0; i < 128; ++i) {
      double f0 = static_cast<double>(i) / 128.0;
      double base = std::pow(2.0, f0);
      exp2_c0[i] = f32_to_u32(static_cast<float>(base));
      exp2_c1[i] = f32_to_u32(static_cast<float>(base * ln2));
      exp2_c2[i] = f32_to_u32(static_cast<float>(base * ln2 * ln2 * 0.5));
      int exp_odd = (i >> 6) & 1;
      int sub = i & 0x3F;
      double m_mid = 1.0 + (static_cast<double>(sub) + 0.5) / 64.0;
      double val = 1.0 / std::sqrt((exp_odd ? 2.0 : 1.0) * m_mid);
      rsqrt_seed[i] = f32_to_u32(static_cast<float>(val));
    }
  }
};

inline const FrozenMathLuts& get_frozen_luts() {
  static const FrozenMathLuts luts;
  return luts;
}

inline uint32_t fp32_exp2_hw_ref(uint32_t x_u32) {
  uint32_t u = flush_daz(x_u32);
  if (fp32_is_nan(u)) return FP32_QNAN;
  float xf = u32_to_f32(u);
  if (xf <= -126.0f) return FP32_POS_ZERO;
  if (xf >= 127.0f)  return FP32_POS_INF;
  int64_t scaled = static_cast<int64_t>(std::floor(static_cast<double>(xf) * static_cast<double>(1 << 23)));
  int32_t k = static_cast<int32_t>(scaled >> 23);
  int32_t f_u23 = static_cast<int32_t>(scaled & 0x7FFFFFLL);
  int32_t idx = (f_u23 >> 16) & 0x7F;
  int32_t df_u16 = f_u23 & 0xFFFF;
  uint32_t df_u32 = fp32_ldexp_hw_ref(f32_to_u32(static_cast<float>(df_u16)), -23);
  const auto& luts = get_frozen_luts();
  uint32_t t1 = fp32_add_hw_ref(luts.exp2_c1[idx], fp32_mul_hw_ref(df_u32, luts.exp2_c2[idx]));
  uint32_t poly = fp32_add_hw_ref(luts.exp2_c0[idx], fp32_mul_hw_ref(df_u32, t1));
  return fp32_ldexp_hw_ref(poly, k);
}

inline uint32_t fp32_rsqrt_hw_ref(uint32_t x_u32) {
  uint32_t u = flush_daz(x_u32);
  uint32_t s = (u >> 31) & 1U, e = (u >> 23) & 0xFFU, m = u & 0x7FFFFFU;
  if (e == 0xFFU && m != 0U) return FP32_QNAN;
  if (s != 0U && e != 0U) return FP32_QNAN;
  if (e == 0U) return FP32_POS_INF;
  if (e == 0xFFU) return FP32_POS_ZERO;
  int32_t eu = static_cast<int32_t>(e) - 127;
  uint32_t idx = ((static_cast<uint32_t>(eu & 1)) << 6) | ((m >> 17) & 0x3FU);
  int32_t q = (eu >= 0) ? (eu >> 1) : -((-eu + 1) >> 1);
  uint32_t y = fp32_ldexp_hw_ref(get_frozen_luts().rsqrt_seed[idx], -q);
  uint32_t neg_half_x = fp32_neg_hw(fp32_ldexp_hw_ref(u, -1));
  constexpr uint32_t FP32_1P5 = 0x3FC00000U;
  for (int it = 0; it < 2; ++it) {
    uint32_t y2 = fp32_mul_hw_ref(y, y);
    uint32_t term = fp32_add_hw_ref(FP32_1P5, fp32_mul_hw_ref(neg_half_x, y2));
    y = fp32_mul_hw_ref(y, term);
  }
  return y;
}

inline uint32_t fp32_rcp_hw_ref(uint32_t x_u32) {
  uint32_t u = flush_daz(x_u32);
  uint32_t s = u & 0x80000000U;
  uint32_t r = fp32_rsqrt_hw_ref(u & 0x7FFFFFFFU);
  uint32_t rcp = fp32_mul_hw_ref(r, r);
  return fp32_is_nan(rcp) ? FP32_QNAN : (rcp | s);
}

} // namespace airtllm_sim

#endif // AIRTLLM_FP32_HW_REF_HPP
