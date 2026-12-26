#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#ifndef _FILE_OFFSET_BITS
#define _FILE_OFFSET_BITS 64
#endif

#include "airtllm_runtime.h"
#include "airtllm_bfp41_ref.h"
#include "airtllm_json.h"

#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#define ARENA_ALIGN_BYTES       ((uint64_t)AIRTLLM_MODEA_SUPERBLOCK_BYTES)
#define DEFAULT_BOOT_STAGE_B    (16ull * 1024ull * 1024ull)
#define MIN_BOOT_STAGE_B        (4ull * 1024ull * 1024ull)
#define FILE_IO_CHUNK_BYTES     (4ull * 1024ull * 1024ull)

typedef struct {
  uint64_t    start;
  uint64_t    end;
  const char *name;
} arena_span_t;

static double mono_now_sec(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

static int pread_exact(int fd, void *buf, size_t nbytes, uint64_t off) {
  uint8_t *p = (uint8_t *)buf;
  size_t done = 0u;
  while (done < nbytes) {
    ssize_t r = pread(fd, p + done, nbytes - done, (off_t)(off + done));
    if (r < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    if (r == 0) return -1;
    done += (size_t)r;
  }
  return 0;
}

static int pread_or_zero(int fd, void *buf, size_t nbytes, uint64_t off, uint64_t file_limit) {
  memset(buf, 0, nbytes);
  if (fd < 0 || off >= file_limit || nbytes == 0u) return 0;
  uint64_t avail = file_limit - off;
  size_t to_read = (avail < (uint64_t)nbytes) ? (size_t)avail : nbytes;
  return pread_exact(fd, buf, to_read, off);
}

static int span_cmp(const void *a, const void *b) {
  const arena_span_t *sa = (const arena_span_t *)a;
  const arena_span_t *sb = (const arena_span_t *)b;
  if (sa->start < sb->start) return -1;
  if (sa->start > sb->start) return 1;
  if (sa->end < sb->end) return -1;
  if (sa->end > sb->end) return 1;
  return 0;
}

/* First-fit 16 KiB-aligned allocation inside [arena_lo, arena_hi) avoiding all existing spans. */
static bool arena_alloc_gap(arena_span_t *spans, size_t *n_spans, size_t max_spans,
                            uint64_t arena_lo, uint64_t arena_hi,
                            uint64_t raw_size, const char *name,
                            uint64_t *out_base, uint64_t *out_aligned_size) {
  if (raw_size == 0u) {
    *out_base = 0u;
    *out_aligned_size = 0u;
    return true;
  }
  if (*n_spans >= max_spans) return false;
  uint64_t sz = airtllm_align_up_u64(raw_size, ARENA_ALIGN_BYTES);
  if (sz < raw_size || sz > (arena_hi - arena_lo)) return false;

  qsort(spans, *n_spans, sizeof(arena_span_t), span_cmp);

  uint64_t cursor = arena_lo;
  for (size_t i = 0u; i <= *n_spans; ++i) {
    uint64_t gap_hi = (i < *n_spans) ? spans[i].start : arena_hi;
    uint64_t cand = airtllm_align_up_u64(cursor, ARENA_ALIGN_BYTES);
    if (cand >= cursor && cand <= gap_hi && (gap_hi - cand) >= sz) {
      spans[*n_spans].start = cand;
      spans[*n_spans].end   = cand + sz;
      spans[*n_spans].name  = name;
      (*n_spans)++;
      *out_base = cand;
      *out_aligned_size = sz;
      return true;
    }
    if (i < *n_spans && spans[i].end > cursor) {
      cursor = spans[i].end;
    }
  }
  return false;
}

static bool arena_verify_no_overlap(const arena_span_t *spans, size_t n_spans,
                                    uint64_t arena_lo, uint64_t arena_hi,
                                    uint64_t *out_high_water) {
  uint64_t hi = arena_lo;
  for (size_t i = 0u; i < n_spans; ++i) {
    if (spans[i].end <= spans[i].start) return false;
    if (spans[i].start < arena_lo || spans[i].end > arena_hi) return false;
    if ((spans[i].start & (ARENA_ALIGN_BYTES - 1ull)) != 0ull) return false;
    if (spans[i].end > hi) hi = spans[i].end;
    for (size_t j = i + 1u; j < n_spans; ++j) {
      if (spans[i].start < spans[j].end && spans[j].start < spans[i].end) {
        return false;
      }
    }
  }
  *out_high_water = hi;
  return true;
}

/* ============================================================================
 * 1. Compact Real-Silicon PS-DDR4 Arena Allocator
 * ============================================================================ */
int airtllm_arena_plan(const airtllm_arena_req_t *req, airtllm_arena_t *out) {
  if (!req || !out) return -1;
  memset(out, 0, sizeof(*out));

  if ((req->ddr_base & (ARENA_ALIGN_BYTES - 1ull)) != 0ull) return -1;
  if ((req->ddr_size & (ARENA_ALIGN_BYTES - 1ull)) != 0ull) return -1;
  if (req->ddr_size < (16ull * 1024ull * 1024ull)) return -1;
  if (req->ddr_base > UINT64_MAX - req->ddr_size) return -1;

  uint64_t arena_lo = req->ddr_base;
  uint64_t arena_hi = req->ddr_base + req->ddr_size;

  out->ddr_base = arena_lo;
  out->ddr_size = req->ddr_size;

  arena_span_t spans[16];
  size_t n_spans = 0u;

  /* Fixed relative regions anchored at ddr_base (CH2_BASE). */
  if (req->ch2_wgt_bytes > 0u) {
    uint64_t sz = airtllm_align_up_u64(req->ch2_wgt_bytes, ARENA_ALIGN_BYTES);
    if (sz < req->ch2_wgt_bytes || sz > req->ddr_size) return -1;
    out->ch2_wgt_base  = arena_lo;
    out->ch2_wgt_bytes = req->ch2_wgt_bytes;
    spans[n_spans++]   = (arena_span_t){arena_lo, arena_lo + sz, "ch2_wgt"};
  } else {
    out->ch2_wgt_base  = arena_lo;
    out->ch2_wgt_bytes = 0u;
  }

  if (req->sc_aux_bytes > 0u) {
    if ((req->sc_aux_rel_byte & (ARENA_ALIGN_BYTES - 1ull)) != 0ull) return -1;
    uint64_t sz = airtllm_align_up_u64(req->sc_aux_bytes, ARENA_ALIGN_BYTES);
    if (req->sc_aux_rel_byte > req->ddr_size || sz > req->ddr_size - req->sc_aux_rel_byte) {
      return -1;
    }
    uint64_t base = arena_lo + req->sc_aux_rel_byte;
    out->sc_aux_base  = base;
    out->sc_aux_bytes = req->sc_aux_bytes;
    spans[n_spans++]  = (arena_span_t){base, base + sz, "sc_aux"};
  }

  if (req->kv_rel_end > req->kv_rel_start) {
    if ((req->kv_rel_start & (ARENA_ALIGN_BYTES - 1ull)) != 0ull) return -1;
    uint64_t kv_end_al = airtllm_align_up_u64(req->kv_rel_end, ARENA_ALIGN_BYTES);
    if (kv_end_al < req->kv_rel_end || kv_end_al > req->ddr_size) return -1;
    out->kv_base     = arena_lo + req->kv_rel_start;
    out->kv_end      = arena_lo + kv_end_al;
    spans[n_spans++] = (arena_span_t){out->kv_base, out->kv_end, "kv"};
  }

  if (req->moe_bias_bytes > 0u) {
    if ((req->moe_bias_rel_byte & (ARENA_ALIGN_BYTES - 1ull)) != 0ull) return -1;
    uint64_t sz = airtllm_align_up_u64(req->moe_bias_bytes, ARENA_ALIGN_BYTES);
    if (req->moe_bias_rel_byte > req->ddr_size || sz > req->ddr_size - req->moe_bias_rel_byte) {
      return -1;
    }
    uint64_t base = arena_lo + req->moe_bias_rel_byte;
    out->moe_bias_base  = base;
    out->moe_bias_bytes = req->moe_bias_bytes;
    spans[n_spans++]    = (arena_span_t){base, base + sz, "moe_bias"};
  }

  /* Verify fixed regions themselves do not overlap. */
  uint64_t hw_tmp = arena_lo;
  if (!arena_verify_no_overlap(spans, n_spans, arena_lo, arena_hi, &hw_tmp)) {
    return -1;
  }

  /* Dynamic regions: gamma_hub, qkn_gamma, prefill_emb, boot_stage, emb_table. */
  uint64_t dummy_al = 0u;
  if (!arena_alloc_gap(spans, &n_spans, 16u, arena_lo, arena_hi,
                       req->gamma_hub_bytes, "gamma_hub",
                       &out->gamma_hub_base, &dummy_al)) {
    return -1;
  }
  out->gamma_hub_bytes = req->gamma_hub_bytes;

  if (!arena_alloc_gap(spans, &n_spans, 16u, arena_lo, arena_hi,
                       req->qkn_gamma_bytes, "qkn_gamma",
                       &out->qkn_gamma_base, &dummy_al)) {
    return -1;
  }
  out->qkn_gamma_bytes = req->qkn_gamma_bytes;

  uint64_t pf_req = (req->hidden_row_bytes > 0u)
                        ? (req->hidden_row_bytes * (uint64_t)AIRTLLM_MAX_BATCH_C)
                        : 0u;
  if (!arena_alloc_gap(spans, &n_spans, 16u, arena_lo, arena_hi,
                       pf_req, "prefill_emb",
                       &out->prefill_emb_base, &dummy_al)) {
    return -1;
  }
  out->prefill_emb_bytes = pf_req;

  /* Scheme-A staging buffer: requested (default 16 MiB), shrink to 4 MiB if tight. */
  uint64_t boot_req = (req->boot_stage_bytes > 0u) ? req->boot_stage_bytes : DEFAULT_BOOT_STAGE_B;
  boot_req = airtllm_align_up_u64(boot_req, ARENA_ALIGN_BYTES);
  uint64_t boot_al = 0u;
  if (!arena_alloc_gap(spans, &n_spans, 16u, arena_lo, arena_hi,
                       boot_req, "boot_stage",
                       &out->boot_stage_base, &boot_al)) {
    if (boot_req > MIN_BOOT_STAGE_B &&
        arena_alloc_gap(spans, &n_spans, 16u, arena_lo, arena_hi,
                        MIN_BOOT_STAGE_B, "boot_stage",
                        &out->boot_stage_base, &boot_al)) {
      /* Shrunk cleanly to 4 MiB. */
    } else if (arena_alloc_gap(spans, &n_spans, 16u, arena_lo, arena_hi,
                               1024ull * 1024ull, "boot_stage",
                               &out->boot_stage_base, &boot_al)) {
      /* Minimal 1 MiB fallback for tiny smoke arenas. */
    } else {
      return -1;
    }
  }
  out->boot_stage_bytes = boot_al;

  /* Embedding table: try full resident if allowed, else automatic single-row on-demand slot. */
  uint64_t emb_al = 0u;
  if (req->emb_full_bytes > 0u && !req->force_emb_on_demand &&
      arena_alloc_gap(spans, &n_spans, 16u, arena_lo, arena_hi,
                      req->emb_full_bytes, "emb_table",
                      &out->emb_table_base, &emb_al)) {
    out->emb_table_bytes = req->emb_full_bytes;
    out->emb_on_demand   = false;
  } else if (req->hidden_row_bytes > 0u) {
    if (!arena_alloc_gap(spans, &n_spans, 16u, arena_lo, arena_hi,
                         req->hidden_row_bytes, "emb_slot",
                         &out->emb_table_base, &emb_al)) {
      return -1;
    }
    out->emb_table_bytes = emb_al;
    out->emb_on_demand   = true;
  } else {
    out->emb_table_base  = 0u;
    out->emb_table_bytes = 0u;
    out->emb_on_demand   = req->force_emb_on_demand;
  }

  /* Final explicit pairwise non-overlap + bounds audit. */
  if (!arena_verify_no_overlap(spans, n_spans, arena_lo, arena_hi, &out->high_water_end)) {
    return -1;
  }
  return 0;
}

void airtllm_arena_print(const airtllm_arena_t *a) {
  if (!a) return;
  double used_mb  = (double)(a->high_water_end - a->ddr_base) / (1024.0 * 1024.0);
  double total_mb = (double)a->ddr_size / (1024.0 * 1024.0);
  printf("[ARENA] PS-DDR4 [0x%010" PRIx64 ", 0x%010" PRIx64 ") total=%.1f MiB high_water=%.1f MiB (%.1f%%)\n",
         a->ddr_base, a->ddr_base + a->ddr_size, total_mb, used_mb,
         (total_mb > 0.0) ? (100.0 * used_mb / total_mb) : 0.0);
  if (a->ch2_wgt_bytes > 0u) {
    printf("  ch2_wgt     : 0x%010" PRIx64 " (%.2f MiB)\n",
           a->ch2_wgt_base, (double)a->ch2_wgt_bytes / (1024.0 * 1024.0));
  }
  if (a->sc_aux_bytes > 0u) {
    printf("  sc_aux      : 0x%010" PRIx64 " (%.2f KiB)\n",
           a->sc_aux_base, (double)a->sc_aux_bytes / 1024.0);
  }
  if (a->kv_end > a->kv_base) {
    printf("  kv_cache    : 0x%010" PRIx64 " .. 0x%010" PRIx64 " (%.2f MiB)\n",
           a->kv_base, a->kv_end, (double)(a->kv_end - a->kv_base) / (1024.0 * 1024.0));
  }
  if (a->moe_bias_bytes > 0u) {
    printf("  moe_bias    : 0x%010" PRIx64 " (%" PRIu64 " B)\n",
           a->moe_bias_base, a->moe_bias_bytes);
  }
  if (a->gamma_hub_bytes > 0u) {
    printf("  gamma_hub   : 0x%010" PRIx64 " (%.2f KiB)\n",
           a->gamma_hub_base, (double)a->gamma_hub_bytes / 1024.0);
  }
  if (a->qkn_gamma_bytes > 0u) {
    printf("  qkn_gamma   : 0x%010" PRIx64 " (%.2f KiB)\n",
           a->qkn_gamma_base, (double)a->qkn_gamma_bytes / 1024.0);
  }
  if (a->prefill_emb_bytes > 0u) {
    printf("  prefill_emb : 0x%010" PRIx64 " (%.2f KiB)\n",
           a->prefill_emb_base, (double)a->prefill_emb_bytes / 1024.0);
  }
  if (a->boot_stage_bytes > 0u) {
    printf("  boot_stage  : 0x%010" PRIx64 " (%.2f MiB)\n",
           a->boot_stage_base, (double)a->boot_stage_bytes / (1024.0 * 1024.0));
  }
  if (a->emb_table_bytes > 0u) {
    printf("  emb_table   : 0x%010" PRIx64 " (%.2f MiB, %s)\n",
           a->emb_table_base, (double)a->emb_table_bytes / (1024.0 * 1024.0),
           a->emb_on_demand ? "on-demand" : "resident");
  }
}

/* ============================================================================
 * 2. Embedding Source (Raw BF16 or HuggingFace .safetensors)
 * ============================================================================ */
int airtllm_emb_src_open_raw(airtllm_emb_src_t *src, const char *bin_path, size_t row_bytes) {
  if (!src || !bin_path || row_bytes == 0u) return -1;
  memset(src, 0, sizeof(*src));
  src->fd = -1;

  int fd = open(bin_path, O_RDONLY);
  if (fd < 0) return -1;

  struct stat st;
  if (fstat(fd, &st) != 0 || st.st_size < (off_t)row_bytes) {
    close(fd);
    return -1;
  }
  src->fd            = fd;
  src->file_base_off = 0u;
  src->total_bytes   = (uint64_t)st.st_size;
  src->row_bytes     = row_bytes;
  return 0;
}

int airtllm_emb_src_open_safetensors(airtllm_emb_src_t *src, const char *st_path,
                                     const char *tensor_name, size_t row_bytes) {
  if (!src || !st_path || !tensor_name || row_bytes == 0u) return -1;
  memset(src, 0, sizeof(*src));
  src->fd = -1;

  uint64_t off = 0u, len = 0u;
  if (!airtllm_safetensors_locate(st_path, tensor_name, &off, &len)) return -1;
  if (len < (uint64_t)row_bytes) return -1;

  int fd = open(st_path, O_RDONLY);
  if (fd < 0) return -1;

  src->fd            = fd;
  src->file_base_off = off;
  src->total_bytes   = len;
  src->row_bytes     = row_bytes;
  return 0;
}

void airtllm_emb_src_close(airtllm_emb_src_t *src) {
  if (!src) return;
  if (src->fd >= 0) {
    close(src->fd);
    src->fd = -1;
  }
  src->file_base_off = 0u;
  src->total_bytes   = 0u;
  src->row_bytes     = 0u;
}

int airtllm_emb_src_read_row(const airtllm_emb_src_t *src, uint32_t tok_id, void *dst) {
  if (!src || src->fd < 0 || !dst || src->row_bytes == 0u) return -1;
  uint64_t rel = (uint64_t)tok_id * (uint64_t)src->row_bytes;
  if (rel > src->total_bytes || (uint64_t)src->row_bytes > src->total_bytes - rel) {
    return -1;
  }
  return pread_exact(src->fd, dst, src->row_bytes, src->file_base_off + rel);
}

/* ============================================================================
 * 3. Static & Per-Step CSR Configuration
 * ============================================================================ */
void airtllm_program_static_csrs(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                                 const airtllm_model_cfg_t *mcfg, uint32_t wdt_limit) {
  if (!hal || !arena || !mcfg) return;
  uint64_t ch2_base = arena->ddr_base;
  uint64_t emb_base = arena->emb_table_base;
  uint64_t ocm_base = hal->cfg.ocm_phys_base;
  uint64_t gam_base = arena->gamma_hub_base;

  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_CH2_BASE_LO,    (uint32_t)(ch2_base & 0xFFFFFFFFull));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_CH2_BASE_HI,    (uint32_t)(ch2_base >> 32));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_EMB_BASE_LO,    (uint32_t)(emb_base & 0xFFFFFFFFull));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_EMB_BASE_HI,    (uint32_t)(emb_base >> 32));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_OCM_BASE_LO,    (uint32_t)(ocm_base & 0xFFFFFFFFull));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_OCM_BASE_HI,    (uint32_t)(ocm_base >> 32));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_GAMMA_DDR_LO,   (uint32_t)(gam_base & 0xFFFFFFFFull));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_GAMMA_DDR_HI,   (uint32_t)(gam_base >> 32));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_RMS_EPS,        mcfg->rms_eps_u32);
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_VOCAB_SIZE,     mcfg->vocab_size);
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_LMH_SPLIT_LO,
                       (mcfg->lmh_splits[0] & 0xFFFFu) | ((mcfg->lmh_splits[1] & 0xFFFFu) << 16));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_LMH_SPLIT_HI,   mcfg->lmh_splits[2]);
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_WDT_LIMIT,
                       (wdt_limit != 0u) ? wdt_limit : AIRTLLM_DEFAULT_WDT_CYCLES);
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_STEP_POS_HI,    0u);
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_KV_HEAD_STRIDE, mcfg->kv_head_stride_beats);
}

