#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif

#include "airtllm_bfp41_ref.h"
#include "airtllm_hal.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MOCK_PAGE_SHIFT    16u
#define MOCK_PAGE_SIZE     (1ull << MOCK_PAGE_SHIFT) /* 64 KiB sparse pages */
#define MOCK_HASH_BUCKETS  4096u
#define MOCK_HUB_GAMMA_SLOTS 64u
#define MOCK_HUB_GAMMA_SLOT_BYTES 4096u /* 256 x 16B beats = 2048 BF16 max per slot */

typedef struct mock_page {
  uint64_t          page_idx;
  uint8_t          *data;
  struct mock_page *next;
} mock_page_t;

typedef struct {
  mock_page_t *buckets[MOCK_HASH_BUCKETS];
} mock_sparse_mem_t;

typedef struct {
  mock_sparse_mem_t ddr;
  mock_sparse_mem_t mig0;
  mock_sparse_mem_t mig1;
  uint8_t           ocm[AIRTLLM_OCM_SAFE_SIZE];
  uint8_t           hub_gamma[MOCK_HUB_GAMMA_SLOTS][MOCK_HUB_GAMMA_SLOT_BYTES];
  uint32_t          desc_ram[AIRTLLM_RESIDENT_DESC_DEPTH][8];
  airtllm_topk_entry_t topk[AIRTLLM_GLOBAL_TOPK_K];

  /* Scalar CSR state matching rtl/hub/airtllm_hub_csr_axil_reg.sv */
  uint32_t desc_cfg;
  uint32_t step_tok_id;
  uint32_t step_pos;
  uint32_t step_pos_hi;
  uint32_t step_batch;
  uint32_t rms_eps;
  uint32_t emb_base_lo;
  uint32_t emb_base_hi;
  uint32_t ocm_base_lo;
  uint32_t ocm_base_hi;
  uint32_t ch2_base_lo;
  uint32_t ch2_base_hi;
  uint32_t desc_ddr_lo;
  uint32_t desc_ddr_hi;
  uint32_t gamma_ddr_lo;
  uint32_t gamma_ddr_hi;
  uint32_t lmh_split_lo;
  uint32_t lmh_split_hi;
  uint32_t vocab_size;
  uint32_t wdt_limit;
  uint32_t kv_head_stride;

  uint32_t irq_en;
  uint32_t done_sticky;
  uint32_t err_sticky;
  uint32_t irq_level;
  uint32_t err_code;
  uint32_t err_detail;
  uint32_t cur_desc_idx;
  uint8_t  seq_tag;

  uint64_t perf_cyc;
  uint32_t perf_dsp_act;
  uint32_t perf_dma_stall;
  uint32_t perf_ch2_wait;
  uint32_t perf_nq_cyc;

  /* Tracked pipeline state across descriptors within a run */
  uint8_t  norm_gamma_slot;
} airtllm_mock_priv_t;

static inline size_t mock_hash(uint64_t page_idx) {
  uint64_t h = page_idx ^ (page_idx >> 17) ^ (page_idx >> 33);
  return (size_t)(h & (MOCK_HASH_BUCKETS - 1u));
}

static void mock_mem_free(mock_sparse_mem_t *m) {
  for (size_t b = 0u; b < MOCK_HASH_BUCKETS; ++b) {
    mock_page_t *cur = m->buckets[b];
    while (cur != NULL) {
      mock_page_t *nxt = cur->next;
      free(cur->data);
      free(cur);
      cur = nxt;
    }
    m->buckets[b] = NULL;
  }
}

static mock_page_t *mock_mem_find(const mock_sparse_mem_t *m, uint64_t page_idx) {
  mock_page_t *cur = m->buckets[mock_hash(page_idx)];
  while (cur != NULL) {
    if (cur->page_idx == page_idx) return cur;
    cur = cur->next;
  }
  return NULL;
}

static mock_page_t *mock_mem_get_or_alloc(mock_sparse_mem_t *m, uint64_t page_idx) {
  size_t b = mock_hash(page_idx);
  mock_page_t *cur = m->buckets[b];
  while (cur != NULL) {
    if (cur->page_idx == page_idx) return cur;
    cur = cur->next;
  }
  mock_page_t *pg = (mock_page_t *)malloc(sizeof(*pg));
  if (pg == NULL) return NULL;
  pg->data = (uint8_t *)calloc(1u, (size_t)MOCK_PAGE_SIZE);
  if (pg->data == NULL) {
    free(pg);
    return NULL;
  }
  pg->page_idx = page_idx;
  pg->next = m->buckets[b];
  m->buckets[b] = pg;
  return pg;
}

static int mock_mem_write(mock_sparse_mem_t *m, uint64_t addr, const uint8_t *src, size_t nbytes) {
  size_t done = 0u;
  while (done < nbytes) {
    uint64_t cur = addr + (uint64_t)done;
    uint64_t pidx = cur >> MOCK_PAGE_SHIFT;
    size_t poff = (size_t)(cur & (MOCK_PAGE_SIZE - 1ull));
    size_t avail = (size_t)MOCK_PAGE_SIZE - poff;
    size_t chunk = (nbytes - done < avail) ? (nbytes - done) : avail;
    mock_page_t *pg = mock_mem_get_or_alloc(m, pidx);
    if (pg == NULL) return -1;
    memcpy(pg->data + poff, src + done, chunk);
    done += chunk;
  }
  return 0;
}

