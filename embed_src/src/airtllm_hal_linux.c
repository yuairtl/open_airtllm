#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif

#include "airtllm_hal.h"

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

#define AIRTLLM_LINUX_DDR_WIN_BYTES (16ull * 1024ull * 1024ull)
#define AIRTLLM_LINUX_AFIFS_MAP_SZ  4096u

typedef struct {
  int       mem_fd;
  int       udmabuf_fd;
  bool      use_udmabuf;
  size_t    page_size;
  void     *csr_map;
  void     *gpio_map;
  void     *ocm_map;
  void     *ddr_win_map;
  uint64_t  ddr_win_base;
  size_t    ddr_win_size;
} airtllm_linux_priv_t;

static inline void airtllm_mb(void) {
#if defined(__aarch64__)
  __asm__ volatile("dsb sy" ::: "memory");
#else
  __sync_synchronize();
#endif
}

static inline double timespec_diff_ms(const struct timespec *a, const struct timespec *b) {
  double sec = (double)(b->tv_sec - a->tv_sec);
  double nsec = (double)(b->tv_nsec - a->tv_nsec);
  return sec * 1000.0 + nsec * 1e-6;
}

/* Alignment-safe MMIO copies avoid SIGBUS on ARM64 Device-nGnRnE /dev/mem O_SYNC maps. */
static void mmio_copy_to_io(volatile uint8_t *dst, const uint8_t *src, size_t nbytes) {
  size_t i = 0u;
  while (i < nbytes && (((uintptr_t)(dst + i) & 7u) != 0u)) {
    dst[i] = src[i];
    ++i;
  }
  while (i + 8u <= nbytes) {
    uint64_t v = 0ull;
    memcpy(&v, src + i, 8u);
    *(volatile uint64_t *)(dst + i) = v;
    i += 8u;
  }
  while (i + 4u <= nbytes) {
    uint32_t v = 0u;
    memcpy(&v, src + i, 4u);
    *(volatile uint32_t *)(dst + i) = v;
    i += 4u;
  }
  while (i < nbytes) {
    dst[i] = src[i];
    ++i;
  }
  airtllm_mb();
}

static void mmio_copy_from_io(uint8_t *dst, const volatile uint8_t *src, size_t nbytes) {
  size_t i = 0u;
  airtllm_mb();
  while (i < nbytes && (((uintptr_t)(src + i) & 7u) != 0u)) {
    dst[i] = src[i];
    ++i;
  }
  while (i + 8u <= nbytes) {
    uint64_t v = *(const volatile uint64_t *)(src + i);
    memcpy(dst + i, &v, 8u);
    i += 8u;
  }
  while (i + 4u <= nbytes) {
    uint32_t v = *(const volatile uint32_t *)(src + i);
    memcpy(dst + i, &v, 4u);
    i += 4u;
  }
  while (i < nbytes) {
    dst[i] = src[i];
    ++i;
  }
}

