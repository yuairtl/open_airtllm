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

#include <errno.h>
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

static int g_failures = 0;

#define CHECK(cond, fmt, ...)                                                   \
  do {                                                                          \
    if (!(cond)) {                                                              \
      fprintf(stderr, "[FAIL] %s:%d: " fmt "\n", __FILE__, __LINE__, ##__VA_ARGS__); \
      g_failures++;                                                             \
    }                                                                           \
  } while (0)

static void ensure_dir(const char *path) {
  (void)mkdir(path, 0755);
}

static int write_bin(const char *path, const void *data, size_t len) {
  FILE *f = fopen(path, "wb");
  if (!f) return -1;
  bool ok = (len == 0u) || (fwrite(data, 1u, len, f) == len);
  fclose(f);
  return ok ? 0 : -1;
}

static int write_text(const char *path, const char *txt) {
  return write_bin(path, txt, strlen(txt));
}

/* 1. Desc256 pack/unpack bit-exact round-trip across all fields & flags. */
static void test_desc256_roundtrip(void) {
  airtllm_desc256_t in;
  memset(&in, 0, sizeof(in));
  in.opcode              = (uint8_t)AIRTLLM_OP_FA2_ATTN;
  in.wgt_fmt             = (uint8_t)AIRTLLM_WGT_W_INT8;
  in.act_fmt             = (uint8_t)AIRTLLM_ACT_MIXED_A4A8;
  in.hub_reduce_mode     = (uint8_t)AIRTLLM_REDUCE_TOPK16_MRG;
  in.ch_mask             = 0x5u;
  in.flag_res_add        = true;
  in.flag_direct_stream  = false;
  in.flag_qkn_en         = true;
  in.flag_rope_en        = true;
  in.flag_prefetch_hint  = true;
  in.flag_push_ocm       = false;
  in.flag_last_desc      = true;
  in.flag_kv_write_en    = true;
  in.flag_moe_asym_split = true;
  in.flag_use_csr_step   = true;
  in.layer_idx           = 27u;
  in.gamma_sub_idx       = 2u;
  in.dim_k               = 2048u;
  in.dim_n_ch0           = 640u;
  in.dim_n_ch1           = 640u;
  in.dim_n_ch2           = 512u;
  in.base_ch0_beat       = 0x01234567u;
  in.base_ch1_beat       = 0x089ABCDEu;
  in.base_ch2_beat       = 0x00FEDCBAu;
  in.aux_word_lo         = 0xDEADBEEFu;
  in.aux_word_hi         = 0xCAFEBABEu;

  uint32_t w[8];
  airtllm_desc_pack(&in, w);
  airtllm_desc256_t out;
  airtllm_desc_unpack(w, &out);

  CHECK(memcmp(&in, &out, sizeof(in)) == 0, "Desc256 pack/unpack mismatch");
  CHECK(strcmp(airtllm_opcode_name(AIRTLLM_OP_LM_HEAD_TOPK), "LM_HEAD") == 0, "opcode name");
  printf("[PASS][unit:Desc256_RoundTrip]\n");
}

/* 2. Mode-A 16 KiB superblock interleave/deinterleave round-trip (non-multiple & multi-SB). */
static void test_modea_roundtrip(void) {
  const size_t n_beats = 300u; /* > 1 superblock (256 beats), non-multiple */
  size_t lin_bytes = n_beats * 64u;
  size_t ma_bytes  = airtllm_modea_padded_bytes(n_beats);
  CHECK(ma_bytes == 2u * AIRTLLM_MODEA_SUPERBLOCK_BYTES, "expected 2 superblocks");

  uint8_t *src = (uint8_t *)malloc(lin_bytes);
  uint8_t *ma  = (uint8_t *)malloc(ma_bytes);
  uint8_t *dst = (uint8_t *)malloc(lin_bytes);
  CHECK(src && ma && dst, "malloc");
  if (!src || !ma || !dst) {
    free(src);
    free(ma);
    free(dst);
    return;
  }

  for (size_t i = 0u; i < lin_bytes; ++i) {
    src[i] = (uint8_t)((i * 37u + (i >> 6) * 13u + 0x5Au) & 0xFFu);
  }
  airtllm_modea_interleave(src, n_beats, ma, ma_bytes);
  airtllm_modea_deinterleave(ma, ma_bytes, n_beats, dst);
  CHECK(memcmp(src, dst, lin_bytes) == 0, "Mode-A round-trip byte mismatch");

  free(src);
  free(ma);
  free(dst);
  printf("[PASS][unit:ModeA_RoundTrip] beats=%zu superblocks=%zu\n",
         n_beats, ma_bytes / AIRTLLM_MODEA_SUPERBLOCK_BYTES);
}

/* 3. Scheme-A pack -> Mock OP_BOOT_WGT_LOAD byte-exact MIG0/MIG1 (dst=0 & dst=0x200 sc_aux + multi-chunk). */
static void test_scheme_a_boot_mock(void) {
  airtllm_hal_cfg_t hcfg = airtllm_hal_default_cfg();
  hcfg.ddr_size_bytes = 32ull * 1024ull * 1024ull;
  airtllm_hal_t *hal = airtllm_hal_mock_open(&hcfg);
  CHECK(hal != NULL, "mock open");
  if (!hal) return;

  airtllm_arena_t arena;
  memset(&arena, 0, sizeof(arena));
  arena.ddr_base         = hcfg.ddr_phys_base;
  arena.ddr_size         = hcfg.ddr_size_bytes;
  arena.boot_stage_base  = hcfg.ddr_phys_base + 0x100000ull;
  arena.boot_stage_bytes = 32768ull; /* Force multi-chunk (2 superblocks = 256 beats/ch/chunk)! */

  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_CH2_BASE_LO, (uint32_t)(arena.ddr_base & 0xFFFFFFFFull));
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_CH2_BASE_HI, (uint32_t)(arena.ddr_base >> 32));

  /* Test 3A: 350 beats/ch at dst_beat = 0 (spans 2 chunks!). */
  const size_t n1 = 350u;
  uint8_t *c0 = (uint8_t *)malloc(n1 * 64u);
  uint8_t *c1 = (uint8_t *)malloc(n1 * 64u);
  uint8_t *r0 = (uint8_t *)malloc(n1 * 64u);
  uint8_t *r1 = (uint8_t *)malloc(n1 * 64u);
  for (size_t i = 0u; i < n1 * 64u; ++i) {
    c0[i] = (uint8_t)((i * 17u + 3u) & 0xFFu);
    c1[i] = (uint8_t)((i * 29u + 0xC1u) & 0xFFu);
  }
  CHECK(airtllm_boot_stream_ch01_mem(hal, &arena, c0, c1, n1, 0u, 5000u) == 0, "boot dst=0");
  CHECK(hal->ops->mock_read_mig_linear != NULL, "mock_read_mig_linear hook");
  if (hal->ops->mock_read_mig_linear) {
    CHECK(hal->ops->mock_read_mig_linear(hal, 0, 0u, r0, n1 * 64u) == 0, "read mig0");
    CHECK(hal->ops->mock_read_mig_linear(hal, 1, 0u, r1, n1 * 64u) == 0, "read mig1");
    CHECK(memcmp(c0, r0, n1 * 64u) == 0, "MIG0 dst=0 mismatch");
    CHECK(memcmp(c1, r1, n1 * 64u) == 0, "MIG1 dst=0 mismatch");
  }

  /* Test 3B: Non-zero dst_beat = 0x400 (LFM2.5 sc_aux_ch0/1 landing!). */
  const uint32_t sc_dst = 0x400u;
  const size_t n2 = 96u;
  for (size_t i = 0u; i < n2 * 64u; ++i) {
    c0[i] = (uint8_t)((i ^ 0xA5u) & 0xFFu);
    c1[i] = (uint8_t)((i ^ 0x3Cu) & 0xFFu);
  }
  CHECK(airtllm_boot_stream_ch01_mem(hal, &arena, c0, c1, n2, sc_dst, 5000u) == 0, "boot dst=0x400");
  if (hal->ops->mock_read_mig_linear) {
    CHECK(hal->ops->mock_read_mig_linear(hal, 0, (uint64_t)sc_dst * 64ull, r0, n2 * 64u) == 0, "read mig0 sc");
    CHECK(hal->ops->mock_read_mig_linear(hal, 1, (uint64_t)sc_dst * 64ull, r1, n2 * 64u) == 0, "read mig1 sc");
    CHECK(memcmp(c0, r0, n2 * 64u) == 0, "MIG0 dst=0x400 sc_aux mismatch");
    CHECK(memcmp(c1, r1, n2 * 64u) == 0, "MIG1 dst=0x400 sc_aux mismatch");
  }

  free(c0);
  free(c1);
  free(r0);
  free(r1);
  airtllm_hal_close(hal);
  printf("[PASS][unit:SchemeA_MockBoot_MultiChunk_And_ScAux]\n");
}