static void mock_mem_read(const mock_sparse_mem_t *m, uint64_t addr, uint8_t *dst, size_t nbytes) {
  size_t done = 0u;
  while (done < nbytes) {
    uint64_t cur = addr + (uint64_t)done;
    uint64_t pidx = cur >> MOCK_PAGE_SHIFT;
    size_t poff = (size_t)(cur & (MOCK_PAGE_SIZE - 1ull));
    size_t avail = (size_t)MOCK_PAGE_SIZE - poff;
    size_t chunk = (nbytes - done < avail) ? (nbytes - done) : avail;
    mock_page_t *pg = mock_mem_find(m, pidx);
    if (pg != NULL) {
      memcpy(dst + done, pg->data + poff, chunk);
    } else {
      memset(dst + done, 0, chunk);
    }
    done += chunk;
  }
}

static inline uint64_t mock_modea_hp_addr(uint64_t base_addr, uint32_t beat_idx, uint32_t lane_id) {
  uint64_t sb = (uint64_t)(beat_idx >> 8);
  uint64_t in_sb = (uint64_t)(beat_idx & 0xFFu);
  uint64_t byte_off = (sb << 14) | ((uint64_t)(lane_id & 3u) << 12) | (in_sb << 4);
  return base_addr + byte_off;
}

static void mock_read_modea_beat(const airtllm_mock_priv_t *p, uint64_t ch2_base,
                                 uint32_t beat_idx, uint8_t beat64[64]) {
  for (uint32_t lane = 0u; lane < 4u; ++lane) {
    uint64_t addr = mock_modea_hp_addr(ch2_base, beat_idx, lane);
    mock_mem_read(&p->ddr, addr, beat64 + lane * 16u, 16u);
  }
}

static inline uint64_t mock_get_ch2_base(const airtllm_mock_priv_t *p) {
  uint64_t hi = (uint64_t)(p->ch2_base_hi & 0xFFu);
  uint64_t lo = (uint64_t)(p->ch2_base_lo & 0xFFFFC000u);
  return (hi << 32) | lo;
}

static inline uint64_t mock_get_emb_base(const airtllm_mock_priv_t *p) {
  uint64_t hi = (uint64_t)(p->emb_base_hi & 0xFFu);
  uint64_t lo = (uint64_t)(p->emb_base_lo & 0xFFFFFFF0u);
  return (hi << 32) | lo;
}

static inline uint64_t mock_get_ocm_base(const airtllm_mock_priv_t *p) {
  uint64_t hi = (uint64_t)(p->ocm_base_hi & 0xFFu);
  uint64_t lo = (uint64_t)(p->ocm_base_lo & 0xFFFFFFF0u);
  return (hi << 32) | lo;
}

static inline void put_le32(uint8_t *dst, uint32_t v) {
  dst[0] = (uint8_t)(v & 0xFFu);
  dst[1] = (uint8_t)((v >> 8) & 0xFFu);
  dst[2] = (uint8_t)((v >> 16) & 0xFFu);
  dst[3] = (uint8_t)((v >> 24) & 0xFFu);
}

static inline uint16_t get_le16(const uint8_t *src) {
  return (uint16_t)((uint16_t)src[0] | ((uint16_t)src[1] << 8));
}

static void mock_do_ocm_flush(airtllm_hal_t *hal, uint32_t dbell_magic) {
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  uint64_t ocm_base = mock_get_ocm_base(p);
  if (!airtllm_ocm_range_is_safe(ocm_base, AIRTLLM_OCM_DBELL_OFFSET + 16u)) {
    p->err_sticky = 1u;
    p->err_code = 0xE2u; /* ERR_CODE_OCM */
    p->err_detail = 0x000000E2u;
    return;
  }
  uint32_t base_off = (uint32_t)(ocm_base - AIRTLLM_OCM_SAFE_BASE);
  if (!airtllm_ocm_range_is_safe(AIRTLLM_OCM_SAFE_BASE + base_off,
                                 AIRTLLM_OCM_DBELL_OFFSET + 16u)) {
    p->err_sticky = 1u;
    p->err_code = 0xE2u;
    p->err_detail = 0x000000E2u;
    return;
  }

  /* OCM TopK-16 layout (+0x000): 16 x {id (u32), score_u32 (u32)} = 128 B */
  for (uint32_t i = 0u; i < AIRTLLM_GLOBAL_TOPK_K; ++i) {
    put_le32(p->ocm + base_off + AIRTLLM_OCM_TOPK_OFFSET + i * 8u,      p->topk[i].id);
    put_le32(p->ocm + base_off + AIRTLLM_OCM_TOPK_OFFSET + i * 8u + 4u, p->topk[i].score_u32);
  }
  /* OCM Telemetry (+0x100): 16 B */
  put_le32(p->ocm + base_off + AIRTLLM_OCM_TELEM_OFFSET + 0u,  (uint32_t)p->seq_tag);
  put_le32(p->ocm + base_off + AIRTLLM_OCM_TELEM_OFFSET + 4u,  p->perf_dsp_act);
  put_le32(p->ocm + base_off + AIRTLLM_OCM_TELEM_OFFSET + 8u,  p->perf_dma_stall);
  put_le32(p->ocm + base_off + AIRTLLM_OCM_TELEM_OFFSET + 12u, 0u);
  /* OCM Doorbell (+0x200): 4 B */
  put_le32(p->ocm + base_off + AIRTLLM_OCM_DBELL_OFFSET, dbell_magic);
}