static int linux_map_ddr_window(airtllm_hal_t *hal, uint64_t phys_addr) {
  airtllm_linux_priv_t *p = (airtllm_linux_priv_t *)hal->priv;
  uint64_t ddr_base = hal->cfg.ddr_phys_base;
  uint64_t ddr_end = ddr_base + hal->cfg.ddr_size_bytes;
  if (phys_addr < ddr_base || phys_addr >= ddr_end) return -1;

  if (p->ddr_win_map != NULL &&
      phys_addr >= p->ddr_win_base &&
      phys_addr < p->ddr_win_base + (uint64_t)p->ddr_win_size) {
    return 0;
  }

  if (p->ddr_win_map != NULL) {
    munmap(p->ddr_win_map, p->ddr_win_size);
    p->ddr_win_map = NULL;
    p->ddr_win_base = 0ull;
    p->ddr_win_size = 0u;
  }

  uint64_t rel = phys_addr - ddr_base;
  uint64_t win_rel = rel & ~(AIRTLLM_LINUX_DDR_WIN_BYTES - 1ull);
  uint64_t win_base = ddr_base + win_rel;
  uint64_t rem = ddr_end - win_base;
  size_t win_sz = (rem > AIRTLLM_LINUX_DDR_WIN_BYTES)
                      ? (size_t)AIRTLLM_LINUX_DDR_WIN_BYTES
                      : (size_t)rem;
  uint64_t pg = (uint64_t)p->page_size;
  if ((win_base & (pg - 1ull)) != 0ull) {
    uint64_t aligned = win_base & ~(pg - 1ull);
    win_sz += (size_t)(win_base - aligned);
    win_base = aligned;
  }
  win_sz = (size_t)airtllm_align_up_u64((uint64_t)win_sz, pg);

  int fd = p->use_udmabuf ? p->udmabuf_fd : p->mem_fd;
  off_t map_off = p->use_udmabuf ? (off_t)(win_base - ddr_base) : (off_t)win_base;
  void *m = mmap(NULL, win_sz, PROT_READ | PROT_WRITE, MAP_SHARED, fd, map_off);
  if (m == MAP_FAILED) {
    fprintf(stderr, "[HAL-LINUX] mmap DDR window 0x%llx (%zu B) failed: %s\n",
            (unsigned long long)win_base, win_sz, strerror(errno));
    return -1;
  }
  p->ddr_win_map = m;
  p->ddr_win_base = win_base;
  p->ddr_win_size = win_sz;
  return 0;
}

static void linux_close(airtllm_hal_t *hal) {
  if (hal == NULL) return;
  airtllm_linux_priv_t *p = (airtllm_linux_priv_t *)hal->priv;
  if (p != NULL) {
    if (p->ddr_win_map != NULL) munmap(p->ddr_win_map, p->ddr_win_size);
    if (p->ocm_map != NULL) munmap(p->ocm_map, (size_t)AIRTLLM_OCM_SAFE_SIZE);
    if (p->gpio_map != NULL) munmap(p->gpio_map, (size_t)AIRTLLM_PHYS_GPIO_STATUS_SIZE);
    if (p->csr_map != NULL) munmap(p->csr_map, (size_t)AIRTLLM_PHYS_CSR_SIZE);
    if (p->udmabuf_fd >= 0) close(p->udmabuf_fd);
    if (p->mem_fd >= 0) close(p->mem_fd);
    free(p);
  }
  free(hal);
}

static uint32_t linux_csr_rd32(airtllm_hal_t *hal, uint16_t off) {
  airtllm_linux_priv_t *p = (airtllm_linux_priv_t *)hal->priv;
  if ((uint64_t)off + 4ull > AIRTLLM_PHYS_CSR_SIZE || (off & 3u) != 0u) return 0u;
  airtllm_mb();
  uint32_t val = *(const volatile uint32_t *)((const volatile uint8_t *)p->csr_map + off);
  airtllm_mb();
  return val;
}

static void linux_csr_wr32(airtllm_hal_t *hal, uint16_t off, uint32_t val) {
  airtllm_linux_priv_t *p = (airtllm_linux_priv_t *)hal->priv;
  if ((uint64_t)off + 4ull > AIRTLLM_PHYS_CSR_SIZE || (off & 3u) != 0u) return;
  airtllm_mb();
  *(volatile uint32_t *)((volatile uint8_t *)p->csr_map + off) = val;
  airtllm_mb();
}

static uint32_t linux_gpio_rd32(airtllm_hal_t *hal) {
  airtllm_linux_priv_t *p = (airtllm_linux_priv_t *)hal->priv;
  airtllm_mb();
  uint32_t val = *(const volatile uint32_t *)p->gpio_map;
  airtllm_mb();
  return val;
}

