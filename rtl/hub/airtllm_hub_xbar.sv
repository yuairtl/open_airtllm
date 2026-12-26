// Hub crossbar routing 256b PS returns, activations, TopK, and OCM writes with isolated slices.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_hub_xbar (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_hub_cfg_word,
  /* verilator lint_on UNUSEDSIGNAL */
  // Inputs from NQ, MoE, TopK, OCM cmd, and 256b PS-HP read return.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_norm_act_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_norm_act_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_norm_act_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_norm_act_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_norm_act_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_moe_act_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_moe_act_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_moe_act_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_moe_act_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_moe_act_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_topk_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_topk_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_topk_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_topk_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_wr_cmd_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_wr_cmd_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_wr_cmd_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_wr_cmd_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ps_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ps_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [255:0] i_ps_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ps_rd_ret_last,
  // Three independent sliced broadcast outputs to CH0/CH1/CH2.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch0_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_ch0_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_act_ch0_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_act_ch0_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch0_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch1_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_ch1_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_act_ch1_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_act_ch1_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch1_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_ch2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_act_ch2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_act_ch2_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch2_tlast,
  // OCM write out and PS-aux demux outputs (Emb, Gamma, Bias, Desc).
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_ocm_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_ocm_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_ocm_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_ocm_wr_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_emb_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_emb_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_emb_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_emb_out_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_emb_out_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_gamma_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_gamma_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_gamma_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_gamma_out_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_bias_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_bias_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_bias_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_bias_out_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_desc_load_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_desc_load_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_desc_load_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_desc_load_tlast
);
  localparam bit [1:0] PS_DST_BOOT_CH01 = 2'd0;
  localparam bit [1:0] PS_DST_EMB       = 2'd1;
  localparam bit [1:0] PS_DST_GAMMA     = 2'd2;
  localparam bit [1:0] PS_DST_BIAS_DESC = 2'd3;
  localparam bit [2:0] TOPK_LAST_BEAT   = 3'd7;
  localparam bit [2:0] CH_MASK_ALL      = 3'b111;

  typedef enum logic [3:0] {
    OCM_HDR       = 4'b0001,
    OCM_TOPK_BUF  = 4'b0010,
    OCM_TOPK_LIVE = 4'b0100,
    OCM_TELEM     = 4'b1000
  } ocm_state_e;

  // Stage-2 local reset register (control FFs only, no BUFG promotion).
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  logic rst_released_q;

  // 1-stage local config shadow registers decoded from i_hub_cfg_word.
  logic [4:0] cfg_opcode_q;
  logic [2:0] cfg_ch_mask_q;
  logic       cfg_emb_is_bf16_q;
  logic [1:0] cfg_ps_dst_q;
  logic       cfg_desc_load_q;
  logic       cfg_soft_clr_q;

  // Derived registered-config routing mode flags.
  logic       cfg_soft_clr;
  logic       act_is_boot;
  logic       act_is_qkn;
  logic       act_use_ps;
  logic       act_dual_ch_boot;
  logic       ps_to_emb;
  logic       ps_to_gamma;
  logic       ps_to_bias;
  logic       ps_to_desc;
  logic       run_enabled;

  // Broadcast activation output slice control registers.
  logic       act_ch0_valid_q;
  logic       act_ch1_valid_q;
  logic       act_ch2_valid_q;

  // Independent 1-stage reset-free output data slices (3 x 133 FF) breaking broadcast fly-lines.
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic [127:0] act_ch0_data_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic [3:0]   act_ch0_user_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic         act_ch0_last_q;

  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic [127:0] act_ch1_data_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic [3:0]   act_ch1_user_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic         act_ch1_last_q;

  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic [127:0] act_ch2_data_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic [3:0]   act_ch2_user_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic         act_ch2_last_q;

  // PS-aux demux output slice control and reset-free datapath registers.
  logic         emb_out_valid_q;
  logic         gamma_out_valid_q;
  logic         bias_out_valid_q;
  logic         desc_load_valid_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] emb_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   emb_out_user_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         emb_out_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] gamma_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         gamma_out_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] bias_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         bias_out_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] desc_load_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         desc_load_last_q;

  // OCM write assembler FSM and 8x128b reset-free TopK decoupling LUTRAM.
  (* fsm_encoding = "one_hot" *)
  ocm_state_e   ocm_state_q;
  logic         ocm_has_telem_q;
  logic         ocm_wr_valid_q;
  logic [2:0]   topk_wr_idx_q;
  logic         topk_wr_active_q;
  logic         topk_stored_q;
  logic [2:0]   topk_rd_idx_q;

  (* ram_style = "distributed" *)
  logic [127:0] topk_buf_mem [0:7];

  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] ocm_wr_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         ocm_wr_last_q;

  // Handshake and mux wires.
  logic         ch0_can_accept;
  logic         ch1_can_accept;
  logic         ch2_can_accept;
  logic         bcast_ready;
  logic         bcast_src_valid;
  logic         bcast_fire;
  logic [127:0] bcast_ch0_data;
  logic [127:0] bcast_ch1_data;
  logic [127:0] bcast_ch2_data;
  logic [3:0]   bcast_user;
  logic         bcast_last;

  logic         emb_can_accept;
  logic         gamma_can_accept;
  logic         bias_can_accept;
  logic         desc_can_accept;
  logic         ps_emb_fire;
  logic         ps_gamma_fire;
  logic         ps_bias_fire;
  logic         ps_desc_fire;

  logic         ocm_can_accept;
  logic         hdr_has_topk;
  logic         hdr_has_telem;
  logic         hdr_telem_follows;
  logic         hdr_fire;
  logic         telem_fire;
  logic         topk_live_fire;
  logic         topk_buf_wr_fire;
  logic         topk_buf_rd_fire;

  // Stage-2 local reset register (input already synchronous to clk_hp).
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 local reset root register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  assign cfg_soft_clr = i_hub_cfg_valid && i_hub_cfg_word[19];

  // Local config shadow register and reset-release gate (same-cycle soft clear across blocks).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q    <= 1'b0;
      cfg_opcode_q      <= airtllm_pkg::OP_NOP;
      cfg_ch_mask_q     <= CH_MASK_ALL;
      cfg_emb_is_bf16_q <= 1'b0;
      cfg_ps_dst_q      <= PS_DST_BOOT_CH01;
      cfg_desc_load_q   <= 1'b0;
      cfg_soft_clr_q    <= 1'b0;
    end else if (cfg_soft_clr) begin
      rst_released_q    <= 1'b0;
      cfg_opcode_q      <= airtllm_pkg::OP_NOP;
      cfg_ch_mask_q     <= CH_MASK_ALL;
      cfg_emb_is_bf16_q <= 1'b0;
      cfg_ps_dst_q      <= PS_DST_BOOT_CH01;
      cfg_desc_load_q   <= 1'b0;
      cfg_soft_clr_q    <= 1'b1;
    end else begin
      rst_released_q <= 1'b1;
      cfg_soft_clr_q <= 1'b0;
      if (i_hub_cfg_valid) begin
        cfg_opcode_q      <= i_hub_cfg_word[4:0];
        cfg_ch_mask_q     <= i_hub_cfg_word[11:9];
        cfg_emb_is_bf16_q <= i_hub_cfg_word[13];
        cfg_ps_dst_q      <= i_hub_cfg_word[60:59];
        cfg_desc_load_q   <= i_hub_cfg_word[61];
      end
    end
  end

  // Route selection derived purely from local config shadow registers.
  assign run_enabled      = rst_released_q && (!cfg_soft_clr_q) && (!cfg_soft_clr);
  assign act_is_boot      = (cfg_opcode_q == airtllm_pkg::OP_BOOT_WGT_LOAD) &&
      (cfg_ps_dst_q == PS_DST_BOOT_CH01);
  assign act_is_qkn       = (cfg_opcode_q == airtllm_pkg::OP_LOAD_QKN_GAMMA);
  assign act_use_ps       = act_is_boot || act_is_qkn;
  assign act_dual_ch_boot = act_is_boot && cfg_ch_mask_q[0] && cfg_ch_mask_q[1];

  assign ps_to_emb   = (!act_use_ps) && (cfg_ps_dst_q == PS_DST_EMB);
  assign ps_to_gamma = (!act_use_ps) && (cfg_ps_dst_q == PS_DST_GAMMA);
  assign ps_to_bias  = (!act_use_ps) && (cfg_ps_dst_q == PS_DST_BIAS_DESC) && (!cfg_desc_load_q);
  assign ps_to_desc  = (!act_use_ps) && (cfg_ps_dst_q == PS_DST_BIAS_DESC) && cfg_desc_load_q;

  // Broadcast slice readiness and source selection.
  assign ch0_can_accept = (!act_ch0_valid_q) || m_axis_act_ch0_tready;
  assign ch1_can_accept = (!act_ch1_valid_q) || m_axis_act_ch1_tready;
  assign ch2_can_accept = (!act_ch2_valid_q) || m_axis_act_ch2_tready;

  assign bcast_ready = run_enabled &&
      ((!cfg_ch_mask_q[0]) || ch0_can_accept) &&
      ((!cfg_ch_mask_q[1]) || ch1_can_accept) &&
      ((!cfg_ch_mask_q[2]) || ch2_can_accept);

  always_comb begin
    bcast_src_valid = 1'b0;
    bcast_ch0_data  = s_axis_norm_act_tdata;
    bcast_ch1_data  = s_axis_norm_act_tdata;
    bcast_ch2_data  = s_axis_norm_act_tdata;
    bcast_user      = s_axis_norm_act_tuser;
    bcast_last      = s_axis_norm_act_tlast;

    if (act_use_ps) begin
      bcast_src_valid = i_ps_rd_ret_valid;
      bcast_ch0_data  = i_ps_rd_ret_data[127:0];
      bcast_ch1_data  = act_dual_ch_boot ? i_ps_rd_ret_data[255:128] : i_ps_rd_ret_data[127:0];
      bcast_ch2_data  = i_ps_rd_ret_data[127:0];
      bcast_user      = act_is_qkn ? airtllm_pkg::TUSER_QKN_GAMMA :
          airtllm_pkg::TUSER_BOOT_WGT_DATA;
      bcast_last      = i_ps_rd_ret_last;
    end else if (s_axis_norm_act_tvalid) begin
      // Quantized activations (incl. MoE gathered expert chunks) always arrive on s_axis_norm_act.
      bcast_src_valid = 1'b1;
    end else begin
      bcast_src_valid = s_axis_moe_act_tvalid;
      bcast_ch0_data  = s_axis_moe_act_tdata;
      bcast_ch1_data  = s_axis_moe_act_tdata;
      bcast_ch2_data  = s_axis_moe_act_tdata;
      bcast_user      = s_axis_moe_act_tuser;
      bcast_last      = s_axis_moe_act_tlast;
    end
  end

  assign bcast_fire             = bcast_src_valid && bcast_ready;
  assign s_axis_norm_act_tready = (!act_use_ps) && bcast_ready;
  assign s_axis_moe_act_tready  = (!act_use_ps) && (!s_axis_norm_act_tvalid) && bcast_ready;

  // PS-aux demux readiness and fires.
  assign emb_can_accept   = run_enabled && ((!emb_out_valid_q) || m_axis_emb_out_tready);
  assign gamma_can_accept = run_enabled && ((!gamma_out_valid_q) || m_axis_gamma_out_tready);
  assign bias_can_accept  = run_enabled && ((!bias_out_valid_q) || m_axis_bias_out_tready);
  assign desc_can_accept  = run_enabled && ((!desc_load_valid_q) || m_axis_desc_load_tready);

  always_comb begin
    if (act_use_ps) begin
      o_ps_rd_ret_ready = bcast_ready;
    end else if (ps_to_emb) begin
      o_ps_rd_ret_ready = emb_can_accept;
    end else if (ps_to_gamma) begin
      o_ps_rd_ret_ready = gamma_can_accept;
    end else if (ps_to_bias) begin
      o_ps_rd_ret_ready = bias_can_accept;
    end else if (ps_to_desc) begin
      o_ps_rd_ret_ready = desc_can_accept;
    end else begin
      o_ps_rd_ret_ready = 1'b0;
    end
  end

  assign ps_emb_fire   = i_ps_rd_ret_valid && ps_to_emb && emb_can_accept;
  assign ps_gamma_fire = i_ps_rd_ret_valid && ps_to_gamma && gamma_can_accept;
  assign ps_bias_fire  = i_ps_rd_ret_valid && ps_to_bias && bias_can_accept;
  assign ps_desc_fire  = i_ps_rd_ret_valid && ps_to_desc && desc_can_accept;

  // Broadcast slice control valid FFs.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      act_ch0_valid_q <= 1'b0;
      act_ch1_valid_q <= 1'b0;
      act_ch2_valid_q <= 1'b0;
    end else if (cfg_soft_clr) begin
      act_ch0_valid_q <= 1'b0;
      act_ch1_valid_q <= 1'b0;
      act_ch2_valid_q <= 1'b0;
    end else begin
      if (bcast_fire && cfg_ch_mask_q[0]) begin
        act_ch0_valid_q <= 1'b1;
      end else if (m_axis_act_ch0_tready) begin
        act_ch0_valid_q <= 1'b0;
      end

      if (bcast_fire && cfg_ch_mask_q[1]) begin
        act_ch1_valid_q <= 1'b1;
      end else if (m_axis_act_ch1_tready) begin
        act_ch1_valid_q <= 1'b0;
      end

      if (bcast_fire && cfg_ch_mask_q[2]) begin
        act_ch2_valid_q <= 1'b1;
      end else if (m_axis_act_ch2_tready) begin
        act_ch2_valid_q <= 1'b0;
      end
    end
  end

  // Three dedicated reset-free 133b output slices for CH0, CH1, and CH2.
  // rtl-quality: allow sequential-block-without-reset -- reset-free broadcast output slice CH0
  always_ff @(posedge i_clk) begin
    if (bcast_fire && cfg_ch_mask_q[0]) begin
      act_ch0_data_q <= bcast_ch0_data;
      act_ch0_user_q <= bcast_user;
      act_ch0_last_q <= bcast_last;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free broadcast output slice CH1
  always_ff @(posedge i_clk) begin
    if (bcast_fire && cfg_ch_mask_q[1]) begin
      act_ch1_data_q <= bcast_ch1_data;
      act_ch1_user_q <= bcast_user;
      act_ch1_last_q <= bcast_last;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free broadcast output slice CH2
  always_ff @(posedge i_clk) begin
    if (bcast_fire && cfg_ch_mask_q[2]) begin
      act_ch2_data_q <= bcast_ch2_data;
      act_ch2_user_q <= bcast_user;
      act_ch2_last_q <= bcast_last;
    end
  end

  // PS-aux demux control valid FFs.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      emb_out_valid_q   <= 1'b0;
      gamma_out_valid_q <= 1'b0;
      bias_out_valid_q  <= 1'b0;
      desc_load_valid_q <= 1'b0;
    end else if (cfg_soft_clr) begin
      emb_out_valid_q   <= 1'b0;
      gamma_out_valid_q <= 1'b0;
      bias_out_valid_q  <= 1'b0;
      desc_load_valid_q <= 1'b0;
    end else begin
      if (ps_emb_fire) begin
        emb_out_valid_q <= 1'b1;
      end else if (m_axis_emb_out_tready) begin
        emb_out_valid_q <= 1'b0;
      end

      if (ps_gamma_fire) begin
        gamma_out_valid_q <= 1'b1;
      end else if (m_axis_gamma_out_tready) begin
        gamma_out_valid_q <= 1'b0;
      end

      if (ps_bias_fire) begin
        bias_out_valid_q <= 1'b1;
      end else if (m_axis_bias_out_tready) begin
        bias_out_valid_q <= 1'b0;
      end

      if (ps_desc_fire) begin
        desc_load_valid_q <= 1'b1;
      end else if (m_axis_desc_load_tready) begin
        desc_load_valid_q <= 1'b0;
      end
    end
  end

  // PS-aux demux reset-free datapath slices (low 128b Mode C return, zero gearbox).
  // rtl-quality: allow sequential-block-without-reset -- reset-free PS-aux datapath slices
  always_ff @(posedge i_clk) begin
    if (ps_emb_fire) begin
      emb_out_data_q <= i_ps_rd_ret_data[127:0];
      emb_out_user_q <= cfg_emb_is_bf16_q ? airtllm_pkg::TUSER_ACT_BF16_DATA :
          airtllm_pkg::TUSER_RES_FP32;
      emb_out_last_q <= i_ps_rd_ret_last;
    end
    if (ps_gamma_fire) begin
      gamma_out_data_q <= i_ps_rd_ret_data[127:0];
      gamma_out_last_q <= i_ps_rd_ret_last;
    end
    if (ps_bias_fire) begin
      bias_out_data_q <= i_ps_rd_ret_data[127:0];
      bias_out_last_q <= i_ps_rd_ret_last;
    end
    if (ps_desc_fire) begin
      desc_load_data_q <= i_ps_rd_ret_data[127:0];
      desc_load_last_q <= i_ps_rd_ret_last;
    end
  end

  // OCM write stream assembler: Header (wr_cmd) -> 8x TopK (buf or live) -> Telemetry (wr_cmd).
  assign ocm_can_accept    = run_enabled && ((!ocm_wr_valid_q) || m_axis_ocm_wr_tready);
  assign hdr_has_topk      = s_axis_wr_cmd_tdata[112];
  assign hdr_has_telem     = s_axis_wr_cmd_tdata[113];
  assign hdr_telem_follows = hdr_has_telem && (!s_axis_wr_cmd_tlast);

  assign s_axis_wr_cmd_tready = ocm_can_accept &&
      (((ocm_state_q == OCM_HDR) && (!topk_wr_active_q)) || (ocm_state_q == OCM_TELEM));

  assign s_axis_topk_tready = run_enabled &&
      (((ocm_state_q == OCM_HDR) || (ocm_state_q == OCM_TELEM)) ||
       ((ocm_state_q == OCM_TOPK_LIVE) && ocm_can_accept));

  assign hdr_fire         = (ocm_state_q == OCM_HDR) && s_axis_wr_cmd_tvalid &&
      s_axis_wr_cmd_tready;
  assign telem_fire       = (ocm_state_q == OCM_TELEM) && s_axis_wr_cmd_tvalid &&
      s_axis_wr_cmd_tready;
  assign topk_live_fire   = (ocm_state_q == OCM_TOPK_LIVE) && s_axis_topk_tvalid &&
      s_axis_topk_tready;
  assign topk_buf_wr_fire = ((ocm_state_q == OCM_HDR) || (ocm_state_q == OCM_TELEM)) &&
      s_axis_topk_tvalid && s_axis_topk_tready;
  assign topk_buf_rd_fire = (ocm_state_q == OCM_TOPK_BUF) && ocm_can_accept;

  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      ocm_state_q      <= OCM_HDR;
      ocm_has_telem_q  <= 1'b0;
      ocm_wr_valid_q   <= 1'b0;
      topk_wr_idx_q    <= 3'd0;
      topk_wr_active_q <= 1'b0;
      topk_stored_q    <= 1'b0;
      topk_rd_idx_q    <= 3'd0;
    end else if (cfg_soft_clr) begin
      ocm_state_q      <= OCM_HDR;
      ocm_has_telem_q  <= 1'b0;
      ocm_wr_valid_q   <= 1'b0;
      topk_wr_idx_q    <= 3'd0;
      topk_wr_active_q <= 1'b0;
      topk_stored_q    <= 1'b0;
      topk_rd_idx_q    <= 3'd0;
    end else begin
      // Background TopK capture into 8x128b decoupling LUTRAM when not reading out.
      if (topk_buf_wr_fire) begin
        if (s_axis_topk_tlast || (topk_wr_idx_q == TOPK_LAST_BEAT)) begin
          topk_wr_idx_q    <= 3'd0;
          topk_wr_active_q <= 1'b0;
          topk_stored_q    <= 1'b1;
        end else begin
          topk_wr_idx_q    <= topk_wr_idx_q + 3'd1;
          topk_wr_active_q <= 1'b1;
          topk_stored_q    <= 1'b0;
        end
      end

      // Output valid handshake for m_axis_ocm_wr.
      if (hdr_fire || telem_fire || topk_live_fire || topk_buf_rd_fire) begin
        ocm_wr_valid_q <= 1'b1;
      end else if (m_axis_ocm_wr_tready) begin
        ocm_wr_valid_q <= 1'b0;
      end

      // OCM assembly FSM transitions.
      case (ocm_state_q)
        OCM_HDR: begin
          if (hdr_fire) begin
            ocm_has_telem_q <= hdr_telem_follows;
            topk_rd_idx_q   <= 3'd0;
            if (hdr_has_topk) begin
              if (topk_stored_q) begin
                ocm_state_q <= OCM_TOPK_BUF;
              end else begin
                ocm_state_q <= OCM_TOPK_LIVE;
              end
            end else if (hdr_telem_follows) begin
              ocm_state_q <= OCM_TELEM;
            end
          end
        end

        OCM_TOPK_BUF: begin
          if (topk_buf_rd_fire) begin
            if (topk_rd_idx_q == TOPK_LAST_BEAT) begin
              topk_rd_idx_q <= 3'd0;
              ocm_state_q   <= ocm_has_telem_q ? OCM_TELEM : OCM_HDR;
            end else begin
              topk_rd_idx_q <= topk_rd_idx_q + 3'd1;
            end
          end
        end

        OCM_TOPK_LIVE: begin
          if (topk_live_fire) begin
            if (s_axis_topk_tlast || (topk_rd_idx_q == TOPK_LAST_BEAT)) begin
              topk_rd_idx_q <= 3'd0;
              ocm_state_q   <= ocm_has_telem_q ? OCM_TELEM : OCM_HDR;
            end else begin
              topk_rd_idx_q <= topk_rd_idx_q + 3'd1;
            end
          end
        end

        OCM_TELEM: begin
          if (telem_fire && s_axis_wr_cmd_tlast) begin
            ocm_state_q <= OCM_HDR;
          end
        end

        default: begin
          ocm_state_q <= OCM_HDR;
        end
      endcase
    end
  end

  // Reset-free 8x128b TopK LUTRAM and registered OCM write output slice.
  // rtl-quality: allow sequential-block-without-reset -- reset-free TopK LUTRAM and OCM slice
  always_ff @(posedge i_clk) begin
    if (topk_buf_wr_fire) begin
      topk_buf_mem[topk_wr_idx_q] <= s_axis_topk_tdata;
    end

    if (hdr_fire) begin
      ocm_wr_data_q <= s_axis_wr_cmd_tdata;
      ocm_wr_last_q <= (!hdr_has_topk) && (!hdr_telem_follows);
    end else if (topk_buf_rd_fire) begin
      ocm_wr_data_q <= topk_buf_mem[topk_rd_idx_q];
      ocm_wr_last_q <= (topk_rd_idx_q == TOPK_LAST_BEAT) && (!ocm_has_telem_q);
    end else if (topk_live_fire) begin
      ocm_wr_data_q <= s_axis_topk_tdata;
      ocm_wr_last_q <= (s_axis_topk_tlast || (topk_rd_idx_q == TOPK_LAST_BEAT)) &&
          (!ocm_has_telem_q);
    end else if (telem_fire) begin
      ocm_wr_data_q <= s_axis_wr_cmd_tdata;
      ocm_wr_last_q <= s_axis_wr_cmd_tlast;
    end
  end

  // Pure registered outputs on all downstream AXIS ports.
  assign m_axis_act_ch0_tvalid   = act_ch0_valid_q;
  assign m_axis_act_ch0_tdata    = act_ch0_data_q;
  assign m_axis_act_ch0_tuser    = act_ch0_user_q;
  assign m_axis_act_ch0_tlast    = act_ch0_last_q;

  assign m_axis_act_ch1_tvalid   = act_ch1_valid_q;
  assign m_axis_act_ch1_tdata    = act_ch1_data_q;
  assign m_axis_act_ch1_tuser    = act_ch1_user_q;
  assign m_axis_act_ch1_tlast    = act_ch1_last_q;

  assign m_axis_act_ch2_tvalid   = act_ch2_valid_q;
  assign m_axis_act_ch2_tdata    = act_ch2_data_q;
  assign m_axis_act_ch2_tuser    = act_ch2_user_q;
  assign m_axis_act_ch2_tlast    = act_ch2_last_q;

  assign m_axis_ocm_wr_tvalid    = ocm_wr_valid_q;
  assign m_axis_ocm_wr_tdata     = ocm_wr_data_q;
  assign m_axis_ocm_wr_tlast     = ocm_wr_last_q;

  assign m_axis_emb_out_tvalid   = emb_out_valid_q;
  assign m_axis_emb_out_tdata    = emb_out_data_q;
  assign m_axis_emb_out_tuser    = emb_out_user_q;
  assign m_axis_emb_out_tlast    = emb_out_last_q;

  assign m_axis_gamma_out_tvalid = gamma_out_valid_q;
  assign m_axis_gamma_out_tdata  = gamma_out_data_q;
  assign m_axis_gamma_out_tlast  = gamma_out_last_q;

  assign m_axis_bias_out_tvalid  = bias_out_valid_q;
  assign m_axis_bias_out_tdata   = bias_out_data_q;
  assign m_axis_bias_out_tlast   = bias_out_last_q;

  assign m_axis_desc_load_tvalid = desc_load_valid_q;
  assign m_axis_desc_load_tdata  = desc_load_data_q;
  assign m_axis_desc_load_tlast  = desc_load_last_q;
endmodule
