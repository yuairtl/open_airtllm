#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#ifndef _FILE_OFFSET_BITS
#define _FILE_OFFSET_BITS 64
#endif

#include "airtllm_abi.h"
#include "airtllm_bfp41_ref.h"
#include "airtllm_hal.h"
#include "airtllm_runtime.h"

#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define SMOKE_K            1024u
#define SMOKE_N_CH         32u
#define SMOKE_VOCAB_SIZE   90u
#define SMOKE_TOK_ID       3u
#define SMOKE_GEMM_BEAT    0x100u
#define SMOKE_WGT_BEATS    288u   /* 8 k_blks * 36 beats */
#define SMOKE_WGT_BYTES    (SMOKE_WGT_BEATS * 64u)
#define SMOKE_TSCALE_U32   0x3A83126Fu /* ~0.001f */

static double now_sec(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

static uint32_t xorshift32(uint32_t *s) {
  uint32_t x = *s;
  x ^= x << 13;
  x ^= x >> 17;
  x ^= x << 5;
  *s = x;
  return x;
}

static uint16_t rand_bf16(uint32_t *rng, uint8_t exp_lo, uint8_t exp_hi, bool allow_neg) {
  uint32_t r = xorshift32(rng);
  uint16_t sgn = (allow_neg && ((r >> 31) & 1u)) ? 0x8000u : 0x0000u;
  uint16_t exp = (uint16_t)(exp_lo + (r % (uint32_t)(exp_hi - exp_lo + 1u)));
  uint16_t man = (uint16_t)((r >> 8) & 0x7Fu);
  return (uint16_t)(sgn | (exp << 7) | man);
}

/* Build deterministic 3-ch K=1024, N=32/ch DirectPack NVFP4 weights (no external files!). */
static void build_smoke_weights(uint8_t *w_ch[3], uint16_t emb[SMOKE_K], uint16_t gamma[SMOKE_K]) {
  uint32_t rng = 0xA3035001u;
  for (size_t k = 0u; k < SMOKE_K; ++k) {
    emb[k]   = rand_bf16(&rng, 124u, 128u, true);  /* ~[-2.0, +2.0] */
    gamma[k] = rand_bf16(&rng, 126u, 127u, false); /* ~[+0.5, +1.5] */
  }

  for (int ch = 0; ch < 3; ++ch) {
    uint8_t *buf = w_ch[ch];
    memset(buf, 0, SMOKE_WGT_BYTES);
    for (size_t kb = 0u; kb < 8u; ++kb) {
      uint8_t *blk = buf + kb * 36u * 64u;
      /* 32 weight beats (4-bit E2M1 nibbles packed 2 per byte). */
      for (size_t i = 0u; i < 32u * 64u; ++i) {
        blk[i] = (uint8_t)(xorshift32(&rng) & 0xFFu);
      }
      /* 4 scale beats (positive FP8 E4M3FN codes in [0x24..0x44]; slightly boosted on CH2). */
      uint8_t sc_lo = (ch == 2) ? 0x34u : 0x24u;
      for (size_t i = 0u; i < 4u * 64u; ++i) {
        blk[32u * 64u + i] = (uint8_t)(sc_lo + (xorshift32(&rng) % 0x18u));
      }
    }
  }
}

static void print_usage(const char *argv0) {
  printf("Usage: %s [options]\n"
         "  --mock              Use offline software-mock HAL (x86_64/host validation)\n"
         "  --ddr-base HEX      PS-DDR4 base phys addr (default 0x0800000000)\n"
         "  --ddr-size HEX      PS-DDR4 arena size bytes (default 0x04000000 = 64 MiB)\n"
         "  --clk-hp MHZ        HP clock MHz for throughput calc (default 225.0)\n"
         "  --fix-afifs         Fix ZynqMP AFI_FS HP0..3 width to 128-bit if misconfigured\n"
         "  --bench-mb N        Run Scheme-A CH0+CH1 streaming microbenchmark of N MiB\n"
         "  --udmabuf PATH      Optional /dev/udmabufN device path\n"
         "  --verbose           Verbose HAL diagnostics\n",
         argv0);
}

int main(int argc, char **argv) {
  bool use_mock = false;
  uint32_t bench_mb = 0u;
  airtllm_hal_cfg_t hcfg = airtllm_hal_default_cfg();
  hcfg.ddr_size_bytes = 64ull * 1024ull * 1024ull; /* 64 MiB self-contained smoke arena */

  for (int i = 1; i < argc; ++i) {
    if (strcmp(argv[i], "--mock") == 0) {
      use_mock = true;
    } else if (strcmp(argv[i], "--ddr-base") == 0 && i + 1 < argc) {
      hcfg.ddr_phys_base = strtoull(argv[++i], NULL, 0);
    } else if (strcmp(argv[i], "--ddr-size") == 0 && i + 1 < argc) {
      hcfg.ddr_size_bytes = strtoull(argv[++i], NULL, 0);
    } else if (strcmp(argv[i], "--clk-hp") == 0 && i + 1 < argc) {
      hcfg.clk_hp_mhz = strtod(argv[++i], NULL);
    } else if (strcmp(argv[i], "--fix-afifs") == 0) {
      hcfg.fix_afifs_128b = true;
    } else if (strcmp(argv[i], "--bench-mb") == 0 && i + 1 < argc) {
      bench_mb = (uint32_t)strtoul(argv[++i], NULL, 0);
    } else if (strcmp(argv[i], "--udmabuf") == 0 && i + 1 < argc) {
      hcfg.udmabuf_dev = argv[++i];
    } else if (strcmp(argv[i], "--verbose") == 0) {
      hcfg.verbose = true;
    } else if (strcmp(argv[i], "-h") == 0 || strcmp(argv[i], "--help") == 0) {
      print_usage(argv[0]);
      return 0;
    } else {
      fprintf(stderr, "[ERROR][smoke] Unknown argument: %s\n", argv[i]);
      print_usage(argv[0]);
      return 2;
    }
  }

  printf("====================================================================\n");
  printf("  airtllm_v3 F002 Self-Contained Board Smoke (%s)\n", use_mock ? "MOCK" : "LINUX-HW");
  printf("  ddr_base=0x%010" PRIx64 " ddr_size=0x%" PRIx64 " (%.1f MiB) clk_hp=%.2f MHz\n",
         hcfg.ddr_phys_base, hcfg.ddr_size_bytes,
         (double)hcfg.ddr_size_bytes / (1024.0 * 1024.0), hcfg.clk_hp_mhz);
  printf("====================================================================\n");

  airtllm_hal_t *hal = use_mock ? airtllm_hal_mock_open(&hcfg) : airtllm_hal_linux_open(&hcfg);
  if (!hal) {
    fprintf(stderr, "[FAIL][smoke] Failed to open %s HAL\n", use_mock ? "mock" : "linux");
    return 1;
  }

  airtllm_preflight_t pf;
  int pf_rc = airtllm_hal_preflight(hal, &pf);
  airtllm_hal_print_preflight(&pf);
  if (pf_rc != 0 || !pf.all_ok) {
    fprintf(stderr, "[FAIL][smoke] Hardware preflight failed\n");
    airtllm_hal_close(hal);
    return 1;
  }

  /* Plan compact smoke arena (ch2_wgt at beat 0x100 = +16 KiB, +18 KiB weights -> 64 KiB). */
  airtllm_arena_req_t areq;
  memset(&areq, 0, sizeof(areq));
  areq.ddr_base         = hcfg.ddr_phys_base;
  areq.ddr_size         = hcfg.ddr_size_bytes;
  areq.ch2_wgt_bytes    = (uint64_t)SMOKE_GEMM_BEAT * 64ull + SMOKE_WGT_BYTES;
  areq.gamma_hub_bytes  = SMOKE_K * 2u;
  areq.qkn_gamma_bytes  = 0u;
  areq.boot_stage_bytes = 4ull * 1024ull * 1024ull;
  areq.hidden_row_bytes = SMOKE_K * 2u;
  areq.emb_full_bytes   = 16ull * (SMOKE_K * 2u); /* 16 rows (>= SMOKE_TOK_ID + 1) */

  airtllm_arena_t arena;
  if (airtllm_arena_plan(&areq, &arena) != 0) {
    fprintf(stderr, "[FAIL][smoke] airtllm_arena_plan failed\n");
    airtllm_hal_close(hal);
    return 1;
  }
  if (hcfg.verbose) airtllm_arena_print(&arena);

  /* Generate deterministic 3-ch K=1024 N=32/ch NVFP4 weights + emb + gamma. */
  uint8_t *w_ch[3] = {NULL, NULL, NULL};
  uint16_t emb_row[SMOKE_K];
  uint16_t gamma_row[SMOKE_K];
  for (int c = 0; c < 3; ++c) {
    w_ch[c] = (uint8_t *)malloc(SMOKE_WGT_BYTES);
    if (!w_ch[c]) {
      for (int j = 0; j < c; ++j) free(w_ch[j]);
      airtllm_hal_close(hal);
      return 1;
    }
  }
  build_smoke_weights(w_ch, emb_row, gamma_row);

  /* Program static CSRs. */
  airtllm_model_cfg_t mcfg;
  memset(&mcfg, 0, sizeof(mcfg));
  snprintf(mcfg.model_name, sizeof(mcfg.model_name), "SMOKE_K1024_NVFP4");
  mcfg.hidden_size   = SMOKE_K;
  mcfg.vocab_size    = SMOKE_VOCAB_SIZE;
  mcfg.rms_eps_u32   = AIRTLLM_FP32_RMS_EPS_QWEN3;
  mcfg.lmh_splits[0] = SMOKE_N_CH;
  mcfg.lmh_splits[1] = SMOKE_N_CH;
  mcfg.lmh_splits[2] = SMOKE_N_CH;
  airtllm_program_static_csrs(hal, &arena, &mcfg, 5000000u);

  bool ok = true;

  /* 1. Stream CH0 + CH1 weights to MIG0/MIG1 at beat 0x100 via real OP_BOOT_WGT_LOAD. */
  if (airtllm_boot_stream_ch01_mem(hal, &arena, w_ch[0], w_ch[1],
                                   SMOKE_WGT_BEATS, SMOKE_GEMM_BEAT, 5000u) != 0) {
    fprintf(stderr, "[FAIL][smoke:SchemeA_Boot] OP_BOOT_WGT_LOAD failed\n");
    ok = false;
  } else {
    if (hal->ops->is_mock && hal->ops->is_mock(hal) && hal->ops->mock_read_mig_linear) {
      uint8_t *rb0 = (uint8_t *)malloc(SMOKE_WGT_BYTES);
      uint8_t *rb1 = (uint8_t *)malloc(SMOKE_WGT_BYTES);
      if (!rb0 || !rb1) {
        free(rb0);
        free(rb1);
        ok = false;
      } else {
        uint64_t boff = (uint64_t)SMOKE_GEMM_BEAT * 64ull;
        int r0 = hal->ops->mock_read_mig_linear(hal, 0, boff, rb0, SMOKE_WGT_BYTES);
        int r1 = hal->ops->mock_read_mig_linear(hal, 1, boff, rb1, SMOKE_WGT_BYTES);
        size_t mm0 = 0u, mm1 = 0u;
        for (size_t i = 0u; i < SMOKE_WGT_BYTES; ++i) {
          if (rb0[i] != w_ch[0][i]) mm0++;
          if (rb1[i] != w_ch[1][i]) mm1++;
        }
        bool boot_ok = (r0 == 0 && r1 == 0 && mm0 == 0u && mm1 == 0u);
        printf("[%s][smoke:SchemeA_MIG_Verify] ch0_mm=%zu/%u ch1_mm=%zu/%u\n",
               boot_ok ? "PASS" : "FAIL", mm0, SMOKE_WGT_BYTES, mm1, SMOKE_WGT_BYTES);
        if (!boot_ok) ok = false;
        free(rb0);
        free(rb1);
      }
    } else {
      printf("[PASS][smoke:SchemeA_Boot] Streamed %u beats x 2ch to MIG0+MIG1 @ beat 0x%x\n",
             SMOKE_WGT_BEATS, SMOKE_GEMM_BEAT);
    }
  }

  /* 2. Stage CH2 Mode-A weights, Hub gamma, and BF16 embedding row #3 in PS-DDR4. */
  size_t ch2_ma_bytes = airtllm_modea_padded_bytes(SMOKE_WGT_BEATS);
  uint8_t *ch2_ma = (uint8_t *)malloc(ch2_ma_bytes);
  if (!ch2_ma) {
    ok = false;
  } else {
    airtllm_modea_interleave(w_ch[2], SMOKE_WGT_BEATS, ch2_ma, ch2_ma_bytes);
    if (airtllm_hal_ddr_write(hal, arena.ch2_wgt_base + (uint64_t)SMOKE_GEMM_BEAT * 64ull,
                              ch2_ma, ch2_ma_bytes) != 0 ||
        airtllm_hal_ddr_write(hal, arena.gamma_hub_base, gamma_row, sizeof(gamma_row)) != 0 ||
        airtllm_hal_ddr_write(hal, arena.emb_table_base + (uint64_t)SMOKE_TOK_ID * sizeof(emb_row),
                              emb_row, sizeof(emb_row)) != 0) {
      fprintf(stderr, "[FAIL][smoke:DDR_Stage] Failed to stage CH2/gamma/emb in PS-DDR4\n");
      ok = false;
    }
    free(ch2_ma);
  }

  /* 3. Load Hub gamma into 8 URAM via OP_LOAD_HUB_GAMMA. */
  airtllm_run_res_t gam_rr;
  if (ok && airtllm_load_gammas_hw(hal, &arena, SMOKE_K, 0u, 5000u, &gam_rr) != 0) {
    fprintf(stderr, "[FAIL][smoke:GammaLoad] status=0x%08x err=0x%08x\n",
            gam_rr.status, gam_rr.err_detail);
    ok = false;
  }

  /* 4. Execute EMB_LOOKUP -> RMSNORM_QUANT -> LM_HEAD_TOPK (+ OCM_FLUSH). */
  if (ok) {
    airtllm_desc256_t prog[3];
    memset(prog, 0, sizeof(prog));

    prog[0].opcode            = (uint8_t)AIRTLLM_OP_EMB_LOOKUP;
    prog[0].act_fmt           = (uint8_t)AIRTLLM_ACT_BF16;
    prog[0].ch_mask           = 0x7u;
    prog[0].flag_use_csr_step = true;
    prog[0].dim_k             = SMOKE_K;
    prog[0].aux_word_lo       = (SMOKE_K * 2u) / 16u;
    prog[0].aux_word_hi       = (1u << 15); /* emb_is_bf16 */

    prog[1].opcode            = (uint8_t)AIRTLLM_OP_RMSNORM_QUANT;
    prog[1].act_fmt           = (uint8_t)AIRTLLM_ACT_PURE_A8;
    prog[1].ch_mask           = 0x7u;
    prog[1].flag_res_add      = false;
    prog[1].flag_use_csr_step = true;
    prog[1].dim_k             = SMOKE_K;
    prog[1].layer_idx         = 0u;
    prog[1].gamma_sub_idx     = 0u;

    prog[2].opcode             = (uint8_t)AIRTLLM_OP_LM_HEAD_TOPK;
    prog[2].wgt_fmt            = (uint8_t)AIRTLLM_WGT_NVFP4;
    prog[2].act_fmt            = (uint8_t)AIRTLLM_ACT_PURE_A8;
    prog[2].hub_reduce_mode    = (uint8_t)AIRTLLM_REDUCE_TOPK16_MRG;
    prog[2].ch_mask            = 0x7u;
    prog[2].flag_direct_stream = true;
    prog[2].flag_push_ocm      = true;
    prog[2].flag_last_desc     = true;
    prog[2].dim_k              = SMOKE_K;
    prog[2].dim_n_ch0          = SMOKE_N_CH;
    prog[2].dim_n_ch1          = SMOKE_N_CH;
    prog[2].dim_n_ch2          = SMOKE_N_CH;
    prog[2].base_ch0_beat      = SMOKE_GEMM_BEAT;
    prog[2].base_ch1_beat      = SMOKE_GEMM_BEAT;
    prog[2].base_ch2_beat      = SMOKE_GEMM_BEAT;
    prog[2].aux_word_lo        = SMOKE_TSCALE_U32;
    prog[2].aux_word_hi        = 0u; /* 0 -> use CSR_VOCAB_SIZE (90); non-zero overrides vocab_total_pre */

    uint32_t dwords[3 * 8];
    for (int i = 0; i < 3; ++i) airtllm_desc_pack(&prog[i], &dwords[i * 8]);

    airtllm_set_step_csr(hal, SMOKE_TOK_ID, 0u, 1u, 1u, false, false, false);
    airtllm_run_res_t rr;
    if (airtllm_hal_write_descs(hal, dwords, 3u, 0u) != 0 ||
        airtllm_hal_run_descs(hal, 0u, 3u, 5000u, true, &rr) != 0 || !rr.ok) {
      fprintf(stderr, "[FAIL][smoke:Exec] status=0x%08x err=0x%08x to=%d\n",
              rr.status, rr.err_detail, rr.timeout ? 1 : 0);
      ok = false;
    } else {
      airtllm_topk_entry_t golden[16];
      airtllm_compute_smoke_golden_topk16(emb_row, gamma_row, w_ch[0], w_ch[1], w_ch[2],
                                          SMOKE_TSCALE_U32, SMOKE_VOCAB_SIZE, golden);
      airtllm_topk_audit_t audit;
      int mm = airtllm_read_and_audit_topk16(hal, true, golden, &audit);

      size_t ch2_hits = 0u;
      for (int i = 0; i < 16; ++i) {
        if (audit.csr_topk[i].id >= 64u && audit.csr_topk[i].id < SMOKE_VOCAB_SIZE) ch2_hits++;
      }
      bool topk_ok = (mm == 0) && (ch2_hits > 0u);
      printf("[%s][smoke:TopK16_0ULP_OCM] mm=%d ocm_mm=%zu id_mm=%zu ulp_mm=%zu max_ulp=%u "
             "ch2_in_topk=%zu dbell=0x%08x top0=(id=%u,0x%08x) cyc=%" PRIu64 " wall=%.3f ms\n",
             topk_ok ? "PASS" : "FAIL", mm, audit.ocm_mismatches, audit.golden_id_mismatches,
             audit.golden_ulp_mismatches, audit.golden_max_ulp, ch2_hits,
             audit.ocm_doorbell, audit.csr_topk[0].id, audit.csr_topk[0].score_u32,
             rr.perf_cyc, rr.wall_ms);
      if (!topk_ok) ok = false;
    }
  }

  /* 5. Optional Scheme-A pure-HW DMA bandwidth microbenchmark (--bench-mb N). */
  if (ok && bench_mb > 0u) {
    uint64_t total_bytes = (uint64_t)bench_mb * 1024ull * 1024ull;
    uint64_t total_per_ch_beats = total_bytes / 128ull; /* half CH0, half CH1 */
    size_t chunk_per_ch = (size_t)((arena.boot_stage_bytes / AIRTLLM_MODEA_SUPERBLOCK_BYTES) * 128ull);
    if (chunk_per_ch == 0u) chunk_per_ch = 128u;
    size_t buf_bytes = chunk_per_ch * 64u;
    size_t stage_bytes = airtllm_modea_padded_bytes(chunk_per_ch * 2u);
    uint8_t *b0 = (uint8_t *)malloc(buf_bytes);
    uint8_t *b1 = (uint8_t *)malloc(buf_bytes);
    uint8_t *ma = (uint8_t *)malloc(stage_bytes);
    if (!b0 || !b1 || !ma) {
      free(b0);
      free(b1);
      free(ma);
      ok = false;
    } else {
      memset(b0, 0xA5, buf_bytes);
      memset(b1, 0x5A, buf_bytes);
      size_t packed = airtllm_scheme_a_pack_chunk(b0, b1, chunk_per_ch, ma, stage_bytes);
      double t_stage0 = now_sec();
      if (packed == 0u || airtllm_hal_ddr_write(hal, arena.boot_stage_base, ma, packed) != 0) {
        ok = false;
      }
      double stage_ms = (now_sec() - t_stage0) * 1e3;
      uint32_t src_beat = (uint32_t)((arena.boot_stage_base - arena.ddr_base) >> 6);
      uint64_t done = 0u;
      uint64_t sum_cyc = 0u;
      double t0 = now_sec();
      while (ok && done < total_per_ch_beats) {
        uint64_t rem = total_per_ch_beats - done;
        uint32_t n = (rem < (uint64_t)chunk_per_ch) ? (uint32_t)rem : (uint32_t)chunk_per_ch;
        airtllm_desc256_t bd;
        memset(&bd, 0, sizeof(bd));
        bd.opcode         = (uint8_t)AIRTLLM_OP_BOOT_WGT_LOAD;
        bd.ch_mask        = 0x3u;
        bd.flag_last_desc = true;
        bd.base_ch0_beat  = 0x1000u;
        bd.base_ch1_beat  = 0x1000u;
        bd.base_ch2_beat  = src_beat;
        bd.aux_word_lo    = n * 2u;
        bd.aux_word_hi    = 0x0003u;
        uint32_t bw[8];
        airtllm_desc_pack(&bd, bw);
        airtllm_run_res_t brr;
        if (airtllm_hal_write_descs(hal, bw, 1u, 0u) != 0 ||
            airtllm_hal_run_descs(hal, 0u, 1u, 10000u, true, &brr) != 0 || !brr.ok) {
          ok = false;
          break;
        }
        sum_cyc += brr.perf_cyc;
        done += (uint64_t)n;
      }
      double dt = now_sec() - t0;
      double hw_s = (sum_cyc > 0u && hcfg.clk_hp_mhz > 0.0)
                    ? ((double)sum_cyc / (hcfg.clk_hp_mhz * 1e6)) : dt;
      double wall_gbps = (dt > 0.0) ? ((double)(done * 128ull) / (dt * 1e9)) : 0.0;
      double hw_gbps   = (hw_s > 0.0) ? ((double)(done * 128ull) / (hw_s * 1e9)) : 0.0;
      printf("[%s][smoke:SchemeA_Bench] %u MiB HW-DMA: hw=%.3f ms (%.2f GB/s, cyc=%" PRIu64 ") "
             "wall=%.3f ms (%.2f GB/s) [cpu_stage_4MiB=%.2f ms]\n",
             ok ? "PASS" : "FAIL", bench_mb, hw_s * 1e3, hw_gbps, sum_cyc,
             dt * 1e3, wall_gbps, stage_ms);
      free(b0);
      free(b1);
      free(ma);
    }
  }

  for (int c = 0; c < 3; ++c) free(w_ch[c]);
  airtllm_hal_close(hal);
  printf("[%s][airtllm_smoke]\n", ok ? "PASS" : "FAIL");
  return ok ? 0 : 1;
}
