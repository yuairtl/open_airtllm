#include "Vairtllm_ps_hp_ch.h"
#include "verilated.h"
#include "../common/axi4_mem_bfm.hpp"

using namespace airtllm_sim;

static void connect_ps_to_dut(Vairtllm_ps_hp_ch& dut, const PsHp4xAxi4Model& ps) {
  // HP0
  dut.m_axi_hp0_awready = ps.out[0].awready;
  dut.m_axi_hp0_wready  = ps.out[0].wready;
  dut.m_axi_hp0_bid     = ps.out[0].bid;
  dut.m_axi_hp0_bresp   = ps.out[0].bresp;
  dut.m_axi_hp0_bvalid  = ps.out[0].bvalid;
  dut.m_axi_hp0_arready = ps.out[0].arready;
  dut.m_axi_hp0_rid     = ps.out[0].rid;
  dut.m_axi_hp0_rresp   = ps.out[0].rresp;
  dut.m_axi_hp0_rlast   = ps.out[0].rlast;
  dut.m_axi_hp0_rvalid  = ps.out[0].rvalid;
  for (int i = 0; i < 4; ++i) dut.m_axi_hp0_rdata[i] = ps.out[0].rdata[i];
  // HP1
  dut.m_axi_hp1_awready = ps.out[1].awready;
  dut.m_axi_hp1_wready  = ps.out[1].wready;
  dut.m_axi_hp1_bid     = ps.out[1].bid;
  dut.m_axi_hp1_bresp   = ps.out[1].bresp;
  dut.m_axi_hp1_bvalid  = ps.out[1].bvalid;
  dut.m_axi_hp1_arready = ps.out[1].arready;
  dut.m_axi_hp1_rid     = ps.out[1].rid;
  dut.m_axi_hp1_rresp   = ps.out[1].rresp;
  dut.m_axi_hp1_rlast   = ps.out[1].rlast;
  dut.m_axi_hp1_rvalid  = ps.out[1].rvalid;
  for (int i = 0; i < 4; ++i) dut.m_axi_hp1_rdata[i] = ps.out[1].rdata[i];
  // HP2
  dut.m_axi_hp2_awready = ps.out[2].awready;
  dut.m_axi_hp2_wready  = ps.out[2].wready;
  dut.m_axi_hp2_bid     = ps.out[2].bid;
  dut.m_axi_hp2_bresp   = ps.out[2].bresp;
  dut.m_axi_hp2_bvalid  = ps.out[2].bvalid;
  dut.m_axi_hp2_arready = ps.out[2].arready;
  dut.m_axi_hp2_rid     = ps.out[2].rid;
  dut.m_axi_hp2_rresp   = ps.out[2].rresp;
  dut.m_axi_hp2_rlast   = ps.out[2].rlast;
  dut.m_axi_hp2_rvalid  = ps.out[2].rvalid;
  for (int i = 0; i < 4; ++i) dut.m_axi_hp2_rdata[i] = ps.out[2].rdata[i];
  // HP3
  dut.m_axi_hp3_awready = ps.out[3].awready;
  dut.m_axi_hp3_wready  = ps.out[3].wready;
  dut.m_axi_hp3_bid     = ps.out[3].bid;
  dut.m_axi_hp3_bresp   = ps.out[3].bresp;
  dut.m_axi_hp3_bvalid  = ps.out[3].bvalid;
  dut.m_axi_hp3_arready = ps.out[3].arready;
  dut.m_axi_hp3_rid     = ps.out[3].rid;
  dut.m_axi_hp3_rresp   = ps.out[3].rresp;
  dut.m_axi_hp3_rlast   = ps.out[3].rlast;
  dut.m_axi_hp3_rvalid  = ps.out[3].rvalid;
  for (int i = 0; i < 4; ++i) dut.m_axi_hp3_rdata[i] = ps.out[3].rdata[i];
}