static int linux_afifs_check(airtllm_hal_t *hal, bool fix_128b,
                             uint32_t rd_w[4], uint32_t wr_w[4]) {
  static const uint64_t afifs_bases[4] = {
    ZYNQMP_AFIFS_HP0_BASE, ZYNQMP_AFIFS_HP1_BASE,
    ZYNQMP_AFIFS_HP2_BASE, ZYNQMP_AFIFS_HP3_BASE
  };
  airtllm_linux_priv_t *p = (airtllm_linux_priv_t *)hal->priv;
  int rc = 0;

  for (int i = 0; i < 4; ++i) {
    rd_w[i] = 3u;
    wr_w[i] = 3u;
    void *m = mmap(NULL, AIRTLLM_LINUX_AFIFS_MAP_SZ, PROT_READ | PROT_WRITE,
                   MAP_SHARED, p->mem_fd, (off_t)afifs_bases[i]);
    if (m == MAP_FAILED) {
      fprintf(stderr, "[HAL-LINUX] mmap AFIFS HP%d (0x%llx) failed: %s\n",
              i, (unsigned long long)afifs_bases[i], strerror(errno));
      rc = -1;
      continue;
    }
    volatile uint32_t *rd_reg = (volatile uint32_t *)((volatile uint8_t *)m + ZYNQMP_AFIFS_RDCTRL_OFF);
    volatile uint32_t *wr_reg = (volatile uint32_t *)((volatile uint8_t *)m + ZYNQMP_AFIFS_WRCTRL_OFF);
    airtllm_mb();
    uint32_t rval = *rd_reg;
    uint32_t wval = *wr_reg;
    if (fix_128b) {
      if ((rval & 3u) != 0u) {
        *rd_reg = rval & ~3u;
        airtllm_mb();
        rval = *rd_reg;
      }
      if ((wval & 3u) != 0u) {
        *wr_reg = wval & ~3u;
        airtllm_mb();
        wval = *wr_reg;
      }
    }
    rd_w[i] = rval & 3u;
    wr_w[i] = wval & 3u;
    munmap(m, AIRTLLM_LINUX_AFIFS_MAP_SZ);
  }
  return rc;
}

static int linux_ddr_xfer(airtllm_hal_t *hal, uint64_t phys_addr,
                          void *buf, size_t nbytes, bool is_write) {
  if (nbytes == 0u) return 0;
  if (buf == NULL) return -1;
  uint64_t ddr_base = hal->cfg.ddr_phys_base;
  uint64_t ddr_size = hal->cfg.ddr_size_bytes;
  if (phys_addr < ddr_base || (uint64_t)nbytes > ddr_size ||
      (phys_addr - ddr_base) > (ddr_size - (uint64_t)nbytes)) {
    fprintf(stderr, "[HAL-LINUX] DDR %s out of arena: addr=0x%llx len=%zu arena=[0x%llx,+0x%llx)\n",
            is_write ? "write" : "read", (unsigned long long)phys_addr, nbytes,
            (unsigned long long)ddr_base, (unsigned long long)ddr_size);
    return -1;
  }

  airtllm_linux_priv_t *p = (airtllm_linux_priv_t *)hal->priv;
  size_t done = 0u;
  while (done < nbytes) {
    uint64_t cur = phys_addr + (uint64_t)done;
    if (linux_map_ddr_window(hal, cur) != 0) return -1;
    size_t off = (size_t)(cur - p->ddr_win_base);
    size_t avail = p->ddr_win_size - off;
    size_t chunk = (nbytes - done < avail) ? (nbytes - done) : avail;
    if (is_write) {
      mmio_copy_to_io((volatile uint8_t *)p->ddr_win_map + off,
                      (const uint8_t *)buf + done, chunk);
    } else {
      mmio_copy_from_io((uint8_t *)buf + done,
                        (const volatile uint8_t *)p->ddr_win_map + off, chunk);
    }
    done += chunk;
  }
  return 0;
}

static int linux_ddr_write(airtllm_hal_t *hal, uint64_t phys_addr,
                           const void *src, size_t nbytes) {
  return linux_ddr_xfer(hal, phys_addr, (void *)(uintptr_t)src, nbytes, true);
}

