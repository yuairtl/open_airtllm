#ifndef AIRTLLM_ABI_H
#define AIRTLLM_ABI_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ============================================================================
 * 1. Frozen Hardware Constants (100% mirror of rtl/pkg/airtllm_pkg.sv)
 * ============================================================================ */
#define AIRTLLM_CSR_VERSION_EXPECTED     0xA3030001u
#define AIRTLLM_CSR_HW_CAPS_EXPECTED     0x10184020u
#define AIRTLLM_DEFAULT_WDT_CYCLES       0x02000000u

#define AIRTLLM_RESIDENT_DESC_DEPTH      512u
#define AIRTLLM_GLOBAL_TOPK_K            16u
#define AIRTLLM_TILE_MAX_ROWS            42u
#define AIRTLLM_MAX_BATCH_C              64u

#define AIRTLLM_MODEA_SUPERBLOCK_BYTES   16384u
#define AIRTLLM_MODEA_SUBPAGE_BYTES      4096u
#define AIRTLLM_MODEA_SUBPAGE_BEATS      256u
#define AIRTLLM_BEAT_BYTES               64u

/* F002 ZynqMP Physical Address Map (matches tcl/build_zu11eg_airtllm_v3.tcl) */
#define AIRTLLM_PHYS_CSR_BASE            0xA0000000ull
#define AIRTLLM_PHYS_CSR_SIZE            0x00010000ull  /* 64 KiB */
#define AIRTLLM_PHYS_GPIO_STATUS_BASE    0xA0020000ull
#define AIRTLLM_PHYS_GPIO_STATUS_SIZE    0x00001000ull  /* 4 KiB: bit0=mig0_calib, bit1=mig1_calib */
#define AIRTLLM_PHYS_UARTLITE_BASE       0xA0030000ull
#define AIRTLLM_PHYS_INTC_BASE           0xA0040000ull
#define AIRTLLM_PHYS_LVDS_DIAG_BASE      0xA0050000ull

/* OCM Hardware Guard Window [0x00_FFFC_0000, 0x00_FFFE_A000) protecting EL3 BL31 */
#define AIRTLLM_OCM_SAFE_BASE            0x00000000FFFC0000ull
#define AIRTLLM_OCM_SAFE_LIMIT           0x00000000FFFEA000ull
#define AIRTLLM_OCM_SAFE_SIZE            (AIRTLLM_OCM_SAFE_LIMIT - AIRTLLM_OCM_SAFE_BASE) /* 168 KiB */
#define AIRTLLM_OCM_TOPK_OFFSET          0x00000u
#define AIRTLLM_OCM_TELEM_OFFSET         0x00100u
#define AIRTLLM_OCM_DBELL_OFFSET         0x00200u

/* ZynqMP FPD AFI_FS Control Registers (UG1085 Table 35-1: S_AXI_HP0..3_FPD) */
#define ZYNQMP_AFIFS_HP0_BASE            0xFD380000ull
#define ZYNQMP_AFIFS_HP1_BASE            0xFD390000ull
#define ZYNQMP_AFIFS_HP2_BASE            0xFD3A0000ull
#define ZYNQMP_AFIFS_HP3_BASE            0xFD3B0000ull
#define ZYNQMP_AFIFS_RDCTRL_OFF          0x0000u  /* [1:0] FABRIC_WIDTH: 0=128b, 1=64b, 2=32b */
#define ZYNQMP_AFIFS_WRCTRL_OFF          0x0014u  /* [1:0] FABRIC_WIDTH: 0=128b, 1=64b, 2=32b */

/* Default ZynqMP DDR_HIGH base (16 KiB aligned) */
#define AIRTLLM_DEFAULT_DDR_HIGH_BASE    0x0000000800000000ull

/* IEEE-754 constants */
#define AIRTLLM_FP32_ZERO                0x00000000u
#define AIRTLLM_FP32_ONE                 0x3F800000u
#define AIRTLLM_FP32_POS_INF             0x7F800000u
#define AIRTLLM_FP32_NEG_INF             0xFF800000u
#define AIRTLLM_FP32_QNAN                0x7FC00000u
#define AIRTLLM_FP32_RMS_EPS_QWEN3       0x358637BDu /* 1e-6 */
#define AIRTLLM_FP32_RMS_EPS_LFM25       0x3727C5ACu /* 1e-5 */

/* ============================================================================
 * 2. Unified AXI4-Lite CSR Offsets (base 0xA000_0000)
 * ============================================================================ */