static void mock_exec_boot_wgt(airtllm_mock_priv_t *p, const airtllm_desc256_t *d) {
  uint32_t total_lin_beats = d->aux_word_lo;
  if (total_lin_beats == 0u) return;

  uint64_t ch2_base = mock_get_ch2_base(p);
  uint64_t ch0_dst_base = (uint64_t)d->base_ch0_beat * 64ull;
  uint64_t ch1_dst_base = (uint64_t)d->base_ch1_beat * 64ull;
  bool dual_ch = ((d->ch_mask & 0x3u) == 0x3u);

  if (dual_ch) {
    uint8_t beat64[64];
    for (uint32_t lb = 0u; lb < total_lin_beats; ++lb) {
      mock_read_modea_beat(p, ch2_base, d->base_ch2_beat + lb, beat64);
      uint64_t dst_b = (uint64_t)(lb >> 1);
      uint64_t q_base = ((lb & 1u) != 0u) ? 2ull : 0ull;
      mock_mem_write(&p->mig0, ch0_dst_base + dst_b * 64ull + (q_base + 0ull) * 16ull,
                     beat64 + 0u, 16u);
      mock_mem_write(&p->mig1, ch1_dst_base + dst_b * 64ull + (q_base + 0ull) * 16ull,
                     beat64 + 16u, 16u);
      mock_mem_write(&p->mig0, ch0_dst_base + dst_b * 64ull + (q_base + 1ull) * 16ull,
                     beat64 + 32u, 16u);
      mock_mem_write(&p->mig1, ch1_dst_base + dst_b * 64ull + (q_base + 1ull) * 16ull,
                     beat64 + 48u, 16u);
    }
  } else {
    uint8_t beat64[64];
    for (uint32_t lb = 0u; lb < total_lin_beats; ++lb) {
      mock_read_modea_beat(p, ch2_base, d->base_ch2_beat + lb, beat64);
      if ((d->ch_mask & 1u) != 0u) {
        mock_mem_write(&p->mig0, ch0_dst_base + (uint64_t)lb * 64ull, beat64, 64u);
      }
      if ((d->ch_mask & 2u) != 0u) {
        mock_mem_write(&p->mig1, ch1_dst_base + (uint64_t)lb * 64ull, beat64, 64u);
      }
    }
  }
  p->perf_cyc += (uint64_t)total_lin_beats * 4ull + 32ull;
}

static void mock_exec_load_hub_gamma(airtllm_mock_priv_t *p, const airtllm_desc256_t *d) {
  if (d->flag_moe_asym_split) {
    /* MoE expert bias load: accept cleanly */
    p->perf_cyc += 64ull;
    return;
  }
  uint64_t ch2_base = mock_get_ch2_base(p);
  uint64_t src_addr = ch2_base + (uint64_t)d->base_ch2_beat * 64ull;
  uint32_t slot_beats = (d->dim_k >= 8u) ? (uint32_t)(d->dim_k / 8u) : 256u;
  if (slot_beats > (MOCK_HUB_GAMMA_SLOT_BYTES / 16u)) {
    slot_beats = MOCK_HUB_GAMMA_SLOT_BYTES / 16u;
  }
  uint32_t n_beats_128 = (d->aux_word_lo != 0u) ? d->aux_word_lo : slot_beats;
  uint32_t slot = d->aux_word_hi & 0x3Fu;
  uint32_t beat = 0u;
  uint8_t tmp[16];

  for (uint32_t b = 0u; b < n_beats_128; ++b) {
    mock_mem_read(&p->ddr, src_addr + (uint64_t)b * 16ull, tmp, 16u);
    if (slot < MOCK_HUB_GAMMA_SLOTS && beat < (MOCK_HUB_GAMMA_SLOT_BYTES / 16u)) {
      memcpy(p->hub_gamma[slot] + beat * 16u, tmp, 16u);
    }
    ++beat;
    if (beat >= slot_beats) {
      beat = 0u;
      slot = (slot + 1u) & 0x3Fu;
    }
  }
  p->perf_cyc += (uint64_t)n_beats_128 + 32ull;
}

