#include "airtllm_3ch_top_env.hpp"
#include <regex>

using namespace airtllm_sim;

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

static std::vector<std::pair<uint32_t, uint32_t>> parse_single_topk_key(
    const std::string& s, const std::string& key) {
  std::vector<std::pair<uint32_t, uint32_t>> out;
  size_t p = s.find("\"" + key + "\"");
  if (p == std::string::npos) return out;
  size_t lb = s.find('[', p);
  if (lb == std::string::npos) return out;
  std::string sub = s.substr(lb, std::min<size_t>(s.size() - lb, 2048));
  std::regex re(R"(\[\s*(\d+)\s*,\s*(\d+)\s*\])");
  for (auto it = std::sregex_iterator(sub.begin(), sub.end(), re);
       it != std::sregex_iterator() && out.size() < 16; ++it) {
    out.push_back({static_cast<uint32_t>(std::stoul((*it)[1].str())),
                   static_cast<uint32_t>(std::stoul((*it)[2].str()))});
  }
  return out;
}

static std::vector<std::vector<std::pair<uint32_t, uint32_t>>> parse_gen_steps_topks(const std::string& s) {
  std::vector<std::vector<std::pair<uint32_t, uint32_t>>> all;
  size_t gs_pos = s.find("\"gen_steps\"");
  if (gs_pos == std::string::npos) return all;
  std::regex re(R"(\[\s*(\d+)\s*,\s*(\d+)\s*\])");
  size_t search_pos = gs_pos;
  while (true) {
    size_t gp = s.find("\"global_topk\"", search_pos);
    if (gp == std::string::npos) break;
    size_t lb = s.find('[', gp);
    if (lb == std::string::npos) break;
    std::string sub = s.substr(lb, std::min<size_t>(s.size() - lb, 2048));
    std::vector<std::pair<uint32_t, uint32_t>> step_tk;
    for (auto it = std::sregex_iterator(sub.begin(), sub.end(), re);
         it != std::sregex_iterator() && step_tk.size() < 16; ++it) {
      step_tk.push_back({static_cast<uint32_t>(std::stoul((*it)[1].str())),
                         static_cast<uint32_t>(std::stoul((*it)[2].str()))});
    }
    if (!step_tk.empty()) all.push_back(std::move(step_tk));
    search_pos = lb + 1;
  }
  return all;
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

static std::vector<uint8_t> read_file_prefix(const std::string& path, size_t nbytes) {
  std::ifstream f(path, std::ios::binary);
  if (!f.is_open()) {
    std::fprintf(stderr, "[ERROR] Cannot open binary file: %s\n", path.c_str());
    std::exit(2);
  }
  std::vector<uint8_t> buf(nbytes, 0);
  f.read(reinterpret_cast<char*>(buf.data()), static_cast<std::streamsize>(nbytes));
  return buf;
}

// ============================================================================
// Wave 5 Real 24-Layer LFM2.5-8B-A1B Full-Chip Verilator Verification & Perf
// - Zero-copy mmap of all 5.1+ GB real transcoded weights (ch0/ch1/ch2_modea)
//   + 500 MiB real HF BF16 embed_tokens_bf16.bin (< 300 MB RSS, 0 swap!)
// - Stage 1: Real RTL Scheme-A Cold Boot sample + bit-exact MIG0/MIG1 verify +
//            Real RTL Hub Gamma (49 x 2048 BF16) & QKN Gamma (6 Attn layers) load
// - Stage 2: 10-tok Prompt ("Why are FPGAs fast for AI?") + N-tok Autoregressive
//            Generation (default 8) through ALL 24 REAL layers:
//            18x ShortConv k=3 (H=2048, 768:768:512) + 6x Full-Attn (GQA=4 D=64
//            rope_theta=5e6 QKN) + 2x Dense MLP (F=7168) + 22x 32-Exp Top-4 MoE
//            (F=1792 5:5:4 + per-layer exp_bias) + 128K W_INT8 LM_HEAD + OCM_FLUSH
//            -> 0-ULP TopK-16 verification at pos=0 AND EVERY generated token!
// - Stage 3: Prefill M=9 + Decode pos=9 -> 0-ULP equivalence vs sequential decode,
//            Prefill M=10 full prompt TTFT, Full 24L decode pos=14/272/4096 tok/s,
//            and per-layer/per-operator breakdown!
// ============================================================================
int main(int argc, char** argv) {
  std::setvbuf(stdout, nullptr, _IOLBF, 0);
  std::setvbuf(stderr, nullptr, _IOLBF, 0);
  Verilated::commandArgs(argc, argv);

  std::string pack_dir      = "./packed_lfm25_24l_real";
  std::string model_dir     = "./models/LFM2.5-8B-A1B";
  std::string trace_json    = "./vectors/vec_lfm25_24l_real/trace_summary.json";
  std::string dump_gen_json = "";
  double      ps_gbps       = 13.0;
  double      clk_hp_mhz    = 250.0;
  bool        random_stall  = false;
  uint32_t    boot_beats    = 16384; // 1 MiB Scheme-A RTL sample (512 KiB CH0 + 512 KiB CH1)
  uint32_t    gen_tokens    = 8;
  bool        run_gen       = true;
  bool        verify_pos0   = true;
  bool        run_prefill   = true;
  bool        run_perf      = true;
  bool        run_breakdown = true;
  bool        trace_descs   = false; // Step 1 descriptor at a time on pos=0 for debug
  bool        trace_prefill = false; // Step 1 descriptor at a time on Prefill M=9 for debug

  for (int i = 1; i < argc; ++i) {
    std::string a = argv[i];
    if (a == "--pack-dir" && i + 1 < argc) pack_dir = argv[++i];
    else if (a == "--model-dir" && i + 1 < argc) model_dir = argv[++i];
    else if (a == "--trace-json" && i + 1 < argc) trace_json = argv[++i];
    else if (a == "--dump-gen-json" && i + 1 < argc) dump_gen_json = argv[++i];
    else if (a == "--ps-gbps" && i + 1 < argc) ps_gbps = std::stod(argv[++i]);
    else if (a == "--clk-hp" && i + 1 < argc) clk_hp_mhz = std::stod(argv[++i]);
    else if (a == "--random-stall") random_stall = true;
    else if (a == "--boot-beats" && i + 1 < argc) boot_beats = static_cast<uint32_t>(std::stoul(argv[++i]));
    else if (a == "--gen-tokens" && i + 1 < argc) gen_tokens = static_cast<uint32_t>(std::stoul(argv[++i]));
    else if (a == "--skip-gen") run_gen = false;
    else if (a == "--no-pos0") verify_pos0 = false;
    else if (a == "--no-prefill") run_prefill = false;
    else if (a == "--no-perf") run_perf = false;
    else if (a == "--no-breakdown") run_breakdown = false;
    else if (a == "--trace-descs") trace_descs = true;
    else if (a == "--trace-prefill") trace_prefill = true;
  }

  uint64_t hp_period_ps = Airtllm3ChTopEnv::hp_mhz_to_period_ps(clk_hp_mhz);
  std::printf("====================================================================\n");
  std::printf("  airtllm_v3 Wave 5 Real 24L LFM2.5-8B-A1B Full-Chip Signoff & Perf\n");
  std::printf("  pack_dir  : %s\n", pack_dir.c_str());
  std::printf("  model_dir : %s\n", model_dir.c_str());
  std::printf("  trace_json: %s\n", trace_json.c_str());
  std::printf("  clk_hp    : %.2f MHz (%llu ps) | random_stall=%d\n",
              1.0e6 / static_cast<double>(hp_period_ps), static_cast<unsigned long long>(hp_period_ps),
              random_stall ? 1 : 0);
  std::printf("  PS 4xHP   : %.2f GB/s (realistic F002 3-ch DDR4 model, CH2_BASE=0x08_0000_0000)\n", ps_gbps);
  std::printf("====================================================================\n");

  // Parse pack_manifest.json & trace_summary.json
  std::string man_str = read_text_file(pack_dir + "/pack_manifest.json", true);
  uint32_t h_dim            = static_cast<uint32_t>(json_u64(man_str, "hidden_size"));
  uint32_t vocab_size       = static_cast<uint32_t>(json_u64(man_str, "vocab_size"));
  uint32_t rms_eps_u32      = json_hex_u32(man_str, "rms_eps_fp32_hex", 0x3727C5ACU);
  auto     lmh_splits       = json_u32_arr(man_str, "lmh_splits");
  uint32_t sc_aux_base_beat = static_cast<uint32_t>(json_u64(man_str, "sc_aux_base_beat"));
  uint32_t moe_bias_beat    = static_cast<uint32_t>(json_u64(man_str, "moe_bias_ps_base_beat"));
  uint64_t full_boot_beats  = json_u64(man_str, "full_boot_ch01_linear_beats");
  uint32_t sample_max_beats = static_cast<uint32_t>(json_u64(man_str, "boot_sample_linear_beats", false, 65536));

  std::string tr_str = read_text_file(trace_json, false);
  std::vector<uint32_t> prompt_ids = {124894, 9555, 437, 410, 22897, 2276, 5071, 374, 13508, 39};
  std::vector<std::pair<uint32_t, uint32_t>> exp_pos0_tk;
  std::vector<std::vector<std::pair<uint32_t, uint32_t>>> exp_gen_tk;
  if (!tr_str.empty()) {
    prompt_ids  = json_u32_arr(tr_str, "prompt_ids");
    exp_pos0_tk = parse_single_topk_key(tr_str, "pos0_global_topk");
    exp_gen_tk  = parse_gen_steps_topks(tr_str);
    std::printf("[TRACE] Loaded golden trace: prompt_len=%zu pos0_topk=%zu gen_steps=%zu\n",
                prompt_ids.size(), exp_pos0_tk.size(), exp_gen_tk.size());
  } else {
    std::printf("[WARN] trace_summary.json not found at %s (running without golden diff)\n", trace_json.c_str());
  }

  // Load small control/gamma/aux files
  auto gamma_hub       = load_bin_vec<uint8_t>(pack_dir + "/gamma_hub_bf16.bin");
  auto qkn_gamma       = load_bin_vec<uint8_t>(pack_dir + "/qkn_gamma_bf16.bin");
  auto moe_exp_bias    = load_bin_vec<uint8_t>(pack_dir + "/moe_exp_bias_fp32.bin");
  auto sc_aux_ch0      = load_bin_vec<uint8_t>(pack_dir + "/sc_aux_ch0.bin");
  auto sc_aux_ch1      = load_bin_vec<uint8_t>(pack_dir + "/sc_aux_ch1.bin");
  auto sc_aux_ch2_ma   = load_bin_vec<uint8_t>(pack_dir + "/sc_aux_ch2_modea.bin");
  auto desc_words      = load_bin_vec<uint32_t>(pack_dir + "/desc_table.bin");
  auto boot_desc_words = load_bin_vec<uint32_t>(pack_dir + "/boot_desc_table.bin");
  size_t n_descs       = desc_words.size() / 8;
  size_t n_boot_descs  = boot_desc_words.size() / 8;

  // Legal ZynqMP PS8 40-bit Memory Map (ALL inside DDR_HIGH [0x08_0000_0000, 0x10_0000_0000) + Safe OCM!)
  const uint64_t PS_CH2_BASE         = 0x0800000000ULL; // ZynqMP DDR_HIGH: CH2 weights + SC_AUX + KV + MoE bias @ +0xFC00_0000
  const uint64_t PS_MOE_BIAS_BASE    = PS_CH2_BASE + static_cast<uint64_t>(moe_bias_beat) * 64ULL; // 0x08_FC00_0000 (2,816 B)
  const uint64_t OCM_SAFE_BASE       = 0x00FFFC0000ULL; // Safe OCM (< 0x00_FFFE_A000 BL31 guard)
  const uint64_t PS_BOOT_BASE        = 0x0980000000ULL; // +6 GiB rel CH2_BASE: Scheme-A Mode A boot sample (mmap)
  const uint64_t PS_GAMMA_BASE       = 0x0A00000000ULL; // +8 GiB rel CH2_BASE: Hub gamma (49 x 2048 BF16)
  const uint64_t PS_QKN_BASE         = 0x0A01000000ULL; // +8 GiB + 16 MiB rel CH2_BASE: QKN gamma (6 Attn layers)
  const uint64_t PS_EMB_BASE         = 0x0A10000000ULL; // 40b abs: 500 MiB real HF embed_tokens_bf16.bin (mmap)
  const uint64_t PS_PREFILL_EMB_BASE = 0x0A80000000ULL; // 40b abs: Contiguous packed prompt embeddings for Prefill

  const uint64_t SC_AUX_BYTE_BASE    = static_cast<uint64_t>(sc_aux_base_beat) * 64ULL;

  Airtllm3ChTopEnv env(/*realistic_bw=*/true, /*ps_agg_gbps=*/ps_gbps, hp_period_ps, random_stall);
  env.release_resets();

  // Mount PS-DDR4 zero-copy mmaps (CH2 weights, 500 MiB embeddings, 4 MiB Scheme-A sample)
  uint64_t ch2_sz  = env.ps_hp.mem.add_mmap_file(PS_CH2_BASE,  pack_dir + "/ch2_modea.bin", false);
  uint64_t emb_sz  = env.ps_hp.mem.add_mmap_file(PS_EMB_BASE,  model_dir + "/embed_tokens_bf16.bin", false);
  uint64_t boot_sz = env.ps_hp.mem.add_mmap_file(PS_BOOT_BASE, pack_dir + "/boot_ch01_sample_modea.bin", false);

  env.ps_hp.mem.write_bytes(PS_GAMMA_BASE,    gamma_hub.data(),    gamma_hub.size());
  env.ps_hp.mem.write_bytes(PS_QKN_BASE,      qkn_gamma.data(),    qkn_gamma.size());
  env.ps_hp.mem.write_bytes(PS_MOE_BIAS_BASE, moe_exp_bias.data(), moe_exp_bias.size());

  std::printf("[LOAD] descs=%zu boot_descs=%zu H=%u VOCAB=%u LMH=%u:%u:%u eps=0x%08x\n",
              n_descs, n_boot_descs, h_dim, vocab_size, lmh_splits[0], lmh_splits[1], lmh_splits[2], rms_eps_u32);
  std::printf("[LOAD] PS mmap: ch2_modea=%.3f GB, emb=%.1f MB @ 0x%llx, boot_sample=%.2f MB, moe_bias=%zu B @ 0x%llx\n",
              static_cast<double>(ch2_sz) / 1e9, static_cast<double>(emb_sz) / 1e6,
              static_cast<unsigned long long>(PS_EMB_BASE), static_cast<double>(boot_sz) / 1e6,
              moe_exp_bias.size(), static_cast<unsigned long long>(PS_MOE_BIAS_BASE));

  // Program static CSRs
  env.csr_write32(csr::CH2_BASE_LO,   static_cast<uint32_t>(PS_CH2_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::CH2_BASE_HI,   static_cast<uint32_t>(PS_CH2_BASE >> 32));
  env.csr_write32(csr::EMB_BASE_LO,   static_cast<uint32_t>(PS_EMB_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::EMB_BASE_HI,   static_cast<uint32_t>(PS_EMB_BASE >> 32));
  env.csr_write32(csr::OCM_BASE_LO,   static_cast<uint32_t>(OCM_SAFE_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::OCM_BASE_HI,   static_cast<uint32_t>(OCM_SAFE_BASE >> 32));
  env.csr_write32(csr::GAMMA_DDR_LO,  static_cast<uint32_t>(PS_GAMMA_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::GAMMA_DDR_HI,  static_cast<uint32_t>(PS_GAMMA_BASE >> 32));
  env.csr_write32(csr::RMS_EPS,       rms_eps_u32);
  env.csr_write32(csr::VOCAB_SIZE,    vocab_size);
  env.csr_write32(csr::LMH_SPLIT_LO,  lmh_splits[0] | (lmh_splits[1] << 16));
  env.csr_write32(csr::LMH_SPLIT_HI,  lmh_splits[2]);
  env.csr_write32(csr::WDT_LIMIT,     100000000U); // generous watchdog for 24L + 128K LMH

  bool ok = true;
  size_t total_ulp_mm = 0;

  // ============================================================================
  // Stage 1: Real RTL Scheme-A Cold Boot Sample + Hub Gamma + QKN Gamma Load
  // ============================================================================
  {
    uint32_t sim_boot_beats = std::min(boot_beats, sample_max_beats);
    sim_boot_beats &= ~1U; // even linear beats across CH0/CH1
    Desc256Pack d_boot;
    d_boot.opcode         = 1; // OP_BOOT_WGT_LOAD
    d_boot.ch_mask        = 0x3;
    d_boot.flag_last_desc = true;
    d_boot.base_ch0_beat  = 0;
    d_boot.base_ch1_beat  = 0;
    d_boot.base_ch2_beat  = static_cast<uint32_t>((PS_BOOT_BASE - PS_CH2_BASE) >> 6);
    d_boot.aux_word_lo    = sim_boot_beats;
    d_boot.aux_word_hi    = 0x0003U;
    auto bw = d_boot.pack();
    env.write_desc_table(std::vector<uint32_t>(bw.begin(), bw.end()), 0);
    auto r_boot = env.start_and_wait_irq(0, 1, false, random_stall ? 12000000ULL : 4000000ULL);
    env.print_bw_summary("LFM25_SCHEME_A_BOOT", r_boot);
    if (!r_boot.ok) {
      std::fprintf(stderr, "[FAIL][W5:SchemeA_Boot] status=0x%08x err=0x%08x\n", r_boot.status, r_boot.err_detail);
      return 1;
    }
    double sample_sec = static_cast<double>(r_boot.elapsed_ps) * 1e-12;
    double boot_gbps  = (static_cast<double>(sim_boot_beats) * 64.0) / (sample_sec * 1e9);
    double proj_sec   = (static_cast<double>(full_boot_beats) * 64.0) / (boot_gbps * 1e9);
    std::printf("[INFO][W5:SchemeA_Boot] measured=%u beats (%.2f MB) in %.3f ms -> %.2f GB/s -> full %.3f GB boot = %.4f s\n",
                sim_boot_beats, static_cast<double>(sim_boot_beats) * 64.0 / 1e6,
                sample_sec * 1e3, boot_gbps,
                static_cast<double>(full_boot_beats) * 64.0 / 1e9, proj_sec);

    // Bit-exact check against real ch0_linear.bin & ch1_linear.bin prefixes
    size_t verify_bytes = static_cast<size_t>(sim_boot_beats / 2) * 64;
    auto exp0 = read_file_prefix(pack_dir + "/ch0_linear.bin", verify_bytes);
    auto exp1 = read_file_prefix(pack_dir + "/ch1_linear.bin", verify_bytes);
    std::vector<uint8_t> g0(verify_bytes), g1(verify_bytes);
    env.mig0.mem.read_pl_mig_linear(0, g0.data(), verify_bytes);
    env.mig1.mem.read_pl_mig_linear(0, g1.data(), verify_bytes);
    size_t mm0 = 0, mm1 = 0;
    for (size_t i = 0; i < verify_bytes; ++i) {
      if (g0[i] != exp0[i]) ++mm0;
      if (g1[i] != exp1[i]) ++mm1;
    }
    if (mm0 != 0 || mm1 != 0) {
      std::fprintf(stderr, "[FAIL][W5:SchemeA_Verify] ch0_mm=%zu ch1_mm=%zu\n", mm0, mm1);
      total_ulp_mm += (mm0 + mm1);
      ok = false;
    } else {
      std::printf("[PASS][W5:SchemeA_Verify] %zu B x 2ch bit-exact on MIG0 & MIG1!\n", verify_bytes);
    }

    // Clear dirty boot pages and zero-copy mmap full real 1.71 GB CH0 & CH1 weight arenas (with PL-MIG bank swap!)
    env.mig0.mem.clear_dirty();
    env.mig1.mem.clear_dirty();
    uint64_t ch0_sz = env.mig0.mem.add_mmap_file(0, pack_dir + "/ch0_linear.bin", /*pl_mig_swap=*/true);
    uint64_t ch1_sz = env.mig1.mem.add_mmap_file(0, pack_dir + "/ch1_linear.bin", /*pl_mig_swap=*/true);
    std::printf("[LOAD] PL-MIG zero-copy mmap: CH0=%.3f GB, CH1=%.3f GB (pl_mig_swap=true)\n",
                static_cast<double>(ch0_sz) / 1e9, static_cast<double>(ch1_sz) / 1e9);

    // Run real RTL Hub Gamma + QKN Gamma boot descriptors (beat offsets relative to PS_CH2_BASE!)
    std::vector<uint32_t> bwords = boot_desc_words;
    bwords[0 * 8 + 5] = static_cast<uint32_t>((PS_GAMMA_BASE - PS_CH2_BASE) >> 6);
    bwords[1 * 8 + 5] = static_cast<uint32_t>((PS_QKN_BASE   - PS_CH2_BASE) >> 6);
    env.write_desc_table(bwords, 0);
    auto r_gam = env.start_and_wait_irq(0, static_cast<uint16_t>(n_boot_descs), false, random_stall ? 4000000ULL : 1000000ULL);
    env.print_bw_summary("LFM25_GAMMA_HUB+QKN", r_gam);
    if (!r_gam.ok) {
      std::fprintf(stderr, "[FAIL][W5:GammaLoad] status=0x%08x err=0x%08x\n", r_gam.status, r_gam.err_detail);
      return 1;
    }
  }

  // Helper to reset all 18 ShortConv aux slots (zero state + planar conv_w) cleanly across CH0/1/2
  auto reset_sc_aux = [&]() {
    env.mig0.mem.write_pl_mig_linear(SC_AUX_BYTE_BASE, sc_aux_ch0.data(), sc_aux_ch0.size());
    env.mig1.mem.write_pl_mig_linear(SC_AUX_BYTE_BASE, sc_aux_ch1.data(), sc_aux_ch1.size());
    env.ps_hp.mem.write_bytes(PS_CH2_BASE + SC_AUX_BYTE_BASE, sc_aux_ch2_ma.data(), sc_aux_ch2_ma.size());
  };
  reset_sc_aux();

  // Load 128-descriptor 24L LFM2.5-8B-A1B program into resident DESC_RAM
  env.write_desc_table(desc_words, 0);

  auto verify_ocm_and_topk = [&](const char* label,
                                 const std::vector<std::pair<uint32_t, uint32_t>>& exp_tk,
                                 std::vector<std::pair<uint32_t, uint32_t>>& got_tk_out) -> size_t {
    got_tk_out = env.read_csr_topk16();
    uint32_t ocm_tk_raw[32];
    uint32_t ocm_dbell = 0;
    env.ps_hp.mem.read_bytes(OCM_SAFE_BASE, reinterpret_cast<uint8_t*>(ocm_tk_raw), 128);
    env.ps_hp.mem.read_bytes(OCM_SAFE_BASE + 0x200ULL, reinterpret_cast<uint8_t*>(&ocm_dbell), 4);
    size_t ocm_mm = 0;
    for (int i = 0; i < 16; ++i) {
      if (ocm_tk_raw[i * 2] != got_tk_out[i].first || ocm_tk_raw[i * 2 + 1] != got_tk_out[i].second) ++ocm_mm;
    }
    bool ocm_ok = (ocm_mm == 0) &&
                  ((ocm_dbell == 0xA3030001U) || ((ocm_dbell & 0xFFFFFF00U) == 0xA303DB00U));
    if (!ocm_ok || std::string(label) == "POS0" || std::string(label) == "GEN0") {
      std::printf("[%s][W5:OCM_Sync %s] ocm_mm=%zu/16 dbell=0x%08x bl31_errs=%llu\n",
                  ocm_ok ? "PASS" : "FAIL", label, ocm_mm, ocm_dbell,
                  static_cast<unsigned long long>(env.ps_hp.bl31_ocm_violations));
    }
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
    }
    return mm;
  };

  // ============================================================================
  // Stage 2: 10-Token Prompt + N-Token Autoregressive Generation (ALL 24 REAL LAYERS!)
  // ============================================================================
  std::vector<uint32_t> generated_ids;
  std::vector<std::vector<std::pair<uint32_t, uint32_t>>> rtl_all_tk;
  std::vector<double> rtl_step_ms;
  if (run_gen) {
    std::printf("\n--- Stage 2: Real 24L LFM2.5-8B-A1B 10-Tok Prompt + %u-Tok Generation ---\n", gen_tokens);
    // 2A. Prompt steps 0 .. prompt_ids.size()-2
    for (size_t step = 0; step + 1 < prompt_ids.size(); ++step) {
      env.set_step_csr(prompt_ids[step], static_cast<uint16_t>(step),
                       static_cast<uint16_t>(step + 1), /*batch_m=*/1U, /*is_prefill=*/false);
      if (step == 0 && trace_descs) {
        std::printf("[TRACE-DESCS] Stepping pos=0 one descriptor at a time (%zu descs)...\n", n_descs);
        for (uint16_t idx = 0; idx < static_cast<uint16_t>(n_descs); ++idx) {
          uint32_t w0 = desc_words[idx * 8 + 0];
          uint8_t op  = static_cast<uint8_t>(w0 & 0x1FU);
          uint8_t lay = static_cast<uint8_t>((w0 >> 24) & 0x3FU);
          auto rd = env.start_and_wait_irq(idx, 1, false, 20000000ULL);
          std::printf("  [D%03u %-10s L%02u] %.3f ms (%llu HPc) ok=%d st=0x%08x err=0x%08x\n",
                      idx, opcode_name(op), lay, static_cast<double>(rd.elapsed_ps) * 1e-9,
                      static_cast<unsigned long long>(rd.elapsed_hp), rd.ok ? 1 : 0, rd.status, rd.err_detail);
          if (!rd.ok) return 1;
        }
        std::vector<std::pair<uint32_t, uint32_t>> got0;
        size_t mm0 = verify_ocm_and_topk("POS0", exp_pos0_tk, got0);
        if (mm0 > 0) { total_ulp_mm += mm0; ok = false; }
      } else {
        uint16_t run_cnt = (step == 0 && verify_pos0)
                               ? static_cast<uint16_t>(n_descs)
                               : static_cast<uint16_t>(n_descs - 3);
        auto r_tok = env.start_and_wait_irq(0, run_cnt, false, 60000000ULL);
        char lbl[64];
        std::snprintf(lbl, sizeof(lbl), "PROMPT_TOK%zu_ID%u_POS%zu", step, prompt_ids[step], step);
        env.print_bw_summary(lbl, r_tok);
        if (!r_tok.ok) {
          std::fprintf(stderr, "[FAIL][W5:%s] status=0x%08x err=0x%08x timeout=%d\n",
                       lbl, r_tok.status, r_tok.err_detail, r_tok.timeout ? 1 : 0);
          return 1;
        }
        if (step == 0 && verify_pos0) {
          std::vector<std::pair<uint32_t, uint32_t>> got0;
          size_t mm0 = verify_ocm_and_topk("POS0", exp_pos0_tk, got0);
          std::printf("[POS0] tok=%u -> top1=%u (0x%08x) mm=%zu\n",
                      prompt_ids[0], got0[0].first, got0[0].second, mm0);
          if (mm0 > 0) { total_ulp_mm += mm0; ok = false; }
        }
      }
    }

    // 2B. Final prompt token + autoregressive generation (gen = 0 .. gen_tokens-1)
    uint32_t cur_tok = prompt_ids.back();
    for (uint32_t g = 0; g < gen_tokens; ++g) {
      uint16_t pos = static_cast<uint16_t>(prompt_ids.size() - 1 + g);
      env.set_step_csr(cur_tok, pos, static_cast<uint16_t>(pos + 1U), /*batch_m=*/1U, /*is_prefill=*/false);
      auto r_tok = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs), false, 60000000ULL);
      char lbl[64];
      if (g == 0) std::snprintf(lbl, sizeof(lbl), "PROMPT_END_ID%u_POS%u", cur_tok, pos);
      else        std::snprintf(lbl, sizeof(lbl), "GEN_TOK%u_IN%u_POS%u", g, cur_tok, pos);
      env.print_bw_summary(lbl, r_tok);
      if (!r_tok.ok) {
        std::fprintf(stderr, "[FAIL][W5:%s] status=0x%08x err=0x%08x timeout=%d\n",
                     lbl, r_tok.status, r_tok.err_detail, r_tok.timeout ? 1 : 0);
        return 1;
      }
      char glbl[32];
      std::snprintf(glbl, sizeof(glbl), "GEN%u", g);
      std::vector<std::pair<uint32_t, uint32_t>> got_tk;
      const std::vector<std::pair<uint32_t, uint32_t>> empty_tk;
      size_t step_mm = verify_ocm_and_topk(glbl, (g < exp_gen_tk.size()) ? exp_gen_tk[g] : empty_tk, got_tk);
      if (step_mm > 0) { total_ulp_mm += step_mm; ok = false; }

      uint32_t out_tok = got_tk[0].first;
      double step_ms = static_cast<double>(r_tok.elapsed_ps) * 1e-9;
      generated_ids.push_back(out_tok);
      rtl_all_tk.push_back(got_tk);
      rtl_step_ms.push_back(step_ms);
      std::printf("[GEN] step=%u pos=%u in=%u -> out=%u (score=0x%08x) %.3f ms (%.2f tok/s) mm=%zu\n",
                  g, pos, cur_tok, out_tok, got_tk[0].second, step_ms, 1000.0 / step_ms, step_mm);
      cur_tok = out_tok;
    }

    std::printf("[GEN_IDS]");
    for (uint32_t id : generated_ids) std::printf(" %u", id);
    std::printf("\n");

    if (!dump_gen_json.empty()) {
      std::ofstream jf(dump_gen_json);
      jf << "{\n  \"model\": \"LFM2.5-8B-A1B\",\n  \"gen_ids\": [";
      for (size_t i = 0; i < generated_ids.size(); ++i) jf << (i ? ", " : "") << generated_ids[i];
      jf << "],\n  \"steps\": [\n";
      for (size_t s = 0; s < rtl_all_tk.size(); ++s) {
        jf << "    {\"step\": " << s << ", \"out_id\": " << generated_ids[s]
           << ", \"ms\": " << rtl_step_ms[s] << ", \"global_topk\": [";
        for (size_t k = 0; k < rtl_all_tk[s].size(); ++k) {
          jf << (k ? ", " : "") << "[" << rtl_all_tk[s][k].first << ", " << rtl_all_tk[s][k].second << "]";
        }
        jf << "]}" << (s + 1 < rtl_all_tk.size() ? "," : "") << "\n";
      }
      jf << "  ]\n}\n";
    }
  }

  // ============================================================================
  // Stage 3A: Real 24L Prefill M=9 + Decode pos=9 (0-ULP vs Sequential!) + Prefill M=10 TTFT
  // ============================================================================
  if (run_prefill && prompt_ids.size() >= 2) {
    std::printf("\n--- Stage 3A: Real 24L Prefill (M=%zu+1 0-ULP Equiv & M=%zu TTFT) ---\n",
                prompt_ids.size() - 1, prompt_ids.size());
    // Pack contiguous BF16 embeddings for all prompt_ids at PS_PREFILL_EMB_BASE
    size_t row_bytes = static_cast<size_t>(h_dim) * 2ULL;
    std::vector<uint8_t> pf_embs(prompt_ids.size() * row_bytes);
    for (size_t r = 0; r < prompt_ids.size(); ++r) {
      uint64_t src_addr = PS_EMB_BASE + static_cast<uint64_t>(prompt_ids[r]) * row_bytes;
      env.ps_hp.mem.read_bytes(src_addr, pf_embs.data() + r * row_bytes, row_bytes);
    }
    env.ps_hp.mem.write_bytes(PS_PREFILL_EMB_BASE, pf_embs.data(), pf_embs.size());

    auto run_prefill_batch = [&](uint8_t m_batch, const char* tag) -> Airtllm3ChTopEnv::RunResult {
      reset_sc_aux();
      std::vector<uint32_t> d0_patch(desc_words.begin(), desc_words.begin() + 8);
      d0_patch[6] = static_cast<uint32_t>(m_batch) * static_cast<uint32_t>((h_dim * 2U) / 16U); // aux_word_lo
      env.write_desc_table(d0_patch, 0);
      env.csr_write32(csr::EMB_BASE_LO, static_cast<uint32_t>(PS_PREFILL_EMB_BASE & 0xFFFFFFFFULL));
      env.csr_write32(csr::EMB_BASE_HI, static_cast<uint32_t>(PS_PREFILL_EMB_BASE >> 32));
      env.set_step_csr(0U, 0U, static_cast<uint16_t>(m_batch), m_batch, /*is_prefill=*/true);
      Airtllm3ChTopEnv::RunResult r_pf;
      if (trace_prefill) {
        std::printf("[TRACE-PREFILL] Stepping %s M=%u one descriptor at a time (%zu descs)...\n",
                    tag, m_batch, n_descs - 3);
        r_pf.ok = true;
        for (uint16_t idx = 0; idx < static_cast<uint16_t>(n_descs - 3); ++idx) {
          uint32_t w0 = desc_words[idx * 8 + 0];
          uint8_t op  = static_cast<uint8_t>(w0 & 0x1FU);
          uint8_t lay = static_cast<uint8_t>((w0 >> 24) & 0x3FU);
          auto rd = env.start_and_wait_irq(idx, 1, true, 5000000ULL);
          std::printf("  [PF D%03u %-10s L%02u] %.3f ms (%llu HPc) ok=%d to=%d st=0x%08x err=0x%08x\n",
                      idx, opcode_name(op), lay, static_cast<double>(rd.elapsed_ps) * 1e-9,
                      static_cast<unsigned long long>(rd.elapsed_hp), rd.ok ? 1 : 0, rd.timeout ? 1 : 0,
                      rd.status, rd.err_detail);
          r_pf.elapsed_ps += rd.elapsed_ps;
          r_pf.elapsed_hp += rd.elapsed_hp;
          if (!rd.ok) { r_pf.ok = false; r_pf.status = rd.status; r_pf.err_detail = rd.err_detail; r_pf.timeout = rd.timeout; break; }
        }
      } else {
        r_pf = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs - 3), true, 120000000ULL);
        env.print_bw_summary(tag, r_pf);
      }
      // Restore desc[0] & EMB_BASE
      std::vector<uint32_t> d0_orig(desc_words.begin(), desc_words.begin() + 8);
      env.write_desc_table(d0_orig, 0);
      env.csr_write32(csr::EMB_BASE_LO, static_cast<uint32_t>(PS_EMB_BASE & 0xFFFFFFFFULL));
      env.csr_write32(csr::EMB_BASE_HI, static_cast<uint32_t>(PS_EMB_BASE >> 32));
      return r_pf;
    };

    // 1. Prefill M=9 (pos=0..8) + Decode pos=9 -> MUST match gen_steps[0] 0-ULP!
    uint8_t m_pre = static_cast<uint8_t>(prompt_ids.size() - 1);
    auto r_pf9 = run_prefill_batch(m_pre, "PREFILL_24L_M9");
    if (!r_pf9.ok) {
      std::fprintf(stderr, "[FAIL][W5:Prefill_M9] status=0x%08x err=0x%08x timeout=%d\n",
                   r_pf9.status, r_pf9.err_detail, r_pf9.timeout ? 1 : 0);
      ok = false;
    } else {
      uint16_t last_pos = static_cast<uint16_t>(prompt_ids.size() - 1);
      env.set_step_csr(prompt_ids.back(), last_pos, static_cast<uint16_t>(last_pos + 1), 1U, false);
      auto r_d9 = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs), false, 60000000ULL);
      env.print_bw_summary("PREFILL_M9_PLUS_DEC9", r_d9);
      if (!r_d9.ok) {
        std::fprintf(stderr, "[FAIL][W5:Prefill_M9_Dec9] status=0x%08x err=0x%08x\n", r_d9.status, r_d9.err_detail);
        ok = false;
      } else {
        std::vector<std::pair<uint32_t, uint32_t>> got_pf;
        const std::vector<std::pair<uint32_t, uint32_t>> empty_tk;
        size_t pf_mm = verify_ocm_and_topk("PREFILL_M9_EQUIV_GEN0",
                                           (!exp_gen_tk.empty()) ? exp_gen_tk[0] : (!rtl_all_tk.empty() ? rtl_all_tk[0] : empty_tk),
                                           got_pf);
        std::printf("[%s][W5:Prefill_M9_0ULP_Equiv] top1=%u (0x%08x) mm=%zu\n",
                    (pf_mm == 0) ? "PASS" : "FAIL", got_pf[0].first, got_pf[0].second, pf_mm);
        if (pf_mm > 0) { total_ulp_mm += pf_mm; ok = false; }
      }
    }

    // 2. Full M=10 Prompt Prefill Benchmark ("Why are FPGAs fast for AI?") + Layer-0/2/3 Prefill Per-Op Breakdown
    uint8_t m_full = static_cast<uint8_t>(prompt_ids.size());
    auto r_pf10 = run_prefill_batch(m_full, "PREFILL_24L_M10");
    if (!r_pf10.ok) {
      std::fprintf(stderr, "[FAIL][W5:Prefill_M10] status=0x%08x err=0x%08x\n", r_pf10.status, r_pf10.err_detail);
      ok = false;
    } else {
      double pf_ms = static_cast<double>(r_pf10.elapsed_ps) * 1e-9;
      std::printf("[PERF][W5:PREFILL_24L_M%u] %.4f ms (%.2f tok/s, %.3f ms/tok)\n",
                  m_full, pf_ms, (static_cast<double>(m_full) * 1000.0) / pf_ms, pf_ms / static_cast<double>(m_full));
    }

    // 2B. L00/L01 Dense MLP & L02 Attn+MoE & L03 SC+MoE Per-Op Prefill Breakdown (M=10)
    {
      reset_sc_aux();
      std::vector<uint32_t> d0_patch(desc_words.begin(), desc_words.begin() + 8);
      d0_patch[6] = static_cast<uint32_t>(m_full) * static_cast<uint32_t>((h_dim * 2U) / 16U);
      env.write_desc_table(d0_patch, 0);
      env.csr_write32(csr::EMB_BASE_LO, static_cast<uint32_t>(PS_PREFILL_EMB_BASE & 0xFFFFFFFFULL));
      env.csr_write32(csr::EMB_BASE_HI, static_cast<uint32_t>(PS_PREFILL_EMB_BASE >> 32));
      env.set_step_csr(0U, 0U, static_cast<uint16_t>(m_full), m_full, /*is_prefill=*/true);
      std::printf("  -- Per-Op Prefill Breakdown M=%u (L00 Dense, L01 Dense, L02 Attn+MoE, L03 SC+MoE) --\n", m_full);
      for (uint16_t idx = 0; idx < static_cast<uint16_t>(n_descs - 3); ++idx) {
        uint32_t w0 = desc_words[idx * 8 + 0];
        uint8_t op  = static_cast<uint8_t>(w0 & 0x1FU);
        uint8_t lay = static_cast<uint8_t>((w0 >> 24) & 0x3FU);
        if (lay > 3) break;
        auto rd = env.start_and_wait_irq(idx, 1, true, 30000000ULL);
        char tag[64];
        std::snprintf(tag, sizeof(tag), "PF_M%u_D%03u_L%02u_%s", m_full, idx, lay, opcode_name(op));
        env.print_bw_summary(tag, rd);
        if (!rd.ok) {
          std::fprintf(stderr, "[FAIL][W5:%s] st=0x%08x err=0x%08x\n", tag, rd.status, rd.err_detail);
          ok = false;
          break;
        }
      }
      std::vector<uint32_t> d0_orig(desc_words.begin(), desc_words.begin() + 8);
      env.write_desc_table(d0_orig, 0);
      env.csr_write32(csr::EMB_BASE_LO, static_cast<uint32_t>(PS_EMB_BASE & 0xFFFFFFFFULL));
      env.csr_write32(csr::EMB_BASE_HI, static_cast<uint32_t>(PS_EMB_BASE >> 32));
    }

    // 3. Full M=32 Real 24L Prefill Benchmark (R06-A Mandatory Gate!)
    {
      const uint8_t m32 = 32;
      std::vector<uint8_t> pf32_embs(m32 * row_bytes);
      for (size_t r = 0; r < m32; ++r) {
        uint32_t tid = prompt_ids[r % prompt_ids.size()];
        env.ps_hp.mem.read_bytes(PS_EMB_BASE + static_cast<uint64_t>(tid) * row_bytes,
                                 pf32_embs.data() + r * row_bytes, row_bytes);
      }
      env.ps_hp.mem.write_bytes(PS_PREFILL_EMB_BASE, pf32_embs.data(), pf32_embs.size());
      auto r_pf32 = run_prefill_batch(m32, "PREFILL_24L_M32");
      if (!r_pf32.ok) {
        std::fprintf(stderr, "[FAIL][W5:Prefill_M32] status=0x%08x err=0x%08x\n", r_pf32.status, r_pf32.err_detail);
        ok = false;
      } else {
        double pf32_ms = static_cast<double>(r_pf32.elapsed_ps) * 1e-9;
        std::printf("[PERF][W5:PREFILL_24L_M32] %.4f ms (%.2f tok/s, %.3f ms/tok)\n",
                    pf32_ms, (32.0 * 1000.0) / pf32_ms, pf32_ms / 32.0);
      }
      // Restore M=10 prompt embeddings at PS_PREFILL_EMB_BASE
      env.ps_hp.mem.write_bytes(PS_PREFILL_EMB_BASE, pf_embs.data(), pf_embs.size());
    }
  }

  // ============================================================================
  // Stage 3B: Full 24L Real Decode Perf at pos=14, pos=272, pos=4096 + Breakdown
  // ============================================================================
  if (run_perf) {
    std::printf("\n--- Stage 3B: Real 24L LFM2.5-8B-A1B Decode Perf (pos=14, 272, 4096) ---\n");
    auto bench_pos = [&](uint32_t pos, const char* tag) {
      env.set_step_csr(prompt_ids.back(), static_cast<uint16_t>(pos),
                       static_cast<uint16_t>(pos + 1U), /*batch_m=*/1U, /*is_prefill=*/false);
      auto r = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs), false, 80000000ULL);
      env.print_bw_summary(tag, r);
      if (!r.ok) {
        std::fprintf(stderr, "[FAIL][W5:%s] status=0x%08x err=0x%08x\n", tag, r.status, r.err_detail);
        ok = false;
        return;
      }
      double ms = static_cast<double>(r.elapsed_ps) * 1e-9;
      std::printf("[PERF][W5:%s] %.4f ms -> %.2f tok/s\n", tag, ms, 1000.0 / ms);
    };
    bench_pos(14,   "LFM25_DECODE_24L_POS14");
    bench_pos(272,  "LFM25_DECODE_24L_POS272");
    bench_pos(4096, "LFM25_DECODE_24L_POS4096");
  }

  if (run_breakdown) {
    std::printf("\n--- Stage 3C: Real 24L Per-Layer / Per-Operator Breakdown (pos=14) ---\n");
    env.set_step_csr(prompt_ids.back(), 14U, 15U, /*batch_m=*/1U, /*is_prefill=*/false);
    // Run desc[0] (EMB) + all descriptors of Layer 0 (SC+Dense), Layer 2 (Attn+MoE), Layer 3 (SC+MoE),
    // and final 3 descriptors (FINAL_NQ, LMH_128K, OCM_FLUSH)!
    for (uint16_t idx = 0; idx < static_cast<uint16_t>(n_descs); ++idx) {
      uint32_t w0 = desc_words[idx * 8 + 0];
      uint8_t op  = static_cast<uint8_t>(w0 & 0x1FU);
      uint8_t lay = static_cast<uint8_t>((w0 >> 24) & 0x3FU);
      bool want = (idx == 0) || (lay == 0) || (lay == 2) || (lay == 3) || (idx >= n_descs - 3);
      if (!want) continue;
      auto r = env.start_and_wait_irq(idx, 1, false, 20000000ULL);
      char tag[64];
      std::snprintf(tag, sizeof(tag), "D%03u_L%02u_%s", idx, lay, opcode_name(op));
      env.print_bw_summary(tag, r);
      if (!r.ok) {
        std::fprintf(stderr, "[FAIL][W5:Breakdown %s] st=0x%08x err=0x%08x\n", tag, r.status, r.err_detail);
        ok = false;
      }
    }
    // Standalone H=2048 NQ Prefill M=16 cycles/row
    env.set_step_csr(prompt_ids.back(), 0U, 16U, /*batch_m=*/16U, /*is_prefill=*/true);
    auto r_nq16 = env.start_and_wait_irq(1, 1, true, 500000ULL);
    std::printf("[PERF][W5:NQ_Prefill_M16_H2048] %llu HPc -> %.2f cyc/row\n",
                static_cast<unsigned long long>(r_nq16.elapsed_hp),
                static_cast<double>(r_nq16.elapsed_hp) / 16.0);
  }

  env.print_ddr_physics_summary("W5_LFM25_24L");
  uint64_t axi_errs = env.total_axi_errors();
  bool final_pass = ok && (total_ulp_mm == 0) && (axi_errs == 0);
  std::printf("\n====================================================================\n");
  std::printf("[%s][W5:LFM25_24L_REAL_SIGNOFF] clk_hp=%.2f MHz random_stall=%d ulp_mm=%zu axi_errs=%llu decerr=%llu bl31_errs=%llu\n",
              final_pass ? "PASS" : "FAIL", env.hp_clk_mhz(), random_stall ? 1 : 0, total_ulp_mm,
              static_cast<unsigned long long>(axi_errs),
              static_cast<unsigned long long>(env.ps_hp.decerr_count),
              static_cast<unsigned long long>(env.ps_hp.bl31_ocm_violations));
  std::printf("====================================================================\n");
  return final_pass ? 0 : 1;
}