static int linux_ddr_read(airtllm_hal_t *hal, uint64_t phys_addr,
                          void *dst, size_t nbytes) {
  return linux_ddr_xfer(hal, phys_addr, dst, nbytes, false);
}

static int linux_ocm_read(airtllm_hal_t *hal, uint32_t ocm_off,
                          void *dst, size_t nbytes) {
  if (nbytes == 0u) return 0;
  if (dst == NULL) return -1;
  if (!airtllm_ocm_range_is_safe(hal->cfg.ocm_phys_base + (uint64_t)ocm_off, nbytes)) {
    fprintf(stderr, "[HAL-LINUX] OCM BL31 guard blocked read: base=0x%llx off=0x%x len=%zu\n",
            (unsigned long long)hal->cfg.ocm_phys_base, ocm_off, nbytes);
    return -1;
  }
  airtllm_linux_priv_t *p = (airtllm_linux_priv_t *)hal->priv;
  mmio_copy_from_io((uint8_t *)dst, (const volatile uint8_t *)p->ocm_map + ocm_off, nbytes);
  return 0;
}

static int linux_ocm_write(airtllm_hal_t *hal, uint32_t ocm_off,
                           const void *src, size_t nbytes) {
  if (nbytes == 0u) return 0;
  if (src == NULL) return -1;
  if (!airtllm_ocm_range_is_safe(hal->cfg.ocm_phys_base + (uint64_t)ocm_off, nbytes)) {
    fprintf(stderr, "[HAL-LINUX] OCM BL31 guard blocked write: base=0x%llx off=0x%x len=%zu\n",
            (unsigned long long)hal->cfg.ocm_phys_base, ocm_off, nbytes);
    return -1;
  }
  airtllm_linux_priv_t *p = (airtllm_linux_priv_t *)hal->priv;
  mmio_copy_to_io((volatile uint8_t *)p->ocm_map + ocm_off, (const uint8_t *)src, nbytes);
  return 0;
}

static bool linux_is_mock(airtllm_hal_t *hal) {
  (void)hal;
  return false;
}

static const airtllm_hal_ops_t AIRTLLM_LINUX_OPS = {
  .close                = linux_close,
  .csr_rd32             = linux_csr_rd32,
  .csr_wr32             = linux_csr_wr32,
  .gpio_rd32            = linux_gpio_rd32,
  .afifs_check          = linux_afifs_check,
  .ddr_write            = linux_ddr_write,
  .ddr_read             = linux_ddr_read,
  .ocm_read             = linux_ocm_read,
  .ocm_write            = linux_ocm_write,
  .wait_irq_or_done     = NULL,
  .is_mock              = linux_is_mock,
  .mock_read_mig_linear = NULL
};