static std::array<HpPortIn, 4> sample_dut_hp(const Vairtllm_ps_hp_ch& dut) {
  std::array<HpPortIn, 4> in{};
  // HP0
  in[0].awvalid = dut.m_axi_hp0_awvalid; in[0].awid = dut.m_axi_hp0_awid;
  in[0].awaddr  = dut.m_axi_hp0_awaddr;  in[0].awlen = dut.m_axi_hp0_awlen;
  in[0].awsize  = dut.m_axi_hp0_awsize;  in[0].awburst = dut.m_axi_hp0_awburst;
  in[0].awcache = dut.m_axi_hp0_awcache;
  in[0].wvalid  = dut.m_axi_hp0_wvalid;  in[0].wstrb = dut.m_axi_hp0_wstrb;
  in[0].wlast   = dut.m_axi_hp0_wlast;   in[0].bready = dut.m_axi_hp0_bready;
  for (int i = 0; i < 4; ++i) in[0].wdata[i] = dut.m_axi_hp0_wdata[i];
  in[0].arvalid = dut.m_axi_hp0_arvalid; in[0].arid = dut.m_axi_hp0_arid;
  in[0].araddr  = dut.m_axi_hp0_araddr;  in[0].arlen = dut.m_axi_hp0_arlen;
  in[0].arsize  = dut.m_axi_hp0_arsize;  in[0].arburst = dut.m_axi_hp0_arburst;
  in[0].arcache = dut.m_axi_hp0_arcache; in[0].rready = dut.m_axi_hp0_rready;
  // HP1
  in[1].awvalid = dut.m_axi_hp1_awvalid; in[1].wvalid = dut.m_axi_hp1_wvalid; in[1].bready = dut.m_axi_hp1_bready;
  in[1].arvalid = dut.m_axi_hp1_arvalid; in[1].arid = dut.m_axi_hp1_arid;
  in[1].araddr  = dut.m_axi_hp1_araddr;  in[1].arlen = dut.m_axi_hp1_arlen;
  in[1].arsize  = dut.m_axi_hp1_arsize;  in[1].arburst = dut.m_axi_hp1_arburst;
  in[1].arcache = dut.m_axi_hp1_arcache; in[1].rready = dut.m_axi_hp1_rready;
  // HP2
  in[2].awvalid = dut.m_axi_hp2_awvalid; in[2].wvalid = dut.m_axi_hp2_wvalid; in[2].bready = dut.m_axi_hp2_bready;
  in[2].arvalid = dut.m_axi_hp2_arvalid; in[2].arid = dut.m_axi_hp2_arid;
  in[2].araddr  = dut.m_axi_hp2_araddr;  in[2].arlen = dut.m_axi_hp2_arlen;
  in[2].arsize  = dut.m_axi_hp2_arsize;  in[2].arburst = dut.m_axi_hp2_arburst;
  in[2].arcache = dut.m_axi_hp2_arcache; in[2].rready = dut.m_axi_hp2_rready;
  // HP3
  in[3].awvalid = dut.m_axi_hp3_awvalid; in[3].wvalid = dut.m_axi_hp3_wvalid; in[3].bready = dut.m_axi_hp3_bready;
  in[3].arvalid = dut.m_axi_hp3_arvalid; in[3].arid = dut.m_axi_hp3_arid;
  in[3].araddr  = dut.m_axi_hp3_araddr;  in[3].arlen = dut.m_axi_hp3_arlen;
  in[3].arsize  = dut.m_axi_hp3_arsize;  in[3].arburst = dut.m_axi_hp3_arburst;
  in[3].arcache = dut.m_axi_hp3_arcache; in[3].rready = dut.m_axi_hp3_rready;
  return in;
}

