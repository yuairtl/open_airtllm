#ifndef AIRTLLM_RUNTIME_H
#define AIRTLLM_RUNTIME_H

#include "airtllm_abi.h"
#include "airtllm_hal.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ============================================================================
 * 1. Compact Real-Silicon PS-DDR4 Arena Allocator (Zero Overlap, 16 KiB Align)
 * ============================================================================ */
typedef struct {
  uint64_t ddr_base;            /* Physical CH2_BASE (16 KiB aligned, e.g. 0x08_0000_0000) */
  uint64_t ddr_size;            /* Total reserved PS-DDR4 arena size in bytes */
  uint64_t ch2_wgt_base;        /* = ddr_base */
  uint64_t ch2_wgt_bytes;
  uint64_t sc_aux_base;         /* 0 if unused, else ddr_base + sc_aux_base_beat*64 */
  uint64_t sc_aux_bytes;
  uint64_t kv_base;             /* ddr_base + (kv_base_64k_start << 16) */
  uint64_t kv_end;              /* ddr_base + (kv_end_64k << 16) */
  uint64_t moe_bias_base;       /* 0 if unused, else ddr_base + moe_bias_ps_base_beat*64 */
  uint64_t moe_bias_bytes;
  uint64_t gamma_hub_base;      /* Allocated inside [ddr_base, ddr_base + ddr_size) */
  uint64_t gamma_hub_bytes;
  uint64_t qkn_gamma_base;
  uint64_t qkn_gamma_bytes;
  uint64_t boot_stage_base;     /* Reusable 16 KiB-aligned Mode-A Scheme-A staging window */
  uint64_t boot_stage_bytes;
  uint64_t prefill_emb_base;    /* Contiguous M-row BF16 staging buffer (up to 64 rows) */
  uint64_t prefill_emb_bytes;
  uint64_t emb_table_base;      /* Full resident BF16 embedding table, OR single-row slot */
  uint64_t emb_table_bytes;
  bool     emb_on_demand;       /* true -> stream 1..64 active rows per step (saves 311-524 MiB) */
  uint64_t high_water_end;      /* Highest physical byte used + 1 */
} airtllm_arena_t;

typedef struct {
  uint64_t ddr_base;
  uint64_t ddr_size;
  uint64_t ch2_wgt_bytes;
  uint64_t sc_aux_rel_byte;     /* 0 if none */
  uint64_t sc_aux_bytes;
  uint64_t kv_rel_start;
  uint64_t kv_rel_end;
  uint64_t moe_bias_rel_byte;   /* 0 if none */
  uint64_t moe_bias_bytes;
  uint64_t gamma_hub_bytes;
  uint64_t qkn_gamma_bytes;
  uint64_t boot_stage_bytes;    /* default 16 MiB */
  uint64_t hidden_row_bytes;    /* H * 2 bytes (BF16) */
  uint64_t emb_full_bytes;      /* Full vocab_size * H * 2 bytes */
  bool     force_emb_on_demand;
} airtllm_arena_req_t;

/* Compute non-overlapping physical addresses strictly inside [ddr_base, ddr_base + ddr_size).
 * Returns 0 on success, -1 if arena cannot fit even in emb-on-demand mode. */
int  airtllm_arena_plan(const airtllm_arena_req_t *req, airtllm_arena_t *out);
void airtllm_arena_print(const airtllm_arena_t *a);

/* ============================================================================
 * 2. Model Context & Embedding Source (safetensors or raw embed_tokens_bf16.bin)
 * ============================================================================ */
typedef struct {
  char     model_name[64];
  uint32_t n_layers;
  uint32_t hidden_size;
  uint32_t head_dim;
  uint32_t vocab_size;
  uint32_t rms_eps_u32;
  uint32_t lmh_splits[3];
  uint32_t kv_head_stride_beats; /* 0 = 8K hardware default, else 20-bit long-ctx stride */
  uint32_t max_ctx;
  bool     is_lfm25;
  bool     use_nvfp4_lmh;
  uint32_t desc_count;
  uint32_t *desc_words;          /* 8 * desc_count u32 words */
} airtllm_model_cfg_t;

typedef struct {
  int      fd;
  uint64_t file_base_off;        /* 0 for raw bin, tensor data offset for .safetensors */
  uint64_t total_bytes;
  size_t   row_bytes;            /* hidden_size * 2 */
} airtllm_emb_src_t;

int  airtllm_emb_src_open_raw(airtllm_emb_src_t *src, const char *bin_path, size_t row_bytes);
int  airtllm_emb_src_open_safetensors(airtllm_emb_src_t *src, const char *st_path,
                                      const char *tensor_name, size_t row_bytes);
void airtllm_emb_src_close(airtllm_emb_src_t *src);
int  airtllm_emb_src_read_row(const airtllm_emb_src_t *src, uint32_t tok_id, void *dst);

/* ============================================================================
 * 3. High-Level Hardware Execution & Verification API
 * ============================================================================ */