#define AIRTLLM_CSR_VERSION              0x0000u
#define AIRTLLM_CSR_CTRL                 0x0004u
#define AIRTLLM_CSR_STATUS               0x0008u
#define AIRTLLM_CSR_DESC_CFG             0x000Cu
#define AIRTLLM_CSR_STEP_TOK_ID          0x0010u
#define AIRTLLM_CSR_STEP_POS             0x0014u
#define AIRTLLM_CSR_STEP_BATCH           0x0018u
#define AIRTLLM_CSR_RMS_EPS              0x001Cu
#define AIRTLLM_CSR_EMB_BASE_LO          0x0020u
#define AIRTLLM_CSR_EMB_BASE_HI          0x0024u
#define AIRTLLM_CSR_OCM_BASE_LO          0x0028u
#define AIRTLLM_CSR_OCM_BASE_HI          0x002Cu
#define AIRTLLM_CSR_CH2_BASE_LO          0x0030u
#define AIRTLLM_CSR_CH2_BASE_HI          0x0034u
#define AIRTLLM_CSR_DESC_DDR_LO          0x0038u
#define AIRTLLM_CSR_DESC_DDR_HI          0x003Cu
#define AIRTLLM_CSR_LMH_SPLIT_LO         0x0040u
#define AIRTLLM_CSR_LMH_SPLIT_HI         0x0044u
#define AIRTLLM_CSR_VOCAB_SIZE           0x0048u
#define AIRTLLM_CSR_WDT_LIMIT            0x004Cu
#define AIRTLLM_CSR_PERF_CYC_LO          0x0050u
#define AIRTLLM_CSR_PERF_CYC_HI          0x0054u
#define AIRTLLM_CSR_PERF_DSP_ACT         0x0058u
#define AIRTLLM_CSR_PERF_DMA_STALL       0x005Cu
#define AIRTLLM_CSR_PERF_CH2_WAIT        0x0060u
#define AIRTLLM_CSR_PERF_NQ_CYC          0x0064u
#define AIRTLLM_CSR_ERR_DETAIL           0x0068u
#define AIRTLLM_CSR_HW_CAPS              0x006Cu
#define AIRTLLM_CSR_GAMMA_DDR_LO         0x0070u
#define AIRTLLM_CSR_GAMMA_DDR_HI         0x0074u
#define AIRTLLM_CSR_STEP_POS_HI          0x0078u
#define AIRTLLM_CSR_KV_HEAD_STRIDE       0x007Cu
#define AIRTLLM_CSR_TOPK_BASE            0x0080u
#define AIRTLLM_CSR_TOPK_END             0x00FCu
#define AIRTLLM_CSR_DESC_RAM_BASE        0x4000u
#define AIRTLLM_CSR_DESC_RAM_END         0x7FFCu

/* CTRL bit masks */
#define AIRTLLM_CTRL_START               (1u << 0)
#define AIRTLLM_CTRL_SOFT_RST            (1u << 1)
#define AIRTLLM_CTRL_IRQ_EN              (1u << 2)
#define AIRTLLM_CTRL_IRQ_CLR             (1u << 3)
#define AIRTLLM_CTRL_PERF_CLR            (1u << 4)
#define AIRTLLM_CTRL_SPEC_ROLLBACK       (1u << 5)

/* STATUS bit masks */
#define AIRTLLM_STATUS_BUSY              (1u << 0)
#define AIRTLLM_STATUS_DONE              (1u << 1)
#define AIRTLLM_STATUS_ERR_STICKY        (1u << 2)
#define AIRTLLM_STATUS_IRQ_LEVEL         (1u << 3)
#define AIRTLLM_STATUS_SEQ_STATE(s)      (((s) >> 4) & 0xFu)
#define AIRTLLM_STATUS_ERR_CODE(s)       (((s) >> 8) & 0xFFu)
#define AIRTLLM_STATUS_CUR_DESC(s)       (((s) >> 16) & 0xFFFFu)

/* STEP_BATCH bit masks */
#define AIRTLLM_STEP_IS_PREFILL          (1u << 16)
#define AIRTLLM_STEP_IS_LFM25            (1u << 17)
#define AIRTLLM_STEP_USE_NVFP4_LMH       (1u << 18)

/* ============================================================================
 * 3. Enums & 256-bit Macro Descriptor ABI
 * ============================================================================ */