static void mock_exec_lm_head_topk(airtllm_hal_t *hal, const airtllm_desc256_t *d) {
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  /* Match rtl/hub/airtllm_desc_seq.sv:679-686: non-zero aux_word_hi[17:0] overrides CSR_VOCAB_SIZE */
  uint32_t desc_vocab = d->aux_word_hi & 0x3FFFFu;
  uint32_t csr_vocab  = p->vocab_size & 0x3FFFFu;
  uint32_t sum_n      = (uint32_t)d->dim_n_ch0 + (uint32_t)d->dim_n_ch1 + (uint32_t)d->dim_n_ch2;
  uint32_t vocab      = (desc_vocab != 0u) ? desc_vocab
                      : ((csr_vocab != 0u) ? csr_vocab : ((sum_n != 0u) ? sum_n : 96u));
  uint32_t tok_id = p->step_tok_id & 0x3FFFFu;

  bool is_smoke = (d->dim_k == 1024u) &&
                  (d->dim_n_ch0 == 32u) &&
                  (d->dim_n_ch1 == 32u) &&
                  (d->dim_n_ch2 == 32u) &&
                  (d->wgt_fmt == AIRTLLM_WGT_NVFP4);

  if (is_smoke) {
    uint8_t  emb_raw[2048];
    uint16_t emb_bf16[1024];
    uint16_t gamma_bf16[1024];
    uint8_t *w_buf = (uint8_t *)malloc(3u * 18432u);
    if (w_buf == NULL) {
      p->err_sticky = 1u;
      p->err_code = 0xE1u;
      return;
    }
    uint8_t *w_ch0 = w_buf;
    uint8_t *w_ch1 = w_buf + 18432u;
    uint8_t *w_ch2 = w_buf + 2u * 18432u;

    uint64_t emb_addr = mock_get_emb_base(p) + (uint64_t)tok_id * 2048ull;
    mock_mem_read(&p->ddr, emb_addr, emb_raw, sizeof(emb_raw));
    for (size_t i = 0u; i < 1024u; ++i) {
      emb_bf16[i] = get_le16(emb_raw + i * 2u);
      gamma_bf16[i] = get_le16(p->hub_gamma[p->norm_gamma_slot] + i * 2u);
    }

    mock_mem_read(&p->mig0, (uint64_t)d->base_ch0_beat * 64ull, w_ch0, 18432u);
    mock_mem_read(&p->mig1, (uint64_t)d->base_ch1_beat * 64ull, w_ch1, 18432u);

    uint64_t ch2_base = mock_get_ch2_base(p);
    for (uint32_t b = 0u; b < 288u; ++b) {
      mock_read_modea_beat(p, ch2_base, d->base_ch2_beat + b, w_ch2 + (size_t)b * 64u);
    }

    uint32_t tscale = (d->aux_word_lo != 0u) ? d->aux_word_lo : AIRTLLM_FP32_ONE;
    airtllm_compute_smoke_golden_topk16(emb_bf16, gamma_bf16,
                                        w_ch0, w_ch1, w_ch2,
                                        tscale, vocab, p->topk);
    free(w_buf);
  } else {
    /* Deterministic full-model dry-run TopK-16: valid ids < vocab_size, descending FP32 scores */
    static const uint32_t desc_scores[16] = {
      0x41800000u, /* 16.00 */ 0x417C0000u, /* 15.75 */
      0x41780000u, /* 15.50 */ 0x41740000u, /* 15.25 */
      0x41700000u, /* 15.00 */ 0x416C0000u, /* 14.75 */
      0x41680000u, /* 14.50 */ 0x41640000u, /* 14.25 */
      0x41600000u, /* 14.00 */ 0x415C0000u, /* 13.75 */
      0x41580000u, /* 13.50 */ 0x41540000u, /* 13.25 */
      0x41500000u, /* 13.00 */ 0x414C0000u, /* 12.75 */
      0x41480000u, /* 12.50 */ 0x41440000u  /* 12.25 */
    };
    uint32_t vlim = (vocab > 0u) ? vocab : 151936u;
    uint32_t seed = (tok_id * 2654435761u) ^ (p->step_pos * 40503u) ^
                    (p->step_pos_hi * 12289u) ^ (uint32_t)d->dim_k;
    for (uint32_t r = 0u; r < AIRTLLM_GLOBAL_TOPK_K; ++r) {
      uint32_t cand = (seed + r * 997u) % vlim;
      /* Ensure strictly unique IDs when vlim >= 16 */
      if (vlim >= AIRTLLM_GLOBAL_TOPK_K) {
        for (uint32_t tries = 0u; tries < AIRTLLM_GLOBAL_TOPK_K; ++tries) {
          bool dup = false;
          for (uint32_t prev = 0u; prev < r; ++prev) {
            if (p->topk[prev].id == cand) {
              dup = true;
              break;
            }
          }
          if (!dup) break;
          cand = (cand + 1u) % vlim;
        }
      }
      p->topk[r].id = cand;
      p->topk[r].score_u32 = desc_scores[r];
    }
  }

  p->perf_cyc += 1024ull;
  p->perf_dsp_act += 512u;
  if (d->flag_push_ocm) {
    uint32_t magic = 0xA303DB00u | (uint32_t)p->seq_tag;
    mock_do_ocm_flush(hal, magic);
  }
}

