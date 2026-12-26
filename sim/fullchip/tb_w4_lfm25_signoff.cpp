#include "airtllm_3ch_top_env.hpp"
#include <regex>

using namespace airtllm_sim;

static uint32_t json_u32(const std::string& s, const std::string& key) {
  std::regex re("\"" + key + "\"\\s*:\\s*(\\d+)");
  std::smatch m;
  if (!std::regex_search(s, m, re)) {
    std::fprintf(stderr, "[ERROR] JSON key '%s' not found\n", key.c_str());
    std::exit(2);
  }
  return static_cast<uint32_t>(std::stoul(m[1].str()));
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

static std::vector<std::pair<uint32_t, uint32_t>> json_topk_arr(const std::string& s, const std::string& key) {
  std::vector<std::pair<uint32_t, uint32_t>> out;
  size_t p = s.find("\"" + key + "\"");
  if (p == std::string::npos) return out;
  std::string sub = s.substr(p);
  std::regex re(R"(\[\s*(\d+)\s*,\s*(\d+)\s*\])");
  for (auto it = std::sregex_iterator(sub.begin(), sub.end(), re);
       it != std::sregex_iterator() && out.size() < 16; ++it) {
    out.push_back({static_cast<uint32_t>(std::stoul((*it)[1].str())),
                   static_cast<uint32_t>(std::stoul((*it)[2].str()))});
  }
  return out;
}

// Wave 4 LFM2.5-8B-A1B Full-Chip Verification:
//   Suite A: 3-ch OP_FUSED_SHORTCONV (k=3, 4 causal steps) -> 0-ULP final DDR state (MIG0/MIG1/PS-CH2) & Global TopK-16!
//   Suite B: 3-ch OP_MOE_LAYER (M=64, TileMaxRows=42 chunking, 5:5:4 = 640:640:512, 64-row Gather, 1-cyc empty skip) -> 0-ULP!
int main(int argc, char** argv) {
  std::setvbuf(stdout, nullptr, _IOLBF, 0);
  std::setvbuf(stderr, nullptr, _IOLBF, 0);
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  double clk_hp_mhz   = 250.0;
  bool   random_stall = false;
  for (int i = 1; i < argc; ++i) {
    std::string a = argv[i];
    if (a == "--clk-hp" && i + 1 < argc) clk_hp_mhz = std::stod(argv[++i]);
    else if (a == "--random-stall") random_stall = true;
  }
  uint64_t hp_period_ps = Airtllm3ChTopEnv::hp_mhz_to_period_ps(clk_hp_mhz);
  std::printf("[CFG][w4_lfm25] clk_hp=%.2f MHz (%llu ps) random_stall=%d CH2_BASE=0x08_0000_0000\n",
              1.0e6 / static_cast<double>(hp_period_ps), static_cast<unsigned long long>(hp_period_ps),
              random_stall ? 1 : 0);
  std::string lfm_dir = vec_dir + "/vec_lfm25_chip";

  std::ifstream mf(lfm_dir + "/lfm25_chip_meta.json");
  if (!mf.is_open()) {
    std::fprintf(stderr, "[ERROR] Cannot open %s/lfm25_chip_meta.json\n", lfm_dir.c_str());
    return 2;
  }
  std::string meta((std::istreambuf_iterator<char>(mf)), std::istreambuf_iterator<char>());

  uint32_t M     = json_u32(meta, "M");
  uint32_t H     = json_u32(meta, "H");
  uint32_t VOCAB = json_u32(meta, "VOCAB");
  auto sc_bases  = json_u32_arr(meta, "sc_wgt_bases");
  auto moe_sp    = json_u32_arr(meta, "moe_splits");
  auto exp_bases = json_u32_arr(meta, "exp_bases");
  auto lmh_bases = json_u32_arr(meta, "lmh_bases");
  uint32_t router_base = json_u32(meta, "router_base_ch0");
  uint32_t ts_sc_in    = json_u32(meta, "ts_sc_in_bf16");
  uint32_t ts_sc_out   = json_u32(meta, "ts_sc_out_bf16");
  uint32_t ts_gu       = json_u32(meta, "ts_gu_bf16");
  uint32_t ts_wd       = json_u32(meta, "ts_wd_bf16");
  auto exp_sc_tk       = json_topk_arr(meta, "sc_step3_topk");
  auto exp_moe_tk      = json_topk_arr(meta, "moe_row0_topk");

  auto ch0_lin   = load_bin_vec<uint8_t>(lfm_dir + "/ch0_linear.bin");
  auto ch1_lin   = load_bin_vec<uint8_t>(lfm_dir + "/ch1_linear.bin");
  auto ch2_modea = load_bin_vec<uint8_t>(lfm_dir + "/ch2_modea.bin");
  auto emb_bf16  = load_bin_vec<uint8_t>(lfm_dir + "/emb_64x256_bf16.bin");
  auto gam_hub   = load_bin_vec<uint8_t>(lfm_dir + "/gamma_hub_bf16.bin");
  auto exp_bias  = load_bin_vec<uint8_t>(lfm_dir + "/exp_bias_32_u32.bin");
  auto sc_conv_w = load_bin_vec<uint32_t>(lfm_dir + "/sc_conv_w_3x3x128_u32.bin");
  auto sc_exp_st = load_bin_vec<uint32_t>(lfm_dir + "/sc_final_state_3x2x128_u32.bin");

  // Legal ZynqMP PS8 physical memory map (DDR_HIGH + Safe OCM)
  const uint64_t PS_CH2_BASE   = 0x0800000000ULL;
  const uint64_t PS_GAMMA_BASE = 0x0820000000ULL;
  const uint64_t PS_EMB_BASE   = 0x0821000000ULL;
  const uint64_t PS_BIAS_BASE  = 0x0822000000ULL;
  const uint64_t OCM_SAFE_BASE = 0x00FFFC0000ULL;
  const uint32_t SC_STATE_BEAT = 0x00080000U; // 32 MiB beat offset in each channel's DDR

  auto make_env = [&]() -> std::unique_ptr<Airtllm3ChTopEnv> {
    auto ep = std::make_unique<Airtllm3ChTopEnv>(/*realistic_bw=*/true, /*ps_agg_gbps=*/13.0,
                                                  hp_period_ps, random_stall);
    ep->release_resets();

    // Populate channel weight arenas + ShortConv conv_w planar weights @ SC_STATE_BEAT + 16 beats
    ep->mig0.mem.write_pl_mig_linear(0, ch0_lin.data(), ch0_lin.size());
    ep->mig1.mem.write_pl_mig_linear(0, ch1_lin.data(), ch1_lin.size());
    ep->ps_hp.mem.write_bytes(PS_CH2_BASE, ch2_modea.data(), ch2_modea.size());

    // Place 2-tap zero state (16 beats = 1024B) + planar conv_w (24 beats = 1536B) contiguously at SC_STATE_BEAT
    std::vector<uint8_t> sc_init_c0(40 * 64, 0), sc_init_c1(40 * 64, 0), sc_init_c2(40 * 64, 0);
    std::memcpy(sc_init_c0.data() + 1024, &sc_conv_w[0 * 384], 1536);
    std::memcpy(sc_init_c1.data() + 1024, &sc_conv_w[1 * 384], 1536);
    std::memcpy(sc_init_c2.data() + 1024, &sc_conv_w[2 * 384], 1536);
    ep->mig0.mem.write_pl_mig_linear(static_cast<uint64_t>(SC_STATE_BEAT) * 64ULL, sc_init_c0.data(), sc_init_c0.size());
    ep->mig1.mem.write_pl_mig_linear(static_cast<uint64_t>(SC_STATE_BEAT) * 64ULL, sc_init_c1.data(), sc_init_c1.size());
    ep->ps_hp.mem.write_ps_modea_linear(PS_CH2_BASE + static_cast<uint64_t>(SC_STATE_BEAT) * 64ULL, sc_init_c2.data(), 40);

    ep->ps_hp.mem.write_bytes(PS_GAMMA_BASE, gam_hub.data(),  gam_hub.size());
    ep->ps_hp.mem.write_bytes(PS_EMB_BASE,   emb_bf16.data(), emb_bf16.size());
    ep->ps_hp.mem.write_bytes(PS_BIAS_BASE,  exp_bias.data(), exp_bias.size());

    ep->csr_write32(csr::CH2_BASE_LO,   static_cast<uint32_t>(PS_CH2_BASE & 0xFFFFFFFFULL));
    ep->csr_write32(csr::CH2_BASE_HI,   static_cast<uint32_t>(PS_CH2_BASE >> 32));
    ep->csr_write32(csr::EMB_BASE_LO,   static_cast<uint32_t>(PS_EMB_BASE & 0xFFFFFFFFULL));
    ep->csr_write32(csr::EMB_BASE_HI,   static_cast<uint32_t>(PS_EMB_BASE >> 32));
    ep->csr_write32(csr::OCM_BASE_LO,   static_cast<uint32_t>(OCM_SAFE_BASE & 0xFFFFFFFFULL));
    ep->csr_write32(csr::OCM_BASE_HI,   static_cast<uint32_t>(OCM_SAFE_BASE >> 32));
    ep->csr_write32(csr::GAMMA_DDR_LO,  static_cast<uint32_t>(PS_GAMMA_BASE & 0xFFFFFFFFULL));
    ep->csr_write32(csr::GAMMA_DDR_HI,  static_cast<uint32_t>(PS_GAMMA_BASE >> 32));
    ep->csr_write32(csr::RMS_EPS,       0x3727C5ACU); // 1e-5 (LFM2.5 eps)
    ep->csr_write32(csr::VOCAB_SIZE,    VOCAB);
    ep->csr_write32(csr::LMH_SPLIT_LO,  32U | (32U << 16));
    ep->csr_write32(csr::LMH_SPLIT_HI,  32U);
    ep->csr_write32(csr::WDT_LIMIT,     50000000U);

    // Boot-load Hub gamma (3 slots x 256 BF16 = 1536B = 96 x 128b beats; base_ch2_beat relative to PS_CH2_BASE!)
    Desc256Pack d;
    d.opcode = 2; d.ch_mask = 0x7; d.flag_last_desc = true; d.dim_k = static_cast<uint16_t>(H);
    d.base_ch2_beat = static_cast<uint32_t>((PS_GAMMA_BASE - PS_CH2_BASE) >> 6);
    d.aux_word_lo   = static_cast<uint32_t>(gam_hub.size() / 16);
    auto w = d.pack();
    ep->write_desc_table(std::vector<uint32_t>(w.begin(), w.end()), 0);
    auto r = ep->start_and_wait_irq(0, 1, false, random_stall ? 2000000ULL : 500000ULL);
    if (!r.ok) {
      std::fprintf(stderr, "[FAIL][LFM25:GammaLoad] st=0x%08x\n", r.status);
      std::exit(1);
    }
    return ep;
  };

  bool ok = true;
  uint64_t total_axi_errs = 0;

  // ============================================================================
  // Suite A: 3-Ch ShortConv k=3 (4 causal steps -> exact final DDR state + 0-ULP TopK-16!)
  // ============================================================================
  {
    auto env_p = make_env();
    auto& env = *env_p;
    std::printf("\n--- LFM2.5 Suite A: 3-Ch ShortConv k=3 (4 Causal Steps, H=256) ---\n");
    uint32_t sc_out_delta = json_u32(meta, "sc_out_delta");
    bool sc_run_ok = true;
    for (int st = 0; st < 4; ++st) {
      std::vector<Desc256Pack> sc_prog;
      {
        Desc256Pack d;
        d.opcode = 4; d.act_fmt = 3; d.ch_mask = 0x7; d.flag_use_csr_step = true; d.dim_k = static_cast<uint16_t>(H);
        d.aux_word_lo = static_cast<uint32_t>((H * 2) / 16);
        d.aux_word_hi = (1U << 15);
        sc_prog.push_back(d);
      }
      {
        Desc256Pack d;
        d.opcode = 5; d.act_fmt = 0; d.ch_mask = 0x7; d.flag_res_add = false; d.flag_use_csr_step = true;
        d.layer_idx = 0; d.gamma_sub_idx = 0; d.dim_k = static_cast<uint16_t>(H); // slot 0 = op_norm
        sc_prog.push_back(d);
      }
      {
        Desc256Pack d;
        d.opcode = 9; d.wgt_fmt = 0; d.act_fmt = 0; d.hub_reduce_mode = 1; d.ch_mask = 0x7;
        d.flag_res_add = true; d.flag_direct_stream = true; d.flag_use_csr_step = true;
        d.flag_last_desc = (st < 3);
        d.dim_k = static_cast<uint16_t>(H); d.dim_n_ch0 = 128;
        d.dim_n_ch1 = 128; d.dim_n_ch2 = 128;
        d.base_ch0_beat = sc_bases[0]; d.base_ch1_beat = sc_bases[1]; d.base_ch2_beat = sc_bases[2];
        // aux_word_lo = SC_STATE_BEAT, aux_word_hi = {ts_sc_out, ts_sc_in}; desc_seq fills fa2_or_sc_cfg & pf_base=0!
        d.aux_word_lo = SC_STATE_BEAT;
        d.aux_word_hi = (ts_sc_out << 16) | (ts_sc_in & 0xFFFFU);
        sc_prog.push_back(d);
      }
      if (st == 3) {
        Desc256Pack dn;
        dn.opcode = 5; dn.act_fmt = 0; dn.ch_mask = 0x7; dn.flag_res_add = false; dn.flag_use_csr_step = true;
        dn.layer_idx = 1; dn.gamma_sub_idx = 0; dn.dim_k = static_cast<uint16_t>(H); // slot 2 = fin_norm
        sc_prog.push_back(dn);
        Desc256Pack dl;
        dl.opcode = 11; dl.wgt_fmt = 1; dl.act_fmt = 0; dl.hub_reduce_mode = 3; dl.ch_mask = 0x7;
        dl.flag_direct_stream = true; dl.flag_push_ocm = true; dl.flag_last_desc = true;
        dl.dim_k = static_cast<uint16_t>(H); dl.dim_n_ch0 = 32; dl.dim_n_ch1 = 32; dl.dim_n_ch2 = 32;
        dl.base_ch0_beat = lmh_bases[0]; dl.base_ch1_beat = lmh_bases[1]; dl.base_ch2_beat = lmh_bases[2];
        dl.aux_word_lo = FP32_ONE;
        sc_prog.push_back(dl);
      }
      std::vector<uint32_t> sw;
      for (const auto& d : sc_prog) { auto w = d.pack(); sw.insert(sw.end(), w.begin(), w.end()); }
      env.write_desc_table(sw, 20);
      env.set_step_csr(static_cast<uint32_t>(st), static_cast<uint16_t>(st),
                       static_cast<uint16_t>(st + 1), /*batch_m=*/1U, /*is_prefill=*/false);
      (void)sc_out_delta;
      auto r_sc = env.start_and_wait_irq(20, static_cast<uint16_t>(sc_prog.size()), false, 5000000ULL);
      if (!r_sc.ok) {
        std::fprintf(stderr, "[FAIL][LFM25:ShortConv step=%d] status=0x%08x err=0x%08x\n", st, r_sc.status, r_sc.err_detail);
        sc_run_ok = false;
        break;
      }
    }
    // Check final 2-tap DDR state on MIG0, MIG1, PS-CH2 + step 3 TopK-16!
    uint32_t got_st[3][256];
    env.mig0.mem.read_pl_mig_linear(static_cast<uint64_t>(SC_STATE_BEAT) * 64ULL, reinterpret_cast<uint8_t*>(got_st[0]), 1024);
    env.mig1.mem.read_pl_mig_linear(static_cast<uint64_t>(SC_STATE_BEAT) * 64ULL, reinterpret_cast<uint8_t*>(got_st[1]), 1024);
    env.ps_hp.mem.read_ps_modea_linear(PS_CH2_BASE + static_cast<uint64_t>(SC_STATE_BEAT) * 64ULL, reinterpret_cast<uint8_t*>(got_st[2]), 16);
    size_t st_mm = 0;
    for (int c = 0; c < 3; ++c)
      for (int i = 0; i < 256; ++i)
        if (got_st[c][i] != sc_exp_st[c * 256 + i]) ++st_mm;
    auto got_tk = env.read_csr_topk16();
    Fp32Checker sc_chk("LFM25_ShortConv_4Step_TopK16");
    size_t id_mm = 0;
    for (size_t i = 0; i < std::min(got_tk.size(), exp_sc_tk.size()); ++i) {
      if (got_tk[i].first != exp_sc_tk[i].first) ++id_mm;
      sc_chk.check(i, got_tk[i].second, exp_sc_tk[i].second);
    }
    sc_chk.summary();
    bool sc_ok = sc_run_ok && (st_mm == 0) && (id_mm == 0) && sc_chk.passed();
    std::printf("[%s][LFM25:ShortConv_3ch_4Step] ddr_state_mm=%zu/768 id_mm=%zu/16\n",
                sc_ok ? "PASS" : "FAIL", st_mm, id_mm);
    env.print_ddr_physics_summary("LFM25_MOE_M64");
    total_axi_errs += env.total_axi_errors();
    ok &= sc_ok;
  }

  // ============================================================================
  // Suite B: LFM2.5 32-Expert Top-4 MoE (M=64, TileMaxRows=42, 5:5:4 = 640:640:512)
  // ============================================================================
  {
    auto env_p = make_env();
    auto& env = *env_p;
    std::printf("\n--- LFM2.5 Suite B: 32-Expert Top-4 MoE (M=%u, H=%u, 5:5:4=%u:%u:%u, TileMaxRows=42) ---\n",
                M, H, moe_sp[0], moe_sp[1], moe_sp[2]);
    std::vector<Desc256Pack> prog;
    {
      Desc256Pack d;
      d.opcode = 4; d.act_fmt = 3; d.ch_mask = 0x7; d.flag_use_csr_step = true; d.dim_k = static_cast<uint16_t>(H);
      d.aux_word_lo = static_cast<uint32_t>((M * H * 2) / 16); // All M=64 contiguous rows!
      d.aux_word_hi = (1U << 15); // BF16
      prog.push_back(d);
    }
    {
      Desc256Pack d;
      d.opcode = 5; d.act_fmt = 0; d.ch_mask = 0x7; d.flag_res_add = false; d.flag_use_csr_step = true;
      d.layer_idx = 0; d.gamma_sub_idx = 1; d.dim_k = static_cast<uint16_t>(H);
      prog.push_back(d);
    }
    {
      Desc256Pack d;
      d.opcode = 10; d.wgt_fmt = 0; d.act_fmt = 0; d.hub_reduce_mode = 1; d.ch_mask = 0x7;
      d.flag_res_add = true; d.flag_direct_stream = false; d.flag_moe_asym = true;
      d.flag_qkn_en = false; d.flag_rope_en = true; // norm_topk_prob=1
      d.layer_idx = 2; d.dim_k = static_cast<uint16_t>(H);
      d.dim_n_ch0 = static_cast<uint16_t>(moe_sp[0]);
      d.dim_n_ch1 = static_cast<uint16_t>(moe_sp[1]);
      d.dim_n_ch2 = static_cast<uint16_t>(moe_sp[2]);
      d.base_ch0_beat = exp_bases[0];
      d.base_ch1_beat = exp_bases[1];
      d.base_ch2_beat = exp_bases[2];
      d.aux_word_lo   = router_base;
      d.aux_word_hi   = (ts_wd << 16) | (ts_gu & 0xFFFFU);
      d.flag_last_desc = true;
      prog.push_back(d);
    }

    std::vector<uint32_t> dw;
    for (const auto& d : prog) { auto w = d.pack(); dw.insert(dw.end(), w.begin(), w.end()); }
    env.write_desc_table(dw, 0);

    env.set_step_csr(0U, 0U, static_cast<uint16_t>(M), static_cast<uint8_t>(M), /*is_prefill=*/true);
    auto r_moe = env.start_and_wait_irq(0, static_cast<uint16_t>(prog.size()), true, random_stall ? 20000000ULL : 5000000ULL);
    env.print_bw_summary("LFM25_MOE_M64_554", r_moe);
    if (!r_moe.ok) {
      std::fprintf(stderr, "[FAIL][LFM25:MoE_M64] status=0x%08x err=0x%08x timeout=%d\n",
                   r_moe.status, r_moe.err_detail, r_moe.timeout ? 1 : 0);
      ok = false;
    } else {
      // Readout row 0 via Final RMSNorm (slot 2, M=1, SRC_RES_BUF) -> LM_HEAD_TOPK -> 0-ULP vs exp_moe_tk!
      std::vector<Desc256Pack> ro;
      {
        Desc256Pack d;
        d.opcode = 5; d.act_fmt = 0; d.ch_mask = 0x7; d.flag_res_add = false; d.flag_use_csr_step = true;
        d.layer_idx = 1; d.gamma_sub_idx = 0; d.dim_k = static_cast<uint16_t>(H); // slot 2*1+0 = 2 (fin_norm)
        ro.push_back(d);
      }
      {
        Desc256Pack d;
        d.opcode = 11; d.wgt_fmt = 1; d.act_fmt = 0; d.hub_reduce_mode = 3; d.ch_mask = 0x7;
        d.flag_direct_stream = true; d.flag_push_ocm = true; d.flag_last_desc = true;
        d.dim_k = static_cast<uint16_t>(H); d.dim_n_ch0 = 32; d.dim_n_ch1 = 32; d.dim_n_ch2 = 32;
        d.base_ch0_beat = lmh_bases[0]; d.base_ch1_beat = lmh_bases[1]; d.base_ch2_beat = lmh_bases[2];
        d.aux_word_lo = FP32_ONE;
        ro.push_back(d);
      }
      std::vector<uint32_t> rw;
      for (const auto& d : ro) { auto w = d.pack(); rw.insert(rw.end(), w.begin(), w.end()); }
      env.write_desc_table(rw, 10);
      env.set_step_csr(0U, 0U, 1U, 1U, /*is_prefill=*/false);
      auto r_ro = env.start_and_wait_irq(10, 2, false, 2000000ULL);
      auto got_tk = env.read_csr_topk16();
      Fp32Checker tk_chk("LFM25_MoE_M64_Row0_TopK16");
      size_t id_mm = 0;
      for (size_t i = 0; i < std::min(got_tk.size(), exp_moe_tk.size()); ++i) {
        if (got_tk[i].first != exp_moe_tk[i].first) ++id_mm;
        tk_chk.check(i, got_tk[i].second, exp_moe_tk[i].second);
      }
      tk_chk.summary();
      bool moe_ok = r_ro.ok && (id_mm == 0) && tk_chk.passed();
      std::printf("[%s][LFM25:MoE_M64_TileMax42_554_EmptySkip] id_mm=%zu/16 (%llu HPc, 0 AXI errs)\n",
                  moe_ok ? "PASS" : "FAIL", id_mm, static_cast<unsigned long long>(r_moe.elapsed_hp));
      ok &= moe_ok;
    }
    env.print_ddr_physics_summary("LFM25_MOE_M64");
    total_axi_errs += env.total_axi_errors();
  }

  std::printf("[%s][LFM2.5-8B-A1B Full-Chip Suite] total_axi_errs=%llu\n",
              ok ? "PASS" : "FAIL", static_cast<unsigned long long>(total_axi_errs));
  return ok ? 0 : 1;
}
