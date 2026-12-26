#ifndef AIRTLLM_HAL_H
#define AIRTLLM_HAL_H

#include "airtllm_abi.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct airtllm_hal airtllm_hal_t;

typedef struct {
  uint64_t csr_phys_base;      /* default AIRTLLM_PHYS_CSR_BASE (0xA0000000) */
  uint64_t gpio_phys_base;     /* default AIRTLLM_PHYS_GPIO_STATUS_BASE (0xA0020000) */
  uint64_t ocm_phys_base;      /* default AIRTLLM_OCM_SAFE_BASE (0x00FFFC0000) */
  uint64_t ddr_phys_base;      /* default AIRTLLM_DEFAULT_DDR_HIGH_BASE (0x0800000000) */
  uint64_t ddr_size_bytes;     /* reserved PS-DDR4 arena size (must be >= 16 MiB, 16 KiB aligned) */
  double   clk_hp_mhz;         /* default 225.000 MHz (matches R19B-0PB silicon signoff) */
  const char *udmabuf_dev;     /* optional /dev/udmabuf0 (NULL -> /dev/mem O_SYNC) */
  bool     fix_afifs_128b;     /* default false (read-only check); true -> write 128b width if wrong */
  bool     verbose;
} airtllm_hal_cfg_t;

typedef struct {
  bool     fpga_operating;
  uint32_t gpio_mig_calib;     /* bit0=mig0_calib, bit1=mig1_calib; expect 0x3 */
  uint32_t afifs_rd_width[4];  /* 0=128b, 1=64b, 2=32b for HP0..HP3 */
  uint32_t afifs_wr_width[4];  /* 0=128b, 1=64b, 2=32b for HP0..HP3 */
  bool     afifs_all_128b;
  uint32_t csr_version;
  uint32_t csr_hw_caps;
  bool     desc_ram_rw_ok;
  bool     soft_rst_ok;
  bool     all_ok;
} airtllm_preflight_t;

typedef struct {
  bool     ok;
  bool     timeout;
  uint32_t status;
  uint32_t err_detail;
  uint64_t perf_cyc;           /* 64-bit HW clk_hp cycles from PERF_CYC_LO/HI */
  uint32_t perf_dsp_act;
  uint32_t perf_dma_stall;
  uint32_t perf_ch2_wait;
  uint32_t perf_nq_cyc;
  double   wall_ms;            /* CLOCK_MONOTONIC host wall-clock latency */
} airtllm_run_res_t;

typedef struct {
  void     (*close)(airtllm_hal_t *hal);
  uint32_t (*csr_rd32)(airtllm_hal_t *hal, uint16_t off);
  void     (*csr_wr32)(airtllm_hal_t *hal, uint16_t off, uint32_t val);
  uint32_t (*gpio_rd32)(airtllm_hal_t *hal);
  int      (*afifs_check)(airtllm_hal_t *hal, bool fix_128b,
                          uint32_t rd_w[4], uint32_t wr_w[4]);
  int      (*ddr_write)(airtllm_hal_t *hal, uint64_t phys_addr,
                        const void *src, size_t nbytes);
  int      (*ddr_read)(airtllm_hal_t *hal, uint64_t phys_addr,
                       void *dst, size_t nbytes);
  int      (*ocm_read)(airtllm_hal_t *hal, uint32_t ocm_off,
                       void *dst, size_t nbytes);
  int      (*ocm_write)(airtllm_hal_t *hal, uint32_t ocm_off,
                        const void *src, size_t nbytes);
  /* Optional hook for mock backend to execute descriptors synchronously on CTRL_START */
  int      (*wait_irq_or_done)(airtllm_hal_t *hal, uint32_t timeout_ms,
                               airtllm_run_res_t *out_res);
  bool     (*is_mock)(airtllm_hal_t *hal);
  /* Optional mock inspection hook for Scheme-A MIG0/MIG1 verification */
  int      (*mock_read_mig_linear)(airtllm_hal_t *hal, int ch,
                                   uint64_t byte_off, void *dst, size_t nbytes);
} airtllm_hal_ops_t;

struct airtllm_hal {
  const airtllm_hal_ops_t *ops;
  airtllm_hal_cfg_t        cfg;
  void                    *priv;
};

static inline airtllm_hal_cfg_t airtllm_hal_default_cfg(void) {
  airtllm_hal_cfg_t c;
  memset(&c, 0, sizeof(c));
  c.csr_phys_base  = AIRTLLM_PHYS_CSR_BASE;
  c.gpio_phys_base = AIRTLLM_PHYS_GPIO_STATUS_BASE;
  c.ocm_phys_base  = AIRTLLM_OCM_SAFE_BASE;
  c.ddr_phys_base  = AIRTLLM_DEFAULT_DDR_HIGH_BASE;
  c.ddr_size_bytes = 0x180000000ull; /* 6 GiB DDR_HIGH default on 8 GiB F002 */
  c.clk_hp_mhz     = 225.0;
  c.udmabuf_dev    = NULL;
  c.fix_afifs_128b = false;
  c.verbose        = false;
  return c;
}

/* Open real ZynqMP Linux HAL (/dev/mem O_SYNC or udmabuf) */
airtllm_hal_t *airtllm_hal_linux_open(const airtllm_hal_cfg_t *cfg);

/* Open host software-mock HAL (for x86_64 & offline bit-exact self-tests) */
airtllm_hal_t *airtllm_hal_mock_open(const airtllm_hal_cfg_t *cfg);

/* Convenience helpers */
void     airtllm_hal_close(airtllm_hal_t *hal);
uint32_t airtllm_hal_csr_rd32(airtllm_hal_t *hal, uint16_t off);
void     airtllm_hal_csr_wr32(airtllm_hal_t *hal, uint16_t off, uint32_t val);
int      airtllm_hal_ddr_write(airtllm_hal_t *hal, uint64_t phys_addr, const void *src, size_t nbytes);
int      airtllm_hal_ddr_read(airtllm_hal_t *hal, uint64_t phys_addr, void *dst, size_t nbytes);
int      airtllm_hal_ocm_read(airtllm_hal_t *hal, uint32_t ocm_off, void *dst, size_t nbytes);
int      airtllm_hal_ocm_write(airtllm_hal_t *hal, uint32_t ocm_off, const void *src, size_t nbytes);
int      airtllm_hal_write_descs(airtllm_hal_t *hal, const uint32_t *words, size_t n_descs, uint16_t start_idx);
int      airtllm_hal_run_descs(airtllm_hal_t *hal, uint16_t desc_start, uint16_t desc_cnt,
                               uint32_t timeout_ms, bool clear_irq_after, airtllm_run_res_t *out_res);
int      airtllm_hal_preflight(airtllm_hal_t *hal, airtllm_preflight_t *out);
void     airtllm_hal_print_preflight(const airtllm_preflight_t *pf);

#ifdef __cplusplus
}
#endif

#endif /* AIRTLLM_HAL_H */