typedef enum {
  AIRTLLM_OP_NOP             = 0,
  AIRTLLM_OP_BOOT_WGT_LOAD   = 1,
  AIRTLLM_OP_LOAD_HUB_GAMMA  = 2,
  AIRTLLM_OP_LOAD_QKN_GAMMA  = 3,
  AIRTLLM_OP_EMB_LOOKUP      = 4,
  AIRTLLM_OP_RMSNORM_QUANT   = 5,
  AIRTLLM_OP_GEMM            = 6,
  AIRTLLM_OP_FA2_ATTN        = 7,
  AIRTLLM_OP_FUSED_MLP       = 8,
  AIRTLLM_OP_FUSED_SHORTCONV = 9,
  AIRTLLM_OP_MOE_LAYER       = 10,
  AIRTLLM_OP_LM_HEAD_TOPK    = 11,
  AIRTLLM_OP_OCM_FLUSH       = 12,
  AIRTLLM_OP_KV_ROLLBACK     = 13
} airtllm_opcode_t;

typedef enum {
  AIRTLLM_WGT_NVFP4  = 0,
  AIRTLLM_WGT_W_INT8 = 1,
  AIRTLLM_WGT_BF16   = 2
} airtllm_wgt_fmt_t;

typedef enum {
  AIRTLLM_ACT_PURE_A8    = 0,
  AIRTLLM_ACT_MIXED_A4A8 = 1,
  AIRTLLM_ACT_PURE_A4    = 2,
  AIRTLLM_ACT_BF16       = 3
} airtllm_act_fmt_t;

typedef enum {
  AIRTLLM_REDUCE_NONE       = 0,
  AIRTLLM_REDUCE_ALLREDUCE  = 1,
  AIRTLLM_REDUCE_CONCAT     = 2,
  AIRTLLM_REDUCE_TOPK16_MRG = 3
} airtllm_reduce_mode_t;

typedef struct {
  uint8_t  opcode;
  uint8_t  wgt_fmt;
  uint8_t  act_fmt;
  uint8_t  hub_reduce_mode;
  uint8_t  ch_mask;
  bool     flag_res_add;
  bool     flag_direct_stream;
  bool     flag_qkn_en;
  bool     flag_rope_en;
  bool     flag_prefetch_hint;
  bool     flag_push_ocm;
  bool     flag_last_desc;
  bool     flag_kv_write_en;
  bool     flag_moe_asym_split;
  bool     flag_use_csr_step;
  uint8_t  layer_idx;
  uint8_t  gamma_sub_idx;
  uint16_t dim_k;
  uint16_t dim_n_ch0;
  uint16_t dim_n_ch1;
  uint16_t dim_n_ch2;
  uint32_t base_ch0_beat;
  uint32_t base_ch1_beat;
  uint32_t base_ch2_beat;
  uint32_t aux_word_lo;
  uint32_t aux_word_hi;
} airtllm_desc256_t;

typedef struct {
  uint32_t id;
  uint32_t score_u32;
} airtllm_topk_entry_t;

static inline void airtllm_desc_pack(const airtllm_desc256_t *d, uint32_t w[8]) {
  w[0] = ((uint32_t)(d->opcode & 0x1Fu))
       | ((uint32_t)(d->wgt_fmt & 0x3u) << 5)
       | ((uint32_t)(d->act_fmt & 0x3u) << 7)
       | ((uint32_t)(d->hub_reduce_mode & 0x3u) << 9)
       | ((uint32_t)(d->ch_mask & 0x7u) << 11)
       | ((uint32_t)(d->flag_res_add ? 1u : 0u) << 14)
       | ((uint32_t)(d->flag_direct_stream ? 1u : 0u) << 15)
       | ((uint32_t)(d->flag_qkn_en ? 1u : 0u) << 16)
       | ((uint32_t)(d->flag_rope_en ? 1u : 0u) << 17)
       | ((uint32_t)(d->flag_prefetch_hint ? 1u : 0u) << 18)
       | ((uint32_t)(d->flag_push_ocm ? 1u : 0u) << 19)
       | ((uint32_t)(d->flag_last_desc ? 1u : 0u) << 20)
       | ((uint32_t)(d->flag_kv_write_en ? 1u : 0u) << 21)
       | ((uint32_t)(d->flag_moe_asym_split ? 1u : 0u) << 22)
       | ((uint32_t)(d->flag_use_csr_step ? 1u : 0u) << 23)
       | ((uint32_t)(d->layer_idx & 0x3Fu) << 24)
       | ((uint32_t)(d->gamma_sub_idx & 0x3u) << 30);
  w[1] = (uint32_t)d->dim_k | ((uint32_t)d->dim_n_ch0 << 16);
  w[2] = (uint32_t)d->dim_n_ch1 | ((uint32_t)d->dim_n_ch2 << 16);
  w[3] = d->base_ch0_beat;
  w[4] = d->base_ch1_beat;
  w[5] = d->base_ch2_beat;
  w[6] = d->aux_word_lo;
  w[7] = d->aux_word_hi;
}

