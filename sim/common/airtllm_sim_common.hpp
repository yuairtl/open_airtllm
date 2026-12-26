#ifndef AIRTLLM_SIM_COMMON_HPP
#define AIRTLLM_SIM_COMMON_HPP

#include <algorithm>
#include <array>
#include <cassert>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <fstream>
#include <functional>
#include <iomanip>
#include <iostream>
#include <limits>
#include <random>
#include <sstream>
#include <string>
#include <unordered_map>
#include <vector>

namespace airtllm_sim {

// ============================================================================
// 1. Frozen Architecture Constants (mirroring rtl/pkg/airtllm_pkg.sv)
// ============================================================================
static constexpr uint64_t OCM_SAFE_BASE        = 0x00000000FFFC0000ULL;
static constexpr uint64_t OCM_SAFE_LIMIT       = 0x00000000FFFEA000ULL;
static constexpr uint32_t OCM_TOPK_OFFSET      = 0x00000U;
static constexpr uint32_t OCM_TELEM_OFFSET     = 0x00100U;
static constexpr uint32_t OCM_DBELL_OFFSET     = 0x00200U;

static constexpr uint8_t  MODEA_ARID           = 0U;
static constexpr uint8_t  MODEC_ARID           = 1U;
static constexpr uint8_t  PS_KV_AWCACHE        = 0x2U; // 4'b0010

static constexpr uint32_t FP32_POS_ZERO        = 0x00000000U;
static constexpr uint32_t FP32_NEG_ZERO        = 0x80000000U;
static constexpr uint32_t FP32_ONE             = 0x3F800000U;
static constexpr uint32_t FP32_POS_INF         = 0x7F800000U;
static constexpr uint32_t FP32_NEG_INF         = 0xFF800000U;
static constexpr uint32_t FP32_QNAN            = 0x7FC00000U;

// Exact F002 Clock Periods in Picoseconds
static constexpr uint64_t CLK_MIG_PERIOD_PS    = 3332ULL; // 300.12 MHz (1e12 / 300.12e6 = 3332.0005 ps)
static constexpr uint64_t CLK_HP_250M_PS       = 4000ULL; // 250.00 MHz
static constexpr uint64_t CLK_HP_225M_PS       = 4444ULL; // 225.00 MHz fallback

// Math opcodes matching airtllm_pkg::airtllm_math_op_e
enum MathOp : uint8_t {
  MATH_OP_EXP2      = 0,
  MATH_OP_RSQRT     = 1,
  MATH_OP_SILU_MUL  = 2,
  MATH_OP_QKN_ROPE  = 3,
  MATH_OP_SC_MAC    = 4,
  MATH_OP_SUB_SCALE = 5,
  MATH_OP_RCP       = 6
};

enum MemTag : uint8_t {
  MEM_TAG_WBUF    = 0,
  MEM_TAG_FA2_KV  = 1,
  MEM_TAG_SC      = 2,
  MEM_TAG_HUB_AUX = 3
};

enum PsMode : uint8_t {
  PS_MODE_A_CH2  = 0,
  PS_MODE_A_BOOT = 1,
  PS_MODE_C_HP0  = 2,
  PS_MODE_A_HUB  = 3
};

enum HubAuxDest : uint8_t {
  HUB_AUX_EMB   = 0,
  HUB_AUX_GAMMA = 1,
  HUB_AUX_BIAS  = 2,
  HUB_AUX_DESC  = 3
};

// ============================================================================
// 2. IEEE-754 Bit-Exact Utilities & 0-ULP Checker
// ============================================================================
inline float u32_to_f32(uint32_t u) {
  float f = 0.0f;
  std::memcpy(&f, &u, sizeof(float));
  return f;
}

inline uint32_t f32_to_u32(float f) {
  uint32_t u = 0;
  std::memcpy(&u, &f, sizeof(uint32_t));
  return u;
}

inline bool fp32_is_nan(uint32_t u) {
  return ((u & 0x7F800000U) == 0x7F800000U) && ((u & 0x007FFFFFU) != 0U);
}

inline uint32_t fp32_to_ordered(uint32_t u) {
  return (u & 0x80000000U) ? (~u) : (u ^ 0x80000000U);
}

inline uint32_t ulp_diff_fp32(uint32_t a, uint32_t b) {
  if (a == b) return 0U;
  if (fp32_is_nan(a) && fp32_is_nan(b)) return 0U;
  if (fp32_is_nan(a) || fp32_is_nan(b)) return std::numeric_limits<uint32_t>::max();
  uint32_t oa = fp32_to_ordered(a);
  uint32_t ob = fp32_to_ordered(b);
  return (oa >= ob) ? (oa - ob) : (ob - oa);
}

inline bool fp32_gt_hw(uint32_t lhs, uint32_t rhs) {
  bool lhs_neg = (lhs >> 31) != 0U;
  bool rhs_neg = (rhs >> 31) != 0U;
  uint32_t lhs_mag = lhs & 0x7FFFFFFFU;
  uint32_t rhs_mag = rhs & 0x7FFFFFFFU;
  if (lhs_mag == 0U && rhs_mag == 0U) return false;
  if (lhs_neg != rhs_neg) return rhs_neg;
  return lhs_neg ? (lhs_mag < rhs_mag) : (lhs_mag > rhs_mag);
}

struct Fp32Checker {
  std::string name;
  uint64_t total = 0;
  uint64_t exact_matches = 0;
  uint64_t mismatches = 0;
  uint32_t max_ulp = 0;
  uint32_t max_prints = 16;

