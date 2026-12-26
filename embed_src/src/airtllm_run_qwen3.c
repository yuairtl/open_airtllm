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

static void print_usage(const char *argv0) {
  printf("Usage: %s --pack-dir DIR [options]\n"
         "  --mock                Offline software-mock HAL\n"
         "  --pack-dir DIR        Packed Qwen3-0.6B directory (required)\n"
         "  --model-dir DIR       HF model directory (model.safetensors or embed_tokens_bf16.bin)\n"
         "  --trace-json FILE     Optional golden trace_summary.json for 0-ULP audit\n"
         "  --ddr-base HEX        PS-DDR4 arena base (default 0x0800000000)\n"
         "  --ddr-size HEX        PS-DDR4 arena size (default 0x180000000 = 6 GiB)\n"
         "  --emb-on-demand       Force single-row on-demand embedding streaming\n"
         "  --max-ctx N           Max context length (default 8192; 65536 selects 64k files if present)\n"
         "  --prompt-ids CSV      Comma-separated prompt token IDs (default 785,6722,315,9625,374)\n"
         "  --prefill             Use hardware batch prefill on prompt[0..len-2]\n"
         "  --gen-tokens N        Autoregressive tokens to generate (default 1)\n"
         "  --bench-pos CSV       Benchmark decode positions (e.g. 14,272,4096)\n"
         "  --bench-prefill CSV   Benchmark prefill batch sizes (e.g. 16,32)\n"
         "  --breakdown           Run Layer-0 + Final NQ + LM_HEAD + OCM_FLUSH breakdown\n"
         "  --dump-json FILE      Write generated tokens & TopK-16 JSON report\n"
         "  --skip-boot           Skip Scheme-A CH0/CH1 MIG weight boot (already loaded)\n"
         "  --preloaded-ddr       Weights/gammas/boot already resident in PS-DDR4 (e.g. JTAG dow)\n"
         "  --boot-ddr-off HEX    Preloaded boot_ch01 offset rel ddr_base (default 0x46000000)\n"
         "  --gamma-ddr-off HEX   Preloaded gamma_hub offset rel ddr_base (default 0x30000000)\n"
         "  --qkn-ddr-off HEX     Preloaded qkn_gamma offset rel ddr_base (default 0x30100000)\n"
         "  --emb-ddr-off HEX     Preloaded emb_table offset rel ddr_base (default 0x31000000)\n"
         "  --sparse-emb FILE     Load sparse (u32 cnt, [u32 tid, row_bytes]...) into emb_table\n"
         "  --fix-afifs           Fix AFI_FS HP0..3 width to 128-bit if needed\n"
         "  --clk-hp MHZ          clk_hp frequency in MHz (default 225.0)\n"
         "  --udmabuf PATH        Optional /dev/udmabufN device\n"
         "  --verbose             Verbose arena & HAL prints\n",
         argv0);
}