airtllm_hal_t *airtllm_hal_linux_open(const airtllm_hal_cfg_t *cfg) {
  airtllm_hal_cfg_t eff = (cfg != NULL) ? *cfg : airtllm_hal_default_cfg();
  if (!airtllm_ocm_range_is_safe(eff.ocm_phys_base, (size_t)AIRTLLM_OCM_SAFE_SIZE)) {
    fprintf(stderr, "[HAL-LINUX] Invalid OCM base 0x%llx violates BL31 guard\n",
            (unsigned long long)eff.ocm_phys_base);
    return NULL;
  }

  airtllm_hal_t *hal = (airtllm_hal_t *)calloc(1u, sizeof(*hal));
  airtllm_linux_priv_t *p = (airtllm_linux_priv_t *)calloc(1u, sizeof(*p));
  if (hal == NULL || p == NULL) {
    free(p);
    free(hal);
    return NULL;
  }
  p->mem_fd = -1;
  p->udmabuf_fd = -1;
  long pg = sysconf(_SC_PAGESIZE);
  p->page_size = (pg > 0) ? (size_t)pg : 4096u;
  hal->ops = &AIRTLLM_LINUX_OPS;
  hal->cfg = eff;
  hal->priv = p;

  p->mem_fd = open("/dev/mem", O_RDWR | O_SYNC);
  if (p->mem_fd < 0) {
    fprintf(stderr, "[HAL-LINUX] open(/dev/mem, O_RDWR|O_SYNC) failed: %s\n", strerror(errno));
    linux_close(hal);
    return NULL;
  }

  if (eff.udmabuf_dev != NULL && eff.udmabuf_dev[0] != '\0') {
    p->udmabuf_fd = open(eff.udmabuf_dev, O_RDWR | O_SYNC);
    if (p->udmabuf_fd < 0) {
      fprintf(stderr, "[HAL-LINUX] open(%s, O_RDWR|O_SYNC) failed: %s\n",
              eff.udmabuf_dev, strerror(errno));
      linux_close(hal);
      return NULL;
    }
    p->use_udmabuf = true;
  }

  p->csr_map = mmap(NULL, (size_t)AIRTLLM_PHYS_CSR_SIZE, PROT_READ | PROT_WRITE,
                    MAP_SHARED, p->mem_fd, (off_t)eff.csr_phys_base);
  if (p->csr_map == MAP_FAILED) {
    p->csr_map = NULL;
    fprintf(stderr, "[HAL-LINUX] mmap CSR 0x%llx failed: %s\n",
            (unsigned long long)eff.csr_phys_base, strerror(errno));
    linux_close(hal);
    return NULL;
  }

  p->gpio_map = mmap(NULL, (size_t)AIRTLLM_PHYS_GPIO_STATUS_SIZE, PROT_READ | PROT_WRITE,
                     MAP_SHARED, p->mem_fd, (off_t)eff.gpio_phys_base);
  if (p->gpio_map == MAP_FAILED) {
    p->gpio_map = NULL;
    fprintf(stderr, "[HAL-LINUX] mmap GPIO 0x%llx failed: %s\n",
            (unsigned long long)eff.gpio_phys_base, strerror(errno));
    linux_close(hal);
    return NULL;
  }

  p->ocm_map = mmap(NULL, (size_t)AIRTLLM_OCM_SAFE_SIZE, PROT_READ | PROT_WRITE,
                    MAP_SHARED, p->mem_fd, (off_t)eff.ocm_phys_base);
  if (p->ocm_map == MAP_FAILED) {
    p->ocm_map = NULL;
    fprintf(stderr, "[HAL-LINUX] mmap OCM 0x%llx failed: %s\n",
            (unsigned long long)eff.ocm_phys_base, strerror(errno));
    linux_close(hal);
    return NULL;
  }

  return hal;
}

/* ============================================================================
 * Shared Backend-Agnostic HAL Convenience Wrappers (Linux + Mock)
 * ============================================================================ */
void airtllm_hal_close(airtllm_hal_t *hal) {
  if (hal != NULL && hal->ops != NULL && hal->ops->close != NULL) {
    hal->ops->close(hal);
  }
}

uint32_t airtllm_hal_csr_rd32(airtllm_hal_t *hal, uint16_t off) {
  if (hal == NULL || hal->ops == NULL || hal->ops->csr_rd32 == NULL) return 0u;
  return hal->ops->csr_rd32(hal, off);
}

void airtllm_hal_csr_wr32(airtllm_hal_t *hal, uint16_t off, uint32_t val) {
  if (hal == NULL || hal->ops == NULL || hal->ops->csr_wr32 == NULL) return;
  hal->ops->csr_wr32(hal, off, val);
}

int airtllm_hal_ddr_write(airtllm_hal_t *hal, uint64_t phys_addr,
                          const void *src, size_t nbytes) {
  if (hal == NULL || hal->ops == NULL || hal->ops->ddr_write == NULL) return -1;
  return hal->ops->ddr_write(hal, phys_addr, src, nbytes);
}

