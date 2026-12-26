// 4-stage DSP48E2-accelerated 4-lane signed int21-to-FP32 ldexp converter for F-Compact QK dot.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_qk_i21_fp32 (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_rst_n,
  // Synchronous soft clear and aligned delay control/tag/shift from u_core
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_soft_clr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_mac_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_dly_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [9:0]         i_tag,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]        i_sh_pack,
  // 4x signed 21-bit MAC dot-product outputs directly from u_qk_ops
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic signed [20:0] i_dot_l0,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic signed [20:0] i_dot_l1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic signed [20:0] i_dot_l2,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic signed [20:0] i_dot_l3,
  // Registered Stage-4 outputs driving u_gbank_ram and u_core slot_filled_q
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_fp_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_slot_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]         o_slot_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_tsub_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]         o_pair_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_sub_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]        o_fp_p0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]        o_fp_p1_q
);
  localparam bit [31:0] FP32_ZERO = 32'h0000_0000;

  // Balanced 20-bit MSB priority encoder for Stage 2.
  function automatic logic [4:0] find_msb20(
    input logic [19:0] mag_v
  );
    logic [4:0] idx;
    begin
      casez (mag_v)
        20'b1???????????????????: idx = 5'd19;
        20'b01??????????????????: idx = 5'd18;
        20'b001?????????????????: idx = 5'd17;
        20'b0001????????????????: idx = 5'd16;
        20'b00001???????????????: idx = 5'd15;
        20'b000001??????????????: idx = 5'd14;
        20'b0000001?????????????: idx = 5'd13;
        20'b00000001????????????: idx = 5'd12;
        20'b000000001???????????: idx = 5'd11;
        20'b0000000001??????????: idx = 5'd10;
        20'b00000000001?????????: idx = 5'd9;
        20'b000000000001????????: idx = 5'd8;
        20'b0000000000001???????: idx = 5'd7;
        20'b00000000000001??????: idx = 5'd6;
        20'b000000000000001?????: idx = 5'd5;
        20'b0000000000000001????: idx = 5'd4;
        20'b00000000000000001???: idx = 5'd3;
        20'b000000000000000001??: idx = 5'd2;
        20'b0000000000000000001?: idx = 5'd1;
        default:                  idx = 5'd0;
      endcase
      find_msb20 = idx;
    end
  endfunction

  // 16-entry one-hot power-of-2 decoder for DSP48E2 left-shift operand B (zero barrel shift).
  function automatic logic [15:0] dec_onehot16(
    input logic [3:0] sh_v
  );
    begin
      case (sh_v)
        4'd0:    dec_onehot16 = 16'h0001;
        4'd1:    dec_onehot16 = 16'h0002;
        4'd2:    dec_onehot16 = 16'h0004;
        4'd3:    dec_onehot16 = 16'h0008;
        4'd4:    dec_onehot16 = 16'h0010;
        4'd5:    dec_onehot16 = 16'h0020;
        4'd6:    dec_onehot16 = 16'h0040;
        4'd7:    dec_onehot16 = 16'h0080;
        4'd8:    dec_onehot16 = 16'h0100;
        4'd9:    dec_onehot16 = 16'h0200;
        4'd10:   dec_onehot16 = 16'h0400;
        4'd11:   dec_onehot16 = 16'h0800;
        4'd12:   dec_onehot16 = 16'h1000;
        4'd13:   dec_onehot16 = 16'h2000;
        4'd14:   dec_onehot16 = 16'h4000;
        default: dec_onehot16 = 16'h8000;
      endcase
    end
  endfunction

  // Stage-2 local synchronous reset leaf (no keep/equiv lock for threshold-16 CLB packing).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  // Control valid shift chain (resettable + soft-cleared).
  logic s1_valid_q;
  logic s2_valid_q;
  logic s3_valid_q;
  logic s4_valid_q;

  // Stage-1 datapath registers: 2's-complement abs (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [9:0]        s1_tag_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]        s1_sgn_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [19:0]       s1_mag_q [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [9:0] s1_sh_q  [0:3];

  // Stage-2 datapath registers: find_msb20 + DSP48E2 operand A/B prep (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [9:0]        s2_tag_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]        s2_sgn_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]        s2_zero_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [18:0]       s2_a_q   [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]       s2_b_q   [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]        s2_msb_q [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [9:0] s2_sh_q  [0:3];

  // Stage-3 datapath registers: 4x DSP48E2 left-shift + parallel exponent calc (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [9:0]        s3_tag_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]        s3_sgn_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]        s3_zero_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]        s3_of_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]        s3_uf_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]        s3_exp_q    [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [18:0]       s3_mant19_q [0:3];

  // Stage-4 datapath registers: pure 1-LUT FP32 clamp & pack (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [9:0]        s4_tag_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]       s4_fp_q  [0:3];

  logic signed [20:0] dot_in [0:3];
  logic signed [9:0]  sh_in  [0:3];
  logic [3:0]         in_sgn;
  logic [19:0]        in_mag [0:3];
  logic [4:0]         s2_msb_d [0:3];
  logic [18:0]        s2_a_d   [0:3];
  logic [15:0]        s2_b_d   [0:3];
  (* use_dsp = "yes" *)
  logic [18:0]        s3_dsp_prod [0:3];
  logic signed [10:0] s3_exp_full [0:3];

  assign dot_in[0] = i_dot_l0;
  assign dot_in[1] = i_dot_l1;
  assign dot_in[2] = i_dot_l2;
  assign dot_in[3] = i_dot_l3;

  always_comb begin
    for (int i = 0; i < 4; i = i + 1) begin
      logic       hi4;
      logic [3:0] lsh_dsp;

      sh_in[i]  = $signed(i_sh_pack[i * 10 +: 10]);
      in_sgn[i] = dot_in[i][20];
      in_mag[i] = dot_in[i][20] ? (20'd0 - dot_in[i][19:0]) : dot_in[i][19:0];

      // Stage-2 MSB decode + conditional 4-bit pre-shift so DSP shift is always 0..15.
      s2_msb_d[i] = find_msb20(s1_mag_q[i]);
      hi4         = (s2_msb_d[i][4:2] == 3'd0);
      s2_a_d[i]   = hi4 ? {11'd0, s1_mag_q[i][3:0], 4'd0} : s1_mag_q[i][18:0];
      lsh_dsp     = hi4 ? 4'(5'd15 - s2_msb_d[i]) : 4'(5'd19 - s2_msb_d[i]);
      s2_b_d[i]   = dec_onehot16(lsh_dsp);

      // Stage-3 19x16 unsigned DSP48E2 shift (low 19b exact mod 2^19) + 11b ldexp exp.
      s3_dsp_prod[i] = s2_a_q[i] * {3'd0, s2_b_q[i]};
      s3_exp_full[i] = 11'sd127 + $signed({6'd0, s2_msb_q[i]}) +
                       $signed({s2_sh_q[i][9], s2_sh_q[i]});
    end
  end

  // Stage-2 local synchronous reset pipeline.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // 4-stage control valid pipeline.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      s1_valid_q <= 1'b0;
      s2_valid_q <= 1'b0;
      s3_valid_q <= 1'b0;
      s4_valid_q <= 1'b0;
    end else if (i_soft_clr) begin
      s1_valid_q <= 1'b0;
      s2_valid_q <= 1'b0;
      s3_valid_q <= 1'b0;
      s4_valid_q <= 1'b0;
    end else begin
      s1_valid_q <= i_mac_valid && i_dly_valid;
      s2_valid_q <= s1_valid_q;
      s3_valid_q <= s2_valid_q;
      s4_valid_q <= s3_valid_q;
    end
  end

  // 4-stage reset-free conversion datapath (S1 abs -> S2 msb -> S3 DSP shift -> S4 pack).
  // rtl-quality: allow sequential-block-without-reset -- reset-free 4-stage DSP int21->FP32 pipe
  always_ff @(posedge i_clk) begin
    s1_tag_q <= i_tag;
    for (int i = 0; i < 4; i = i + 1) begin
      s1_sgn_q[i] <= in_sgn[i];
      s1_mag_q[i] <= in_mag[i];
      s1_sh_q[i]  <= sh_in[i];
    end

    s2_tag_q <= s1_tag_q;
    for (int i = 0; i < 4; i = i + 1) begin
      s2_sgn_q[i]  <= s1_sgn_q[i];
      s2_zero_q[i] <= (s1_mag_q[i] == 20'd0);
      s2_a_q[i]    <= s2_a_d[i];
      s2_b_q[i]    <= s2_b_d[i];
      s2_msb_q[i]  <= s2_msb_d[i];
      s2_sh_q[i]   <= s1_sh_q[i];
    end

    s3_tag_q <= s2_tag_q;
    for (int i = 0; i < 4; i = i + 1) begin
      s3_sgn_q[i]    <= s2_sgn_q[i];
      s3_zero_q[i]   <= s2_zero_q[i];
      s3_of_q[i]     <= (s3_exp_full[i] >= 11'sd255);
      s3_uf_q[i]     <= (s3_exp_full[i] <= 11'sd0);
      s3_exp_q[i]    <= s3_exp_full[i][7:0];
      s3_mant19_q[i] <= s3_dsp_prod[i];
    end

    s4_tag_q <= s3_tag_q;
    for (int i = 0; i < 4; i = i + 1) begin
      if (s3_zero_q[i]) begin
        s4_fp_q[i] <= FP32_ZERO;
      end else if (s3_of_q[i]) begin
        s4_fp_q[i] <= {s3_sgn_q[i], 8'hFF, 23'd0};
      end else if (s3_uf_q[i]) begin
        s4_fp_q[i] <= {s3_sgn_q[i], 31'd0};
      end else begin
        s4_fp_q[i] <= {s3_sgn_q[i], s3_exp_q[i], s3_mant19_q[i], 4'd0};
      end
    end
  end

  assign o_fp_valid_q  = s4_valid_q;
  assign o_slot_last_q = s4_tag_q[9];
  assign o_slot_q      = s4_tag_q[8:5];
  assign o_tsub_q      = s4_tag_q[4];
  assign o_pair_q      = s4_tag_q[3:1];
  assign o_sub_hi_q    = s4_tag_q[0];
  assign o_fp_p0_q     = {s4_fp_q[1], s4_fp_q[0]};
  assign o_fp_p1_q     = {s4_fp_q[3], s4_fp_q[2]};
endmodule