int main(int argc, char **argv) {
  bool use_mock        = false;
  bool force_ondemand  = false;
  bool use_prefill     = false;
  bool do_breakdown    = false;
  bool skip_boot       = false;
  bool preloaded_ddr   = false;
  uint64_t boot_ddr_off  = 0x46000000ull;
  uint64_t gamma_ddr_off = 0x30000000ull;
  uint64_t qkn_ddr_off   = 0x30100000ull;
  uint64_t emb_ddr_off   = 0x31000000ull;
  const char *sparse_emb = NULL;
  const char *pack_dir   = NULL;
  const char *model_dir  = NULL;
  const char *trace_json = NULL;
  const char *dump_json  = NULL;
  const char *prompt_csv = NULL;
  const char *bpos_csv   = NULL;
  const char *bpf_csv    = NULL;
  uint32_t max_ctx_arg   = 0u;
  uint32_t gen_tokens    = 1u;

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
    } else if (strcmp(argv[i], "--preloaded-ddr") == 0) {
      preloaded_ddr = true;
    } else if (strcmp(argv[i], "--boot-ddr-off") == 0 && i + 1 < argc) {
      boot_ddr_off = strtoull(argv[++i], NULL, 0);
    } else if (strcmp(argv[i], "--gamma-ddr-off") == 0 && i + 1 < argc) {
      gamma_ddr_off = strtoull(argv[++i], NULL, 0);
    } else if (strcmp(argv[i], "--qkn-ddr-off") == 0 && i + 1 < argc) {
      qkn_ddr_off = strtoull(argv[++i], NULL, 0);
    } else if (strcmp(argv[i], "--emb-ddr-off") == 0 && i + 1 < argc) {
      emb_ddr_off = strtoull(argv[++i], NULL, 0);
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
      fprintf(stderr, "[ERROR][qwen3] Unknown argument: %s\n", argv[i]);
      print_usage(argv[0]);
      return 2;
    }
  }

  if (!pack_dir) {
    fprintf(stderr, "[ERROR][qwen3] --pack-dir is required\n");
    print_usage(argv[0]);
    return 2;
  }
  if (gen_tokens > MAX_GEN_STEPS) gen_tokens = MAX_GEN_STEPS;

  /* Locate pack_manifest*.json and desc_table*.bin (supports optional 64k long-ctx). */
  char man_path[1024], desc_path[1024];
  if (max_ctx_arg > 8192u) {
    snprintf(man_path, sizeof(man_path), "%s/pack_manifest_64k.json", pack_dir);
    snprintf(desc_path, sizeof(desc_path), "%s/desc_table_64k.bin", pack_dir);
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
    fprintf(stderr, "[ERROR][qwen3] Cannot read %s\n", man_path);
    return 1;
  }

  airtllm_model_cfg_t mcfg;
  memset(&mcfg, 0, sizeof(mcfg));
  if (!airtllm_json_get_str(man_json, "model", mcfg.model_name, sizeof(mcfg.model_name))) {
    snprintf(mcfg.model_name, sizeof(mcfg.model_name), "Qwen3-0.6B");
  }

  uint64_t u64_val = 0u;
  mcfg.n_layers    = airtllm_json_get_u64(man_json, "n_layers", &u64_val) ? (uint32_t)u64_val : 28u;
  mcfg.hidden_size = airtllm_json_get_u64(man_json, "hidden_size", &u64_val) ? (uint32_t)u64_val : 1024u;
  mcfg.head_dim    = airtllm_json_get_u64(man_json, "head_dim", &u64_val) ? (uint32_t)u64_val : 128u;
  mcfg.vocab_size  = airtllm_json_get_u64(man_json, "vocab_size", &u64_val) ? (uint32_t)u64_val : 151936u;
  mcfg.max_ctx     = airtllm_json_get_u64(man_json, "max_ctx", &u64_val) ? (uint32_t)u64_val : 8192u;
  if (max_ctx_arg > 0u) mcfg.max_ctx = max_ctx_arg;
  if (!airtllm_json_get_hex_u32(man_json, "rms_eps_fp32_hex", &mcfg.rms_eps_u32)) {
    mcfg.rms_eps_u32 = AIRTLLM_FP32_RMS_EPS_QWEN3;
  }
  uint32_t lmh_n = (uint32_t)airtllm_json_get_u32_array(man_json, "lmh_splits", mcfg.lmh_splits, 3u);
  if (lmh_n < 3u) {
    mcfg.lmh_splits[0] = 56960u;
    mcfg.lmh_splits[1] = 56960u;
    mcfg.lmh_splits[2] = 38016u;
  }
  uint64_t kv_stride = 0u;
  if (airtllm_json_get_u64(man_json, "kv_head_stride_beats", &kv_stride) && mcfg.max_ctx > 8192u) {
    mcfg.kv_head_stride_beats = (uint32_t)kv_stride;
  }
  mcfg.is_lfm25 = false;

  char mode_str[64];
  if (airtllm_json_get_str(man_json, "mode", mode_str, sizeof(mode_str)) &&
      strstr(mode_str, "nvfp4_lmh") != NULL) {
    mcfg.use_nvfp4_lmh = true;
  }

  uint64_t kv_base_64k = 0x2000u, kv_end_64k = 0x3000u;
  (void)airtllm_json_get_u64(man_json, "kv_base_64k_start", &kv_base_64k);
  (void)airtllm_json_get_u64(man_json, "kv_end_64k", &kv_end_64k);

  uint64_t boot_lin_beats = 0u;
  (void)airtllm_json_get_u64(man_json, "boot_linear_beats", &boot_lin_beats);

  char ch2_path[1024], gam_path[1024], qkn_path[1024], boot_ma_path[1024];
  char ch0_path[1024], ch1_path[1024];
  snprintf(ch2_path,     sizeof(ch2_path),     "%s/ch2_modea.bin", pack_dir);
  snprintf(gam_path,     sizeof(gam_path),     "%s/gamma_hub_bf16.bin", pack_dir);
  snprintf(qkn_path,     sizeof(qkn_path),     "%s/qkn_gamma_bf16.bin", pack_dir);
  snprintf(boot_ma_path, sizeof(boot_ma_path), "%s/boot_ch01_interleaved.bin", pack_dir);
  snprintf(ch0_path,     sizeof(ch0_path),     "%s/ch0_linear.bin", pack_dir);
  snprintf(ch1_path,     sizeof(ch1_path),     "%s/ch1_linear.bin", pack_dir);

  uint64_t ch2_bytes = 0u, gam_bytes = 0u, qkn_bytes = 0u, ch0_bytes = 0u, ch1_bytes = 0u;
  bool has_ch2  = file_exists(ch2_path, &ch2_bytes);
  bool has_gam  = file_exists(gam_path, &gam_bytes);
  bool has_qkn  = file_exists(qkn_path, &qkn_bytes);
  bool has_boot = file_exists(boot_ma_path, NULL);
  bool has_ch01 = file_exists(ch0_path, &ch0_bytes) && file_exists(ch1_path, &ch1_bytes);
  if (preloaded_ddr) {
    if (!has_ch2) (void)airtllm_json_get_u64(man_json, "ch2_modea_bytes", &ch2_bytes);
    if (!has_gam) (void)airtllm_json_get_u64(man_json, "gamma_hub_bytes", &gam_bytes);
    if (!has_qkn) (void)airtllm_json_get_u64(man_json, "qkn_gamma_bytes", &qkn_bytes);
  }

  size_t desc_bytes_sz = 0u;
  uint8_t *desc_raw = airtllm_read_bin_file(desc_path, &desc_bytes_sz);
  if (!desc_raw || desc_bytes_sz < 32u || (desc_bytes_sz % 32u) != 0u) {
    fprintf(stderr, "[ERROR][qwen3] Invalid desc_table: %s\n", desc_path);
    free(desc_raw);
    free(man_json);
    return 1;
  }
  mcfg.desc_count = (uint32_t)(desc_bytes_sz / 32u);
  mcfg.desc_words = (uint32_t *)desc_raw;

  /* Open embedding source (embed_tokens_bf16.bin or model.safetensors) unless --preloaded-ddr. */
  airtllm_emb_src_t emb_src;
  memset(&emb_src, 0, sizeof(emb_src));
  emb_src.fd = -1;
  size_t row_bytes = (size_t)mcfg.hidden_size * 2u;
  if (!preloaded_ddr) {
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
      fprintf(stderr, "[ERROR][qwen3] Cannot open embeddings from --model-dir or --pack-dir\n");
      free(desc_raw);
      free(man_json);
      return 1;
    }
  }

  /* Plan non-overlapping PS-DDR4 arena (or bind explicit --preloaded-ddr offsets). */
  airtllm_arena_t arena;
  memset(&arena, 0, sizeof(arena));
  if (preloaded_ddr) {
    uint64_t emb_full_sz = (uint64_t)mcfg.vocab_size * (uint64_t)row_bytes;
    uint64_t boot_sz = (boot_lin_beats > 0u) ? airtllm_modea_padded_bytes((size_t)boot_lin_beats) : 0u;
    arena.ddr_base          = hcfg.ddr_phys_base;
    arena.ddr_size          = hcfg.ddr_size_bytes;
    arena.ch2_wgt_base      = hcfg.ddr_phys_base;
    arena.ch2_wgt_bytes     = ch2_bytes;
    arena.kv_base           = hcfg.ddr_phys_base + (kv_base_64k << 16);
    arena.kv_end            = hcfg.ddr_phys_base + (kv_end_64k << 16);
    arena.gamma_hub_base    = hcfg.ddr_phys_base + gamma_ddr_off;
    arena.gamma_hub_bytes   = gam_bytes;
    arena.qkn_gamma_base    = hcfg.ddr_phys_base + qkn_ddr_off;
    arena.qkn_gamma_bytes   = qkn_bytes;
    arena.prefill_emb_base  = hcfg.ddr_phys_base + qkn_ddr_off + 0x00100000ull;
    arena.prefill_emb_bytes = (uint64_t)AIRTLLM_MAX_BATCH_C * (uint64_t)row_bytes;
    arena.emb_table_base    = hcfg.ddr_phys_base + emb_ddr_off;
    arena.emb_table_bytes   = emb_full_sz;
    arena.boot_stage_base   = hcfg.ddr_phys_base + boot_ddr_off;
    arena.boot_stage_bytes  = boot_sz;
    arena.emb_on_demand     = false;
    uint64_t end1 = arena.emb_table_base + arena.emb_table_bytes;
    uint64_t end2 = arena.boot_stage_base + arena.boot_stage_bytes;
    arena.high_water_end    = (end1 > end2) ? end1 : end2;
    if (arena.high_water_end > arena.ddr_base + arena.ddr_size) {
      fprintf(stderr, "[ERROR][qwen3] Preloaded arena end 0x%" PRIx64 " exceeds ddr_size\n",
              arena.high_water_end - arena.ddr_base);
      free(desc_raw);
      free(man_json);
      return 1;
    }
  } else {
    airtllm_arena_req_t areq;
    memset(&areq, 0, sizeof(areq));
    areq.ddr_base            = hcfg.ddr_phys_base;
    areq.ddr_size            = hcfg.ddr_size_bytes;
    areq.ch2_wgt_bytes       = has_ch2 ? ch2_bytes : 0u;
    areq.kv_rel_start        = kv_base_64k << 16;
    areq.kv_rel_end          = kv_end_64k << 16;
    areq.gamma_hub_bytes     = has_gam ? gam_bytes : 0u;
    areq.qkn_gamma_bytes     = has_qkn ? qkn_bytes : 0u;
    areq.boot_stage_bytes    = 16ull * 1024ull * 1024ull;
    areq.hidden_row_bytes    = (uint64_t)row_bytes;
    areq.emb_full_bytes      = emb_src.total_bytes;
    areq.force_emb_on_demand = force_ondemand;

    if (airtllm_arena_plan(&areq, &arena) != 0) {
      fprintf(stderr, "[ERROR][qwen3] Arena plan failed for ddr_size=0x%" PRIx64 "\n", hcfg.ddr_size_bytes);
      airtllm_emb_src_close(&emb_src);
      free(desc_raw);
      free(man_json);
      return 1;
    }
  }

  printf("====================================================================\n");
  printf("  airtllm_v3 %s Runner (%s) | %uL H=%u V=%u max_ctx=%u\n",
         mcfg.model_name, use_mock ? "MOCK" : "LINUX-HW",
         mcfg.n_layers, mcfg.hidden_size, mcfg.vocab_size, mcfg.max_ctx);
  printf("====================================================================\n");
  airtllm_arena_print(&arena);

  airtllm_hal_t *hal = use_mock ? airtllm_hal_mock_open(&hcfg) : airtllm_hal_linux_open(&hcfg);
  if (!hal) {
    fprintf(stderr, "[FAIL][qwen3] Failed to open HAL\n");
    airtllm_emb_src_close(&emb_src);
    free(desc_raw);
    free(man_json);
    return 1;
  }

  bool ok = true;
  airtllm_preflight_t pf;
  if (airtllm_hal_preflight(hal, &pf) != 0 || !pf.all_ok) {
    airtllm_hal_print_preflight(&pf);
    fprintf(stderr, "[FAIL][qwen3] Preflight failed\n");
    ok = false;
  } else if (hcfg.verbose) {
    airtllm_hal_print_preflight(&pf);
  }

  /* Program static CSRs and load PS-DDR4 static regions. */
  if (ok) {
    airtllm_program_static_csrs(hal, &arena, &mcfg, 200000000u);
    if (!preloaded_ddr) {
      if (has_ch2 && airtllm_load_file_to_ddr(hal, arena.ch2_wgt_base, ch2_path, 0u, ch2_bytes) != 0) {
        fprintf(stderr, "[FAIL][qwen3] Failed loading %s\n", ch2_path);
        ok = false;
      }
      if (ok && has_gam && airtllm_load_file_to_ddr(hal, arena.gamma_hub_base, gam_path, 0u, gam_bytes) != 0) {
        fprintf(stderr, "[FAIL][qwen3] Failed loading %s\n", gam_path);
        ok = false;
      }
      if (ok && has_qkn && airtllm_load_file_to_ddr(hal, arena.qkn_gamma_base, qkn_path, 0u, qkn_bytes) != 0) {
        fprintf(stderr, "[FAIL][qwen3] Failed loading %s\n", qkn_path);
        ok = false;
      }
      if (ok && !arena.emb_on_demand) {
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
    } else if (sparse_emb) {
      size_t sp_sz = 0u;
      uint8_t *sp = airtllm_read_bin_file(sparse_emb, &sp_sz);
      if (!sp || sp_sz < 4u) {
        fprintf(stderr, "[FAIL][qwen3] Cannot read sparse_emb=%s\n", sparse_emb);
        free(sp);
        ok = false;
      } else {
        uint32_t cnt = 0u;
        memcpy(&cnt, sp, 4u);
        size_t stride = 4u + row_bytes;
        if (4u + (size_t)cnt * stride > sp_sz) {
          fprintf(stderr, "[FAIL][qwen3] Truncated sparse_emb=%s\n", sparse_emb);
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
          if (ok) printf("[LOAD][qwen3] Loaded %u sparse BF16 embedding rows into 0x%" PRIx64 "\n",
                         cnt, arena.emb_table_base);
        }
        free(sp);
      }
    }
  }

  /* Stage 1: Scheme-A CH0/CH1 Cold Boot + Hardware Gamma Load. */
  if (ok && !skip_boot) {
    if (preloaded_ddr && boot_lin_beats > 0u) {
      airtllm_desc256_t bd;
      memset(&bd, 0, sizeof(bd));
      bd.opcode         = (uint8_t)AIRTLLM_OP_BOOT_WGT_LOAD;
      bd.ch_mask        = 0x3u;
      bd.flag_last_desc = true;
      bd.base_ch0_beat  = 0u;
      bd.base_ch1_beat  = 0u;
      bd.base_ch2_beat  = (uint32_t)((arena.boot_stage_base - arena.ddr_base) >> 6);
      bd.aux_word_lo    = (uint32_t)boot_lin_beats;
      bd.aux_word_hi    = 0x0003u;
      uint32_t bw[8];
      airtllm_desc_pack(&bd, bw);
      airtllm_run_res_t brr;
      if (airtllm_hal_write_descs(hal, bw, 1u, 0u) != 0 ||
          airtllm_hal_run_descs(hal, 0u, 1u, 30000u, true, &brr) != 0 || !brr.ok) {
        fprintf(stderr, "[FAIL][qwen3] Preloaded Scheme-A HW Boot failed st=0x%08x err=0x%08x\n",
                brr.status, brr.err_detail);
        ok = false;
      } else {
        double hw_ms = cyc_to_ms(brr.perf_cyc, hcfg.clk_hp_mhz, brr.wall_ms);
        double bytes = (double)boot_lin_beats * 64.0;
        double hw_gbps = (hw_ms > 0.0) ? (bytes / (hw_ms * 1e6)) : 0.0;
        double wall_gbps = (brr.wall_ms > 0.0) ? (bytes / (brr.wall_ms * 1e6)) : 0.0;
        printf("[BOOT][qwen3] FULL HW Scheme-A Cold Boot (%.2f MB): hw=%.3f ms (%.2f GB/s, cyc=%" PRIu64 ") "
               "wall=%.3f ms (%.2f GB/s)\n",
               bytes / 1e6, hw_ms, hw_gbps, brr.perf_cyc, brr.wall_ms, wall_gbps);
      }
    } else {
      double gbps = 0.0, sec = 0.0;
      int brc = 0;
      if (has_boot && boot_lin_beats > 0u) {
        brc = airtllm_boot_stream_interleaved_file(hal, &arena, boot_ma_path,
                                                   boot_lin_beats, 0u, 30000u, &gbps, &sec);
      } else if (has_ch01) {
        brc = airtllm_boot_stream_ch01_files(hal, &arena, ch0_path, ch1_path,
                                             ch0_bytes, ch1_bytes, 0u, 30000u, &gbps, &sec);
      }
      if (brc != 0) {
        fprintf(stderr, "[FAIL][qwen3] Scheme-A CH0/CH1 boot failed\n");
        ok = false;
      } else if ((has_boot && boot_lin_beats > 0u) || has_ch01) {
        printf("[BOOT][qwen3] Scheme-A CH0+CH1 streamed in %.3f s (%.2f GB/s)\n", sec, gbps);
      }
    }
  }

  if (ok) {
    airtllm_run_res_t gam_rr;
    if (airtllm_load_gammas_hw(hal, &arena, mcfg.hidden_size, mcfg.head_dim, 10000u, &gam_rr) != 0) {
      fprintf(stderr, "[FAIL][qwen3] Gamma load failed st=0x%08x err=0x%08x\n",
              gam_rr.status, gam_rr.err_detail);
      ok = false;
    }
  }

  /* Load full inference descriptor program into DESC_RAM. */
  if (ok && airtllm_hal_write_descs(hal, mcfg.desc_words, mcfg.desc_count, 0u) != 0) {
    fprintf(stderr, "[FAIL][qwen3] Failed writing %u descriptors\n", mcfg.desc_count);
    ok = false;
  }

  /* Parse prompt IDs & optional golden trace. */
  uint32_t prompt_ids[MAX_PROMPT_TOKS];
  size_t prompt_len = 0u;
  if (prompt_csv) {
    prompt_len = airtllm_parse_u32_csv(prompt_csv, prompt_ids, MAX_PROMPT_TOKS);
  } else {
    static const uint32_t def_prompt[5] = {785u, 6722u, 315u, 9625u, 374u};
    memcpy(prompt_ids, def_prompt, sizeof(def_prompt));
    prompt_len = 5u;
  }
  if (prompt_len == 0u) {
    fprintf(stderr, "[ERROR][qwen3] Empty prompt_ids\n");
    ok = false;
  }

  airtllm_topk_entry_t (*exp_steps)[16] = NULL;
  size_t n_exp_steps = 0u;
  if (trace_json) {
    char *tr = airtllm_read_text_file(trace_json, NULL);
    if (tr) {
      exp_steps = (airtllm_topk_entry_t (*)[16])calloc(MAX_GEN_STEPS, sizeof(*exp_steps));
      if (exp_steps) {
        n_exp_steps = airtllm_json_parse_all_global_topks(tr, NULL, exp_steps, MAX_GEN_STEPS);
        printf("[TRACE][qwen3] Loaded %zu golden TopK-16 steps from %s\n", n_exp_steps, trace_json);
      }
      free(tr);
    } else {
      fprintf(stderr, "[WARN][qwen3] Cannot open trace_json=%s (continuing without golden)\n", trace_json);
    }
  }

  /* Stage 2: Prompt KV Fill (Prefill or Token-by-Token) + Autoregressive Decode. */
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
                                  &prompt_ids[pos_done], bm, (uint32_t)pos_done, 60000u, &rpf) != 0) {
            fprintf(stderr, "[FAIL][qwen3:Prefill] pos=%zu M=%u st=0x%08x err=0x%08x\n",
                    pos_done, bm, rpf.status, rpf.err_detail);
            ok = false;
            break;
          }
          double ms = cyc_to_ms(rpf.perf_cyc, hcfg.clk_hp_mhz, rpf.wall_ms);
          printf("[PREFILL][qwen3] pos=%zu..%zu M=%u %.3f ms (%.2f tok/s)\n",
                 pos_done, pos_done + bm - 1u, bm, ms, (ms > 0.0) ? ((double)bm * 1000.0 / ms) : 0.0);
          pos_done += bm;
        }
      } else {
        uint16_t kv_cnt = (mcfg.desc_count > 3u) ? (uint16_t)(mcfg.desc_count - 3u) : (uint16_t)mcfg.desc_count;
        for (size_t s = 0u; s + 1u < prompt_len; ++s) {
          uint32_t eff_tok = 0u;
          if (airtllm_prepare_step_embedding(hal, &arena, &emb_src, prompt_ids[s], &eff_tok) != 0) {
            ok = false;
            break;
          }
          airtllm_set_step_csr(hal, eff_tok, (uint32_t)s, (uint32_t)(s + 1u),
                               1u, false, false, mcfg.use_nvfp4_lmh);
          airtllm_run_res_t rr;
          if (airtllm_hal_run_descs(hal, 0u, kv_cnt, 30000u, true, &rr) != 0 || !rr.ok) {
            fprintf(stderr, "[FAIL][qwen3:Prompt] step=%zu st=0x%08x err=0x%08x\n",
                    s, rr.status, rr.err_detail);
            ok = false;
            break;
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
      airtllm_set_step_csr(hal, eff_tok, pos, pos + 1u, 1u, false, false, mcfg.use_nvfp4_lmh);
      airtllm_run_res_t rr;
      if (airtllm_hal_run_descs(hal, 0u, (uint16_t)mcfg.desc_count, 30000u, true, &rr) != 0 || !rr.ok) {
        fprintf(stderr, "[FAIL][qwen3:Gen] step=%u pos=%u st=0x%08x err=0x%08x\n",
                g, pos, rr.status, rr.err_detail);
        ok = false;
        break;
      }

      const airtllm_topk_entry_t *gold = (exp_steps && g < n_exp_steps) ? exp_steps[g] : NULL;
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

      printf("[GEN][qwen3] step=%u pos=%u in=%u -> out=%u (0x%08x) %.3f ms (%.2f tok/s) "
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
      uint32_t eff_tok = 0u;
      if (airtllm_prepare_step_embedding(hal, &arena, &emb_src, prompt_ids[prompt_len - 1u], &eff_tok) != 0) {
        ok = false;
        break;
      }
      airtllm_set_step_csr(hal, eff_tok, bpos[i], bpos[i] + 1u, 1u, false, false, mcfg.use_nvfp4_lmh);
      airtllm_run_res_t rr;
      if (airtllm_hal_run_descs(hal, 0u, (uint16_t)mcfg.desc_count, 60000u, true, &rr) != 0 || !rr.ok) {
        fprintf(stderr, "[FAIL][qwen3:BenchPos] pos=%u st=0x%08x\n", bpos[i], rr.status);
        ok = false;
        break;
      }
      double ms = cyc_to_ms(rr.perf_cyc, hcfg.clk_hp_mhz, rr.wall_ms);
      printf("[PERF][qwen3:DECODE_POS%u] %.3f ms -> %.2f tok/s (cyc=%" PRIu64 " wall=%.3f ms)\n",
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
      uint32_t batch_toks[AIRTLLM_MAX_BATCH_C];
      for (uint8_t r = 0u; r < bm; ++r) batch_toks[r] = prompt_ids[r % prompt_len];
      airtllm_run_res_t rpf;
      if (airtllm_run_prefill(hal, &arena, &mcfg, &emb_src, batch_toks, bm, 0u, 120000u, &rpf) != 0) {
        fprintf(stderr, "[FAIL][qwen3:BenchPrefill] M=%u st=0x%08x\n", bm, rpf.status);
        ok = false;
        break;
      }
      double ms = cyc_to_ms(rpf.perf_cyc, hcfg.clk_hp_mhz, rpf.wall_ms);
      printf("[PERF][qwen3:PREFILL_M%u] %.3f ms -> %.2f tok/s (%.3f ms/tok)\n",
             bm, ms, (ms > 0.0) ? ((double)bm * 1000.0 / ms) : 0.0, ms / (double)bm);
    }
  }

  /* Optional --breakdown (Layer-0 6 descriptors + Final NQ + LM_HEAD + OCM_FLUSH). */
  if (ok && do_breakdown) {
    uint32_t eff_tok = 0u;
    (void)airtllm_prepare_step_embedding(hal, &arena, &emb_src, prompt_ids[prompt_len - 1u], &eff_tok);
    airtllm_set_step_csr(hal, eff_tok, 14u, 15u, 1u, false, false, mcfg.use_nvfp4_lmh);
    printf("--- [BREAKDOWN][qwen3] pos=14 ---\n");
    for (uint16_t idx = 0u; idx < (uint16_t)mcfg.desc_count; ++idx) {
      bool want = (idx < 6u) || (mcfg.desc_count >= 3u && idx >= mcfg.desc_count - 3u);
      if (!want) continue;
      uint8_t op = (uint8_t)(mcfg.desc_words[idx * 8u] & 0x1Fu);
      airtllm_run_res_t rr;
      if (airtllm_hal_run_descs(hal, idx, 1u, 30000u, true, &rr) != 0 || !rr.ok) {
        fprintf(stderr, "[FAIL][qwen3:Breakdown] D%03u st=0x%08x\n", idx, rr.status);
        ok = false;
        break;
      }
      double ms = cyc_to_ms(rr.perf_cyc, hcfg.clk_hp_mhz, rr.wall_ms);
      printf("  [D%03u %-10s] %.3f ms (cyc=%" PRIu64 " dsp=%u dma=%u ch2w=%u nq=%u)\n",
             idx, airtllm_opcode_name(op), ms, rr.perf_cyc,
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
      fprintf(stderr, "[WARN][qwen3] Cannot write --dump-json %s\n", dump_json);
    }
  }

  free(exp_steps);
  airtllm_hal_close(hal);
  airtllm_emb_src_close(&emb_src);
  free(desc_raw);
  free(man_json);

  printf("[%s][airtllm_run_qwen3] total_mm=%zu\n", (ok && total_mm == 0u) ? "PASS" : "FAIL", total_mm);
  return (ok && total_mm == 0u) ? 0 : 1;
}
