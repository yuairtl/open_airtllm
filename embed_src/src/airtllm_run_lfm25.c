#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#ifndef _FILE_OFFSET_BITS
#define _FILE_OFFSET_BITS 64
#endif

#include "airtllm_abi.h"
#include "airtllm_bfp41_ref.h"
#include "airtllm_hal.h"
#include "airtllm_json.h"
#include "airtllm_runtime.h"

#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#define MAX_PROMPT_TOKS  256u
#define MAX_GEN_STEPS    256u
#define MAX_BENCH_ITEMS  32u

static bool file_exists(const char *path, uint64_t *out_sz) {
  struct stat st;
  if (stat(path, &st) != 0) return false;
  if (out_sz) *out_sz = (uint64_t)st.st_size;
  return true;
}

static double cyc_to_ms(uint64_t cyc, double clk_hp_mhz, double wall_ms) {
  if (cyc > 0u && clk_hp_mhz > 0.0) {
    return (double)cyc / (clk_hp_mhz * 1000.0);
  }
  return wall_ms;
}

typedef struct {
  uint8_t *ch0;
  uint8_t *ch1;
  uint8_t *ch2_ma;
  size_t   ch0_bytes;
  size_t   ch1_bytes;
  size_t   ch2_bytes;
  uint32_t base_beat;
} sc_aux_blobs_t;

/* Initialize/reset all ShortConv aux slots across MIG0, MIG1 (via OP_BOOT_WGT_LOAD), and PS-DDR4. */
static int reset_sc_aux_hw(airtllm_hal_t *hal, const airtllm_arena_t *arena,
                           const airtllm_model_cfg_t *mcfg, const sc_aux_blobs_t *sc,
                           bool restore_desc0) {
  if (!sc || sc->ch0_bytes == 0u) return 0;
  size_t n_beats = sc->ch0_bytes / 64u;
  if (sc->ch1_bytes / 64u > n_beats) n_beats = sc->ch1_bytes / 64u;
  if (n_beats > 0u && sc->ch0 && sc->ch1) {
    if (airtllm_boot_stream_ch01_mem(hal, arena, sc->ch0, sc->ch1,
                                     n_beats, sc->base_beat, 15000u) != 0) {
      return -1;
    }
  }
  if (sc->ch2_ma && sc->ch2_bytes > 0u && arena->sc_aux_base != 0u) {
    if (airtllm_hal_ddr_write(hal, arena->sc_aux_base, sc->ch2_ma, sc->ch2_bytes) != 0) {
      return -1;
    }
  }
  /* OP_BOOT_WGT_LOAD overwrote DESC_RAM[0]; restore main inference desc[0] if loaded. */
  if (restore_desc0 && mcfg && mcfg->desc_words) {
    if (airtllm_hal_write_descs(hal, mcfg->desc_words, 1u, 0u) != 0) {
      return -1;
    }
  }
  return 0;
}

static void print_usage(const char *argv0) {
  printf("Usage: %s --pack-dir DIR [options]\n"
         "  --mock               Offline software-mock HAL\n"
         "  --pack-dir DIR       Packed LFM2.5-8B-A1B directory (required)\n"
         "  --model-dir DIR      HF model directory (embed_tokens_bf16.bin or model.safetensors)\n"
         "  --trace-json FILE    Optional golden trace_summary.json for pos0 & gen 0-ULP audit\n"
         "  --ddr-base HEX       PS-DDR4 arena base (default 0x0800000000)\n"
         "  --ddr-size HEX       PS-DDR4 arena size (default 0x180000000 = 6 GiB)\n"
         "  --emb-on-demand      Force single-row on-demand embedding streaming\n"
         "  --max-ctx N          Max context length (default 8192; >8192 selects 256k files if present)\n"
         "  --prompt-ids CSV     Comma-separated prompt token IDs\n"
         "  --prefill            Use hardware batch prefill on prompt[0..len-2]\n"
         "  --gen-tokens N       Autoregressive tokens to generate (default 8)\n"
         "  --verify-pos0        Run full LM_HEAD+OCM audit at prompt step 0 (pos=0)\n"
         "  --bench-pos CSV      Benchmark decode positions (e.g. 14,272,4096)\n"
         "  --bench-prefill CSV  Benchmark prefill batch sizes (e.g. 10,32)\n"
         "  --breakdown          Run Layer-0/2/3 + Final NQ + LM_HEAD + OCM_FLUSH breakdown\n"
         "  --dump-json FILE     Write generated tokens & TopK-16 JSON report\n"
         "  --skip-boot          Skip Scheme-A CH0/CH1 MIG weight boot (already loaded)\n"
         "  --preloaded-ch2      ch2_modea.bin already resident at ddr_base (skip file write)\n"
         "  --sparse-emb FILE    Load sparse (u32 cnt, [u32 tid, row_bytes]...) into emb_table\n"
         "  --fix-afifs          Fix AFI_FS HP0..3 width to 128-bit if needed\n"
         "  --clk-hp MHZ         clk_hp frequency in MHz (default 225.0)\n"
         "  --udmabuf PATH       Optional /dev/udmabufN device\n"
         "  --verbose            Verbose arena & HAL prints\n",
         argv0);
}

