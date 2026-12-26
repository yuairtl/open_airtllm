#include "airtllm_json.h"

#include <ctype.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint8_t *read_file_internal(const char *path, bool nul_term, size_t *out_len) {
  if (out_len != NULL) *out_len = 0u;
  if (path == NULL || path[0] == '\0') return NULL;

  FILE *fp = fopen(path, "rb");
  if (fp == NULL) return NULL;

  size_t cap = 4096u;
  if (fseek(fp, 0, SEEK_END) == 0) {
    long sz = ftell(fp);
    if (sz > 0) {
      cap = (size_t)sz + (nul_term ? 1u : 0u);
    }
    rewind(fp);
  }

  size_t alloc_sz = cap + (nul_term ? 1u : 0u);
  if (alloc_sz == 0u) alloc_sz = 1u;
  uint8_t *buf = (uint8_t *)malloc(alloc_sz);
  if (buf == NULL) {
    fclose(fp);
    return NULL;
  }

  size_t len = 0u;
  for (;;) {
    if (len + (nul_term ? 1u : 0u) >= alloc_sz) {
      size_t next_cap = alloc_sz * 2u;
      if (next_cap < alloc_sz) {
        free(buf);
        fclose(fp);
        return NULL;
      }
      uint8_t *nb = (uint8_t *)realloc(buf, next_cap);
      if (nb == NULL) {
        free(buf);
        fclose(fp);
        return NULL;
      }
      buf = nb;
      alloc_sz = next_cap;
    }
    size_t avail = alloc_sz - len - (nul_term ? 1u : 0u);
    size_t n = fread(buf + len, 1u, avail, fp);
    len += n;
    if (n < avail) {
      if (ferror(fp)) {
        free(buf);
        fclose(fp);
        return NULL;
      }
      break;
    }
  }
  fclose(fp);

  if (nul_term) buf[len] = '\0';
  if (out_len != NULL) *out_len = len;
  return buf;
}

char *airtllm_read_text_file(const char *path, size_t *out_len) {
  return (char *)read_file_internal(path, true, out_len);
}

uint8_t *airtllm_read_bin_file(const char *path, size_t *out_len) {
  return read_file_internal(path, false, out_len);
}

static const char *skip_ws(const char *p) {
  while (*p != '\0' && isspace((unsigned char)*p)) ++p;
  return p;
}

/* Scan JSON text starting at `start` (up to `end` if non-NULL) for object key `"key":`
 * and return pointer to the first non-whitespace char of its value, or NULL if not found. */
static const char *find_json_key_val_range(const char *start, const char *end, const char *key) {
  if (start == NULL || key == NULL || key[0] == '\0') return NULL;
  size_t klen = strlen(key);
  const char *p = start;

  while (*p != '\0' && (end == NULL || p < end)) {
    if (*p != '"') {
      ++p;
      continue;
    }
    const char *str_beg = p + 1;
    const char *q = str_beg;
    bool has_escape = false;
    while (*q != '\0' && (end == NULL || q < end) && *q != '"') {
      if (*q == '\\') {
        has_escape = true;
        ++q;
        if (*q == '\0' || (end != NULL && q >= end)) break;
      }
      ++q;
    }
    if (*q != '"' || (end != NULL && q >= end)) break;
    size_t slen = (size_t)(q - str_beg);
    const char *after = skip_ws(q + 1);
    if (!has_escape && slen == klen && memcmp(str_beg, key, klen) == 0 &&
        (end == NULL || after < end) && *after == ':') {
      after = skip_ws(after + 1);
      if (end != NULL && after >= end) return NULL;
      return after;
    }
    p = q + 1;
  }
  return NULL;
}

/* Given pointer `p` to an opening '[' or '{', return pointer to one past its matching
 * closing ']' or '}', respecting JSON string literals. Returns NULL if malformed. */
static const char *find_container_end(const char *p) {
  if (p == NULL || (*p != '[' && *p != '{')) return NULL;
  char open_c = *p;
  char close_c = (open_c == '[') ? ']' : '}';
  int depth = 0;
  bool in_str = false;

  while (*p != '\0') {
    char c = *p++;
    if (in_str) {
      if (c == '\\') {
        if (*p == '\0') return NULL;
        ++p;
      } else if (c == '"') {
        in_str = false;
      }
      continue;
    }
    if (c == '"') {
      in_str = true;
    } else if (c == open_c) {
      ++depth;
    } else if (c == close_c) {
      --depth;
      if (depth == 0) return p;
    }
  }
  return NULL;
}