void airtllm_set_step_csr(airtllm_hal_t *hal, uint32_t tok_id,
                          uint32_t pos_20b, uint32_t kv_len_20b,
                          uint8_t batch_m, bool is_prefill,
                          bool is_lfm25, bool use_nvfp4_lmh) {
  if (!hal) return;
  uint32_t pos_lo   = pos_20b & 0xFFFFu;
  uint32_t kvl_lo   = kv_len_20b & 0xFFFFu;
  uint32_t pos_hi   = (pos_20b >> 16) & 0xFu;
  uint32_t kvl_hi   = (kv_len_20b >> 16) & 0xFu;
  uint32_t step_bat = (uint32_t)batch_m
                    | (is_prefill    ? AIRTLLM_STEP_IS_PREFILL    : 0u)
                    | (is_lfm25      ? AIRTLLM_STEP_IS_LFM25      : 0u)
                    | (use_nvfp4_lmh ? AIRTLLM_STEP_USE_NVFP4_LMH : 0u);

  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_STEP_TOK_ID, tok_id & 0x3FFFFu);
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_STEP_POS,    pos_lo | (kvl_lo << 16));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_STEP_POS_HI, pos_hi | (kvl_hi << 16));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_STEP_BATCH,  step_bat);
}

/* ============================================================================
 * 4. Scheme-A Chunked Dual-Channel PL MIG0+MIG1 Boot Loaders
 * ============================================================================ */