int main(int argc, char **argv) {
  bool use_mock        = false;
  bool force_ondemand  = false;
  bool use_prefill     = false;
  bool verify_pos0     = false;
  bool do_breakdown    = false;
  bool skip_boot       = false;
  bool preloaded_ch2   = false;
  const char *sparse_emb = NULL;
  const char *pack_dir   = NULL;
  const char *model_dir  = NULL;
  const char *trace_json = NULL;
  const char *dump_json  = NULL;
  const char *prompt_csv = NULL;
  const char *bpos_csv   = NULL;
  const char *bpf_csv    = NULL;
  uint32_t max_ctx_arg   = 0u;
  uint32_t gen_tokens    = 8u;

  airtllm_hal_cfg_t hcfg = airtllm_hal_default_cfg();

  for (int i = 1; i < argc; ++i) {
    if (strcmp(argv[i], "--mock") == 0) {
      use_mock = true;
    } else if (strcmp(argv[i], "--pack-dir") == 0 && i + 1 < argc) {
      pack_dir = argv[++i];
    } else if (strcmp(argv[i], "--model-dir") == 0 && i + 1 < argc) {
      model_dir = argv[++i];
    } else if (strcmp(argv[i], "--trace-json") == 0 && i + 1 < argc) {
      trace_json = argv[++i];
    } else if (strcmp(argv[i], "--ddr-base") == 0 && i + 1 < argc) {
      hcfg.ddr_phys_base = strtoull(argv[++i], NULL, 0);
    } else if (strcmp(argv[i], "--ddr-size") == 0 && i + 1 < argc) {
      hcfg.ddr_size_bytes = strtoull(argv[++i], NULL, 0);
    } else if (strcmp(argv[i], "--emb-on-demand") == 0) {
      force_ondemand = true;
    } else if (strcmp(argv[i], "--max-ctx") == 0 && i + 1 < argc) {
      max_ctx_arg = (uint32_t)strtoul(argv[++i], NULL, 0);
    } else if (strcmp(argv[i], "--prompt-ids") == 0 && i + 1 < argc) {
      prompt_csv = argv[++i];
    } else if (strcmp(argv[i], "--prefill") == 0) {
      use_prefill = true;
    } else if (strcmp(argv[i], "--gen-tokens") == 0 && i + 1 < argc) {
      gen_tokens = (uint32_t)strtoul(argv[++i], NULL, 0);
    } else if (strcmp(argv[i], "--verify-pos0") == 0) {
      verify_pos0 = true;
    } else if (strcmp(argv[i], "--bench-pos") == 0 && i + 1 < argc) {
      bpos_csv = argv[++i];
    } else if (strcmp(argv[i], "--bench-prefill") == 0 && i + 1 < argc) {
      bpf_csv = argv[++i];
    } else if (strcmp(argv[i], "--breakdown") == 0) {
      do_breakdown = true;
    } else if (strcmp(argv[i], "--dump-json") == 0 && i + 1 < argc) {
      dump_json = argv[++i];
    } else if (strcmp(argv[i], "--skip-boot") == 0) {
      skip_boot = true;
    } else if (strcmp(argv[i], "--preloaded-ch2") == 0) {
      preloaded_ch2 = true;
    } else if (strcmp(argv[i], "--sparse-emb") == 0 && i + 1 < argc) {
      sparse_emb = argv[++i];
    } else if (strcmp(argv[i], "--fix-afifs") == 0) {
      hcfg.fix_afifs_128b = true;
    } else if (strcmp(argv[i], "--clk-hp") == 0 && i + 1 < argc) {
      hcfg.clk_hp_mhz = strtod(argv[++i], NULL);
    } else if (strcmp(argv[i], "--udmabuf") == 0 && i + 1 < argc) {
      hcfg.udmabuf_dev = argv[++i];
    } else if (strcmp(argv[i], "--verbose") == 0) {
      hcfg.verbose = true;
    } else if (strcmp(argv[i], "-h") == 0 || strcmp(argv[i], "--help") == 0) {
      print_usage(argv[0]);
      return 0;
    } else {
      fprintf(stderr, "[ERROR][lfm25] Unknown argument: %s\n", argv[i]);
      print_usage(argv[0]);
      return 2;
    }
  }

  if (!pack_dir) {
    fprintf(stderr, "[ERROR][lfm25] --pack-dir is required\n");
    print_usage(argv[0]);
    return 2;
  }
  if (gen_tokens > MAX_GEN_STEPS) gen_tokens = MAX_GEN_STEPS;

  /* Locate pack_manifest*.json and desc_table*.bin (supports 256K long-ctx). */
  char man_path[1024], desc_path[1024];
  if (max_ctx_arg > 8192u) {
    snprintf(man_path, sizeof(man_path), "%s/pack_manifest_256k.json", pack_dir);
    snprintf(desc_path, sizeof(desc_path), "%s/desc_table_256k.bin", pack_dir);
    if (!file_exists(man_path, NULL)) {
      snprintf(man_path, sizeof(man_path), "%s/pack_manifest.json", pack_dir);
    }
    if (!file_exists(desc_path, NULL)) {
      snprintf(desc_path, sizeof(desc_path), "%s/desc_table.bin", pack_dir);
    }
  } else {
    snprintf(man_path, sizeof(man_path), "%s/pack_manifest.json", pack_dir);
    snprintf(desc_path, sizeof(desc_path), "%s/desc_table.bin", pack_dir);
  }

  char *man_json = airtllm_read_text_file(man_path, NULL);
  if (!man_json) {
    fprintf(stderr, "[ERROR][lfm25] Cannot read %s\n", man_path);
    return 1;
  }

  airtllm_model_cfg_t mcfg;
  memset(&mcfg, 0, sizeof(mcfg));
  if (!airtllm_json_get_str(man_json, "model", mcfg.model_name, sizeof(mcfg.model_name))) {
    snprintf(mcfg.model_name, sizeof(mcfg.model_name), "LFM2.5-8B-A1B");
  }
  uint64_t u64_val = 0u;
  mcfg.n_layers    = airtllm_json_get_u64(man_json, "n_layers", &u64_val) ? (uint32_t)u64_val : 24u;
  mcfg.hidden_size = airtllm_json_get_u64(man_json, "hidden_size", &u64_val) ? (uint32_t)u64_val : 2048u;
  mcfg.head_dim    = airtllm_json_get_u64(man_json, "head_dim", &u64_val) ? (uint32_t)u64_val : 64u;
  mcfg.vocab_size  = airtllm_json_get_u64(man_json, "vocab_size", &u64_val) ? (uint32_t)u64_val : 128000u;
  mcfg.max_ctx     = airtllm_json_get_u64(man_json, "max_ctx", &u64_val) ? (uint32_t)u64_val : 8192u;
  if (max_ctx_arg > 0u) mcfg.max_ctx = max_ctx_arg;
  if (!airtllm_json_get_hex_u32(man_json, "rms_eps_fp32_hex", &mcfg.rms_eps_u32)) {
    mcfg.rms_eps_u32 = AIRTLLM_FP32_RMS_EPS_LFM25;
  }
  uint32_t lmh_n = (uint32_t)airtllm_json_get_u32_array(man_json, "lmh_splits", mcfg.lmh_splits, 3u);
  if (lmh_n < 3u) {
    mcfg.lmh_splits[0] = 48000u;
    mcfg.lmh_splits[1] = 48000u;
    mcfg.lmh_splits[2] = 32000u;
  }
  uint64_t kv_stride = 0u;
  if (airtllm_json_get_u64(man_json, "kv_head_stride_beats", &kv_stride) && mcfg.max_ctx > 8192u) {
    mcfg.kv_head_stride_beats = (uint32_t)kv_stride;
  }
  mcfg.is_lfm25 = true;

  uint64_t sc_aux_beat = 0u, moe_bias_beat = 0u;
  uint64_t kv_base_64k = 0x8000u, kv_end_64k = 0x9000u;
  (void)airtllm_json_get_u64(man_json, "sc_aux_base_beat", &sc_aux_beat);
  (void)airtllm_json_get_u64(man_json, "moe_bias_ps_base_beat", &moe_bias_beat);
  (void)airtllm_json_get_u64(man_json, "kv_base_64k_start", &kv_base_64k);
  (void)airtllm_json_get_u64(man_json, "kv_end_64k", &kv_end_64k);

  char ch0_path[1024], ch1_path[1024], ch2_path[1024], gam_path[1024], qkn_path[1024];
  char bias_path[1024], sc0_path[1024], sc1_path[1024], sc2_path[1024];
  snprintf(ch0_path,  sizeof(ch0_path),  "%s/ch0_linear.bin", pack_dir);
  snprintf(ch1_path,  sizeof(ch1_path),  "%s/ch1_linear.bin", pack_dir);
  snprintf(ch2_path,  sizeof(ch2_path),  "%s/ch2_modea.bin", pack_dir);
  snprintf(gam_path,  sizeof(gam_path),  "%s/gamma_hub_bf16.bin", pack_dir);
  snprintf(qkn_path,  sizeof(qkn_path),  "%s/qkn_gamma_bf16.bin", pack_dir);
  snprintf(bias_path, sizeof(bias_path), "%s/moe_exp_bias_fp32.bin", pack_dir);
  snprintf(sc0_path,  sizeof(sc0_path),  "%s/sc_aux_ch0.bin", pack_dir);
  snprintf(sc1_path,  sizeof(sc1_path),  "%s/sc_aux_ch1.bin", pack_dir);
  snprintf(sc2_path,  sizeof(sc2_path),  "%s/sc_aux_ch2_modea.bin", pack_dir);

  uint64_t ch0_bytes = 0u, ch1_bytes = 0u, ch2_bytes = 0u, gam_bytes = 0u, qkn_bytes = 0u;
  uint64_t bias_bytes = 0u;
  bool has_ch01 = file_exists(ch0_path, &ch0_bytes) && file_exists(ch1_path, &ch1_bytes);
  bool has_ch2  = file_exists(ch2_path, &ch2_bytes);
  if (preloaded_ch2 && !has_ch2) {
    (void)airtllm_json_get_u64(man_json, "ch2_modea_bytes", &ch2_bytes);
  }
  bool has_gam  = file_exists(gam_path, &gam_bytes);
  bool has_qkn  = file_exists(qkn_path, &qkn_bytes);
  bool has_bias = file_exists(bias_path, &bias_bytes);

  sc_aux_blobs_t sc;
  memset(&sc, 0, sizeof(sc));
  sc.base_beat = (uint32_t)sc_aux_beat;
  if (file_exists(sc0_path, NULL) && file_exists(sc1_path, NULL) && file_exists(sc2_path, NULL)) {
    sc.ch0    = airtllm_read_bin_file(sc0_path, &sc.ch0_bytes);
    sc.ch1    = airtllm_read_bin_file(sc1_path, &sc.ch1_bytes);
    sc.ch2_ma = airtllm_read_bin_file(sc2_path, &sc.ch2_bytes);
  }

  size_t desc_bytes_sz = 0u;
  uint8_t *desc_raw = airtllm_read_bin_file(desc_path, &desc_bytes_sz);
  if (!desc_raw || desc_bytes_sz < 32u || (desc_bytes_sz % 32u) != 0u) {
    fprintf(stderr, "[ERROR][lfm25] Invalid desc_table: %s\n", desc_path);
    free(sc.ch0);
    free(sc.ch1);
    free(sc.ch2_ma);
    free(desc_raw);
    free(man_json);
    return 1;
  }
  mcfg.desc_count = (uint32_t)(desc_bytes_sz / 32u);
  mcfg.desc_words = (uint32_t *)desc_raw;

  /* Open embedding source (embed_tokens_bf16.bin or model.safetensors) unless --sparse-emb. */
  airtllm_emb_src_t emb_src;
  memset(&emb_src, 0, sizeof(emb_src));
  emb_src.fd = -1;
  size_t row_bytes = (size_t)mcfg.hidden_size * 2u;
  if (!sparse_emb) {
    char p1[1024], p2[1024], p3[1024];
    bool opened = false;
    if (model_dir) {
      snprintf(p1, sizeof(p1), "%s/embed_tokens_bf16.bin", model_dir);
      snprintf(p2, sizeof(p2), "%s/model.safetensors", model_dir);
      if (file_exists(p1, NULL) && airtllm_emb_src_open_raw(&emb_src, p1, row_bytes) == 0) {
        opened = true;
      } else if (file_exists(p2, NULL) &&
                 airtllm_emb_src_open_safetensors(&emb_src, p2, "model.embed_tokens.weight", row_bytes) == 0) {
        opened = true;
      }
    }
    if (!opened) {
      snprintf(p3, sizeof(p3), "%s/embed_tokens_bf16.bin", pack_dir);
      if (file_exists(p3, NULL) && airtllm_emb_src_open_raw(&emb_src, p3, row_bytes) == 0) {
        opened = true;
      }
    }
    if (!opened) {
      fprintf(stderr, "[ERROR][lfm25] Cannot open embeddings from --model-dir or --pack-dir\n");
      free(sc.ch0);
      free(sc.ch1);
      free(sc.ch2_ma);
      free(desc_raw);
      free(man_json);
      return 1;
    }
  }

  /* Plan non-overlapping PS-DDR4 arena (ch2_wgt + sc_aux + kv + moe_bias + dynamic regions). */
  airtllm_arena_req_t areq;
  memset(&areq, 0, sizeof(areq));
  areq.ddr_base            = hcfg.ddr_phys_base;
  areq.ddr_size            = hcfg.ddr_size_bytes;
  areq.ch2_wgt_bytes       = (has_ch2 || preloaded_ch2) ? ch2_bytes : 0u;
  areq.sc_aux_rel_byte     = (sc.ch2_bytes > 0u) ? (sc_aux_beat * 64ull) : 0u;
  areq.sc_aux_bytes        = sc.ch2_bytes;
  areq.kv_rel_start        = kv_base_64k << 16;
  areq.kv_rel_end          = kv_end_64k << 16;
  areq.moe_bias_rel_byte   = has_bias ? (moe_bias_beat * 64ull) : 0u;
  areq.moe_bias_bytes      = has_bias ? bias_bytes : 0u;
  areq.gamma_hub_bytes     = has_gam ? gam_bytes : 0u;
  areq.qkn_gamma_bytes     = has_qkn ? qkn_bytes : 0u;
  areq.boot_stage_bytes    = 16ull * 1024ull * 1024ull;
  areq.hidden_row_bytes    = (uint64_t)row_bytes;
  areq.emb_full_bytes      = sparse_emb ? ((uint64_t)mcfg.vocab_size * (uint64_t)row_bytes)
                                        : emb_src.total_bytes;
  areq.force_emb_on_demand = sparse_emb ? false : force_ondemand;

  airtllm_arena_t arena;
  if (airtllm_arena_plan(&areq, &arena) != 0) {
    fprintf(stderr, "[ERROR][lfm25] Arena plan failed for ddr_size=0x%" PRIx64 "\n", hcfg.ddr_size_bytes);
    airtllm_emb_src_close(&emb_src);
    free(sc.ch0);
    free(sc.ch1);
    free(sc.ch2_ma);
    free(desc_raw);
    free(man_json);
    return 1;
  }

  printf("====================================================================\n");
  printf("  airtllm_v3 %s Runner (%s) | %uL H=%u V=%u max_ctx=%u\n",
         mcfg.model_name, use_mock ? "MOCK" : "LINUX-HW",
         mcfg.n_layers, mcfg.hidden_size, mcfg.vocab_size, mcfg.max_ctx);
  printf("====================================================================\n");
  airtllm_arena_print(&arena);

  airtllm_hal_t *hal = use_mock ? airtllm_hal_mock_open(&hcfg) : airtllm_hal_linux_open(&hcfg);
  if (!hal) {
    fprintf(stderr, "[FAIL][lfm25] Failed to open HAL\n");
    airtllm_emb_src_close(&emb_src);
    free(sc.ch0);
    free(sc.ch1);
    free(sc.ch2_ma);
    free(desc_raw);
    free(man_json);
    return 1;
  }

  bool ok = true;
  airtllm_preflight_t pf;
  if (airtllm_hal_preflight(hal, &pf) != 0 || !pf.all_ok) {
    airtllm_hal_print_preflight(&pf);
    fprintf(stderr, "[FAIL][lfm25] Preflight failed\n");
    ok = false;
  } else if (hcfg.verbose) {
    airtllm_hal_print_preflight(&pf);
  }

  /* Program static CSRs and load PS-DDR4 static regions. */
  if (ok) {
    airtllm_program_static_csrs(hal, &arena, &mcfg, 100000000u);
    if (!preloaded_ch2 && has_ch2 && airtllm_load_file_to_ddr(hal, arena.ch2_wgt_base, ch2_path, 0u, ch2_bytes) != 0) {
      fprintf(stderr, "[FAIL][lfm25] Failed loading %s\n", ch2_path);
      ok = false;
    }
    if (ok && has_gam && airtllm_load_file_to_ddr(hal, arena.gamma_hub_base, gam_path, 0u, gam_bytes) != 0) {
      fprintf(stderr, "[FAIL][lfm25] Failed loading %s\n", gam_path);
      ok = false;
    }
    if (ok && has_qkn && airtllm_load_file_to_ddr(hal, arena.qkn_gamma_base, qkn_path, 0u, qkn_bytes) != 0) {
      fprintf(stderr, "[FAIL][lfm25] Failed loading %s\n", qkn_path);
      ok = false;
    }
    if (ok && has_bias && airtllm_load_file_to_ddr(hal, arena.moe_bias_base, bias_path, 0u, bias_bytes) != 0) {
      fprintf(stderr, "[FAIL][lfm25] Failed loading %s\n", bias_path);
      ok = false;
    }
    if (ok && sparse_emb) {
      if (arena.emb_on_demand) {
        fprintf(stderr, "[FAIL][lfm25] --sparse-emb requires resident emb_table slot inside ddr_size\n");
        ok = false;
      } else {
        size_t sp_sz = 0u;
        uint8_t *sp = airtllm_read_bin_file(sparse_emb, &sp_sz);
        if (!sp || sp_sz < 4u) {
          fprintf(stderr, "[FAIL][lfm25] Cannot read sparse_emb=%s\n", sparse_emb);
          free(sp);
          ok = false;
        } else {
          uint32_t cnt = 0u;
          memcpy(&cnt, sp, 4u);
          size_t stride = 4u + row_bytes;
          if (4u + (size_t)cnt * stride > sp_sz) {
            fprintf(stderr, "[FAIL][lfm25] Truncated sparse_emb=%s\n", sparse_emb);
            ok = false;
          } else {
            for (uint32_t k = 0u; k < cnt && ok; ++k) {
              uint32_t tid = 0u;
              memcpy(&tid, sp + 4u + (size_t)k * stride, 4u);
              if (tid >= mcfg.vocab_size) { ok = false; break; }
              if (airtllm_hal_ddr_write(hal, arena.emb_table_base + (uint64_t)tid * (uint64_t)row_bytes,
                                        sp + 4u + (size_t)k * stride + 4u, row_bytes) != 0) {
                ok = false;
              }
            }
            if (ok) printf("[LOAD][lfm25] Loaded %u sparse BF16 embedding rows into 0x%" PRIx64 "\n",
                           cnt, arena.emb_table_base);
          }
          free(sp);
        }
      }
    } else if (ok && !arena.emb_on_demand) {
      /* Stream resident embedding table into arena.emb_table_base in row-aligned chunks. */
      uint64_t total_rows = (row_bytes > 0u) ? (emb_src.total_bytes / (uint64_t)row_bytes) : 0u;
      size_t rows_per_chunk = (row_bytes > 0u) ? ((4u * 1024u * 1024u) / row_bytes) : 1u;
      if (rows_per_chunk == 0u) rows_per_chunk = 1u;
      if ((uint64_t)rows_per_chunk > total_rows && total_rows > 0u) {
        rows_per_chunk = (size_t)total_rows;
      }
      uint8_t *ebuf = (total_rows > 0u) ? (uint8_t *)malloc(rows_per_chunk * row_bytes) : NULL;
      if (total_rows > 0u && !ebuf) {
        ok = false;
      } else if (ebuf) {
        for (uint64_t r0 = 0u; r0 < total_rows && ok; r0 += (uint64_t)rows_per_chunk) {
          size_t batch = (size_t)((total_rows - r0 < (uint64_t)rows_per_chunk)
                                  ? (total_rows - r0) : (uint64_t)rows_per_chunk);
          for (size_t bi = 0u; bi < batch; ++bi) {
            if (airtllm_emb_src_read_row(&emb_src, (uint32_t)(r0 + (uint64_t)bi),
                                         ebuf + bi * row_bytes) != 0) {
              ok = false;
              break;
            }
          }
          if (!ok) break;
          if (airtllm_hal_ddr_write(hal, arena.emb_table_base + r0 * (uint64_t)row_bytes,
                                    ebuf, batch * row_bytes) != 0) {
            ok = false;
            break;
          }
        }
        free(ebuf);
      }
    }
  }

  /* Stage 1: Chunked Scheme-A CH0+CH1 Cold Boot + ShortConv Aux Reset + Hardware Gamma Load. */
  if (ok && !skip_boot && has_ch01) {
    double gbps = 0.0, sec = 0.0;
    if (airtllm_boot_stream_ch01_files(hal, &arena, ch0_path, ch1_path,
                                       ch0_bytes, ch1_bytes, 0u, 30000u, &gbps, &sec) != 0) {
      fprintf(stderr, "[FAIL][lfm25] Scheme-A CH0+CH1 boot failed\n");
      ok = false;
    } else {
      printf("[BOOT][lfm25] Scheme-A CH0+CH1 streamed in %.3f s (%.2f GB/s)\n", sec, gbps);
    }
  }

  if (ok && reset_sc_aux_hw(hal, &arena, &mcfg, &sc, false) != 0) {
    fprintf(stderr, "[FAIL][lfm25] Failed initializing ShortConv sc_aux across CH0/1/2\n");
    ok = false;
  }

  if (ok) {
    airtllm_run_res_t gam_rr;
    if (airtllm_load_gammas_hw(hal, &arena, mcfg.hidden_size, mcfg.head_dim, 15000u, &gam_rr) != 0) {
      fprintf(stderr, "[FAIL][lfm25] Gamma load failed st=0x%08x err=0x%08x\n",
              gam_rr.status, gam_rr.err_detail);
      ok = false;
    }
  }

  if (ok && airtllm_hal_write_descs(hal, mcfg.desc_words, mcfg.desc_count, 0u) != 0) {
    fprintf(stderr, "[FAIL][lfm25] Failed writing %u descriptors\n", mcfg.desc_count);
    ok = false;
  }

  /* Parse prompt IDs & optional trace_summary.json (pos0_global_topk + gen_steps). */
  uint32_t prompt_ids[MAX_PROMPT_TOKS];
  size_t prompt_len = 0u;
  airtllm_topk_entry_t exp_pos0[16];
  bool has_exp_pos0 = false;
  airtllm_topk_entry_t (*exp_gen)[16] = NULL;
  size_t n_exp_gen = 0u;

  if (trace_json) {
    char *tr = airtllm_read_text_file(trace_json, NULL);
    if (tr) {
      if (!prompt_csv) {
        prompt_len = airtllm_json_get_u32_array(tr, "prompt_ids", prompt_ids, MAX_PROMPT_TOKS);
      }
      has_exp_pos0 = (airtllm_json_parse_topk_key(tr, "pos0_global_topk", exp_pos0) == 16u);
      exp_gen = (airtllm_topk_entry_t (*)[16])calloc(MAX_GEN_STEPS, sizeof(*exp_gen));
      if (exp_gen) {
        n_exp_gen = airtllm_json_parse_all_global_topks(tr, "gen_steps", exp_gen, MAX_GEN_STEPS);
        if (n_exp_gen == 0u) {
          n_exp_gen = airtllm_json_parse_all_global_topks(tr, "steps", exp_gen, MAX_GEN_STEPS);
        }
      }
      printf("[TRACE][lfm25] Loaded trace: prompt=%zu pos0=%d gen_steps=%zu\n",
             prompt_len, has_exp_pos0 ? 1 : 0, n_exp_gen);
      free(tr);
    } else {
      fprintf(stderr, "[WARN][lfm25] Cannot open trace_json=%s\n", trace_json);
    }
  }
  if (prompt_csv) {
    prompt_len = airtllm_parse_u32_csv(prompt_csv, prompt_ids, MAX_PROMPT_TOKS);
  }
  if (prompt_len == 0u) {
    static const uint32_t def_prompt[10] = {
      124894u, 9555u, 437u, 410u, 22897u, 2276u, 5071u, 374u, 13508u, 39u
    };
    memcpy(prompt_ids, def_prompt, sizeof(def_prompt));
    prompt_len = 10u;
  }

  /* Stage 2: Prompt + Autoregressive Decode. */
  uint32_t gen_ids[MAX_GEN_STEPS];
  double   gen_ms[MAX_GEN_STEPS];
  airtllm_topk_entry_t gen_topks[MAX_GEN_STEPS][16];
  size_t   gen_done = 0u;
  size_t   total_mm = 0u;

  if (ok) {
    if (prompt_len > 1u) {
      if (use_prefill) {
        size_t pos_done = 0u;
        size_t pf_total = prompt_len - 1u;
        while (pos_done < pf_total) {
          size_t rem = pf_total - pos_done;
          uint8_t bm = (rem > AIRTLLM_MAX_BATCH_C) ? (uint8_t)AIRTLLM_MAX_BATCH_C : (uint8_t)rem;
          airtllm_run_res_t rpf;
          if (airtllm_run_prefill(hal, &arena, &mcfg, &emb_src,
                                  &prompt_ids[pos_done], bm, (uint32_t)pos_done, 120000u, &rpf) != 0) {
            fprintf(stderr, "[FAIL][lfm25:Prefill] pos=%zu M=%u st=0x%08x err=0x%08x\n",
                    pos_done, bm, rpf.status, rpf.err_detail);
            ok = false;
            break;
          }
          double ms = cyc_to_ms(rpf.perf_cyc, hcfg.clk_hp_mhz, rpf.wall_ms);
          printf("[PREFILL][lfm25] pos=%zu..%zu M=%u %.3f ms (%.2f tok/s)\n",
                 pos_done, pos_done + bm - 1u, bm, ms, (ms > 0.0) ? ((double)bm * 1000.0 / ms) : 0.0);
          pos_done += bm;
        }
      } else {
        for (size_t s = 0u; s + 1u < prompt_len; ++s) {
          uint32_t eff_tok = 0u;
          if (airtllm_prepare_step_embedding(hal, &arena, &emb_src, prompt_ids[s], &eff_tok) != 0) {
            ok = false;
            break;
          }
          airtllm_set_step_csr(hal, eff_tok, (uint32_t)s, (uint32_t)(s + 1u),
                               1u, false, true, false);
          bool audit_this = (s == 0u && verify_pos0);
          uint16_t run_cnt = audit_this
                                 ? (uint16_t)mcfg.desc_count
                                 : ((mcfg.desc_count > 3u) ? (uint16_t)(mcfg.desc_count - 3u)
                                                           : (uint16_t)mcfg.desc_count);
          airtllm_run_res_t rr;
          if (airtllm_hal_run_descs(hal, 0u, run_cnt, 60000u, true, &rr) != 0 || !rr.ok) {
            fprintf(stderr, "[FAIL][lfm25:Prompt] step=%zu st=0x%08x err=0x%08x\n",
                    s, rr.status, rr.err_detail);
            ok = false;
            break;
          }
          if (audit_this) {
            airtllm_topk_audit_t a0;
            int mm0 = airtllm_read_and_audit_topk16(hal, true, has_exp_pos0 ? exp_pos0 : NULL, &a0);
            if (mm0 != 0) {
              total_mm += (size_t)mm0;
              ok = false;
            }
            printf("[POS0][lfm25] tok=%u -> top1=%u (0x%08x) ocm_mm=%zu mm=%d\n",
                   prompt_ids[0], a0.csr_topk[0].id, a0.csr_topk[0].score_u32,
                   a0.ocm_mismatches, mm0);
          }
        }
      }
    }

    uint32_t cur_tok = prompt_ids[prompt_len - 1u];
    for (uint32_t g = 0u; ok && g < gen_tokens; ++g) {
      uint32_t pos = (uint32_t)(prompt_len - 1u) + g;
      uint32_t eff_tok = 0u;
      if (airtllm_prepare_step_embedding(hal, &arena, &emb_src, cur_tok, &eff_tok) != 0) {
        ok = false;
        break;
      }
      airtllm_set_step_csr(hal, eff_tok, pos, pos + 1u, 1u, false, true, false);
      airtllm_run_res_t rr;
      if (airtllm_hal_run_descs(hal, 0u, (uint16_t)mcfg.desc_count, 60000u, true, &rr) != 0 || !rr.ok) {
        fprintf(stderr, "[FAIL][lfm25:Gen] step=%u pos=%u st=0x%08x err=0x%08x\n",
                g, pos, rr.status, rr.err_detail);
        ok = false;
        break;
      }

      const airtllm_topk_entry_t *gold = (exp_gen && g < n_exp_gen) ? exp_gen[g] : NULL;
      airtllm_topk_audit_t audit;
      int mm = airtllm_read_and_audit_topk16(hal, true, gold, &audit);
      if (mm != 0) {
        total_mm += (size_t)mm;
        ok = false;
      }

      double ms = cyc_to_ms(rr.perf_cyc, hcfg.clk_hp_mhz, rr.wall_ms);
      uint32_t out_tok = audit.csr_topk[0].id;
      gen_ids[gen_done] = out_tok;
      gen_ms[gen_done]  = ms;
      memcpy(gen_topks[gen_done], audit.csr_topk, sizeof(audit.csr_topk));
      gen_done++;

      printf("[GEN][lfm25] step=%u pos=%u in=%u -> out=%u (0x%08x) %.3f ms (%.2f tok/s) "
             "ocm_mm=%zu dbell=0x%08x mm=%d\n",
             g, pos, cur_tok, out_tok, audit.csr_topk[0].score_u32,
             ms, (ms > 0.0) ? (1000.0 / ms) : 0.0,
             audit.ocm_mismatches, audit.ocm_doorbell, mm);
      cur_tok = out_tok;
    }

    if (gen_done > 0u) {
      printf("[GEN_IDS]");
      for (size_t i = 0u; i < gen_done; ++i) printf(" %u", gen_ids[i]);
      printf("\n");
    }
  }

  /* Optional --bench-pos CSV. */
  if (ok && bpos_csv) {
    uint32_t bpos[MAX_BENCH_ITEMS];
    size_t nb = airtllm_parse_u32_csv(bpos_csv, bpos, MAX_BENCH_ITEMS);
    for (size_t i = 0u; i < nb; ++i) {
      if (reset_sc_aux_hw(hal, &arena, &mcfg, &sc, true) != 0) {
        ok = false;
        break;
      }
      uint32_t eff_tok = 0u;
      if (airtllm_prepare_step_embedding(hal, &arena, &emb_src, prompt_ids[prompt_len - 1u], &eff_tok) != 0) {
        ok = false;
        break;
      }
      airtllm_set_step_csr(hal, eff_tok, bpos[i], bpos[i] + 1u, 1u, false, true, false);
      airtllm_run_res_t rr;
      if (airtllm_hal_run_descs(hal, 0u, (uint16_t)mcfg.desc_count, 120000u, true, &rr) != 0 || !rr.ok) {
        fprintf(stderr, "[FAIL][lfm25:BenchPos] pos=%u st=0x%08x\n", bpos[i], rr.status);
        ok = false;
        break;
      }
      double ms = cyc_to_ms(rr.perf_cyc, hcfg.clk_hp_mhz, rr.wall_ms);
      printf("[PERF][lfm25:DECODE_POS%u] %.3f ms -> %.2f tok/s (cyc=%" PRIu64 " wall=%.3f ms)\n",
             bpos[i], ms, (ms > 0.0) ? (1000.0 / ms) : 0.0, rr.perf_cyc, rr.wall_ms);
    }
  }

  /* Optional --bench-prefill CSV. */
  if (ok && bpf_csv) {
    uint32_t bpfs[MAX_BENCH_ITEMS];
    size_t nb = airtllm_parse_u32_csv(bpf_csv, bpfs, MAX_BENCH_ITEMS);
    for (size_t i = 0u; i < nb; ++i) {
      uint8_t bm = (bpfs[i] > AIRTLLM_MAX_BATCH_C) ? (uint8_t)AIRTLLM_MAX_BATCH_C : (uint8_t)bpfs[i];
      if (bm == 0u) continue;
      if (reset_sc_aux_hw(hal, &arena, &mcfg, &sc, true) != 0) {
        ok = false;
        break;
      }
      uint32_t batch_toks[AIRTLLM_MAX_BATCH_C];
      for (uint8_t r = 0u; r < bm; ++r) batch_toks[r] = prompt_ids[r % prompt_len];
      airtllm_run_res_t rpf;
      if (airtllm_run_prefill(hal, &arena, &mcfg, &emb_src, batch_toks, bm, 0u, 180000u, &rpf) != 0) {
        fprintf(stderr, "[FAIL][lfm25:BenchPrefill] M=%u st=0x%08x err=0x%08x\n", bm, rpf.status, rpf.err_detail);
        ok = false;
        break;
      }
      double ms = cyc_to_ms(rpf.perf_cyc, hcfg.clk_hp_mhz, rpf.wall_ms);
      printf("[PERF][lfm25:PREFILL_M%u] %.3f ms -> %.2f tok/s (%.3f ms/tok, cyc=%" PRIu64 " wall=%.3f ms)\n",
             bm, ms, (ms > 0.0) ? ((double)bm * 1000.0 / ms) : 0.0, ms / (double)bm,
             rpf.perf_cyc, rpf.wall_ms);
    }
  }

  /* Optional --breakdown (desc[0], Layers 0/2/3, Final NQ + LM_HEAD + OCM_FLUSH). */
  if (ok && do_breakdown) {
    uint32_t eff_tok = 0u;
    (void)airtllm_prepare_step_embedding(hal, &arena, &emb_src, prompt_ids[prompt_len - 1u], &eff_tok);
    airtllm_set_step_csr(hal, eff_tok, 14u, 15u, 1u, false, true, false);
    printf("--- [BREAKDOWN][lfm25] pos=14 ---\n");
    for (uint16_t idx = 0u; idx < (uint16_t)mcfg.desc_count; ++idx) {
      uint32_t w0 = mcfg.desc_words[idx * 8u];
      uint8_t  op = (uint8_t)(w0 & 0x1Fu);
      uint8_t lay = (uint8_t)((w0 >> 24) & 0x3Fu);
      bool want = (idx == 0u) || (lay == 0u) || (lay == 2u) || (lay == 3u) ||
                  (mcfg.desc_count >= 3u && idx >= mcfg.desc_count - 3u);
      if (!want) continue;
      airtllm_run_res_t rr;
      if (airtllm_hal_run_descs(hal, idx, 1u, 30000u, true, &rr) != 0 || !rr.ok) {
        fprintf(stderr, "[FAIL][lfm25:Breakdown] D%03u st=0x%08x\n", idx, rr.status);
        ok = false;
        break;
      }
      double ms = cyc_to_ms(rr.perf_cyc, hcfg.clk_hp_mhz, rr.wall_ms);
      printf("  [D%03u L%02u %-10s] %.3f ms (cyc=%" PRIu64 " dsp=%u dma=%u ch2w=%u nq=%u)\n",
             idx, lay, airtllm_opcode_name(op), ms, rr.perf_cyc,
             rr.perf_dsp_act, rr.perf_dma_stall, rr.perf_ch2_wait, rr.perf_nq_cyc);
    }
  }

  /* Optional --dump-json. */
  if (dump_json && gen_done > 0u) {
    FILE *jf = fopen(dump_json, "w");
    if (jf) {
      fprintf(jf, "{\n  \"model\": \"%s\",\n  \"gen_ids\": [", mcfg.model_name);
      for (size_t i = 0u; i < gen_done; ++i) fprintf(jf, "%s%u", i ? ", " : "", gen_ids[i]);
      fprintf(jf, "],\n  \"steps\": [\n");
      for (size_t s = 0u; s < gen_done; ++s) {
        fprintf(jf, "    {\"step\": %zu, \"out_id\": %u, \"ms\": %.4f, \"global_topk\": [",
                s, gen_ids[s], gen_ms[s]);
        for (int k = 0; k < 16; ++k) {
          fprintf(jf, "%s[%u, %u]", k ? ", " : "", gen_topks[s][k].id, gen_topks[s][k].score_u32);
        }
        fprintf(jf, "]}%s\n", (s + 1u < gen_done) ? "," : "");
      }
      fprintf(jf, "  ]\n}\n");
      fclose(jf);
    } else {
      fprintf(stderr, "[WARN][lfm25] Cannot write --dump-json %s\n", dump_json);
    }
  }

  free(exp_gen);
  airtllm_hal_close(hal);
  airtllm_emb_src_close(&emb_src);
  free(sc.ch0);
  free(sc.ch1);
  free(sc.ch2_ma);
  free(desc_raw);
  free(man_json);

  printf("[%s][airtllm_run_lfm25] total_mm=%zu\n", (ok && total_mm == 0u) ? "PASS" : "FAIL", total_mm);
  return (ok && total_mm == 0u) ? 0 : 1;
}