static void mock_run_desc_loop(airtllm_hal_t *hal) {
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  uint32_t start = p->desc_cfg & 0x1FFu;
  uint32_t cnt   = (p->desc_cfg >> 16) & 0x3FFu;
  if (cnt == 0u) cnt = AIRTLLM_RESIDENT_DESC_DEPTH - start;

  p->done_sticky = 0u;
  p->err_sticky  = 0u;
  p->err_code    = 0u;
  p->err_detail  = 0u;
  p->perf_cyc    = 0ull;
  p->perf_dsp_act = 0u;
  p->perf_dma_stall = 0u;
  p->perf_ch2_wait = 0u;
  p->perf_nq_cyc = 0u;

  for (uint32_t i = 0u; i < cnt; ++i) {
    uint32_t idx = start + i;
    if (idx >= AIRTLLM_RESIDENT_DESC_DEPTH) break;
    p->cur_desc_idx = idx;
    p->seq_tag = (uint8_t)(p->seq_tag + 1u);

    airtllm_desc256_t d;
    airtllm_desc_unpack(p->desc_ram[idx], &d);

    switch (d.opcode) {
      case AIRTLLM_OP_NOP:
        p->perf_cyc += 8ull;
        break;
      case AIRTLLM_OP_BOOT_WGT_LOAD:
        mock_exec_boot_wgt(p, &d);
        break;
      case AIRTLLM_OP_LOAD_HUB_GAMMA:
        mock_exec_load_hub_gamma(p, &d);
        break;
      case AIRTLLM_OP_LOAD_QKN_GAMMA:
        p->perf_cyc += 64ull;
        break;
      case AIRTLLM_OP_EMB_LOOKUP:
        p->perf_cyc += (uint64_t)((d.dim_k / 8u) + 32u);
        break;
      case AIRTLLM_OP_RMSNORM_QUANT:
        if (!d.flag_use_csr_step) {
          p->norm_gamma_slot = (uint8_t)((d.aux_word_hi >> 8) & 0x3Fu);
        } else if (d.layer_idx < 32u) {
          p->norm_gamma_slot = (uint8_t)(((d.layer_idx & 0x1Fu) << 1) + (d.gamma_sub_idx & 0x3u));
        } else {
          p->norm_gamma_slot = d.layer_idx & 0x3Fu;
        }
        p->perf_cyc += 260ull;
        p->perf_nq_cyc += 260u;
        break;
      case AIRTLLM_OP_GEMM:
      case AIRTLLM_OP_FA2_ATTN:
      case AIRTLLM_OP_FUSED_MLP:
      case AIRTLLM_OP_FUSED_SHORTCONV:
      case AIRTLLM_OP_MOE_LAYER:
        p->perf_cyc += 512ull;
        p->perf_dsp_act += 384u;
        break;
      case AIRTLLM_OP_LM_HEAD_TOPK:
        mock_exec_lm_head_topk(hal, &d);
        break;
      case AIRTLLM_OP_OCM_FLUSH: {
        uint32_t magic = (d.aux_word_hi != 0u)
                             ? d.aux_word_hi
                             : (0xA303DB00u | (uint32_t)p->seq_tag);
        mock_do_ocm_flush(hal, magic);
        p->perf_cyc += 64ull;
        break;
      }
      case AIRTLLM_OP_KV_ROLLBACK:
        p->perf_cyc += 16ull;
        break;
      default:
        p->err_sticky = 1u;
        p->err_code = 0xE1u;
        p->err_detail = (uint32_t)d.opcode;
        break;
    }

    if (p->err_sticky != 0u) break;
    if (d.flag_last_desc) break;
  }

  if (p->err_sticky == 0u) {
    p->done_sticky = 1u;
  }
  if (p->irq_en != 0u) {
    p->irq_level = 1u;
  }
}

static void mock_close(airtllm_hal_t *hal) {
  if (hal == NULL) return;
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  if (p != NULL) {
    mock_mem_free(&p->ddr);
    mock_mem_free(&p->mig0);
    mock_mem_free(&p->mig1);
    free(p);
  }
  free(hal);
}