static int run_one_boot_chunk(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                              uint32_t dst_ch01_beat, uint32_t chunk_lin_beats,
                              uint32_t timeout_ms) {
  airtllm_desc256_t d;
  memset(&d, 0, sizeof(d));
  d.opcode         = (uint8_t)AIRTLLM_OP_BOOT_WGT_LOAD;
  d.ch_mask        = 0x3u;
  d.flag_last_desc = true;
  d.base_ch0_beat  = dst_ch01_beat;
  d.base_ch1_beat  = dst_ch01_beat;
  d.base_ch2_beat  = (uint32_t)((arena->boot_stage_base - arena->ddr_base) >> 6);
  d.aux_word_lo    = chunk_lin_beats;
  d.aux_word_hi    = 0x0003u;

  uint32_t w[8];
  airtllm_desc_pack(&d, w);
  if (airtllm_hal_write_descs(hal, w, 1u, 0u) != 0) return -1;

  airtllm_run_res_t rr;
  if (airtllm_hal_run_descs(hal, 0u, 1u, timeout_ms, true, &rr) != 0 || !rr.ok) {
    fprintf(stderr, "[ERROR][BOOT] OP_BOOT_WGT_LOAD failed dst_beat=0x%x beats=%u st=0x%08x err=0x%08x to=%d\n",
            dst_ch01_beat, chunk_lin_beats, rr.status, rr.err_detail, rr.timeout ? 1 : 0);
    return -1;
  }
  return 0;
}

