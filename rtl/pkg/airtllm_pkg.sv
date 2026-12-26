// Shared frozen ABI, types, CSR map, memory layout, and math LUTs for airtllm_v3.
package airtllm_pkg;
  /* verilator lint_off UNUSEDPARAM */

  // Platform and compute geometry constants (16:16:16 uniform 3-channel tiles).
  localparam int unsigned N_CHANNELS                = 3;
  localparam int unsigned N_COLS                    = 16;
  localparam int unsigned HALF_COLS                 = 8;
  localparam int unsigned N_DSP_COL                 = 24;
  localparam int unsigned TILE_DSP_CNT              = N_COLS * N_DSP_COL;
  localparam int unsigned N_BANDS                   = 3;
  localparam int unsigned DSP_PER_BAND              = 8;
  localparam int unsigned FANOUT_GROUPS             = 4;
  localparam int unsigned GROUP_ELEMS               = 16;
  localparam int unsigned K_BLK_ELEMS               = 128;
  localparam int unsigned K_BLK_GROUPS              = K_BLK_ELEMS / GROUP_ELEMS;
  localparam int unsigned MAX_ROWS                  = 48;
  localparam int unsigned TILE_MAX_ROWS             = 42;
  localparam int unsigned MAX_BATCH_C               = 64;
  localparam int unsigned WBUF_RING_SLOTS           = 32;
  localparam int unsigned WBUF_WORDS_PER_SLOT       = 16;
  localparam int unsigned WSC_WORDS_PER_SLOT        = 4;
  localparam int unsigned URAM_CASCADE_HEIGHT       = 4;
  localparam int unsigned URAM_RD_LATENCY           = 5;
  localparam int unsigned MOE_NUM_EXPERTS           = 32;
  localparam int unsigned MOE_TOP_K                 = 4;
  localparam int unsigned LOCAL_TOPK_K              = 16;
  localparam int unsigned GLOBAL_TOPK_K             = 16;
  localparam int unsigned TOPK_ID_W                 = 18;
  localparam int unsigned RESIDENT_DESC_DEPTH       = 512;
  localparam int unsigned RESIDENT_GAMMA_SLOTS      = 64;
  localparam int unsigned RESIDENT_QKN_GAMMA_LAYERS = 28;
  localparam int unsigned HEAD_DIM_MAX              = 128;
  localparam int unsigned FA2_TILE_TOKS             = 8;
  localparam int unsigned FA2_TAIL_RING_SLOTS       = 32;
  localparam int unsigned SHORTCONV_K               = 3;

  // Bus widths and framing constants.
  localparam int unsigned AXI_MIG_DATA_W            = 512;
  localparam int unsigned AXI_MIG_STRB_W            = 64;
  localparam int unsigned AXI_MIG_ADDR_W            = 34;
  localparam int unsigned AXI_MIG_ID_W              = 4;
  localparam int unsigned AXI_HP_DATA_W             = 128;
  localparam int unsigned AXI_HP_STRB_W             = 16;
  localparam int unsigned AXI_HP_ADDR_W             = 40;
  localparam int unsigned AXI_HP_ID_W               = 6;
  localparam int unsigned AXIL_ADDR_W               = 16;
  localparam int unsigned AXIL_DATA_W               = 32;
  localparam int unsigned AXIL_STRB_W               = 4;

  localparam int unsigned AXIS_ACT_DATA_W           = 128;
  localparam int unsigned AXIS_ACT_TUSER_W          = 4;
  localparam int unsigned AXIS_ACT_PACK_W           = 133;
  localparam int unsigned AXIS_INT_PACK_W           = 132;
  localparam int unsigned AXIS_CMD_BEAT_W           = 128;
  localparam int unsigned CMD_BEATS                 = 4;
  localparam int unsigned CMD_PAYLOAD_W             = 512;
  localparam int unsigned AXIS_EVT_BEAT_W           = 64;
  localparam int unsigned EVT_BEATS                 = 3;
  localparam int unsigned EVT_PAYLOAD_W             = 186;
  localparam int unsigned MEM_REQ_W                 = 96;
  localparam int unsigned DESC_W                    = 256;
  localparam int unsigned HUB_CFG_W                 = 128;
  localparam int unsigned TILE_CTRL_W               = 64;
  localparam int unsigned SUB_CMD_W                 = 96;

  // DSP array and scale bus widths (per tile).
  localparam int unsigned DSP_ACT_GRP_W             = 384;
  localparam int unsigned DSP_ACT_TOTAL_W           = FANOUT_GROUPS * DSP_ACT_GRP_W;
  localparam int unsigned DSP_WGT_COL_W             = 112;
  localparam int unsigned DSP_WGT_TOTAL_W           = N_COLS * DSP_WGT_COL_W;
  localparam int unsigned DSP_ACC_COL_W             = 192;
  localparam int unsigned DSP_ACC_TOTAL_W           = N_COLS * DSP_ACC_COL_W;
  localparam int unsigned ASCALE_BUS_W              = 96;
  localparam int unsigned WSCALE_COL_W              = 48;
  localparam int unsigned WSCALE_TOTAL_W            = N_COLS * WSCALE_COL_W;

  // OCM hardware guard window [0x00_FFFC_0000, 0x00_FFFE_A000) protecting EL3 BL31.
  localparam bit [AXI_HP_ADDR_W-1:0] OCM_SAFE_BASE     = 40'h00_FFFC_0000;
  localparam bit [AXI_HP_ADDR_W-1:0] OCM_SAFE_LIMIT    = 40'h00_FFFE_A000;
  localparam bit [19:0]              OCM_TOPK_OFFSET   = 20'h0_0000;
  localparam bit [19:0]              OCM_TELEM_OFFSET  = 20'h0_0100;
  localparam bit [19:0]              OCM_DBELL_OFFSET  = 20'h0_0200;

  // PS-DDR4 4xHP Mode A 16 KiB superblock and Mode C constants.
  localparam int unsigned MODEA_SUPERBLOCK_BYTES    = 16384;
  localparam int unsigned MODEA_SUBPAGE_BYTES       = 4096;
  localparam int unsigned MODEA_SUBPAGE_BEATS       = 256;
  localparam int unsigned MODEA_LANE_BIT_LO         = 12;
  localparam int unsigned MODEA_LANE_BIT_HI         = 13;
  localparam bit [7:0]    MODEA_MAX_ARLEN           = 8'd63;
  localparam bit [9:0]    MODEA_BRAM_CREDIT_MAX     = 10'd512;
  localparam bit [5:0]    MODEA_ARID                = 6'd0;
  localparam bit [5:0]    MODEC_ARID                = 6'd1;
  localparam bit [3:0]    PS_KV_AWCACHE             = 4'b0010;

  // PL DDR4 MIG burst and 4 KiB bank-interleave constants.
  localparam bit [7:0]    PL_MIG_MAX_BURST_INF      = 8'd63;
  localparam bit [7:0]    PL_MIG_MAX_BURST_BOOT     = 8'd15;
  localparam int unsigned PL_MIG_BANK_SWAP_LO       = 12;
  localparam int unsigned PL_MIG_BANK_SWAP_HI       = 15;

  // DirectPackMode=1 weight & scale slot geometry (32 slots, zero legacy .pack).
  // NVFP4: 2 output cols/DSP col (32 cols/n_blk) -> 32 wgt beats + 4 UE4M3 scale beats = 36/slot.
  // W_INT8: 1 output col/DSP col (16 cols/n_blk) -> 32 wgt beats/slot + 1 FP32 scale beat at kb0.
  localparam int unsigned DP_NVFP4_COLS_PER_NBLK    = 32;
  localparam int unsigned DP_WINT8_COLS_PER_NBLK    = 16;
  localparam int unsigned DP_WGT_BEATS_NVFP4        = 32;
  localparam int unsigned DP_WSC_BEATS_NVFP4        = 4;
  localparam int unsigned DP_SLOT_BEATS_NVFP4       = DP_WGT_BEATS_NVFP4 + DP_WSC_BEATS_NVFP4;
  localparam int unsigned DP_WGT_BEATS_WINT8        = 32;
  localparam int unsigned DP_WSC_BEATS_WINT8_KB0    = 1;
  localparam int unsigned DP_COLS_PER_HALF_BEAT     = 8;
  localparam int unsigned UE4M3_EXP_BIAS            = 7;

  // Page-8 BFP9 SoA 1+4 micro-block and 32-slot BF16 tail ring constants.
  localparam int unsigned BFP9_GRP_ELEMS            = 8;
  localparam int unsigned BFP9_SOA_GRPS_PER_MB      = 32;
  localparam int unsigned BFP9_SOA_HDR_BEATS        = 1;
  localparam int unsigned BFP9_SOA_PAY_BEATS        = 4;
  localparam int unsigned BFP9_SOA_MB_BEATS         = BFP9_SOA_HDR_BEATS + BFP9_SOA_PAY_BEATS;
  localparam int unsigned BFP9_PAGE_BEATS_D128      = 20;
  localparam int unsigned BFP9_PAGE_BEATS_D64       = 10;
  localparam int unsigned BFP9_KV_PAGE_BEATS_D128   = 2 * BFP9_PAGE_BEATS_D128;
  localparam int unsigned BFP9_KV_PAGE_BEATS_D64    = 2 * BFP9_PAGE_BEATS_D64;
  localparam int unsigned TAIL_BF16_BEATS_D128      = 4;
  localparam int unsigned TAIL_BF16_BEATS_D64       = 2;

  // IEEE-754 FP32 and BF16 numeric constants.
  localparam bit [31:0] FP32_ZERO                   = 32'h0000_0000;
  localparam bit [31:0] FP32_ONE                    = 32'h3F80_0000;
  localparam bit [31:0] FP32_NEG_ONE                = 32'hBF80_0000;
  localparam bit [31:0] FP32_HALF                   = 32'h3F00_0000;
  localparam bit [31:0] FP32_THREE_HALVES           = 32'h3FC0_0000;
  localparam bit [31:0] FP32_POS_INF                = 32'h7F80_0000;
  localparam bit [31:0] FP32_NEG_INF                = 32'hFF80_0000;
  localparam bit [31:0] FP32_LOG2E                  = 32'h3FB8_AA3B;
  localparam bit [31:0] FP32_INV_SQRT_D128          = 32'h3DB5_04F3;
  localparam bit [31:0] FP32_INV_SQRT_D64           = 32'h3E00_0000;
  localparam bit [31:0] FP32_RMS_EPS_QWEN3          = 32'h3586_37BD;
  localparam bit [31:0] FP32_RMS_EPS_LFM25          = 32'h3727_C5AC;
  localparam bit [31:0] FP32_Q_MAX_A8               = 32'h42FE_0000;
  localparam bit [31:0] FP32_Q_INV_A8               = 32'h3C01_0204;
  localparam bit [31:0] FP32_Q_MAX_A4               = 32'h40C0_0000;
  localparam bit [31:0] FP32_Q_INV_A4               = 32'h3E2A_AAAB;
  localparam bit [15:0] BF16_ZERO                   = 16'h0000;
  localparam bit [15:0] BF16_ONE                    = 16'h3F80;

  // CSR register map offsets (base 0xA000_0000, 16-bit byte offset).
  localparam bit [31:0] CSR_VERSION_VALUE           = 32'hA303_0001;
  localparam bit [31:0] CSR_HW_CAPS_VALUE           = 32'h1018_4020;
  localparam bit [31:0] CSR_DEFAULT_WDT_CYCLES      = 32'h0200_0000;

  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_VERSION         = 16'h0000;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_CTRL            = 16'h0004;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_STATUS          = 16'h0008;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_DESC_CFG        = 16'h000C;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_STEP_TOK_ID     = 16'h0010;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_STEP_POS        = 16'h0014;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_STEP_BATCH      = 16'h0018;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_RMS_EPS         = 16'h001C;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_EMB_BASE_LO     = 16'h0020;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_EMB_BASE_HI     = 16'h0024;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_OCM_BASE_LO     = 16'h0028;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_OCM_BASE_HI     = 16'h002C;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_CH2_BASE_LO     = 16'h0030;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_CH2_BASE_HI     = 16'h0034;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_DESC_DDR_LO     = 16'h0038;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_DESC_DDR_HI     = 16'h003C;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_LMH_SPLIT_LO    = 16'h0040;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_LMH_SPLIT_HI    = 16'h0044;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_VOCAB_SIZE      = 16'h0048;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_WDT_LIMIT       = 16'h004C;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_PERF_CYC_LO     = 16'h0050;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_PERF_CYC_HI     = 16'h0054;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_PERF_DSP_ACT    = 16'h0058;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_PERF_DMA_STALL  = 16'h005C;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_PERF_CH2_WAIT   = 16'h0060;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_PERF_NQ_CYC     = 16'h0064;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_ERR_DETAIL      = 16'h0068;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_HW_CAPS         = 16'h006C;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_GAMMA_DDR_LO    = 16'h0070;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_GAMMA_DDR_HI    = 16'h0074;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_STEP_POS_HI     = 16'h0078;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_KV_HEAD_STRIDE  = 16'h007C;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_TOPK_BASE       = 16'h0080;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_TOPK_END        = 16'h00FC;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_DESC_RAM_BASE   = 16'h4000;
  localparam bit [AXIL_ADDR_W-1:0] CSR_ADDR_DESC_RAM_END    = 16'h7FFC;

  // Macro opcodes, data formats, and routing enums.
  typedef enum logic [4:0] {
    OP_NOP             = 5'd0,
    OP_BOOT_WGT_LOAD   = 5'd1,
    OP_LOAD_HUB_GAMMA  = 5'd2,
    OP_LOAD_QKN_GAMMA  = 5'd3,
    OP_EMB_LOOKUP      = 5'd4,
    OP_RMSNORM_QUANT   = 5'd5,
    OP_GEMM            = 5'd6,
    OP_FA2_ATTN        = 5'd7,
    OP_FUSED_MLP       = 5'd8,
    OP_FUSED_SHORTCONV = 5'd9,
    OP_MOE_LAYER       = 5'd10,
    OP_LM_HEAD_TOPK    = 5'd11,
    OP_OCM_FLUSH       = 5'd12,
    OP_KV_ROLLBACK     = 5'd13
  } airtllm_opcode_e;

  typedef enum logic [1:0] {
    WGT_FMT_NVFP4  = 2'd0,
    WGT_FMT_W_INT8 = 2'd1,
    WGT_FMT_BF16   = 2'd2
  } airtllm_wgt_fmt_e;

  typedef enum logic [1:0] {
    ACT_FMT_PURE_A8    = 2'd0,
    ACT_FMT_MIXED_A4A8 = 2'd1,
    ACT_FMT_PURE_A4    = 2'd2,
    ACT_FMT_BF16       = 2'd3
  } airtllm_act_fmt_e;

  typedef enum logic [1:0] {
    REDUCE_MODE_NONE       = 2'd0,
    REDUCE_MODE_ALLREDUCE  = 2'd1,
    REDUCE_MODE_CONCAT     = 2'd2,
    REDUCE_MODE_TOPK16_MRG = 2'd3
  } airtllm_reduce_mode_e;

  typedef enum logic [3:0] {
    TUSER_ACT_META      = 4'd0,
    TUSER_ACT_SCALES    = 4'd1,
    TUSER_ACT_A8_DATA   = 4'd2,
    TUSER_ACT_A4_DATA   = 4'd3,
    TUSER_ACT_BF16_META = 4'd4,
    TUSER_ACT_BF16_DATA = 4'd5,
    TUSER_BOOT_WGT_DATA = 4'd6,
    TUSER_QKN_GAMMA     = 4'd7,
    TUSER_RES_FP32      = 4'd8,
    TUSER_RES_TOPK16    = 4'd9,
    TUSER_RES_META      = 4'd10,
    TUSER_MOE_GATE      = 4'd11
  } airtllm_tuser_e;

  typedef enum logic [1:0] {
    MEM_TAG_WBUF    = 2'd0,
    MEM_TAG_FA2_KV  = 2'd1,
    MEM_TAG_SC      = 2'd2,
    MEM_TAG_HUB_AUX = 2'd3
  } airtllm_mem_tag_e;

  typedef enum logic [1:0] {
    PS_MODE_A_CH2  = 2'd0,
    PS_MODE_A_BOOT = 2'd1,
    PS_MODE_C_HP0  = 2'd2,
    PS_MODE_A_HUB  = 2'd3
  } airtllm_ps_mode_e;

  typedef enum logic [1:0] {
    HUB_AUX_EMB   = 2'd0,
    HUB_AUX_GAMMA = 2'd1,
    HUB_AUX_BIAS  = 2'd2,
    HUB_AUX_DESC  = 2'd3
  } airtllm_hub_aux_e;

  typedef enum logic [1:0] {
    MATH_CLIENT_FA2_SM = 2'd0,
    MATH_CLIENT_FA2_QK = 2'd1,
    MATH_CLIENT_FU_MLP = 2'd2
  } airtllm_math_client_e;

  typedef enum logic [2:0] {
    MATH_OP_EXP2      = 3'd0,
    MATH_OP_RSQRT     = 3'd1,
    MATH_OP_SILU_MUL  = 3'd2,
    MATH_OP_QKN_ROPE  = 3'd3,
    MATH_OP_SC_MAC    = 3'd4,
    MATH_OP_SUB_SCALE = 3'd5,
    MATH_OP_RCP       = 3'd6
  } airtllm_math_op_e;

  // 256-bit macro descriptor ABI (8 x 32-bit words, MSB-first packed struct).
  // Word 0 occupies bits [31:0], Word 7 occupies bits [255:224].
  typedef struct packed {
    logic [31:0]          aux_word_hi;
    logic [31:0]          aux_word_lo;
    logic [31:0]          base_ch2_beat;
    logic [31:0]          base_ch1_beat;
    logic [31:0]          base_ch0_beat;
    logic [15:0]          dim_n_ch2;
    logic [15:0]          dim_n_ch1;
    logic [15:0]          dim_n_ch0;
    logic [15:0]          dim_k;
    logic [1:0]           gamma_sub_idx;
    logic [5:0]           layer_idx;
    logic                 flag_use_csr_step;
    logic                 flag_moe_asym_split;
    logic                 flag_kv_write_en;
    logic                 flag_last_desc;
    logic                 flag_push_ocm;
    logic                 flag_prefetch_hint;
    logic                 flag_rope_en;
    logic                 flag_qkn_en;
    logic                 flag_direct_stream;
    logic                 flag_res_add;
    logic [2:0]           ch_mask;
    airtllm_reduce_mode_e hub_reduce_mode;
    airtllm_act_fmt_e     act_fmt;
    airtllm_wgt_fmt_e     wgt_fmt;
    airtllm_opcode_e      opcode;
  } airtllm_desc_t;

  // FA-2 geometry word packed inside aux_word_lo for OP_FA2_ATTN.
  typedef struct packed {
    logic [6:0]           qkn_gamma_slot;
    logic [1:0]           rope_theta_sel;
    logic [3:0]           n_kv_heads_ch2;
    logic [3:0]           n_kv_heads_ch1;
    logic [3:0]           n_kv_heads_ch0;
    logic [2:0]           gqa_ratio;
    logic [3:0]           head_dim_div16;
    logic [3:0]           reserved_fa;
  } airtllm_fa2_geom_t;

  // 512-bit tile command payload (serialized as 4 x 128b beats).
  typedef struct packed {
    logic [31:0]          kv_head_stride_beats;
    logic [3:0]           kv_len_hi;
    logic [3:0]           pos_hi;
    logic [19:0]          reserved_cmd;
    logic [15:0]          sub_n_blk_cnt;
    logic [15:0]          row_base_idx;
    logic [15:0]          moe_expert_id;
    logic [19:0]          boot_beats_hi;
    logic [11:0]          boot_beats_lo;
    logic [15:0]          prefetch_kblks;
    logic [17:0]          vocab_base_id;
    logic [17:0]          vocab_valid_cnt;
    logic [31:0]          rms_eps_fp32;
    logic [31:0]          fa2_or_sc_cfg;
    logic [31:0]          tscale_fp32;
    logic [31:0]          prefetch_base_beat;
    logic [31:0]          aux_base_beat;
    logic [31:0]          wgt_base_beat;
    logic [15:0]          dim_n_offset_div16;
    logic [15:0]          kv_len;
    logic [15:0]          pos;
    logic [7:0]           layer_idx;
    logic [7:0]           batch_m;
    logic [15:0]          dim_n;
    logic [15:0]          dim_k;
    logic [12:0]          cmd_flags;
    logic [7:0]           cmd_seq_tag;
    logic [1:0]           ch_id;
    airtllm_act_fmt_e     act_fmt;
    airtllm_wgt_fmt_e     wgt_fmt;
    airtllm_opcode_e      opcode;
  } airtllm_cmd_pkt_t;

  // 186-bit tile completion event payload (serialized as 3 x 64b beats, Beat 2[63:58] = 0).
  typedef struct packed {
    logic [9:0]           status_ext;
    logic [15:0]          beats_transferred;
    logic [31:0]          cyc_pf_stall;
    logic [31:0]          cyc_dma_stall;
    logic [31:0]          cyc_dsp_active;
    logic [31:0]          cyc_total;
    logic [7:0]           tile_dbg_flags;
    airtllm_opcode_e      opcode_done;
    logic [7:0]           err_code;
    logic                 evt_err;
    logic [1:0]           ch_id;
    logic [7:0]           cmd_seq_tag;
  } airtllm_evt_pkt_t;

  // 96-bit native memory read request packet.
  typedef struct packed {
    logic [15:0]              reserved_req;
    logic [15:0]              req_id;
    logic                     is_scheme_a_boot;
    logic                     need_fence;
    airtllm_hub_aux_e         hub_aux_dest;
    airtllm_ps_mode_e         ps_mode;
    airtllm_mem_tag_e         dest_tag;
    logic [15:0]              num_beats;
    logic [AXI_HP_ADDR_W-1:0] base_addr;
  } airtllm_mem_req_t;

  // 2-bit write-completion barrier event.
  typedef struct packed {
    logic                 wr_err_flag;
    logic                 wr_done_pulse;
  } airtllm_wr_done_t;

  // 133-bit packed activation / result stream beat ({beat_last, beat_user, beat_data}).
  typedef struct packed {
    logic                 beat_last;
    airtllm_tuser_e       beat_user;
    logic [127:0]         beat_data;
  } airtllm_stream_beat_t;

  // TopK-16 internal slot entry (32b FP32 score + 18b global vocab ID).
  typedef struct packed {
    logic [31:0]          score_fp32;
    logic [TOPK_ID_W-1:0] vocab_id;
  } airtllm_topk_slot_t;

  // Per-column DSP weight feed packet (112 bits per column).
  typedef struct packed {
    logic [7:0]           reserved_wgt;
    logic [3:0]           grp_idx;
    logic                 w8_mode;
    logic [2:0]           band_en;
    logic [7:0]           valid_nz;
    logic [23:0]          opmode_z_vec;
    logic [63:0]          wgt_int8_vec;
  } airtllm_dsp_wgt_col_t;

  // Per-column DSP accumulator output packet (192 bits = 6 x 32b row-band lanes).
  typedef struct packed {
    logic [31:0]          b2_r1_acc;
    logic [31:0]          b2_r0_acc;
    logic [31:0]          b1_r1_acc;
    logic [31:0]          b1_r0_acc;
    logic [31:0]          b0_r1_acc;
    logic [31:0]          b0_r0_acc;
  } airtllm_dsp_acc_col_t;

  // NVFP4 E2M1 magnitude LUT scaled by 2x into exact signed 5-bit integers.
  localparam bit [3:0] NVFP4_MAG_2X_LUT [0:7] = '{
    4'd0, 4'd1, 4'd2, 4'd3, 4'd4, 4'd6, 4'd8, 4'd12
  };

  // 64-entry FP32 inv_k LUTROM indexed by (dim_k[12:6] - 7'd1) for dim_k = 64..4096.
  localparam bit [31:0] INV_K_LUT [0:63] = '{
    32'h3C800000, 32'h3C000000, 32'h3BAAAAAB, 32'h3B800000,
    32'h3B4CCCCD, 32'h3B2AAAAB, 32'h3B124925, 32'h3B000000,
    32'h3AE38E39, 32'h3ACCCCCD, 32'h3ABA2E8C, 32'h3AAAAAAB,
    32'h3A9D89D9, 32'h3A924925, 32'h3A888889, 32'h3A800000,
    32'h3A70F0F1, 32'h3A638E39, 32'h3A579436, 32'h3A4CCCCD,
    32'h3A430C31, 32'h3A3A2E8C, 32'h3A321643, 32'h3A2AAAAB,
    32'h3A23D70A, 32'h3A1D89D9, 32'h3A17B426, 32'h3A124925,
    32'h3A0D3DCB, 32'h3A088889, 32'h3A042108, 32'h3A000000,
    32'h39F83E10, 32'h39F0F0F1, 32'h39EA0EA1, 32'h39E38E39,
    32'h39DD67C9, 32'h39D79436, 32'h39D20D21, 32'h39CCCCCD,
    32'h39C7CE0C, 32'h39C30C31, 32'h39BE82FA, 32'h39BA2E8C,
    32'h39B60B61, 32'h39B21643, 32'h39AE4C41, 32'h39AAAAAB,
    32'h39A72F05, 32'h39A3D70A, 32'h39A0A0A1, 32'h399D89D9,
    32'h399A90E8, 32'h3997B426, 32'h3994F209, 32'h39924925,
    32'h398FB824, 32'h398D3DCB, 32'h398AD8F3, 32'h39888889,
    32'h39864B8A, 32'h39842108, 32'h39820821, 32'h39800000
  };

  // 128-entry FP32 2nd-order Taylor exp2(f) LUTROM for f in [0, 1), bin i = floor(f * 128).
  localparam bit [31:0] EXP2_C0_LUT [0:127] = '{
    32'h3F800000, 32'h3F80B1ED, 32'h3F8164D2, 32'h3F8218AF,
    32'h3F82CD87, 32'h3F838359, 32'h3F843A29, 32'h3F84F1F6,
    32'h3F85AAC3, 32'h3F866491, 32'h3F871F62, 32'h3F87DB35,
    32'h3F88980F, 32'h3F8955EE, 32'h3F8A14D5, 32'h3F8AD4C6,
    32'h3F8B95C2, 32'h3F8C57CA, 32'h3F8D1ADF, 32'h3F8DDF04,
    32'h3F8EA43A, 32'h3F8F6A81, 32'h3F9031DC, 32'h3F90FA4D,
    32'h3F91C3D3, 32'h3F928E72, 32'h3F935A2B, 32'h3F9426FF,
    32'h3F94F4F0, 32'h3F95C3FF, 32'h3F96942D, 32'h3F97657D,
    32'h3F9837F0, 32'h3F990B88, 32'h3F99E046, 32'h3F9AB62B,
    32'h3F9B8D3A, 32'h3F9C6573, 32'h3F9D3EDA, 32'h3F9E196E,
    32'h3F9EF532, 32'h3F9FD228, 32'h3FA0B051, 32'h3FA18FAF,
    32'h3FA27043, 32'h3FA3520F, 32'h3FA43516, 32'h3FA51958,
    32'h3FA5FED7, 32'h3FA6E595, 32'h3FA7CD94, 32'h3FA8B6D5,
    32'h3FA9A15B, 32'h3FAA8D26, 32'h3FAB7A3A, 32'h3FAC6897,
    32'h3FAD583F, 32'h3FAE4934, 32'h3FAF3B79, 32'h3FB02F0E,
    32'h3FB123F6, 32'h3FB21A32, 32'h3FB311C4, 32'h3FB40AAF,
    32'h3FB504F3, 32'h3FB60094, 32'h3FB6FD92, 32'h3FB7FBF0,
    32'h3FB8FBAF, 32'h3FB9FCD2, 32'h3FBAFF5B, 32'h3FBC034A,
    32'h3FBD08A4, 32'h3FBE0F68, 32'h3FBF179A, 32'h3FC0213B,
    32'h3FC12C4D, 32'h3FC238D2, 32'h3FC346CD, 32'h3FC4563F,
    32'h3FC5672A, 32'h3FC67991, 32'h3FC78D75, 32'h3FC8A2D8,
    32'h3FC9B9BE, 32'h3FCAD226, 32'h3FCBEC15, 32'h3FCD078C,
    32'h3FCE248C, 32'h3FCF4319, 32'h3FD06334, 32'h3FD184DF,
    32'h3FD2A81E, 32'h3FD3CCF1, 32'h3FD4F35B, 32'h3FD61B5E,
    32'h3FD744FD, 32'h3FD87039, 32'h3FD99D16, 32'h3FDACB94,
    32'h3FDBFBB8, 32'h3FDD2D82, 32'h3FDE60F5, 32'h3FDF9613,
    32'h3FE0CCDF, 32'h3FE2055B, 32'h3FE33F89, 32'h3FE47B6D,
    32'h3FE5B907, 32'h3FE6F85B, 32'h3FE8396A, 32'h3FE97C38,
    32'h3FEAC0C7, 32'h3FEC0719, 32'h3FED4F30, 32'h3FEE9910,
    32'h3FEFE4BA, 32'h3FF13231, 32'h3FF28177, 32'h3FF3D290,
    32'h3FF5257D, 32'h3FF67A41, 32'h3FF7D0DF, 32'h3FF9295A,
    32'h3FFA83B3, 32'h3FFBDFED, 32'h3FFD3E0C, 32'h3FFE9E11
  };

  localparam bit [31:0] EXP2_C1_LUT [0:127] = '{
    32'h3F317218, 32'h3F3268C1, 32'h3F3360C0, 32'h3F345A19,
    32'h3F3554CC, 32'h3F3650DB, 32'h3F374E49, 32'h3F384D17,
    32'h3F394D47, 32'h3F3A4EDC, 32'h3F3B51D6, 32'h3F3C5639,
    32'h3F3D5C05, 32'h3F3E633D, 32'h3F3F6BE4, 32'h3F4075FA,
    32'h3F418182, 32'h3F428E7D, 32'h3F439CEF, 32'h3F44ACD9,
    32'h3F45BE3D, 32'h3F46D11C, 32'h3F47E57A, 32'h3F48FB58,
    32'h3F4A12B8, 32'h3F4B2B9D, 32'h3F4C4608, 32'h3F4D61FB,
    32'h3F4E7F79, 32'h3F4F9E85, 32'h3F50BF1F, 32'h3F51E14A,
    32'h3F530509, 32'h3F542A5D, 32'h3F555149, 32'h3F5679CF,
    32'h3F57A3F1, 32'h3F58CFB1, 32'h3F59FD12, 32'h3F5B2C16,
    32'h3F5C5CC0, 32'h3F5D8F11, 32'h3F5EC30B, 32'h3F5FF8B2,
    32'h3F613007, 32'h3F62690D, 32'h3F63A3C6, 32'h3F64E035,
    32'h3F661E5B, 32'h3F675E3C, 32'h3F689FD9, 32'h3F69E335,
    32'h3F6B2853, 32'h3F6C6F35, 32'h3F6DB7DD, 32'h3F6F024E,
    32'h3F704E8A, 32'h3F719C94, 32'h3F72EC6F, 32'h3F743E1C,
    32'h3F75919F, 32'h3F76E6F9, 32'h3F783E2E, 32'h3F799741,
    32'h3F7AF233, 32'h3F7C4F07, 32'h3F7DADC0, 32'h3F7F0E60,
    32'h3F803876, 32'h3F80EAB1, 32'h3F819DE5, 32'h3F825212,
    32'h3F830739, 32'h3F83BD5C, 32'h3F84747C, 32'h3F852C9A,
    32'h3F85E5B9, 32'h3F869FD9, 32'h3F875AFB, 32'h3F881722,
    32'h3F88D44F, 32'h3F899282, 32'h3F8A51BD, 32'h3F8B1203,
    32'h3F8BD354, 32'h3F8C95B1, 32'h3F8D591D, 32'h3F8E1D98,
    32'h3F8EE324, 32'h3F8FA9C3, 32'h3F907177, 32'h3F913A3F,
    32'h3F92041F, 32'h3F92CF17, 32'h3F939B2A, 32'h3F946858,
    32'h3F9536A4, 32'h3F96060E, 32'h3F96D698, 32'h3F97A845,
    32'h3F987B15, 32'h3F994F0A, 32'h3F9A2425, 32'h3F9AFA69,
    32'h3F9BD1D6, 32'h3F9CAA6F, 32'h3F9D8436, 32'h3F9E5F2A,
    32'h3F9F3B50, 32'h3FA018A7, 32'h3FA0F732, 32'h3FA1D6F2,
    32'h3FA2B7E9, 32'h3FA39A19, 32'h3FA47D84, 32'h3FA5622A,
    32'h3FA6480F, 32'h3FA72F33, 32'h3FA81798, 32'h3FA90140,
    32'h3FA9EC2D, 32'h3FAAD861, 32'h3FABC5DD, 32'h3FACB4A3,
    32'h3FADA4B5, 32'h3FAE9614, 32'h3FAF88C4, 32'h3FB07CC4
  };

  localparam bit [31:0] EXP2_C2_LUT [0:127] = '{
    32'h3E75FDF0, 32'h3E7753E1, 32'h3E78ABAE, 32'h3E7A0558,
    32'h3E7B60E3, 32'h3E7CBE51, 32'h3E7E1DA5, 32'h3E7F7EE1,
    32'h3E807104, 32'h3E81238E, 32'h3E81D711, 32'h3E828B8D,
    32'h3E834104, 32'h3E83F777, 32'h3E84AEE8, 32'h3E856758,
    32'h3E8620C8, 32'h3E86DB3A, 32'h3E8796B0, 32'h3E885329,
    32'h3E8910A9, 32'h3E89CF30, 32'h3E8A8EC0, 32'h3E8B4F5B,
    32'h3E8C1101, 32'h3E8CD3B4, 32'h3E8D9776, 32'h3E8E5C48,
    32'h3E8F222B, 32'h3E8FE922, 32'h3E90B12D, 32'h3E917A4E,
    32'h3E924487, 32'h3E930FD9, 32'h3E93DC45, 32'h3E94A9CE,
    32'h3E957875, 32'h3E96483A, 32'h3E971921, 32'h3E97EB2A,
    32'h3E98BE57, 32'h3E9992A9, 32'h3E9A6822, 32'h3E9B3EC5,
    32'h3E9C1691, 32'h3E9CEF8A, 32'h3E9DC9B0, 32'h3E9EA506,
    32'h3E9F818C, 32'h3EA05F45, 32'h3EA13E32, 32'h3EA21E55,
    32'h3EA2FFAF, 32'h3EA3E243, 32'h3EA4C612, 32'h3EA5AB1D,
    32'h3EA69167, 32'h3EA778F1, 32'h3EA861BD, 32'h3EA94BCC,
    32'h3EAA3721, 32'h3EAB23BC, 32'h3EAC11A1, 32'h3EAD00D0,
    32'h3EADF14C, 32'h3EAEE316, 32'h3EAFD631, 32'h3EB0CA9D,
    32'h3EB1C05D, 32'h3EB2B772, 32'h3EB3AFDF, 32'h3EB4A9A6,
    32'h3EB5A4C7, 32'h3EB6A146, 32'h3EB79F24, 32'h3EB89E62,
    32'h3EB99F03, 32'h3EBAA109, 32'h3EBBA476, 32'h3EBCA94B,
    32'h3EBDAF8B, 32'h3EBEB738, 32'h3EBFC053, 32'h3EC0CADE,
    32'h3EC1D6DC, 32'h3EC2E44F, 32'h3EC3F338, 32'h3EC50399,
    32'h3EC61575, 32'h3EC728CE, 32'h3EC83DA6, 32'h3EC953FF,
    32'h3ECA6BDA, 32'h3ECB853A, 32'h3ECCA022, 32'h3ECDBC93,
    32'h3ECEDA8F, 32'h3ECFFA19, 32'h3ED11B32, 32'h3ED23DDD,
    32'h3ED3621D, 32'h3ED487F2, 32'h3ED5AF60, 32'h3ED6D869,
    32'h3ED8030F, 32'h3ED92F53, 32'h3EDA5D39, 32'h3EDB8CC3,
    32'h3EDCBDF3, 32'h3EDDF0CB, 32'h3EDF254D, 32'h3EE05B7C,
    32'h3EE1935B, 32'h3EE2CCEB, 32'h3EE4082F, 32'h3EE54529,
    32'h3EE683DC, 32'h3EE7C449, 32'h3EE90674, 32'h3EEA4A5F,
    32'h3EEB900D, 32'h3EECD77E, 32'h3EEE20B8, 32'h3EEF6BBA,
    32'h3EF0B889, 32'h3EF20727, 32'h3EF35795, 32'h3EF4A9D8
  };

  // 128-entry FP32 rsqrt seed LUTROM indexed by {exp_unbiased[0], mant[22:17]}.
  localparam bit [31:0] RSQRT_SEED_LUT [0:127] = '{
    32'h3F7F017E, 32'h3F7D0D3E, 32'h3F7B2452, 32'h3F79464E,
    32'h3F7772CB, 32'h3F75A969, 32'h3F73E9CB, 32'h3F723399,
    32'h3F708681, 32'h3F6EE232, 32'h3F6D4660, 32'h3F6BB2C5,
    32'h3F6A271A, 32'h3F68A31D, 32'h3F672691, 32'h3F65B139,
    32'h3F6442DB, 32'h3F62DB41, 32'h3F617A36, 32'h3F601F87,
    32'h3F5ECB04, 32'h3F5D7C7F, 32'h3F5C33CC, 32'h3F5AF0BF,
    32'h3F59B330, 32'h3F587AF7, 32'h3F5747EE, 32'h3F5619F2,
    32'h3F54F0DF, 32'h3F53CC93, 32'h3F52ACEE, 32'h3F5191D1,
    32'h3F507B1D, 32'h3F4F68B6, 32'h3F4E5A7F, 32'h3F4D505E,
    32'h3F4C4A38, 32'h3F4B47F4, 32'h3F4A497A, 32'h3F494EB3,
    32'h3F485787, 32'h3F4763E2, 32'h3F4673AC, 32'h3F4586D3,
    32'h3F449D42, 32'h3F43B6E6, 32'h3F42D3AD, 32'h3F41F383,
    32'h3F411659, 32'h3F403C1C, 32'h3F3F64BD, 32'h3F3E902C,
    32'h3F3DBE58, 32'h3F3CEF34, 32'h3F3C22B1, 32'h3F3B58C0,
    32'h3F3A9154, 32'h3F39CC60, 32'h3F3909D6, 32'h3F3849AA,
    32'h3F378BD0, 32'h3F36D03D, 32'h3F3616E4, 32'h3F355FBA,
    32'h3F3450FC, 32'h3F32EF41, 32'h3F319589, 32'h3F304387,
    32'h3F2EF8F2, 32'h3F2DB587, 32'h3F2C7904, 32'h3F2B432A,
    32'h3F2A13C0, 32'h3F28EA8C, 32'h3F27C759, 32'h3F26A9F4,
    32'h3F25922C, 32'h3F247FD3, 32'h3F2372BD, 32'h3F226ABE,
    32'h3F2167AF, 32'h3F206968, 32'h3F1F6FC4, 32'h3F1E7AA0,
    32'h3F1D89D9, 32'h3F1C9D4E, 32'h3F1BB4E1, 32'h3F1AD073,
    32'h3F19EFE6, 32'h3F191320, 32'h3F183A05, 32'h3F17647C,
    32'h3F16926C, 32'h3F15C3BC, 32'h3F14F857, 32'h3F143026,
    32'h3F136B13, 32'h3F12A90B, 32'h3F11E9F9, 32'h3F112DCA,
    32'h3F10746D, 32'h3F0FBDCE, 32'h3F0F09DD, 32'h3F0E5889,
    32'h3F0DA9C2, 32'h3F0CFD79, 32'h3F0C539F, 32'h3F0BAC25,
    32'h3F0B06FD, 32'h3F0A641A, 32'h3F09C36D, 32'h3F0924EC,
    32'h3F088889, 32'h3F07EE37, 32'h3F0755ED, 32'h3F06BF9E,
    32'h3F062B40, 32'h3F0598C7, 32'h3F05082A, 32'h3F04795F,
    32'h3F03EC5C, 32'h3F036117, 32'h3F02D788, 32'h3F024FA6,
    32'h3F01C967, 32'h3F0144C4, 32'h3F00C1B4, 32'h3F004030
  };

  // Mode A 16 KiB superblock address splice: lane = addr[13:12].
  function automatic logic [AXI_HP_ADDR_W-1:0] modea_hp_addr(
    input logic [AXI_HP_ADDR_W-1:0] base_addr,
    input logic [31:0]              beat_idx,
    input logic [1:0]               lane_id
  );
    logic [AXI_HP_ADDR_W-1:0] byte_offset;
    begin
      byte_offset   = {2'd0, beat_idx[31:8], lane_id, beat_idx[7:0], 4'd0};
      modea_hp_addr = base_addr + byte_offset;
    end
  endfunction

  // PL DDR4 MIG bank-interleave bit swap addr[15] <-> addr[12] (applied after 4 KiB split).
  function automatic logic [AXI_MIG_ADDR_W-1:0] pl_mig_bank_swap(
    input logic [AXI_MIG_ADDR_W-1:0] linear_addr
  );
    logic [AXI_MIG_ADDR_W-1:0] swapped_addr;
    begin
      swapped_addr                      = linear_addr;
      swapped_addr[PL_MIG_BANK_SWAP_HI] = linear_addr[PL_MIG_BANK_SWAP_LO];
      swapped_addr[PL_MIG_BANK_SWAP_LO] = linear_addr[PL_MIG_BANK_SWAP_HI];
      pl_mig_bank_swap                  = swapped_addr;
    end
  endfunction

  // OCM write guard check: returns 1'b1 iff addr is inside [0x00_FFFC_0000, 0x00_FFFE_A000).
  function automatic logic ocm_addr_is_safe(
    input logic [AXI_HP_ADDR_W-1:0] target_addr
  );
    begin
      ocm_addr_is_safe = (target_addr >= OCM_SAFE_BASE) && (target_addr < OCM_SAFE_LIMIT);
    end
  endfunction

  // BF16 to IEEE-754 FP32 zero-cost expansion ({bf16, 16'h0}).
  function automatic logic [31:0] bf16_to_fp32(
    input logic [15:0] bf16_val
  );
    begin
      bf16_to_fp32 = {bf16_val, 16'h0000};
    end
  endfunction

  // IEEE-754 FP32 ordering comparison: returns 1'b1 iff lhs_fp32 > rhs_fp32 (non-NaN).
  function automatic logic fp32_gt(
    input logic [31:0] lhs_fp32,
    input logic [31:0] rhs_fp32
  );
    logic        lhs_neg;
    logic        rhs_neg;
    logic        both_zero;
    logic [30:0] lhs_mag;
    logic [30:0] rhs_mag;
    begin
      lhs_neg   = lhs_fp32[31];
      rhs_neg   = rhs_fp32[31];
      lhs_mag   = lhs_fp32[30:0];
      rhs_mag   = rhs_fp32[30:0];
      both_zero = (lhs_mag == 31'd0) && (rhs_mag == 31'd0);
      if (both_zero) begin
        fp32_gt = 1'b0;
      end else if (lhs_neg != rhs_neg) begin
        fp32_gt = rhs_neg;
      end else if (!lhs_neg) begin
        fp32_gt = (lhs_mag > rhs_mag);
      end else begin
        fp32_gt = (lhs_mag < rhs_mag);
      end
    end
  endfunction

  /* verilator lint_on UNUSEDPARAM */
endpackage
