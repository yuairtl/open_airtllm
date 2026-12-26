BUILD_DIR ?= ./build

CC          ?= gcc
CROSS_CC    ?= aarch64-linux-gnu-gcc
CFLAGS_BASE := -std=c11 -Wall -Wextra -Werror -O2 -D_GNU_SOURCE -D_FILE_OFFSET_BITS=64 -Iinclude
HOST_ARCH   := $(shell uname -m)
ifeq ($(HOST_ARCH),x86_64)
  SAN_FLAGS ?= -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer -g -O1
else
  # 39-bit VA aarch64 kernels reject ASan's 0x500000000000 primary allocator; use strict UBSan + stack protector
  SAN_FLAGS ?= -fsanitize=undefined -fno-sanitize-recover=all -fstack-protector-strong -fno-omit-frame-pointer -g -O1
endif
LDFLAGS_LIB := -lm

LIB_SRCS := \
	src/airtllm_bfp41_ref.c \
	src/airtllm_json.c \
	src/airtllm_hal_linux.c \
	src/airtllm_hal_mock.c \
	src/airtllm_runtime.c

HOST_DIR := $(BUILD_DIR)/host
SAN_DIR  := $(BUILD_DIR)/host-san
ARM_DIR  := $(BUILD_DIR)/aarch64
TMP_DIR  := $(BUILD_DIR)/test_tmp

HOST_OBJS := $(patsubst src/%.c,$(HOST_DIR)/obj/%.o,$(LIB_SRCS))
SAN_OBJS  := $(patsubst src/%.c,$(SAN_DIR)/obj/%.o,$(LIB_SRCS))
ARM_OBJS  := $(patsubst src/%.c,$(ARM_DIR)/obj/%.o,$(LIB_SRCS))

HOST_BINS := \
	$(HOST_DIR)/airtllm_smoke \
	$(HOST_DIR)/airtllm_run_qwen3 \
	$(HOST_DIR)/airtllm_run_lfm25 \
	$(HOST_DIR)/airtllm_lfm25_daemon \
	$(HOST_DIR)/airtllm_unit_test

SAN_BINS := \
	$(SAN_DIR)/airtllm_smoke \
	$(SAN_DIR)/airtllm_run_qwen3 \
	$(SAN_DIR)/airtllm_run_lfm25 \
	$(SAN_DIR)/airtllm_lfm25_daemon \
	$(SAN_DIR)/airtllm_unit_test

ARM_BINS := \
	$(ARM_DIR)/airtllm_smoke \
	$(ARM_DIR)/airtllm_run_qwen3 \
	$(ARM_DIR)/airtllm_run_lfm25 \
	$(ARM_DIR)/airtllm_lfm25_daemon

.PHONY: all host host-san aarch64 test clean
.PRECIOUS: $(HOST_OBJS) $(SAN_OBJS) $(ARM_OBJS)

all: host aarch64

host: $(HOST_BINS)

host-san: $(SAN_BINS)
	@mkdir -p $(TMP_DIR)
	$(SAN_DIR)/airtllm_unit_test $(TMP_DIR)
	$(SAN_DIR)/airtllm_smoke --mock --bench-mb 4 --verbose
	$(SAN_DIR)/airtllm_run_qwen3 --mock --pack-dir $(TMP_DIR)/qwen3_mini --ddr-size 0x04000000 --prompt-ids 1,2,3,4 --prefill --gen-tokens 2 --bench-pos 14 --bench-prefill 4 --breakdown --dump-json $(TMP_DIR)/qwen3_san.json
	$(SAN_DIR)/airtllm_run_lfm25 --mock --pack-dir $(TMP_DIR)/lfm25_mini --ddr-size 0x04000000 --prompt-ids 1,2,3,4 --verify-pos0 --gen-tokens 2 --bench-pos 14 --breakdown --dump-json $(TMP_DIR)/lfm25_san.json

aarch64: $(ARM_BINS)

test: host
	@mkdir -p $(TMP_DIR)
	$(HOST_DIR)/airtllm_unit_test $(TMP_DIR)
	$(HOST_DIR)/airtllm_smoke --mock --bench-mb 4 --verbose
	$(HOST_DIR)/airtllm_run_qwen3 --mock --pack-dir $(TMP_DIR)/qwen3_mini --ddr-size 0x04000000 --prompt-ids 1,2,3,4 --prefill --gen-tokens 3 --bench-pos 14,272 --bench-prefill 4,8 --breakdown --dump-json $(TMP_DIR)/qwen3_out.json
	$(HOST_DIR)/airtllm_run_qwen3 --mock --pack-dir $(TMP_DIR)/qwen3_mini --ddr-size 0x04000000 --emb-on-demand --prompt-ids 1,2,3 --gen-tokens 2 --skip-boot
	$(HOST_DIR)/airtllm_run_lfm25 --mock --pack-dir $(TMP_DIR)/lfm25_mini --ddr-size 0x04000000 --prompt-ids 1,2,3,4 --verify-pos0 --gen-tokens 3 --bench-pos 14,272 --breakdown --dump-json $(TMP_DIR)/lfm25_out.json
	$(HOST_DIR)/airtllm_run_lfm25 --mock --pack-dir $(TMP_DIR)/lfm25_mini --ddr-size 0x04000000 --emb-on-demand --prefill --prompt-ids 1,2,3,4 --gen-tokens 2
	@echo "[PASS][embed_src:ALL_MOCK_TESTS]"

$(HOST_DIR)/obj/%.o: src/%.c include/*.h
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS_BASE) -c $< -o $@

$(HOST_DIR)/%: src/%.c $(HOST_OBJS) include/*.h
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS_BASE) $< $(HOST_OBJS) $(LDFLAGS_LIB) -o $@

$(SAN_DIR)/obj/%.o: src/%.c include/*.h
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS_BASE) $(SAN_FLAGS) -c $< -o $@

$(SAN_DIR)/%: src/%.c $(SAN_OBJS) include/*.h
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS_BASE) $(SAN_FLAGS) $< $(SAN_OBJS) $(LDFLAGS_LIB) -o $@

$(ARM_DIR)/obj/%.o: src/%.c include/*.h
	@mkdir -p $(dir $@)
	$(CROSS_CC) $(CFLAGS_BASE) -c $< -o $@

$(ARM_DIR)/%: src/%.c $(ARM_OBJS) include/*.h
	@mkdir -p $(dir $@)
	$(CROSS_CC) $(CFLAGS_BASE) -static $< $(ARM_OBJS) $(LDFLAGS_LIB) -o $@

clean:
	rm -rf $(BUILD_DIR)