static bool parse_u64_token(const char *p, int base, uint64_t *out_val, const char **out_end) {
  if (p == NULL || out_val == NULL) return false;
  p = skip_ws(p);
  if (*p == '\0' || *p == '-') return false;
  if (base == 10 && !isdigit((unsigned char)*p)) return false;
  if (base == 16 && !isxdigit((unsigned char)*p)) return false;
  errno = 0;
  char *ep = NULL;
  unsigned long long v = strtoull(p, &ep, base);
  if (ep == p || errno == ERANGE) return false;
  *out_val = (uint64_t)v;
  if (out_end != NULL) *out_end = ep;
  return true;
}

bool airtllm_json_get_u64(const char *json, const char *key, uint64_t *out_val) {
  if (out_val == NULL) return false;
  const char *p = find_json_key_val_range(json, NULL, key);
  if (p == NULL) return false;
  return parse_u64_token(p, 10, out_val, NULL);
}

bool airtllm_json_get_hex_u32(const char *json, const char *key, uint32_t *out_val) {
  if (out_val == NULL) return false;
  const char *p = find_json_key_val_range(json, NULL, key);
  if (p == NULL) return false;
  uint64_t v = 0ull;
  if (*p == '"') {
    ++p;
    p = skip_ws(p);
    if (p[0] == '0' && (p[1] == 'x' || p[1] == 'X')) p += 2;
    const char *ep = NULL;
    if (!parse_u64_token(p, 16, &v, &ep)) return false;
    ep = skip_ws(ep);
    if (*ep != '"') return false;
  } else {
    int base = 10;
    if (p[0] == '0' && (p[1] == 'x' || p[1] == 'X')) {
      p += 2;
      base = 16;
    }
    if (!parse_u64_token(p, base, &v, NULL)) return false;
  }
  if (v > 0xFFFFFFFFull) return false;
  *out_val = (uint32_t)v;
  return true;
}

bool airtllm_json_get_str(const char *json, const char *key, char *out_buf, size_t out_cap) {
  if (out_buf == NULL || out_cap == 0u) return false;
  out_buf[0] = '\0';
  const char *p = find_json_key_val_range(json, NULL, key);
  if (p == NULL || *p != '"') return false;
  ++p;
  size_t pos = 0u;
  while (*p != '\0' && *p != '"') {
    char c = *p++;
    if (c == '\\') {
      if (*p == '\0') return false;
      char esc = *p++;
      switch (esc) {
        case '"':  c = '"';  break;
        case '\\': c = '\\'; break;
        case '/':  c = '/';  break;
        case 'n':  c = '\n'; break;
        case 'r':  c = '\r'; break;
        case 't':  c = '\t'; break;
        default:   c = esc;  break;
      }
    }
    if (pos + 1u < out_cap) {
      out_buf[pos++] = c;
    }
  }
  if (*p != '"') return false;
  out_buf[pos] = '\0';
  return true;
}

size_t airtllm_json_get_u32_array(const char *json, const char *key,
                                  uint32_t *out_arr, size_t max_elems) {
  if (out_arr == NULL || max_elems == 0u) return 0u;
  const char *p = find_json_key_val_range(json, NULL, key);
  if (p == NULL || *p != '[') return 0u;
  ++p;
  size_t count = 0u;
  while (*p != '\0' && count < max_elems) {
    p = skip_ws(p);
    if (*p == ']' || *p == '\0') break;
    uint64_t v = 0ull;
    const char *ep = NULL;
    if (!parse_u64_token(p, 10, &v, &ep)) break;
    out_arr[count++] = (uint32_t)v;
    p = skip_ws(ep);
    if (*p == ',') {
      ++p;
    } else if (*p == ']') {
      break;
    } else {
      break;
    }
  }
  return count;
}

static size_t parse_topk_array_at(const char *arr_start, airtllm_topk_entry_t out_topk[16]) {
  if (arr_start == NULL || *arr_start != '[' || out_topk == NULL) return 0u;
  const char *arr_end = find_container_end(arr_start);
  const char *p = arr_start + 1;
  size_t count = 0u;

  while (*p != '\0' && (arr_end == NULL || p < arr_end) && count < 16u) {
    p = skip_ws(p);
    if (*p == ']' || *p == '\0' || (arr_end != NULL && p >= arr_end)) break;
    if (*p != '[') {
      ++p;
      continue;
    }
    ++p;
    uint64_t id_v = 0ull;
    uint64_t sc_v = 0ull;
    const char *ep = NULL;
    if (!parse_u64_token(p, 10, &id_v, &ep)) break;
    p = skip_ws(ep);
    if (*p != ',') break;
    p = skip_ws(p + 1);
    if (*p == '"') {
      ++p;
      if (p[0] == '0' && (p[1] == 'x' || p[1] == 'X')) p += 2;
      if (!parse_u64_token(p, 16, &sc_v, &ep)) break;
      p = skip_ws(ep);
      if (*p != '"') break;
      ep = p + 1;
    } else if (p[0] == '0' && (p[1] == 'x' || p[1] == 'X')) {
      if (!parse_u64_token(p + 2, 16, &sc_v, &ep)) break;
    } else {
      if (!parse_u64_token(p, 10, &sc_v, &ep)) break;
    }
    p = skip_ws(ep);
    if (*p != ']') break;
    ++p;

    out_topk[count].id = (uint32_t)id_v;
    out_topk[count].score_u32 = (uint32_t)sc_v;
    ++count;

    p = skip_ws(p);
    if (*p == ',') ++p;
  }
  return count;
}