static uint32_t mock_csr_rd32(airtllm_hal_t *hal, uint16_t off) {
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  if ((off & 3u) != 0u) return 0u;

  if (off >= AIRTLLM_CSR_DESC_RAM_BASE && off <= AIRTLLM_CSR_DESC_RAM_END) {
    uint32_t rel = (uint32_t)(off - AIRTLLM_CSR_DESC_RAM_BASE);
    uint32_t idx = rel >> 5;
    uint32_t w   = (rel >> 2) & 7u;
    if (idx < AIRTLLM_RESIDENT_DESC_DEPTH) return p->desc_ram[idx][w];
    return 0u;
  }

  if (off >= AIRTLLM_CSR_TOPK_BASE && off <= AIRTLLM_CSR_TOPK_END) {
    /* Hardware CSR TOPK_BASE order: +i*8 = score_u32, +i*8+4 = id */
    uint32_t rel = (uint32_t)(off - AIRTLLM_CSR_TOPK_BASE);
    uint32_t rank = rel >> 3;
    bool is_id = ((rel & 4u) != 0u);
    if (rank < AIRTLLM_GLOBAL_TOPK_K) {
      return is_id ? p->topk[rank].id : p->topk[rank].score_u32;
    }
    return 0u;
  }

  switch (off) {
    case AIRTLLM_CSR_VERSION:        return AIRTLLM_CSR_VERSION_EXPECTED;
    case AIRTLLM_CSR_CTRL:           return (p->irq_en & 1u) << 2;
    case AIRTLLM_CSR_STATUS:
      return ((p->cur_desc_idx & 0x1FFu) << 16) |
             ((p->err_code & 0xFFu) << 8) |
             ((p->irq_level & 1u) << 3) |
             ((p->err_sticky & 1u) << 2) |
             ((p->done_sticky & 1u) << 1);
    case AIRTLLM_CSR_DESC_CFG:       return p->desc_cfg;
    case AIRTLLM_CSR_STEP_TOK_ID:    return p->step_tok_id;
    case AIRTLLM_CSR_STEP_POS:       return p->step_pos;
    case AIRTLLM_CSR_STEP_BATCH:     return p->step_batch;
    case AIRTLLM_CSR_RMS_EPS:        return p->rms_eps;
    case AIRTLLM_CSR_EMB_BASE_LO:    return p->emb_base_lo;
    case AIRTLLM_CSR_EMB_BASE_HI:    return p->emb_base_hi;
    case AIRTLLM_CSR_OCM_BASE_LO:    return p->ocm_base_lo;
    case AIRTLLM_CSR_OCM_BASE_HI:    return p->ocm_base_hi;
    case AIRTLLM_CSR_CH2_BASE_LO:    return p->ch2_base_lo;
    case AIRTLLM_CSR_CH2_BASE_HI:    return p->ch2_base_hi;
    case AIRTLLM_CSR_DESC_DDR_LO:    return p->desc_ddr_lo;
    case AIRTLLM_CSR_DESC_DDR_HI:    return p->desc_ddr_hi & 0x7FFFFFFFu;
    case AIRTLLM_CSR_LMH_SPLIT_LO:   return p->lmh_split_lo;
    case AIRTLLM_CSR_LMH_SPLIT_HI:   return p->lmh_split_hi;
    case AIRTLLM_CSR_VOCAB_SIZE:     return p->vocab_size;
    case AIRTLLM_CSR_WDT_LIMIT:      return p->wdt_limit;
    case AIRTLLM_CSR_PERF_CYC_LO:    return (uint32_t)(p->perf_cyc & 0xFFFFFFFFull);
    case AIRTLLM_CSR_PERF_CYC_HI:    return (uint32_t)(p->perf_cyc >> 32);
    case AIRTLLM_CSR_PERF_DSP_ACT:   return p->perf_dsp_act;
    case AIRTLLM_CSR_PERF_DMA_STALL: return p->perf_dma_stall;
    case AIRTLLM_CSR_PERF_CH2_WAIT:  return p->perf_ch2_wait;
    case AIRTLLM_CSR_PERF_NQ_CYC:    return p->perf_nq_cyc;
    case AIRTLLM_CSR_ERR_DETAIL:     return p->err_detail;
    case AIRTLLM_CSR_HW_CAPS:        return AIRTLLM_CSR_HW_CAPS_EXPECTED;
    case AIRTLLM_CSR_GAMMA_DDR_LO:   return p->gamma_ddr_lo;
    case AIRTLLM_CSR_GAMMA_DDR_HI:   return p->gamma_ddr_hi & 0x7FFFFFFFu;
    case AIRTLLM_CSR_STEP_POS_HI:    return p->step_pos_hi;
    case AIRTLLM_CSR_KV_HEAD_STRIDE: return p->kv_head_stride;
    default:                         return 0u;
  }
}