/* Program static CSRs (CH2_BASE, EMB_BASE, OCM_BASE, GAMMA_DDR, RMS_EPS, VOCAB, LMH_SPLIT,
 * WDT_LIMIT, KV_HEAD_STRIDE) */
void airtllm_program_static_csrs(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                                 const airtllm_model_cfg_t *mcfg, uint32_t wdt_limit);

/* Program per-step CSRs with full 20-bit (1M) pos/kv_len support */
void airtllm_set_step_csr(airtllm_hal_t *hal, uint32_t tok_id,
                          uint32_t pos_20b, uint32_t kv_len_20b,
                          uint8_t batch_m, bool is_prefill,
                          bool is_lfm25, bool use_nvfp4_lmh);

/* Stream pre-interleaved Mode-A boot_ch01_interleaved.bin into PL MIG0+MIG1 via OP_BOOT_WGT_LOAD
 * in chunks fitting inside arena->boot_stage_bytes. Returns 0 on success, sets *out_gbps & *out_sec. */
int airtllm_boot_stream_interleaved_file(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                                         const char *boot_modea_path,
                                         uint64_t total_linear_beats,
                                         uint32_t dst_ch01_base_beat,
                                         uint32_t timeout_ms_per_chunk,
                                         double *out_gbps, double *out_sec);

/* Stream separate ch0_linear.bin + ch1_linear.bin into PL MIG0+MIG1 via OP_BOOT_WGT_LOAD
 * using arena->boot_stage_base as a reusable chunked Mode-A buffer (handles 3.5 GB LFM2.5!). */
int airtllm_boot_stream_ch01_files(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                                   const char *ch0_lin_path, const char *ch1_lin_path,
                                   uint64_t ch0_bytes, uint64_t ch1_bytes,
                                   uint32_t dst_ch01_base_beat,
                                   uint32_t timeout_ms_per_chunk,
                                   double *out_gbps, double *out_sec);

/* Stream raw memory buffers ch0_buf + ch1_buf (each n_beats_per_ch * 64B) to MIG0+MIG1 at dst_beat.
 * Used both for airtllm_smoke AND for initializing/resetting LFM2.5 sc_aux_ch0/ch1 on real silicon! */
int airtllm_boot_stream_ch01_mem(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                                 const uint8_t *ch0_buf, const uint8_t *ch1_buf,
                                 size_t n_beats_per_ch, uint32_t dst_ch01_base_beat,
                                 uint32_t timeout_ms);

/* Load a binary file directly into PS-DDR4 at phys_addr (in safe 4 MiB chunks) */
int airtllm_load_file_to_ddr(airtllm_hal_t *hal, uint64_t phys_addr,
                             const char *path, uint64_t file_off, uint64_t nbytes);

/* Execute OP_LOAD_HUB_GAMMA + OP_LOAD_QKN_GAMMA using arena offsets relative to CH2_BASE */
int airtllm_load_gammas_hw(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                           uint32_t hidden_size, uint32_t head_dim,
                           uint32_t timeout_ms, airtllm_run_res_t *out_res);

/* Prepare active embedding row(s) if arena->emb_on_demand is true (returns effective tok_id) */
int airtllm_prepare_step_embedding(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                                   const airtllm_emb_src_t *emb_src,
                                   uint32_t tok_id, uint32_t *out_eff_tok_id);

/* Run M-token Prefill (M=1..64): packs M contiguous BF16 rows into arena->prefill_emb_base,
 * patches desc[0].aux_word_lo & EMB_BASE, executes descs[0 .. desc_count-4], and restores desc[0] & EMB_BASE. */
int airtllm_run_prefill(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                        const airtllm_model_cfg_t *mcfg, const airtllm_emb_src_t *emb_src,
                        const uint32_t *prompt_ids, uint8_t batch_m,
                        uint32_t start_pos, uint32_t timeout_ms,
                        airtllm_run_res_t *out_res);

/* Read CSR TopK-16, compare against OCM TopK-16 + Doorbell, and optionally compare 0-ULP vs golden.
 * Returns total mismatch count (0 = exact pass). */
typedef struct {
  airtllm_topk_entry_t csr_topk[16];
  airtllm_topk_entry_t ocm_topk[16];
  uint32_t             ocm_doorbell;
  size_t               ocm_mismatches;
  bool                 doorbell_ok;
  size_t               golden_id_mismatches;
  size_t               golden_ulp_mismatches;
  uint32_t             golden_max_ulp;
} airtllm_topk_audit_t;

int airtllm_read_and_audit_topk16(airtllm_hal_t *hal, bool check_ocm,
                                  const airtllm_topk_entry_t *golden_opt,
                                  airtllm_topk_audit_t *out_audit);

/* Parse comma-separated u32 list (e.g. "785,6722,315,9625,374") */
size_t airtllm_parse_u32_csv(const char *csv, uint32_t *out_arr, size_t max_elems);

#ifdef __cplusplus
}
#endif

#endif /* AIRTLLM_RUNTIME_H */