int airtllm_boot_stream_interleaved_file(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                                         const char *boot_modea_path,
                                         uint64_t total_linear_beats,
                                         uint32_t dst_ch01_base_beat,
                                         uint32_t timeout_ms_per_chunk,
                                         double *out_gbps, double *out_sec) {
  if (!hal || !arena || !boot_modea_path || arena->boot_stage_bytes < ARENA_ALIGN_BYTES) {
    return -1;
  }
  if ((total_linear_beats & 1ull) != 0ull) return -1;
  if (total_linear_beats == 0u) {
    if (out_gbps) *out_gbps = 0.0;
    if (out_sec)  *out_sec  = 0.0;
    return 0;
  }

  int fd = open(boot_modea_path, O_RDONLY);
  if (fd < 0) return -1;
  struct stat st;
  if (fstat(fd, &st) != 0) {
    close(fd);
    return -1;
  }
  uint64_t file_sz = (uint64_t)st.st_size;

  /* Chunk size is a multiple of 16 KiB Mode-A superblocks (256 linear beats = 128 beats/ch). */
  uint64_t max_sb = arena->boot_stage_bytes / ARENA_ALIGN_BYTES;
  if (max_sb == 0u) {
    close(fd);
    return -1;
  }
  size_t chunk_cap_bytes = (size_t)(max_sb * ARENA_ALIGN_BYTES);
  uint8_t *host_buf = (uint8_t *)malloc(chunk_cap_bytes);
  if (!host_buf) {
    close(fd);
    return -1;
  }

  double t0 = mono_now_sec();
  uint64_t lin_done = 0u;
  int rc = 0;

  while (lin_done < total_linear_beats) {
    uint64_t rem_lin = total_linear_beats - lin_done;
    uint64_t max_lin = max_sb * (uint64_t)AIRTLLM_MODEA_SUBPAGE_BEATS;
    uint64_t this_lin = (rem_lin < max_lin) ? rem_lin : max_lin;
    size_t this_modea_bytes = airtllm_modea_padded_bytes((size_t)this_lin);
    uint64_t file_off = (lin_done >> 8) * ARENA_ALIGN_BYTES;

    if (pread_or_zero(fd, host_buf, this_modea_bytes, file_off, file_sz) != 0) {
      rc = -1;
      break;
    }
    if (airtllm_hal_ddr_write(hal, arena->boot_stage_base, host_buf, this_modea_bytes) != 0) {
      rc = -1;
      break;
    }
    uint32_t cur_dst = dst_ch01_base_beat + (uint32_t)(lin_done >> 1);
    if (run_one_boot_chunk(hal, arena, cur_dst, (uint32_t)this_lin, timeout_ms_per_chunk) != 0) {
      rc = -1;
      break;
    }
    lin_done += this_lin;
  }

  double dt = mono_now_sec() - t0;
  free(host_buf);
  close(fd);

  if (rc == 0) {
    double bytes_moved = (double)total_linear_beats * 64.0;
    if (out_sec)  *out_sec  = dt;
    if (out_gbps) *out_gbps = (dt > 0.0) ? (bytes_moved / (dt * 1e9)) : 0.0;
  }
  return rc;
}

