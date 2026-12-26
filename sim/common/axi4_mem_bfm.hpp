#ifndef AIRTLLM_AXI4_MEM_BFM_HPP
#define AIRTLLM_AXI4_MEM_BFM_HPP

#include "airtllm_sim_common.hpp"
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

namespace airtllm_sim {

// ============================================================================
// Sparse 4 KiB Paged Memory Backing Store (supports full 40-bit address space)
// + Zero-copy read-only mmap backing with Copy-on-Write 4 KiB dirty overlay
//   (enables 5+ GB real LLM weights in < 300 MB RSS with zero swap!).
// ============================================================================
class SparseMemory {
public:
  static constexpr uint64_t PAGE_SIZE = 4096ULL;
  static constexpr uint64_t PAGE_MASK = PAGE_SIZE - 1ULL;

  SparseMemory() = default;
  ~SparseMemory() { unmap_all(); }
  SparseMemory(const SparseMemory&) = delete;
  SparseMemory& operator=(const SparseMemory&) = delete;

  void clear_dirty() { pages_.clear(); }
  void clear() { pages_.clear(); unmap_all(); }
  size_t dirty_page_count() const { return pages_.size(); }

  // Mount a read-only file into the address space with zero RAM copy.
  // If pl_mig_swap == true, file holds linear bytes and reads/COW map via addr[15]<->addr[12]
  // (a pure 4 KiB page involution; base_addr must be 64 KiB aligned).
  uint64_t add_mmap_file(uint64_t base_addr, const std::string& path,
                         bool pl_mig_swap = false, uint64_t file_offset = 0,
                         uint64_t map_len = 0) {
    assert(!pl_mig_swap || ((base_addr & 0xFFFFULL) == 0ULL));
    int fd = ::open(path.c_str(), O_RDONLY);
    if (fd < 0) {
      std::fprintf(stderr, "[ERROR][SparseMemory] Cannot open mmap file: %s\n", path.c_str());
      std::exit(2);
    }
    struct stat st{};
    if (::fstat(fd, &st) != 0) {
      ::close(fd);
      std::fprintf(stderr, "[ERROR][SparseMemory] Cannot fstat mmap file: %s\n", path.c_str());
      std::exit(2);
    }
    uint64_t fsz = static_cast<uint64_t>(st.st_size);
    if (file_offset > fsz) {
      ::close(fd);
      std::fprintf(stderr, "[ERROR][SparseMemory] file_offset > size for %s\n", path.c_str());
      std::exit(2);
    }
    uint64_t eff_len = (map_len == 0) ? (fsz - file_offset) : std::min(map_len, fsz - file_offset);
    if (eff_len == 0) {
      ::close(fd);
      return 0;
    }
    uint64_t aligned_off = file_offset & ~PAGE_MASK;
    uint64_t delta       = file_offset - aligned_off;
    size_t   raw_len     = static_cast<size_t>(eff_len + delta);
    void*    raw_ptr     = ::mmap(nullptr, raw_len, PROT_READ, MAP_SHARED, fd,
                                  static_cast<off_t>(aligned_off));
    if (raw_ptr == MAP_FAILED) {
      ::close(fd);
      std::fprintf(stderr, "[ERROR][SparseMemory] mmap failed for %s (%zu B)\n", path.c_str(), raw_len);
      std::exit(2);
    }
    MmapRegion reg;
    reg.base_addr   = base_addr;
    reg.len         = eff_len;
    reg.raw_ptr     = raw_ptr;
    reg.data        = static_cast<const uint8_t*>(raw_ptr) + delta;
    reg.raw_len     = raw_len;
    reg.fd          = fd;
    reg.pl_mig_swap = pl_mig_swap;
    mmaps_.push_back(reg);
    return eff_len;
  }

  void write_bytes(uint64_t addr, const uint8_t* data, size_t len) {
    size_t off = 0;
    while (off < len) {
      uint64_t cur = addr + off;
      uint64_t pg_idx = cur >> 12;
      size_t pg_off = static_cast<size_t>(cur & PAGE_MASK);
      size_t chunk = std::min(len - off, static_cast<size_t>(PAGE_SIZE) - pg_off);
      auto& pg = get_or_create_dirty_page(pg_idx, (pg_off == 0 && chunk == PAGE_SIZE));
      std::memcpy(pg.data() + pg_off, data + off, chunk);
      off += chunk;
    }
  }

  void write_bytes_strobed(uint64_t addr, const uint8_t* data, uint64_t strb, size_t len) {
    if (strb == 0ULL) return;
    // Fast path for contiguous full-beat write inside a single 4 KiB page
    if (len == 64 && strb == ~0ULL && ((addr & PAGE_MASK) + 64ULL <= PAGE_SIZE)) {
      auto& pg = get_or_create_dirty_page(addr >> 12, false);
      std::memcpy(pg.data() + static_cast<size_t>(addr & PAGE_MASK), data, 64);
      return;
    }
    if (len == 16 && (strb & 0xFFFFULL) == 0xFFFFULL && ((addr & PAGE_MASK) + 16ULL <= PAGE_SIZE)) {
      auto& pg = get_or_create_dirty_page(addr >> 12, false);
      std::memcpy(pg.data() + static_cast<size_t>(addr & PAGE_MASK), data, 16);
      return;
    }
    for (size_t i = 0; i < len; ++i) {
      if ((strb >> i) & 1ULL) {
        uint64_t cur = addr + i;
        auto& pg = get_or_create_dirty_page(cur >> 12, false);
        pg[static_cast<size_t>(cur & PAGE_MASK)] = data[i];
      }
    }
  }

  void read_bytes(uint64_t addr, uint8_t* data, size_t len) const {
    size_t off = 0;
    while (off < len) {
      uint64_t cur = addr + off;
      uint64_t pg_idx = cur >> 12;
      size_t pg_off = static_cast<size_t>(cur & PAGE_MASK);
      size_t chunk = std::min(len - off, static_cast<size_t>(PAGE_SIZE) - pg_off);
      auto it = pages_.find(pg_idx);
      if (it != pages_.end()) {
        std::memcpy(data + off, it->second.data() + pg_off, chunk);
      } else {
        read_from_mmaps(cur, data + off, chunk);
      }
      off += chunk;
    }
  }

  // Write linear bytes into PL MIG physical address space using addr[15]<->addr[12] swap
  void write_pl_mig_linear(uint64_t linear_base, const uint8_t* data, size_t len) {
    assert((linear_base & 63ULL) == 0ULL && (len & 63ULL) == 0ULL);
    for (size_t off = 0; off < len; off += 64) {
      uint64_t phys = pl_mig_bank_swap(linear_base + off);
      write_bytes(phys, data + off, 64);
    }
  }

  void read_pl_mig_linear(uint64_t linear_base, uint8_t* data, size_t len) const {
    assert((linear_base & 63ULL) == 0ULL && (len & 63ULL) == 0ULL);
    for (size_t off = 0; off < len; off += 64) {
      uint64_t phys = pl_mig_bank_swap(linear_base + off);
      read_bytes(phys, data + off, 64);
    }
  }

  // Write linear 512b beats into PS DDR4 Mode A 16 KiB superblock interleaved layout
  void write_ps_modea_linear(uint64_t base_addr, const uint8_t* data, size_t num_beats_64b) {
    assert((base_addr & 0x3FFFULL) == 0ULL);
    for (size_t b = 0; b < num_beats_64b; ++b) {
      for (uint8_t lane = 0; lane < 4; ++lane) {
        uint64_t hp_a = modea_hp_addr(base_addr, static_cast<uint32_t>(b), lane);
        write_bytes(hp_a, data + b * 64 + lane * 16, 16);
      }
    }
  }

  void read_ps_modea_linear(uint64_t base_addr, uint8_t* data, size_t num_beats_64b) const {
    assert((base_addr & 0x3FFFULL) == 0ULL);
    for (size_t b = 0; b < num_beats_64b; ++b) {
      for (uint8_t lane = 0; lane < 4; ++lane) {
        uint64_t hp_a = modea_hp_addr(base_addr, static_cast<uint32_t>(b), lane);
        read_bytes(hp_a, data + b * 64 + lane * 16, 16);
      }
    }
  }

private:
  struct MmapRegion {
    uint64_t       base_addr   = 0;
    uint64_t       len         = 0;
    void*          raw_ptr     = nullptr;
    const uint8_t* data        = nullptr;
    size_t         raw_len     = 0;
    int            fd          = -1;
    bool           pl_mig_swap = false;
  };

