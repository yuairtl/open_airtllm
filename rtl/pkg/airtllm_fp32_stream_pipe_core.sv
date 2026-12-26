// Behavioral 3:1 credit-gated RR arbiter, in-order barrier, and registered FIFO write router.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fp32_stream_pipe_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Client 0: FA-2 Softmax 1-lane request (96b)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fa2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  s_axis_fa2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa2_tlast,
  // Client 1: Fused MLP / ShortConv request (96b)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fu_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fu_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  s_axis_fu_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fu_tlast,
  // Client 2: FA-2 QK-Norm + RoPE request (256b, incl. gamma_wr_en boot write)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qkn_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_qkn_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [255:0] s_axis_qkn_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qkn_tlast,
  // Registered Stage-0 outputs to u_fast_stage
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s0_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_s0_client_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s0_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_s0_req0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [159:0] o_s0_qkn_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s0_gwr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [10:0]  o_s0_gwr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_s0_gwr_data_q,
  // Registered completion inputs from u_fast_stage and u_slow_stage
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fast_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_fast_client_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fast_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_fast_res_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_slow_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_slow_client_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [12:0]  i_slow_tag_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_slow_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_slow_res_q,
  // Registered single-write-port outputs to 3x airtllm_fp32_out_fifo
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fifo_fa2_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_fifo_fa2_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fifo_fa2_wr_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fifo_fa2_pop_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fifo_fu_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_fifo_fu_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fifo_fu_wr_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fifo_fu_pop_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fifo_qkn_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_fifo_qkn_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fifo_qkn_wr_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fifo_qkn_pop_q
);
  localparam bit [1:0] CLIENT_FA2      = 2'd0;
  localparam bit [1:0] CLIENT_FU       = 2'd1;
  localparam bit [1:0] CLIENT_QKN      = 2'd2;
  localparam bit [7:0] FIFO_CREDIT_FA2 = 8'd63;
  localparam bit [7:0] FIFO_CREDIT_FU  = 8'd127;
  localparam bit [7:0] FIFO_CREDIT_QKN = 8'd63;

  // Stage-2 local synchronous reset leaf (compact arbiter control only).
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  logic        rst_released_q;
  logic [1:0]  rr_ptr_q;
  logic [7:0]  credit_fa2_q;
  logic [7:0]  credit_fu_q;
  logic [7:0]  credit_qkn_q;
  logic [7:0]  slow_cnt_fa2_q;
  logic [7:0]  slow_cnt_fu_q;
  logic [7:0]  slow_cnt_qkn_q;
  logic        s0_valid_reg_q;
  logic        s0_gwr_en_reg_q;
  logic        fifo_fa2_we_q;
  logic        fifo_fu_we_q;
  logic        fifo_qkn_we_q;

  // Reset-free datapath capture registers (low 96b 3:1 mux, high QKN 0-MUX bypass).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   s0_client_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         s0_last_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [95:0]  s0_req0_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [159:0] s0_qkn_hi_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0]  s0_gwr_addr_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  s0_gwr_data_reg_q;

  // Reset-free registered FIFO write payloads.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  fifo_fa2_wdata_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         fifo_fa2_wlast_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  fifo_fu_wdata_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         fifo_fu_wlast_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  fifo_qkn_wdata_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         fifo_qkn_wlast_q;

  logic         fa2_is_slow;
  logic         fu_is_slow;
  logic         qkn_is_gwr;
  logic         qkn_is_slow;
  logic         elig_fa2;
  logic         elig_fu;
  logic         elig_qkn;
  logic         grant_fa2;
  logic         grant_fu;
  logic         grant_qkn;
  logic [1:0]   rr_ptr_next;
  logic         fast_for_fa2;
  logic         fast_for_fu;
  logic         fast_for_qkn;
  logic         slow_for_fa2;
  logic         slow_for_fu;
  logic         slow_for_qkn;
  logic         fa2_consume;
  logic         fu_consume;
  logic         qkn_consume;
  logic         fa2_slow_inc;
  logic         fu_slow_inc;
  logic         qkn_slow_inc;
  logic [63:0]  slow_res_word;

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  function automatic logic op_is_slow(input logic [2:0] op_code);
    begin
      op_is_slow = (op_code == airtllm_pkg::MATH_OP_RSQRT) ||
          (op_code == airtllm_pkg::MATH_OP_RCP) ||
          (op_code == airtllm_pkg::MATH_OP_SILU_MUL);
    end
  endfunction

  assign fa2_is_slow = op_is_slow(s_axis_fa2_tdata[2:0]);
  assign fu_is_slow  = op_is_slow(s_axis_fu_tdata[2:0]);
  assign qkn_is_gwr  = s_axis_qkn_tdata[208];
  assign qkn_is_slow = (!qkn_is_gwr) && op_is_slow(s_axis_qkn_tdata[2:0]);

  // Credit + in-order fast-after-slow eligibility per client.
  assign elig_fa2 = rst_released_q && s_axis_fa2_tvalid && (credit_fa2_q != 8'd0) &&
      (fa2_is_slow || (slow_cnt_fa2_q == 8'd0));
  assign elig_fu  = rst_released_q && s_axis_fu_tvalid && (credit_fu_q != 8'd0) &&
      (fu_is_slow || (slow_cnt_fu_q == 8'd0));
  assign elig_qkn = rst_released_q && s_axis_qkn_tvalid &&
      (qkn_is_gwr || ((credit_qkn_q != 8'd0) && (qkn_is_slow || (slow_cnt_qkn_q == 8'd0))));

  // Fair 3-client round-robin grant selection.
  always_comb begin
    grant_fa2   = 1'b0;
    grant_fu    = 1'b0;
    grant_qkn   = 1'b0;
    rr_ptr_next = rr_ptr_q;

    case (rr_ptr_q)
      CLIENT_FA2: begin
        if (elig_fa2) begin
          grant_fa2   = 1'b1;
          rr_ptr_next = CLIENT_FU;
        end else if (elig_fu) begin
          grant_fu    = 1'b1;
          rr_ptr_next = CLIENT_QKN;
        end else if (elig_qkn) begin
          grant_qkn   = 1'b1;
          rr_ptr_next = CLIENT_FA2;
        end
      end

      CLIENT_FU: begin
        if (elig_fu) begin
          grant_fu    = 1'b1;
          rr_ptr_next = CLIENT_QKN;
        end else if (elig_qkn) begin
          grant_qkn   = 1'b1;
          rr_ptr_next = CLIENT_FA2;
        end else if (elig_fa2) begin
          grant_fa2   = 1'b1;
          rr_ptr_next = CLIENT_FU;
        end
      end

      default: begin
        if (elig_qkn) begin
          grant_qkn   = 1'b1;
          rr_ptr_next = CLIENT_FA2;
        end else if (elig_fa2) begin
          grant_fa2   = 1'b1;
          rr_ptr_next = CLIENT_FU;
        end else if (elig_fu) begin
          grant_fu    = 1'b1;
          rr_ptr_next = CLIENT_QKN;
        end
      end
    endcase
  end

  assign s_axis_fa2_tready = grant_fa2;
  assign s_axis_fu_tready  = grant_fu;
  assign s_axis_qkn_tready = grant_qkn;

  assign fast_for_fa2  = i_fast_valid_q && (i_fast_client_q == CLIENT_FA2);
  assign fast_for_fu   = i_fast_valid_q && (i_fast_client_q == CLIENT_FU);
  assign fast_for_qkn  = i_fast_valid_q && (i_fast_client_q == CLIENT_QKN);
  assign slow_for_fa2  = i_slow_valid_q && (i_slow_client_q == CLIENT_FA2);
  assign slow_for_fu   = i_slow_valid_q && (i_slow_client_q == CLIENT_FU);
  assign slow_for_qkn  = i_slow_valid_q && (i_slow_client_q == CLIENT_QKN);

  assign fa2_consume   = grant_fa2;
  assign fu_consume    = grant_fu;
  assign qkn_consume   = grant_qkn && (!qkn_is_gwr);
  assign fa2_slow_inc  = grant_fa2 && fa2_is_slow;
  assign fu_slow_inc   = grant_fu && fu_is_slow;
  assign qkn_slow_inc  = grant_qkn && qkn_is_slow;

  assign slow_res_word = {19'd0, i_slow_tag_q, i_slow_res_q};

  // Compact control registers on Stage-2 local_rst_n_q.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q  <= 1'b0;
      rr_ptr_q        <= CLIENT_FA2;
      credit_fa2_q    <= FIFO_CREDIT_FA2;
      credit_fu_q     <= FIFO_CREDIT_FU;
      credit_qkn_q    <= FIFO_CREDIT_QKN;
      slow_cnt_fa2_q  <= 8'd0;
      slow_cnt_fu_q   <= 8'd0;
      slow_cnt_qkn_q  <= 8'd0;
      s0_valid_reg_q  <= 1'b0;
      s0_gwr_en_reg_q <= 1'b0;
      fifo_fa2_we_q   <= 1'b0;
      fifo_fu_we_q    <= 1'b0;
      fifo_qkn_we_q   <= 1'b0;
    end else begin
      rst_released_q  <= 1'b1;
      rr_ptr_q        <= rr_ptr_next;
      s0_valid_reg_q  <= grant_fa2 || grant_fu || (grant_qkn && (!qkn_is_gwr));
      s0_gwr_en_reg_q <= grant_qkn && qkn_is_gwr;

      credit_fa2_q    <= credit_fa2_q + {7'd0, i_fifo_fa2_pop_q} - {7'd0, fa2_consume};
      credit_fu_q     <= credit_fu_q + {7'd0, i_fifo_fu_pop_q} - {7'd0, fu_consume};
      credit_qkn_q    <= credit_qkn_q + {7'd0, i_fifo_qkn_pop_q} - {7'd0, qkn_consume};

      slow_cnt_fa2_q  <= slow_cnt_fa2_q + {7'd0, fa2_slow_inc} - {7'd0, slow_for_fa2};
      slow_cnt_fu_q   <= slow_cnt_fu_q + {7'd0, fu_slow_inc} - {7'd0, slow_for_fu};
      slow_cnt_qkn_q  <= slow_cnt_qkn_q + {7'd0, qkn_slow_inc} - {7'd0, slow_for_qkn};

      fifo_fa2_we_q   <= fast_for_fa2 || slow_for_fa2;
      fifo_fu_we_q    <= fast_for_fu || slow_for_fu;
      fifo_qkn_we_q   <= fast_for_qkn || slow_for_qkn;
    end
  end

  // Reset-free arbitrated Stage-0 capture and FIFO write payload registers.
  // rtl-quality: allow sequential-block-without-reset -- reset-free arbiter/FIFO payload regs
  always_ff @(posedge i_clk) begin
    if (grant_fa2) begin
      s0_client_reg_q <= CLIENT_FA2;
      s0_last_reg_q   <= s_axis_fa2_tlast;
      s0_req0_reg_q   <= s_axis_fa2_tdata;
    end else if (grant_fu) begin
      s0_client_reg_q <= CLIENT_FU;
      s0_last_reg_q   <= s_axis_fu_tlast;
      s0_req0_reg_q   <= s_axis_fu_tdata;
    end else if (grant_qkn) begin
      s0_client_reg_q <= CLIENT_QKN;
      s0_last_reg_q   <= s_axis_qkn_tlast;
      s0_req0_reg_q   <= s_axis_qkn_tdata[95:0];
    end

    // Zero-MUX direct capture for high 160b QKN payload and QKN-gamma write port.
    s0_qkn_hi_reg_q   <= s_axis_qkn_tdata[255:96];
    s0_gwr_addr_reg_q <= s_axis_qkn_tdata[203:193];
    s0_gwr_data_reg_q <= s_axis_qkn_tdata[127:64];

    // Registered single-write-port FIFO payloads (fast & slow mutually exclusive per client).
    if (slow_for_fa2) begin
      fifo_fa2_wdata_q <= slow_res_word;
      fifo_fa2_wlast_q <= i_slow_last_q;
    end else begin
      fifo_fa2_wdata_q <= i_fast_res_q;
      fifo_fa2_wlast_q <= i_fast_last_q;
    end

    if (slow_for_fu) begin
      fifo_fu_wdata_q <= slow_res_word;
      fifo_fu_wlast_q <= i_slow_last_q;
    end else begin
      fifo_fu_wdata_q <= i_fast_res_q;
      fifo_fu_wlast_q <= i_fast_last_q;
    end

    if (slow_for_qkn) begin
      fifo_qkn_wdata_q <= slow_res_word;
      fifo_qkn_wlast_q <= i_slow_last_q;
    end else begin
      fifo_qkn_wdata_q <= i_fast_res_q;
      fifo_qkn_wlast_q <= i_fast_last_q;
    end
  end

  assign o_s0_valid_q         = s0_valid_reg_q;
  assign o_s0_client_q        = s0_client_reg_q;
  assign o_s0_last_q          = s0_last_reg_q;
  assign o_s0_req0_q          = s0_req0_reg_q;
  assign o_s0_qkn_hi_q        = s0_qkn_hi_reg_q;
  assign o_s0_gwr_en_q        = s0_gwr_en_reg_q;
  assign o_s0_gwr_addr_q      = s0_gwr_addr_reg_q;
  assign o_s0_gwr_data_q      = s0_gwr_data_reg_q;
  assign o_fifo_fa2_wr_en_q   = fifo_fa2_we_q;
  assign o_fifo_fa2_wr_data_q = fifo_fa2_wdata_q;
  assign o_fifo_fa2_wr_last_q = fifo_fa2_wlast_q;
  assign o_fifo_fu_wr_en_q    = fifo_fu_we_q;
  assign o_fifo_fu_wr_data_q  = fifo_fu_wdata_q;
  assign o_fifo_fu_wr_last_q  = fifo_fu_wlast_q;
  assign o_fifo_qkn_wr_en_q   = fifo_qkn_we_q;
  assign o_fifo_qkn_wr_data_q = fifo_qkn_wdata_q;
  assign o_fifo_qkn_wr_last_q = fifo_qkn_wlast_q;
endmodule