int airtllm_boot_stream_ch01_files(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                                   const char *ch0_lin_path, const char *ch1_lin_path,
                                   uint64_t ch0_bytes, uint64_t ch1_bytes,
                                   uint32_t dst_ch01_base_beat,
                                   uint32_t timeout_ms_per_chunk,
                                   double *out_gbps, double *out_sec) {
  if (!hal || !arena || !ch0_lin_path || !ch1_lin_path ||
      arena->boot_stage_bytes < ARENA_ALIGN_BYTES) {
    return -1;
  }
  uint64_t max_bytes = (ch0_bytes > ch1_bytes) ? ch0_bytes : ch1_bytes;
  uint64_t total_beats_per_ch = (max_bytes + 63ull) / 64ull;
  if (total_beats_per_ch == 0u) {
    if (out_gbps) *out_gbps = 0.0;
    if (out_sec)  *out_sec  = 0.0;
    return 0;
  }

  int fd0 = open(ch0_lin_path, O_RDONLY);
  int fd1 = open(ch1_lin_path, O_RDONLY);
  if (fd0 < 0 || fd1 < 0) {
    if (fd0 >= 0) close(fd0);
    if (fd1 >= 0) close(fd1);
    return -1;
  }

  /* Cap chunk to <= boot_stage_bytes (multiple of 128 beats/ch = 256 lin beats = 16 KiB). */
  uint64_t max_sb = arena->boot_stage_bytes / ARENA_ALIGN_BYTES;
  uint64_t max_per_ch = max_sb * 128ull;
  size_t modea_cap = (size_t)(max_sb * ARENA_ALIGN_BYTES);
  size_t lin_cap   = (size_t)(max_per_ch * 64ull);

  uint8_t *buf0  = (uint8_t *)malloc(lin_cap);
  uint8_t *buf1  = (uint8_t *)malloc(lin_cap);
  uint8_t *modea = (uint8_t *)malloc(modea_cap);
  if (!buf0 || !buf1 || !modea) {
    free(buf0);
    free(buf1);
    free(modea);
    close(fd0);
    close(fd1);
    return -1;
  }

  double t0 = mono_now_sec();
  uint64_t done_per_ch = 0u;
  int rc = 0;

  while (done_per_ch < total_beats_per_ch) {
    uint64_t rem = total_beats_per_ch - done_per_ch;
    uint64_t this_per_ch = (rem < max_per_ch) ? rem : max_per_ch;
    size_t this_lin_bytes = (size_t)(this_per_ch * 64ull);
    uint64_t byte_off = done_per_ch * 64ull;

    if (pread_or_zero(fd0, buf0, this_lin_bytes, byte_off, ch0_bytes) != 0 ||
        pread_or_zero(fd1, buf1, this_lin_bytes, byte_off, ch1_bytes) != 0) {
      rc = -1;
      break;
    }

    size_t out_bytes = airtllm_scheme_a_pack_chunk(buf0, buf1, (size_t)this_per_ch,
                                                   modea, modea_cap);
    if (out_bytes == 0u) {
      rc = -1;
      break;
    }
    if (airtllm_hal_ddr_write(hal, arena->boot_stage_base, modea, out_bytes) != 0) {
      rc = -1;
      break;
    }
    uint32_t cur_dst = dst_ch01_base_beat + (uint32_t)done_per_ch;
    if (run_one_boot_chunk(hal, arena, cur_dst, (uint32_t)(this_per_ch * 2ull),
                           timeout_ms_per_chunk) != 0) {
      rc = -1;
      break;
    }
    done_per_ch += this_per_ch;
  }

  double dt = mono_now_sec() - t0;
  free(buf0);
  free(buf1);
  free(modea);
  close(fd0);
  close(fd1);

  if (rc == 0) {
    double bytes_moved = (double)(total_beats_per_ch * 2ull) * 64.0;
    if (out_sec)  *out_sec  = dt;
    if (out_gbps) *out_gbps = (dt > 0.0) ? (bytes_moved / (dt * 1e9)) : 0.0;
  }
  return rc;
}