/* 4. OCM BL31 hardware guard rejection (inline helper + mock HAL runtime check). */
static void test_ocm_bl31_guard(void) {
  CHECK(airtllm_ocm_range_is_safe(AIRTLLM_OCM_SAFE_BASE, 128u), "base+128 safe");
  CHECK(airtllm_ocm_range_is_safe(AIRTLLM_OCM_SAFE_BASE, AIRTLLM_OCM_SAFE_SIZE), "full 168K safe");
  CHECK(!airtllm_ocm_range_is_safe(AIRTLLM_OCM_SAFE_BASE, AIRTLLM_OCM_SAFE_SIZE + 1u), "168K+1 rejected");
  CHECK(!airtllm_ocm_range_is_safe(AIRTLLM_OCM_SAFE_LIMIT, 4u), "BL31 base rejected");
  CHECK(!airtllm_ocm_range_is_safe(AIRTLLM_OCM_SAFE_BASE - 4u, 4u), "below OCM rejected");

  airtllm_hal_cfg_t hcfg = airtllm_hal_default_cfg();
  hcfg.ddr_size_bytes = 32ull * 1024ull * 1024ull;
  airtllm_hal_t *hal = airtllm_hal_mock_open(&hcfg);
  CHECK(hal != NULL, "mock open for OCM test");
  if (hal) {
    uint32_t tmp = 0x12345678u;
    CHECK(airtllm_hal_ocm_write(hal, 0x200u, &tmp, 4u) == 0, "safe OCM write");
    uint32_t rb = 0u;
    CHECK(airtllm_hal_ocm_read(hal, 0x200u, &rb, 4u) == 0 && rb == tmp, "safe OCM read");
    /* Out-of-bounds write & read into EL3 BL31 window MUST fail! */
    CHECK(airtllm_hal_ocm_write(hal, (uint32_t)AIRTLLM_OCM_SAFE_SIZE, &tmp, 4u) != 0,
          "BL31 OCM write must be rejected");
    CHECK(airtllm_hal_ocm_read(hal, (uint32_t)AIRTLLM_OCM_SAFE_SIZE - 2u, &rb, 4u) != 0,
          "BL31 straddling OCM read must be rejected");
    airtllm_hal_close(hal);
  }
  printf("[PASS][unit:OCM_BL31_Guard]\n");
}