static inline void airtllm_desc_unpack(const uint32_t w[8], airtllm_desc256_t *d) {
  memset(d, 0, sizeof(*d));
  d->opcode              = (uint8_t)(w[0] & 0x1Fu);
  d->wgt_fmt             = (uint8_t)((w[0] >> 5) & 0x3u);
  d->act_fmt             = (uint8_t)((w[0] >> 7) & 0x3u);
  d->hub_reduce_mode     = (uint8_t)((w[0] >> 9) & 0x3u);
  d->ch_mask             = (uint8_t)((w[0] >> 11) & 0x7u);
  d->flag_res_add        = ((w[0] >> 14) & 1u) != 0u;
  d->flag_direct_stream  = ((w[0] >> 15) & 1u) != 0u;
  d->flag_qkn_en         = ((w[0] >> 16) & 1u) != 0u;
  d->flag_rope_en        = ((w[0] >> 17) & 1u) != 0u;
  d->flag_prefetch_hint  = ((w[0] >> 18) & 1u) != 0u;
  d->flag_push_ocm       = ((w[0] >> 19) & 1u) != 0u;
  d->flag_last_desc      = ((w[0] >> 20) & 1u) != 0u;
  d->flag_kv_write_en    = ((w[0] >> 21) & 1u) != 0u;
  d->flag_moe_asym_split = ((w[0] >> 22) & 1u) != 0u;
  d->flag_use_csr_step   = ((w[0] >> 23) & 1u) != 0u;
  d->layer_idx           = (uint8_t)((w[0] >> 24) & 0x3Fu);
  d->gamma_sub_idx       = (uint8_t)((w[0] >> 30) & 0x3u);
  d->dim_k               = (uint16_t)(w[1] & 0xFFFFu);
  d->dim_n_ch0           = (uint16_t)((w[1] >> 16) & 0xFFFFu);
  d->dim_n_ch1           = (uint16_t)(w[2] & 0xFFFFu);
  d->dim_n_ch2           = (uint16_t)((w[2] >> 16) & 0xFFFFu);
  d->base_ch0_beat       = w[3];
  d->base_ch1_beat       = w[4];
  d->base_ch2_beat       = w[5];
  d->aux_word_lo         = w[6];
  d->aux_word_hi         = w[7];
}

static inline const char *airtllm_opcode_name(uint8_t op) {
  switch (op) {
    case AIRTLLM_OP_NOP:             return "NOP";
    case AIRTLLM_OP_BOOT_WGT_LOAD:   return "BOOT_WGT";
    case AIRTLLM_OP_LOAD_HUB_GAMMA:  return "LOAD_GAMMA";
    case AIRTLLM_OP_LOAD_QKN_GAMMA:  return "LOAD_QKN";
    case AIRTLLM_OP_EMB_LOOKUP:      return "EMB_LOOKUP";
    case AIRTLLM_OP_RMSNORM_QUANT:   return "RMSNORM_Q";
    case AIRTLLM_OP_GEMM:            return "GEMM_WO";
    case AIRTLLM_OP_FA2_ATTN:        return "FA2_ATTN";
    case AIRTLLM_OP_FUSED_MLP:       return "FUSED_MLP";
    case AIRTLLM_OP_FUSED_SHORTCONV: return "SHORTCONV";
    case AIRTLLM_OP_MOE_LAYER:       return "MOE_LAYER";
    case AIRTLLM_OP_LM_HEAD_TOPK:    return "LM_HEAD";
    case AIRTLLM_OP_OCM_FLUSH:       return "OCM_FLUSH";
    case AIRTLLM_OP_KV_ROLLBACK:     return "KV_ROLLBK";
    default:                         return "UNKNOWN";
  }
}