int airtllm_boot_stream_ch01_mem(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                                 const uint8_t *ch0_buf, const uint8_t *ch1_buf,
                                 size_t n_beats_per_ch, uint32_t dst_ch01_base_beat,
                                 uint32_t timeout_ms) {
  if (!hal || !arena || !ch0_buf || !ch1_buf || arena->boot_stage_bytes < ARENA_ALIGN_BYTES) {
    return -1;
  }
  if (n_beats_per_ch == 0u) return 0;

  uint64_t max_sb = arena->boot_stage_bytes / ARENA_ALIGN_BYTES;
  size_t max_per_ch = (size_t)(max_sb * 128ull);
  size_t alloc_per_ch = (n_beats_per_ch < max_per_ch) ? n_beats_per_ch : max_per_ch;
  size_t modea_cap = airtllm_modea_padded_bytes(alloc_per_ch * 2u);

  uint8_t *modea = (uint8_t *)malloc(modea_cap);
  if (!modea) return -1;

  size_t done = 0u;
  int rc = 0;
  while (done < n_beats_per_ch) {
    size_t rem = n_beats_per_ch - done;
    size_t chunk = (rem < alloc_per_ch) ? rem : alloc_per_ch;
    size_t out_bytes = airtllm_scheme_a_pack_chunk(ch0_buf + done * 64u,
                                                   ch1_buf + done * 64u,
                                                   chunk, modea, modea_cap);
    if (out_bytes == 0u) {
      rc = -1;
      break;
    }
    if (airtllm_hal_ddr_write(hal, arena->boot_stage_base, modea, out_bytes) != 0) {
      rc = -1;
      break;
    }
    uint32_t cur_dst = dst_ch01_base_beat + (uint32_t)done;
    if (run_one_boot_chunk(hal, arena, cur_dst, (uint32_t)(chunk * 2u), timeout_ms) != 0) {
      rc = -1;
      break;
    }
    done += chunk;
  }

  free(modea);
  return rc;
}

/* ============================================================================
 * 5. Direct PS-DDR4 File Loader, Gamma Load, Embeddings, Prefill & TopK Audit
 * ============================================================================ */
int airtllm_load_file_to_ddr(airtllm_hal_t *hal, uint64_t phys_addr,
                             const char *path, uint64_t file_off, uint64_t nbytes) {
  if (!hal || !path) return -1;
  int fd = open(path, O_RDONLY);
  if (fd < 0) return -1;

  struct stat st;
  if (fstat(fd, &st) != 0) {
    close(fd);
    return -1;
  }
  uint64_t file_sz = (uint64_t)st.st_size;
  if (file_off > file_sz) {
    close(fd);
    return -1;
  }
  uint64_t total = (nbytes == 0u) ? (file_sz - file_off) : nbytes;
  if (total > file_sz - file_off) {
    close(fd);
    return -1;
  }
  if (total == 0u) {
    close(fd);
    return 0;
  }

  size_t chunk_cap = (total < FILE_IO_CHUNK_BYTES) ? (size_t)total : (size_t)FILE_IO_CHUNK_BYTES;
  uint8_t *buf = (uint8_t *)malloc(chunk_cap);
  if (!buf) {
    close(fd);
    return -1;
  }

  uint64_t done = 0u;
  int rc = 0;
  while (done < total) {
    uint64_t rem = total - done;
    size_t chunk = (rem < (uint64_t)chunk_cap) ? (size_t)rem : chunk_cap;
    if (pread_exact(fd, buf, chunk, file_off + done) != 0) {
      rc = -1;
      break;
    }
    if (airtllm_hal_ddr_write(hal, phys_addr + done, buf, chunk) != 0) {
      rc = -1;
      break;
    }
    done += (uint64_t)chunk;
  }

  free(buf);
  close(fd);
  return rc;
}