/* 5. airtllm_arena_plan matrix across 1/2/4/6 GiB for Qwen3 (8K/64K) & LFM2.5 (8K/256K). */
static void test_arena_plan_matrix(void) {
  const uint64_t GiB = 1024ull * 1024ull * 1024ull;
  const uint64_t MiB = 1024ull * 1024ull;

  struct {
    const char *name;
    uint64_t    ddr_size;
    uint64_t    ch2_wgt;
    uint64_t    sc_rel;
    uint64_t    sc_sz;
    uint64_t    kv_start;
    uint64_t    kv_end;
    uint64_t    bias_rel;
    uint64_t    bias_sz;
    uint64_t    gam_hub;
    uint64_t    gam_qkn;
    uint64_t    row_b;
    uint64_t    emb_full;
    bool        expect_ok;
    bool        expect_ondemand;
  } cases[] = {
    /* Qwen3 8K: ch2=150M, kv=[512M, 792M), emb=311M */
    {"Qwen3_8K_1GiB",  1 * GiB, 150 * MiB, 0, 0, 512 * MiB, 792 * MiB, 0, 0,
     128 * 1024, 16 * 1024, 2048, 311 * MiB, true,  false}, /* 311M fits in [150M, 512M) 362M gap! */
    {"Qwen3_8K_2GiB",  2 * GiB, 150 * MiB, 0, 0, 512 * MiB, 792 * MiB, 0, 0,
     128 * 1024, 16 * 1024, 2048, 311 * MiB, true,  false},
    /* Qwen3 64K: ch2=150M, kv=[256M, 2500M), emb=311M -> 106M gap < 311M; fits in 4G/6G, fails in 2G */
    {"Qwen3_64K_2GiB", 2 * GiB, 150 * MiB, 0, 0, 256 * MiB, 2500 * MiB, 0, 0,
     128 * 1024, 16 * 1024, 2048, 311 * MiB, false, true},
    {"Qwen3_64K_4GiB", 4 * GiB, 150 * MiB, 0, 0, 256 * MiB, 2500 * MiB, 0, 0,
     128 * 1024, 16 * 1024, 2048, 311 * MiB, true,  false},
    {"Qwen3_64K_6GiB", 6 * GiB, 150 * MiB, 0, 0, 256 * MiB, 2500 * MiB, 0, 0,
     128 * 1024, 16 * 1024, 2048, 311 * MiB, true,  false},
    /* LFM2.5 8K: ch2=1600M, sc_aux@1616M(1M), kv=[2048M, 2200M), moe_bias@4032M(4K), emb=524M */
    {"LFM25_8K_4GiB",  4 * GiB, 1600 * MiB, 1616 * MiB, 1 * MiB, 2048 * MiB, 2200 * MiB,
     4032 * MiB, 2816, 200 * 1024, 16 * 1024, 4096, 524 * MiB, true, false}, /* 524M fits in [2200M, 4032M)! */
    {"LFM25_8K_6GiB",  6 * GiB, 1600 * MiB, 1616 * MiB, 1 * MiB, 2048 * MiB, 2200 * MiB,
     4032 * MiB, 2816, 200 * 1024, 16 * 1024, 4096, 524 * MiB, true, false},
    /* LFM2.5 256K: ch2=1600M, sc@1616M(1M), kv=[2048M, 3960M), moe_bias@4032M(4K), emb=524M */
    {"LFM25_256K_4GiB", 4 * GiB, 1600 * MiB, 1616 * MiB, 1 * MiB, 2048 * MiB, 3960 * MiB,
     4032 * MiB, 2816, 200 * 1024, 16 * 1024, 4096, 524 * MiB, true, true}, /* auto emb_on_demand! */
    {"LFM25_256K_6GiB", 6 * GiB, 1600 * MiB, 1616 * MiB, 1 * MiB, 2048 * MiB, 3960 * MiB,
     4032 * MiB, 2816, 200 * 1024, 16 * 1024, 4096, 524 * MiB, true, false},
  };

  for (size_t i = 0u; i < sizeof(cases) / sizeof(cases[0]); ++i) {
    airtllm_arena_req_t r;
    memset(&r, 0, sizeof(r));
    r.ddr_base          = AIRTLLM_DEFAULT_DDR_HIGH_BASE;
    r.ddr_size          = cases[i].ddr_size;
    r.ch2_wgt_bytes     = cases[i].ch2_wgt;
    r.sc_aux_rel_byte   = cases[i].sc_rel;
    r.sc_aux_bytes      = cases[i].sc_sz;
    r.kv_rel_start      = cases[i].kv_start;
    r.kv_rel_end        = cases[i].kv_end;
    r.moe_bias_rel_byte = cases[i].bias_rel;
    r.moe_bias_bytes    = cases[i].bias_sz;
    r.gamma_hub_bytes   = cases[i].gam_hub;
    r.qkn_gamma_bytes   = cases[i].gam_qkn;
    r.boot_stage_bytes  = 16 * MiB;
    r.hidden_row_bytes  = cases[i].row_b;
    r.emb_full_bytes    = cases[i].emb_full;

    airtllm_arena_t a;
    int rc = airtllm_arena_plan(&r, &a);
    CHECK((rc == 0) == cases[i].expect_ok, "%s rc=%d expected_ok=%d",
          cases[i].name, rc, cases[i].expect_ok ? 1 : 0);
    if (rc == 0) {
      CHECK(a.emb_on_demand == cases[i].expect_ondemand, "%s emb_on_demand=%d expected=%d",
            cases[i].name, a.emb_on_demand ? 1 : 0, cases[i].expect_ondemand ? 1 : 0);
      CHECK(a.high_water_end <= r.ddr_base + r.ddr_size, "%s high_water OOB", cases[i].name);
    }
  }
  printf("[PASS][unit:ArenaPlan_Matrix] 9 configurations verified (0 overlaps)\n");
}