  explicit Fp32Checker(const std::string& n, uint32_t mp = 16) : name(n), max_prints(mp) {}

  bool check(uint64_t idx, uint32_t got, uint32_t exp, const char* ctx = "") {
    ++total;
    bool exact = (got == exp) || (fp32_is_nan(got) && fp32_is_nan(exp));
    if (exact) {
      ++exact_matches;
      return true;
    }
    ++mismatches;
    uint32_t ulp = ulp_diff_fp32(got, exp);
    if (ulp != std::numeric_limits<uint32_t>::max() && ulp > max_ulp) {
      max_ulp = ulp;
    }
    if (mismatches <= max_prints) {
      std::fprintf(stderr,
                   "[FAIL][%s] idx=%llu %s exp=0x%08x (%.8g) got=0x%08x (%.8g) ulp=%u\n",
                   name.c_str(),
                   static_cast<unsigned long long>(idx),
                   ctx,
                   exp,
                   u32_to_f32(exp),
                   got,
                   u32_to_f32(got),
                   ulp);
    }
    return false;
  }

  bool passed() const { return total > 0 && mismatches == 0; }

  void summary() const {
    std::printf("[%s][%s] total=%llu exact=%llu mismatches=%llu max_ulp=%u\n",
                passed() ? "PASS" : "FAIL",
                name.c_str(),
                static_cast<unsigned long long>(total),
                static_cast<unsigned long long>(exact_matches),
                static_cast<unsigned long long>(mismatches),
                max_ulp);
  }
};

// ============================================================================
// 3. Frozen Address & Packet Helpers (mirroring rtl/pkg/airtllm_pkg.sv)
// ============================================================================
inline uint64_t pl_mig_bank_swap(uint64_t linear_addr) {
  uint64_t b12 = (linear_addr >> 12) & 1ULL;
  uint64_t b15 = (linear_addr >> 15) & 1ULL;
  uint64_t out = linear_addr & ~((1ULL << 12) | (1ULL << 15));
  out |= (b12 << 15) | (b15 << 12);
  return out;
}

inline uint64_t modea_hp_addr(uint64_t base_addr, uint32_t beat_idx, uint8_t lane_id) {
  uint64_t sb = static_cast<uint64_t>(beat_idx >> 8);
  uint64_t in_sb = static_cast<uint64_t>(beat_idx & 0xFFU);
  uint64_t byte_off = (sb << 14) | (static_cast<uint64_t>(lane_id & 3U) << 12) | (in_sb << 4);
  return base_addr + byte_off;
}

inline uint32_t modea_burst_len(uint32_t rem_beats, uint32_t beat_idx) {
  uint32_t to_sb = 256U - (beat_idx & 0xFFU);
  return std::min(rem_beats, std::min(64U, to_sb));
}

inline bool ocm_addr_is_safe(uint64_t addr) {
  return (addr >= OCM_SAFE_BASE) && (addr < OCM_SAFE_LIMIT);
}

struct MemReq96 {
  uint64_t base_addr        = 0; // [39:0]
  uint16_t num_beats        = 0; // [55:40]
  uint8_t  dest_tag         = 0; // [57:56]
  uint8_t  ps_mode          = 0; // [59:58]
  uint8_t  hub_aux_dest     = 0; // [61:60]
  bool     need_fence       = false; // [62]
  bool     is_scheme_a_boot = false; // [63]
  uint16_t req_id           = 0; // [79:64]
  uint16_t reserved_req     = 0; // [95:80]