static void mock_csr_wr32(airtllm_hal_t *hal, uint16_t off, uint32_t val) {
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  if ((off & 3u) != 0u) return;

  if (off >= AIRTLLM_CSR_DESC_RAM_BASE && off <= AIRTLLM_CSR_DESC_RAM_END) {
    uint32_t rel = (uint32_t)(off - AIRTLLM_CSR_DESC_RAM_BASE);
    uint32_t idx = rel >> 5;
    uint32_t w   = (rel >> 2) & 7u;
    if (idx < AIRTLLM_RESIDENT_DESC_DEPTH) p->desc_ram[idx][w] = val;
    return;
  }

  switch (off) {
    case AIRTLLM_CSR_CTRL:
      p->irq_en = ((val & AIRTLLM_CTRL_IRQ_EN) != 0u) ? 1u : 0u;
      if ((val & AIRTLLM_CTRL_IRQ_CLR) != 0u) {
        p->irq_level = 0u;
      }
      if ((val & AIRTLLM_CTRL_PERF_CLR) != 0u) {
        p->perf_cyc = 0ull;
        p->perf_dsp_act = 0u;
        p->perf_dma_stall = 0u;
        p->perf_ch2_wait = 0u;
        p->perf_nq_cyc = 0u;
      }
      if ((val & AIRTLLM_CTRL_SOFT_RST) != 0u) {
        p->done_sticky = 0u;
        p->err_sticky = 0u;
        p->irq_level = 0u;
        p->err_code = 0u;
        p->err_detail = 0u;
        p->perf_cyc = 0ull;
        p->perf_dsp_act = 0u;
        p->perf_dma_stall = 0u;
        p->perf_ch2_wait = 0u;
        p->perf_nq_cyc = 0u;
        p->seq_tag = 0u;
      } else if ((val & AIRTLLM_CTRL_START) != 0u) {
        mock_run_desc_loop(hal);
      }
      break;
    case AIRTLLM_CSR_DESC_CFG:       p->desc_cfg = val; break;
    case AIRTLLM_CSR_STEP_TOK_ID:    p->step_tok_id = val; break;
    case AIRTLLM_CSR_STEP_POS:       p->step_pos = val; break;
    case AIRTLLM_CSR_STEP_BATCH:     p->step_batch = val; break;
    case AIRTLLM_CSR_RMS_EPS:        p->rms_eps = val; break;
    case AIRTLLM_CSR_EMB_BASE_LO:    p->emb_base_lo = val; break;
    case AIRTLLM_CSR_EMB_BASE_HI:    p->emb_base_hi = val; break;
    case AIRTLLM_CSR_OCM_BASE_LO:    p->ocm_base_lo = val; break;
    case AIRTLLM_CSR_OCM_BASE_HI:    p->ocm_base_hi = val; break;
    case AIRTLLM_CSR_CH2_BASE_LO:    p->ch2_base_lo = val; break;
    case AIRTLLM_CSR_CH2_BASE_HI:    p->ch2_base_hi = val; break;
    case AIRTLLM_CSR_DESC_DDR_LO:    p->desc_ddr_lo = val; break;
    case AIRTLLM_CSR_DESC_DDR_HI:    p->desc_ddr_hi = val & 0x7FFFFFFFu; break;
    case AIRTLLM_CSR_LMH_SPLIT_LO:   p->lmh_split_lo = val; break;
    case AIRTLLM_CSR_LMH_SPLIT_HI:   p->lmh_split_hi = val; break;
    case AIRTLLM_CSR_VOCAB_SIZE:     p->vocab_size = val; break;
    case AIRTLLM_CSR_WDT_LIMIT:      p->wdt_limit = val; break;
    case AIRTLLM_CSR_GAMMA_DDR_LO:   p->gamma_ddr_lo = val; break;
    case AIRTLLM_CSR_GAMMA_DDR_HI:   p->gamma_ddr_hi = val & 0x7FFFFFFFu; break;
    case AIRTLLM_CSR_STEP_POS_HI:    p->step_pos_hi = val; break;
    case AIRTLLM_CSR_KV_HEAD_STRIDE: p->kv_head_stride = val; break;
    default: break;
  }
}

static uint32_t mock_gpio_rd32(airtllm_hal_t *hal) {
  (void)hal;
  return 0x3u; /* MIG0 + MIG1 calibrated */
}

static int mock_afifs_check(airtllm_hal_t *hal, bool fix_128b,
                            uint32_t rd_w[4], uint32_t wr_w[4]) {
  (void)hal;
  (void)fix_128b;
  for (int i = 0; i < 4; ++i) {
    rd_w[i] = 0u; /* 128-bit */
    wr_w[i] = 0u; /* 128-bit */
  }
  return 0;
}

static int mock_ddr_write(airtllm_hal_t *hal, uint64_t phys_addr,
                          const void *src, size_t nbytes) {
  if (nbytes == 0u) return 0;
  if (src == NULL) return -1;
  uint64_t ddr_base = hal->cfg.ddr_phys_base;
  uint64_t ddr_size = hal->cfg.ddr_size_bytes;
  if (phys_addr < ddr_base || (uint64_t)nbytes > ddr_size ||
      (phys_addr - ddr_base) > (ddr_size - (uint64_t)nbytes)) {
    return -1;
  }
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  return mock_mem_write(&p->ddr, phys_addr, (const uint8_t *)src, nbytes);
}

static int mock_ddr_read(airtllm_hal_t *hal, uint64_t phys_addr,
                         void *dst, size_t nbytes) {
  if (nbytes == 0u) return 0;
  if (dst == NULL) return -1;
  uint64_t ddr_base = hal->cfg.ddr_phys_base;
  uint64_t ddr_size = hal->cfg.ddr_size_bytes;
  if (phys_addr < ddr_base || (uint64_t)nbytes > ddr_size ||
      (phys_addr - ddr_base) > (ddr_size - (uint64_t)nbytes)) {
    return -1;
  }
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  mock_mem_read(&p->ddr, phys_addr, (uint8_t *)dst, nbytes);
  return 0;
}