int airtllm_hal_ddr_read(airtllm_hal_t *hal, uint64_t phys_addr,
                         void *dst, size_t nbytes) {
  if (hal == NULL || hal->ops == NULL || hal->ops->ddr_read == NULL) return -1;
  return hal->ops->ddr_read(hal, phys_addr, dst, nbytes);
}

int airtllm_hal_ocm_read(airtllm_hal_t *hal, uint32_t ocm_off,
                         void *dst, size_t nbytes) {
  if (hal == NULL || hal->ops == NULL || hal->ops->ocm_read == NULL) return -1;
  if (!airtllm_ocm_range_is_safe(hal->cfg.ocm_phys_base + (uint64_t)ocm_off, nbytes)) {
    return -1;
  }
  return hal->ops->ocm_read(hal, ocm_off, dst, nbytes);
}

int airtllm_hal_ocm_write(airtllm_hal_t *hal, uint32_t ocm_off,
                          const void *src, size_t nbytes) {
  if (hal == NULL || hal->ops == NULL || hal->ops->ocm_write == NULL) return -1;
  if (!airtllm_ocm_range_is_safe(hal->cfg.ocm_phys_base + (uint64_t)ocm_off, nbytes)) {
    return -1;
  }
  return hal->ops->ocm_write(hal, ocm_off, src, nbytes);
}

int airtllm_hal_write_descs(airtllm_hal_t *hal, const uint32_t *words,
                            size_t n_descs, uint16_t start_idx) {
  if (hal == NULL || words == NULL) return -1;
  if ((size_t)start_idx + n_descs > (size_t)AIRTLLM_RESIDENT_DESC_DEPTH) return -1;
  for (size_t i = 0u; i < n_descs; ++i) {
    uint16_t base = (uint16_t)(AIRTLLM_CSR_DESC_RAM_BASE + ((size_t)start_idx + i) * 32u);
    for (size_t w = 0u; w < 8u; ++w) {
      airtllm_hal_csr_wr32(hal, (uint16_t)(base + w * 4u), words[i * 8u + w]);
    }
  }
  return 0;
}