  void unmap_all() {
    for (auto& r : mmaps_) {
      if (r.raw_ptr != nullptr && r.raw_ptr != MAP_FAILED) {
        ::munmap(r.raw_ptr, r.raw_len);
      }
      if (r.fd >= 0) {
        ::close(r.fd);
      }
    }
    mmaps_.clear();
  }

  void read_from_mmaps(uint64_t phys_addr, uint8_t* dst, size_t chunk) const {
    // Check newest-mounted region first (allows overriding earlier regions cleanly)
    for (auto it = mmaps_.rbegin(); it != mmaps_.rend(); ++it) {
      const auto& r = *it;
      uint64_t lookup = r.pl_mig_swap ? pl_mig_bank_swap(phys_addr) : phys_addr;
      if (lookup >= r.base_addr && lookup < r.base_addr + r.len) {
        uint64_t rel   = lookup - r.base_addr;
        size_t   avail = static_cast<size_t>(std::min<uint64_t>(chunk, r.len - rel));
        std::memcpy(dst, r.data + rel, avail);
        if (avail < chunk) std::memset(dst + avail, 0, chunk - avail);
        return;
      }
    }
    std::memset(dst, 0, chunk);
  }

  std::array<uint8_t, PAGE_SIZE>& get_or_create_dirty_page(uint64_t pg_idx, bool full_overwrite) {
    auto it = pages_.find(pg_idx);
    if (it != pages_.end()) return it->second;
    auto& pg = pages_[pg_idx];
    if (!full_overwrite && !mmaps_.empty()) {
      read_from_mmaps(pg_idx << 12, pg.data(), PAGE_SIZE);
    } else if (!full_overwrite) {
      pg.fill(0);
    }
    return pg;
  }

  std::unordered_map<uint64_t, std::array<uint8_t, PAGE_SIZE>> pages_;
  std::vector<MmapRegion> mmaps_;
};

// ============================================================================
// Realistic F002 PL DDR4 MIG Channel Model (512-bit, 300.12 MHz, 16-OS)
// - Calibrated to F002 sustained ~18.0 GB/s (~50 cyc read latency, 16-OS)
// - Enforces strict AXI4 4 KiB boundary & size/burst checks
// - Supports optional error injection & random stall stress
// ============================================================================
struct PlMigConfig {
  std::string name          = "MIG0";
  double      clk_mhz             = 300.12;
  double      target_gbps         = 18.0;   // Shared R+W active DDR4 bucket (minus tRFC/tWTR/row-miss -> ~16.7 GB/s seq, ~14 GB/s scattered)
  uint32_t    rd_lat_cyc          = 50;     // ~166 ns read latency
  uint32_t    wr_lat_cyc          = 28;     // BRESP latency after WLAST
  uint32_t    max_rd_os           = 16;     // 16 outstanding read transactions
  uint32_t    max_wr_os           = 8;
  uint32_t    row_miss_cyc        = 18;     // Extra tRP+tRCD latency on same-bank row conflict
  double      row_miss_token_cost = 2.5;    // Bandwidth loss (beat-equivs) on bank row conflict
  double      trefi_us            = 7.8;    // DDR4 periodic auto-refresh interval (7.8 us -> ~2341 cyc @ 300.12 MHz)
  double      trfc_ns             = 350.0;  // DDR4 refresh pause (350 ns -> ~105 cyc @ 300.12 MHz, ~4.5% overhead)
  uint32_t    rw_turn_cyc         = 10;     // R<->W bus turnaround penalty (~33 ns = 10 MIG cyc)
  bool        realistic_bw        = true;   // If false, ideal 1 beat/cyc zero-stall
  bool        random_stall        = false;  // Aggressive random AR/AW/W/R backpressure stress
  uint32_t    seed                = 0x13572468U;
};

struct ObservedAxiTxn {
  bool     is_write = false;
  uint8_t  id       = 0;
  uint64_t addr     = 0;
  uint8_t  len      = 0;
  uint8_t  size     = 0;
  uint8_t  burst    = 0;
  uint8_t  cache    = 0;
  uint64_t cyc      = 0;
};

class PlMigAxi4Model {
public:
  PlMigConfig cfg;
  SparseMemory mem;

  // Statistics & protocol checks
  uint64_t cyc                 = 0;
  uint64_t total_rd_beats      = 0;
  uint64_t total_wr_beats      = 0;
  uint64_t total_rd_txns       = 0;
  uint64_t total_wr_txns       = 0;
  uint64_t total_rd_lat_sum    = 0;
  uint32_t max_observed_rd_os  = 0;
  uint32_t max_observed_wr_os  = 0;
  uint64_t protocol_errors     = 0;
  uint64_t total_refresh_evts  = 0;
  uint64_t total_rw_turnarounds= 0;
  uint64_t total_row_conflicts = 0;
  bool     inject_next_bresp_err = false;
  bool     record_txns         = false;
  std::vector<ObservedAxiTxn> txns;

  // Exposed slave-side outputs (driven to DUT inputs)
  uint8_t  awready = 1;
  uint8_t  wready  = 1;
  uint8_t  bvalid  = 0;
  uint8_t  bid     = 0;
  uint8_t  bresp   = 0;
  uint8_t  arready = 1;
  uint8_t  rvalid  = 0;
  uint8_t  rid     = 0;
  uint8_t  rresp   = 0;
  uint8_t  rlast   = 0;
  std::array<uint32_t, 16> rdata{};

  explicit PlMigAxi4Model(const PlMigConfig& c = PlMigConfig())
      : cfg(c), rng_(c.seed) {
    // Shared R+W token bucket rate (18.0 GB/s combined F002 PL-MIG DDR4):
    // beats/cycle (64B per beat) = (target_gbps * 1000 / clk_mhz) / 64.0
    beats_per_cyc_ = (cfg.target_gbps * 1000.0 / cfg.clk_mhz) / 64.0;
    if (beats_per_cyc_ > 1.0) beats_per_cyc_ = 1.0;
    trefi_cyc_ = std::max<uint64_t>(100ULL, static_cast<uint64_t>(std::llround(cfg.trefi_us * cfg.clk_mhz)));
    trfc_cyc_  = std::max<uint64_t>(1ULL, static_cast<uint64_t>(std::llround(cfg.trfc_ns * cfg.clk_mhz / 1000.0)));
    next_ref_cyc_ = trefi_cyc_ - (static_cast<uint64_t>(cfg.seed) & 0x1FFULL);
    rw_tokens_ = 4.0;
    open_row_.fill(~0ULL);
  }

  void reset() {
    cyc = 0;
    ar_q_.clear();
    aw_q_.clear();
    b_q_.clear();
    txns.clear();
    rw_tokens_ = 4.0;
    refresh_rem_cyc_ = 0;
    next_ref_cyc_ = trefi_cyc_ - (static_cast<uint64_t>(cfg.seed) & 0x1FFULL);
    bus_dir_ = 0;
    dir_switch_rem_ = 0;
    rd_wait_cyc_ = 0;
    wr_wait_cyc_ = 0;
    open_row_.fill(~0ULL);
    r_holding_ = false;
    b_holding_ = false;
    ar_stab_armed_ = false;
    aw_stab_armed_ = false;
    w_stab_armed_  = false;
    awready = 1;
    wready = 1;
    arready = 1;
    rvalid = 0;
    bvalid = 0;
    rlast = 0;
    rdata.fill(0);
    total_rd_beats = total_wr_beats = total_rd_txns = total_wr_txns = 0;
    total_rd_lat_sum = 0;
    max_observed_rd_os = max_observed_wr_os = 0;
    protocol_errors = 0;
    total_refresh_evts = total_rw_turnarounds = total_row_conflicts = 0;
    inject_next_bresp_err = false;
  }