static inline bool airtllm_ocm_range_is_safe(uint64_t phys_addr, size_t nbytes) {
  if (nbytes == 0u) return true;
  if (phys_addr < AIRTLLM_OCM_SAFE_BASE) return false;
  if (phys_addr >= AIRTLLM_OCM_SAFE_LIMIT) return false;
  return (nbytes <= (size_t)(AIRTLLM_OCM_SAFE_LIMIT - phys_addr));
}

static inline uint64_t airtllm_align_up_u64(uint64_t val, uint64_t align) {
  return (val + align - 1ull) & ~(align - 1ull);
}

/* ============================================================================
 * 4. Mode-A 16 KiB Superblock Interleaving & Scheme-A Dual-Ch Boot Packing
 *    hp_addr[k] = base + {beat[31:8], k[1:0], beat[7:0], 4'b0} (lane=addr[13:12])
 * ============================================================================ */
static inline size_t airtllm_modea_padded_bytes(size_t n_linear_beats) {
  size_t n_sb = (n_linear_beats + AIRTLLM_MODEA_SUBPAGE_BEATS - 1u) / AIRTLLM_MODEA_SUBPAGE_BEATS;
  return n_sb * AIRTLLM_MODEA_SUPERBLOCK_BYTES;
}

static inline void airtllm_modea_interleave(const uint8_t *linear_in,
                                            size_t n_linear_beats,
                                            uint8_t *modea_out,
                                            size_t modea_out_bytes) {
  memset(modea_out, 0, modea_out_bytes);
  for (size_t lb = 0; lb < n_linear_beats; ++lb) {
    size_t sb = lb >> 8;
    size_t idx = lb & 255u;
    const uint8_t *src = linear_in + lb * 64u;
    for (size_t lane = 0; lane < 4u; ++lane) {
      size_t dst_off = (sb << 14) + (lane << 12) + (idx << 4);
      if (dst_off + 16u <= modea_out_bytes) {
        memcpy(modea_out + dst_off, src + lane * 16u, 16u);
      }
    }
  }
}

static inline void airtllm_modea_deinterleave(const uint8_t *modea_in,
                                              size_t modea_in_bytes,
                                              size_t n_linear_beats,
                                              uint8_t *linear_out) {
  for (size_t lb = 0; lb < n_linear_beats; ++lb) {
    size_t sb = lb >> 8;
    size_t idx = lb & 255u;
    uint8_t *dst = linear_out + lb * 64u;
    for (size_t lane = 0; lane < 4u; ++lane) {
      size_t src_off = (sb << 14) + (lane << 12) + (idx << 4);
      if (src_off + 16u <= modea_in_bytes) {
        memcpy(dst + lane * 16u, modea_in + src_off, 16u);
      } else {
        memset(dst + lane * 16u, 0, 16u);
      }
    }
  }
}

/* Pack n_beats_per_ch (64B beats each from CH0 & CH1 linear images) directly into
 * 16 KiB Mode-A superblock layout ready for OP_BOOT_WGT_LOAD (2 * n_beats_per_ch linear beats). */
static inline size_t airtllm_scheme_a_pack_chunk(const uint8_t *ch0_lin,
                                                 const uint8_t *ch1_lin,
                                                 size_t n_beats_per_ch,
                                                 uint8_t *modea_out,
                                                 size_t modea_out_cap) {
  size_t total_lin_beats = 2u * n_beats_per_ch;
  size_t out_bytes = airtllm_modea_padded_bytes(total_lin_beats);
  if (out_bytes > modea_out_cap) return 0u;
  memset(modea_out, 0, out_bytes);
  for (size_t b = 0; b < n_beats_per_ch; ++b) {
    const uint8_t *s0 = ch0_lin + b * 64u;
    const uint8_t *s1 = ch1_lin + b * 64u;
    for (size_t q = 0; q < 4u; ++q) {
      size_t lb = b * 2u + (q >> 1);
      size_t sb = lb >> 8;
      size_t idx = lb & 255u;
      size_t lane0 = (q & 1u) * 2u;
      size_t lane1 = lane0 + 1u;
      size_t off0 = (sb << 14) + (lane0 << 12) + (idx << 4);
      size_t off1 = (sb << 14) + (lane1 << 12) + (idx << 4);
      memcpy(modea_out + off0, s0 + q * 16u, 16u);
      memcpy(modea_out + off1, s1 + q * 16u, 16u);
    }
  }
  return out_bytes;
}

#ifdef __cplusplus
}
#endif

#endif /* AIRTLLM_ABI_H */