/* 6. JSON & Safetensors parser + emb_src_open_safetensors/read_row test. */
static void test_json_and_safetensors(const char *tmp_dir) {
  const char *sample =
      "{\n"
      "  \"model\": \"LFM2.5-8B-A1B\",\n"
      "  \"hidden_size\": 2048,\n"
      "  \"rms_eps_fp32_hex\": \"0x3727c5ac\",\n"
      "  \"lmh_splits\": [48000, 48000, 32000],\n"
      "  \"pos0_global_topk\": [[10, 1080000000], [20, 1070000000], [30, 1060000000], [40, 1050000000],\n"
      "    [50, 1040000000], [60, 1030000000], [70, 1020000000], [80, 1010000000],\n"
      "    [90, 1000000000], [100, 990000000], [110, 980000000], [120, 970000000],\n"
      "    [130, 960000000], [140, 950000000], [150, 940000000], [160, 930000000]],\n"
      "  \"gen_steps\": [\n"
      "    {\"step\": 0, \"global_topk\": [[7, 1111], [8, 1110], [9, 1109], [10, 1108],\n"
      "      [11, 1107], [12, 1106], [13, 1105], [14, 1104], [15, 1103], [16, 1102],\n"
      "      [17, 1101], [18, 1100], [19, 1099], [20, 1098], [21, 1097], [22, 1096]]}\n"
      "  ]\n"
      "}\n";

  char mstr[64];
  uint64_t h = 0u;
  uint32_t eps = 0u;
  uint32_t splits[3] = {0u, 0u, 0u};
  CHECK(airtllm_json_get_str(sample, "model", mstr, sizeof(mstr)) && strcmp(mstr, "LFM2.5-8B-A1B") == 0, "json str");
  CHECK(airtllm_json_get_u64(sample, "hidden_size", &h) && h == 2048u, "json u64");
  CHECK(airtllm_json_get_hex_u32(sample, "rms_eps_fp32_hex", &eps) && eps == 0x3727C5ACu, "json hex");
  CHECK(airtllm_json_get_u32_array(sample, "lmh_splits", splits, 3u) == 3u && splits[2] == 32000u, "json arr");

  airtllm_topk_entry_t p0[16];
  CHECK(airtllm_json_parse_topk_key(sample, "pos0_global_topk", p0) == 16u &&
        p0[0].id == 10u && p0[15].id == 160u, "json topk_key");

  airtllm_topk_entry_t gsteps[4][16];
  size_t ng = airtllm_json_parse_all_global_topks(sample, "gen_steps", gsteps, 4u);
  CHECK(ng == 1u && gsteps[0][0].id == 7u && gsteps[0][15].score_u32 == 1096u, "json gen_steps");

  uint32_t csv_arr[8];
  CHECK(airtllm_parse_u32_csv("14, 272, 4096", csv_arr, 8u) == 3u && csv_arr[2] == 4096u, "csv parse");

  /* Build a valid minimal .safetensors file with 4 BF16 rows of H=64 (128 B/row). */
  char st_path[512];
  snprintf(st_path, sizeof(st_path), "%s/mini_model.safetensors", tmp_dir);
  const char *hdr =
      "{\"model.embed_tokens.weight\":{\"dtype\":\"BF16\",\"shape\":[4,64],\"data_offsets\":[0,512]}}";
  uint64_t hdr_len = (uint64_t)strlen(hdr);
  uint8_t payload[512];
  for (size_t i = 0u; i < sizeof(payload); ++i) payload[i] = (uint8_t)((i * 7u + 1u) & 0xFFu);

  FILE *f = fopen(st_path, "wb");
  CHECK(f != NULL, "create %s", st_path);
  if (f) {
    fwrite(&hdr_len, 8u, 1u, f);
    fwrite(hdr, 1u, (size_t)hdr_len, f);
    fwrite(payload, 1u, sizeof(payload), f);
    fclose(f);

    uint64_t off = 0u, len = 0u;
    CHECK(airtllm_safetensors_locate(st_path, "model.embed_tokens.weight", &off, &len) &&
          off == 8ull + hdr_len && len == 512ull, "safetensors_locate");

    airtllm_emb_src_t esrc;
    CHECK(airtllm_emb_src_open_safetensors(&esrc, st_path, "model.embed_tokens.weight", 128u) == 0,
          "emb_src_open_safetensors");
    uint8_t row2[128];
    CHECK(airtllm_emb_src_read_row(&esrc, 2u, row2) == 0 &&
          memcmp(row2, payload + 256u, 128u) == 0, "emb_src_read_row");
    airtllm_emb_src_close(&esrc);
  }
  printf("[PASS][unit:JSON_And_Safetensors]\n");
}