  // Call right BEFORE posedge (samples DUT outputs & computes next slave state)
  void eval_posedge(
      uint8_t awvalid, uint8_t awid, uint64_t awaddr, uint8_t awlen, uint8_t awsize, uint8_t awburst, uint8_t awcache,
      uint8_t wvalid, const uint32_t* wdata_words, uint64_t wstrb, uint8_t wlast,
      uint8_t bready,
      uint8_t arvalid, uint8_t arid, uint64_t araddr, uint8_t arlen, uint8_t arsize, uint8_t arburst, uint8_t arcache,
      uint8_t rready) {
    ++cyc;

    // 0. AXI4 Master VALID && !READY Stability Assertions (AR, AW, W)
    if (ar_stab_armed_) {
      if (!arvalid || arid != ar_prev_id_ || araddr != ar_prev_addr_ || arlen != ar_prev_len_ ||
          arsize != ar_prev_size_ || arburst != ar_prev_burst_ || arcache != ar_prev_cache_) {
        std::fprintf(stderr,
                     "[AXI-ERR][%s] cyc=%llu AR channel changed while ARVALID && !ARREADY! "
                     "(v=%u id=%u/%u addr=0x%llx/0x%llx len=%u/%u)\n",
                     cfg.name.c_str(), static_cast<unsigned long long>(cyc), arvalid,
                     arid, ar_prev_id_,
                     static_cast<unsigned long long>(araddr), static_cast<unsigned long long>(ar_prev_addr_),
                     arlen, ar_prev_len_);
        ++protocol_errors;
      }
    }
    if (arvalid && !arready) {
      ar_stab_armed_ = true;
      ar_prev_id_ = arid; ar_prev_addr_ = araddr; ar_prev_len_ = arlen;
      ar_prev_size_ = arsize; ar_prev_burst_ = arburst; ar_prev_cache_ = arcache;
    } else {
      ar_stab_armed_ = false;
    }

    if (aw_stab_armed_) {
      if (!awvalid || awid != aw_prev_id_ || awaddr != aw_prev_addr_ || awlen != aw_prev_len_ ||
          awsize != aw_prev_size_ || awburst != aw_prev_burst_ || awcache != aw_prev_cache_) {
        std::fprintf(stderr,
                     "[AXI-ERR][%s] cyc=%llu AW channel changed while AWVALID && !AWREADY! "
                     "(v=%u id=%u/%u addr=0x%llx/0x%llx len=%u/%u)\n",
                     cfg.name.c_str(), static_cast<unsigned long long>(cyc), awvalid,
                     awid, aw_prev_id_,
                     static_cast<unsigned long long>(awaddr), static_cast<unsigned long long>(aw_prev_addr_),
                     awlen, aw_prev_len_);
        ++protocol_errors;
      }
    }
    if (awvalid && !awready) {
      aw_stab_armed_ = true;
      aw_prev_id_ = awid; aw_prev_addr_ = awaddr; aw_prev_len_ = awlen;
      aw_prev_size_ = awsize; aw_prev_burst_ = awburst; aw_prev_cache_ = awcache;
    } else {
      aw_stab_armed_ = false;
    }

    if (w_stab_armed_) {
      bool wdata_eq = true;
      for (int i = 0; i < 16; ++i) {
        if (wdata_words[i] != w_prev_data_[i]) { wdata_eq = false; break; }
      }
      if (!wvalid || wstrb != w_prev_strb_ || wlast != w_prev_last_ || !wdata_eq) {
        std::fprintf(stderr,
                     "[AXI-ERR][%s] cyc=%llu W channel changed while WVALID && !WREADY! "
                     "(v=%u strb=0x%llx/0x%llx last=%u/%u data_eq=%d)\n",
                     cfg.name.c_str(), static_cast<unsigned long long>(cyc), wvalid,
                     static_cast<unsigned long long>(wstrb), static_cast<unsigned long long>(w_prev_strb_),
                     wlast, w_prev_last_, wdata_eq ? 1 : 0);
        ++protocol_errors;
      }
    }
    if (wvalid && !wready) {
      w_stab_armed_ = true;
      for (int i = 0; i < 16; ++i) w_prev_data_[i] = wdata_words[i];
      w_prev_strb_ = wstrb; w_prev_last_ = wlast;
    } else {
      w_stab_armed_ = false;
    }

    // 0b. Periodic DDR4 Auto-Refresh (tREFI=7.8us / tRFC=350ns) & R<->W Turnaround (tWTR/tRTW)
    bool in_refresh = false;
    if (cfg.realistic_bw) {
      if (cyc >= next_ref_cyc_) {
        refresh_rem_cyc_ = trfc_cyc_;
        next_ref_cyc_ = cyc + trefi_cyc_;
        ++total_refresh_evts;
      }
      if (refresh_rem_cyc_ > 0) {
        in_refresh = true;
        --refresh_rem_cyc_;
      }
    }
    bool in_turnaround = false;
    if (cfg.realistic_bw && dir_switch_rem_ > 0) {
      in_turnaround = true;
      --dir_switch_rem_;
    }

    // Replenish unified shared R+W DDR4 bandwidth token bucket ONLY when DRAM data bus is active
    // (paused during tRFC auto-refresh and tWTR/tRTW bus turnaround!)
    if (cfg.realistic_bw) {
      if (!in_refresh && !in_turnaround) {
        rw_tokens_ = std::min(rw_tokens_ + beats_per_cyc_, 16.0);
      }
    } else {
      rw_tokens_ = 16.0;
    }

    // 1. Complete previous R/B handshakes
    if (rvalid && rready) {
      ++total_rd_beats;
      rvalid = 0;
      rlast = 0;
      r_holding_ = false;
    }
    if (bvalid && bready) {
      bvalid = 0;
      b_holding_ = false;
    }

    // 2. Accept AR
    if (arvalid && arready) {
      check_axi_burst(false, araddr, arlen, arsize, arburst);
      ++total_rd_txns;
      if (record_txns) {
        txns.push_back({false, arid, araddr, arlen, arsize, arburst, arcache, cyc});
      }
      uint32_t extra = bank_row_penalty(araddr);
      if (cfg.random_stall) extra += (rng_() % 5U);
      RdTxn t;
      t.id = arid;
      t.addr = araddr;
      t.len = arlen;
      t.beat = 0;
      t.issue_cyc = cyc;
      t.ready_cyc = cyc + (cfg.realistic_bw ? (cfg.rd_lat_cyc + extra) : 2U);
      ar_q_.push_back(t);
      if (ar_q_.size() > max_observed_rd_os) {
        max_observed_rd_os = static_cast<uint32_t>(ar_q_.size());
      }
    }

    // 3. Accept AW
    if (awvalid && awready) {
      check_axi_burst(true, awaddr, awlen, awsize, awburst);
      (void)bank_row_penalty(awaddr); // Account real 16-bank row-conflict bandwidth cost on writes too
      ++total_wr_txns;
      if (record_txns) {
        txns.push_back({true, awid, awaddr, awlen, awsize, awburst, awcache, cyc});
      }
      WrTxn w;
      w.id = awid;
      w.addr = awaddr;
      w.len = awlen;
      w.beat = 0;
      aw_q_.push_back(w);
      if (aw_q_.size() > max_observed_wr_os) {
        max_observed_wr_os = static_cast<uint32_t>(aw_q_.size());
      }
    }

    // 4. Accept W beat
    if (wvalid && wready) {
      if (aw_q_.empty()) {
        std::fprintf(stderr, "[AXI-ERR][%s] cyc=%llu W beat received with no pending AW!\n",
                     cfg.name.c_str(), static_cast<unsigned long long>(cyc));
        ++protocol_errors;
      } else {
        auto& w = aw_q_.front();
        uint8_t bytes[64];
        for (int i = 0; i < 16; ++i) std::memcpy(bytes + i * 4, &wdata_words[i], 4);
        uint64_t beat_addr = w.addr + static_cast<uint64_t>(w.beat) * 64ULL;
        mem.write_bytes_strobed(beat_addr, bytes, wstrb, 64);
        ++total_wr_beats;
        if (cfg.realistic_bw && rw_tokens_ >= 1.0) rw_tokens_ -= 1.0;

        bool exp_last = (w.beat == w.len);
        if (static_cast<bool>(wlast) != exp_last) {
          std::fprintf(stderr, "[AXI-ERR][%s] cyc=%llu WLAST mismatch beat=%u len=%u wlast=%u\n",
                       cfg.name.c_str(), static_cast<unsigned long long>(cyc), w.beat, w.len, wlast);
          ++protocol_errors;
        }
        ++w.beat;
        if (exp_last) {
          uint32_t extra = cfg.random_stall ? (rng_() % 7U) : 0U;
          BRespTxn b;
          b.id = w.id;
          b.resp = inject_next_bresp_err ? 2U : 0U; // SLVERR = 2'b10
          inject_next_bresp_err = false;
          b.ready_cyc = cyc + (cfg.realistic_bw ? (cfg.wr_lat_cyc + extra) : 2U);
          b_q_.push_back(b);
          aw_q_.pop_front();
        }
      }
    }

    // 4b. Half-duplex DDR4 R<->W Bus Direction Arbiter (enforces tWTR/tRTW turnaround!)
    bool rd_ready_now = (!ar_q_.empty() && cyc >= ar_q_.front().ready_cyc);
    bool wr_ready_now = !aw_q_.empty();
    if (!cfg.realistic_bw) {
      bus_dir_ = wr_ready_now ? 2 : (rd_ready_now ? 1 : bus_dir_);
      dir_switch_rem_ = 0;
      in_turnaround = false;
    } else if (!in_turnaround) {
      if (wr_ready_now && bus_dir_ != 2) ++wr_wait_cyc_; else wr_wait_cyc_ = 0;
      if (rd_ready_now && bus_dir_ != 1) ++rd_wait_cyc_; else rd_wait_cyc_ = 0;
      if (bus_dir_ == 0) {
        if (rd_ready_now) bus_dir_ = 1;
        else if (wr_ready_now) bus_dir_ = 2;
      } else if (bus_dir_ == 1) {
        if (wr_ready_now && (!rd_ready_now || wr_wait_cyc_ >= 16U)) {
          bus_dir_ = 2;
          dir_switch_rem_ = cfg.rw_turn_cyc;
          in_turnaround = (dir_switch_rem_ > 0);
          wr_wait_cyc_ = 0;
          ++total_rw_turnarounds;
        }
      } else if (bus_dir_ == 2) {
        if (rd_ready_now && (!wr_ready_now || rd_wait_cyc_ >= 32U)) {
          bus_dir_ = 1;
          dir_switch_rem_ = cfg.rw_turn_cyc;
          in_turnaround = (dir_switch_rem_ > 0);
          rd_wait_cyc_ = 0;
          ++total_rw_turnarounds;
        }
      }
    }

    // 5. Drive next R beat (paused during tRFC, tWTR/tRTW turnaround, or write turn)
    if (!r_holding_ && !ar_q_.empty() && !in_refresh && !in_turnaround && (!cfg.realistic_bw || bus_dir_ != 2)) {
      auto& t = ar_q_.front();
      bool stall_r = cfg.random_stall && ((rng_() % 4U) == 0U);
      if (cyc >= t.ready_cyc && rw_tokens_ >= 1.0 && !stall_r) {
        if (t.beat == 0) {
          total_rd_lat_sum += (cyc - t.issue_cyc);
        }
        uint8_t bytes[64];
        uint64_t beat_addr = t.addr + static_cast<uint64_t>(t.beat) * 64ULL;
        mem.read_bytes(beat_addr, bytes, 64);
        for (int i = 0; i < 16; ++i) std::memcpy(&rdata[i], bytes + i * 4, 4);
        rid = t.id;
        rresp = 0U;
        rlast = (t.beat == t.len) ? 1U : 0U;
        rvalid = 1U;
        r_holding_ = true;
        if (cfg.realistic_bw) rw_tokens_ -= 1.0;
        if (rlast) {
          ar_q_.pop_front();
        } else {
          ++t.beat;
        }
      }
    }

    // 6. Drive next BRESP
    if (!b_holding_ && !b_q_.empty()) {
      auto& b = b_q_.front();
      if (cyc >= b.ready_cyc) {
        bid = b.id;
        bresp = b.resp;
        bvalid = 1U;
        b_holding_ = true;
        b_q_.pop_front();
      }
    }

    // 7. Compute next ready signals (drops during queue full, tRFC, tWTR/tRTW, or aggressive random_stall)
    bool ref_cmd_stall = in_refresh && (refresh_rem_cyc_ + 16ULL > trfc_cyc_);
    arready = (ar_q_.size() < cfg.max_rd_os && !ref_cmd_stall) ? 1U : 0U;
    awready = (aw_q_.size() < cfg.max_wr_os && !ref_cmd_stall) ? 1U : 0U;
    wready  = (!aw_q_.empty() && !in_refresh && !in_turnaround &&
               (!cfg.realistic_bw || bus_dir_ == 2) && rw_tokens_ >= 1.0) ? 1U : 0U;
    if (cfg.random_stall) {
      if ((rng_() % 3U) == 0U) arready = 0U;
      if ((rng_() % 3U) == 0U) awready = 0U;
      if ((rng_() % 3U) == 0U) wready  = 0U;
    }
  }