int airtllm_load_gammas_hw(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                           uint32_t hidden_size, uint32_t head_dim,
                           uint32_t timeout_ms, airtllm_run_res_t *out_res) {
  if (!hal || !arena) return -1;
  uint32_t words[16];
  memset(words, 0, sizeof(words));
  uint16_t cnt = 0u;

  bool has_hub = (arena->gamma_hub_bytes > 0u);
  bool has_qkn = (arena->qkn_gamma_bytes > 0u);
  if (!has_hub && !has_qkn) {
    if (out_res) {
      memset(out_res, 0, sizeof(*out_res));
      out_res->ok = true;
    }
    return 0;
  }

  if (has_hub) {
    airtllm_desc256_t d;
    memset(&d, 0, sizeof(d));
    d.opcode         = (uint8_t)AIRTLLM_OP_LOAD_HUB_GAMMA;
    d.ch_mask        = 0x7u;
    d.flag_last_desc = !has_qkn;
    d.dim_k          = (uint16_t)hidden_size;
    d.base_ch2_beat  = (uint32_t)((arena->gamma_hub_base - arena->ddr_base) >> 6);
    d.aux_word_lo    = (uint32_t)(arena->gamma_hub_bytes / 16u);
    airtllm_desc_pack(&d, &words[cnt * 8u]);
    cnt++;
  }

  if (has_qkn) {
    airtllm_desc256_t d;
    memset(&d, 0, sizeof(d));
    d.opcode         = (uint8_t)AIRTLLM_OP_LOAD_QKN_GAMMA;
    d.ch_mask        = 0x7u;
    d.flag_last_desc = true;
    d.dim_k          = (uint16_t)head_dim;
    d.base_ch2_beat  = (uint32_t)((arena->qkn_gamma_base - arena->ddr_base) >> 6);
    d.aux_word_lo    = (uint32_t)(arena->qkn_gamma_bytes / 16u);
    airtllm_desc_pack(&d, &words[cnt * 8u]);
    cnt++;
  }

  if (airtllm_hal_write_descs(hal, words, cnt, 0u) != 0) return -1;
  airtllm_run_res_t rr;
  int rc = airtllm_hal_run_descs(hal, 0u, cnt, timeout_ms, true, &rr);
  if (out_res) *out_res = rr;
  return (rc == 0 && rr.ok) ? 0 : -1;
}

int airtllm_prepare_step_embedding(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                                   const airtllm_emb_src_t *emb_src,
                                   uint32_t tok_id, uint32_t *out_eff_tok_id) {
  if (!hal || !arena || !out_eff_tok_id) return -1;
  if (!arena->emb_on_demand) {
    *out_eff_tok_id = tok_id;
    return 0;
  }
  if (!emb_src || emb_src->row_bytes == 0u) return -1;

  uint8_t *row_buf = (uint8_t *)malloc(emb_src->row_bytes);
  if (!row_buf) return -1;

  int rc = airtllm_emb_src_read_row(emb_src, tok_id, row_buf);
  if (rc == 0) {
    rc = airtllm_hal_ddr_write(hal, arena->emb_table_base, row_buf, emb_src->row_bytes);
  }
  free(row_buf);
  if (rc != 0) return -1;

  *out_eff_tok_id = 0u;
  return 0;
}

int airtllm_run_prefill(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                        const airtllm_model_cfg_t *mcfg, const airtllm_emb_src_t *emb_src,
                        const uint32_t *prompt_ids, uint8_t batch_m,
                        uint32_t start_pos, uint32_t timeout_ms,
                        airtllm_run_res_t *out_res) {
  if (!hal || !arena || !mcfg || !prompt_ids) return -1;
  if (batch_m == 0u || batch_m > AIRTLLM_MAX_BATCH_C) return -1;
  if (mcfg->desc_count < 4u || !mcfg->desc_words) return -1;

  size_t row_bytes = (size_t)mcfg->hidden_size * 2u;
  size_t total_bytes = (size_t)batch_m * row_bytes;
  if (total_bytes > arena->prefill_emb_bytes) return -1;

  uint8_t *pf_buf = (uint8_t *)malloc(total_bytes);
  if (!pf_buf) return -1;

  int rc = 0;
  for (uint8_t r = 0u; r < batch_m; ++r) {
    if (emb_src && emb_src->fd >= 0) {
      rc = airtllm_emb_src_read_row(emb_src, prompt_ids[r], pf_buf + (size_t)r * row_bytes);
    } else if (!arena->emb_on_demand) {
      uint64_t src_addr = arena->emb_table_base + (uint64_t)prompt_ids[r] * (uint64_t)row_bytes;
      rc = airtllm_hal_ddr_read(hal, src_addr, pf_buf + (size_t)r * row_bytes, row_bytes);
    } else {
      rc = -1;
    }
    if (rc != 0) break;
  }

  if (rc == 0) {
    rc = airtllm_hal_ddr_write(hal, arena->prefill_emb_base, pf_buf, total_bytes);
  }
  free(pf_buf);
  if (rc != 0) return -1;

  /* Patch desc[0].aux_word_lo = batch_m * (row_bytes / 16) and EMB_BASE -> prefill_emb_base. */
  uint32_t d0_patch[8];
  memcpy(d0_patch, mcfg->desc_words, sizeof(d0_patch));
  d0_patch[6] = (uint32_t)batch_m * (uint32_t)(row_bytes / 16u);
  if (airtllm_hal_write_descs(hal, d0_patch, 1u, 0u) != 0) return -1;

  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_EMB_BASE_LO,
                       (uint32_t)(arena->prefill_emb_base & 0xFFFFFFFFull));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_EMB_BASE_HI,
                       (uint32_t)(arena->prefill_emb_base >> 32));
  airtllm_set_step_csr(hal, 0u, start_pos, start_pos + (uint32_t)batch_m,
                       batch_m, true, mcfg->is_lfm25, mcfg->use_nvfp4_lmh);

  airtllm_run_res_t rr;
  uint16_t run_cnt = (uint16_t)(mcfg->desc_count - 3u);
  int run_rc = airtllm_hal_run_descs(hal, 0u, run_cnt, timeout_ms, true, &rr);
  if (out_res) *out_res = rr;

  /* Always restore original desc[0] and EMB_BASE. */
  (void)airtllm_hal_write_descs(hal, mcfg->desc_words, 1u, 0u);
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_EMB_BASE_LO,
                       (uint32_t)(arena->emb_table_base & 0xFFFFFFFFull));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_EMB_BASE_HI,
                       (uint32_t)(arena->emb_table_base >> 32));

  return (run_rc == 0 && rr.ok) ? 0 : -1;
}

