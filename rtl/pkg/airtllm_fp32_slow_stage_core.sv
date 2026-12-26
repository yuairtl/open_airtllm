// Behavioral slow-stage control (E49 add_p8), RAMB18E2 rsqrt seed ROM, and reg op inputs.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fp32_slow_stage_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rst_n,
  // Registered handoff from fast_stage
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_slow_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]  i_slow_client,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]  i_slow_op,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [12:0] i_slow_tag,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_slow_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_slow_a,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_slow_gate,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_slow_up,
  // Registered inputs to airtllm_fp32_nr_pair (28 cycles)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_nr_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_nr_y_seed_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_nr_half_x_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_nr_y_final_q,
  // Registered inputs to airtllm_fp32_slow_ops
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_denom_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_exp2_val_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_denom_sum_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_rcp_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_rsqrt_val_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_rcp_raw_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_gs_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_gate_val_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_sig_val_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_out_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_up_val_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_silu_prod_q,
  // Registered slow completion output (E49)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_slow_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_slow_client_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [12:0] o_slow_tag_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_slow_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_slow_res_q
);
  localparam bit [31:0] FP32_QNAN = 32'h7FC0_0000;

  // Stage-2 local synchronous reset leaf (allow merge to reduce SR control sets).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  (* shreg_extract = "no" *)
  logic [48:0] sl_vld_q;
  (* shreg_extract = "no" *)
  logic        slow_valid_out_q;

  // Single-tap fixed delay chains use srl_reg + tail FDRE; multi-tap/short chains use FFs.
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [1:0]  sl_client_dly_q [0:47];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  sl_client_s48_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  sl_op_q         [0:48];
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [12:0] sl_tag_dly_q    [0:47];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [12:0] sl_tag_s48_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic        sl_last_dly_q   [0:47];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sl_last_s48_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] sl_a_dly_q      [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sl_a_s8_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] sl_gate_dly_q   [0:42];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sl_gate_s43_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] sl_up_dly_q     [0:44];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sl_up_s45_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s9_x_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s10_x_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s11_x_q;
  // 128x32b RSQRT_SEED_LUT in RAMB18E2 (DOA_REG=1, NO keep on s1/s2; 0 LUTROM, 0 MUXF8).
  (* rom_style = "block", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] seed_rom_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] seed_rom_s2_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [4:0]  sl_spec_dly_q   [0:27];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  sl_spec_s28_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]  sl_spec_s29_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]  sl_spec_s30_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]  sl_spec_s31_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] rsqrt_sav_dly_q [0:6];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] rsqrt_sav_s7_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] rcp_sav_q       [0:3];

  // Registered isolated operator input boundaries (NO keep -> 0 LUT1s, clean DSP reg packing).
  (* shreg_extract = "no" *)
  logic        denom_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] exp2_val_q;
  (* shreg_extract = "no" *)
  logic        nr_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] nr_y_seed_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] nr_half_x_q;
  (* shreg_extract = "no" *)
  logic        rcp_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] rsqrt_val_q;
  (* shreg_extract = "no" *)
  logic        gs_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] gate_val_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sig_val_q;
  (* shreg_extract = "no" *)
  logic        out_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] up_val_q;

  // Registered final output (E49).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  slow_client_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [12:0] slow_tag_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        slow_last_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] slow_res_out_q;

  // Stage-9 registered ROM index and Stage-11 post-ROM seed scaling (post add_p8).
  logic [6:0]        s9_seed_idx;
  logic              s11_sign;
  logic [7:0]        s11_exp;
  logic [22:0]       s11_frac;
  logic              s11_is_nan;
  logic              s11_is_inf;
  logic              s11_is_zero;
  logic              s11_is_neg;
  logic signed [8:0] s11_e_unb;
  logic signed [8:0] s11_q_div2;
  logic signed [9:0] s11_y0_exp;
  logic [31:0]       s11_y0_fp32;
  logic [31:0]       s11_half_x;
  logic [4:0]        s11_spec_pack;

  // Stage-40/43/48 combinational special overrides (all feed registered FFs).
  logic [31:0]       s40_rsqrt_final;
  logic [31:0]       s43_rcp_final;
  logic [31:0]       s48_res_final;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [1:0]        s11_y0_exp_hi_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Stage-9 ROM address: (exp - 127)[0] == ~exp[0] == ~s9_x_q[23].
  assign s9_seed_idx = {~s9_x_q[23], s9_x_q[22:17]};

  // Stage-11 post-RAMB18E2 seed exponent scaling (matches Golden fp32_rsqrt_u32 / fp32_rcp_u32).
  assign s11_sign      = s11_x_q[31];
  assign s11_exp       = s11_x_q[30:23];
  assign s11_frac      = s11_x_q[22:0];
  assign s11_is_zero   = (s11_exp == 8'h00);
  assign s11_is_nan    = (s11_exp == 8'hFF) && (s11_frac != 23'd0);
  assign s11_is_inf    = (s11_exp == 8'hFF) && (s11_frac == 23'd0);
  assign s11_is_neg    = s11_sign && (!s11_is_zero);
  assign s11_spec_pack = {s11_is_nan, s11_is_inf, s11_is_zero, s11_is_neg, s11_sign};

  assign s11_e_unb     = $signed({1'b0, s11_exp}) - 9'sd127;
  assign s11_q_div2    = s11_e_unb >>> 1;
  assign s11_y0_exp    = $signed({2'b00, seed_rom_s2_q[30:23]}) -
      $signed({s11_q_div2[8], s11_q_div2});
  assign s11_y0_exp_hi_unused = s11_y0_exp[9:8];
  assign s11_y0_fp32   = (s11_is_zero || s11_is_nan || s11_is_inf) ?
      airtllm_pkg::FP32_ONE : {seed_rom_s2_q[31], s11_y0_exp[7:0], seed_rom_s2_q[22:0]};
  assign s11_half_x    = (s11_exp < 8'd2) ?
      airtllm_pkg::FP32_ZERO : {1'b0, (s11_exp - 8'd1), s11_frac};

  // Stage-40 RSQRT special override (post 28-cycle nr_pair).
  always_comb begin
    logic sp_nan;
    logic sp_inf;
    logic sp_zero;
    logic sp_neg;
    logic sp_sign;

    {sp_nan, sp_inf, sp_zero, sp_neg, sp_sign} = sl_spec_s28_q;
    if (sp_nan || sp_neg) begin
      s40_rsqrt_final = FP32_QNAN;
    end else if (sp_zero) begin
      s40_rsqrt_final = {sp_sign, 8'hFF, 23'd0};
    end else if (sp_inf) begin
      s40_rsqrt_final = airtllm_pkg::FP32_ZERO;
    end else begin
      s40_rsqrt_final = i_nr_y_final_q;
    end
  end

  // Stage-43 RCP special override (used for both MATH_OP_RCP and SILU sigmoid).
  always_comb begin
    logic sp_nan;
    logic sp_inf;
    logic sp_zero;
    logic sp_sign;

    sp_nan  = sl_spec_s31_q[3];
    sp_inf  = sl_spec_s31_q[2];
    sp_zero = sl_spec_s31_q[1];
    sp_sign = sl_spec_s31_q[0];
    if (sp_nan) begin
      s43_rcp_final = FP32_QNAN;
    end else if (sp_zero) begin
      s43_rcp_final = {sp_sign, 8'hFF, 23'd0};
    end else if (sp_inf) begin
      s43_rcp_final = {sp_sign, 31'd0};
    end else begin
      s43_rcp_final = i_rcp_raw_q | {sp_sign, 31'd0};
    end
  end

  // Stage-48 final slow-op result select.
  always_comb begin
    case (sl_op_q[48])
      airtllm_pkg::MATH_OP_RSQRT: s48_res_final = rsqrt_sav_s7_q;
      airtllm_pkg::MATH_OP_RCP:   s48_res_final = rcp_sav_q[3];
      default:                    s48_res_final = i_silu_prod_q;
    endcase
  end

  // Control-only valid shift chain on Stage-2 local_rst_n_q.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      sl_vld_q         <= 49'd0;
      denom_vld_q      <= 1'b0;
      nr_vld_q         <= 1'b0;
      rcp_vld_q        <= 1'b0;
      gs_vld_q         <= 1'b0;
      out_vld_q        <= 1'b0;
      slow_valid_out_q <= 1'b0;
    end else begin
      sl_vld_q         <= {sl_vld_q[47:0], i_slow_valid};
      denom_vld_q      <= i_slow_valid && (i_slow_op == airtllm_pkg::MATH_OP_SILU_MUL);
      nr_vld_q         <= sl_vld_q[11];
      rcp_vld_q        <= sl_vld_q[40] &&
          ((sl_op_q[40] == airtllm_pkg::MATH_OP_RCP) ||
           (sl_op_q[40] == airtllm_pkg::MATH_OP_SILU_MUL));
      gs_vld_q         <= sl_vld_q[43] && (sl_op_q[43] == airtllm_pkg::MATH_OP_SILU_MUL);
      out_vld_q        <= sl_vld_q[45] && (sl_op_q[45] == airtllm_pkg::MATH_OP_SILU_MUL);
      slow_valid_out_q <= sl_vld_q[48];
    end
  end

  // Isolated 2-stage RAMB18E2 (DOA_REG=1) read for RSQRT_SEED_LUT (reset-free).
  // rtl-quality: allow sequential-block-without-reset -- reset-free RAMB18E2 seed ROM
  always_ff @(posedge i_clk) begin
    seed_rom_s1_q <= airtllm_pkg::RSQRT_SEED_LUT[s9_seed_idx];
    seed_rom_s2_q <= seed_rom_s1_q;
  end

  // Reset-free datapath, registered operator inputs, and sideband shift chains.
  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 slow-stage pipeline
  always_ff @(posedge i_clk) begin
    // Stage 0: register denom input and entry sideband.
    exp2_val_q         <= i_slow_a;
    sl_client_dly_q[0] <= i_slow_client;
    sl_op_q[0]         <= i_slow_op;
    sl_tag_dly_q[0]    <= i_slow_tag;
    sl_last_dly_q[0]   <= i_slow_last;
    sl_a_dly_q[0]      <= i_slow_a;
    sl_gate_dly_q[0]   <= i_slow_gate;
    sl_up_dly_q[0]     <= i_slow_up;

    for (int idx = 1; idx < 48; idx = idx + 1) begin
      sl_client_dly_q[idx] <= sl_client_dly_q[idx - 1];
      sl_tag_dly_q[idx]    <= sl_tag_dly_q[idx - 1];
      sl_last_dly_q[idx]   <= sl_last_dly_q[idx - 1];
    end
    sl_client_s48_q <= sl_client_dly_q[47];
    sl_tag_s48_q    <= sl_tag_dly_q[47];
    sl_last_s48_q   <= sl_last_dly_q[47];

    for (int idx = 1; idx < 49; idx = idx + 1) begin
      sl_op_q[idx] <= sl_op_q[idx - 1];
    end
    for (int idx = 1; idx < 8; idx = idx + 1) begin
      sl_a_dly_q[idx] <= sl_a_dly_q[idx - 1];
    end
    sl_a_s8_q <= sl_a_dly_q[7];
    for (int idx = 1; idx < 43; idx = idx + 1) begin
      sl_gate_dly_q[idx] <= sl_gate_dly_q[idx - 1];
    end
    sl_gate_s43_q <= sl_gate_dly_q[42];

    for (int idx = 1; idx < 45; idx = idx + 1) begin
      sl_up_dly_q[idx] <= sl_up_dly_q[idx - 1];
    end
    sl_up_s45_q <= sl_up_dly_q[44];

    // Stage 9..11: register operand x aligned with 2-stage RAMB18E2 seed ROM read.
    s9_x_q  <= (sl_op_q[8] == airtllm_pkg::MATH_OP_SILU_MUL) ? i_denom_sum_q : sl_a_s8_q;
    s10_x_q <= s9_x_q;
    s11_x_q <= s10_x_q;

    // Stage 12: register NR seed, positive half_x, and special-case flags.
    nr_y_seed_q      <= s11_y0_fp32;
    nr_half_x_q      <= s11_half_x;
    sl_spec_dly_q[0] <= s11_spec_pack;
    for (int idx = 1; idx < 28; idx = idx + 1) begin
      sl_spec_dly_q[idx] <= sl_spec_dly_q[idx - 1];
    end
    sl_spec_s28_q <= sl_spec_dly_q[27];
    sl_spec_s29_q <= {sl_spec_s28_q[4:2], sl_spec_s28_q[0]};
    sl_spec_s30_q <= sl_spec_s29_q;
    sl_spec_s31_q <= sl_spec_s30_q;

    // Stage 41: register rcp squarer input and capture final RSQRT result.
    rsqrt_val_q        <= i_nr_y_final_q;
    rsqrt_sav_dly_q[0] <= s40_rsqrt_final;
    for (int idx = 1; idx < 7; idx = idx + 1) begin
      rsqrt_sav_dly_q[idx] <= rsqrt_sav_dly_q[idx - 1];
    end
    rsqrt_sav_s7_q <= rsqrt_sav_dly_q[6];

    // Stage 44: register gate*sig multiplier inputs and chain RCP save from sig_val_q.
    gate_val_q   <= sl_gate_s43_q;
    sig_val_q    <= s43_rcp_final;
    rcp_sav_q[0] <= sig_val_q;
    for (int idx = 1; idx < 4; idx = idx + 1) begin
      rcp_sav_q[idx] <= rcp_sav_q[idx - 1];
    end

    // Stage 46: register up operand aligned with o_gs_prod_q inside u_slow_ops.
    up_val_q <= sl_up_s45_q;

    // Stage 49: register final slow output.
    slow_client_out_q <= sl_client_s48_q;
    slow_tag_out_q    <= sl_tag_s48_q;
    slow_last_out_q   <= sl_last_s48_q;
    slow_res_out_q    <= s48_res_final;
  end

  assign o_nr_valid_q    = nr_vld_q;
  assign o_nr_y_seed_q   = nr_y_seed_q;
  assign o_nr_half_x_q   = nr_half_x_q;
  assign o_denom_valid_q = denom_vld_q;
  assign o_exp2_val_q    = exp2_val_q;
  assign o_rcp_valid_q   = rcp_vld_q;
  assign o_rsqrt_val_q   = rsqrt_val_q;
  assign o_gs_valid_q    = gs_vld_q;
  assign o_gate_val_q    = gate_val_q;
  assign o_sig_val_q     = sig_val_q;
  assign o_out_valid_q   = out_vld_q;
  assign o_up_val_q      = up_val_q;
  assign o_slow_valid_q  = slow_valid_out_q;
  assign o_slow_client_q = slow_client_out_q;
  assign o_slow_tag_q    = slow_tag_out_q;
  assign o_slow_last_q   = slow_last_out_q;
  assign o_slow_res_q    = slow_res_out_q;
endmodule