  double avg_rd_lat() const {
    return (total_rd_txns > 0) ? (static_cast<double>(total_rd_lat_sum) / static_cast<double>(total_rd_txns)) : 0.0;
  }

  double eff_rd_gbps(uint64_t elapsed_cyc) const {
    if (elapsed_cyc == 0) return 0.0;
    double sec = static_cast<double>(elapsed_cyc) / (cfg.clk_mhz * 1e6);
    return (static_cast<double>(total_rd_beats) * 64.0) / (sec * 1e9);
  }

  double eff_wr_gbps(uint64_t elapsed_cyc) const {
    if (elapsed_cyc == 0) return 0.0;
    double sec = static_cast<double>(elapsed_cyc) / (cfg.clk_mhz * 1e6);
    return (static_cast<double>(total_wr_beats) * 64.0) / (sec * 1e9);
  }

private:
  struct RdTxn {
    uint8_t  id = 0;
    uint64_t addr = 0;
    uint8_t  len = 0;
    uint16_t beat = 0;
    uint64_t issue_cyc = 0;
    uint64_t ready_cyc = 0;
  };
  struct WrTxn {
    uint8_t  id = 0;
    uint64_t addr = 0;
    uint8_t  len = 0;
    uint16_t beat = 0;
  };
  struct BRespTxn {
    uint8_t  id = 0;
    uint8_t  resp = 0;
    uint64_t ready_cyc = 0;
  };

  void check_axi_burst(bool is_wr, uint64_t addr, uint8_t len, uint8_t size, uint8_t burst) {
    if (size != 6U) {
      std::fprintf(stderr, "[AXI-ERR][%s] cyc=%llu %s size=%u != 6 (64B)\n",
                   cfg.name.c_str(), static_cast<unsigned long long>(cyc), is_wr ? "AW" : "AR", size);
      ++protocol_errors;
    }
    if (burst != 1U) {
      std::fprintf(stderr, "[AXI-ERR][%s] cyc=%llu %s burst=%u != 1 (INCR)\n",
                   cfg.name.c_str(), static_cast<unsigned long long>(cyc), is_wr ? "AW" : "AR", burst);
      ++protocol_errors;
    }
    if ((addr & 63ULL) != 0ULL) {
      std::fprintf(stderr, "[AXI-ERR][%s] cyc=%llu %s unaligned addr=0x%llx\n",
                   cfg.name.c_str(), static_cast<unsigned long long>(cyc), is_wr ? "AW" : "AR",
                   static_cast<unsigned long long>(addr));
      ++protocol_errors;
    }
    uint64_t end_addr = addr + (static_cast<uint64_t>(len) + 1ULL) * 64ULL - 1ULL;
    if ((addr >> 12) != (end_addr >> 12)) {
      std::fprintf(stderr, "[AXI-ERR][%s] cyc=%llu %s 4 KiB boundary crossing! addr=0x%llx len=%u end=0x%llx\n",
                   cfg.name.c_str(), static_cast<unsigned long long>(cyc), is_wr ? "AW" : "AR",
                   static_cast<unsigned long long>(addr), len, static_cast<unsigned long long>(end_addr));
      ++protocol_errors;
    }
  }

  uint32_t bank_row_penalty(uint64_t phys_addr) {
    if (!cfg.realistic_bw) return 0;
    // DDR4-2400 16-bank approximation: bank = phys_addr[15:12], row = phys_addr[33:16]
    size_t bank = static_cast<size_t>((phys_addr >> 12) & 0xFU);
    uint64_t row = phys_addr >> 16;
    uint32_t pen = 0;
    if (open_row_[bank] != ~0ULL && open_row_[bank] != row) {
      pen = cfg.row_miss_cyc;
      ++total_row_conflicts;
      // Real tRP+tRCD bank row-conflict bandwidth cost (2.5 beat-equivalents deducted from shared bucket!)
      rw_tokens_ = std::max(rw_tokens_ - cfg.row_miss_token_cost, -16.0);
    }
    open_row_[bank] = row;
    return pen;
  }