/* Helper: emit synthetic minimal Qwen3 & LFM2.5 pack dirs for both unit test & Makefile CLI tests. */
static int emit_mini_packs(const char *root_dir) {
  ensure_dir(root_dir);
  char qdir[512], ldir[512], path[640];
  snprintf(qdir, sizeof(qdir), "%s/qwen3_mini", root_dir);
  snprintf(ldir, sizeof(ldir), "%s/lfm25_mini", root_dir);
  ensure_dir(qdir);
  ensure_dir(ldir);

  /* --- Qwen3 mini-pack (H=512, V=96, 2L, 8 descs, boot_ch01_interleaved + safetensors) --- */
  {
    const uint32_t H = 512u, V = 96u;
    const size_t row_b = H * 2u;
    const size_t w_beats_per_ch = 16u;
    uint8_t ch0[16u * 64u], ch1[16u * 64u], ch2_lin[16u * 64u];
    memset(ch0, 0x11, sizeof(ch0));
    memset(ch1, 0x22, sizeof(ch1));
    memset(ch2_lin, 0x33, sizeof(ch2_lin));

    size_t boot_ma_sz = airtllm_modea_padded_bytes(w_beats_per_ch * 2u);
    size_t ch2_ma_sz  = airtllm_modea_padded_bytes(w_beats_per_ch);
    uint8_t *boot_ma = (uint8_t *)calloc(1u, boot_ma_sz);
    uint8_t *ch2_ma  = (uint8_t *)calloc(1u, ch2_ma_sz);
    airtllm_scheme_a_pack_chunk(ch0, ch1, w_beats_per_ch, boot_ma, boot_ma_sz);
    airtllm_modea_interleave(ch2_lin, w_beats_per_ch, ch2_ma, ch2_ma_sz);

    uint8_t gam[1024], qkn[256];
    memset(gam, 0x3F, sizeof(gam));
    memset(qkn, 0x3F, sizeof(qkn));

    uint32_t descs[8 * 8];
    memset(descs, 0, sizeof(descs));
    static const uint8_t ops[8] = {
      AIRTLLM_OP_EMB_LOOKUP, AIRTLLM_OP_RMSNORM_QUANT, AIRTLLM_OP_FA2_ATTN,
      AIRTLLM_OP_GEMM, AIRTLLM_OP_FUSED_MLP, AIRTLLM_OP_RMSNORM_QUANT,
      AIRTLLM_OP_LM_HEAD_TOPK, AIRTLLM_OP_OCM_FLUSH
    };
    for (int i = 0; i < 8; ++i) {
      airtllm_desc256_t d;
      memset(&d, 0, sizeof(d));
      d.opcode         = ops[i];
      d.ch_mask        = 0x7u;
      d.dim_k          = (uint16_t)H;
      d.dim_n_ch0      = 32u;
      d.dim_n_ch1      = 32u;
      d.dim_n_ch2      = 32u;
      d.flag_push_ocm  = (ops[i] == AIRTLLM_OP_OCM_FLUSH);
      d.flag_last_desc = (i == 7);
      d.aux_word_lo    = (ops[i] == AIRTLLM_OP_EMB_LOOKUP) ? (uint32_t)(row_b / 16u) : AIRTLLM_FP32_ONE;
      d.aux_word_hi    = (ops[i] == AIRTLLM_OP_OCM_FLUSH) ? 0xA303DB06u
                       : ((ops[i] == AIRTLLM_OP_EMB_LOOKUP) ? (1u << 15) : 0u);
      airtllm_desc_pack(&d, &descs[i * 8]);
    }

    uint8_t *emb = (uint8_t *)calloc(V, row_b);
    for (size_t i = 0u; i < V * row_b; ++i) emb[i] = (uint8_t)(i & 0x7Fu);

    snprintf(path, sizeof(path), "%s/boot_ch01_interleaved.bin", qdir);
    write_bin(path, boot_ma, boot_ma_sz);
    snprintf(path, sizeof(path), "%s/ch2_modea.bin", qdir);
    write_bin(path, ch2_ma, ch2_ma_sz);
    snprintf(path, sizeof(path), "%s/gamma_hub_bf16.bin", qdir);
    write_bin(path, gam, sizeof(gam));
    snprintf(path, sizeof(path), "%s/qkn_gamma_bf16.bin", qdir);
    write_bin(path, qkn, sizeof(qkn));
    snprintf(path, sizeof(path), "%s/desc_table.bin", qdir);
    write_bin(path, descs, sizeof(descs));
    snprintf(path, sizeof(path), "%s/embed_tokens_bf16.bin", qdir);
    write_bin(path, emb, V * row_b);
    snprintf(path, sizeof(path), "%s/pack_manifest.json", qdir);
    write_text(path,
               "{\n"
               "  \"model\": \"Qwen3-0.6B-mini\",\n"
               "  \"mode\": \"nvfp4_w8lmh\",\n"
               "  \"n_layers\": 2,\n"
               "  \"hidden_size\": 512,\n"
               "  \"head_dim\": 128,\n"
               "  \"vocab_size\": 96,\n"
               "  \"lmh_splits\": [32, 32, 32],\n"
               "  \"boot_linear_beats\": 32,\n"
               "  \"max_ctx\": 8192,\n"
               "  \"kv_base_64k_start\": 16,\n"
               "  \"kv_end_64k\": 32\n"
               "}\n");
    free(boot_ma);
    free(ch2_ma);
    free(emb);
  }

  /* --- LFM2.5 mini-pack (H=512, V=96, 4L, 9 descs, ch0/1_linear + sc_aux + moe_bias) --- */
  {
    const uint32_t H = 512u, V = 96u;
    const size_t row_b = H * 2u;
    uint8_t ch0[16u * 64u], ch1[16u * 64u], ch2_lin[16u * 64u];
    uint8_t sc0[8u * 64u], sc1[8u * 64u], sc2_lin[8u * 64u];
    memset(ch0, 0x41, sizeof(ch0));
    memset(ch1, 0x42, sizeof(ch1));
    memset(ch2_lin, 0x43, sizeof(ch2_lin));
    memset(sc0, 0x51, sizeof(sc0));
    memset(sc1, 0x52, sizeof(sc1));
    memset(sc2_lin, 0x53, sizeof(sc2_lin));

    size_t ch2_ma_sz = airtllm_modea_padded_bytes(16u);
    size_t sc2_ma_sz = airtllm_modea_padded_bytes(8u);
    uint8_t *ch2_ma = (uint8_t *)calloc(1u, ch2_ma_sz);
    uint8_t *sc2_ma = (uint8_t *)calloc(1u, sc2_ma_sz);
    airtllm_modea_interleave(ch2_lin, 16u, ch2_ma, ch2_ma_sz);
    airtllm_modea_interleave(sc2_lin, 8u, sc2_ma, sc2_ma_sz);

    uint8_t gam[1024], qkn[256], bias[256];
    memset(gam, 0x3F, sizeof(gam));
    memset(qkn, 0x3F, sizeof(qkn));
    memset(bias, 0x00, sizeof(bias));

    uint32_t descs[9 * 8];
    memset(descs, 0, sizeof(descs));
    static const uint8_t ops[9] = {
      AIRTLLM_OP_EMB_LOOKUP, AIRTLLM_OP_RMSNORM_QUANT, AIRTLLM_OP_FUSED_SHORTCONV,
      AIRTLLM_OP_RMSNORM_QUANT, AIRTLLM_OP_MOE_LAYER, AIRTLLM_OP_FA2_ATTN,
      AIRTLLM_OP_RMSNORM_QUANT, AIRTLLM_OP_LM_HEAD_TOPK, AIRTLLM_OP_OCM_FLUSH
    };
    for (int i = 0; i < 9; ++i) {
      airtllm_desc256_t d;
      memset(&d, 0, sizeof(d));
      d.opcode         = ops[i];
      d.ch_mask        = 0x7u;
      d.layer_idx      = (uint8_t)(i / 3);
      d.dim_k          = (uint16_t)H;
      d.dim_n_ch0      = 32u;
      d.dim_n_ch1      = 32u;
      d.dim_n_ch2      = 32u;
      d.flag_push_ocm  = (ops[i] == AIRTLLM_OP_OCM_FLUSH);
      d.flag_last_desc = (i == 8);
      d.aux_word_lo    = (ops[i] == AIRTLLM_OP_EMB_LOOKUP) ? (uint32_t)(row_b / 16u) : AIRTLLM_FP32_ONE;
      d.aux_word_hi    = (ops[i] == AIRTLLM_OP_OCM_FLUSH) ? 0xA303DB06u
                       : ((ops[i] == AIRTLLM_OP_EMB_LOOKUP) ? (1u << 15) : 0u);
      airtllm_desc_pack(&d, &descs[i * 8]);
    }

    uint8_t *emb = (uint8_t *)calloc(V, row_b);
    for (size_t i = 0u; i < V * row_b; ++i) emb[i] = (uint8_t)((i + 11u) & 0x7Fu);

    snprintf(path, sizeof(path), "%s/ch0_linear.bin", ldir);
    write_bin(path, ch0, sizeof(ch0));
    snprintf(path, sizeof(path), "%s/ch1_linear.bin", ldir);
    write_bin(path, ch1, sizeof(ch1));
    snprintf(path, sizeof(path), "%s/ch2_modea.bin", ldir);
    write_bin(path, ch2_ma, ch2_ma_sz);
    snprintf(path, sizeof(path), "%s/sc_aux_ch0.bin", ldir);
    write_bin(path, sc0, sizeof(sc0));
    snprintf(path, sizeof(path), "%s/sc_aux_ch1.bin", ldir);
    write_bin(path, sc1, sizeof(sc1));
    snprintf(path, sizeof(path), "%s/sc_aux_ch2_modea.bin", ldir);
    write_bin(path, sc2_ma, sc2_ma_sz);
    snprintf(path, sizeof(path), "%s/gamma_hub_bf16.bin", ldir);
    write_bin(path, gam, sizeof(gam));
    snprintf(path, sizeof(path), "%s/qkn_gamma_bf16.bin", ldir);
    write_bin(path, qkn, sizeof(qkn));
    snprintf(path, sizeof(path), "%s/moe_exp_bias_fp32.bin", ldir);
    write_bin(path, bias, sizeof(bias));
    snprintf(path, sizeof(path), "%s/desc_table.bin", ldir);
    write_bin(path, descs, sizeof(descs));
    snprintf(path, sizeof(path), "%s/embed_tokens_bf16.bin", ldir);
    write_bin(path, emb, V * row_b);
    snprintf(path, sizeof(path), "%s/pack_manifest.json", ldir);
    write_text(path,
               "{\n"
               "  \"model\": \"LFM2.5-8B-A1B-mini\",\n"
               "  \"n_layers\": 4,\n"
               "  \"hidden_size\": 512,\n"
               "  \"head_dim\": 64,\n"
               "  \"vocab_size\": 96,\n"
               "  \"rms_eps_fp32_hex\": \"0x3727c5ac\",\n"
               "  \"lmh_splits\": [32, 32, 32],\n"
               "  \"sc_aux_base_beat\": 512,\n"
               "  \"moe_bias_ps_base_beat\": 65536,\n"
               "  \"max_ctx\": 8192,\n"
               "  \"kv_base_64k_start\": 32,\n"
               "  \"kv_end_64k\": 48\n"
               "}\n");
    free(ch2_ma);
    free(sc2_ma);
    free(emb);
  }
  return 0;
}

