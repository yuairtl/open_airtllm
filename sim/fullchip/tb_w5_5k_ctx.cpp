#include "airtllm_3ch_top_env.hpp"
#include <chrono>
#include <regex>

using namespace airtllm_sim;

// ============================================================================
// airtllm_v3 Independent 5K / 64K / 256K Long-Context Real-Model Signoff TB
// Supports BOTH real full models on Vairtllm_3ch_top (realistic F002 3-ch DDR4):
//   1. --model qwen3 --mode 5k  : Real 28L Qwen3-0.6B dense 5K (640 pages, 0x007C=0 8K fallback)
//   2. --model lfm25 --mode 5k  : Real 24L LFM2.5-8B-A1B dense 5K (640 pages, 0x007C=0 8K fallback)
//   3. --model qwen3 --mode 64k : Real 28L Qwen3-0.6B 64K rollover (CSR 0x007C=327936,
//                                 CSR 0x0078 pos=65535->65536, live Page-8191 flush & readback)
//   4. --model lfm25 --mode 256k: Real 24L LFM2.5-8B-A1B 256K (CSR 0x007C=655616,
//                                 ShortConv pos=65535->65536 non-reset + pos=262135->262136
//                                 live Page-32766 flush & readback)
// ============================================================================

static constexpr uint16_t CSR_STEP_POS_HI       = 0x0078;
static constexpr uint16_t CSR_KV_HEAD_STRIDE    = 0x007C;
static constexpr uint32_t HEAD_STRIDE_D128_8K   = 41216U;  // 256 + 1024*40  =  161*256
static constexpr uint32_t HEAD_STRIDE_D64_8K    = 20736U;  // 256 + 1024*20  =   81*256
static constexpr uint32_t HEAD_STRIDE_D128_64K  = 327936U; // 256 + 8192*40  = 1281*256
static constexpr uint32_t HEAD_STRIDE_D64_256K  = 655616U; // 256 + 32768*20 = 2561*256
static constexpr uint32_t PAGE_BASE_OFFSET      = 256U;

static void set_step_csr_20b(Airtllm3ChTopEnv& env, uint32_t tok_id, uint32_t pos20, uint32_t kv_len20,
                             uint8_t batch_m = 1, bool is_prefill = false) {
  env.set_step_csr(tok_id, static_cast<uint16_t>(pos20 & 0xFFFFU),
                   static_cast<uint16_t>(kv_len20 & 0xFFFFU), batch_m, is_prefill);
  uint32_t pos_hi = ((pos20 >> 16) & 0xFU) | (((kv_len20 >> 16) & 0xFU) << 16);
  env.csr_write32(CSR_STEP_POS_HI, pos_hi);
}