  double beats_per_cyc_ = 1.0;
  double rw_tokens_ = 4.0;
  uint64_t trefi_cyc_ = 2341ULL;
  uint64_t trfc_cyc_  = 105ULL;
  uint64_t refresh_rem_cyc_ = 0;
  uint64_t next_ref_cyc_    = 2341ULL;
  int      bus_dir_         = 0; // 0=idle, 1=RD, 2=WR
  uint32_t dir_switch_rem_  = 0;
  uint32_t rd_wait_cyc_     = 0;
  uint32_t wr_wait_cyc_     = 0;
  std::array<uint64_t, 16> open_row_{};
  std::deque<RdTxn> ar_q_;
  std::deque<WrTxn> aw_q_;
  std::deque<BRespTxn> b_q_;
  bool r_holding_ = false;
  bool b_holding_ = false;
  bool     ar_stab_armed_ = false;
  uint8_t  ar_prev_id_ = 0, ar_prev_len_ = 0, ar_prev_size_ = 0, ar_prev_burst_ = 0, ar_prev_cache_ = 0;
  uint64_t ar_prev_addr_ = 0;
  bool     aw_stab_armed_ = false;
  uint8_t  aw_prev_id_ = 0, aw_prev_len_ = 0, aw_prev_size_ = 0, aw_prev_burst_ = 0, aw_prev_cache_ = 0;
  uint64_t aw_prev_addr_ = 0;
  bool     w_stab_armed_ = false;
  std::array<uint32_t, 16> w_prev_data_{};
  uint64_t w_prev_strb_ = 0;
  uint8_t  w_prev_last_ = 0;
  std::mt19937 rng_;
};

// ============================================================================
// Realistic F002 PS-DDR4 4xHP + LPS OCM Model (4 x 128-bit, 250 MHz)
// - Shared PS DDR4 aggregate read BW calibrated to 12.0 - 14.5 GB/s (default 13.0 GB/s)
// - Read latency ~60 cyc (DDR4) / ~12 cyc (OCM), 8-OS per port
// - HP0 supports Mode C ARID=1 out-of-order return vs Mode A ARID=0
// - HP0 write channel enforces 4 KiB checks, logs AWCACHE, traps BL31 OCM violations!
// - HP1..3 write channels asserted idle
// ============================================================================
struct PsHpConfig {
  double   clk_mhz             = 250.0;
  double   agg_rd_gbps         = 13.0;  // Realistic F002 sustained PS 4xHP Mode A (12.0..14.5 GB/s)
  double   hp0_wr_gbps         = 3.5;   // Realistic HP0 128b write sustained BW
  uint32_t ddr_rd_lat_cyc      = 60;
  uint32_t ocm_rd_lat_cyc      = 12;
  uint32_t wr_lat_cyc          = 24;
  uint32_t max_rd_os           = 8;     // 8-OS per HP port
  uint32_t max_wr_os           = 8;
  uint32_t row_miss_cyc        = 15;    // ~60 ns tRP+tRCD bank row conflict latency @ 250 MHz
  double   row_miss_token_cost = 2.5;   // 128b beat-equivalent cost on DDR bank row conflict
  double   trefi_us            = 7.8;   // PS-DDR4 auto-refresh interval (7.8 us, scaled by clk_mhz)
  double   trfc_ns             = 350.0; // PS-DDR4 refresh pause (350 ns, scaled by clk_mhz)
  double   rw_turn_ns          = 33.0;  // PS-DDR4 R<->W bus turnaround (~33 ns, scaled by clk_mhz)
  bool     realistic_bw        = true;
  bool     random_stall        = false;
  bool     ooo_modec_rid       = true;  // Allow ARID=1 (Mode C) to overtake/interleave ARID=0 (Mode A) on HP0!
  bool     strict_zynqmp_addr  = true;  // Enforce ZynqMP PS8 physical windows (DDR_LOW/DDR_HIGH/SafeOCM) -> DECERR!
  uint32_t seed                = 0x24681357U;
};

struct HpPortOut {
  uint8_t  awready = 1;
  uint8_t  wready  = 1;
  uint8_t  bvalid  = 0;
  uint8_t  bid     = 0;
  uint8_t  bresp   = 0;
  uint8_t  arready = 1;
  uint8_t  rvalid  = 0;
  uint8_t  rid     = 0;
  uint8_t  rresp   = 0;
  uint8_t  rlast   = 0;
  std::array<uint32_t, 4> rdata{};
};

struct HpPortIn {
  uint8_t  awvalid = 0;
  uint8_t  awid    = 0;
  uint64_t awaddr  = 0;
  uint8_t  awlen   = 0;
  uint8_t  awsize  = 0;
  uint8_t  awburst = 0;
  uint8_t  awcache = 0;
  uint8_t  wvalid  = 0;
  uint32_t wdata[4] = {0, 0, 0, 0};
  uint16_t wstrb   = 0;
  uint8_t  wlast   = 0;
  uint8_t  bready  = 1;
  uint8_t  arvalid = 0;
  uint8_t  arid    = 0;
  uint64_t araddr  = 0;
  uint8_t  arlen   = 0;
  uint8_t  arsize  = 0;
  uint8_t  arburst = 0;
  uint8_t  arcache = 0;
  uint8_t  rready  = 0;
};

class PsHp4xAxi4Model {
public:
  PsHpConfig cfg;
  SparseMemory mem; // Unified PS-DDR4 + LPS OCM (0xFFFC_0000..0xFFFF_FFFF)
  std::array<HpPortOut, 4> out{};

  uint64_t cyc                 = 0;
  uint64_t total_rd_beats_128  = 0;
  uint64_t total_wr_beats_128  = 0;
  uint64_t total_modec_beats   = 0;
  uint64_t protocol_errors     = 0;
  uint64_t decerr_count        = 0;
  uint64_t bl31_ocm_violations = 0;
  uint64_t total_refresh_evts  = 0;
  uint64_t total_rw_turnarounds= 0;
  uint64_t total_row_conflicts = 0;
  bool     record_txns         = false;
  std::vector<ObservedAxiTxn> wr_txns;
  std::array<std::vector<ObservedAxiTxn>, 4> rd_txns;

  explicit PsHp4xAxi4Model(const PsHpConfig& c = PsHpConfig()) : cfg(c), rng_(c.seed) {
    // Aggregate 128b (16B) beats per cycle across all 4 HP ports
    agg_rd_beats_per_cyc_ = (cfg.agg_rd_gbps * 1000.0 / cfg.clk_mhz) / 16.0;
    if (agg_rd_beats_per_cyc_ > 4.0) agg_rd_beats_per_cyc_ = 4.0;
    hp0_wr_beats_per_cyc_ = (cfg.hp0_wr_gbps * 1000.0 / cfg.clk_mhz) / 16.0;
    if (hp0_wr_beats_per_cyc_ > 1.0) hp0_wr_beats_per_cyc_ = 1.0;
    trefi_cyc_   = std::max<uint64_t>(100ULL, static_cast<uint64_t>(std::llround(cfg.trefi_us * cfg.clk_mhz)));
    trfc_cyc_    = std::max<uint64_t>(1ULL, static_cast<uint64_t>(std::llround(cfg.trfc_ns * cfg.clk_mhz / 1000.0)));
    rw_turn_cyc_ = std::max<uint32_t>(1U, static_cast<uint32_t>(std::llround(cfg.rw_turn_ns * cfg.clk_mhz / 1000.0)));
    next_ref_cyc_ = trefi_cyc_ - (static_cast<uint64_t>(cfg.seed) & 0xFFULL);
    rd_tokens_ = 8.0;
    wr_tokens_ = 4.0;
    open_row_.fill(~0ULL);
  }

  void reset() {
    cyc = 0;
    for (int k = 0; k < 4; ++k) {
      ar_q_[k].clear();
      rd_txns[k].clear();
      r_hold_[k] = false;
      ar_stab_armed_[k] = false;
      out[k] = HpPortOut{};
    }
    aw0_q_.clear();
    b0_q_.clear();
    wr_txns.clear();
    b0_hold_ = false;
    aw0_stab_armed_ = false;
    w0_stab_armed_  = false;
    rd_tokens_ = 8.0;
    wr_tokens_ = 4.0;
    refresh_rem_cyc_ = 0;
    next_ref_cyc_ = trefi_cyc_ - (static_cast<uint64_t>(cfg.seed) & 0xFFULL);
    bus_dir_ = 0;
    dir_switch_rem_ = 0;
    rd_wait_cyc_ = 0;
    wr_wait_cyc_ = 0;
    open_row_.fill(~0ULL);
    total_rd_beats_128 = total_wr_beats_128 = total_modec_beats = 0;
    protocol_errors = decerr_count = bl31_ocm_violations = 0;
    total_refresh_evts = total_rw_turnarounds = total_row_conflicts = 0;
  }

