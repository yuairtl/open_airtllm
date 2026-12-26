#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#ifndef _FILE_OFFSET_BITS
#define _FILE_OFFSET_BITS 64
#endif

#include "airtllm_abi.h"
#include "airtllm_hal.h"
#include "airtllm_json.h"
#include "airtllm_runtime.h"

#include <ctype.h>
#include <inttypes.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#define DAEMON_MAX_CTX        65536u
#define DAEMON_MAX_STOP_IDS   16u
#define DAEMON_LINE_CAP       (1024u * 1024u)
#define DAEMON_PREFILL_CHUNK  AIRTLLM_TILE_MAX_ROWS /* 42: zero MoE dual-chunk overhead */

static volatile sig_atomic_t g_stop_flag = 0;

static void handle_sig(int sig) {
  (void)sig;
  g_stop_flag = 1;
}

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

static float u32_to_f32(uint32_t u) {
  float f = 0.0f;
  memcpy(&f, &u, sizeof(f));
  return f;
}

static uint64_t xorshift64(uint64_t *state) {
  uint64_t x = *state;
  if (x == 0u) x = 0x9E3779B97F4A7C15ull;
  x ^= x >> 12;
  x ^= x << 25;
  x ^= x >> 27;
  *state = x;
  return x * 0x2545F4914F6CDD1Dull;
}

static double rng_uniform(uint64_t *state) {
  uint64_t v = xorshift64(state) >> 11;
  return (double)v * (1.0 / 9007199254740992.0);
}