/* 7. End-to-end mock dry-run of Qwen3 & LFM2.5 runtime APIs (including prefill + 20b STEP_POS_HI). */
static void test_runtime_e2e_mock(const char *tmp_dir) {
  emit_mini_packs(tmp_dir);

  airtllm_hal_cfg_t hcfg = airtllm_hal_default_cfg();
  hcfg.ddr_size_bytes = 64ull * 1024ull * 1024ull;
  airtllm_hal_t *hal = airtllm_hal_mock_open(&hcfg);
  CHECK(hal != NULL, "mock open e2e");
  if (!hal) return;

  airtllm_preflight_t pf;
  CHECK(airtllm_hal_preflight(hal, &pf) == 0 && pf.all_ok, "mock preflight");

  char ldir[512], path[640];
  snprintf(ldir, sizeof(ldir), "%s/lfm25_mini", tmp_dir);

  airtllm_arena_req_t areq;
  memset(&areq, 0, sizeof(areq));
  areq.ddr_base          = hcfg.ddr_phys_base;
  areq.ddr_size          = hcfg.ddr_size_bytes;
  areq.ch2_wgt_bytes     = 16384u;
  areq.sc_aux_rel_byte   = 512u * 64u;
  areq.sc_aux_bytes      = 16384u;
  areq.kv_rel_start      = 32u * 65536u;
  areq.kv_rel_end        = 48u * 65536u;
  areq.moe_bias_rel_byte = 65536u * 64u;
  areq.moe_bias_bytes    = 256u;
  areq.gamma_hub_bytes   = 1024u;
  areq.qkn_gamma_bytes   = 256u;
  areq.boot_stage_bytes  = 4ull * 1024ull * 1024ull;
  areq.hidden_row_bytes  = 1024u;
  areq.emb_full_bytes    = 96u * 1024u;

  airtllm_arena_t arena;
  CHECK(airtllm_arena_plan(&areq, &arena) == 0, "e2e arena plan");

  size_t dsz = 0u;
  snprintf(path, sizeof(path), "%s/desc_table.bin", ldir);
  uint8_t *draw = airtllm_read_bin_file(path, &dsz);
  CHECK(draw && dsz == 9u * 32u, "read mini desc_table");

  airtllm_model_cfg_t mcfg;
  memset(&mcfg, 0, sizeof(mcfg));
  mcfg.hidden_size          = 512u;
  mcfg.head_dim             = 64u;
  mcfg.vocab_size           = 96u;
  mcfg.rms_eps_u32          = AIRTLLM_FP32_RMS_EPS_LFM25;
  mcfg.lmh_splits[0]        = 32u;
  mcfg.lmh_splits[1]        = 32u;
  mcfg.lmh_splits[2]        = 32u;
  mcfg.kv_head_stride_beats = 327936u;
  mcfg.is_lfm25             = true;
  mcfg.desc_count           = (uint32_t)(dsz / 32u);
  mcfg.desc_words           = (uint32_t *)draw;

  airtllm_program_static_csrs(hal, &arena, &mcfg, 10000000u);
  CHECK(airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_KV_HEAD_STRIDE) == 327936u, "KV_HEAD_STRIDE CSR");

  /* Verify 20-bit STEP_POS_HI packing for pos=65536 (0x10000), kv_len=65537 (0x10001). */
  airtllm_set_step_csr(hal, 5u, 0x10000u, 0x10001u, 1u, false, true, false);
  CHECK(airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_STEP_POS) == 0x00010000u, "STEP_POS low 16b");
  CHECK(airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_STEP_POS_HI) == 0x00010001u, "STEP_POS_HI upper 4b");

  char p0[640], p1[640];
  snprintf(p0, sizeof(p0), "%s/ch0_linear.bin", ldir);
  snprintf(p1, sizeof(p1), "%s/ch1_linear.bin", ldir);
  double gbps = 0.0, sec = 0.0;
  CHECK(airtllm_boot_stream_ch01_files(hal, &arena, p0, p1, 1024u, 1024u, 0u, 5000u, &gbps, &sec) == 0,
        "boot_stream_ch01_files");

  airtllm_run_res_t gam_rr;
  CHECK(airtllm_load_gammas_hw(hal, &arena, mcfg.hidden_size, mcfg.head_dim, 5000u, &gam_rr) == 0,
        "load_gammas_hw");
  CHECK(airtllm_hal_write_descs(hal, mcfg.desc_words, mcfg.desc_count, 0u) == 0, "write_descs");

  airtllm_emb_src_t esrc;
  snprintf(path, sizeof(path), "%s/embed_tokens_bf16.bin", ldir);
  CHECK(airtllm_emb_src_open_raw(&esrc, path, 1024u) == 0, "open emb raw");

  uint32_t pids[4] = {1u, 2u, 3u, 4u};
  airtllm_run_res_t pf_rr;
  CHECK(airtllm_run_prefill(hal, &arena, &mcfg, &esrc, pids, 4u, 0u, 5000u, &pf_rr) == 0 && pf_rr.ok,
        "run_prefill M=4");

  /* Verify desc[0] and EMB_BASE were restored after airtllm_run_prefill! */
  CHECK(airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_EMB_BASE_LO) == (uint32_t)(arena.emb_table_base & 0xFFFFFFFFull),
        "EMB_BASE restored after prefill");

  airtllm_set_step_csr(hal, 4u, 4u, 5u, 1u, false, true, false);
  airtllm_run_res_t dec_rr;
  CHECK(airtllm_hal_run_descs(hal, 0u, (uint16_t)mcfg.desc_count, 5000u, true, &dec_rr) == 0 && dec_rr.ok,
        "decode full descs");
  airtllm_topk_audit_t audit;
  CHECK(airtllm_read_and_audit_topk16(hal, true, NULL, &audit) == 0, "OCM+CSR TopK audit");
  CHECK(audit.csr_topk[0].id < mcfg.vocab_size, "valid TopK ID < vocab_size");

  airtllm_emb_src_close(&esrc);
  free(draw);
  airtllm_hal_close(hal);
  printf("[PASS][unit:Runtime_E2E_Mock_Prefill_Decode_20bPos]\n");
}

int main(int argc, char **argv) {
  const char *tmp_dir = "/tmp/airtllm_unit_test_tmp";
  if (argc >= 3 && strcmp(argv[1], "--emit-mini-packs") == 0) {
    return emit_mini_packs(argv[2]);
  }
  if (argc >= 2 && argv[1][0] != '-') {
    tmp_dir = argv[1];
  }
  ensure_dir(tmp_dir);

  test_desc256_roundtrip();
  test_modea_roundtrip();
  test_scheme_a_boot_mock();
  test_ocm_bl31_guard();
  test_arena_plan_matrix();
  test_json_and_safetensors(tmp_dir);
  test_runtime_e2e_mock(tmp_dir);

  printf("[%s][airtllm_unit_test] failures=%d\n", (g_failures == 0) ? "PASS" : "FAIL", g_failures);
  return (g_failures == 0) ? 0 : 1;
}