  static inline bool zynqmp_ps_addr_legal(uint64_t start_addr, uint64_t end_addr) {
    if (end_addr < start_addr) return false;
    // ZynqMP PS8 legal S_AXI_HP0..3 physical windows:
    //   1. DDR_LOW  : [0x00_0000_0000, 0x00_8000_0000) (2 GiB)
    //   2. DDR_HIGH : [0x08_0000_0000, 0x10_0000_0000) (32 GiB)
    //   3. Safe OCM : [0x00_FFFC_0000, 0x00_FFFE_A000) (168 KiB, strictly below EL3 BL31!)
    if (start_addr < 0x0080000000ULL && end_addr < 0x0080000000ULL) return true;
    if (start_addr >= 0x0800000000ULL && end_addr < 0x1000000000ULL) return true;
    if (start_addr >= OCM_SAFE_BASE && end_addr < OCM_SAFE_LIMIT) return true;
    return false;
  }

  void eval_posedge(const std::array<HpPortIn, 4>& in) {
    ++cyc;

    // 0. AXI4 Master VALID && !READY Stability Assertions (HP0..3 AR, HP0 AW/W)
    for (int k = 0; k < 4; ++k) {
      if (ar_stab_armed_[k]) {
        if (!in[k].arvalid || in[k].arid != ar_prev_id_[k] || in[k].araddr != ar_prev_addr_[k] ||
            in[k].arlen != ar_prev_len_[k] || in[k].arsize != ar_prev_size_[k] ||
            in[k].arburst != ar_prev_burst_[k] || in[k].arcache != ar_prev_cache_[k]) {
          std::fprintf(stderr,
                       "[AXI-ERR][PS-HP%d] cyc=%llu AR channel changed while ARVALID && !ARREADY! "
                       "(v=%u id=%u/%u addr=0x%llx/0x%llx len=%u/%u)\n",
                       k, static_cast<unsigned long long>(cyc), in[k].arvalid,
                       in[k].arid, ar_prev_id_[k],
                       static_cast<unsigned long long>(in[k].araddr),
                       static_cast<unsigned long long>(ar_prev_addr_[k]),
                       in[k].arlen, ar_prev_len_[k]);
          ++protocol_errors;
        }
      }
      if (in[k].arvalid && !out[k].arready) {
        ar_stab_armed_[k] = true;
        ar_prev_id_[k] = in[k].arid; ar_prev_addr_[k] = in[k].araddr; ar_prev_len_[k] = in[k].arlen;
        ar_prev_size_[k] = in[k].arsize; ar_prev_burst_[k] = in[k].arburst; ar_prev_cache_[k] = in[k].arcache;
      } else {
        ar_stab_armed_[k] = false;
      }
    }
    if (aw0_stab_armed_) {
      if (!in[0].awvalid || in[0].awid != aw0_prev_id_ || in[0].awaddr != aw0_prev_addr_ ||
          in[0].awlen != aw0_prev_len_ || in[0].awsize != aw0_prev_size_ ||
          in[0].awburst != aw0_prev_burst_ || in[0].awcache != aw0_prev_cache_) {
        std::fprintf(stderr,
                     "[AXI-ERR][PS-HP0] cyc=%llu AW channel changed while AWVALID && !AWREADY! "
                     "(v=%u id=%u/%u addr=0x%llx/0x%llx len=%u/%u)\n",
                     static_cast<unsigned long long>(cyc), in[0].awvalid,
                     in[0].awid, aw0_prev_id_,
                     static_cast<unsigned long long>(in[0].awaddr),
                     static_cast<unsigned long long>(aw0_prev_addr_),
                     in[0].awlen, aw0_prev_len_);
        ++protocol_errors;
      }
    }
    if (in[0].awvalid && !out[0].awready) {
      aw0_stab_armed_ = true;
      aw0_prev_id_ = in[0].awid; aw0_prev_addr_ = in[0].awaddr; aw0_prev_len_ = in[0].awlen;
      aw0_prev_size_ = in[0].awsize; aw0_prev_burst_ = in[0].awburst; aw0_prev_cache_ = in[0].awcache;
    } else {
      aw0_stab_armed_ = false;
    }
    if (w0_stab_armed_) {
      bool wdata_eq = true;
      for (int i = 0; i < 4; ++i) {
        if (in[0].wdata[i] != w0_prev_data_[i]) { wdata_eq = false; break; }
      }
      if (!in[0].wvalid || in[0].wstrb != w0_prev_strb_ || in[0].wlast != w0_prev_last_ || !wdata_eq) {
        std::fprintf(stderr,
                     "[AXI-ERR][PS-HP0] cyc=%llu W channel changed while WVALID && !WREADY! "
                     "(v=%u strb=0x%04x/0x%04x last=%u/%u data_eq=%d)\n",
                     static_cast<unsigned long long>(cyc), in[0].wvalid,
                     in[0].wstrb, w0_prev_strb_, in[0].wlast, w0_prev_last_, wdata_eq ? 1 : 0);
        ++protocol_errors;
      }
    }
    if (in[0].wvalid && !out[0].wready) {
      w0_stab_armed_ = true;
      for (int i = 0; i < 4; ++i) w0_prev_data_[i] = in[0].wdata[i];
      w0_prev_strb_ = in[0].wstrb; w0_prev_last_ = in[0].wlast;
    } else {
      w0_stab_armed_ = false;
    }
    // 0b. Periodic PS-DDR4 Auto-Refresh (tREFI/tRFC) & R<->W Bus Turnaround
    bool in_refresh = false;
    if (cfg.realistic_bw) {
      if (cyc >= next_ref_cyc_) {
        refresh_rem_cyc_ = trfc_cyc_;
        next_ref_cyc_ = cyc + trefi_cyc_;
        ++total_refresh_evts;
      }
      if (refresh_rem_cyc_ > 0) {
        in_refresh = true;
        --refresh_rem_cyc_;
      }
    }
    bool in_turnaround = false;
    if (cfg.realistic_bw && dir_switch_rem_ > 0) {
      in_turnaround = true;
      --dir_switch_rem_;
    }

    if (cfg.realistic_bw) {
      if (!in_refresh && !in_turnaround) {
        rd_tokens_ = std::min(rd_tokens_ + agg_rd_beats_per_cyc_, 16.0);
        wr_tokens_ = std::min(wr_tokens_ + hp0_wr_beats_per_cyc_, 8.0);
      }
    } else {
      rd_tokens_ = 16.0;
      wr_tokens_ = 8.0;
    }

    // Check HP1..3 write channels remain permanently idle!
    for (int k = 1; k < 4; ++k) {
      if (in[k].awvalid || in[k].wvalid) {
        std::fprintf(stderr, "[AXI-ERR][PS-HP%d] cyc=%llu write activity on read-only HP%d!\n",
                     k, static_cast<unsigned long long>(cyc), k);
        ++protocol_errors;
      }
    }

    // Complete previous handshakes
    for (int k = 0; k < 4; ++k) {
      if (out[k].rvalid && in[k].rready) {
        ++total_rd_beats_128;
        if (k == 0 && out[k].rid == MODEC_ARID) ++total_modec_beats;
        out[k].rvalid = 0;
        out[k].rlast = 0;
        r_hold_[k] = false;
      }
    }
    if (out[0].bvalid && in[0].bready) {
      out[0].bvalid = 0;
      b0_hold_ = false;
    }

    // Accept AR on all 4 HP ports
    for (int k = 0; k < 4; ++k) {
      if (in[k].arvalid && out[k].arready) {
        check_hp_burst(k, false, in[k].araddr, in[k].arlen, in[k].arsize, in[k].arburst);
        uint64_t end_addr = in[k].araddr + (static_cast<uint64_t>(in[k].arlen) + 1ULL) * 16ULL - 1ULL;
        bool addr_ok = !cfg.strict_zynqmp_addr || zynqmp_ps_addr_legal(in[k].araddr, end_addr);
        if (!addr_ok) {
          std::fprintf(stderr,
                       "[DECERR][PS-HP%d] cyc=%llu ILLEGAL ZynqMP PS8 AR addr=0x%llx end=0x%llx "
                       "(outside DDR_LOW/DDR_HIGH/SafeOCM)!\n",
                       k, static_cast<unsigned long long>(cyc),
                       static_cast<unsigned long long>(in[k].araddr),
                       static_cast<unsigned long long>(end_addr));
          ++decerr_count;
          ++protocol_errors;
        }
        if (record_txns) {
          rd_txns[k].push_back({false, in[k].arid, in[k].araddr, in[k].arlen, in[k].arsize,
                                in[k].arburst, in[k].arcache, cyc});
        }
        bool is_ocm = (in[k].araddr >= 0x00FFFC0000ULL && in[k].araddr <= 0x00FFFFFFFFULL);
        uint32_t lat = is_ocm ? cfg.ocm_rd_lat_cyc : cfg.ddr_rd_lat_cyc;
        if (!is_ocm && addr_ok) lat += bank_row_penalty(in[k].araddr);
        if (!cfg.realistic_bw) lat = (k == 0 && in[k].arid == MODEC_ARID && cfg.ooo_modec_rid) ? 1U : 4U;
        else if (k == 0 && in[k].arid == MODEC_ARID && cfg.ooo_modec_rid) lat = std::max(4U, lat / 3U);
        if (cfg.random_stall) lat += (rng_() % 7U);

        RdTxn t;
        t.id = in[k].arid;
        t.addr = in[k].araddr;
        t.len = in[k].arlen;
        t.beat = 0;
        t.ready_cyc = cyc + lat;
        t.is_ocm = is_ocm;
        t.decerr = !addr_ok;
        ar_q_[k].push_back(t);
      }
    }

    // Accept HP0 AW
    if (in[0].awvalid && out[0].awready) {
      check_hp_burst(0, true, in[0].awaddr, in[0].awlen, in[0].awsize, in[0].awburst);
      // Trap any write touching EL3 BL31 OCM region [0xFFFE_A000, 0x1_0000_0000)
      uint64_t end_addr = in[0].awaddr + (static_cast<uint64_t>(in[0].awlen) + 1ULL) * 16ULL - 1ULL;
      bool bl31_hit = ((in[0].awaddr >= OCM_SAFE_LIMIT && in[0].awaddr < 0x100000000ULL) ||
                       (end_addr >= OCM_SAFE_LIMIT && end_addr < 0x100000000ULL));
      if (bl31_hit) {
        std::fprintf(stderr, "[BL31-TRAP][PS-HP0] cyc=%llu ILLEGAL OCM write addr=0x%llx end=0x%llx!\n",
                     static_cast<unsigned long long>(cyc),
                     static_cast<unsigned long long>(in[0].awaddr),
                     static_cast<unsigned long long>(end_addr));
        ++bl31_ocm_violations;
      }
      bool addr_ok = !cfg.strict_zynqmp_addr || zynqmp_ps_addr_legal(in[0].awaddr, end_addr);
      if (!addr_ok) {
        if (!bl31_hit) {
          std::fprintf(stderr,
                       "[DECERR][PS-HP0] cyc=%llu ILLEGAL ZynqMP PS8 AW addr=0x%llx end=0x%llx "
                       "(outside DDR_LOW/DDR_HIGH/SafeOCM)!\n",
                       static_cast<unsigned long long>(cyc),
                       static_cast<unsigned long long>(in[0].awaddr),
                       static_cast<unsigned long long>(end_addr));
        }
        ++decerr_count;
        ++protocol_errors;
      } else if (bl31_hit) {
        ++protocol_errors;
      }
      if (record_txns) {
        wr_txns.push_back({true, in[0].awid, in[0].awaddr, in[0].awlen, in[0].awsize,
                           in[0].awburst, in[0].awcache, cyc});
      }
      bool wr_is_ocm = (in[0].awaddr >= 0x00FFFC0000ULL && in[0].awaddr <= 0x00FFFFFFFFULL);
      if (!wr_is_ocm && addr_ok) (void)bank_row_penalty(in[0].awaddr);
      aw0_q_.push_back({in[0].awid, in[0].awaddr, in[0].awlen, 0, wr_is_ocm, !addr_ok});
    }

    // Accept HP0 W
    if (in[0].wvalid && out[0].wready) {
      if (aw0_q_.empty()) {
        std::fprintf(stderr, "[AXI-ERR][PS-HP0] cyc=%llu W without AW!\n",
                     static_cast<unsigned long long>(cyc));
        ++protocol_errors;
      } else {
        auto& w = aw0_q_.front();
        uint8_t bytes[16];
        for (int i = 0; i < 4; ++i) std::memcpy(bytes + i * 4, &in[0].wdata[i], 4);
        uint64_t beat_addr = w.addr + static_cast<uint64_t>(w.beat) * 16ULL;
        if (!w.decerr) {
          mem.write_bytes_strobed(beat_addr, bytes, in[0].wstrb, 16);
        }
        ++total_wr_beats_128;
        if (cfg.realistic_bw && wr_tokens_ >= 1.0) wr_tokens_ -= 1.0;
        bool exp_last = (w.beat == w.len);
        if (static_cast<bool>(in[0].wlast) != exp_last) {
          std::fprintf(stderr, "[AXI-ERR][PS-HP0] cyc=%llu WLAST mismatch!\n",
                       static_cast<unsigned long long>(cyc));
          ++protocol_errors;
        }
        ++w.beat;
        if (exp_last) {
          uint32_t lat = cfg.realistic_bw ? cfg.wr_lat_cyc : 2U;
          if (cfg.random_stall) lat += (rng_() % 7U);
          b0_q_.push_back({w.id, w.decerr ? static_cast<uint8_t>(3U) : static_cast<uint8_t>(0U), cyc + lat});
          aw0_q_.pop_front();
        }
      }
    }

    // PS-DDR4 Half-Duplex R<->W Bus Turnaround Arbiter (OCM SRAM bypasses DRAM turnaround!)
    bool ddr_rd_ready = false;
    for (int k = 0; k < 4; ++k) {
      for (const auto& t : ar_q_[k]) {
        if (!t.is_ocm && cyc >= t.ready_cyc) { ddr_rd_ready = true; break; }
      }
      if (ddr_rd_ready) break;
    }
    bool ddr_wr_ready = (!aw0_q_.empty() && !aw0_q_.front().is_ocm);
    if (!cfg.realistic_bw) {
      bus_dir_ = ddr_wr_ready ? 2 : (ddr_rd_ready ? 1 : bus_dir_);
      dir_switch_rem_ = 0;
      in_turnaround = false;
    } else if (!in_turnaround) {
      if (ddr_wr_ready && bus_dir_ != 2) ++wr_wait_cyc_; else wr_wait_cyc_ = 0;
      if (ddr_rd_ready && bus_dir_ != 1) ++rd_wait_cyc_; else rd_wait_cyc_ = 0;
      if (bus_dir_ == 0) {
        if (ddr_rd_ready) bus_dir_ = 1;
        else if (ddr_wr_ready) bus_dir_ = 2;
      } else if (bus_dir_ == 1) {
        if (ddr_wr_ready && (!ddr_rd_ready || wr_wait_cyc_ >= 16U)) {
          bus_dir_ = 2;
          dir_switch_rem_ = rw_turn_cyc_;
          in_turnaround = (dir_switch_rem_ > 0);
          wr_wait_cyc_ = 0;
          ++total_rw_turnarounds;
        }
      } else if (bus_dir_ == 2) {
        if (ddr_rd_ready && (!ddr_wr_ready || rd_wait_cyc_ >= 32U)) {
          bus_dir_ = 1;
          dir_switch_rem_ = rw_turn_cyc_;
          in_turnaround = (dir_switch_rem_ > 0);
          rd_wait_cyc_ = 0;
          ++total_rw_turnarounds;
        }
      }
    }

    // Drive R on all 4 HP ports (round-robin start port; supports true HP0 mid-burst RID=0 vs RID=1 interleaving!)
    int start_k = static_cast<int>(cyc & 3ULL);
    for (int step = 0; step < 4; ++step) {
      int k = (start_k + step) & 3;
      if (r_hold_[k] || ar_q_[k].empty()) continue;
      if (rd_tokens_ < 1.0) continue;
      if (cfg.random_stall && ((rng_() % 4U) == 0U)) continue;

      bool ddr_rd_blocked = cfg.realistic_bw && (in_refresh || in_turnaround || bus_dir_ == 2);

      // Pick earliest ready txn per RID (strict same-RID ordering; cross-RID beat-level interleaving on HP0!)
      size_t pick = ar_q_[k].size();
      if (k == 0 && cfg.ooo_modec_rid) {
        size_t first_a = ar_q_[0].size();
        size_t first_c = ar_q_[0].size();
        for (size_t idx = 0; idx < ar_q_[0].size(); ++idx) {
          if (ar_q_[0][idx].id == MODEC_ARID) {
            if (first_c == ar_q_[0].size()) first_c = idx;
          } else {
            if (first_a == ar_q_[0].size()) first_a = idx;
          }
        }
        bool a_ok = (first_a < ar_q_[0].size()) && (cyc >= ar_q_[0][first_a].ready_cyc) &&
                    (ar_q_[0][first_a].is_ocm || !ddr_rd_blocked);
        bool c_ok = (first_c < ar_q_[0].size()) && (cyc >= ar_q_[0][first_c].ready_cyc) &&
                    (ar_q_[0][first_c].is_ocm || !ddr_rd_blocked);
        if (a_ok && c_ok) {
          // Under --random-stall, aggressively interleave RID=0 & RID=1 beat-by-beat even mid-burst!
          pick = cfg.random_stall ? (((rng_() & 1U) != 0U) ? first_c : first_a) : first_c;
        } else if (c_ok) {
          pick = first_c;
        } else if (a_ok) {
          pick = first_a;
        }
      } else {
        if (cyc >= ar_q_[k].front().ready_cyc && (ar_q_[k].front().is_ocm || !ddr_rd_blocked)) {
          pick = 0;
        }
      }

      if (pick < ar_q_[k].size()) {
        auto& t = ar_q_[k][pick];
        if (t.decerr) {
          out[k].rdata.fill(0U);
          out[k].rresp = 3U; // DECERR = 2'b11
        } else {
          uint8_t bytes[16];
          uint64_t beat_addr = t.addr + static_cast<uint64_t>(t.beat) * 16ULL;
          mem.read_bytes(beat_addr, bytes, 16);
          for (int i = 0; i < 4; ++i) std::memcpy(&out[k].rdata[i], bytes + i * 4, 4);
          out[k].rresp = 0U;
        }
        out[k].rid = t.id;
        out[k].rlast = (t.beat == t.len) ? 1U : 0U;
        out[k].rvalid = 1U;
        r_hold_[k] = true;
        if (cfg.realistic_bw) rd_tokens_ -= 1.0;
        if (out[k].rlast) {
          ar_q_[k].erase(ar_q_[k].begin() + static_cast<std::ptrdiff_t>(pick));
        } else {
          ++t.beat;
        }
      }
    }

    // Drive HP0 BRESP
    if (!b0_hold_ && !b0_q_.empty() && cyc >= b0_q_.front().ready_cyc) {
      out[0].bid = b0_q_.front().id;
      out[0].bresp = b0_q_.front().resp;
      out[0].bvalid = 1U;
      b0_hold_ = true;
      b0_q_.pop_front();
    }

    // Compute ready signals (drops during queue full, tRFC, tWTR/tRTW, or aggressive random_stall)
    bool ref_cmd_stall = in_refresh && (refresh_rem_cyc_ + 12ULL > trfc_cyc_);
    for (int k = 0; k < 4; ++k) {
      out[k].arready = (ar_q_[k].size() < cfg.max_rd_os && !ref_cmd_stall) ? 1U : 0U;
      if (cfg.random_stall && ((rng_() % 3U) == 0U)) out[k].arready = 0U;
    }
    bool head_wr_is_ocm = (!aw0_q_.empty() && aw0_q_.front().is_ocm);
    bool ddr_wr_blocked = cfg.realistic_bw && !head_wr_is_ocm && (in_refresh || in_turnaround || bus_dir_ != 2);
    out[0].awready = (aw0_q_.size() < cfg.max_wr_os && !ref_cmd_stall) ? 1U : 0U;
    out[0].wready  = (!aw0_q_.empty() && !ddr_wr_blocked && wr_tokens_ >= 1.0) ? 1U : 0U;
    if (cfg.random_stall) {
      if ((rng_() % 3U) == 0U) out[0].awready = 0U;
      if ((rng_() % 3U) == 0U) out[0].wready  = 0U;
    }
  }

