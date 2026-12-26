// 3-cycle RAMB18E2 (DOA_REG=1) RSQRT_SEED_LUT ROM + exponent shift (0 comb LUTROM, 0 MUXF8).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_rsqrt_seed_rom (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_soft_clr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_rom_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]  i_rom_idx,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]  i_rom_q_half,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_rom_half_x,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_nr_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_y_seed_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_half_x_q
);
  // Positive FP32 exponent shift for seed scaling.
  function automatic logic [31:0] fp32_pos_ldexp(
    input logic [30:0]       x_mag,
    input logic signed [8:0] shift_val
  );
    logic signed [9:0] new_exp;
    if ((x_mag[30:23] == 8'h00) || (x_mag[30:23] == 8'hFF)) begin
      fp32_pos_ldexp = {1'b0, x_mag};
    end else begin
      new_exp = $signed({2'b00, x_mag[30:23]}) + $signed({shift_val[8], shift_val});
      if (new_exp >= 10'sd255) begin
        fp32_pos_ldexp = airtllm_pkg::FP32_POS_INF;
      end else if (new_exp <= 10'sd0) begin
        fp32_pos_ldexp = airtllm_pkg::FP32_ZERO;
      end else begin
        fp32_pos_ldexp = {1'b0, new_exp[7:0], x_mag[22:0]};
      end
    end
  endfunction

  // Stage-2 local synchronous reset (valid pipeline only; ROM & datapath reset-free).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  logic s1_valid_q;
  logic s2_valid_q;
  logic s3_valid_q;

  // Stage-1/2 RAMB18E2 ROM read with DOA_REG=1 (inputs pre-registered in u_core).
  (* rom_style = "block", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0] rom_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0] rom_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]  s1_q_half_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]  s2_q_half_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s1_half_x_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s2_half_x_q;

  // Stage-3 registered seed & half_x outputs (plain FFs, 0 keep LUT1s).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s3_y_seed_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s3_half_x_q;

  // Stage-2 local synchronous reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Control valid pipeline (Stage-2 local reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      s1_valid_q <= 1'b0;
      s2_valid_q <= 1'b0;
      s3_valid_q <= 1'b0;
    end else if (i_soft_clr) begin
      s1_valid_q <= 1'b0;
      s2_valid_q <= 1'b0;
      s3_valid_q <= 1'b0;
    end else begin
      s1_valid_q <= i_rom_valid;
      s2_valid_q <= s1_valid_q;
      s3_valid_q <= s2_valid_q;
    end
  end

  // Isolated RAMB18E2 RSQRT_SEED_LUT ROM with hard DOA_REG=1 (reset-free).
  // rtl-quality: allow sequential-block-without-reset -- reset-free RAMB18E2 RSQRT_SEED_LUT ROM
  always_ff @(posedge i_clk) begin
    rom_s1_q <= airtllm_pkg::RSQRT_SEED_LUT[i_rom_idx][30:0];
    rom_s2_q <= rom_s1_q;
  end

  // Reset-free sideband alignment and Stage-3 output operand registers.
  // rtl-quality: allow sequential-block-without-reset -- reset-free rsqrt seed pipeline FFs
  always_ff @(posedge i_clk) begin
    s1_q_half_q <= i_rom_q_half;
    s2_q_half_q <= s1_q_half_q;
    s1_half_x_q <= i_rom_half_x;
    s2_half_x_q <= s1_half_x_q;

    s3_y_seed_q <= fp32_pos_ldexp(rom_s2_q, -$signed(s2_q_half_q));
    s3_half_x_q <= s2_half_x_q;
  end

  assign o_nr_valid_q = s3_valid_q;
  assign o_y_seed_q   = s3_y_seed_q;
  assign o_half_x_q   = s3_half_x_q;
endmodule
