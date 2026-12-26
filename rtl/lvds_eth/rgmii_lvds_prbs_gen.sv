// Generates deterministic LFSR Ethernet-like test frames and selects between PS GMII and self-test.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module rgmii_lvds_prbs_gen #(
  parameter int unsigned PayloadBytes = 64,
  parameter int unsigned IfgBytes     = 12
) (
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic        i_clk_tx,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic        i_rst_tx_n,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic        i_test_gen_en,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic        i_cnt_clear,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic [7:0]  i_ps_gmii_txd,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic        i_ps_gmii_tx_en,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic        i_ps_gmii_tx_er,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  output logic [7:0]  o_tx_gmii_txd,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  output logic        o_tx_gmii_tx_en,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  output logic        o_tx_gmii_tx_er,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  output logic [31:0] o_tx_frame_cnt_q,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  output logic [27:0] o_tx_cycle_cnt_q
);
  localparam int unsigned PREAMBLE_BYTES = 7;
  localparam int unsigned PREAMBLE_END   = PREAMBLE_BYTES - 1;
  localparam int unsigned PAYLOAD_END    = PayloadBytes - 1;
  localparam int unsigned IFG_END        = IfgBytes - 1;
  localparam [7:0]        PREAMBLE_BYTE  = 8'h55;
  localparam [7:0]        SFD_BYTE       = 8'hD5;
  localparam [15:0]       LFSR_SEED      = 16'hACE1;

  typedef enum logic [1:0] {
    TX_ST_IFG      = 2'd0,
    TX_ST_PREAMBLE = 2'd1,
    TX_ST_SFD      = 2'd2,
    TX_ST_PAYLOAD  = 2'd3
  } tx_gen_state_e;

  tx_gen_state_e gen_state_q;
  logic [15:0]   byte_idx_q;
  logic [15:0]   lfsr_q;
  logic [15:0]   lfsr_next;
  logic [7:0]    gen_txd_q;
  logic          gen_tx_en_q;
  logic          mux_tx_en;
  logic          tx_en_prev_q;
  logic [31:0]   tx_frame_cnt_q;
  logic [27:0]   tx_cycle_cnt_q;

  // Advance 16-bit maximal-length LFSR (x^16 + x^14 + x^13 + x^11 + 1) by 8 bits per byte.
  always_comb begin
    logic [15:0] lfsr_step;
    logic        fb_bit;
    lfsr_step = lfsr_q;
    for (int bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1) begin
      fb_bit    = lfsr_step[15] ^ lfsr_step[13] ^ lfsr_step[12] ^ lfsr_step[10];
      lfsr_step = {lfsr_step[14:0], fb_bit};
    end
    lfsr_next = lfsr_step;
  end

  always_ff @(posedge i_clk_tx) begin
    if (!i_rst_tx_n) begin
      gen_state_q <= TX_ST_IFG;
      byte_idx_q  <= '0;
      lfsr_q      <= LFSR_SEED;
      gen_txd_q   <= '0;
      gen_tx_en_q <= 1'b0;
    end else if (!i_test_gen_en) begin
      gen_state_q <= TX_ST_IFG;
      byte_idx_q  <= '0;
      lfsr_q      <= LFSR_SEED;
      gen_txd_q   <= '0;
      gen_tx_en_q <= 1'b0;
    end else begin
      case (gen_state_q)
        TX_ST_IFG: begin
          gen_tx_en_q <= 1'b0;
          gen_txd_q   <= '0;
          if (byte_idx_q >= IFG_END[15:0]) begin
            gen_state_q <= TX_ST_PREAMBLE;
            byte_idx_q  <= '0;
          end else begin
            byte_idx_q <= byte_idx_q + 16'd1;
          end
        end

        TX_ST_PREAMBLE: begin
          gen_tx_en_q <= 1'b1;
          gen_txd_q   <= PREAMBLE_BYTE;
          if (byte_idx_q >= PREAMBLE_END[15:0]) begin
            gen_state_q <= TX_ST_SFD;
            byte_idx_q  <= '0;
          end else begin
            byte_idx_q <= byte_idx_q + 16'd1;
          end
        end

        TX_ST_SFD: begin
          gen_tx_en_q <= 1'b1;
          gen_txd_q   <= SFD_BYTE;
          gen_state_q <= TX_ST_PAYLOAD;
          byte_idx_q  <= '0;
        end

        TX_ST_PAYLOAD: begin
          gen_tx_en_q <= 1'b1;
          gen_txd_q   <= lfsr_q[7:0];
          lfsr_q      <= lfsr_next;
          if (byte_idx_q >= PAYLOAD_END[15:0]) begin
            gen_state_q <= TX_ST_IFG;
            byte_idx_q  <= '0;
          end else begin
            byte_idx_q <= byte_idx_q + 16'd1;
          end
        end

        default: begin
          gen_state_q <= TX_ST_IFG;
          byte_idx_q  <= '0;
          gen_tx_en_q <= 1'b0;
        end
      endcase
    end
  end

  assign o_tx_gmii_txd   = i_test_gen_en ? gen_txd_q : i_ps_gmii_txd;
  assign mux_tx_en       = i_test_gen_en ? gen_tx_en_q : i_ps_gmii_tx_en;
  assign o_tx_gmii_tx_en = mux_tx_en;
  assign o_tx_gmii_tx_er = i_test_gen_en ? 1'b0 : i_ps_gmii_tx_er;

  // Track transmitted frames and free-running TX clock cycles for diagnostics.
  always_ff @(posedge i_clk_tx) begin
    if (!i_rst_tx_n) begin
      tx_en_prev_q   <= 1'b0;
      tx_frame_cnt_q <= '0;
      tx_cycle_cnt_q <= '0;
    end else begin
      tx_en_prev_q   <= mux_tx_en;
      tx_cycle_cnt_q <= tx_cycle_cnt_q + 28'd1;
      if (i_cnt_clear) begin
        tx_frame_cnt_q <= '0;
      end else if (mux_tx_en && !tx_en_prev_q) begin
        tx_frame_cnt_q <= tx_frame_cnt_q + 32'd1;
      end
    end
  end

  assign o_tx_frame_cnt_q = tx_frame_cnt_q;
  assign o_tx_cycle_cnt_q = tx_cycle_cnt_q;
endmodule