/* Minimal JSON helpers for float/bool keys not in airtllm_json.h */
static const char *find_json_key(const char *json, const char *key) {
  if (!json || !key) return NULL;
  char pat[128];
  int n = snprintf(pat, sizeof(pat), "\"%s\"", key);
  if (n <= 0 || (size_t)n >= sizeof(pat)) return NULL;
  const char *p = strstr(json, pat);
  if (!p) return NULL;
  p += (size_t)n;
  while (*p && (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n')) ++p;
  if (*p != ':') return NULL;
  ++p;
  while (*p && (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n')) ++p;
  return p;
}

static bool json_get_double(const char *json, const char *key, double *out_val) {
  const char *p = find_json_key(json, key);
  if (!p) return false;
  char *end = NULL;
  double v = strtod(p, &end);
  if (end == p) return false;
  if (out_val) *out_val = v;
  return true;
}

static bool json_get_bool(const char *json, const char *key, bool *out_val) {
  const char *p = find_json_key(json, key);
  if (!p) return false;
  if (strncmp(p, "true", 4) == 0) {
    if (out_val) *out_val = true;
    return true;
  }
  if (strncmp(p, "false", 5) == 0) {
    if (out_val) *out_val = false;
    return true;
  }
  return false;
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
  if (restore_desc0 && mcfg && mcfg->desc_words) {
    if (airtllm_hal_write_descs(hal, mcfg->desc_words, 1u, 0u) != 0) {
      return -1;
    }
  }
  return 0;
}

static bool token_in_list(uint32_t tok, const uint32_t *arr, size_t n) {
  for (size_t i = 0u; i < n; ++i) {
    if (arr[i] == tok) return true;
  }
  return false;
}

/* Sample next token from hardware TopK-16 FP32 logits with repetition_penalty, temperature, top_k, top_p. */
static uint32_t sample_topk16(const airtllm_topk_entry_t topk[16],
                              const uint32_t *recent_ids, size_t recent_n,
                              double temperature, double top_p, uint32_t top_k,
                              double rep_penalty, uint64_t *rng_state,
                              float *out_chosen_score) {
  double logits[16];
  size_t k_eff = (top_k > 0u && top_k < 16u) ? (size_t)top_k : 16u;
  size_t valid_n = 0u;
  uint32_t cand_id[16];
  double   cand_lg[16];

  for (size_t i = 0u; i < k_eff; ++i) {
    float s = u32_to_f32(topk[i].score_u32);
    if (!isfinite(s) || topk[i].score_u32 == AIRTLLM_FP32_NEG_INF) continue;
    double lg = (double)s;
    if (rep_penalty > 1.0001 && recent_ids && recent_n > 0u &&
        token_in_list(topk[i].id, recent_ids, recent_n)) {
      lg = (lg < 0.0) ? (lg * rep_penalty) : (lg / rep_penalty);
    }
    cand_id[valid_n] = topk[i].id;
    cand_lg[valid_n] = lg;
    valid_n++;
  }
  if (valid_n == 0u) {
    if (out_chosen_score) *out_chosen_score = u32_to_f32(topk[0].score_u32);
    return topk[0].id;
  }

  /* Sort descending after repetition penalty adjustment (insertion sort, N<=16). */
  for (size_t i = 1u; i < valid_n; ++i) {
    uint32_t tid = cand_id[i];
    double   tlg = cand_lg[i];
    size_t j = i;
    while (j > 0u && cand_lg[j - 1u] < tlg) {
      cand_id[j] = cand_id[j - 1u];
      cand_lg[j] = cand_lg[j - 1u];
      j--;
    }
    cand_id[j] = tid;
    cand_lg[j] = tlg;
  }

  if (temperature <= 0.001 || valid_n == 1u) {
    if (out_chosen_score) *out_chosen_score = (float)cand_lg[0];
    return cand_id[0];
  }

  double inv_t = 1.0 / temperature;
  double max_l = cand_lg[0];
  double sum_p = 0.0;
  for (size_t i = 0u; i < valid_n; ++i) {
    double z = (cand_lg[i] - max_l) * inv_t;
    logits[i] = (z < -60.0) ? 0.0 : exp(z);
    sum_p += logits[i];
  }
  if (sum_p <= 0.0) {
    if (out_chosen_score) *out_chosen_score = (float)cand_lg[0];
    return cand_id[0];
  }

  double probs[16];
  for (size_t i = 0u; i < valid_n; ++i) probs[i] = logits[i] / sum_p;

  /* Apply top_p nucleus truncation (always keep at least rank 0). */
  size_t cut = valid_n;
  if (top_p > 0.0 && top_p < 0.9999) {
    double cum = 0.0;
    for (size_t i = 0u; i < valid_n; ++i) {
      cum += probs[i];
      if (cum >= top_p) {
        cut = i + 1u;
        break;
      }
    }
  }
  double norm = 0.0;
  for (size_t i = 0u; i < cut; ++i) norm += probs[i];

  double r = rng_uniform(rng_state) * norm;
  double acc = 0.0;
  size_t pick = 0u;
  for (size_t i = 0u; i < cut; ++i) {
    acc += probs[i];
    if (r <= acc || i + 1u == cut) {
      pick = i;
      break;
    }
  }
  if (out_chosen_score) *out_chosen_score = (float)cand_lg[pick];
  return cand_id[pick];
}

static bool poll_abort_stdin(char *line_buf, size_t cap) {
  struct pollfd pfd;
  pfd.fd = STDIN_FILENO;
  pfd.events = POLLIN;
  pfd.revents = 0;
  if (poll(&pfd, 1, 0) > 0 && (pfd.revents & POLLIN)) {
    if (fgets(line_buf, (int)cap, stdin)) {
      if (strstr(line_buf, "\"abort\"") != NULL) return true;
    }
  }
  return false;
}

static void print_usage(const char *argv0) {
  fprintf(stderr,
          "Usage: %s --pack-dir DIR [options]\n"
          "  --pack-dir DIR       Packed LFM2.5-8B-A1B directory (required)\n"
          "  --ddr-base HEX       PS-DDR4 arena base (default 0x0800000000)\n"
          "  --ddr-size HEX       PS-DDR4 arena size (default 0x80000000 = 2 GiB)\n"
          "  --max-ctx N          Max context length (default from manifest, e.g. 65536)\n"
          "  --clk-hp MHZ         clk_hp frequency in MHz (default 225.0)\n"
          "  --preloaded-ch2      CH2 weights already resident at ddr_base\n"
          "  --preloaded-emb      Full 128K BF16 embeddings already resident in emb_table\n"
          "  --skip-boot          CH0+CH1 weights already resident in PL MIG0/1\n"
          "  --fix-afifs          Fix AFI_FS HP0..3 width to 128-bit if needed\n"
          "  --mock               Software mock HAL\n",
          argv0);
}

int main(int argc, char **argv) {
  const char *pack_dir = NULL;
  bool use_mock        = false;
  bool preloaded_ch2   = false;
  bool preloaded_emb   = false;
  bool skip_boot       = false;
  uint32_t max_ctx_arg = 0u;

  airtllm_hal_cfg_t hcfg = airtllm_hal_default_cfg();
  hcfg.ddr_phys_base  = 0x0800000000ull;
  hcfg.ddr_size_bytes = 0x80000000ull;
  hcfg.clk_hp_mhz     = 225.0;

  for (int i = 1; i < argc; ++i) {
    if (strcmp(argv[i], "--pack-dir") == 0 && i + 1 < argc) pack_dir = argv[++i];
    else if (strcmp(argv[i], "--ddr-base") == 0 && i + 1 < argc) hcfg.ddr_phys_base = strtoull(argv[++i], NULL, 0);
    else if (strcmp(argv[i], "--ddr-size") == 0 && i + 1 < argc) hcfg.ddr_size_bytes = strtoull(argv[++i], NULL, 0);
    else if (strcmp(argv[i], "--max-ctx") == 0 && i + 1 < argc) max_ctx_arg = (uint32_t)strtoul(argv[++i], NULL, 0);
    else if (strcmp(argv[i], "--clk-hp") == 0 && i + 1 < argc) hcfg.clk_hp_mhz = strtod(argv[++i], NULL);
    else if (strcmp(argv[i], "--preloaded-ch2") == 0) preloaded_ch2 = true;
    else if (strcmp(argv[i], "--preloaded-emb") == 0) preloaded_emb = true;
    else if (strcmp(argv[i], "--skip-boot") == 0) skip_boot = true;
    else if (strcmp(argv[i], "--fix-afifs") == 0) hcfg.fix_afifs_128b = true;
    else if (strcmp(argv[i], "--mock") == 0) use_mock = true;
    else {
      print_usage(argv[0]);
      return 2;
    }
  }
  if (!pack_dir) {
    print_usage(argv[0]);
    return 2;
  }

  signal(SIGINT, handle_sig);
  signal(SIGTERM, handle_sig);
  signal(SIGPIPE, SIG_IGN);

  char man_path[1024], desc_path[1024];
  snprintf(man_path, sizeof(man_path), "%s/pack_manifest.json", pack_dir);
  snprintf(desc_path, sizeof(desc_path), "%s/desc_table.bin", pack_dir);

  char *man_json = airtllm_read_text_file(man_path, NULL);
  if (!man_json) {
    fprintf(stderr, "[ERROR][daemon] Cannot read %s\n", man_path);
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
  if (mcfg.max_ctx > DAEMON_MAX_CTX) mcfg.max_ctx = DAEMON_MAX_CTX;
  if (!airtllm_json_get_hex_u32(man_json, "rms_eps_fp32_hex", &mcfg.rms_eps_u32)) {
    mcfg.rms_eps_u32 = AIRTLLM_FP32_RMS_EPS_LFM25;
  }
  if (airtllm_json_get_u32_array(man_json, "lmh_splits", mcfg.lmh_splits, 3u) < 3u) {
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
  uint64_t kv_base_64k = 0x7200u, kv_end_64k = 0x7D46u;
  (void)airtllm_json_get_u64(man_json, "sc_aux_base_beat", &sc_aux_beat);
  (void)airtllm_json_get_u64(man_json, "moe_bias_ps_base_beat", &moe_bias_beat);
  (void)airtllm_json_get_u64(man_json, "kv_base_64k_start", &kv_base_64k);
  (void)airtllm_json_get_u64(man_json, "kv_end_64k", &kv_end_64k);

  char ch0_path[1024], ch1_path[1024], ch2_path[1024], boot_ma_path[1024];
  char gam_path[1024], qkn_path[1024], bias_path[1024];
  char sc0_path[1024], sc1_path[1024], sc2_path[1024];
  snprintf(ch0_path,     sizeof(ch0_path),     "%s/ch0_linear.bin", pack_dir);
  snprintf(ch1_path,     sizeof(ch1_path),     "%s/ch1_linear.bin", pack_dir);
  snprintf(ch2_path,     sizeof(ch2_path),     "%s/ch2_modea.bin", pack_dir);
  snprintf(boot_ma_path, sizeof(boot_ma_path), "%s/boot_ch01_modea.bin", pack_dir);
  snprintf(gam_path,     sizeof(gam_path),     "%s/gamma_hub_bf16.bin", pack_dir);
  snprintf(qkn_path,     sizeof(qkn_path),     "%s/qkn_gamma_bf16.bin", pack_dir);
  snprintf(bias_path,    sizeof(bias_path),    "%s/moe_exp_bias_fp32.bin", pack_dir);
  snprintf(sc0_path,     sizeof(sc0_path),     "%s/sc_aux_ch0.bin", pack_dir);
  snprintf(sc1_path,     sizeof(sc1_path),     "%s/sc_aux_ch1.bin", pack_dir);
  snprintf(sc2_path,     sizeof(sc2_path),     "%s/sc_aux_ch2_modea.bin", pack_dir);

  uint64_t ch0_bytes = 0u, ch1_bytes = 0u, ch2_bytes = 0u, boot_ma_bytes = 0u;
  uint64_t gam_bytes = 0u, qkn_bytes = 0u, bias_bytes = 0u;
  uint64_t full_boot_lin_beats = 0u;
  (void)airtllm_json_get_u64(man_json, "full_boot_ch01_linear_beats", &full_boot_lin_beats);
  bool has_ch01    = file_exists(ch0_path, &ch0_bytes) && file_exists(ch1_path, &ch1_bytes);
  bool has_boot_ma = file_exists(boot_ma_path, &boot_ma_bytes) && (full_boot_lin_beats > 0u);
  bool has_ch2     = file_exists(ch2_path, &ch2_bytes);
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
    fprintf(stderr, "[ERROR][daemon] Invalid desc_table: %s\n", desc_path);
    return 1;
  }
  mcfg.desc_count = (uint32_t)(desc_bytes_sz / 32u);
  mcfg.desc_words = (uint32_t *)desc_raw;

  size_t row_bytes = (size_t)mcfg.hidden_size * 2u;
  airtllm_emb_src_t emb_src;
  memset(&emb_src, 0, sizeof(emb_src));
  emb_src.fd = -1;
  if (!preloaded_emb) {
    char emb_path[1024];
    snprintf(emb_path, sizeof(emb_path), "%s/embed_tokens_bf16.bin", pack_dir);
    if (airtllm_emb_src_open_raw(&emb_src, emb_path, row_bytes) != 0) {
      fprintf(stderr, "[ERROR][daemon] Cannot open %s (or pass --preloaded-emb)\n", emb_path);
      return 1;
    }
  }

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
  areq.emb_full_bytes      = (uint64_t)mcfg.vocab_size * (uint64_t)row_bytes;
  areq.force_emb_on_demand = false;

  airtllm_arena_t arena;
  if (airtllm_arena_plan(&areq, &arena) != 0 || arena.emb_on_demand) {
    fprintf(stderr, "[ERROR][daemon] Arena plan failed or emb_table did not fit resident\n");
    return 1;
  }

  airtllm_hal_t *hal = use_mock ? airtllm_hal_mock_open(&hcfg) : airtllm_hal_linux_open(&hcfg);
  if (!hal) {
    fprintf(stderr, "[ERROR][daemon] HAL open failed\n");
    return 1;
  }

  airtllm_preflight_t pf;
  if (airtllm_hal_preflight(hal, &pf) != 0 || !pf.all_ok) {
    fprintf(stderr, "[ERROR][daemon] Hardware preflight failed (ver=0x%08x mig=0x%x)\n",
            pf.csr_version, pf.gpio_mig_calib);
    airtllm_hal_close(hal);
    return 1;
  }

  /* Program static CSRs with max WDT limit (19.1s @ 225MHz) for long-context prefill. */
  airtllm_program_static_csrs(hal, &arena, &mcfg, 0xFFFFFFFFu);

  if (!preloaded_ch2 && has_ch2) {
    struct timespec t0, t1;
    clock_gettime(CLOCK_MONOTONIC, &t0);
    if (airtllm_load_file_to_ddr(hal, arena.ch2_wgt_base, ch2_path, 0u, ch2_bytes) != 0) {
      fprintf(stderr, "[ERROR][daemon] Failed loading CH2 weights\n");
      return 1;
    }
    clock_gettime(CLOCK_MONOTONIC, &t1);
    double dt = (double)(t1.tv_sec - t0.tv_sec) + (double)(t1.tv_nsec - t0.tv_nsec) * 1e-9;
    fprintf(stderr, "[BOOT][daemon] CH2 loaded %.1f MB in %.2fs (%.1f MB/s)\n",
            (double)ch2_bytes / 1e6, dt, (dt > 0.0) ? ((double)ch2_bytes / (dt * 1e6)) : 0.0);
  }
  if (has_gam && airtllm_load_file_to_ddr(hal, arena.gamma_hub_base, gam_path, 0u, gam_bytes) != 0) {
    fprintf(stderr, "[ERROR][daemon] Failed loading gamma_hub\n");
    return 1;
  }
  if (has_qkn && airtllm_load_file_to_ddr(hal, arena.qkn_gamma_base, qkn_path, 0u, qkn_bytes) != 0) {
    fprintf(stderr, "[ERROR][daemon] Failed loading qkn_gamma\n");
    return 1;
  }
  if (has_bias && airtllm_load_file_to_ddr(hal, arena.moe_bias_base, bias_path, 0u, bias_bytes) != 0) {
    fprintf(stderr, "[ERROR][daemon] Failed loading moe_bias\n");
    return 1;
  }
  if (!preloaded_emb && emb_src.fd >= 0) {
    struct timespec t0, t1;
    clock_gettime(CLOCK_MONOTONIC, &t0);
    char emb_path[1024];
    snprintf(emb_path, sizeof(emb_path), "%s/embed_tokens_bf16.bin", pack_dir);
    if (airtllm_load_file_to_ddr(hal, arena.emb_table_base, emb_path, 0u, emb_src.total_bytes) != 0) {
      fprintf(stderr, "[ERROR][daemon] Failed loading embeddings\n");
      return 1;
    }
    clock_gettime(CLOCK_MONOTONIC, &t1);
    double dt = (double)(t1.tv_sec - t0.tv_sec) + (double)(t1.tv_nsec - t0.tv_nsec) * 1e-9;
    fprintf(stderr, "[BOOT][daemon] Embeddings loaded %.1f MB in %.2fs (%.1f MB/s)\n",
            (double)emb_src.total_bytes / 1e6, dt, (dt > 0.0) ? ((double)emb_src.total_bytes / (dt * 1e6)) : 0.0);
  }
  if (!skip_boot && has_boot_ma) {
    double gbps = 0.0, sec = 0.0;
    if (airtllm_boot_stream_interleaved_file(hal, &arena, boot_ma_path,
                                             full_boot_lin_beats, 0u, 30000u, &gbps, &sec) != 0) {
      fprintf(stderr, "[ERROR][daemon] Scheme-A boot_ch01_modea.bin boot failed\n");
      return 1;
    }
    fprintf(stderr, "[BOOT][daemon] CH0+CH1 (modea) streamed %.1f MB in %.2fs (%.1f MB/s, %.3f GB/s)\n",
            (double)full_boot_lin_beats * 64.0 / 1e6, sec,
            (sec > 0.0) ? ((double)full_boot_lin_beats * 64.0 / (sec * 1e6)) : 0.0, gbps);
  } else if (!skip_boot && has_ch01) {
    double gbps = 0.0, sec = 0.0;
    if (airtllm_boot_stream_ch01_files(hal, &arena, ch0_path, ch1_path,
                                       ch0_bytes, ch1_bytes, 0u, 30000u, &gbps, &sec) != 0) {
      fprintf(stderr, "[ERROR][daemon] CH0+CH1 boot failed\n");
      return 1;
    }
  }
  if (reset_sc_aux_hw(hal, &arena, &mcfg, &sc, false) != 0) {
    fprintf(stderr, "[ERROR][daemon] Initial sc_aux reset failed\n");
    return 1;
  }
  airtllm_run_res_t gam_rr;
  if (airtllm_load_gammas_hw(hal, &arena, mcfg.hidden_size, mcfg.head_dim, 15000u, &gam_rr) != 0) {
    fprintf(stderr, "[ERROR][daemon] Gamma load failed st=0x%08x err=0x%08x\n",
            gam_rr.status, gam_rr.err_detail);
    return 1;
  }
  if (airtllm_hal_write_descs(hal, mcfg.desc_words, mcfg.desc_count, 0u) != 0) {
    fprintf(stderr, "[ERROR][daemon] Descriptor write failed\n");
    return 1;
  }

  uint32_t *ctx_ids    = (uint32_t *)calloc(DAEMON_MAX_CTX, sizeof(uint32_t));
  uint32_t *prompt_ids = (uint32_t *)calloc(DAEMON_MAX_CTX, sizeof(uint32_t));
  char     *line_buf   = (char *)malloc(DAEMON_LINE_CAP);
  char     *abort_buf  = (char *)malloc(4096u);
  if (!ctx_ids || !prompt_ids || !line_buf || !abort_buf) {
    fprintf(stderr, "[ERROR][daemon] OOM\n");
    return 1;
  }

  uint32_t ctx_len = 0u;
  uint64_t total_requests = 0u;
  uint64_t total_gen_tokens = 0u;
  uint64_t rng_state = (uint64_t)time(NULL) ^ 0xA3030001CAFEBABEull;

  /* Emit ready handshake line for parent server. */
  printf("{\"event\":\"ready\",\"model\":\"%s\",\"mode\":\"%s\",\"max_ctx\":%u,"
         "\"clk_hp_mhz\":%.2f,\"version\":\"0x%08x\",\"hw_caps\":\"0x%08x\","
         "\"mig0_calib\":%u,\"mig1_calib\":%u,\"emb_base\":\"0x%" PRIx64 "\","
         "\"kv_base\":\"0x%" PRIx64 "\",\"kv_end\":\"0x%" PRIx64 "\"}\n",
         mcfg.model_name, use_mock ? "mock" : "silicon", mcfg.max_ctx,
         hcfg.clk_hp_mhz, pf.csr_version, pf.csr_hw_caps,
         (pf.gpio_mig_calib & 1u) ? 1u : 0u, (pf.gpio_mig_calib & 2u) ? 1u : 0u,
         arena.emb_table_base, arena.kv_base, arena.kv_end);
  fflush(stdout);

  while (!g_stop_flag && fgets(line_buf, (int)DAEMON_LINE_CAP, stdin)) {
    char cmd[32];
    if (!airtllm_json_get_str(line_buf, "cmd", cmd, sizeof(cmd))) {
      continue;
    }

    if (strcmp(cmd, "quit") == 0) {
      printf("{\"event\":\"bye\"}\n");
      fflush(stdout);
      break;
    }

    if (strcmp(cmd, "abort") == 0) {
      /* Stray abort outside generation; acknowledge quietly. */
      continue;
    }

    if (strcmp(cmd, "status") == 0) {
      uint32_t ver = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_VERSION);
      uint32_t cap = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_HW_CAPS);
      printf("{\"event\":\"status\",\"ok\":true,\"model\":\"%s\",\"mode\":\"%s\","
             "\"max_ctx\":%u,\"ctx_len\":%u,\"clk_hp_mhz\":%.2f,"
             "\"version\":\"0x%08x\",\"hw_caps\":\"0x%08x\","
             "\"mig0_calib\":%u,\"mig1_calib\":%u,"
             "\"total_requests\":%" PRIu64 ",\"total_gen_tokens\":%" PRIu64 "}\n",
             mcfg.model_name, use_mock ? "mock" : "silicon",
             mcfg.max_ctx, ctx_len, hcfg.clk_hp_mhz,
             ver, cap,
             (pf.gpio_mig_calib & 1u) ? 1u : 0u, (pf.gpio_mig_calib & 2u) ? 1u : 0u,
             total_requests, total_gen_tokens);
      fflush(stdout);
      continue;
    }

    if (strcmp(cmd, "reset") == 0) {
      if (reset_sc_aux_hw(hal, &arena, &mcfg, &sc, true) != 0) {
        printf("{\"event\":\"error\",\"message\":\"sc_aux reset failed\"}\n");
      } else {
        ctx_len = 0u;
        printf("{\"event\":\"reset_ok\",\"ctx_len\":0}\n");
      }
      fflush(stdout);
      continue;
    }

    if (strcmp(cmd, "generate") == 0) {
      size_t prompt_len = airtllm_json_get_u32_array(line_buf, "prompt_ids", prompt_ids, mcfg.max_ctx - 1u);
      if (prompt_len == 0u) {
        printf("{\"event\":\"error\",\"message\":\"empty prompt_ids\"}\n");
        fflush(stdout);
        continue;
      }

      uint64_t u_tmp = 0u;
      uint32_t max_tokens = airtllm_json_get_u64(line_buf, "max_tokens", &u_tmp) ? (uint32_t)u_tmp : 256u;
      uint32_t top_k      = airtllm_json_get_u64(line_buf, "top_k", &u_tmp) ? (uint32_t)u_tmp : 16u;
      double temperature  = 0.2;
      double top_p        = 0.9;
      double rep_penalty  = 1.05;
      bool reuse_prefix   = true;
      (void)json_get_double(line_buf, "temperature", &temperature);
      (void)json_get_double(line_buf, "top_p", &top_p);
      (void)json_get_double(line_buf, "repetition_penalty", &rep_penalty);
      (void)json_get_bool(line_buf, "reuse_prefix", &reuse_prefix);

      uint32_t stop_ids[DAEMON_MAX_STOP_IDS];
      size_t n_stop = airtllm_json_get_u32_array(line_buf, "stop_ids", stop_ids, DAEMON_MAX_STOP_IDS);
      if (n_stop == 0u) {
        stop_ids[0] = 124900u; /* <|im_end|> */
        stop_ids[1] = 124894u; /* <|startoftext|> */
        n_stop = 2u;
      }

      for (size_t i = 0u; i < prompt_len; ++i) {
        if (prompt_ids[i] >= mcfg.vocab_size) prompt_ids[i] = 0u;
      }

      /* Determine exact prefix match for incremental multi-turn reuse. */
      size_t common = 0u;
      if (reuse_prefix && ctx_len > 0u) {
        size_t lim = (prompt_len < (size_t)ctx_len) ? prompt_len : (size_t)ctx_len;
        while (common < lim && ctx_ids[common] == prompt_ids[common]) common++;
      }

      uint32_t cached_tokens = 0u;
      bool need_reset = !(reuse_prefix && ctx_len > 0u && common == (size_t)ctx_len && prompt_len > (size_t)ctx_len);
      if (need_reset) {
        if (reset_sc_aux_hw(hal, &arena, &mcfg, &sc, true) != 0) {
          printf("{\"event\":\"error\",\"message\":\"sc_aux reset failed\"}\n");
          fflush(stdout);
          continue;
        }
        ctx_len = 0u;
      } else {
        cached_tokens = ctx_len;
      }

      /* Prefill prompt_ids[ctx_len .. prompt_len-2] (leaving last token for first decode step). */
      double prefill_ms = 0.0;
      uint32_t prefill_tokens = 0u;
      bool hw_ok = true;
      size_t pf_target = (prompt_len > 1u) ? (prompt_len - 1u) : 0u;

      while (hw_ok && (size_t)ctx_len < pf_target) {
        if (poll_abort_stdin(abort_buf, 4096u)) {
          hw_ok = false;
          printf("{\"event\":\"done\",\"finish_reason\":\"abort\",\"prompt_tokens\":%zu,"
                 "\"cached_tokens\":%u,\"completion_tokens\":0,\"ctx_len\":%u}\n",
                 prompt_len, cached_tokens, ctx_len);
          fflush(stdout);
          break;
        }
        size_t rem = pf_target - (size_t)ctx_len;
        if (rem == 1u) {
          /* Single-token prompt step (no prefill_emb copy needed). */
          uint32_t tid = prompt_ids[ctx_len];
          airtllm_set_step_csr(hal, tid, ctx_len, ctx_len + 1u, 1u, false, true, false);
          airtllm_run_res_t rr;
          uint16_t run_cnt = (uint16_t)(mcfg.desc_count - 3u);
          if (airtllm_hal_run_descs(hal, 0u, run_cnt, 120000u, true, &rr) != 0 || !rr.ok) {
            printf("{\"event\":\"error\",\"message\":\"prompt step failed\",\"pos\":%u,\"status\":\"0x%08x\",\"err\":\"0x%08x\"}\n",
                   ctx_len, rr.status, rr.err_detail);
            fflush(stdout);
            hw_ok = false;
            break;
          }
          prefill_ms += cyc_to_ms(rr.perf_cyc, hcfg.clk_hp_mhz, rr.wall_ms);
          ctx_ids[ctx_len] = tid;
          ctx_len++;
          prefill_tokens++;
        } else {
          uint8_t bm = (rem > DAEMON_PREFILL_CHUNK) ? (uint8_t)DAEMON_PREFILL_CHUNK : (uint8_t)rem;
          airtllm_run_res_t rpf;
          if (airtllm_run_prefill(hal, &arena, &mcfg, NULL, &prompt_ids[ctx_len], bm, ctx_len, 180000u, &rpf) != 0) {
            printf("{\"event\":\"error\",\"message\":\"prefill failed\",\"pos\":%u,\"m\":%u,\"status\":\"0x%08x\",\"err\":\"0x%08x\"}\n",
                   ctx_len, bm, rpf.status, rpf.err_detail);
            fflush(stdout);
            hw_ok = false;
            break;
          }
          prefill_ms += cyc_to_ms(rpf.perf_cyc, hcfg.clk_hp_mhz, rpf.wall_ms);
          for (uint8_t r = 0u; r < bm; ++r) {
            ctx_ids[ctx_len + r] = prompt_ids[ctx_len + r];
          }
          ctx_len += bm;
          prefill_tokens += bm;
        }
      }

      if (!hw_ok) continue;

      double prefill_tps = (prefill_ms > 0.0 && prefill_tokens > 0u) ? ((double)prefill_tokens * 1000.0 / prefill_ms) : 0.0;
      printf("{\"event\":\"prefill\",\"prompt_tokens\":%zu,\"cached_tokens\":%u,"
             "\"prefill_tokens\":%u,\"prefill_ms\":%.3f,\"prefill_tok_s\":%.2f,\"ctx_len\":%u}\n",
             prompt_len, cached_tokens, prefill_tokens, prefill_ms, prefill_tps, ctx_len);
      fflush(stdout);

      /* Autoregressive decode loop starting at prompt_ids[prompt_len - 1]. */
      total_requests++;
      uint32_t cur_tok = prompt_ids[prompt_len - 1u];
      uint32_t gen_cnt = 0u;
      double decode_ms_sum = 0.0;
      double first_step_ms = 0.0;
      const char *finish_reason = "length";
      uint32_t stop_tok_hit = 0u;

      /* Mix request time into PRNG so temperature>0 is non-repeating across runs. */
      struct timespec ts_now;
      clock_gettime(CLOCK_MONOTONIC, &ts_now);
      rng_state ^= ((uint64_t)ts_now.tv_nsec << 17) ^ total_requests;

      for (uint32_t g = 0u; g < max_tokens; ++g) {
        if (ctx_len >= mcfg.max_ctx - 1u) {
          finish_reason = "length";
          break;
        }
        if (g > 0u && poll_abort_stdin(abort_buf, 4096u)) {
          finish_reason = "abort";
          break;
        }

        uint32_t pos = ctx_len;
        airtllm_set_step_csr(hal, cur_tok, pos, pos + 1u, 1u, false, true, false);
        airtllm_run_res_t rr;
        if (airtllm_hal_run_descs(hal, 0u, (uint16_t)mcfg.desc_count, 120000u, true, &rr) != 0 || !rr.ok) {
          printf("{\"event\":\"error\",\"message\":\"decode failed\",\"pos\":%u,\"status\":\"0x%08x\",\"err\":\"0x%08x\"}\n",
                 pos, rr.status, rr.err_detail);
          fflush(stdout);
          hw_ok = false;
          break;
        }
        ctx_ids[pos] = cur_tok;
        ctx_len = pos + 1u;

        airtllm_topk_audit_t audit;
        (void)airtllm_read_and_audit_topk16(hal, false, NULL, &audit);

        double step_ms = cyc_to_ms(rr.perf_cyc, hcfg.clk_hp_mhz, rr.wall_ms);
        if (g == 0u) first_step_ms = step_ms;
        decode_ms_sum += step_ms;

        /* Recent 128-token window for repetition penalty. */
        size_t win_start = (ctx_len > 128u) ? (size_t)(ctx_len - 128u) : 0u;
        size_t win_len   = (size_t)ctx_len - win_start;
        float chosen_score = 0.0f;
        uint32_t next_tok = sample_topk16(audit.csr_topk, &ctx_ids[win_start], win_len,
                                          temperature, top_p, top_k, rep_penalty,
                                          &rng_state, &chosen_score);

        if (token_in_list(next_tok, stop_ids, n_stop)) {
          finish_reason = "stop";
          stop_tok_hit = next_tok;
          break;
        }

        gen_cnt++;
        total_gen_tokens++;
        double inst_tps = (step_ms > 0.0) ? (1000.0 / step_ms) : 0.0;
        printf("{\"event\":\"token\",\"token_id\":%u,\"pos\":%u,\"step_ms\":%.3f,"
               "\"tok_s\":%.2f,\"score\":%.4f,\"top1_id\":%u}\n",
               next_tok, pos, step_ms, inst_tps, (double)chosen_score, audit.csr_topk[0].id);
        fflush(stdout);
        cur_tok = next_tok;
      }

      if (hw_ok) {
        double avg_tps = (decode_ms_sum > 0.0 && gen_cnt > 0u) ? ((double)gen_cnt * 1000.0 / decode_ms_sum) : 0.0;
        double ttft_ms = prefill_ms + first_step_ms;
        printf("{\"event\":\"done\",\"finish_reason\":\"%s\",\"stop_token_id\":%u,"
               "\"prompt_tokens\":%zu,\"cached_tokens\":%u,\"prefill_tokens\":%u,"
               "\"completion_tokens\":%u,\"prefill_ms\":%.3f,\"prefill_tok_s\":%.2f,"
               "\"decode_ms\":%.3f,\"decode_tok_s\":%.2f,\"ttft_ms\":%.3f,\"ctx_len\":%u}\n",
               finish_reason, stop_tok_hit,
               prompt_len, cached_tokens, prefill_tokens,
               gen_cnt, prefill_ms, prefill_tps,
               decode_ms_sum, avg_tps, ttft_ms, ctx_len);
        fflush(stdout);
      }
      continue;
    }

    printf("{\"event\":\"error\",\"message\":\"unknown cmd\"}\n");
    fflush(stdout);
  }

  free(abort_buf);
  free(line_buf);
  free(prompt_ids);
  free(ctx_ids);
  airtllm_hal_close(hal);
  airtllm_emb_src_close(&emb_src);
  free(sc.ch0);
  free(sc.ch1);
  free(sc.ch2_ma);
  free(desc_raw);
  free(man_json);
  return 0;
}