size_t airtllm_json_parse_topk_key(const char *json, const char *key,
                                   airtllm_topk_entry_t out_topk[16]) {
  if (json == NULL || key == NULL || out_topk == NULL) return 0u;
  const char *p = find_json_key_val_range(json, NULL, key);
  if (p == NULL || *p != '[') return 0u;
  return parse_topk_array_at(p, out_topk);
}

size_t airtllm_json_parse_all_global_topks(const char *json, const char *section_key,
                                           airtllm_topk_entry_t (*out_steps)[16],
                                           size_t max_steps) {
  if (json == NULL || out_steps == NULL || max_steps == 0u) return 0u;
  const char *scan_beg = json;
  const char *scan_end = NULL;

  if (section_key != NULL && section_key[0] != '\0') {
    const char *sec = find_json_key_val_range(json, NULL, section_key);
    if (sec == NULL) return 0u;
    scan_beg = sec;
    if (*sec == '[' || *sec == '{') {
      scan_end = find_container_end(sec);
    }
  }

  size_t n_steps = 0u;
  const char *cur = scan_beg;
  while (n_steps < max_steps) {
    const char *val = find_json_key_val_range(cur, scan_end, "global_topk");
    if (val == NULL) break;
    if (*val == '[') {
      size_t got = parse_topk_array_at(val, out_steps[n_steps]);
      if (got > 0u) ++n_steps;
      const char *arr_end = find_container_end(val);
      cur = (arr_end != NULL) ? arr_end : (val + 1);
    } else {
      cur = val + 1;
    }
  }
  return n_steps;
}

bool airtllm_safetensors_locate(const char *st_path, const char *tensor_name,
                                uint64_t *out_file_off, uint64_t *out_byte_len) {
  if (st_path == NULL || tensor_name == NULL ||
      out_file_off == NULL || out_byte_len == NULL) {
    return false;
  }

  FILE *fp = fopen(st_path, "rb");
  if (fp == NULL) return false;

  uint8_t len_raw[8];
  if (fread(len_raw, 1u, 8u, fp) != 8u) {
    fclose(fp);
    return false;
  }
  uint64_t hdr_len = 0ull;
  for (int i = 0; i < 8; ++i) {
    hdr_len |= ((uint64_t)len_raw[i]) << (i * 8);
  }
  /* Guard against corrupt/absurd header lengths (> 64 MiB) */
  if (hdr_len == 0ull || hdr_len > (64ull * 1024ull * 1024ull)) {
    fclose(fp);
    return false;
  }

  char *hdr = (char *)malloc((size_t)hdr_len + 1u);
  if (hdr == NULL) {
    fclose(fp);
    return false;
  }
  if (fread(hdr, 1u, (size_t)hdr_len, fp) != (size_t)hdr_len) {
    free(hdr);
    fclose(fp);
    return false;
  }
  hdr[hdr_len] = '\0';
  fclose(fp);

  bool ok = false;
  const char *t_obj = find_json_key_val_range(hdr, hdr + hdr_len, tensor_name);
  if (t_obj != NULL && *t_obj == '{') {
    const char *t_end = find_container_end(t_obj);
    const char *offs = find_json_key_val_range(t_obj, t_end, "data_offsets");
    if (offs != NULL && *offs == '[') {
      uint64_t d_start = 0ull;
      uint64_t d_end = 0ull;
      const char *ep = NULL;
      if (parse_u64_token(offs + 1, 10, &d_start, &ep)) {
        ep = skip_ws(ep);
        if (*ep == ',') {
          const char *ep2 = NULL;
          if (parse_u64_token(ep + 1, 10, &d_end, &ep2)) {
            ep2 = skip_ws(ep2);
            if (*ep2 == ']' && d_end >= d_start) {
              *out_file_off = 8ull + hdr_len + d_start;
              *out_byte_len = d_end - d_start;
              ok = true;
            }
          }
        }
      }
    }
  }

  free(hdr);
  return ok;
}
