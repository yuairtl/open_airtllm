#include "airtllm_3ch_top_env.hpp"
#include <regex>

using namespace airtllm_sim;

// Locate a tensor's byte offset and byte length inside a HuggingFace .safetensors file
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

// Parse every "global_topk": [[id, score_u32], ...] occurrence in order (works for 1-step & N-step traces!)
static std::vector<std::vector<std::pair<uint32_t, uint32_t>>> parse_all_global_topks(const std::string& json_path) {
  std::vector<std::vector<std::pair<uint32_t, uint32_t>>> all;
  std::ifstream f(json_path);
  if (!f.is_open()) return all;
  std::string s((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
  std::regex re(R"(\[\s*(\d+)\s*,\s*(\d+)\s*\])");
  size_t search_pos = 0;
  while (true) {
    size_t gp = s.find("\"global_topk\"", search_pos);
    if (gp == std::string::npos) break;
    size_t lb = s.find('[', gp);
    if (lb == std::string::npos) break;
    // Scan up to 16 [id, score_u32] pairs starting at lb
    std::string sub = s.substr(lb, std::min<size_t>(s.size() - lb, 2048));
    std::vector<std::pair<uint32_t, uint32_t>> step_tk;
    for (auto it = std::sregex_iterator(sub.begin(), sub.end(), re);
         it != std::sregex_iterator() && step_tk.size() < 16; ++it) {
      uint32_t id = static_cast<uint32_t>(std::stoul((*it)[1].str()));
      uint32_t sc = static_cast<uint32_t>(std::stoul((*it)[2].str()));
      step_tk.push_back({id, sc});
    }
    if (!step_tk.empty()) all.push_back(std::move(step_tk));
    search_pos = lb + 1;
  }
  return all;
}

// Deinterleave Scheme-A Mode A boot image directly into CH0 & CH1 linear bytes (for fast-path load after boot benchmark)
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

int main(int argc, char** argv) {
  std::setvbuf(stdout, nullptr, _IOLBF, 0);
  std::setvbuf(stderr, nullptr, _IOLBF, 0);
  Verilated::commandArgs(argc, argv);

  std::string pack_dir   = "./packed_qwen3_28l_nvfp4_w8lmh";
  std::string vec_dir    = "./vectors";
  std::string trace_json = "";
  std::string model_dir  = "./models/Qwen3-0.6B";
  double      ps_gbps    = 13.0;
  double      clk_hp_mhz = 250.0;
  bool        random_stall = false;
  uint32_t    boot_beats = 16384; // 1 MiB RTL boot verification sample (override with --full-boot for all 4.73M beats)
  int32_t     exp_top1   = 12095; // HF FP32 expected token ID for "The capital of France is" -> " Paris"
  bool        full_boot  = false;
  bool        run_perf   = true;
  bool        breakdown  = true;
  bool        run_prefill_bench = true; // R06-A mandatory end-to-end Prefill M=16 & M=32 benchmark!
  bool        diag_only  = false;
  bool        skip_ocm_flush = false;
  uint32_t    gen_tokens = 1; // Set --gen-tokens 16 for 16-token autoregressive generation!
  std::string dump_gen_json = "";

  for (int i = 1; i < argc; ++i) {
    std::string a = argv[i];
    if (a == "--pack-dir" && i + 1 < argc) pack_dir = argv[++i];
    else if (a == "--vec-dir" && i + 1 < argc) vec_dir = argv[++i];
    else if (a == "--trace-json" && i + 1 < argc) trace_json = argv[++i];
    else if (a == "--model-dir" && i + 1 < argc) model_dir = argv[++i];
    else if (a == "--ps-gbps" && i + 1 < argc) ps_gbps = std::stod(argv[++i]);
    else if (a == "--clk-hp" && i + 1 < argc) clk_hp_mhz = std::stod(argv[++i]);
    else if (a == "--random-stall") random_stall = true;
    else if (a == "--boot-beats" && i + 1 < argc) boot_beats = static_cast<uint32_t>(std::stoul(argv[++i]));
    else if (a == "--exp-top1" && i + 1 < argc) exp_top1 = static_cast<int32_t>(std::stol(argv[++i]));
    else if (a == "--gen-tokens" && i + 1 < argc) gen_tokens = static_cast<uint32_t>(std::stoul(argv[++i]));
    else if (a == "--dump-gen-json" && i + 1 < argc) dump_gen_json = argv[++i];
    else if (a == "--full-boot") full_boot = true;
    else if (a == "--no-perf") run_perf = false;
    else if (a == "--no-breakdown") breakdown = false;
    else if (a == "--no-prefill") run_prefill_bench = false;
    else if (a == "--diag-only") diag_only = true;
    else if (a == "--skip-ocm-flush") skip_ocm_flush = true;
  }
  if (trace_json.empty()) trace_json = vec_dir + "/vec_qwen3_28l_nvfp4_w8lmh/trace_summary.json";

  uint64_t hp_period_ps = Airtllm3ChTopEnv::hp_mhz_to_period_ps(clk_hp_mhz);
  std::printf("====================================================================\n");
  std::printf("  airtllm_v3 Wave 4 Full-Chip Signoff & Perf Profiler\n");
  std::printf("  pack_dir  : %s\n", pack_dir.c_str());
  std::printf("  vec_dir   : %s\n", vec_dir.c_str());
  std::printf("  clk_hp    : %.2f MHz (%llu ps) | random_stall=%d\n",
              1.0e6 / static_cast<double>(hp_period_ps), static_cast<unsigned long long>(hp_period_ps),
              random_stall ? 1 : 0);
  std::printf("  PS 4xHP   : %.2f GB/s (realistic F002 3-ch DDR4 model, CH2_BASE=0x08_0000_0000)\n", ps_gbps);
  std::printf("====================================================================\n");

  // Load small control/gamma artifacts + zero-copy mmap large weight & embedding images
  auto gamma_hub       = load_bin_vec<uint8_t>(pack_dir + "/gamma_hub_bf16.bin");
  auto qkn_gamma       = load_bin_vec<uint8_t>(pack_dir + "/qkn_gamma_bf16.bin");
  auto desc_words      = load_bin_vec<uint32_t>(pack_dir + "/desc_table.bin");
  auto boot_desc_words = load_bin_vec<uint32_t>(pack_dir + "/boot_desc_table.bin");

  size_t n_descs      = desc_words.size() / 8;
  size_t n_boot_descs = boot_desc_words.size() / 8;
  uint32_t total_boot_linear_beats = boot_desc_words[6]; // boot_descs[0].aux_word_lo

  // Legal ZynqMP PS8 physical memory map (DDR_HIGH 0x08_0000_0000.. + Safe OCM 0x00_FFFC_0000)
  const uint64_t PS_CH2_BASE   = 0x0800000000ULL; // ZynqMP DDR_HIGH base (CH2 Mode A weights + KV @ +512 MiB)
  const uint64_t PS_BOOT_BASE  = 0x0980000000ULL; // +6 GiB relative to CH2_BASE (Scheme A boot image)
  const uint64_t PS_GAMMA_BASE = 0x0A00000000ULL; // +8 GiB relative to CH2_BASE (Hub gamma)
  const uint64_t PS_QKN_BASE   = 0x0A01000000ULL; // +8 GiB + 16 MiB relative to CH2_BASE (Tile QKN gamma)
  const uint64_t PS_EMB_BASE   = 0x0A10000000ULL; // 40b abs: Full 151,936-row BF16 embedding table (mmap)
  const uint64_t OCM_SAFE_BASE = 0x00FFFC0000ULL; // Safe OCM (< 0x00_FFFE_A000 BL31 guard)

  Airtllm3ChTopEnv env(/*realistic_bw=*/true, /*ps_agg_gbps=*/ps_gbps, hp_period_ps, random_stall);
  env.release_resets();

  // Zero-copy mmap PS-DDR4 weights, boot image, and full 151,936-token safetensors embedding table
  uint64_t ch2_sz  = env.ps_hp.mem.add_mmap_file(PS_CH2_BASE,  pack_dir + "/ch2_modea.bin",            false);
  uint64_t boot_sz = env.ps_hp.mem.add_mmap_file(PS_BOOT_BASE, pack_dir + "/boot_ch01_interleaved.bin", false);
  env.ps_hp.mem.write_bytes(PS_GAMMA_BASE, gamma_hub.data(), gamma_hub.size());
  env.ps_hp.mem.write_bytes(PS_QKN_BASE,   qkn_gamma.data(), qkn_gamma.size());
  std::printf("[LOAD] descs=%zu boot_descs=%zu boot_linear_beats=%u (%.2f MB mmap) ch2_modea=%.2f MB mmap\n",
              n_descs, n_boot_descs, total_boot_linear_beats,
              static_cast<double>(boot_sz) / 1e6, static_cast<double>(ch2_sz) / 1e6);

  const std::vector<uint32_t> prompt_ids = {785, 6722, 315, 9625, 374};
  {
    uint64_t emb_off = 0, emb_len = 0;
    std::string st_path = model_dir + "/model.safetensors";
    locate_safetensors_tensor(st_path, "model.embed_tokens.weight", emb_off, emb_len);
    env.ps_hp.mem.add_mmap_file(PS_EMB_BASE, st_path, false, emb_off, emb_len);
    std::printf("[LOAD] embed_tokens.weight mmap: %.2f MB @ 0x%llx (all 151,936 tokens live)\n",
                static_cast<double>(emb_len) / 1e6, static_cast<unsigned long long>(PS_EMB_BASE));
  }

  // Configure static CSRs (12G 32-aligned Qwen3 split: 56960:56960:38016)
  env.csr_write32(csr::CH2_BASE_LO,   static_cast<uint32_t>(PS_CH2_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::CH2_BASE_HI,   static_cast<uint32_t>(PS_CH2_BASE >> 32));
  env.csr_write32(csr::EMB_BASE_LO,   static_cast<uint32_t>(PS_EMB_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::EMB_BASE_HI,   static_cast<uint32_t>(PS_EMB_BASE >> 32));
  env.csr_write32(csr::OCM_BASE_LO,   static_cast<uint32_t>(OCM_SAFE_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::OCM_BASE_HI,   static_cast<uint32_t>(OCM_SAFE_BASE >> 32));
  env.csr_write32(csr::GAMMA_DDR_LO,  static_cast<uint32_t>(PS_GAMMA_BASE & 0xFFFFFFFFULL));
  env.csr_write32(csr::GAMMA_DDR_HI,  static_cast<uint32_t>(PS_GAMMA_BASE >> 32));
  env.csr_write32(csr::RMS_EPS,       0x358637BDU); // 1e-6 (Qwen3 config rms_norm_eps)
  env.csr_write32(csr::VOCAB_SIZE,    151936U);
  env.csr_write32(csr::LMH_SPLIT_LO,  56960U | (56960U << 16));
  env.csr_write32(csr::LMH_SPLIT_HI,  38016U);
  env.csr_write32(csr::WDT_LIMIT,     50000000U);

  SignoffMetrics metrics;
  bool ok = true;

  // ============================================================================
  // Stage 1: Dual-Channel Scheme A Cold Boot + Resident Hub/QKN Gamma Load
  // ============================================================================
  {
    std::vector<uint32_t> bwords = boot_desc_words;
    uint32_t sim_boot_beats = full_boot ? total_boot_linear_beats : std::min(boot_beats, total_boot_linear_beats);
    // Patch source PS-DDR4 beat offsets relative to PS_CH2_BASE into boot descriptors
    bwords[0 * 8 + 5] = static_cast<uint32_t>((PS_BOOT_BASE  - PS_CH2_BASE) >> 6); // OP_BOOT_WGT_LOAD base_ch2_beat
    bwords[0 * 8 + 6] = sim_boot_beats;                                            // aux_word_lo = linear beats
    bwords[1 * 8 + 5] = static_cast<uint32_t>((PS_GAMMA_BASE - PS_CH2_BASE) >> 6); // OP_LOAD_HUB_GAMMA
    bwords[2 * 8 + 5] = static_cast<uint32_t>((PS_QKN_BASE   - PS_CH2_BASE) >> 6); // OP_LOAD_QKN_GAMMA

    env.write_desc_table(bwords, 0);
    auto r_boot = env.start_and_wait_irq(0, 1, false, full_boot ? 60000000ULL : (random_stall ? 6000000ULL : 2000000ULL));
    env.print_bw_summary("SCHEME_A_BOOT", r_boot);
    if (!r_boot.ok) {
      std::fprintf(stderr, "[FAIL][W4:SchemeA_Boot] status=0x%08x err=0x%08x\n", r_boot.status, r_boot.err_detail);
      return 1;
    }

    double sample_sec = static_cast<double>(r_boot.elapsed_ps) * 1e-12;
    double boot_gbps  = (static_cast<double>(sim_boot_beats) * 64.0) / (sample_sec * 1e9);
    double proj_sec   = (static_cast<double>(total_boot_linear_beats) * 64.0) / (boot_gbps * 1e9);
    metrics.boot_time_s = proj_sec;
    std::printf("[INFO][W4:SchemeA_Boot] measured=%u beats (%.2f MB) in %.3f ms -> %.2f GB/s -> full %.1f MB boot = %.4f s (gate < 1.0 s)\n",
                sim_boot_beats, static_cast<double>(sim_boot_beats) * 64.0 / 1e6,
                sample_sec * 1e3, boot_gbps,
                static_cast<double>(total_boot_linear_beats) * 64.0 / 1e6, proj_sec);

    // Verify bit-exact Scheme-A landing on MIG0 & MIG1 + populate remainder if fast-boot sample mode
    auto boot_ch01_modea = load_bin_vec<uint8_t>(pack_dir + "/boot_ch01_interleaved.bin");
    std::vector<uint8_t> ch0_lin, ch1_lin;
    deinterleave_boot_ch01_modea(boot_ch01_modea, total_boot_linear_beats, ch0_lin, ch1_lin);
    boot_ch01_modea.clear();
    boot_ch01_modea.shrink_to_fit();
    size_t verify_bytes = static_cast<size_t>(sim_boot_beats / 2) * 64;
    std::vector<uint8_t> g0(verify_bytes), g1(verify_bytes);
    env.mig0.mem.read_pl_mig_linear(0, g0.data(), verify_bytes);
    env.mig1.mem.read_pl_mig_linear(0, g1.data(), verify_bytes);
    size_t mm0 = 0, mm1 = 0;
    for (size_t i = 0; i < verify_bytes; ++i) {
      if (g0[i] != ch0_lin[i]) ++mm0;
      if (g1[i] != ch1_lin[i]) ++mm1;
    }
    if (mm0 != 0 || mm1 != 0) {
      std::fprintf(stderr, "[FAIL][W4:SchemeA_Verify] ch0_mm=%zu ch1_mm=%zu\n", mm0, mm1);
      metrics.ulp_mismatches += (mm0 + mm1);
      ok = false;
    } else {
      std::printf("[PASS][W4:SchemeA_Verify] %zu B x 2ch bit-exact on MIG0 & MIG1!\n", verify_bytes);
    }
    if (!full_boot) {
      env.mig0.mem.write_pl_mig_linear(0, ch0_lin.data(), ch0_lin.size());
      env.mig1.mem.write_pl_mig_linear(0, ch1_lin.data(), ch1_lin.size());
    }
    ch0_lin.clear(); ch0_lin.shrink_to_fit();
    ch1_lin.clear(); ch1_lin.shrink_to_fit();

    // Load Hub gamma & Tile QKN gamma via real RTL descriptors [1..2]
    auto r_gam = env.start_and_wait_irq(1, 2, false, 500000ULL);
    env.print_bw_summary("GAMMA_HUB+QKN", r_gam);
    if (!r_gam.ok) {
      std::fprintf(stderr, "[FAIL][W4:GammaLoad] status=0x%08x err=0x%08x\n", r_gam.status, r_gam.err_detail);
      return 1;
    }
  }

  // Load 144-descriptor 28L Qwen3-0.6B inference program into resident 4-BRAM DESC_RAM
  env.write_desc_table(desc_words, 0);

  // ============================================================================
  // Stage 2: 5-Token Prompt + Autoregressive Generation (--gen-tokens N, default 1)
  // ============================================================================
  auto exp_all_tk = parse_all_global_topks(trace_json);
  std::vector<uint32_t> generated_ids;
  std::vector<std::vector<std::pair<uint32_t, uint32_t>>> rtl_all_tk;
  std::vector<double> rtl_step_ms;
  if (!diag_only) {
    uint16_t final_cnt = skip_ocm_flush ? static_cast<uint16_t>(n_descs - 1) : static_cast<uint16_t>(n_descs);
    // 2A. Prompt KV fill for steps 0 .. prompt_ids.size()-2
    for (size_t step = 0; step + 1 < prompt_ids.size(); ++step) {
      env.set_step_csr(prompt_ids[step], static_cast<uint16_t>(step),
                       static_cast<uint16_t>(step + 1), /*batch_m=*/1U, /*is_prefill=*/false);
      auto r_tok = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs - 3), false, 20000000ULL);
      char lbl[64];
      std::snprintf(lbl, sizeof(lbl), "PROMPT_TOK%zu_ID%u_POS%zu", step, prompt_ids[step], step);
      env.print_bw_summary(lbl, r_tok);
      if (!r_tok.ok) {
        std::fprintf(stderr, "[FAIL][W4:%s] status=0x%08x err=0x%08x\n", lbl, r_tok.status, r_tok.err_detail);
        return 1;
      }
    }

    // 2B. Final prompt token + autoregressive generation loop (gen_step = 0 .. gen_tokens-1)
    uint32_t cur_tok = prompt_ids.back();
    for (uint32_t g = 0; g < gen_tokens; ++g) {
      uint16_t pos = static_cast<uint16_t>(prompt_ids.size() - 1 + g);
      env.set_step_csr(cur_tok, pos, static_cast<uint16_t>(pos + 1U), /*batch_m=*/1U, /*is_prefill=*/false);
      auto r_tok = env.start_and_wait_irq(0, final_cnt, false, 20000000ULL);
      char lbl[64];
      if (g == 0) std::snprintf(lbl, sizeof(lbl), "PROMPT_TOK%u_ID%u_POS%u", pos, cur_tok, pos);
      else        std::snprintf(lbl, sizeof(lbl), "GEN_TOK%u_IN%u_POS%u", g, cur_tok, pos);
      env.print_bw_summary(lbl, r_tok);
      if (!r_tok.ok) {
        std::fprintf(stderr, "[FAIL][W4:%s] status=0x%08x err=0x%08x\n", lbl, r_tok.status, r_tok.err_detail);
        return 1;
      }

      auto got_tk = env.read_csr_topk16();
      uint32_t ocm_tk_raw[32];
      uint32_t ocm_dbell = 0;
      env.ps_hp.mem.read_bytes(OCM_SAFE_BASE, reinterpret_cast<uint8_t*>(ocm_tk_raw), 128);
      env.ps_hp.mem.read_bytes(OCM_SAFE_BASE + 0x200ULL, reinterpret_cast<uint8_t*>(&ocm_dbell), 4);
      size_t ocm_mm = 0;
      for (int i = 0; i < 16; ++i) {
        if (ocm_tk_raw[i * 2] != got_tk[i].first || ocm_tk_raw[i * 2 + 1] != got_tk[i].second) ++ocm_mm;
      }
      bool ocm_ok = (ocm_mm == 0) &&
                    ((ocm_dbell == 0xA3030001U) || ((ocm_dbell & 0xFFFFFF00U) == 0xA303DB00U));
      if (g == 0 || !ocm_ok) {
        std::printf("[%s][W4:OCM_Sync] step=%u ocm_mm=%zu/16 dbell=0x%08x bl31_errs=%llu\n",
                    ocm_ok ? "PASS" : "FAIL", g, ocm_mm, ocm_dbell,
                    static_cast<unsigned long long>(env.ps_hp.bl31_ocm_violations));
      }
      if (!ocm_ok) { metrics.ulp_mismatches += ocm_mm + 1; ok = false; }

      if (g == 0) {
        bool hf_match = (exp_top1 < 0) || (got_tk[0].first == static_cast<uint32_t>(exp_top1));
        std::printf("[%s][W4:HF_TokenExact] got_top1=%u (score=0x%08x) exp_hf_top1=%d\n",
                    hf_match ? "PASS" : "FAIL", got_tk[0].first, got_tk[0].second, exp_top1);
        if (!hf_match) { ++metrics.ulp_mismatches; ok = false; }
      }

      size_t step_mm = 0;
      if (g < exp_all_tk.size()) {
        char cname[64];
        std::snprintf(cname, sizeof(cname), "Qwen3_28L_Step%u_GlobalTopK16", g);
        Fp32Checker tk_chk(cname);
        size_t id_mm = 0;
        for (size_t i = 0; i < std::min(got_tk.size(), exp_all_tk[g].size()); ++i) {
          if (got_tk[i].first != exp_all_tk[g][i].first) ++id_mm;
          tk_chk.check(i, got_tk[i].second, exp_all_tk[g][i].second);
        }
        tk_chk.summary();
        step_mm = id_mm + tk_chk.mismatches;
        if (step_mm > 0) { metrics.ulp_mismatches += step_mm; ok = false; }
      }
      uint32_t out_tok = got_tk[0].first;
      generated_ids.push_back(out_tok);
      rtl_all_tk.push_back(got_tk);
      double step_ms = static_cast<double>(r_tok.elapsed_ps) * 1e-9;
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
      jf << "{\n  \"gen_ids\": [";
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
  // Stage 3: Full 28L Performance Signoff at pos=14, pos=272, pos=4096
  // ============================================================================
  if (run_perf) {
    auto bench_pos = [&](uint32_t pos, const char* tag) -> double {
      env.set_step_csr(prompt_ids.back(), static_cast<uint16_t>(pos),
                       static_cast<uint16_t>(pos + 1U), /*batch_m=*/1U, /*is_prefill=*/false);
      auto r = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs), false, 30000000ULL);
      env.print_bw_summary(tag, r);
      if (!r.ok) {
        std::fprintf(stderr, "[FAIL][W4:%s] status=0x%08x err=0x%08x\n", tag, r.status, r.err_detail);
        ok = false;
        return 0.0;
      }
      double tok_s = 1e12 / static_cast<double>(r.elapsed_ps);
      std::printf("[PERF][W4:%s] %.4f ms -> %.2f tok/s\n", tag, static_cast<double>(r.elapsed_ps) * 1e-9, tok_s);
      return tok_s;
    };

    if (!diag_only) {
      metrics.pos14_tok_s   = bench_pos(14,   "DECODE_28L_POS14");
      metrics.pos272_tok_s  = bench_pos(272,  "DECODE_28L_POS272");
      metrics.pos4096_tok_s = bench_pos(4096, "DECODE_28L_POS4096");
    }

    // Measure Layer-0 per-opcode breakdown & standalone RMSNORM_QUANT M=1 / Prefill M=16 cycles
    if (breakdown) {
      static const char* L0_NAMES[6] = {
        "OP_EMB_LOOKUP", "L0_RMSNORM_IN", "L0_FA2_ATTN", "L0_GEMM_WO", "L0_RMSNORM_POST", "L0_FUSED_MLP"
      };
      for (uint32_t bpos : (diag_only ? std::vector<uint32_t>{14U, 272U, 4096U} : std::vector<uint32_t>{14U})) {
        env.set_step_csr(prompt_ids.back(), static_cast<uint16_t>(bpos),
                         static_cast<uint16_t>(bpos + 1U), /*batch_m=*/1U, /*is_prefill=*/false);
        std::printf("\n--- Layer-0 Per-Descriptor Breakdown (pos=%u) ---\n", bpos);
        uint64_t l0_body_ps = 0;
        for (uint16_t idx = 0; idx < 6; ++idx) {
          auto r = env.start_and_wait_irq(idx, 1, false, 4000000ULL);
          env.print_bw_summary(L0_NAMES[idx], r);
          if (idx >= 1) l0_body_ps += r.elapsed_ps;
          if (bpos == 14U && idx == 1) metrics.nq_m1_cyc = r.elapsed_hp;
        }
        std::printf("[EST][28L_BODY_ONLY pos=%u] 1L=%.4f ms -> 28L=%.3f ms\n",
                    bpos, static_cast<double>(l0_body_ps) * 1e-9, static_cast<double>(l0_body_ps) * 28e-9);
      }
      // Measure Final RMSNorm + LM_HEAD_TOPK (desc n_descs-3 .. n_descs-2) and NQ Prefill M=16 BEFORE OCM_FLUSH
      env.set_step_csr(prompt_ids.back(), 14U, 15U, /*batch_m=*/1U, /*is_prefill=*/false);
      auto r_fn = env.start_and_wait_irq(static_cast<uint16_t>(n_descs - 3), 1, false, 500000ULL);
      env.print_bw_summary("FINAL_RMSNORM", r_fn);
      auto r_lmh = env.start_and_wait_irq(static_cast<uint16_t>(n_descs - 2), 1, false, 10000000ULL);
      env.print_bw_summary("LM_HEAD_TOPK16", r_lmh);

      // Measure RMSNORM_QUANT Prefill M=16 cycles/row
      env.set_step_csr(prompt_ids.back(), 0U, 16U, /*batch_m=*/16U, /*is_prefill=*/true);
      auto r_nq16 = env.start_and_wait_irq(1, 1, true, 500000ULL);
      metrics.nq_prefill_cyc = static_cast<double>(r_nq16.elapsed_hp) / 16.0;
      std::printf("[PERF][W4:NQ_Prefill_M16] %llu HPc -> %.2f cyc/row (gate <= 280)\n",
                  static_cast<unsigned long long>(r_nq16.elapsed_hp), metrics.nq_prefill_cyc);

      if (!skip_ocm_flush) {
        auto r_ocm = env.start_and_wait_irq(static_cast<uint16_t>(n_descs - 1), 1, false, 200000ULL);
        env.print_bw_summary("OCM_FLUSH", r_ocm);
        if (!r_ocm.ok) {
          std::printf("[DIAG][OCM_FLUSH_AFTER_LMH] timeout=%d status=0x%08x err=0x%08x\n",
                      r_ocm.timeout ? 1 : 0, r_ocm.status, r_ocm.err_detail);
        }
      }
    }

    // ============================================================================
    // Stage 3B (R06-A Mandatory): End-to-End 28L Qwen3-0.6B Prefill Benchmarks
    //   1. Prefill M=4 (pos=0..3) + Decode pos=4 -> 0-ULP Equiv vs Sequential Golden!
    //   2. Full 28L Prefill M=16 & M=32 TTFT + Layer-0 Per-Op Prefill M=16 Breakdown!
    // ============================================================================
    if (run_prefill_bench && !diag_only) {
      std::printf("\n--- Stage 3B: Real 28L Qwen3-0.6B End-to-End Prefill (M=4 0-ULP Equiv + M=16/M=32 TTFT) ---\n");
      const uint64_t PS_PF_EMB_BASE = 0x0A80000000ULL;
      const size_t row_bytes = 1024ULL * 2ULL; // H=1024 BF16

      auto run_q3_prefill = [&](const std::vector<uint32_t>& toks, const char* tag, bool do_l0_breakdown) -> Airtllm3ChTopEnv::RunResult {
        const uint8_t m_pf = static_cast<uint8_t>(toks.size());
        std::vector<uint8_t> pf_embs(toks.size() * row_bytes);
        for (size_t r = 0; r < toks.size(); ++r) {
          env.ps_hp.mem.read_bytes(PS_EMB_BASE + static_cast<uint64_t>(toks[r]) * row_bytes,
                                   pf_embs.data() + r * row_bytes, row_bytes);
        }
        env.ps_hp.mem.write_bytes(PS_PF_EMB_BASE, pf_embs.data(), pf_embs.size());

        std::vector<uint32_t> d0_patch(desc_words.begin(), desc_words.begin() + 8);
        d0_patch[6] = static_cast<uint32_t>(m_pf) * static_cast<uint32_t>(row_bytes / 16U);
        env.write_desc_table(d0_patch, 0);
        env.csr_write32(csr::EMB_BASE_LO, static_cast<uint32_t>(PS_PF_EMB_BASE & 0xFFFFFFFFULL));
        env.csr_write32(csr::EMB_BASE_HI, static_cast<uint32_t>(PS_PF_EMB_BASE >> 32));
        env.set_step_csr(0U, 0U, static_cast<uint16_t>(m_pf), m_pf, /*is_prefill=*/true);

        if (do_l0_breakdown) {
          static const char* L0_PF_NAMES[6] = {
            "PF_M16_EMB", "PF_M16_L0_NQ_IN", "PF_M16_L0_FA2", "PF_M16_L0_WO", "PF_M16_L0_NQ_POST", "PF_M16_L0_MLP"
          };
          std::printf("  -- Layer-0 Per-Op Prefill Breakdown (M=%u) --\n", m_pf);
          for (uint16_t idx = 0; idx < 6; ++idx) {
            auto rb = env.start_and_wait_irq(idx, 1, true, 15000000ULL);
            env.print_bw_summary(L0_PF_NAMES[idx], rb);
            if (!rb.ok) {
              std::fprintf(stderr, "[FAIL][W4:%s] st=0x%08x err=0x%08x\n", L0_PF_NAMES[idx], rb.status, rb.err_detail);
              ok = false;
            }
          }
          // Re-reset step CSR for clean full-28L Prefill timing
          env.set_step_csr(0U, 0U, static_cast<uint16_t>(m_pf), m_pf, /*is_prefill=*/true);
        }

        auto r_pf = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs - 3), true, 120000000ULL);
        env.print_bw_summary(tag, r_pf);

        // Restore desc[0] & EMB_BASE
        std::vector<uint32_t> d0_orig(desc_words.begin(), desc_words.begin() + 8);
        env.write_desc_table(d0_orig, 0);
        env.csr_write32(csr::EMB_BASE_LO, static_cast<uint32_t>(PS_EMB_BASE & 0xFFFFFFFFULL));
        env.csr_write32(csr::EMB_BASE_HI, static_cast<uint32_t>(PS_EMB_BASE >> 32));
        return r_pf;
      };

      // 1. Prefill M=4 (prompt[0..3]) + Decode pos=4 (prompt[4]) -> MUST match gen0 TopK-16 0-ULP!
      std::vector<uint32_t> pf4(prompt_ids.begin(), prompt_ids.begin() + 4);
      auto r_pf4 = run_q3_prefill(pf4, "QWEN3_28L_PREFILL_M4", false);
      if (!r_pf4.ok) {
        std::fprintf(stderr, "[FAIL][W4:Prefill_M4] st=0x%08x err=0x%08x\n", r_pf4.status, r_pf4.err_detail);
        ok = false;
      } else {
        env.set_step_csr(prompt_ids[4], 4U, 5U, 1U, false);
        auto r_d4 = env.start_and_wait_irq(0, static_cast<uint16_t>(n_descs), false, 30000000ULL);
        env.print_bw_summary("QWEN3_28L_PF_M4_PLUS_DEC4", r_d4);
        if (!r_d4.ok) {
          std::fprintf(stderr, "[FAIL][W4:Prefill_M4_Dec4] st=0x%08x err=0x%08x\n", r_d4.status, r_d4.err_detail);
          ok = false;
        } else if (!exp_all_tk.empty()) {
          auto got_pf = env.read_csr_topk16();
          Fp32Checker pf_chk("Qwen3_28L_Prefill_M4_0ULP_Equiv");
          size_t id_mm = 0;
          for (size_t i = 0; i < std::min(got_pf.size(), exp_all_tk[0].size()); ++i) {
            if (got_pf[i].first != exp_all_tk[0][i].first) ++id_mm;
            pf_chk.check(i, got_pf[i].second, exp_all_tk[0][i].second);
          }
          pf_chk.summary();
          size_t pf_mm = id_mm + pf_chk.mismatches;
          std::printf("[%s][W4:Qwen3_Prefill_M4_0ULP_Equiv] top1=%u (0x%08x) mm=%zu\n",
                      (pf_mm == 0) ? "PASS" : "FAIL", got_pf[0].first, got_pf[0].second, pf_mm);
          if (pf_mm > 0) { metrics.ulp_mismatches += pf_mm; ok = false; }
        }
      }

      // 2. Full 28L Prefill M=16 (with Layer-0 per-op breakdown) & M=32 TTFT!
      std::vector<uint32_t> pf16(16), pf32(32);
      for (size_t i = 0; i < 16; ++i) pf16[i] = prompt_ids[i % prompt_ids.size()];
      for (size_t i = 0; i < 32; ++i) pf32[i] = prompt_ids[i % prompt_ids.size()];
      auto r_pf16 = run_q3_prefill(pf16, "QWEN3_28L_PREFILL_M16", true);
      if (!r_pf16.ok) {
        std::fprintf(stderr, "[FAIL][W4:Prefill_M16] st=0x%08x err=0x%08x\n", r_pf16.status, r_pf16.err_detail);
        ok = false;
      } else {
        double ms16 = static_cast<double>(r_pf16.elapsed_ps) * 1e-9;
        std::printf("[PERF][W4:QWEN3_28L_PREFILL_M16] %.4f ms -> %.2f tok/s (%.3f ms/tok)\n",
                    ms16, 16000.0 / ms16, ms16 / 16.0);
      }
      auto r_pf32 = run_q3_prefill(pf32, "QWEN3_28L_PREFILL_M32", false);
      if (!r_pf32.ok) {
        std::fprintf(stderr, "[FAIL][W4:Prefill_M32] st=0x%08x err=0x%08x\n", r_pf32.status, r_pf32.err_detail);
        ok = false;
      } else {
        double ms32 = static_cast<double>(r_pf32.elapsed_ps) * 1e-9;
        std::printf("[PERF][W4:QWEN3_28L_PREFILL_M32] %.4f ms -> %.2f tok/s (%.3f ms/tok)\n",
                    ms32, 32000.0 / ms32, ms32 / 32.0);
      }
    }
  }

  env.print_ddr_physics_summary("W4_QWEN3");
  if (run_perf && !diag_only && !random_stall) {
    bool enforce_250m_speed = (clk_hp_mhz >= 249.0);
    ok &= metrics.check_all_gates(enforce_250m_speed);
  } else {
    std::printf("\n[%s][W4:CorrectnessOnly] clk_hp=%.2f MHz random_stall=%d ulp_mismatches=%zu axi_errs=%llu decerr=%llu bl31=%llu\n",
                (ok && metrics.ulp_mismatches == 0 && env.total_axi_errors() == 0) ? "PASS" : "FAIL",
                env.hp_clk_mhz(), random_stall ? 1 : 0,
                metrics.ulp_mismatches, static_cast<unsigned long long>(env.total_axi_errors()),
                static_cast<unsigned long long>(env.ps_hp.decerr_count),
                static_cast<unsigned long long>(env.ps_hp.bl31_ocm_violations));
    ok &= (metrics.ulp_mismatches == 0 && env.total_axi_errors() == 0);
  }
  return ok ? 0 : 1;
}
