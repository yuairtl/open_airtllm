#ifndef AIRTLLM_JSON_H
#define AIRTLLM_JSON_H

#include "airtllm_abi.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Load entire text file (NUL-terminated, caller frees) */
char *airtllm_read_text_file(const char *path, size_t *out_len);

/* Load entire binary file (caller frees) */
uint8_t *airtllm_read_bin_file(const char *path, size_t *out_len);

/* Minimal JSON extractors matching pack_manifest.json & trace_summary.json */
bool airtllm_json_get_u64(const char *json, const char *key, uint64_t *out_val);
bool airtllm_json_get_hex_u32(const char *json, const char *key, uint32_t *out_val);
bool airtllm_json_get_str(const char *json, const char *key, char *out_buf, size_t out_cap);
size_t airtllm_json_get_u32_array(const char *json, const char *key,
                                  uint32_t *out_arr, size_t max_elems);

/* Parse single 16-entry TopK array for a named key (e.g., "pos0_global_topk") */
size_t airtllm_json_parse_topk_key(const char *json, const char *key,
                                   airtllm_topk_entry_t out_topk[16]);

/* Parse all "global_topk" occurrences (optionally starting after section_key such as "gen_steps").
 * Returns number of steps parsed (up to max_steps). */
size_t airtllm_json_parse_all_global_topks(const char *json, const char *section_key,
                                           airtllm_topk_entry_t (*out_steps)[16],
                                           size_t max_steps);

/* Locate tensor byte offset & byte length inside a HuggingFace .safetensors file */
bool airtllm_safetensors_locate(const char *st_path, const char *tensor_name,
                                uint64_t *out_file_off, uint64_t *out_byte_len);

#ifdef __cplusplus
}
#endif

#endif /* AIRTLLM_JSON_H */