  double eff_rd_gbps(uint64_t elapsed_cyc) const {
    if (elapsed_cyc == 0) return 0.0;
    double sec = static_cast<double>(elapsed_cyc) / (cfg.clk_mhz * 1e6);
    return (static_cast<double>(total_rd_beats_128) * 16.0) / (sec * 1e9);
  }

private:
  struct RdTxn {
    uint8_t  id = 0;
    uint64_t addr = 0;
    uint8_t  len = 0;
    uint16_t beat = 0;
    uint64_t ready_cyc = 0;
    bool     is_ocm = false;
    bool     decerr = false;
  };
  struct WrTxn {
    uint8_t  id = 0;
    uint64_t addr = 0;
    uint8_t  len = 0;
    uint16_t beat = 0;
    bool     is_ocm = false;
    bool     decerr = false;
  };
  struct BRespTxn {
    uint8_t  id = 0;
    uint8_t  resp = 0;
    uint64_t ready_cyc = 0;
  };

  void check_hp_burst(int port, bool is_wr, uint64_t addr, uint8_t len, uint8_t size, uint8_t burst) {
    if (size != 4U) {
      std::fprintf(stderr, "[AXI-ERR][PS-HP%d] cyc=%llu %s size=%u != 4 (16B)\n",
                   port, static_cast<unsigned long long>(cyc), is_wr ? "AW" : "AR", size);
      ++protocol_errors;
    }
    if (burst != 1U) {
      std::fprintf(stderr, "[AXI-ERR][PS-HP%d] cyc=%llu %s burst=%u != 1 (INCR)\n",
                   port, static_cast<unsigned long long>(cyc), is_wr ? "AW" : "AR", burst);
      ++protocol_errors;
    }
    if ((addr & 15ULL) != 0ULL) {
      std::fprintf(stderr, "[AXI-ERR][PS-HP%d] cyc=%llu %s unaligned addr=0x%llx\n",
                   port, static_cast<unsigned long long>(cyc), is_wr ? "AW" : "AR",
                   static_cast<unsigned long long>(addr));
      ++protocol_errors;
    }
    uint64_t end_addr = addr + (static_cast<uint64_t>(len) + 1ULL) * 16ULL - 1ULL;
    if ((addr >> 12) != (end_addr >> 12)) {
      std::fprintf(stderr, "[AXI-ERR][PS-HP%d] cyc=%llu %s 4 KiB crossing! addr=0x%llx len=%u end=0x%llx\n",
                   port, static_cast<unsigned long long>(cyc), is_wr ? "AW" : "AR",
                   static_cast<unsigned long long>(addr), len, static_cast<unsigned long long>(end_addr));
      ++protocol_errors;
    }
  }