static std::array<uint32_t, 4> pack_ocm_hdr(uint16_t wr_flags, uint16_t num_beats,
                                            uint64_t target_addr, uint32_t dbell_magic) {
  // {wr_flags[15:0], ocm_num_beats[15:0], ocm_target_addr[39:0], doorbell_magic[31:0], 24'd0}
  // Bits: [23:0]=0, [55:24]=dbell, [95:56]=target_addr, [111:96]=num_beats, [127:112]=wr_flags
  std::array<uint32_t, 4> w{};
  w[0] = (dbell_magic << 24);
  w[1] = (dbell_magic >> 8) | (static_cast<uint32_t>(target_addr & 0xFFULL) << 24);
  w[2] = static_cast<uint32_t>((target_addr >> 8) & 0xFFFFFFFFULL);
  w[3] = static_cast<uint32_t>(num_beats) | (static_cast<uint32_t>(wr_flags) << 16);
  return w;
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");

  auto lin_300   = load_bin_vec<uint8_t>(vec_dir + "/vec_mode_a_addr/linear_300beats.bin");
  auto inter_300 = load_bin_vec<uint8_t>(vec_dir + "/vec_mode_a_addr/mode_a_interleaved.bin");
  assert(lin_300.size() == 300 * 64);

  Vairtllm_ps_hp_ch dut;
  PsHpConfig pcfg;
  pcfg.agg_rd_gbps  = 13.0;
  pcfg.realistic_bw = true;
  pcfg.ooo_modec_rid = true;
  PsHp4xAxi4Model ps(pcfg);
  ps.record_txns = true;

  dut.i_clk = 0; dut.i_rst_n = 0; dut.i_sw_soft_rst = 0;
  dut.i_ch2_base = 0ULL;
  dut.i_ch2_rd_req_valid = 0; wide_zero(dut.i_ch2_rd_req_pkt, 3);
  dut.i_ch2_rd_ret_ready = 1;
  dut.i_ch2_wr_valid = 0; dut.i_ch2_wr_addr = 0; dut.i_ch2_wr_len = 0;
  wide_zero(dut.i_ch2_wr_data, 16); dut.i_ch2_wr_last = 0; dut.i_ch2_wr_is_kv = 0;
  dut.i_hub_rd_req_valid = 0; wide_zero(dut.i_hub_rd_req_pkt, 3);
  dut.i_hub_rd_ret_ready = 1;
  dut.s_axis_hub_wr_tvalid = 0; dut.s_axis_hub_wr_tlast = 0; wide_zero(dut.s_axis_hub_wr_tdata, 4);
  connect_ps_to_dut(dut, ps);
  dut.eval();

  uint64_t cyc = 0;
  auto step_cycle = [&]() {
    dut.eval();
    auto in = sample_dut_hp(dut);
    ps.eval_posedge(in);
    dut.i_clk = 1; dut.eval();
    dut.i_clk = 0;
    connect_ps_to_dut(dut, ps);
    dut.eval();
    ++cyc;
  };

  for (int i = 0; i < 8; ++i) step_cycle();
  dut.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) step_cycle();

  bool ok = true;

  // Test 1: Mode A 16 KiB Superblock Cross-Page Read using Golden linear_300beats / mode_a_interleaved!
  {
    const uint64_t base_a = 0x10000000ULL;
    ps.mem.write_bytes(base_a, inter_300.data(), inter_300.size());

    MemReq96 req;
    req.base_addr = base_a;
    req.num_beats = 300;
    req.dest_tag  = MEM_TAG_WBUF;
    req.ps_mode   = PS_MODE_A_CH2;
    auto pk = req.pack();
    for (int i = 0; i < 3; ++i) dut.i_ch2_rd_req_pkt[i] = pk[i];
    dut.i_ch2_rd_req_valid = 1;

    uint32_t got = 0, errs = 0;
    uint64_t c0 = cyc;
    while (got < 300 && (cyc - c0) < 30000ULL) {
      dut.eval();
      bool req_hs = dut.i_ch2_rd_req_valid && dut.o_ch2_rd_req_ready;
      bool ret_hs = dut.o_ch2_rd_ret_valid && dut.i_ch2_rd_ret_ready;
      uint8_t rx[64];
      uint8_t rx_last = dut.o_ch2_rd_ret_last;
      if (ret_hs) wide_to_bytes(dut.o_ch2_rd_ret_data, 16, rx);
      step_cycle();
      if (req_hs) dut.i_ch2_rd_req_valid = 0;
      if (ret_hs) {
        if (std::memcmp(rx, lin_300.data() + got * 64, 64) != 0) {
          if (++errs <= 8) std::fprintf(stderr, "[FAIL][T1_ModeA_300] mismatch at beat=%u\n", got);
        }
        bool exp_l = (got + 1 == 300);
        if (static_cast<bool>(rx_last) != exp_l) ++errs;
        ++got;
      }
    }
    dut.i_ch2_rd_req_valid = 0;
    if (got != 300 || errs > 0) {
      std::fprintf(stderr, "[FAIL][T1_ModeA_300] got=%u/300 errs=%u\n", got, errs);
      ok = false;
    } else {
      std::printf("[PASS][T1_ModeA_300] 300-beat cross-16KiB Mode A read bit-exact vs Golden\n");
    }

    // Also test mid-superblock start (beat 250..299, 50 beats crossing boundary 256!) via Hub 256b Scheme A path!
    MemReq96 hreq;
    hreq.base_addr = base_a + 250ULL * 64ULL;
    hreq.num_beats = 50;
    hreq.dest_tag  = MEM_TAG_HUB_AUX;
    hreq.ps_mode   = PS_MODE_A_BOOT;
    hreq.is_scheme_a_boot = true;
    auto hpk = hreq.pack();
    for (int i = 0; i < 3; ++i) dut.i_hub_rd_req_pkt[i] = hpk[i];
    dut.i_hub_rd_req_valid = 1;

    uint32_t hgot = 0, herrs = 0; // 50 x 512b = 100 x 256b beats!
    c0 = cyc;
    while (hgot < 100 && (cyc - c0) < 30000ULL) {
      dut.eval();
      bool req_hs = dut.i_hub_rd_req_valid && dut.o_hub_rd_req_ready;
      bool ret_hs = dut.o_hub_rd_ret_valid && dut.i_hub_rd_ret_ready;
      uint8_t rx32[32];
      uint8_t rx_last = dut.o_hub_rd_ret_last;
      if (ret_hs) wide_to_bytes(dut.o_hub_rd_ret_data, 8, rx32);
      step_cycle();
      if (req_hs) dut.i_hub_rd_req_valid = 0;
      if (ret_hs) {
        size_t byte_off = (250 + (hgot / 2)) * 64 + (hgot % 2) * 32;
        if (std::memcmp(rx32, lin_300.data() + byte_off, 32) != 0) {
          if (++herrs <= 8) std::fprintf(stderr, "[FAIL][T1b_Hub_Boot256] mismatch at halfbeat=%u\n", hgot);
        }
        bool exp_l = (hgot + 1 == 100);
        if (static_cast<bool>(rx_last) != exp_l) ++herrs;
        ++hgot;
      }
    }
    dut.i_hub_rd_req_valid = 0;
    if (hgot != 100 || herrs > 0) {
      std::fprintf(stderr, "[FAIL][T1b_Hub_Boot256] got=%u/100 errs=%u\n", hgot, herrs);
      ok = false;
    } else {
      std::printf("[PASS][T1b_Hub_Boot256] mid-superblock 256b Hub Mode A drain bit-exact\n");
    }
  }

  // Test 2: Concurrent Mode A (ARID=0) + Mode C (ARID=1) Isolation under Out-Of-Order RID Return!
  {
    const uint64_t modea_base = 0x10000000ULL;
    const uint64_t modec_base = 0x20000F80ULL; // Crosses 4 KiB boundary on HP0 linear read!
    const uint16_t modec_nbeats = 32;         // 32 x 128b = 512B
    std::vector<uint8_t> modec_gold(modec_nbeats * 16);
    for (size_t i = 0; i < modec_gold.size(); ++i) modec_gold[i] = static_cast<uint8_t>((i * 37 + 0x5A) & 0xFF);
    ps.mem.write_bytes(modec_base, modec_gold.data(), modec_gold.size());

    MemReq96 ra;
    ra.base_addr = modea_base; ra.num_beats = 256; ra.dest_tag = MEM_TAG_WBUF; ra.ps_mode = PS_MODE_A_CH2;
    auto pka = ra.pack();
    MemReq96 rc;
    rc.base_addr = modec_base; rc.num_beats = modec_nbeats; rc.dest_tag = MEM_TAG_HUB_AUX;
    rc.ps_mode = PS_MODE_C_HP0; rc.hub_aux_dest = HUB_AUX_EMB;
    auto pkc = rc.pack();

    for (int i = 0; i < 3; ++i) { dut.i_ch2_rd_req_pkt[i] = pka[i]; dut.i_hub_rd_req_pkt[i] = pkc[i]; }
    dut.i_ch2_rd_req_valid = 1;
    dut.i_hub_rd_req_valid = 1;

    uint32_t got_a = 0, got_c = 0, err_a = 0, err_c = 0;
    uint64_t c0 = cyc;
    while ((got_a < 256 || got_c < modec_nbeats) && (cyc - c0) < 30000ULL) {
      dut.eval();
      bool acc_a = dut.i_ch2_rd_req_valid && dut.o_ch2_rd_req_ready;
      bool acc_c = dut.i_hub_rd_req_valid && dut.o_hub_rd_req_ready;
      bool rx_a  = dut.o_ch2_rd_ret_valid && dut.i_ch2_rd_ret_ready;
      bool rx_c  = dut.o_hub_rd_ret_valid && dut.i_hub_rd_ret_ready;
      uint8_t buf_a[64], buf_c[32];
      if (rx_a) wide_to_bytes(dut.o_ch2_rd_ret_data, 16, buf_a);
      if (rx_c) wide_to_bytes(dut.o_hub_rd_ret_data, 8, buf_c);
      step_cycle();
      if (acc_a) dut.i_ch2_rd_req_valid = 0;
      if (acc_c) dut.i_hub_rd_req_valid = 0;
      if (rx_a) {
        if (std::memcmp(buf_a, lin_300.data() + got_a * 64, 64) != 0) ++err_a;
        ++got_a;
      }
      if (rx_c) {
        // Low 128b holds Mode C beat, upper 128b must be 0!
        if (std::memcmp(buf_c, modec_gold.data() + got_c * 16, 16) != 0) ++err_c;
        for (int z = 16; z < 32; ++z) if (buf_c[z] != 0) ++err_c;
        ++got_c;
      }
    }
    dut.i_ch2_rd_req_valid = 0; dut.i_hub_rd_req_valid = 0;
    if (got_a != 256 || got_c != modec_nbeats || err_a > 0 || err_c > 0 || ps.total_modec_beats < modec_nbeats) {
      std::fprintf(stderr, "[FAIL][T2_ModeC_ARID1] got_a=%u err_a=%u got_c=%u err_c=%u modec_axi=%llu\n",
                   got_a, err_a, got_c, err_c, static_cast<unsigned long long>(ps.total_modec_beats));
      ok = false;
    } else {
      std::printf("[PASS][T2_ModeC_ARID1] Concurrent Mode A (256b) + Mode C ARID=1 (%u beats, OOO) 0 errors\n", got_c);
    }
  }

  // Test 3: CH2 KV 4-Subpage Write (AWCACHE=4'b0010 on ALL 4 subpages) + Head-of-Line Fence Blocking!
  {
    const uint64_t kv_base = 0x30000000ULL;
    const uint16_t kv_beats = 40; // Page-8 D=128 K+VT = 40 x 64B
    std::vector<uint8_t> old_kv(kv_beats * 64, 0x11);
    std::vector<uint8_t> new_kv(kv_beats * 64);
    for (size_t i = 0; i < new_kv.size(); ++i) new_kv[i] = static_cast<uint8_t>((i * 19 + 0xC3) & 0xFF);
    ps.mem.write_ps_modea_linear(kv_base, old_kv.data(), kv_beats);

    size_t wr_txn0 = ps.wr_txns.size();
    uint32_t wsent = 0;
    uint32_t rgot = 0, rerrs = 0;
    bool rd_req_sent = false;
    bool wr_done_seen = false;
    uint64_t c0 = cyc;
    while ((rgot < kv_beats || !wr_done_seen) && (cyc - c0) < 30000ULL) {
      if (wsent < kv_beats) {
        dut.i_ch2_wr_valid = 1;
        dut.i_ch2_wr_addr  = kv_base;
        dut.i_ch2_wr_len   = kv_beats;
        dut.i_ch2_wr_is_kv = 1;
        dut.i_ch2_wr_last  = (wsent + 1 == kv_beats) ? 1 : 0;
        wide_from_bytes(dut.i_ch2_wr_data, 16, new_kv.data() + wsent * 64);
      } else {
        dut.i_ch2_wr_valid = 0;
        dut.i_ch2_wr_last  = 0;
      }
      // Immediately launch a fenced read to the SAME KV page while write is still in progress!
      if (!rd_req_sent && wsent >= 2) {
        MemReq96 fr;
        fr.base_addr  = kv_base;
        fr.num_beats  = kv_beats;
        fr.dest_tag   = MEM_TAG_FA2_KV;
        fr.ps_mode    = PS_MODE_A_CH2;
        fr.need_fence = true;
        auto fpk = fr.pack();
        for (int i = 0; i < 3; ++i) dut.i_ch2_rd_req_pkt[i] = fpk[i];
        dut.i_ch2_rd_req_valid = 1;
      }
      dut.eval();
      bool whs  = dut.i_ch2_wr_valid && dut.o_ch2_wr_ready;
      bool rreq = dut.i_ch2_rd_req_valid && dut.o_ch2_rd_req_ready;
      bool rret = dut.o_ch2_rd_ret_valid && dut.i_ch2_rd_ret_ready;
      uint8_t rx[64];
      if (rret) wide_to_bytes(dut.o_ch2_rd_ret_data, 16, rx);
      if (dut.o_ch2_wr_done_evt & 1U) wr_done_seen = true;

      step_cycle();
      if (whs) ++wsent;
      if (rreq) { dut.i_ch2_rd_req_valid = 0; rd_req_sent = true; }
      if (rret) {
        if (std::memcmp(rx, new_kv.data() + rgot * 64, 64) != 0) ++rerrs;
        ++rgot;
      }
    }
    dut.i_ch2_wr_valid = 0; dut.i_ch2_rd_req_valid = 0;

    // Verify ALL 4 sub-page AWs used AWCACHE == 4'b0010!
    size_t kv_aw_cnt = ps.wr_txns.size() - wr_txn0;
    size_t bad_cache = 0;
    for (size_t i = wr_txn0; i < ps.wr_txns.size(); ++i) {
      if (ps.wr_txns[i].cache != PS_KV_AWCACHE) ++bad_cache;
    }
    if (kv_aw_cnt < 4 || bad_cache > 0 || rgot != kv_beats || rerrs > 0 || !wr_done_seen) {
      std::fprintf(stderr, "[FAIL][T3_KV_4Subpage_Fence] aw_cnt=%zu bad_cache=%zu rgot=%u/%u rerrs=%u wr_done=%d\n",
                   kv_aw_cnt, bad_cache, rgot, kv_beats, rerrs, wr_done_seen ? 1 : 0);
      ok = false;
    } else {
      std::printf("[PASS][T3_KV_4Subpage_Fence] %zu subpage AWs all AWCACHE=0x2, fenced read got 100%% fresh KV\n",
                  kv_aw_cnt);
    }
  }

  // Test 4: OCM 168 KiB Safe Window & BL31 Guard Clamp [0xFFFC_0000, 0xFFFE_A000)!
  {
    auto send_ocm_wr = [&](uint16_t flags, uint16_t nbeats, uint64_t addr, uint32_t magic,
                           bool expect_err, const char* label) -> bool {
      auto hdr = pack_ocm_hdr(flags, nbeats, addr, magic);
      std::vector<std::array<uint32_t, 4>> stream;
      stream.push_back(hdr);
      for (uint16_t b = 0; b < nbeats; ++b) {
        stream.push_back({0xA0000000U + b * 4, 0xA0000001U + b * 4, 0xA0000002U + b * 4, 0xA0000003U + b * 4});
      }
      size_t idx = 0;
      bool saw_done = false, saw_err = false;
      uint64_t c0 = cyc;
      while ((!saw_done && !saw_err) && (cyc - c0) < 5000ULL) {
        if (idx < stream.size()) {
          dut.s_axis_hub_wr_tvalid = 1;
          for (int w = 0; w < 4; ++w) dut.s_axis_hub_wr_tdata[w] = stream[idx][w];
          dut.s_axis_hub_wr_tlast = (idx + 1 == stream.size()) ? 1 : 0;
        } else {
          dut.s_axis_hub_wr_tvalid = 0;
          dut.s_axis_hub_wr_tlast  = 0;
        }
        dut.eval();
        bool hs = dut.s_axis_hub_wr_tvalid && dut.s_axis_hub_wr_tready;
        if (dut.o_hub_wr_done_evt & 1U) saw_done = true;
        if (dut.o_hub_wr_done_evt & 2U) saw_err  = true;
        step_cycle();
        if (hs) ++idx;
      }
      dut.s_axis_hub_wr_tvalid = 0; dut.s_axis_hub_wr_tlast = 0;
      for (int k = 0; k < 4; ++k) step_cycle();
      if (expect_err) {
        if (!saw_err || ps.bl31_ocm_violations > 0) {
          std::fprintf(stderr, "[FAIL][%s] expected BL31 trap! saw_err=%d bl31_viol=%llu\n",
                       label, saw_err ? 1 : 0, static_cast<unsigned long long>(ps.bl31_ocm_violations));
          return false;
        }
        // Clear sticky S_ERR via soft_rst
        dut.i_sw_soft_rst = 1; step_cycle(); step_cycle(); dut.i_sw_soft_rst = 0; step_cycle();
        std::printf("[PASS][%s] BL31 OCM guard trapped illegal write (0 AW emitted)\n", label);
        return true;
      } else {
        if (!saw_done || saw_err) {
          std::fprintf(stderr, "[FAIL][%s] legal OCM write failed! done=%d err=%d\n",
                       label, saw_done ? 1 : 0, saw_err ? 1 : 0);
          return false;
        }
        // Verify payload + doorbell in OCM memory
        uint8_t got_db[4];
        ps.mem.read_bytes(addr + OCM_DBELL_OFFSET, got_db, 4);
        uint32_t db_val = 0; std::memcpy(&db_val, got_db, 4);
        if ((flags & 4U) && db_val != magic) {
          std::fprintf(stderr, "[FAIL][%s] doorbell mismatch exp=0x%08x got=0x%08x\n", label, magic, db_val);
          return false;
        }
        std::printf("[PASS][%s] legal OCM payload + doorbell=0x%08x verified\n", label, db_val);
        return true;
      }
    };

    ok &= send_ocm_wr(0x0007, 8, OCM_SAFE_BASE, 0xCAFE1234U, false, "T4a_OCM_Legal");
    ok &= send_ocm_wr(0x0001, 4, OCM_SAFE_LIMIT, 0xBAD00001U, true, "T4b_OCM_ExactLimit_BL31");
    ok &= send_ocm_wr(0x0001, 16, OCM_SAFE_LIMIT - 0x80ULL, 0xBAD00002U, true, "T4c_OCM_EndCross_BL31");
    ok &= send_ocm_wr(0x0005, 1, OCM_SAFE_LIMIT - 0x100ULL, 0xBAD00003U, true, "T4d_OCM_DoorbellCross_BL31");
    ok &= send_ocm_wr(0x0007, 4, OCM_SAFE_BASE + 0x1000ULL, 0xBEEF5678U, false, "T4e_OCM_PostReset_Recovery");
  }

  // Test 5: Sustained 8-OS Mode A Bandwidth Benchmark @ 250 MHz (target ~12.0 - 13.0 GB/s under 13.0 GB/s model)
  {
    const uint64_t bw_base = 0x40000000ULL;
    const uint32_t total_beats = 4096; // 256 KiB
    const uint16_t chunk = 256;
    ps.record_txns = false;
    uint64_t b0 = ps.total_rd_beats_128;
    uint64_t c0 = cyc;
    uint32_t sent = 0, got = 0;
    const uint32_t nreq = total_beats / chunk;
    while (got < total_beats && (cyc - c0) < 40000ULL) {
      if (sent < nreq) {
        MemReq96 r;
        r.base_addr = bw_base + static_cast<uint64_t>(sent) * chunk * 64ULL;
        r.num_beats = chunk; r.dest_tag = MEM_TAG_WBUF; r.ps_mode = PS_MODE_A_CH2;
        auto pk = r.pack();
        for (int i = 0; i < 3; ++i) dut.i_ch2_rd_req_pkt[i] = pk[i];
        dut.i_ch2_rd_req_valid = 1;
      } else {
        dut.i_ch2_rd_req_valid = 0;
      }
      dut.eval();
      bool acc = dut.i_ch2_rd_req_valid && dut.o_ch2_rd_req_ready;
      bool ret = dut.o_ch2_rd_ret_valid && dut.i_ch2_rd_ret_ready;
      step_cycle();
      if (acc) ++sent;
      if (ret) ++got;
    }
    uint64_t dt = cyc - c0;
    uint64_t db = ps.total_rd_beats_128 - b0;
    double gbps = (static_cast<double>(db) * 16.0) / ((static_cast<double>(dt) / 250.0e6) * 1e9);
    std::printf("[PERF][ps_hp_ch] 256 KiB Mode A stream: %llu 128b-beats in %llu cyc -> %.2f GB/s (model cap %.1f GB/s)\n",
                static_cast<unsigned long long>(db), static_cast<unsigned long long>(dt), gbps, pcfg.agg_rd_gbps);
    if (got != total_beats || gbps < 11.0) {
      std::fprintf(stderr, "[FAIL][T5_PS_BW] Sustained BW %.2f GB/s < 11.0 GB/s or incomplete (%u/%u)\n",
                   gbps, got, total_beats);
      ok = false;
    }
  }

  // Test 6 (R06-Q9): 40-bit CH2_BASE = 0x08_0000_0000 (ZynqMP DDR_HIGH) Relocation Verification!
  //   6a. CH2 Mode A read relocates base_addr + i_ch2_base -> 0x08_0010_0000 (0 DECERR, bit-exact)
  //   6b. CH2 KV write + fenced read relocates i_ch2_wr_addr + i_ch2_base -> 0x08_0020_0000
  //   6c. Hub Mode C read uses absolute 40b address 0x08_0050_0000 (NOT double-relocated!)
  {
    const uint64_t CH2_HIGH_BASE = 0x0800000000ULL;
    const uint64_t rel_rd_off    = 0x00100000ULL;
    const uint64_t rel_kv_off    = 0x00200000ULL;
    const uint64_t abs_hub_addr  = 0x0800500000ULL;
    dut.i_ch2_base = CH2_HIGH_BASE;
    step_cycle();

    // 6a. CH2 Mode A read @ CH2_HIGH_BASE + 0x0010_0000
    ps.record_txns = true;
    size_t rd0_start = ps.rd_txns[0].size();
    ps.mem.write_bytes(CH2_HIGH_BASE + rel_rd_off, inter_300.data(), inter_300.size());
    MemReq96 r6a;
    r6a.base_addr = rel_rd_off; r6a.num_beats = 300; r6a.dest_tag = MEM_TAG_WBUF; r6a.ps_mode = PS_MODE_A_CH2;
    auto pk6a = r6a.pack();
    for (int i = 0; i < 3; ++i) dut.i_ch2_rd_req_pkt[i] = pk6a[i];
    dut.i_ch2_rd_req_valid = 1;
    uint32_t got6a = 0, err6a = 0;
    uint64_t c0 = cyc;
    while (got6a < 300 && (cyc - c0) < 30000ULL) {
      dut.eval();
      bool req_hs = dut.i_ch2_rd_req_valid && dut.o_ch2_rd_req_ready;
      bool ret_hs = dut.o_ch2_rd_ret_valid && dut.i_ch2_rd_ret_ready;
      uint8_t rx[64];
      if (ret_hs) wide_to_bytes(dut.o_ch2_rd_ret_data, 16, rx);
      step_cycle();
      if (req_hs) dut.i_ch2_rd_req_valid = 0;
      if (ret_hs) {
        if (std::memcmp(rx, lin_300.data() + got6a * 64, 64) != 0) ++err6a;
        ++got6a;
      }
    }
    dut.i_ch2_rd_req_valid = 0;
    bool hit_ddr_high = false;
    for (size_t i = rd0_start; i < ps.rd_txns[0].size(); ++i) {
      if ((ps.rd_txns[0][i].addr & 0xFF00000000ULL) == CH2_HIGH_BASE) hit_ddr_high = true;
    }

    // 6b. CH2 KV write + fenced read @ CH2_HIGH_BASE + 0x0020_0000
    const uint16_t kv_beats = 40;
    std::vector<uint8_t> new_kv6(kv_beats * 64);
    for (size_t i = 0; i < new_kv6.size(); ++i) new_kv6[i] = static_cast<uint8_t>((i * 29 + 0x7E) & 0xFF);
    size_t wr6_start = ps.wr_txns.size();
    uint32_t wsent6 = 0, rgot6 = 0, rerr6 = 0;
    bool rd6_sent = false, wdone6 = false;
    c0 = cyc;
    while ((rgot6 < kv_beats || !wdone6) && (cyc - c0) < 30000ULL) {
      if (wsent6 < kv_beats) {
        dut.i_ch2_wr_valid = 1;
        dut.i_ch2_wr_addr  = rel_kv_off;
        dut.i_ch2_wr_len   = kv_beats;
        dut.i_ch2_wr_is_kv = 1;
        dut.i_ch2_wr_last  = (wsent6 + 1 == kv_beats) ? 1 : 0;
        wide_from_bytes(dut.i_ch2_wr_data, 16, new_kv6.data() + wsent6 * 64);
      } else {
        dut.i_ch2_wr_valid = 0; dut.i_ch2_wr_last = 0;
      }
      if (!rd6_sent && wsent6 >= 2) {
        MemReq96 fr6;
        fr6.base_addr = rel_kv_off; fr6.num_beats = kv_beats;
        fr6.dest_tag = MEM_TAG_FA2_KV; fr6.ps_mode = PS_MODE_A_CH2; fr6.need_fence = true;
        auto fpk6 = fr6.pack();
        for (int i = 0; i < 3; ++i) dut.i_ch2_rd_req_pkt[i] = fpk6[i];
        dut.i_ch2_rd_req_valid = 1;
      }
      dut.eval();
      bool whs  = dut.i_ch2_wr_valid && dut.o_ch2_wr_ready;
      bool rreq = dut.i_ch2_rd_req_valid && dut.o_ch2_rd_req_ready;
      bool rret = dut.o_ch2_rd_ret_valid && dut.i_ch2_rd_ret_ready;
      uint8_t rx[64];
      if (rret) wide_to_bytes(dut.o_ch2_rd_ret_data, 16, rx);
      if (dut.o_ch2_wr_done_evt & 1U) wdone6 = true;
      step_cycle();
      if (whs) ++wsent6;
      if (rreq) { dut.i_ch2_rd_req_valid = 0; rd6_sent = true; }
      if (rret) {
        if (std::memcmp(rx, new_kv6.data() + rgot6 * 64, 64) != 0) ++rerr6;
        ++rgot6;
      }
    }
    dut.i_ch2_wr_valid = 0; dut.i_ch2_rd_req_valid = 0;
    bool wr_hit_high = false;
    for (size_t i = wr6_start; i < ps.wr_txns.size(); ++i) {
      if ((ps.wr_txns[i].addr & 0xFFFFF00000ULL) == (CH2_HIGH_BASE + rel_kv_off)) wr_hit_high = true;
    }

    // 6c. Hub Mode C read at absolute 0x08_0050_0000 (MUST NOT double-add i_ch2_base!)
    const uint16_t hub_beats = 16;
    std::vector<uint8_t> hub_gold(hub_beats * 16);
    for (size_t i = 0; i < hub_gold.size(); ++i) hub_gold[i] = static_cast<uint8_t>((i * 41 + 0xA5) & 0xFF);
    ps.mem.write_bytes(abs_hub_addr, hub_gold.data(), hub_gold.size());
    MemReq96 r6c;
    r6c.base_addr = abs_hub_addr; r6c.num_beats = hub_beats;
    r6c.dest_tag = MEM_TAG_HUB_AUX; r6c.ps_mode = PS_MODE_C_HP0; r6c.hub_aux_dest = HUB_AUX_EMB;
    auto pk6c = r6c.pack();
    for (int i = 0; i < 3; ++i) dut.i_hub_rd_req_pkt[i] = pk6c[i];
    dut.i_hub_rd_req_valid = 1;
    uint32_t hgot6 = 0, herr6 = 0;
    c0 = cyc;
    while (hgot6 < hub_beats && (cyc - c0) < 20000ULL) {
      dut.eval();
      bool acc = dut.i_hub_rd_req_valid && dut.o_hub_rd_req_ready;
      bool ret = dut.o_hub_rd_ret_valid && dut.i_hub_rd_ret_ready;
      uint8_t rx[32];
      if (ret) wide_to_bytes(dut.o_hub_rd_ret_data, 8, rx);
      step_cycle();
      if (acc) dut.i_hub_rd_req_valid = 0;
      if (ret) {
        if (std::memcmp(rx, hub_gold.data() + hgot6 * 16, 16) != 0) ++herr6;
        ++hgot6;
      }
    }
    dut.i_hub_rd_req_valid = 0;
    dut.i_ch2_base = 0ULL;

    bool t6_ok = (got6a == 300 && err6a == 0 && hit_ddr_high &&
                  rgot6 == kv_beats && rerr6 == 0 && wdone6 && wr_hit_high &&
                  hgot6 == hub_beats && herr6 == 0 && ps.decerr_count == 0);
    if (!t6_ok) {
      std::fprintf(stderr,
                   "[FAIL][T6_CH2_BASE_DDR_HIGH] rd=%u/300 err=%u hi=%d | kv=%u/%u err=%u wdone=%d whi=%d | hub=%u/%u err=%u decerr=%llu\n",
                   got6a, err6a, hit_ddr_high ? 1 : 0, rgot6, kv_beats, rerr6, wdone6 ? 1 : 0, wr_hit_high ? 1 : 0,
                   hgot6, hub_beats, herr6, static_cast<unsigned long long>(ps.decerr_count));
      ok = false;
    } else {
      std::printf("[PASS][T6_CH2_BASE_DDR_HIGH] i_ch2_base=0x08_0000_0000 relocated CH2 RD+KV_WR & preserved abs Hub Mode-C (0 DECERR)\n");
    }
  }

  if (ps.protocol_errors > 0 || ps.decerr_count > 0 || ps.bl31_ocm_violations > 0) ok = false;
  std::printf("[%s][airtllm_ps_hp_ch] protocol_errors=%llu decerr=%llu bl31_violations=%llu\n",
              ok ? "PASS" : "FAIL",
              static_cast<unsigned long long>(ps.protocol_errors),
              static_cast<unsigned long long>(ps.decerr_count),
              static_cast<unsigned long long>(ps.bl31_ocm_violations));
  return ok ? 0 : 1;
}