int airtllm_read_and_audit_topk16(airtllm_hal_t *hal, bool check_ocm,
                                  const airtllm_topk_entry_t *golden_opt,
                                  airtllm_topk_audit_t *out_audit) {
  if (!hal || !out_audit) return -1;
  memset(out_audit, 0, sizeof(*out_audit));

  /* CSR TOPK_BASE layout: word0 (+0) = score_u32, word1 (+4) = global_id. */
  for (uint32_t i = 0u; i < AIRTLLM_GLOBAL_TOPK_K; ++i) {
    uint16_t off = (uint16_t)(AIRTLLM_CSR_TOPK_BASE + i * 8u);
    out_audit->csr_topk[i].score_u32 = airtllm_hal_csr_rd32(hal, off);
    out_audit->csr_topk[i].id        = airtllm_hal_csr_rd32(hal, (uint16_t)(off + 4u));
  }

  int total_mm = 0;
  if (check_ocm) {
    /* OCM TOPK layout: word0 (+0) = global_id, word1 (+4) = score_u32. */
    uint32_t ocm_raw[32];
    memset(ocm_raw, 0, sizeof(ocm_raw));
    if (airtllm_hal_ocm_read(hal, AIRTLLM_OCM_TOPK_OFFSET, ocm_raw, sizeof(ocm_raw)) != 0) {
      out_audit->ocm_mismatches = AIRTLLM_GLOBAL_TOPK_K;
      out_audit->doorbell_ok    = false;
      return (int)AIRTLLM_GLOBAL_TOPK_K + 1;
    }
    uint32_t dbell = 0u;
    if (airtllm_hal_ocm_read(hal, AIRTLLM_OCM_DBELL_OFFSET, &dbell, sizeof(dbell)) != 0) {
      out_audit->doorbell_ok = false;
    } else {
      out_audit->ocm_doorbell = dbell;
      out_audit->doorbell_ok  = (dbell == 0xA3030001u) || ((dbell & 0xFFFFFF00u) == 0xA303DB00u);
    }

    for (uint32_t i = 0u; i < AIRTLLM_GLOBAL_TOPK_K; ++i) {
      out_audit->ocm_topk[i].id        = ocm_raw[i * 2u];
      out_audit->ocm_topk[i].score_u32 = ocm_raw[i * 2u + 1u];
      if (out_audit->ocm_topk[i].id != out_audit->csr_topk[i].id ||
          out_audit->ocm_topk[i].score_u32 != out_audit->csr_topk[i].score_u32) {
        out_audit->ocm_mismatches++;
      }
    }
    total_mm += (int)out_audit->ocm_mismatches;
    if (!out_audit->doorbell_ok) total_mm += 1;
  } else {
    out_audit->doorbell_ok = true;
  }

  if (golden_opt) {
    for (uint32_t i = 0u; i < AIRTLLM_GLOBAL_TOPK_K; ++i) {
      if (out_audit->csr_topk[i].id != golden_opt[i].id) {
        out_audit->golden_id_mismatches++;
      }
      uint32_t ulp = airtllm_fp32_ulp_diff(out_audit->csr_topk[i].score_u32,
                                           golden_opt[i].score_u32);
      if (ulp > out_audit->golden_max_ulp) out_audit->golden_max_ulp = ulp;
      if (ulp != 0u) out_audit->golden_ulp_mismatches++;
    }
    total_mm += (int)(out_audit->golden_id_mismatches + out_audit->golden_ulp_mismatches);
  }

  return total_mm;
}

size_t airtllm_parse_u32_csv(const char *csv, uint32_t *out_arr, size_t max_elems) {
  if (!csv || !out_arr || max_elems == 0u) return 0u;
  size_t cnt = 0u;
  const char *p = csv;
  while (*p && cnt < max_elems) {
    while (*p == ' ' || *p == '\t' || *p == ',') ++p;
    if (!*p) break;
    char *end = NULL;
    unsigned long val = strtoul(p, &end, 0);
    if (end == p) break;
    out_arr[cnt++] = (uint32_t)val;
    p = end;
  }
  return cnt;
}