  uint32_t bank_row_penalty(uint64_t phys_addr) {
    if (!cfg.realistic_bw) return 0;
    // PS-DDR4 16-bank approximation: bank = phys_addr[15:12], row = phys_addr[39:16]
    size_t bank = static_cast<size_t>((phys_addr >> 12) & 0xFU);
    uint64_t row = phys_addr >> 16;
    uint32_t pen = 0;
    if (open_row_[bank] != ~0ULL && open_row_[bank] != row) {
      pen = cfg.row_miss_cyc;
      ++total_row_conflicts;
      rd_tokens_ = std::max(rd_tokens_ - cfg.row_miss_token_cost, -16.0);
    }
    open_row_[bank] = row;
    return pen;
  }

  double agg_rd_beats_per_cyc_ = 3.25;
  double hp0_wr_beats_per_cyc_ = 0.875;
  double rd_tokens_ = 8.0;
  double wr_tokens_ = 4.0;
  uint64_t trefi_cyc_ = 1950ULL;
  uint64_t trfc_cyc_  = 88ULL;
  uint32_t rw_turn_cyc_ = 8U;
  uint64_t refresh_rem_cyc_ = 0;
  uint64_t next_ref_cyc_    = 1950ULL;
  int      bus_dir_         = 0; // 0=idle, 1=RD, 2=WR
  uint32_t dir_switch_rem_  = 0;
  uint32_t rd_wait_cyc_     = 0;
  uint32_t wr_wait_cyc_     = 0;
  std::array<uint64_t, 16> open_row_{};
  std::array<std::deque<RdTxn>, 4> ar_q_{};
  std::deque<WrTxn> aw0_q_;
  std::deque<BRespTxn> b0_q_;
  std::array<bool, 4> r_hold_{};
  bool b0_hold_ = false;
  std::array<bool, 4>     ar_stab_armed_{};
  std::array<uint8_t, 4>  ar_prev_id_{}, ar_prev_len_{}, ar_prev_size_{}, ar_prev_burst_{}, ar_prev_cache_{};
  std::array<uint64_t, 4> ar_prev_addr_{};
  bool     aw0_stab_armed_ = false;
  uint8_t  aw0_prev_id_ = 0, aw0_prev_len_ = 0, aw0_prev_size_ = 0, aw0_prev_burst_ = 0, aw0_prev_cache_ = 0;
  uint64_t aw0_prev_addr_ = 0;
  bool     w0_stab_armed_ = false;
  std::array<uint32_t, 4> w0_prev_data_{};
  uint16_t w0_prev_strb_ = 0;
  uint8_t  w0_prev_last_ = 0;
  std::mt19937 rng_;
};

} // namespace airtllm_sim

#endif // AIRTLLM_AXI4_MEM_BFM_HPP