  std::array<uint32_t, 3> pack() const {
    uint64_t lo64 = (base_addr & 0xFFFFFFFFFFULL)
                  | (static_cast<uint64_t>(num_beats) << 40)
                  | (static_cast<uint64_t>(dest_tag & 3U) << 56)
                  | (static_cast<uint64_t>(ps_mode & 3U) << 58)
                  | (static_cast<uint64_t>(hub_aux_dest & 3U) << 60)
                  | (static_cast<uint64_t>(need_fence ? 1U : 0U) << 62)
                  | (static_cast<uint64_t>(is_scheme_a_boot ? 1U : 0U) << 63);
    std::array<uint32_t, 3> w{};
    w[0] = static_cast<uint32_t>(lo64 & 0xFFFFFFFFULL);
    w[1] = static_cast<uint32_t>((lo64 >> 32) & 0xFFFFFFFFULL);
    w[2] = static_cast<uint32_t>(req_id) | (static_cast<uint32_t>(reserved_req) << 16);
    return w;
  }
};

// ============================================================================
// 4. Verilator VlWide / Word-Array Pack & Unpack Helpers
// ============================================================================
template <typename WideT>
inline void wide_zero(WideT& w, size_t nwords) {
  for (size_t i = 0; i < nwords; ++i) w[i] = 0U;
}

template <typename WideT>
inline void wide_from_bytes(WideT& w, size_t nwords, const uint8_t* src) {
  for (size_t i = 0; i < nwords; ++i) {
    uint32_t v = 0;
    std::memcpy(&v, src + i * 4, 4);
    w[i] = v;
  }
}

template <typename WideT>
inline void wide_to_bytes(const WideT& w, size_t nwords, uint8_t* dst) {
  for (size_t i = 0; i < nwords; ++i) {
    uint32_t v = w[i];
    std::memcpy(dst + i * 4, &v, 4);
  }
}

template <typename WideA, typename WideB>
inline bool wide_equal(const WideA& a, const WideB& b, size_t nwords) {
  for (size_t i = 0; i < nwords; ++i) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// ============================================================================
// 5. Binary & Hex Vector File Loaders (synced with airtllm_v3_golden.py)
// ============================================================================
template <typename T>
inline std::vector<T> load_bin_vec(const std::string& path) {
  std::ifstream f(path, std::ios::binary | std::ios::ate);
  if (!f.is_open()) {
    std::fprintf(stderr, "[ERROR] Failed to open binary vector file: %s\n", path.c_str());
    std::exit(2);
  }
  std::streamsize sz = f.tellg();
  if (sz < 0 || (static_cast<size_t>(sz) % sizeof(T)) != 0) {
    std::fprintf(stderr, "[ERROR] File size %lld not multiple of %zu: %s\n",
                 static_cast<long long>(sz), sizeof(T), path.c_str());
    std::exit(2);
  }
  f.seekg(0, std::ios::beg);
  std::vector<T> out(static_cast<size_t>(sz) / sizeof(T));
  if (sz > 0 && !f.read(reinterpret_cast<char*>(out.data()), sz)) {
    std::fprintf(stderr, "[ERROR] Failed reading %s\n", path.c_str());
    std::exit(2);
  }
  return out;
}

inline std::vector<uint32_t> load_hex_u32(const std::string& path) {
  std::ifstream f(path);
  if (!f.is_open()) {
    std::fprintf(stderr, "[ERROR] Failed to open hex vector file: %s\n", path.c_str());
    std::exit(2);
  }
  std::vector<uint32_t> out;
  std::string line;
  while (std::getline(f, line)) {
    if (line.empty()) continue;
    out.push_back(static_cast<uint32_t>(std::stoul(line, nullptr, 16)));
  }
  return out;
}

inline std::string get_vec_dir(int argc, char** argv, const std::string& default_dir) {
  for (int i = 1; i + 1 < argc; ++i) {
    if (std::string(argv[i]) == "--vec-dir") {
      return std::string(argv[i + 1]);
    }
  }
  const char* env_dir = std::getenv("AIRTLLM_VEC_DIR");
  if (env_dir && env_dir[0] != '\0') return std::string(env_dir);
  return default_dir;
}

// ============================================================================
// 6. Exact Picosecond Multi-Clock Scheduler (300.12 MHz vs 250.00 MHz)
// ============================================================================
struct ClockDomain {
  std::string name;
  uint64_t half_period_ps = 2000ULL;
  uint64_t next_edge_ps   = 2000ULL;
  uint8_t  level          = 0U;
  uint64_t cycles         = 0ULL;
  bool     rose           = false;
  bool     fell           = false;
};

struct MultiClkScheduler {
  uint64_t now_ps = 0ULL;
  std::vector<ClockDomain> clks;

  size_t add_clock(const std::string& name, uint64_t period_ps, uint64_t phase_offset_ps = 0ULL) {
    ClockDomain c;
    c.name = name;
    c.half_period_ps = period_ps / 2ULL;
    c.next_edge_ps = c.half_period_ps + phase_offset_ps;
    c.level = 0U;
    c.cycles = 0ULL;
    clks.push_back(c);
    return clks.size() - 1;
  }

  // Advances to the earliest upcoming edge across all clocks.
  // Returns new simulation timestamp in ps.
  uint64_t step_next_edge() {
    uint64_t tmin = std::numeric_limits<uint64_t>::max();
    for (const auto& c : clks) {
      if (c.next_edge_ps < tmin) tmin = c.next_edge_ps;
    }
    now_ps = tmin;
    for (auto& c : clks) {
      c.rose = false;
      c.fell = false;
      if (c.next_edge_ps == now_ps) {
        c.level ^= 1U;
        if (c.level) {
          c.rose = true;
          ++c.cycles;
        } else {
          c.fell = true;
        }
        c.next_edge_ps += c.half_period_ps;
      }
    }
    return now_ps;
  }

  double elapsed_ms() const { return static_cast<double>(now_ps) * 1e-9; }
  double elapsed_sec() const { return static_cast<double>(now_ps) * 1e-12; }
};

// ============================================================================
// 7. Performance & Signoff Profiler
// ============================================================================
struct PhaseStats {
  std::string name;
  uint64_t start_ps     = 0;
  uint64_t total_ps     = 0;
  uint64_t start_cyc_hp = 0;
  uint64_t total_cyc_hp = 0;
  uint64_t calls        = 0;
};

class PerfProfiler {
public:
  void begin_phase(const std::string& name, uint64_t now_ps, uint64_t cyc_hp) {
    auto& st = phases_[name];
    st.name = name;
    st.start_ps = now_ps;
    st.start_cyc_hp = cyc_hp;
  }

  void end_phase(const std::string& name, uint64_t now_ps, uint64_t cyc_hp) {
    auto& st = phases_[name];
    st.total_ps += (now_ps - st.start_ps);
    st.total_cyc_hp += (cyc_hp - st.start_cyc_hp);
    ++st.calls;
  }

  void print_report(const std::string& title, uint64_t total_ps) const {
    double total_ms = static_cast<double>(total_ps) * 1e-9;
    double tok_s = (total_ps > 0) ? (1e12 / static_cast<double>(total_ps)) : 0.0;
    std::printf("\n==================== PERF REPORT: %s ====================\n", title.c_str());
    std::printf("Total simulated time: %.4f ms (%.2f tok/s equivalent)\n", total_ms, tok_s);
    std::vector<PhaseStats> list;
    for (const auto& kv : phases_) list.push_back(kv.second);
    std::sort(list.begin(), list.end(),
              [](const PhaseStats& a, const PhaseStats& b) { return a.total_ps > b.total_ps; });
    std::printf("%-26s %8s %12s %12s %8s\n", "Phase", "Calls", "HP_Cycles", "Time(us)", "Share%");
    for (const auto& s : list) {
      double us = static_cast<double>(s.total_ps) * 1e-6;
      double pct = (total_ps > 0) ? (100.0 * static_cast<double>(s.total_ps) / static_cast<double>(total_ps)) : 0.0;
      std::printf("%-26s %8llu %12llu %12.3f %7.2f%%\n",
                  s.name.c_str(),
                  static_cast<unsigned long long>(s.calls),
                  static_cast<unsigned long long>(s.total_cyc_hp),
                  us,
                  pct);
    }
    std::printf("==================================================================\n");
  }

private:
  std::unordered_map<std::string, PhaseStats> phases_;
};

} // namespace airtllm_sim

#endif // AIRTLLM_SIM_COMMON_HPP