int airtllm_hal_run_descs(airtllm_hal_t *hal, uint16_t desc_start, uint16_t desc_cnt,
                          uint32_t timeout_ms, bool clear_irq_after, airtllm_run_res_t *out_res) {
  airtllm_run_res_t res;
  memset(&res, 0, sizeof(res));
  if (hal == NULL || hal->ops == NULL || desc_cnt == 0u ||
      (size_t)desc_start + (size_t)desc_cnt > (size_t)AIRTLLM_RESIDENT_DESC_DEPTH) {
    if (out_res != NULL) *out_res = res;
    return -1;
  }

  uint32_t dcfg = ((uint32_t)(desc_start & 0x1FFu)) |
                  ((uint32_t)(desc_cnt & 0x3FFu) << 16);
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_DESC_CFG, dcfg);
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_CTRL,
                       AIRTLLM_CTRL_IRQ_CLR | AIRTLLM_CTRL_PERF_CLR | AIRTLLM_CTRL_IRQ_EN);
  airtllm_mb();

  struct timespec ts0;
  clock_gettime(CLOCK_MONOTONIC, &ts0);
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_CTRL, AIRTLLM_CTRL_START | AIRTLLM_CTRL_IRQ_EN);
  airtllm_mb();

  if (hal->ops->wait_irq_or_done != NULL) {
    (void)hal->ops->wait_irq_or_done(hal, timeout_ms, &res);
    struct timespec ts1;
    clock_gettime(CLOCK_MONOTONIC, &ts1);
    res.wall_ms = timespec_diff_ms(&ts0, &ts1);
  } else {
    uint32_t eff_to_ms = (timeout_ms > 0u) ? timeout_ms : 30000u;
    uint32_t status = 0u;
    bool finished = false;
    uint32_t polls = 0u;
    struct timespec ts_now = ts0;

    for (;;) {
      status = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_STATUS);
      if ((status & (AIRTLLM_STATUS_DONE | AIRTLLM_STATUS_ERR_STICKY |
                     AIRTLLM_STATUS_IRQ_LEVEL)) != 0u &&
          (status & AIRTLLM_STATUS_BUSY) == 0u) {
        finished = true;
        break;
      }
      if ((status & AIRTLLM_STATUS_ERR_STICKY) != 0u) {
        finished = true;
        break;
      }
      clock_gettime(CLOCK_MONOTONIC, &ts_now);
      if (timespec_diff_ms(&ts0, &ts_now) >= (double)eff_to_ms) {
        res.timeout = true;
        break;
      }
      ++polls;
      if (polls > 2048u) {
        struct timespec req = {0, 20000L}; /* 20 us gentle backoff for long ops */
        nanosleep(&req, NULL);
      }
    }
    clock_gettime(CLOCK_MONOTONIC, &ts_now);
    res.wall_ms        = timespec_diff_ms(&ts0, &ts_now);
    res.status         = status;
    res.err_detail     = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_ERR_DETAIL);
    uint32_t cyc_lo    = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_PERF_CYC_LO);
    uint32_t cyc_hi    = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_PERF_CYC_HI);
    res.perf_cyc       = ((uint64_t)cyc_hi << 32) | (uint64_t)cyc_lo;
    res.perf_dsp_act   = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_PERF_DSP_ACT);
    res.perf_dma_stall = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_PERF_DMA_STALL);
    res.perf_ch2_wait  = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_PERF_CH2_WAIT);
    res.perf_nq_cyc    = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_PERF_NQ_CYC);
    res.ok = finished && !res.timeout && ((res.status & AIRTLLM_STATUS_ERR_STICKY) == 0u);
  }

  if (clear_irq_after) {
    airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_CTRL, AIRTLLM_CTRL_IRQ_CLR | AIRTLLM_CTRL_IRQ_EN);
  }

  if (out_res != NULL) *out_res = res;
  return res.ok ? 0 : -1;
}

static bool check_fpga_manager_operating(void) {
  FILE *fp = fopen("/sys/class/fpga_manager/fpga0/state", "rb");
  if (fp == NULL) return false;
  char buf[64];
  size_t n = fread(buf, 1u, sizeof(buf) - 1u, fp);
  fclose(fp);
  buf[n] = '\0';
  return strncmp(buf, "operating", 9u) == 0;
}

