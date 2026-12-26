#ifndef AIRTLLM_BFP41_REF_H
#define AIRTLLM_BFP41_REF_H

#include "airtllm_abi.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Bit-exact FP32/BF16/BFP41 hardware reference math (0-ULP vs airtllm_v3 RTL) */
uint32_t airtllm_fp32_flush_daz(uint32_t u);
bool     airtllm_fp32_is_nan(uint32_t u);
uint32_t airtllm_fp32_ulp_diff(uint32_t a, uint32_t b);
bool     airtllm_fp32_gt_hw(uint32_t lhs, uint32_t rhs);
uint32_t airtllm_bf16_to_fp32(uint16_t b);
uint16_t airtllm_fp32_to_bf16_rne(uint32_t x);
uint32_t airtllm_fp32_add_hw(uint32_t a, uint32_t b);
uint32_t airtllm_fp32_mul_hw(uint32_t a, uint32_t b);
uint32_t airtllm_fp32_bf16_mul_hw(uint32_t a_fp32, uint16_t b_bf16);
uint32_t airtllm_fp32_rsqrt_hw(uint32_t x);
uint32_t airtllm_fp32_rcp_hw(uint32_t x);
int32_t  airtllm_fp32_to_i32_rne_hw(uint32_t x);
uint32_t airtllm_fp8_e4m3_to_fp32(uint8_t b);

/* Bit-exact R06-A 48-lane BFP41 golden reference for 3-channel K=1024, N=32/ch NVFP4
 * smoke pipeline: EMB_LOOKUP(BF16) -> RMSNORM_QUANT(8-way SoS, PURE_A8) -> LM_HEAD_TOPK -> TopK-16.
 * Mirrors sim/fullchip/tb_w3_top_smoke.cpp::compute_smoke_golden_topk16 bit-for-bit! */
void airtllm_compute_smoke_golden_topk16(const uint16_t *emb_bf16_1024,
                                         const uint16_t *gamma_bf16_1024,
                                         const uint8_t *w_dp_ch0_18432b,
                                         const uint8_t *w_dp_ch1_18432b,
                                         const uint8_t *w_dp_ch2_18432b,
                                         uint32_t tscale_u32,
                                         uint32_t vocab_size,
                                         airtllm_topk_entry_t out_topk16[16]);

#ifdef __cplusplus
}
#endif

#endif /* AIRTLLM_BFP41_REF_H */