static std::string read_text_file(const std::string& path, bool required = true) {
  std::ifstream f(path);
  if (!f.is_open()) {
    if (required) {
      std::fprintf(stderr, "[ERROR] Cannot open file: %s\n", path.c_str());
      std::exit(2);
    }
    return "";
  }
  return std::string((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
}

static uint64_t json_u64(const std::string& s, const std::string& key, bool required = true, uint64_t def = 0) {
  std::regex re("\"" + key + "\"\\s*:\\s*(\\d+)");
  std::smatch m;
  if (!std::regex_search(s, m, re)) {
    if (required) {
      std::fprintf(stderr, "[ERROR] JSON key '%s' not found\n", key.c_str());
      std::exit(2);
    }
    return def;
  }
  return std::stoull(m[1].str());
}

static uint32_t json_hex_u32(const std::string& s, const std::string& key, uint32_t def) {
  std::regex re("\"" + key + "\"\\s*:\\s*\"0[xX]([0-9a-fA-F]+)\"");
  std::smatch m;
  if (!std::regex_search(s, m, re)) return def;
  return static_cast<uint32_t>(std::stoul(m[1].str(), nullptr, 16));
}

static std::vector<uint32_t> json_u32_arr(const std::string& s, const std::string& key) {
  std::regex re("\"" + key + "\"\\s*:\\s*\\[([^\\]]+)\\]");
  std::smatch m;
  if (!std::regex_search(s, m, re)) {
    std::fprintf(stderr, "[ERROR] JSON array '%s' not found\n", key.c_str());
    std::exit(2);
  }
  std::vector<uint32_t> out;
  std::string inner = m[1].str();
  std::regex nre("(\\d+)");
  for (auto it = std::sregex_iterator(inner.begin(), inner.end(), nre); it != std::sregex_iterator(); ++it) {
    out.push_back(static_cast<uint32_t>(std::stoul((*it)[1].str())));
  }
  return out;
}

static std::vector<std::pair<uint32_t, uint32_t>> extract_next_topk(const std::string& s, size_t start_pos) {
  std::vector<std::pair<uint32_t, uint32_t>> out;
  if (start_pos == std::string::npos || start_pos >= s.size()) return out;
  size_t gp = s.find("\"global_topk\"", start_pos);
  if (gp == std::string::npos) return out;
  size_t lb = s.find('[', gp);
  if (lb == std::string::npos) return out;
  std::string sub = s.substr(lb, std::min<size_t>(s.size() - lb, 2500));
  std::regex re(R"(\[\s*(\d+)\s*,\s*(\d+)\s*\])");
  for (auto it = std::sregex_iterator(sub.begin(), sub.end(), re);
       it != std::sregex_iterator() && out.size() < 16; ++it) {
    out.push_back({static_cast<uint32_t>(std::stoul((*it)[1].str())),
                   static_cast<uint32_t>(std::stoul((*it)[2].str()))});
  }
  return out;
}

static std::vector<std::pair<uint32_t, uint32_t>> parse_trace_topk(
    const std::string& json_str, const std::string& section_key, int target_pos = -1) {
  if (json_str.empty()) return {};
  size_t sec = 0;
  if (!section_key.empty()) {
    sec = json_str.find("\"" + section_key + "\"");
    if (sec == std::string::npos) return {};
  }
  if (target_pos < 0) {
    return extract_next_topk(json_str, sec);
  }
  std::vector<std::string> patterns = {
    "\"pos\"\\s*:\\s*" + std::to_string(target_pos) + "\\b",
    "\"pos_" + std::to_string(target_pos) + "\"",
    "\"" + std::to_string(target_pos) + "\"\\s*:"
  };
  for (const auto& pat : patterns) {
    std::regex re(pat);
    std::smatch m;
    std::string tail = json_str.substr(sec);
    if (std::regex_search(tail, m, re)) {
      auto tk = extract_next_topk(json_str, sec + static_cast<size_t>(m.position()));
      if (tk.size() == 16) return tk;
    }
  }
  return {};
}

static void locate_safetensors_tensor(
    const std::string& st_path, const std::string& tensor_name,
    uint64_t& out_file_off, uint64_t& out_byte_len) {
  std::ifstream f(st_path, std::ios::binary);
  if (!f.is_open()) {
    std::fprintf(stderr, "[ERROR] Cannot open safetensors: %s\n", st_path.c_str());
    std::exit(2);
  }
  uint64_t hdr_len = 0;
  f.read(reinterpret_cast<char*>(&hdr_len), 8);
  std::string hdr(static_cast<size_t>(hdr_len), '\0');
  f.read(&hdr[0], static_cast<std::streamsize>(hdr_len));

  size_t pos = hdr.find("\"" + tensor_name + "\"");
  if (pos == std::string::npos) {
    std::fprintf(stderr, "[ERROR] Tensor %s not found in %s\n", tensor_name.c_str(), st_path.c_str());
    std::exit(2);
  }
  size_t off_pos = hdr.find("\"data_offsets\"", pos);
  size_t lb = hdr.find('[', off_pos);
  size_t cm = hdr.find(',', lb);
  size_t rb = hdr.find(']', cm);
  uint64_t data_start = std::stoull(hdr.substr(lb + 1, cm - lb - 1));
  uint64_t data_end   = std::stoull(hdr.substr(cm + 1, rb - cm - 1));
  out_file_off = 8ULL + hdr_len + data_start;
  out_byte_len = data_end - data_start;
}

static void deinterleave_boot_ch01_modea(const std::vector<uint8_t>& modea_boot,
                                         size_t total_linear_beats,
                                         std::vector<uint8_t>& ch0_out,
                                         std::vector<uint8_t>& ch1_out) {
  assert(total_linear_beats % 2 == 0);
  size_t n_beats_per_ch = total_linear_beats / 2;
  ch0_out.resize(n_beats_per_ch * 64);
  ch1_out.resize(n_beats_per_ch * 64);
  for (size_t lb = 0; lb < total_linear_beats; ++lb) {
    size_t sb = lb >> 8;
    size_t idx = lb & 255U;
    uint8_t beat64[64];
    for (size_t lane = 0; lane < 4; ++lane) {
      size_t off = (sb << 14) + (lane << 12) + (idx << 4);
      if (off + 16 <= modea_boot.size()) {
        std::memcpy(beat64 + lane * 16, modea_boot.data() + off, 16);
      } else {
        std::memset(beat64 + lane * 16, 0, 16);
      }
    }
    size_t dst_b = lb >> 1;
    size_t q_base = (lb & 1U) ? 2 : 0;
    std::memcpy(ch0_out.data() + dst_b * 64 + (q_base + 0) * 16, beat64 + 0,  16);
    std::memcpy(ch1_out.data() + dst_b * 64 + (q_base + 0) * 16, beat64 + 16, 16);
    std::memcpy(ch0_out.data() + dst_b * 64 + (q_base + 1) * 16, beat64 + 32, 16);
    std::memcpy(ch1_out.data() + dst_b * 64 + (q_base + 1) * 16, beat64 + 48, 16);
  }
}

static const char* opcode_name(uint8_t op) {
  switch (op) {
    case 0:  return "NOP";
    case 1:  return "BOOT_WGT";
    case 2:  return "LOAD_GAMMA";
    case 3:  return "LOAD_QKN";
    case 4:  return "EMB_LOOKUP";
    case 5:  return "RMSNORM_Q";
    case 6:  return "GEMM_WO";
    case 7:  return "FA2_ATTN";
    case 8:  return "FUSED_MLP";
    case 9:  return "SHORTCONV";
    case 10: return "MOE_LAYER";
    case 11: return "LM_HEAD";
    case 12: return "OCM_FLUSH";
    default: return "UNK";
  }
}

static void write_ps_modea_at_beat(SparseMemory& mem, uint64_t ps_ch2_base, uint32_t start_beat,
                                   const uint8_t* data, size_t num_beats_64b) {
  for (size_t b = 0; b < num_beats_64b; ++b) {
    uint32_t beat = start_beat + static_cast<uint32_t>(b);
    for (uint8_t lane = 0; lane < 4; ++lane) {
      uint64_t hp_a = modea_hp_addr(ps_ch2_base, beat, lane);
      mem.write_bytes(hp_a, data + b * 64 + lane * 16, 16);
    }
  }
}

static void read_ps_modea_at_beat(const SparseMemory& mem, uint64_t ps_ch2_base, uint32_t start_beat,
                                  uint8_t* data, size_t num_beats_64b) {
  for (size_t b = 0; b < num_beats_64b; ++b) {
    uint32_t beat = start_beat + static_cast<uint32_t>(b);
    for (uint8_t lane = 0; lane < 4; ++lane) {
      uint64_t hp_a = modea_hp_addr(ps_ch2_base, beat, lane);
      mem.read_bytes(hp_a, data + b * 64 + lane * 16, 16);
    }
  }
}

static void write_kv_beats_ch(Airtllm3ChTopEnv& env, uint64_t ps_ch2_base, uint32_t ch, uint32_t start_beat,
                              const uint8_t* data, size_t num_beats) {
  if (ch == 0) {
    env.mig0.mem.write_pl_mig_linear(static_cast<uint64_t>(start_beat) * 64ULL, data, num_beats * 64ULL);
  } else if (ch == 1) {
    env.mig1.mem.write_pl_mig_linear(static_cast<uint64_t>(start_beat) * 64ULL, data, num_beats * 64ULL);
  } else {
    write_ps_modea_at_beat(env.ps_hp.mem, ps_ch2_base, start_beat, data, num_beats);
  }
}

static void read_kv_beats_ch(const Airtllm3ChTopEnv& env, uint64_t ps_ch2_base, uint32_t ch, uint32_t start_beat,
                             uint8_t* data, size_t num_beats) {
  if (ch == 0) {
    env.mig0.mem.read_pl_mig_linear(static_cast<uint64_t>(start_beat) * 64ULL, data, num_beats * 64ULL);
  } else if (ch == 1) {
    env.mig1.mem.read_pl_mig_linear(static_cast<uint64_t>(start_beat) * 64ULL, data, num_beats * 64ULL);
  } else {
    read_ps_modea_at_beat(env.ps_hp.mem, ps_ch2_base, start_beat, data, num_beats);
  }
}

// ============================================================================
// Frozen Deterministic KV Pre-Pop Generators:
//   - mix32_v1_frozen  (#260): dense 5K (10b page, 13b pos)
//   - mix32_v2_longctx (#269): sparse-landmark 64K / 256K / 1M (21b page, 20b pos)
// ============================================================================
static inline uint32_t mix32(uint32_t x) {
  x ^= 0x9E3779B9U;
  x *= 0x85EBCA6BU;
  x ^= x >> 13;
  x *= 0xC2B2AE35U;
  x ^= x >> 16;
  return x;
}

static void gen_bfp9_half_soa14_v1(uint32_t s, uint32_t kh, uint32_t p, uint32_t is_v,
                                   uint32_t head_dim, uint8_t* out_bytes) {
  uint32_t n_mb = head_dim / 32U;
  uint32_t base_key = ((s & 0x3FU) << 25) | ((kh & 7U) << 22) | ((p & 0x3FFU) << 12) | ((is_v & 1U) << 11);
  for (uint32_t mb = 0; mb < n_mb; ++mb) {
    uint8_t* hdr = out_bytes + mb * 320U;
    uint8_t* lo  = hdr + 64U;
    for (uint32_t lg = 0; lg < 32U; ++lg) {
      uint32_t g = mb * 32U + lg;
      uint32_t g_key = base_key | ((g & 0x7FU) << 4);
      uint32_t h0 = mix32(g_key);
      uint8_t emax = static_cast<uint8_t>(123U + ((h0 >> 24) & 3U));
      uint8_t msb_byte = 0;
      for (uint32_t i = 0; i < 8U; ++i) {
        uint32_t h = (i == 0U) ? h0 : mix32(g_key | i);
        int32_t raw9 = static_cast<int32_t>(h & 0x1FFU) - 256;
        int16_t mant = static_cast<int16_t>(raw9 == -256 ? -255 : raw9);
        uint16_t u9 = static_cast<uint16_t>(mant) & 0x1FFU;
        if (u9 & 0x100U) msb_byte |= static_cast<uint8_t>(1U << i);
        lo[lg * 8U + i] = static_cast<uint8_t>(u9 & 0xFFU);
      }
      hdr[2U * lg]     = emax;
      hdr[2U * lg + 1] = msb_byte;
    }
  }
}

static void gen_page8_soa14_v1(uint32_t s, uint32_t kh, uint32_t p, uint32_t head_dim, uint8_t* out_bytes) {
  uint32_t half_bytes = (head_dim / 32U) * 5U * 64U;
  gen_bfp9_half_soa14_v1(s, kh, p, 0U, head_dim, out_bytes);
  gen_bfp9_half_soa14_v1(s, kh, p, 1U, head_dim, out_bytes + half_bytes);
}

static void gen_tail_slot_bf16_v1(uint32_t s, uint32_t kh, uint32_t tok_pos, uint32_t head_dim, uint8_t* out_bytes) {
  uint32_t base_key = (1U << 31) | ((s & 0x3FU) << 25) | ((kh & 7U) << 22) | ((tok_pos & 0x1FFFU) << 9);
  for (uint32_t is_v = 0; is_v < 2U; ++is_v) {
    uint8_t* dst = out_bytes + is_v * head_dim * 2U;
    for (uint32_t d = 0; d < head_dim; ++d) {
      uint32_t h = mix32(base_key | (is_v << 8) | (d & 0x7FU));
      uint16_t bf16 = static_cast<uint16_t>(
          (((h >> 31) & 1U) << 15) |
          ((124U + ((h >> 24) & 3U)) << 7) |
          ((h >> 16) & 0x7FU));
      dst[2U * d]     = static_cast<uint8_t>(bf16 & 0xFFU);
      dst[2U * d + 1] = static_cast<uint8_t>((bf16 >> 8) & 0xFFU);
    }
  }
}

static void gen_bfp9_half_soa14_v2(uint32_t s, uint32_t kh, uint32_t p, uint32_t is_v,
                                   uint32_t head_dim, uint8_t* out_bytes) {
  uint32_t n_mb = head_dim / 32U;
  uint32_t page_seed = mix32(((s & 0x3FU) << 25) | ((kh & 7U) << 22) | ((is_v & 1U) << 21) | (p & 0x1FFFFFU));
  for (uint32_t mb = 0; mb < n_mb; ++mb) {
    uint8_t* hdr = out_bytes + mb * 320U;
    uint8_t* lo  = hdr + 64U;
    for (uint32_t lg = 0; lg < 32U; ++lg) {
      uint32_t g = mb * 32U + lg;
      uint32_t h0 = mix32(page_seed ^ ((g & 0x7FU) << 4));
      uint8_t emax = static_cast<uint8_t>(123U + ((h0 >> 24) & 3U));
      uint8_t msb_byte = 0;
      for (uint32_t i = 0; i < 8U; ++i) {
        uint32_t h = (i == 0U) ? h0 : mix32(page_seed ^ (((g & 0x7FU) << 4) | (i & 7U)));
        int32_t raw9 = static_cast<int32_t>(h & 0x1FFU) - 256;
        int16_t mant = static_cast<int16_t>(raw9 == -256 ? -255 : raw9);
        uint16_t u9 = static_cast<uint16_t>(mant) & 0x1FFU;
        if (u9 & 0x100U) msb_byte |= static_cast<uint8_t>(1U << i);
        lo[lg * 8U + i] = static_cast<uint8_t>(u9 & 0xFFU);
      }
      hdr[2U * lg]     = emax;
      hdr[2U * lg + 1] = msb_byte;
    }
  }
}

static void gen_page8_soa14_v2(uint32_t s, uint32_t kh, uint32_t p, uint32_t head_dim, uint8_t* out_bytes) {
  uint32_t half_bytes = (head_dim / 32U) * 5U * 64U;
  gen_bfp9_half_soa14_v2(s, kh, p, 0U, head_dim, out_bytes);
  gen_bfp9_half_soa14_v2(s, kh, p, 1U, head_dim, out_bytes + half_bytes);
}

static void gen_tail_slot_bf16_v2(uint32_t s, uint32_t kh, uint32_t tok_pos, uint32_t head_dim, uint8_t* out_bytes) {
  for (uint32_t is_v = 0; is_v < 2U; ++is_v) {
    uint32_t tail_seed = mix32((1U << 31) | ((s & 0x3FU) << 24) | ((kh & 7U) << 21) |
                               ((is_v & 1U) << 20) | (tok_pos & 0xFFFFFU));
    uint8_t* dst = out_bytes + is_v * head_dim * 2U;
    for (uint32_t d = 0; d < head_dim; ++d) {
      uint32_t h = mix32(tail_seed ^ (d & 0x7FU));
      uint16_t bf16 = static_cast<uint16_t>(
          (((h >> 31) & 1U) << 15) |
          ((124U + ((h >> 24) & 3U)) << 7) |
          ((h >> 16) & 0x7FU));
      dst[2U * d]     = static_cast<uint8_t>(bf16 & 0xFFU);
      dst[2U * d + 1] = static_cast<uint8_t>((bf16 >> 8) & 0xFFU);
    }
  }
}

// ============================================================================
// Canary & Sentinel Management
// ============================================================================
struct CanaryEntry {
  uint32_t ch   = 0;
  uint32_t beat = 0;
  std::string desc;
  std::array<uint8_t, 64> expected{};
};

static std::array<uint8_t, 64> make_canary_beat(uint32_t tag, uint32_t ch, uint32_t beat) {
  std::array<uint8_t, 64> b{};
  for (uint32_t w = 0; w < 16U; ++w) {
    uint32_t val = mix32((tag << 24) ^ (ch << 20) ^ beat ^ (w * 0x01010101U));
    if (w == 0) val = (val & 0x0000FFFFU) | 0xC0DE0000U;
    std::memcpy(b.data() + w * 4, &val, 4);
  }
  return b;
}

static std::array<uint8_t, 64> make_flush_sentinel_beat(uint32_t s, uint32_t kh, uint32_t p, uint32_t b_idx) {
  std::array<uint8_t, 64> b{};
  uint32_t sig = 0xA55A0000U | ((s & 0x1FU) << 11) | ((kh & 7U) << 8) | (b_idx & 0xFFU);
  for (uint32_t w = 0; w < 16U; ++w) {
    uint32_t v = sig ^ (p << 16) ^ (w * 0x11111111U);
    std::memcpy(b.data() + w * 4, &v, 4);
  }
  return b;
}

struct KvGeom {
  uint64_t ps_ch2_base         = 0x0800000000ULL;
  uint32_t n_attn_layers       = 28;
  uint32_t head_dim            = 128;
  uint32_t kv_base_64k_start   = 0x2000;
  uint32_t kv_layer_stride_64k = 0x0080;
  uint32_t kv_head_stride_beats= HEAD_STRIDE_D128_8K;
  uint32_t kvh_splits[3]       = {3, 3, 2};

  uint32_t head_stride_beats()  const { return kv_head_stride_beats; }
  uint32_t page_beats()         const { return (head_dim == 128U) ? 40U : 20U; }
  uint32_t tail_slot_beats()    const { return (head_dim == 128U) ? 8U : 4U; }
  uint32_t layer_stride_beats() const { return kv_layer_stride_64k << 10; }
  uint32_t layer_base_beat(uint32_t s) const { return (kv_base_64k_start + s * kv_layer_stride_64k) << 10; }
  uint32_t head_base_beat(uint32_t s, uint32_t lh) const { return layer_base_beat(s) + lh * head_stride_beats(); }
};

static void populate_kv_and_canaries(
    Airtllm3ChTopEnv& env,
    const KvGeom& kg,
    bool use_v2_formula,
    bool use_sparse_landmarks,
    uint32_t dense_n_pages,
    const std::vector<uint32_t>& sparse_landmark_pages,
    const std::vector<uint32_t>& zero_clear_pages,
    uint32_t tail_tok_start,
    uint32_t tail_tok_cnt,
    const std::vector<uint32_t>& canary_tail_slots,
    const std::vector<uint32_t>& canary_page_idxs,
    const std::vector<uint32_t>& flush_sentinel_pages,
    std::vector<CanaryEntry>& out_canaries) {
  auto t0 = std::chrono::steady_clock::now();
  out_canaries.clear();

  const uint32_t p_beats   = kg.page_beats();
  const uint32_t t_beats   = kg.tail_slot_beats();
  const uint32_t h_stride  = kg.head_stride_beats();
  const uint32_t l_stride  = kg.layer_stride_beats();
  std::vector<uint8_t> page_buf(p_beats * 64U);
  std::vector<uint8_t> zero_page(p_beats * 64U, 0);
  std::vector<uint8_t> tail_buf(t_beats * 64U);
  std::vector<uint8_t> zero_tail(t_beats * 64U, 0);

  auto plant_canary = [&](uint32_t ch, uint32_t beat, const std::string& desc, uint32_t tag) {
    CanaryEntry ce;
    ce.ch       = ch;
    ce.beat     = beat;
    ce.desc     = desc;
    ce.expected = make_canary_beat(tag, ch, beat);
    write_kv_beats_ch(env, kg.ps_ch2_base, ch, beat, ce.expected.data(), 1);
    out_canaries.push_back(std::move(ce));
  };

  for (uint32_t s = 0; s < kg.n_attn_layers; ++s) {
    uint32_t kh_global = 0;
    for (uint32_t ch = 0; ch < 3U; ++ch) {
      for (uint32_t lh = 0; lh < kg.kvh_splits[ch]; ++lh, ++kh_global) {
        uint32_t h_base = kg.head_base_beat(s, lh);

        // 0. Optional clean zero-clear of previously touched pages & tail ring
        for (uint32_t zp : zero_clear_pages) {
          uint32_t p_beat = h_base + PAGE_BASE_OFFSET + zp * p_beats;
          write_kv_beats_ch(env, kg.ps_ch2_base, ch, p_beat, zero_page.data(), p_beats);
        }
        if (use_sparse_landmarks && !zero_clear_pages.empty()) {
          for (uint32_t sl = 0; sl < 32U; ++sl) {
            write_kv_beats_ch(env, kg.ps_ch2_base, ch, h_base + sl * t_beats, zero_tail.data(), t_beats);
          }
        }

        // 1. Pre-populate historical Page-8 SoA 1+4 pages (dense v1/v2 or sparse-landmark v2)
        if (!use_sparse_landmarks) {
          for (uint32_t p = 0; p < dense_n_pages; ++p) {
            if (!use_v2_formula) gen_page8_soa14_v1(s, kh_global, p, kg.head_dim, page_buf.data());
            else                 gen_page8_soa14_v2(s, kh_global, p, kg.head_dim, page_buf.data());
            uint32_t p_beat = h_base + PAGE_BASE_OFFSET + p * p_beats;
            write_kv_beats_ch(env, kg.ps_ch2_base, ch, p_beat, page_buf.data(), p_beats);
          }
        } else {
          for (uint32_t p : sparse_landmark_pages) {
            gen_page8_soa14_v2(s, kh_global, p, kg.head_dim, page_buf.data());
            uint32_t p_beat = h_base + PAGE_BASE_OFFSET + p * p_beats;
            write_kv_beats_ch(env, kg.ps_ch2_base, ch, p_beat, page_buf.data(), p_beats);
          }
        }

        // 2. Pre-populate requested BF16 tail ring slots [tail_tok_start .. tail_tok_start + tail_tok_cnt - 1]
        for (uint32_t k = 0; k < tail_tok_cnt; ++k) {
          uint32_t tp = tail_tok_start + k;
          uint32_t slot = tp & 31U;
          if (!use_v2_formula) gen_tail_slot_bf16_v1(s, kh_global, tp, kg.head_dim, tail_buf.data());
          else                 gen_tail_slot_bf16_v2(s, kh_global, tp, kg.head_dim, tail_buf.data());
          uint32_t t_beat = h_base + slot * t_beats;
          write_kv_beats_ch(env, kg.ps_ch2_base, ch, t_beat, tail_buf.data(), t_beats);
        }

        // 3. Plant flush-overwrite sentinels on pages expected to be live-flushed during this test
        for (uint32_t fp : flush_sentinel_pages) {
          uint32_t p_beat = h_base + PAGE_BASE_OFFSET + fp * p_beats;
          for (uint32_t b = 0; b < p_beats; ++b) {
            auto sb = make_flush_sentinel_beat(s, kh_global, fp, b);
            write_kv_beats_ch(env, kg.ps_ch2_base, ch, p_beat + b, sb.data(), 1);
          }
        }

        // 4. Plant tail-ring canaries (especially in head lh=1,2 tail rings -> proves ZERO head h->h+1 clobber!)
        for (uint32_t slot : canary_tail_slots) {
          uint32_t t_beat = h_base + slot * t_beats;
          char desc[64];
          std::snprintf(desc, sizeof(desc), "L%u_CH%u_LH%u_TAIL_SLOT%u", s, ch, lh, slot);
          plant_canary(ch, t_beat, desc, 0x11U);
          plant_canary(ch, t_beat + t_beats - 1U, std::string(desc) + "_END", 0x12U);
        }

        // 5. Plant unused Page-8 canaries right beyond active max page
        for (uint32_t cp : canary_page_idxs) {
          uint32_t p_beat = h_base + PAGE_BASE_OFFSET + cp * p_beats;
          char desc[64];
          std::snprintf(desc, sizeof(desc), "L%u_CH%u_LH%u_PAGE%u", s, ch, lh, cp);
          plant_canary(ch, p_beat, desc, 0x21U);
          plant_canary(ch, p_beat + p_beats - 1U, std::string(desc) + "_END", 0x22U);
        }
      }

      // 6. Cross-layer guard gap: right after last head on this channel AND last beat before layer s+1!
      uint32_t l_base = kg.layer_base_beat(s);
      uint32_t gap_start = l_base + kg.kvh_splits[ch] * h_stride;
      uint32_t gap_end   = l_base + l_stride - 1U;
      char d1[64], d2[64];
      std::snprintf(d1, sizeof(d1), "L%u_CH%u_LAYER_GAP_START", s, ch);
      std::snprintf(d2, sizeof(d2), "L%u_CH%u_LAYER_GAP_END", s, ch);
      plant_canary(ch, gap_start, d1, 0x31U);
      plant_canary(ch, gap_end,   d2, 0x32U);
    }
  }

  // 7. Post-last-layer guard
  for (uint32_t ch = 0; ch < 3U; ++ch) {
    uint32_t post_beat = kg.layer_base_beat(kg.n_attn_layers);
    char d[64];
    std::snprintf(d, sizeof(d), "POST_LAST_LAYER_L%u_CH%u", kg.n_attn_layers, ch);
    plant_canary(ch, post_beat, d, 0x41U);
    plant_canary(ch, post_beat + PAGE_BASE_OFFSET, std::string(d) + "_P0", 0x42U);
  }

  double dt = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
  std::printf("[KV-INIT] Populated %u layers x 8 heads x %zu %s pages + %u tail slots + %zu canaries in %.2f s\n",
              kg.n_attn_layers,
              use_sparse_landmarks ? sparse_landmark_pages.size() : static_cast<size_t>(dense_n_pages),
              use_sparse_landmarks ? "sparse-landmark(v2)" : (use_v2_formula ? "dense(v2)" : "dense(v1)"),
              tail_tok_cnt, out_canaries.size(), dt);
}

static size_t verify_canaries(const Airtllm3ChTopEnv& env, uint64_t ps_ch2_base,
                              const std::vector<CanaryEntry>& canaries, const char* tag) {
  size_t bad = 0;
  std::array<uint8_t, 64> got{};
  for (const auto& c : canaries) {
    read_kv_beats_ch(env, ps_ch2_base, c.ch, c.beat, got.data(), 1);
    if (got != c.expected) {
      if (bad < 8) {
        uint32_t g0 = 0, e0 = 0;
        std::memcpy(&g0, got.data(), 4);
        std::memcpy(&e0, c.expected.data(), 4);
        std::fprintf(stderr, "  [CANARY-CORRUPT][%s] %s ch=%u beat=%u (0x%llx) got=0x%08x exp=0x%08x\n",
                     tag, c.desc.c_str(), c.ch, c.beat,
                     static_cast<unsigned long long>(c.beat) * 64ULL, g0, e0);
      }
      ++bad;
    }
  }
  std::printf("[%s][CANARY:%s] %zu / %zu guard beats intact (corrupted=%zu)\n",
              (bad == 0) ? "PASS" : "FAIL", tag, canaries.size() - bad, canaries.size(), bad);
  return bad;
}

static size_t verify_live_page_flushed(const Airtllm3ChTopEnv& env, const KvGeom& kg,
                                       uint32_t page_idx, const char* tag) {
  const uint32_t p_beats = kg.page_beats();
  size_t bad_heads = 0;
  size_t total_heads = kg.n_attn_layers * 8U;
  std::array<uint8_t, 64> got{};
  for (uint32_t s = 0; s < kg.n_attn_layers; ++s) {
    uint32_t kh_global = 0;
    for (uint32_t ch = 0; ch < 3U; ++ch) {
      for (uint32_t lh = 0; lh < kg.kvh_splits[ch]; ++lh, ++kh_global) {
        uint32_t p_beat = kg.head_base_beat(s, lh) + PAGE_BASE_OFFSET + page_idx * p_beats;
        size_t still_sentinel = 0;
        size_t all_zero_beats = 0;
        for (uint32_t b = 0; b < p_beats; ++b) {
          read_kv_beats_ch(env, kg.ps_ch2_base, ch, p_beat + b, got.data(), 1);
          auto sent = make_flush_sentinel_beat(s, kh_global, page_idx, b);
          if (got == sent) ++still_sentinel;
          bool z = true;
          for (uint8_t v : got) if (v != 0) { z = false; break; }
          if (z) ++all_zero_beats;
        }
        if (still_sentinel > 0 || all_zero_beats == p_beats) {
          if (bad_heads < 6) {
            std::fprintf(stderr, "  [FLUSH-MISS][%s] L%u CH%u LH%u page=%u sentinel=%zu/%u zero=%zu/%u\n",
                         tag, s, ch, lh, page_idx, still_sentinel, p_beats, all_zero_beats, p_beats);
          }
          ++bad_heads;
        }
      }
    }
  }
  std::printf("[%s][LIVE-PAGE8-FLUSH:%s] page_idx=%u flushed & non-zero across %zu / %zu (layer,head) pairs\n",
              (bad_heads == 0) ? "PASS" : "FAIL", tag, page_idx, total_heads - bad_heads, total_heads);
  return bad_heads;
}

static size_t verify_ocm_and_topk(Airtllm3ChTopEnv& env, uint64_t ocm_base,
                                  const char* label,
                                  const std::vector<std::pair<uint32_t, uint32_t>>& exp_tk,
                                  std::vector<std::pair<uint32_t, uint32_t>>& got_tk_out) {
  got_tk_out = env.read_csr_topk16();
  uint32_t ocm_tk_raw[32];
  uint32_t ocm_dbell = 0;
  env.ps_hp.mem.read_bytes(ocm_base, reinterpret_cast<uint8_t*>(ocm_tk_raw), 128);
  env.ps_hp.mem.read_bytes(ocm_base + 0x200ULL, reinterpret_cast<uint8_t*>(&ocm_dbell), 4);
  size_t ocm_mm = 0;
  for (int i = 0; i < 16; ++i) {
    if (ocm_tk_raw[i * 2] != got_tk_out[i].first || ocm_tk_raw[i * 2 + 1] != got_tk_out[i].second) ++ocm_mm;
  }
  bool ocm_ok = (ocm_mm == 0) &&
                ((ocm_dbell == 0xA3030001U) || ((ocm_dbell & 0xFFFFFF00U) == 0xA303DB00U));
  std::printf("[%s][OCM_Sync:%s] ocm_mm=%zu/16 dbell=0x%08x bl31_errs=%llu\n",
              ocm_ok ? "PASS" : "FAIL", label, ocm_mm, ocm_dbell,
              static_cast<unsigned long long>(env.ps_hp.bl31_ocm_violations));
  size_t mm = ocm_ok ? 0 : (ocm_mm + 1);
  if (!exp_tk.empty()) {
    Fp32Checker tk_chk(label);
    size_t id_mm = 0;
    for (size_t i = 0; i < std::min(got_tk_out.size(), exp_tk.size()); ++i) {
      if (got_tk_out[i].first != exp_tk[i].first) {
        if (id_mm < 4) {
          std::printf("  [ID-MISMATCH][%s] rank=%zu got_id=%u (0x%08x) exp_id=%u (0x%08x)\n",
                      label, i, got_tk_out[i].first, got_tk_out[i].second, exp_tk[i].first, exp_tk[i].second);
        }
        ++id_mm;
      }
      tk_chk.check(i, got_tk_out[i].second, exp_tk[i].second);
    }
    tk_chk.summary();
    mm += id_mm + tk_chk.mismatches;
  } else {
    std::printf("[WARN][%s] No Golden TopK-16 reference loaded (top1=%u score=0x%08x)\n",
                label, got_tk_out[0].first, got_tk_out[0].second);
    ++mm;
  }
  return mm;
}

[[maybe_unused]] static std::string bytes_to_hex(const uint8_t* p, size_t n) {
  static const char* lut = "0123456789abcdef";
  std::string out(n * 2, '0');
  for (size_t i = 0; i < n; ++i) {
    out[2 * i]     = lut[p[i] >> 4];
    out[2 * i + 1] = lut[p[i] & 0xFU];
  }
  return out;
}

int main(int argc, char** argv) {
  std::setvbuf(stdout, nullptr, _IOLBF, 0);
  std::setvbuf(stderr, nullptr, _IOLBF, 0);
  Verilated::commandArgs(argc, argv);

  std::string model         = "qwen3";
  std::string mode          = "5k"; // 5k | 64k | 256k
  std::string pack_dir      = "";
  std::string model_dir     = "";
  std::string trace_json    = "";
  std::string desc_file     = "";
  std::string manifest_file = "";
  double      ps_gbps       = 13.0;
  double      clk_hp_mhz    = 250.0;
  bool        random_stall  = false;
  bool        run_decode    = true;
  bool        run_breakdown = true;
  bool        run_prefill   = true;
  bool        rtl_seq_check = false;
  bool        sc64k_only    = false;

  for (int i = 1; i < argc; ++i) {
    std::string a = argv[i];
    if (a == "--model" && i + 1 < argc) model = argv[++i];
    else if (a == "--mode" && i + 1 < argc) mode = argv[++i];
    else if (a == "--pack-dir" && i + 1 < argc) pack_dir = argv[++i];
    else if (a == "--model-dir" && i + 1 < argc) model_dir = argv[++i];
    else if (a == "--trace-json" && i + 1 < argc) trace_json = argv[++i];
    else if (a == "--desc-file" && i + 1 < argc) desc_file = argv[++i];
    else if (a == "--manifest-file" && i + 1 < argc) manifest_file = argv[++i];
    else if (a == "--ps-gbps" && i + 1 < argc) ps_gbps = std::stod(argv[++i]);
    else if (a == "--clk-hp" && i + 1 < argc) clk_hp_mhz = std::stod(argv[++i]);
    else if (a == "--random-stall") random_stall = true;
    else if (a == "--skip-decode") run_decode = false;
    else if (a == "--skip-breakdown") run_breakdown = false;
    else if (a == "--skip-prefill") run_prefill = false;
    else if (a == "--rtl-seq-check") rtl_seq_check = true;
    else if (a == "--sc64k-only") sc64k_only = true;
  }

  const bool is_qwen3 = (model == "qwen3");
  const bool is_lfm25 = (model == "lfm25");
  const bool is_5k    = (mode == "5k");
  const bool is_9k    = (mode == "9k");
  const bool is_64k   = (mode == "64k");
  const bool is_256k  = (mode == "256k");
  if ((!is_qwen3 && !is_lfm25) || (!is_5k && !is_9k && !is_64k && !is_256k)) {
    std::fprintf(stderr, "[ERROR] Invalid --model '%s' / --mode '%s'\n", model.c_str(), mode.c_str());
    return 2;
  }
  if ((is_64k && !is_qwen3) || (is_256k && !is_lfm25)) {
    std::fprintf(stderr, "[ERROR] Use --model qwen3 --mode 64k OR --model lfm25 --mode 256k\n");
    return 2;
  }

  if (pack_dir.empty()) {
    pack_dir = is_qwen3 ? "./packed_qwen3_28l_nvfp4_w8lmh"
                        : "./packed_lfm25_24l_real";
  }
  if (model_dir.empty()) {
    model_dir = is_qwen3 ? "./models/Qwen3-0.6B"
                         : "./models/LFM2.5-8B-A1B";
  }
  if (desc_file.empty()) {
    if (is_5k) desc_file = pack_dir + "/desc_table.bin";
    else desc_file = is_qwen3 ? (pack_dir + "/desc_table_64k.bin") : (pack_dir + "/desc_table_256k.bin");
  }
  if (manifest_file.empty()) {
    if (is_5k) manifest_file = pack_dir + "/pack_manifest.json";
    else manifest_file = is_qwen3 ? (pack_dir + "/pack_manifest_64k.json") : (pack_dir + "/pack_manifest_256k.json");
  }
  if (trace_json.empty()) {
    if (is_5k) {
      trace_json = is_qwen3 ? "./vectors/vec_5k_ctx/qwen3_nvfp4_5k_trace.json"
                            : "./vectors/vec_5k_ctx/lfm25_24l_5k_trace.json";
    } else if (is_9k) {
      trace_json = is_qwen3 ? "./vectors/vec_5k_ctx/qwen3_nvfp4_9k_trace.json"
                            : "./vectors/vec_5k_ctx/lfm25_24l_9k_trace.json";
    } else if (is_64k) {
      trace_json = "./vectors/vec_5k_ctx/qwen3_nvfp4_64k_trace.json";
    } else {
      trace_json = "./vectors/vec_5k_ctx/lfm25_24l_256k_trace.json";
    }
  }

  uint64_t hp_period_ps = Airtllm3ChTopEnv::hp_mhz_to_period_ps(clk_hp_mhz);
  std::printf("====================================================================\n");
  std::printf("  airtllm_v3 Independent Long-Context Real-Model Verilator Signoff\n");
  std::printf("  Model     : %s\n", is_qwen3 ? "Real 28L Qwen3-0.6B (NVFP4 + W_INT8 LMH)"
                                            : "Real 24L LFM2.5-8B-A1B (4.88 GB Real Weights)");
  std::printf("  Mode      : %s\n", mode.c_str());
  std::printf("  pack_dir  : %s\n", pack_dir.c_str());
  std::printf("  desc_file : %s\n", desc_file.c_str());
  std::printf("  trace_json: %s\n", trace_json.c_str());
  std::printf("  clk_hp    : %.2f MHz (%llu ps) | random_stall=%d\n",
              1.0e6 / static_cast<double>(hp_period_ps), static_cast<unsigned long long>(hp_period_ps),
              random_stall ? 1 : 0);
  std::printf("  DDR4 Model: MIG0=18 GB/s, MIG1=18 GB/s, PS 4xHP=%.2f GB/s (CH2_BASE=0x08_0000_0000)\n", ps_gbps);
  std::printf("====================================================================\n");

  std::string man_str = read_text_file(manifest_file, true);
  uint32_t kv_base_64k   = static_cast<uint32_t>(json_u64(man_str, "kv_base_64k_start"));
  uint32_t kv_stride_64k = static_cast<uint32_t>(json_u64(man_str, "kv_layer_stride_64k"));
  uint32_t exp_stride_64k = is_5k ? (is_qwen3 ? 0x0080U : 0x0040U)
                                  : (is_qwen3 ? 0x03C1U : 0x0781U);
  uint32_t exp_head_stride = is_5k ? (is_qwen3 ? HEAD_STRIDE_D128_8K : HEAD_STRIDE_D64_8K)
                                   : (is_qwen3 ? HEAD_STRIDE_D128_64K : HEAD_STRIDE_D64_256K);
  uint32_t kv_head_stride = static_cast<uint32_t>(json_u64(man_str, "kv_head_stride_beats", false, exp_head_stride));
  if (kv_stride_64k != exp_stride_64k || kv_head_stride != exp_head_stride) {
    std::fprintf(stderr, "[ERROR] Manifest KV stride mismatch! layer_64k=0x%04x (exp 0x%04x), head_beats=%u (exp %u)\n",
                 kv_stride_64k, exp_stride_64k, kv_head_stride, exp_head_stride);
    return 1;
  }
  std::printf("[CHECK][KV-Geom] kv_base_64k=0x%04x kv_layer_stride_64k=0x%04x kv_head_stride_beats=%u OK\n",
              kv_base_64k, kv_stride_64k, kv_head_stride);

  KvGeom kg;
  kg.n_attn_layers        = is_qwen3 ? 28U : 6U;
  kg.head_dim             = is_qwen3 ? 128U : 64U;
  kg.kv_base_64k_start    = kv_base_64k;
  kg.kv_layer_stride_64k  = kv_stride_64k;
  kg.kv_head_stride_beats = kv_head_stride;
  kg.kvh_splits[0] = 3; kg.kvh_splits[1] = 3; kg.kvh_splits[2] = 2;

  // Cycle-0 bit-exact cross-check of mix32_v1_frozen (and print mix32_v2_longctx sanity)
  {
    assert(mix32(0U) == 0x1d62bacbU && "mix32(0) mismatch vs Golden!");
    assert(mix32(1U) == 0x3f2da09dU && "mix32(1) mismatch vs Golden!");
    assert(mix32(0xdeadbeefU) == 0x1818510fU && "mix32(0xdeadbeef) mismatch vs Golden!");
    uint8_t p_chk[2560];
    gen_page8_soa14_v1(0U, 0U, 0U, 128U, p_chk);
    const uint8_t exp_b0[16] = {0x7c,0x97,0x7b,0xac,0x7d,0xd0,0x7d,0x1e,0x7b,0x78,0x7c,0xac,0x7e,0xc3,0x7e,0x2a};
    const uint8_t exp_b1[16] = {0xcb,0x9d,0x95,0x28,0x56,0xaa,0x90,0xd9,0x45,0x31,0x9a,0x93,0xcf,0xe9,0x35,0x1b};
    assert(std::memcmp(p_chk, exp_b0, 16) == 0 && "s0_kh0_p0_k_soa_beat0 mismatch vs Golden!");
    assert(std::memcmp(p_chk + 64, exp_b1, 16) == 0 && "s0_kh0_p0_k_soa_beat1 mismatch vs Golden!");
    gen_page8_soa14_v1(0U, 7U, 639U, 128U, p_chk);
    const uint8_t exp_vt[16] = {0x7b,0x6a,0x7b,0xe9,0x7e,0x41,0x7c,0xc0,0x7c,0x34,0x7c,0x06,0x7b,0x9b,0x7c,0xac};
    assert(std::memcmp(p_chk + 1280, exp_vt, 16) == 0 && "s0_kh7_p639_vt_soa_beat0 mismatch vs Golden!");
    uint8_t t_chk[512];
    gen_tail_slot_bf16_v1(0U, 0U, 5112U, 128U, t_chk);
    const uint16_t exp_tk4[4] = {0xbfbdU, 0x3e9dU, 0xbe94U, 0xbe80U};
    uint16_t got_tk4[4];
    std::memcpy(got_tk4, t_chk, 8);
    assert(std::memcmp(got_tk4, exp_tk4, 8) == 0 && "s0_kh0_tok5112_tail_k mismatch vs Golden!");
    std::printf("[PASS][Cycle0-mix32_v1_sanity] C++ pre-pop generator bit-exact vs Golden!\n");
    if (!is_5k) {
      uint8_t p2[2560], t2[512];
      // Verify mix32_v2_longctx bit-exact vs @w0-golden #277 mix32_v2_sanity!
      gen_page8_soa14_v2(0U, 0U, 8190U, 128U, p2);
      const uint8_t exp_p8190[16] = {0x7c,0xca,0x7b,0x42,0x7c,0x60,0x7b,0x17,0x7b,0xc7,0x7d,0x96,0x7d,0xa9,0x7d,0x17};
      assert(std::memcmp(p2, exp_p8190, 16) == 0 && "v2 p8190_k_b0 mismatch vs Golden!");
      gen_page8_soa14_v2(0U, 7U, 32765U, 64U, p2);
      const uint8_t exp_p32765_vt[16] = {0x7c,0x65,0x7e,0xf6,0x7c,0xfc,0x7c,0x5a,0x7d,0x84,0x7e,0x59,0x7d,0xd9,0x7b,0x85};
      assert(std::memcmp(p2 + 640, exp_p32765_vt, 16) == 0 && "v2 p32765_vt_b0 mismatch vs Golden!");
      gen_tail_slot_bf16_v2(0U, 0U, 65528U, 128U, t2);
      const uint16_t exp_t64k[4] = {0xbf7bU, 0xbfa0U, 0x3f93U, 0x3f1cU};
      assert(std::memcmp(t2, exp_t64k, 8) == 0 && "v2 tok65528_k mismatch vs Golden!");
      gen_tail_slot_bf16_v2(0U, 7U, 262128U, 64U, t2);
      const uint16_t exp_t256k[4] = {0xbf0eU, 0xbefcU, 0xbea8U, 0x3fb5U};
      assert(std::memcmp(t2, exp_t256k, 8) == 0 && "v2 tok262128_k mismatch vs Golden!");
      std::printf("[PASS][Cycle0-mix32_v2_sanity] C++ long-ctx v2 generator bit-exact vs Golden (64K & 256K)!\n");
    }
  }

  std::string tr_str = read_text_file(trace_json, false);

  auto gamma_hub       = load_bin_vec<uint8_t>(pack_dir + "/gamma_hub_bf16.bin");
  auto qkn_gamma       = load_bin_vec<uint8_t>(pack_dir + "/qkn_gamma_bf16.bin");
  auto desc_words      = load_bin_vec<uint32_t>(desc_file);
  auto boot_desc_words = load_bin_vec<uint32_t>(pack_dir + "/boot_desc_table.bin");
  size_t n_descs       = desc_words.size() / 8;
  size_t n_boot_descs  = boot_desc_words.size() / 8;

  // Read base manifest for model geometry if long-ctx manifest is minimal
  std::string base_man_str = (manifest_file == pack_dir + "/pack_manifest.json")
      ? man_str : read_text_file(pack_dir + "/pack_manifest.json", true);
  uint32_t h_dim      = is_qwen3 ? 1024U : static_cast<uint32_t>(json_u64(base_man_str, "hidden_size"));
  uint32_t vocab_size = is_qwen3 ? 151936U : static_cast<uint32_t>(json_u64(base_man_str, "vocab_size"));
  uint32_t rms_eps    = is_qwen3 ? 0x358637BDU : json_hex_u32(base_man_str, "rms_eps_fp32_hex", 0x3727C5ACU);
  auto lmh_splits     = json_u32_arr(base_man_str, "lmh_splits");

  // Legal ZynqMP PS8 physical memory map (ALL inside DDR_HIGH [0x08_0000_0000, 0x10_0000_0000) + Safe OCM!)
  const uint64_t PS_CH2_BASE         = 0x0800000000ULL;
  const uint64_t OCM_SAFE_BASE       = 0x00FFFC0000ULL;
  const uint64_t PS_GAMMA_BASE       = 0x0A00000000ULL;
  const uint64_t PS_QKN_BASE         = 0x0A01000000ULL;
  const uint64_t PS_EMB_BASE         = 0x0A10000000ULL;
  const uint64_t PS_PREFILL_EMB_BASE = 0x0A80000000ULL;
  kg.ps_ch2_base = PS_CH2_BASE;

  Airtllm3ChTopEnv env(/*realistic_bw=*/true, /*ps_agg_gbps=*/ps_gbps, hp_period_ps, random_stall);
  env.release_resets();

  uint64_t ch2_sz = env.ps_hp.mem.add_mmap_file(PS_CH2_BASE, pack_dir + "/ch2_modea.bin", false);
  env.ps_hp.mem.write_bytes(PS_GAMMA_BASE, gamma_hub.data(), gamma_hub.size());
  env.ps_hp.mem.write_bytes(PS_QKN_BASE,   qkn_gamma.data(), qkn_gamma.size());

  std::vector<uint8_t> sc_aux_ch0, sc_aux_ch1, sc_aux_ch2_ma;
  uint64_t sc_aux_byte_base = 0;

  if (is_qwen3) {
    uint64_t emb_off = 0, emb_len = 0;
    std::string st_path = model_dir + "/model.safetensors";
    locate_safetensors_tensor(st_path, "model.embed_tokens.weight", emb_off, emb_len);
    env.ps_hp.mem.add_mmap_file(PS_EMB_BASE, st_path, false, emb_off, emb_len);

    uint32_t total_boot_beats = boot_desc_words[6];
    auto boot_ch01_modea = load_bin_vec<uint8_t>(pack_dir + "/boot_ch01_interleaved.bin");
    std::vector<uint8_t> ch0_lin, ch1_lin;
    deinterleave_boot_ch01_modea(boot_ch01_modea, total_boot_beats, ch0_lin, ch1_lin);
    boot_ch01_modea.clear(); boot_ch01_modea.shrink_to_fit();
    env.mig0.mem.write_pl_mig_linear(0, ch0_lin.data(), ch0_lin.size());
    env.mig1.mem.write_pl_mig_linear(0, ch1_lin.data(), ch1_lin.size());
    std::printf("[LOAD][Qwen3] CH0=%.2f MB, CH1=%.2f MB, CH2=%.2f MB mmap, EMB=%.2f MB @ 0x%llx\n",
                static_cast<double>(ch0_lin.size()) / 1e6, static_cast<double>(ch1_lin.size()) / 1e6,
                static_cast<double>(ch2_sz) / 1e6, static_cast<double>(emb_len) / 1e6,
                static_cast<unsigned long long>(PS_EMB_BASE));
    ch0_lin.clear(); ch0_lin.shrink_to_fit();
    ch1_lin.clear(); ch1_lin.shrink_to_fit();
  } else {
    uint64_t emb_sz = env.ps_hp.mem.add_mmap_file(PS_EMB_BASE, model_dir + "/embed_tokens_bf16.bin", false);
    uint64_t ch0_sz = env.mig0.mem.add_mmap_file(0, pack_dir + "/ch0_linear.bin", /*pl_mig_swap=*/true);
    uint64_t ch1_sz = env.mig1.mem.add_mmap_file(0, pack_dir + "/ch1_linear.bin", /*pl_mig_swap=*/true);
    auto moe_exp_bias = load_bin_vec<uint8_t>(pack_dir + "/moe_exp_bias_fp32.bin");
    uint32_t moe_bias_beat = static_cast<uint32_t>(json_u64(base_man_str, "moe_bias_ps_base_beat"));
    uint64_t ps_moe_bias_base = PS_CH2_BASE + static_cast<uint64_t>(moe_bias_beat) * 64ULL;
    env.ps_hp.mem.write_bytes(ps_moe_bias_base, moe_exp_bias.data(), moe_exp_bias.size());

    sc_aux_ch0       = load_bin_vec<uint8_t>(pack_dir + "/sc_aux_ch0.bin");
    sc_aux_ch1       = load_bin_vec<uint8_t>(pack_dir + "/sc_aux_ch1.bin");
    sc_aux_ch2_ma    = load_bin_vec<uint8_t>(pack_dir + "/sc_aux_ch2_modea.bin");
    sc_aux_byte_base = static_cast<uint64_t>(json_u64(base_man_str, "sc_aux_base_beat")) * 64ULL;
    std::printf("[LOAD][LFM2.5] CH0=%.3f GB mmap, CH1=%.3f GB mmap, CH2=%.3f GB mmap, EMB=%.1f MB\n",
                static_cast<double>(ch0_sz) / 1e9, static_cast<double>(ch1_sz) / 1e9,
                static_cast<double>(ch2_sz) / 1e9, static_cast<double>(emb_sz) / 1e6);
  }

  auto reset_sc_aux = [&]() {
    if (is_lfm25) {
      env.mig0.mem.write_pl_mig_linear(sc_aux_byte_base, sc_aux_ch0.data(), sc_aux_ch0.size());
      env.mig1.mem.write_pl_mig_linear(sc_aux_byte_base, sc_aux_ch1.data(), sc_aux_ch1.size());
      env.ps_hp.mem.write_bytes(PS_CH2_BASE + sc_aux_byte_base, sc_aux_ch2_ma.data(), sc_aux_ch2_ma.size());
    }
  };

  // Program static CSRs including new #268 CSRs 0x0078 & 0x007C!
  env.csr_write32(csr::CH2_BASE_LO,   static_cast<uint32_t>(PS_CH2_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::CH2_BASE_HI,   static_cast<uint32_t>(PS_CH2_BASE >> 32));
  env.csr_write32(csr::EMB_BASE_LO,   static_cast<uint32_t>(PS_EMB_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::EMB_BASE_HI,   static_cast<uint32_t>(PS_EMB_BASE >> 32));
  env.csr_write32(csr::OCM_BASE_LO,   static_cast<uint32_t>(OCM_SAFE_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::OCM_BASE_HI,   static_cast<uint32_t>(OCM_SAFE_BASE >> 32));
  env.csr_write32(csr::GAMMA_DDR_LO,  static_cast<uint32_t>(PS_GAMMA_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::GAMMA_DDR_HI,  static_cast<uint32_t>(PS_GAMMA_BASE >> 32));
  env.csr_write32(csr::RMS_EPS,       rms_eps);
  env.csr_write32(csr::VOCAB_SIZE,    vocab_size);
  env.csr_write32(csr::LMH_SPLIT_LO,  lmh_splits[0] | (lmh_splits[1] << 16));
  env.csr_write32(csr::LMH_SPLIT_HI,  lmh_splits[2]);
  env.csr_write32(csr::WDT_LIMIT,     250000000U);

  // In 5k mode: explicitly test 0x0078=0 & 0x007C=0 backward-compatible 8K default fallback!
  // In 64k/256k mode: program exact kv_head_stride_beats CSR & verify readback!
  uint32_t csr_stride_val = is_5k ? 0U : kv_head_stride;
  env.csr_write32(CSR_STEP_POS_HI,    0U);
  env.csr_write32(CSR_KV_HEAD_STRIDE, csr_stride_val);
  uint32_t rb_stride = env.csr_read32(CSR_KV_HEAD_STRIDE);
  assert(rb_stride == csr_stride_val && "CSR_KV_HEAD_STRIDE readback mismatch!");
  std::printf("[PASS][CSR_0x007C] programmed=%u readback=%u (%s)\n",
              csr_stride_val, rb_stride, is_5k ? "0=8K hardware fallback" : "explicit long-ctx stride");

  // Stage 1: Real RTL Hub Gamma + QKN Gamma boot load
  {
    std::vector<uint32_t> bwords = boot_desc_words;
    uint16_t gam_start = is_qwen3 ? 1U : 0U;
    uint16_t gam_cnt   = is_qwen3 ? 2U : static_cast<uint16_t>(n_boot_descs);
    if (is_qwen3) {
      bwords[1 * 8 + 5] = static_cast<uint32_t>((PS_GAMMA_BASE - PS_CH2_BASE) >> 6);
      bwords[2 * 8 + 5] = static_cast<uint32_t>((PS_QKN_BASE   - PS_CH2_BASE) >> 6);
    } else {
      bwords[0 * 8 + 5] = static_cast<uint32_t>((PS_GAMMA_BASE - PS_CH2_BASE) >> 6);
      bwords[1 * 8 + 5] = static_cast<uint32_t>((PS_QKN_BASE   - PS_CH2_BASE) >> 6);
    }
    env.write_desc_table(bwords, 0);
    auto r_gam = env.start_and_wait_irq(gam_start, gam_cnt, false, random_stall ? 6000000ULL : 2000000ULL);
    env.print_bw_summary("BOOT_GAMMA_HUB+QKN", r_gam);
    if (!r_gam.ok) {
      std::fprintf(stderr, "[FAIL][GammaLoad] status=0x%08x err=0x%08x\n", r_gam.status, r_gam.err_detail);
      return 1;
    }
  }

  env.write_desc_table(desc_words, 0);

  bool ok = true;
  size_t total_ulp_mm     = 0;
  size_t total_canary_err = 0;
  size_t total_flush_err  = 0;

  // ============================================================================
  // MODE A: Dense 5K Verification (Qwen3-0.6B 28L & LFM2.5-8B 24L)
  // ============================================================================
  if (is_5k) {
    auto exp_dec_5120 = parse_trace_topk(tr_str, "test_decode_flush", 5120);
    auto exp_dec_5127 = parse_trace_topk(tr_str, "test_decode_flush", 5127);
    auto exp_dec_5128 = parse_trace_topk(tr_str, "test_decode_flush", 5128);
    auto exp_prefill  = parse_trace_topk(tr_str, "test_prefill_5k", is_qwen3 ? 5126 : 5120);
    if (exp_prefill.empty()) exp_prefill = parse_trace_topk(tr_str, "test_prefill_5k", -1);
    std::printf("[TRACE] Loaded 5K Golden TopK-16: pos5120=%zu (top1=%u/0x%08x) pos5127=%zu (top1=%u/0x%08x) pos5128=%zu (top1=%u/0x%08x) prefill=%zu (top1=%u/0x%08x)\n",
                exp_dec_5120.size(), exp_dec_5120.empty() ? 0U : exp_dec_5120[0].first, exp_dec_5120.empty() ? 0U : exp_dec_5120[0].second,
                exp_dec_5127.size(), exp_dec_5127.empty() ? 0U : exp_dec_5127[0].first, exp_dec_5127.empty() ? 0U : exp_dec_5127[0].second,
                exp_dec_5128.size(), exp_dec_5128.empty() ? 0U : exp_dec_5128[0].first, exp_dec_5128.empty() ? 0U : exp_dec_5128[0].second,
                exp_prefill.size(),  exp_prefill.empty()  ? 0U : exp_prefill[0].first,  exp_prefill.empty()  ? 0U : exp_prefill[0].second);

    double pos5120_ms = 0.0, pos5120_tok_s = 0.0;
    double prefill_ms = 0.0, prefill_tok_s = 0.0;

    const std::vector<uint32_t> dec_toks = is_qwen3
        ? std::vector<uint32_t>{785, 6722, 315, 9625, 374, 12095, 13, 576, 6722}
        : std::vector<uint32_t>{124894, 9555, 437, 410, 22897, 2276, 5071, 374, 13508};
    const std::vector<uint32_t> pf_toks = is_qwen3
        ? std::vector<uint32_t>{785, 6722, 315, 9625, 374, 12095, 13, 576, 6722, 315, 9625, 374, 12095, 13, 785, 6722}
        : std::vector<uint32_t>{124894, 9555, 437, 410, 22897, 2276, 5071, 374, 13508, 39};
    const uint32_t pf_followup_tok = is_qwen3 ? 315U : 124894U;

    if (run_decode) {
      std::printf("\n--- Test 1: 5K Decode (pos=5120) + Live Page-8 Flush (page=640 @ 5127->5128) ---\n");
      reset_sc_aux();
      std::vector<CanaryEntry> canaries;
      populate_kv_and_canaries(env, kg, /*use_v2_formula=*/false, /*use_sparse_landmarks=*/false,
                               /*dense_n_pages=*/640, {}, {},
                               /*tail_tok_start=*/5112, /*tail_tok_cnt=*/8,
                               {9, 10, 15, 16, 20, 23}, {641, 642, 1023}, {640}, canaries);

      for (uint32_t step = 0; step < 9U; ++step) {
        uint32_t pos = 5120U + step;
        uint32_t kvl = pos + 1U;
        bool check_lmh = (pos == 5120U || pos == 5127U || pos == 5128U);
        uint16_t run_cnt = check_lmh ? static_cast<uint16_t>(n_descs) : static_cast<uint16_t>(n_descs - 3);
        set_step_csr_20b(env, dec_toks[step], pos, kvl, 1U, false);
        auto r = env.start_and_wait_irq(0, run_cnt, false, 100000000ULL);
        char lbl[64];
        std::snprintf(lbl, sizeof(lbl), "5K_DEC_POS%u_ID%u%s", pos, dec_toks[step],
                      (pos == 5127U) ? "_FLUSH640" : ((pos == 5128U) ? "_READ640" : ""));
        env.print_bw_summary(lbl, r);
        if (!r.ok) {
          std::fprintf(stderr, "[FAIL][%s] status=0x%08x err=0x%08x timeout=%d\n",
                       lbl, r.status, r.err_detail, r.timeout ? 1 : 0);
          return 1;
        }
        double ms = static_cast<double>(r.elapsed_ps) * 1e-9;
        if (pos == 5120U) {
          pos5120_ms = ms; pos5120_tok_s = 1000.0 / ms;
          std::printf("[PERF][5K_DECODE_POS5120] %.4f ms -> %.2f tok/s\n", pos5120_ms, pos5120_tok_s);
        }
        if (check_lmh) {
          const auto& exp_ref = (pos == 5120U) ? exp_dec_5120 : ((pos == 5127U) ? exp_dec_5127 : exp_dec_5128);
          std::vector<std::pair<uint32_t, uint32_t>> got_tk;
          size_t mm = verify_ocm_and_topk(env, OCM_SAFE_BASE, lbl, exp_ref, got_tk);
          std::printf("[%s][%s] top1=%u (0x%08x) %.3f ms (%.2f tok/s) mm=%zu\n",
                      (mm == 0) ? "PASS" : "FAIL", lbl, got_tk[0].first, got_tk[0].second,
                      ms, 1000.0 / ms, mm);
          if (mm > 0) { total_ulp_mm += mm; ok = false; }
        }
        if (pos == 5127U) {
          size_t fl_err = verify_live_page_flushed(env, kg, 640U, "POS5127_PAGE640");
          if (fl_err > 0) { total_flush_err += fl_err; ok = false; }
        }
      }

      size_t c_err = verify_canaries(env, PS_CH2_BASE, canaries, "TEST1_DECODE_5120_5128");
      if (c_err > 0) { total_canary_err += c_err; ok = false; }
    }

    if (run_breakdown) {
      std::printf("\n--- Test 2: Per-Op / Per-Layer Breakdown at 5K (pos=5120, kv_len=5121) ---\n");
      set_step_csr_20b(env, dec_toks[0], 5120U, 5121U, 1U, false);
      if (is_qwen3) {
        static const char* L0_NAMES[6] = {
          "OP_EMB_LOOKUP", "L0_RMSNORM_IN", "L0_FA2_ATTN_5K", "L0_GEMM_WO", "L0_RMSNORM_POST", "L0_FUSED_MLP"
        };
        uint64_t l0_body_ps = 0;
        for (uint16_t idx = 0; idx < 6; ++idx) {
          auto r = env.start_and_wait_irq(idx, 1, false, 20000000ULL);
          env.print_bw_summary(L0_NAMES[idx], r);
          if (!r.ok) { std::fprintf(stderr, "[FAIL][Breakdown %s]\n", L0_NAMES[idx]); ok = false; }
          if (idx >= 1) l0_body_ps += r.elapsed_ps;
        }
        auto r_fn  = env.start_and_wait_irq(static_cast<uint16_t>(n_descs - 3), 1, false, 2000000ULL);
        auto r_lmh = env.start_and_wait_irq(static_cast<uint16_t>(n_descs - 2), 1, false, 20000000ULL);
        auto r_ocm = env.start_and_wait_irq(static_cast<uint16_t>(n_descs - 1), 1, false, 2000000ULL);
        env.print_bw_summary("FINAL_RMSNORM", r_fn);
        env.print_bw_summary("LM_HEAD_TOPK16", r_lmh);
        env.print_bw_summary("OCM_FLUSH", r_ocm);
        std::printf("[EST][Qwen3_28L_5K_Body] 1L=%.4f ms -> 28L=%.3f ms\n",
                    static_cast<double>(l0_body_ps) * 1e-9, static_cast<double>(l0_body_ps) * 28e-9);
      } else {
        for (uint16_t idx = 0; idx < static_cast<uint16_t>(n_descs); ++idx) {
          uint32_t w0 = desc_words[idx * 8 + 0];
          uint8_t op  = static_cast<uint8_t>(w0 & 0x1FU);
          uint8_t lay = static_cast<uint8_t>((w0 >> 24) & 0x3FU);
          bool want = (idx == 0) || (lay == 0) || (lay == 2) || (lay == 3) || (idx >= n_descs - 3);
          if (!want) continue;
          auto r = env.start_and_wait_irq(idx, 1, false, 40000000ULL);
          char tag[64];
          std::snprintf(tag, sizeof(tag), "5K_D%03u_L%02u_%s", idx, lay, opcode_name(op));
          env.print_bw_summary(tag, r);
          if (!r.ok) { std::fprintf(stderr, "[FAIL][Breakdown %s]\n", tag); ok = false; }
        }
      }
    }

    if (run_prefill) {
      const uint8_t  m_pf     = static_cast<uint8_t>(pf_toks.size());
      const uint32_t pf_pos0  = 5110U;
      const uint32_t pf_kvl   = pf_pos0 + m_pf;
      const uint32_t next_pos = pf_kvl;
      std::printf("\n--- Test 3: 5K Prefill M=%u (pos=%u..%u, kv_len=%u) + Decode pos=%u ---\n",
                  m_pf, pf_pos0, pf_kvl - 1U, pf_kvl, next_pos);

      reset_sc_aux();
      std::vector<CanaryEntry> pf_canaries;
      populate_kv_and_canaries(env, kg, /*use_v2_formula=*/false, /*use_sparse_landmarks=*/false,
                               /*dense_n_pages=*/638, {}, {},
                               /*tail_tok_start=*/5104, /*tail_tok_cnt=*/6,
                               {7, 8, 10, 12, 14, 15}, {640, 641, 1023}, {638, 639}, pf_canaries);

      size_t row_bytes = static_cast<size_t>(h_dim) * 2ULL;
      std::vector<uint8_t> pf_embs(pf_toks.size() * row_bytes);
      for (size_t r = 0; r < pf_toks.size(); ++r) {
        env.ps_hp.mem.read_bytes(PS_EMB_BASE + static_cast<uint64_t>(pf_toks[r]) * row_bytes,
                                 pf_embs.data() + r * row_bytes, row_bytes);
      }
      env.ps_hp.mem.write_bytes(PS_PREFILL_EMB_BASE, pf_embs.data(), pf_embs.size());

      std::vector<uint32_t> d0_patch(desc_words.begin(), desc_words.begin() + 8);
      d0_patch[6] = static_cast<uint32_t>(m_pf) * static_cast<uint32_t>((h_dim * 2U) / 16U);
      env.write_desc_table(d0_patch, 0);
      env.csr_write32(csr::EMB_BASE_LO, static_cast<uint32_t>(PS_PREFILL_EMB_BASE & 0xFFFFFFFFULL));
      env.csr_write32(csr::EMB_BASE_HI, static_cast<uint32_t>(PS_PREFILL_EMB_BASE >> 32));
      set_step_csr_20b(env, 0U, pf_pos0, pf_kvl, m_pf, true);

      auto r_pf = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs - 3), true, 250000000ULL);
      char pflbl[64];
      std::snprintf(pflbl, sizeof(pflbl), "5K_PREFILL_M%u_POS%u_%u", m_pf, pf_pos0, pf_kvl - 1U);
      env.print_bw_summary(pflbl, r_pf);

      std::vector<uint32_t> d0_orig(desc_words.begin(), desc_words.begin() + 8);
      env.write_desc_table(d0_orig, 0);
      env.csr_write32(csr::EMB_BASE_LO, static_cast<uint32_t>(PS_EMB_BASE & 0xFFFFFFFFULL));
      env.csr_write32(csr::EMB_BASE_HI, static_cast<uint32_t>(PS_EMB_BASE >> 32));

      if (!r_pf.ok) {
        std::fprintf(stderr, "[FAIL][%s] status=0x%08x err=0x%08x timeout=%d\n",
                     pflbl, r_pf.status, r_pf.err_detail, r_pf.timeout ? 1 : 0);
        ok = false;
      } else {
        prefill_ms = static_cast<double>(r_pf.elapsed_ps) * 1e-9;
        prefill_tok_s = (static_cast<double>(m_pf) * 1000.0) / prefill_ms;
        std::printf("[PERF][%s] %.4f ms -> %.2f tok/s (%.3f ms/tok)\n",
                    pflbl, prefill_ms, prefill_tok_s, prefill_ms / static_cast<double>(m_pf));

        size_t fl638 = verify_live_page_flushed(env, kg, 638U, "PREFILL_PAGE638");
        size_t fl639 = verify_live_page_flushed(env, kg, 639U, "PREFILL_PAGE639");
        if (fl638 + fl639 > 0) { total_flush_err += (fl638 + fl639); ok = false; }

        set_step_csr_20b(env, pf_followup_tok, next_pos, next_pos + 1U, 1U, false);
        auto r_dec = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs), false, 100000000ULL);
        char dlbl[64];
        std::snprintf(dlbl, sizeof(dlbl), "5K_PREFILL_PLUS_DEC_POS%u", next_pos);
        env.print_bw_summary(dlbl, r_dec);
        if (!r_dec.ok) {
          std::fprintf(stderr, "[FAIL][%s] status=0x%08x err=0x%08x\n", dlbl, r_dec.status, r_dec.err_detail);
          ok = false;
        } else {
          std::vector<std::pair<uint32_t, uint32_t>> got_pf_tk;
          size_t mm = verify_ocm_and_topk(env, OCM_SAFE_BASE, dlbl, exp_prefill, got_pf_tk);
          std::printf("[%s][%s_0ULP_VS_SEQ_GOLDEN] top1=%u (0x%08x) mm=%zu\n",
                      (mm == 0) ? "PASS" : "FAIL", dlbl, got_pf_tk[0].first, got_pf_tk[0].second, mm);
          if (mm > 0) { total_ulp_mm += mm; ok = false; }
        }

        size_t c_err = verify_canaries(env, PS_CH2_BASE, pf_canaries, "TEST3_PREFILL_5K");
        if (c_err > 0) { total_canary_err += c_err; ok = false; }
      }
    }

    (void)rtl_seq_check;
    env.print_ddr_physics_summary(mode.c_str());
    uint64_t axi_errs = env.total_axi_errors();
    bool final_pass = ok && (total_ulp_mm == 0) && (total_canary_err == 0) &&
                      (total_flush_err == 0) && (axi_errs == 0);
    std::printf("\n====================================================================\n");
    std::printf("[%s][5K_CTX_SIGNOFF:%s]\n", final_pass ? "PASS" : "FAIL", is_qwen3 ? "QWEN3_28L" : "LFM25_24L");
    std::printf("  5K Decode (pos=5120) : %.4f ms -> %.2f tok/s\n", pos5120_ms, pos5120_tok_s);
    std::printf("  5K Prefill           : %.4f ms -> %.2f tok/s\n", prefill_ms, prefill_tok_s);
    std::printf("  0-ULP Mismatches     : %zu\n", total_ulp_mm);
    std::printf("  Canary Corruptions   : %zu\n", total_canary_err);
    std::printf("  Page-8 Flush Errors  : %zu\n", total_flush_err);
    std::printf("  AXI4 / BL31 Errors   : %llu (bl31=%llu)\n",
                static_cast<unsigned long long>(axi_errs),
                static_cast<unsigned long long>(env.ps_hp.bl31_ocm_violations));
    std::printf("====================================================================\n");
    return final_pass ? 0 : 1;
  }

  // ============================================================================
  // MODE A2: Dense 9K Verification (pos=9007->9008, > 8K ceiling! Uses 64K/256K CSR stride)
  // ============================================================================
  if (is_9k) {
    bool use_v2 = (tr_str.find("mix32_v1") == std::string::npos);
    auto exp_9007 = parse_trace_topk(tr_str, "", 9007);
    auto exp_9008 = parse_trace_topk(tr_str, "", 9008);
    // Read tok_ids from JSON if present, else frozen defaults
    std::vector<uint32_t> tok_9k = is_qwen3 ? std::vector<uint32_t>{785U, 6722U}
                                            : std::vector<uint32_t>{124894U, 9555U};
    if (tr_str.find("\"tok_ids\"") != std::string::npos) {
      auto parsed = json_u32_arr(tr_str, "tok_ids");
      if (parsed.size() >= 2) { tok_9k[0] = parsed[0]; tok_9k[1] = parsed[1]; }
    }
    std::printf("[TRACE] Loaded 9K Golden TopK-16 (formula=%s, toks=[%u,%u]): pos9007=%zu (top1=%u/0x%08x) pos9008=%zu (top1=%u/0x%08x)\n",
                use_v2 ? "mix32_v2_longctx" : "mix32_v1_frozen", tok_9k[0], tok_9k[1],
                exp_9007.size(), exp_9007.empty() ? 0U : exp_9007[0].first, exp_9007.empty() ? 0U : exp_9007[0].second,
                exp_9008.size(), exp_9008.empty() ? 0U : exp_9008[0].first, exp_9008.empty() ? 0U : exp_9008[0].second);

    reset_sc_aux();
    std::vector<CanaryEntry> canaries;
    // Dense 1,125 pages (0..1124 = 9000 tokens) + 7 tail slots 9000..9006 (slots 8..14);
    // pos=9007 writes slot 15 & live-flushes page 1125 (> old 8K 1024-page ceiling!);
    // pos=9008 writes slot 16 & reads back live page 1125!
    // Canaries: unused tail slots {0,1,7,17,23,31} (including head h+1 tail ring @ stride=327936/655616!),
    // unused pages {1126,1127,max_page-1}, cross-layer gaps, and post-last-layer guard!
    uint32_t max_pg_canary = is_qwen3 ? 8191U : 32767U;
    populate_kv_and_canaries(env, kg, /*use_v2_formula=*/use_v2, /*use_sparse_landmarks=*/false,
                             /*dense_n_pages=*/1125U, {}, {},
                             /*tail_tok_start=*/9000U, /*tail_tok_cnt=*/7U,
                             {0, 1, 7, 17, 23, 31}, {1126U, 1127U, max_pg_canary}, {1125U}, canaries);

    double ms_9007 = 0.0, ms_9008 = 0.0;
    const uint32_t pos_9k[2] = {9007U, 9008U};
    for (int st = 0; st < 2; ++st) {
      uint32_t pos = pos_9k[st];
      uint32_t kvl = pos + 1U;
      set_step_csr_20b(env, tok_9k[st], pos, kvl, 1U, false);
      auto r = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs), false, 150000000ULL);
      char lbl[64];
      std::snprintf(lbl, sizeof(lbl), "9K_%s_POS%u_ID%u%s", is_qwen3 ? "QWEN3" : "LFM25", pos, tok_9k[st],
                    (st == 0) ? "_FLUSH1125" : "_READ1125");
      env.print_bw_summary(lbl, r);
      if (!r.ok) {
        std::fprintf(stderr, "[FAIL][%s] status=0x%08x err=0x%08x timeout=%d\n",
                     lbl, r.status, r.err_detail, r.timeout ? 1 : 0);
        return 1;
      }
      double ms = static_cast<double>(r.elapsed_ps) * 1e-9;
      if (st == 0) ms_9007 = ms; else ms_9008 = ms;
      std::vector<std::pair<uint32_t, uint32_t>> got_tk;
      size_t mm = verify_ocm_and_topk(env, OCM_SAFE_BASE, lbl, (st == 0) ? exp_9007 : exp_9008, got_tk);
      std::printf("[%s][%s] top1=%u (0x%08x) %.3f ms (%.2f tok/s) mm=%zu\n",
                  (mm == 0) ? "PASS" : "FAIL", lbl, got_tk[0].first, got_tk[0].second, ms, 1000.0 / ms, mm);
      if (mm > 0) { total_ulp_mm += mm; ok = false; }
      if (st == 0) {
        size_t fl = verify_live_page_flushed(env, kg, 1125U, "POS9007_PAGE1125");
        if (fl > 0) { total_flush_err += fl; ok = false; }
      }
    }

    size_t c_err = verify_canaries(env, PS_CH2_BASE, canaries, is_qwen3 ? "QWEN3_9K_64KSTRIDE" : "LFM25_9K_256KSTRIDE");
    if (c_err > 0) { total_canary_err += c_err; ok = false; }

    env.print_ddr_physics_summary(mode.c_str());
    uint64_t axi_errs = env.total_axi_errors();
    bool final_pass = ok && (total_ulp_mm == 0) && (total_canary_err == 0) &&
                      (total_flush_err == 0) && (axi_errs == 0);
    std::printf("\n====================================================================\n");
    std::printf("[%s][9K_CTX_SIGNOFF:%s] CSR_0x007C=%u | pos9007=%.3f ms (%.2f tok/s) | pos9008=%.3f ms (%.2f tok/s)\n",
                final_pass ? "PASS" : "FAIL", is_qwen3 ? "QWEN3_28L_64KSTRIDE" : "LFM25_24L_256KSTRIDE",
                kv_head_stride, ms_9007, 1000.0 / ms_9007, ms_9008, 1000.0 / ms_9008);
    std::printf("  0-ULP=%zu | CanaryErr=%zu | FlushErr=%zu | AXI/BL31=%llu\n",
                total_ulp_mm, total_canary_err, total_flush_err, static_cast<unsigned long long>(axi_errs));
    std::printf("====================================================================\n");
    return final_pass ? 0 : 1;
  }

  // ============================================================================
  // MODE B: Real 28L Qwen3-0.6B 64K Rollover (pos=65,535 -> 65,536, stride=327,936)
  // ============================================================================
  if (is_64k) {
    auto exp_65535 = parse_trace_topk(tr_str, "test_64k_rollover", 65535);
    auto exp_65536 = parse_trace_topk(tr_str, "test_64k_rollover", 65536);
    std::printf("[TRACE] Loaded 64K Golden TopK-16: pos65535=%zu (top1=%u/0x%08x) pos65536=%zu (top1=%u/0x%08x)\n",
                exp_65535.size(), exp_65535.empty() ? 0U : exp_65535[0].first, exp_65535.empty() ? 0U : exp_65535[0].second,
                exp_65536.size(), exp_65536.empty() ? 0U : exp_65536[0].first, exp_65536.empty() ? 0U : exp_65536[0].second);

    std::vector<uint32_t> lm64k = {0, 1, 511, 512, 639, 640, 1023, 1024, 4095, 4096, 8189, 8190};
    std::vector<CanaryEntry> canaries;
    // Active tail slots: 24..30 pre-pop (65528..65534), 31 written @ 65535, 0 written @ 65536 -> slots 1..23 canaries!
    // Page 8191 is the VERY LAST page of 64K (beats 327896..327935, right before head h+1 tail ring @ 327936!)
    populate_kv_and_canaries(env, kg, /*use_v2_formula=*/true, /*use_sparse_landmarks=*/true, 0, lm64k, {},
                             /*tail_tok_start=*/65528U, /*tail_tok_cnt=*/7U,
                             {1, 2, 8, 15, 16, 23}, {}, {8191U}, canaries);

    double ms_65535 = 0.0, ms_65536 = 0.0;
    const uint32_t step_pos[2] = {65535U, 65536U};
    const uint32_t step_tok[2] = {785U, 6722U};
    for (int st = 0; st < 2; ++st) {
      uint32_t pos = step_pos[st];
      uint32_t kvl = pos + 1U;
      set_step_csr_20b(env, step_tok[st], pos, kvl, 1U, false);
      auto r = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs), false, 200000000ULL);
      char lbl[64];
      std::snprintf(lbl, sizeof(lbl), "64K_QWEN3_POS%u_ID%u%s", pos, step_tok[st],
                    (pos == 65535U) ? "_FLUSH8191" : "_ROLLOVER_READ8191");
      env.print_bw_summary(lbl, r);
      if (!r.ok) {
        std::fprintf(stderr, "[FAIL][%s] status=0x%08x err=0x%08x timeout=%d\n",
                     lbl, r.status, r.err_detail, r.timeout ? 1 : 0);
        return 1;
      }
      double ms = static_cast<double>(r.elapsed_ps) * 1e-9;
      if (st == 0) ms_65535 = ms; else ms_65536 = ms;
      std::vector<std::pair<uint32_t, uint32_t>> got_tk;
      size_t mm = verify_ocm_and_topk(env, OCM_SAFE_BASE, lbl, (st == 0) ? exp_65535 : exp_65536, got_tk);
      std::printf("[%s][%s] top1=%u (0x%08x) %.3f ms (%.2f tok/s) mm=%zu\n",
                  (mm == 0) ? "PASS" : "FAIL", lbl, got_tk[0].first, got_tk[0].second, ms, 1000.0 / ms, mm);
      if (mm > 0) { total_ulp_mm += mm; ok = false; }
      if (pos == 65535U) {
        size_t fl = verify_live_page_flushed(env, kg, 8191U, "POS65535_PAGE8191");
        if (fl > 0) { total_flush_err += fl; ok = false; }
      }
    }

    size_t c_err = verify_canaries(env, PS_CH2_BASE, canaries, "QWEN3_64K_ROLLOVER");
    if (c_err > 0) { total_canary_err += c_err; ok = false; }

    env.print_ddr_physics_summary(mode.c_str());
    uint64_t axi_errs = env.total_axi_errors();
    bool final_pass = ok && (total_ulp_mm == 0) && (total_canary_err == 0) &&
                      (total_flush_err == 0) && (axi_errs == 0);
    std::printf("\n====================================================================\n");
    std::printf("[%s][64K_CTX_SIGNOFF:QWEN3_28L] pos65535=%.3f ms (%.2f tok/s), pos65536=%.3f ms (%.2f tok/s)\n",
                final_pass ? "PASS" : "FAIL", ms_65535, 1000.0 / ms_65535, ms_65536, 1000.0 / ms_65536);
    std::printf("  0-ULP=%zu | CanaryErr=%zu | FlushErr=%zu | AXI/BL31=%llu\n",
                total_ulp_mm, total_canary_err, total_flush_err, static_cast<unsigned long long>(axi_errs));
    std::printf("====================================================================\n");
    return final_pass ? 0 : 1;
  }

  // ============================================================================
  // MODE C: Real 24L LFM2.5-8B 256K (ShortConv 65536 non-reset + 262135->262136)
  // ============================================================================
  {
    auto exp_sc_65535  = parse_trace_topk(tr_str, "test_shortconv_65536", 65535);
    auto exp_sc_65536  = parse_trace_topk(tr_str, "test_shortconv_65536", 65536);
    auto exp_256k_2135 = parse_trace_topk(tr_str, "test_256k_flush", 262135);
    auto exp_256k_2136 = parse_trace_topk(tr_str, "test_256k_flush", 262136);
    std::printf("[TRACE] Loaded 256K Golden TopK-16: sc65535=%zu sc65536=%zu p262135=%zu p262136=%zu\n",
                exp_sc_65535.size(), exp_sc_65536.size(), exp_256k_2135.size(), exp_256k_2136.size());

    // Subtest A: ShortConv pos=65,535 -> 65,536 non-reset + 16b->20b rollover
    std::printf("\n--- Subtest A: LFM2.5 24L ShortConv Non-Reset & 64K Rollover (pos=65535->65536) ---\n");
    reset_sc_aux();
    std::vector<uint32_t> lm_sc = {0, 1, 511, 512, 1023, 1024, 4095, 4096, 8190};
    std::vector<CanaryEntry> can_sc;
    populate_kv_and_canaries(env, kg, /*use_v2_formula=*/true, /*use_sparse_landmarks=*/true, 0, lm_sc, {},
                             /*tail_tok_start=*/65528U, /*tail_tok_cnt=*/7U,
                             {1, 2, 8, 15, 16, 23}, {8192, 32767}, {8191U}, can_sc);
    {
      const uint32_t sc_pos[2] = {65535U, 65536U};
      const uint32_t sc_tok[2] = {124894U, 9555U};
      for (int st = 0; st < 2; ++st) {
        set_step_csr_20b(env, sc_tok[st], sc_pos[st], sc_pos[st] + 1U, 1U, false);
        auto r = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs), false, 200000000ULL);
        char lbl[64];
        std::snprintf(lbl, sizeof(lbl), "LFM25_SC64K_POS%u", sc_pos[st]);
        env.print_bw_summary(lbl, r);
        if (!r.ok) {
          std::fprintf(stderr, "[FAIL][%s] status=0x%08x err=0x%08x\n", lbl, r.status, r.err_detail);
          return 1;
        }
        std::vector<std::pair<uint32_t, uint32_t>> got_tk;
        size_t mm = verify_ocm_and_topk(env, OCM_SAFE_BASE, lbl, (st == 0) ? exp_sc_65535 : exp_sc_65536, got_tk);
        if (mm > 0) { total_ulp_mm += mm; ok = false; }
        if (st == 0) {
          size_t fl = verify_live_page_flushed(env, kg, 8191U, "LFM25_POS65535_PAGE8191");
          if (fl > 0) { total_flush_err += fl; ok = false; }
        }
      }
      size_t c_err = verify_canaries(env, PS_CH2_BASE, can_sc, "LFM25_SC64K");
      if (c_err > 0) { total_canary_err += c_err; ok = false; }
    }

    if (sc64k_only) {
      env.print_ddr_physics_summary(mode.c_str());
    uint64_t axi_errs = env.total_axi_errors();
      bool final_pass = ok && (total_ulp_mm == 0) && (total_canary_err == 0) &&
                        (total_flush_err == 0) && (axi_errs == 0);
      std::printf("\n====================================================================\n");
      std::printf("[%s][SC64K_SIGNOFF:LFM25_24L] ShortConv pos=65535->65536 non-reset verified!\n",
                  final_pass ? "PASS" : "FAIL");
      std::printf("  0-ULP=%zu | CanaryErr=%zu | FlushErr=%zu | AXI/BL31=%llu\n",
                  total_ulp_mm, total_canary_err, total_flush_err, static_cast<unsigned long long>(axi_errs));
      std::printf("====================================================================\n");
      return final_pass ? 0 : 1;
    }

    // Subtest B: LFM2.5 256K Live Page-32766 Flush & Readback (pos=262,135 -> 262,136)
    std::printf("\n--- Subtest B: LFM2.5 24L 256K Live Page-32766 Flush & Readback (pos=262135->262136) ---\n");
    reset_sc_aux();
    std::vector<uint32_t> lm_256k = {0, 1, 511, 512, 1023, 1024, 8191, 8192, 16383, 16384, 32764, 32765};
    std::vector<uint32_t> clear_prev = {4095, 4096, 8190, 8191, 8192, 32767};
    std::vector<CanaryEntry> can_256k;
    // tok_pos=262128..262134 -> slots 16..22; pos=262135 writes slot 23 & flushes page 32766;
    // pos=262136 writes slot 24 & reads page 32766! So slots 0..15 & 25..31 are canaries!
    // Page 32767 is the very last page of 256K (right before head h+1 @ 655616) -> canary!
    populate_kv_and_canaries(env, kg, /*use_v2_formula=*/true, /*use_sparse_landmarks=*/true, 0, lm_256k, clear_prev,
                             /*tail_tok_start=*/262128U, /*tail_tok_cnt=*/7U,
                             {0, 1, 7, 8, 15, 25, 31}, {32767U}, {32766U}, can_256k);

    double ms_2135 = 0.0, ms_2136 = 0.0;
    const uint32_t hi_pos[2] = {262135U, 262136U};
    const uint32_t hi_tok[2] = {124894U, 9555U};
    for (int st = 0; st < 2; ++st) {
      set_step_csr_20b(env, hi_tok[st], hi_pos[st], hi_pos[st] + 1U, 1U, false);
      auto r = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs), false, 200000000ULL);
      char lbl[64];
      std::snprintf(lbl, sizeof(lbl), "LFM25_256K_POS%u%s", hi_pos[st],
                    (st == 0) ? "_FLUSH32766" : "_READ32766");
      env.print_bw_summary(lbl, r);
      if (!r.ok) {
        std::fprintf(stderr, "[FAIL][%s] status=0x%08x err=0x%08x\n", lbl, r.status, r.err_detail);
        return 1;
      }
      double ms = static_cast<double>(r.elapsed_ps) * 1e-9;
      if (st == 0) ms_2135 = ms; else ms_2136 = ms;
      std::vector<std::pair<uint32_t, uint32_t>> got_tk;
      size_t mm = verify_ocm_and_topk(env, OCM_SAFE_BASE, lbl, (st == 0) ? exp_256k_2135 : exp_256k_2136, got_tk);
      std::printf("[%s][%s] top1=%u (0x%08x) %.3f ms (%.2f tok/s) mm=%zu\n",
                  (mm == 0) ? "PASS" : "FAIL", lbl, got_tk[0].first, got_tk[0].second, ms, 1000.0 / ms, mm);
      if (mm > 0) { total_ulp_mm += mm; ok = false; }
      if (st == 0) {
        size_t fl = verify_live_page_flushed(env, kg, 32766U, "POS262135_PAGE32766");
        if (fl > 0) { total_flush_err += fl; ok = false; }
      }
    }
    size_t c_err = verify_canaries(env, PS_CH2_BASE, can_256k, "LFM25_256K_FLUSH");
    if (c_err > 0) { total_canary_err += c_err; ok = false; }

    env.print_ddr_physics_summary(mode.c_str());
    uint64_t axi_errs = env.total_axi_errors();
    bool final_pass = ok && (total_ulp_mm == 0) && (total_canary_err == 0) &&
                      (total_flush_err == 0) && (axi_errs == 0);
    std::printf("\n====================================================================\n");
    std::printf("[%s][256K_CTX_SIGNOFF:LFM25_24L] pos262135=%.3f ms (%.2f tok/s), pos262136=%.3f ms (%.2f tok/s)\n",
                final_pass ? "PASS" : "FAIL", ms_2135, 1000.0 / ms_2135, ms_2136, 1000.0 / ms_2136);
    std::printf("  0-ULP=%zu | CanaryErr=%zu | FlushErr=%zu | AXI/BL31=%llu\n",
                total_ulp_mm, total_canary_err, total_flush_err, static_cast<unsigned long long>(axi_errs));
    std::printf("====================================================================\n");
    return final_pass ? 0 : 1;
  }
}