int airtllm_hal_preflight(airtllm_hal_t *hal, airtllm_preflight_t *out) {
  airtllm_preflight_t pf;
  memset(&pf, 0, sizeof(pf));
  if (hal == NULL || hal->ops == NULL) {
    if (out != NULL) *out = pf;
    return -1;
  }

  bool is_mock = (hal->ops->is_mock != NULL) && hal->ops->is_mock(hal);
  pf.fpga_operating = is_mock ? true : check_fpga_manager_operating();

  if (hal->ops->gpio_rd32 != NULL) {
    pf.gpio_mig_calib = hal->ops->gpio_rd32(hal) & 0x3u;
  }

  if (hal->ops->afifs_check != NULL) {
    int arc = hal->ops->afifs_check(hal, hal->cfg.fix_afifs_128b,
                                    pf.afifs_rd_width, pf.afifs_wr_width);
    pf.afifs_all_128b = (arc == 0);
    for (int i = 0; i < 4; ++i) {
      if (pf.afifs_rd_width[i] != 0u || pf.afifs_wr_width[i] != 0u) {
        pf.afifs_all_128b = false;
      }
    }
  }

  pf.csr_version = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_VERSION);
  pf.csr_hw_caps = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_HW_CAPS);

  /* DESC_RAM[511] scratch write/readback & restore */
  const uint16_t slot511 = (uint16_t)(AIRTLLM_CSR_DESC_RAM_BASE + 511u * 32u);
  uint32_t saved[8];
  uint32_t pat[8];
  for (uint16_t w = 0u; w < 8u; ++w) {
    saved[w] = airtllm_hal_csr_rd32(hal, (uint16_t)(slot511 + w * 4u));
    pat[w] = 0xA55A0000u ^ ((uint32_t)(w + 1u) * 0x11111111u);
    airtllm_hal_csr_wr32(hal, (uint16_t)(slot511 + w * 4u), pat[w]);
  }
  bool rw_ok = true;
  for (uint16_t w = 0u; w < 8u; ++w) {
    uint32_t got = airtllm_hal_csr_rd32(hal, (uint16_t)(slot511 + w * 4u));
    if (got != pat[w]) rw_ok = false;
    airtllm_hal_csr_wr32(hal, (uint16_t)(slot511 + w * 4u), saved[w]);
  }
  pf.desc_ram_rw_ok = rw_ok;

  /* CTRL_SOFT_RST recovery check */
  airtllm_hal_csr_wr32(hal, AIRTLLM_CSR_CTRL, AIRTLLM_CTRL_SOFT_RST | AIRTLLM_CTRL_IRQ_EN);
  airtllm_mb();
  if (!is_mock) {
    struct timespec req = {0, 10000L}; /* 10 us */
    nanosleep(&req, NULL);
  }
  uint32_t st = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_STATUS);
  uint32_t ver_after = airtllm_hal_csr_rd32(hal, AIRTLLM_CSR_VERSION);
  pf.soft_rst_ok = ((st & (AIRTLLM_STATUS_BUSY | AIRTLLM_STATUS_ERR_STICKY |
                           AIRTLLM_STATUS_DONE)) == 0u) &&
                   (ver_after == AIRTLLM_CSR_VERSION_EXPECTED);

  pf.all_ok = pf.fpga_operating &&
              (pf.gpio_mig_calib == 0x3u) &&
              pf.afifs_all_128b &&
              (pf.csr_version == AIRTLLM_CSR_VERSION_EXPECTED) &&
              (pf.csr_hw_caps == AIRTLLM_CSR_HW_CAPS_EXPECTED) &&
              pf.desc_ram_rw_ok &&
              pf.soft_rst_ok;

  if (out != NULL) *out = pf;
  return pf.all_ok ? 0 : -1;
}

void airtllm_hal_print_preflight(const airtllm_preflight_t *pf) {
  if (pf == NULL) return;
  printf("[PREFLIGHT] fpga_operating=%s | gpio_mig_calib=0x%x (MIG0=%u MIG1=%u) | "
         "AFIFS_128b=%s (RD=[%u,%u,%u,%u] WR=[%u,%u,%u,%u])\n",
         pf->fpga_operating ? "OK" : "FAIL",
         pf->gpio_mig_calib,
         pf->gpio_mig_calib & 1u,
         (pf->gpio_mig_calib >> 1) & 1u,
         pf->afifs_all_128b ? "OK" : "FAIL",
         pf->afifs_rd_width[0], pf->afifs_rd_width[1],
         pf->afifs_rd_width[2], pf->afifs_rd_width[3],
         pf->afifs_wr_width[0], pf->afifs_wr_width[1],
         pf->afifs_wr_width[2], pf->afifs_wr_width[3]);
  printf("[PREFLIGHT] VERSION=0x%08x (exp 0x%08x) | HW_CAPS=0x%08x (exp 0x%08x) | "
         "DESC_RAM[511]=%s | SOFT_RST=%s -> %s\n",
         pf->csr_version, AIRTLLM_CSR_VERSION_EXPECTED,
         pf->csr_hw_caps, AIRTLLM_CSR_HW_CAPS_EXPECTED,
         pf->desc_ram_rw_ok ? "OK" : "FAIL",
         pf->soft_rst_ok ? "OK" : "FAIL",
         pf->all_ok ? "PASS" : "FAIL");
}