static int mock_ocm_read(airtllm_hal_t *hal, uint32_t ocm_off,
                         void *dst, size_t nbytes) {
  if (nbytes == 0u) return 0;
  if (dst == NULL) return -1;
  if (!airtllm_ocm_range_is_safe(hal->cfg.ocm_phys_base + (uint64_t)ocm_off, nbytes)) {
    return -1;
  }
  uint32_t rel = (uint32_t)((hal->cfg.ocm_phys_base - AIRTLLM_OCM_SAFE_BASE) + (uint64_t)ocm_off);
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  memcpy(dst, p->ocm + rel, nbytes);
  return 0;
}

static int mock_ocm_write(airtllm_hal_t *hal, uint32_t ocm_off,
                          const void *src, size_t nbytes) {
  if (nbytes == 0u) return 0;
  if (src == NULL) return -1;
  if (!airtllm_ocm_range_is_safe(hal->cfg.ocm_phys_base + (uint64_t)ocm_off, nbytes)) {
    return -1;
  }
  uint32_t rel = (uint32_t)((hal->cfg.ocm_phys_base - AIRTLLM_OCM_SAFE_BASE) + (uint64_t)ocm_off);
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  memcpy(p->ocm + rel, src, nbytes);
  return 0;
}

static int mock_wait_irq_or_done(airtllm_hal_t *hal, uint32_t timeout_ms,
                                 airtllm_run_res_t *out_res) {
  (void)timeout_ms;
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  if (out_res != NULL) {
    out_res->status         = mock_csr_rd32(hal, AIRTLLM_CSR_STATUS);
    out_res->err_detail     = p->err_detail;
    out_res->perf_cyc       = p->perf_cyc;
    out_res->perf_dsp_act   = p->perf_dsp_act;
    out_res->perf_dma_stall = p->perf_dma_stall;
    out_res->perf_ch2_wait  = p->perf_ch2_wait;
    out_res->perf_nq_cyc    = p->perf_nq_cyc;
    out_res->timeout        = false;
    out_res->ok             = (p->err_sticky == 0u) && (p->done_sticky != 0u);
  }
  return (p->err_sticky == 0u) ? 0 : -1;
}

static bool mock_is_mock(airtllm_hal_t *hal) {
  (void)hal;
  return true;
}

static int mock_read_mig_linear(airtllm_hal_t *hal, int ch,
                                uint64_t byte_off, void *dst, size_t nbytes) {
  if (hal == NULL || dst == NULL || (ch != 0 && ch != 1)) return -1;
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)hal->priv;
  const mock_sparse_mem_t *mem = (ch == 0) ? &p->mig0 : &p->mig1;
  mock_mem_read(mem, byte_off, (uint8_t *)dst, nbytes);
  return 0;
}

static const airtllm_hal_ops_t AIRTLLM_MOCK_OPS = {
  .close                = mock_close,
  .csr_rd32             = mock_csr_rd32,
  .csr_wr32             = mock_csr_wr32,
  .gpio_rd32            = mock_gpio_rd32,
  .afifs_check          = mock_afifs_check,
  .ddr_write            = mock_ddr_write,
  .ddr_read             = mock_ddr_read,
  .ocm_read             = mock_ocm_read,
  .ocm_write            = mock_ocm_write,
  .wait_irq_or_done     = mock_wait_irq_or_done,
  .is_mock              = mock_is_mock,
  .mock_read_mig_linear = mock_read_mig_linear
};

airtllm_hal_t *airtllm_hal_mock_open(const airtllm_hal_cfg_t *cfg) {
  airtllm_hal_cfg_t eff = (cfg != NULL) ? *cfg : airtllm_hal_default_cfg();
  if (!airtllm_ocm_range_is_safe(eff.ocm_phys_base, 16u)) {
    return NULL;
  }

  airtllm_hal_t *hal = (airtllm_hal_t *)calloc(1u, sizeof(*hal));
  airtllm_mock_priv_t *p = (airtllm_mock_priv_t *)calloc(1u, sizeof(*p));
  if (hal == NULL || p == NULL) {
    free(p);
    free(hal);
    return NULL;
  }

  p->irq_en      = 1u;
  p->step_batch  = 1u;
  p->rms_eps     = AIRTLLM_FP32_RMS_EPS_QWEN3;
  p->wdt_limit   = AIRTLLM_DEFAULT_WDT_CYCLES;
  p->ocm_base_lo = (uint32_t)(eff.ocm_phys_base & 0xFFFFFFFFull);
  p->ocm_base_hi = (uint32_t)(eff.ocm_phys_base >> 32);
  p->ch2_base_lo = (uint32_t)(eff.ddr_phys_base & 0xFFFFFFFFull);
  p->ch2_base_hi = (uint32_t)(eff.ddr_phys_base >> 32);

  hal->ops = &AIRTLLM_MOCK_OPS;
  hal->cfg = eff;
  hal->priv = p;
  return hal;
}
