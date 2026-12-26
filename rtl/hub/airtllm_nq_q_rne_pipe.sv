// 3-stage pipelined 8-lane IEEE-754 RNE FP32 -> INT8/INT4 quantizer (0 dynamic barrel shift).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_q_rne_pipe (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_soft_clr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_q_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_scaled_vec,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [10:0]  i_meta,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_qrne_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [63:0]  o_q_i8_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_q_i4_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [10:0]  o_meta_q
);
  localparam bit [1:0] K_ZERO = 2'd0;
  localparam bit [1:0] K_SAT  = 2'd1;
  localparam bit [1:0] K_HALF = 2'd2;
  localparam bit [1:0] K_NORM = 2'd3;

  // Stage-2 local synchronous reset (valid pipeline only).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  logic s1_valid_q;
  logic s2_valid_q;
  logic s3_valid_q;

  // Stage-1 unpacked 8-lane registers (15b/lane = 120 FFs; isolates u_qmul_a..h output).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s1_sign_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] s1_kind_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [23:0] s1_sh_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [55:0] s1_mhi_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s1_stk_lo_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s1_half_nz_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0] s1_meta_q;

  // Stage-2 constant-shift extract + RNE round_up registers (12b/lane = 96 FFs).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s2_sign_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] s2_kind_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s2_half_nz_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [55:0] s2_int_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s2_rnd_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0] s2_meta_q;

  // Stage-3 final quantized 8-lane INT8 + INT4 nibble outputs.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] s3_q_i8_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s3_q_i4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0] s3_meta_q;

  // Combinational per-stage helpers.
  logic [7:0]  s1_sign_d;
  logic [15:0] s1_kind_d;
  logic [23:0] s1_sh_d;
  logic [55:0] s1_mhi_d;
  logic [7:0]  s1_stk_lo_d;
  logic [7:0]  s1_half_nz_d;

  logic [55:0] s2_int_d;
  logic [7:0]  s2_rnd_d;

  logic [63:0] s3_q_i8_d;
  logic [31:0] s3_q_i4_d;

  // Stage-1 combinational decode (no barrel shifter, pure exponent classify).
  always_comb begin
    for (int l = 0; l < 8; l = l + 1) begin
      logic [31:0] xv;
      logic [7:0]  eu;
      logic [22:0] mu;
      xv = i_scaled_vec[l * 32 +: 32];
      eu = xv[30:23];
      mu = xv[22:0];

      s1_sign_d[l]         = xv[31];
      s1_mhi_d[l * 7 +: 7] = mu[22:16];
      s1_stk_lo_d[l]       = (mu[15:0] != 16'd0);
      s1_half_nz_d[l]      = (mu != 23'd0);
      s1_sh_d[l * 3 +: 3]  = 3'(eu - 8'd127);

      if ((eu == 8'h00) || ((eu == 8'hFF) && (mu != 23'd0)) || (eu < 8'd126)) begin
        s1_kind_d[l * 2 +: 2] = K_ZERO;
      end else if (eu >= 8'd134) begin
        s1_kind_d[l * 2 +: 2] = K_SAT;
      end else if (eu == 8'd126) begin
        s1_kind_d[l * 2 +: 2] = K_HALF;
      end else begin
        s1_kind_d[l * 2 +: 2] = K_NORM;
      end
    end
  end

  // Stage-2 constant-shift extraction (0 dynamic <<; exact bit map for sh=0..6).
  always_comb begin
    for (int l = 0; l < 8; l = l + 1) begin
      logic [6:0] mh;
      logic [6:0] ip;
      logic       gd;
      logic       sh_hi;
      mh = s1_mhi_q[l * 7 +: 7];
      case (s1_sh_q[l * 3 +: 3])
        3'd0: begin
          ip    = 7'd1;
          gd    = mh[6];
          sh_hi = (mh[5:0] != 6'd0);
        end
        3'd1: begin
          ip    = {5'd0, 1'b1, mh[6]};
          gd    = mh[5];
          sh_hi = (mh[4:0] != 5'd0);
        end
        3'd2: begin
          ip    = {4'd0, 1'b1, mh[6:5]};
          gd    = mh[4];
          sh_hi = (mh[3:0] != 4'd0);
        end
        3'd3: begin
          ip    = {3'd0, 1'b1, mh[6:4]};
          gd    = mh[3];
          sh_hi = (mh[2:0] != 3'd0);
        end
        3'd4: begin
          ip    = {2'd0, 1'b1, mh[6:3]};
          gd    = mh[2];
          sh_hi = (mh[1:0] != 2'd0);
        end
        3'd5: begin
          ip    = {1'b0, 1'b1, mh[6:2]};
          gd    = mh[1];
          sh_hi = mh[0];
        end
        default: begin
          ip    = {1'b1, mh[6:1]};
          gd    = mh[0];
          sh_hi = 1'b0;
        end
      endcase
      s2_int_d[l * 7 +: 7] = ip;
      s2_rnd_d[l]          = gd && (sh_hi || s1_stk_lo_q[l] || ip[0]);
    end
  end

  // Stage-3 add + clamp ([-127..127] or [-7..7]) + sign application.
  always_comb begin
    logic [7:0] lim_u;
    lim_u = s2_meta_q[8] ? 8'd7 : 8'd127;
    for (int l = 0; l < 8; l = l + 1) begin
      logic [7:0] mag_u;
      logic [7:0] clp_u;
      logic [7:0] res_u;
      mag_u = {1'b0, s2_int_q[l * 7 +: 7]} + {7'd0, s2_rnd_q[l]};
      clp_u = (mag_u > lim_u) ? lim_u : mag_u;
      case (s2_kind_q[l * 2 +: 2])
        K_ZERO:  res_u = 8'd0;
        K_SAT:   res_u = s2_sign_q[l] ? (~lim_u + 8'd1) : lim_u;
        K_HALF:  res_u = s2_half_nz_q[l] ? (s2_sign_q[l] ? 8'hFF : 8'd1) : 8'd0;
        default: res_u = s2_sign_q[l] ? (~clp_u + 8'd1) : clp_u;
      endcase
      s3_q_i8_d[l * 8 +: 8] = res_u;
      s3_q_i4_d[l * 4 +: 4] = res_u[3:0];
    end
  end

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
      s1_valid_q <= i_q_valid;
      s2_valid_q <= s1_valid_q;
      s3_valid_q <= s2_valid_q;
    end
  end

  // Reset-free 3-stage 8-lane quantizer pipeline registers.
  // rtl-quality: allow sequential-block-without-reset -- reset-free 3-stage FP32->INT8/4 pipe
  always_ff @(posedge i_clk) begin
    s1_sign_q    <= s1_sign_d;
    s1_kind_q    <= s1_kind_d;
    s1_sh_q      <= s1_sh_d;
    s1_mhi_q     <= s1_mhi_d;
    s1_stk_lo_q  <= s1_stk_lo_d;
    s1_half_nz_q <= s1_half_nz_d;
    s1_meta_q    <= i_meta;

    s2_sign_q    <= s1_sign_q;
    s2_kind_q    <= s1_kind_q;
    s2_half_nz_q <= s1_half_nz_q;
    s2_int_q     <= s2_int_d;
    s2_rnd_q     <= s2_rnd_d;
    s2_meta_q    <= s1_meta_q;

    s3_q_i8_q    <= s3_q_i8_d;
    s3_q_i4_q    <= s3_q_i4_d;
    s3_meta_q    <= s2_meta_q;
  end

  assign o_qrne_valid_q = s3_valid_q;
  assign o_q_i8_q       = s3_q_i8_q;
  assign o_q_i4_q       = s3_q_i4_q;
  assign o_meta_q       = s3_meta_q;
endmodule
