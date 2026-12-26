// Monitors received 125 MHz GMII traffic and verifies LFSR self-test payload integrity.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module rgmii_lvds_prbs_chk (
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic        i_clk_rx,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic        i_rst_rx_n,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  input  logic        i_test_chk_en,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  input  logic        i_cnt_clear,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  input  logic [7:0]  i_gmii_rxd,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  input  logic        i_gmii_rx_dv,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  input  logic        i_gmii_rx_er,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  output logic        o_rx_dv_seen_q,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  output logic        o_test_synced_q,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  output logic [31:0] o_rx_frame_cnt_q,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  output logic [31:0] o_rx_err_cnt_q,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  output logic [31:0] o_test_ok_cnt_q,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  output logic [31:0] o_test_err_cnt_q,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  output logic [27:0] o_rx_cycle_cnt_q
);
  localparam [7:0]  SFD_BYTE  = 8'hD5;
  localparam [15:0] LFSR_SEED = 16'hACE1;

  typedef enum logic [1:0] {
    RX_ST_IDLE     = 2'd0,
    RX_ST_WAIT_SFD = 2'd1,
    RX_ST_PAYLOAD  = 2'd2
  } rx_chk_state_e;

  rx_chk_state_e chk_state_q;
  logic [15:0]   lfsr_q;
  logic [15:0]   lfsr_next;
  logic          rx_dv_prev_q;
  logic          rx_dv_seen_q;
  logic          test_synced_q;
  logic [31:0]   rx_frame_cnt_q;
  logic [31:0]   rx_err_cnt_q;
  logic [31:0]   test_ok_cnt_q;
  logic [31:0]   test_err_cnt_q;
  logic [27:0]   rx_cycle_cnt_q;

  // Match the 8-bit/cycle LFSR progression of rgmii_lvds_prbs_gen.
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

  always_ff @(posedge i_clk_rx) begin
    if (!i_rst_rx_n) begin
      chk_state_q    <= RX_ST_IDLE;
      lfsr_q         <= LFSR_SEED;
      rx_dv_prev_q   <= 1'b0;
      rx_dv_seen_q   <= 1'b0;
      test_synced_q  <= 1'b0;
      rx_frame_cnt_q <= '0;
      rx_err_cnt_q   <= '0;
      test_ok_cnt_q  <= '0;
      test_err_cnt_q <= '0;
      rx_cycle_cnt_q <= '0;
    end else begin
      rx_dv_prev_q   <= i_gmii_rx_dv;
      rx_cycle_cnt_q <= rx_cycle_cnt_q + 28'd1;

      if (i_cnt_clear) begin
        rx_dv_seen_q   <= 1'b0;
        test_synced_q  <= 1'b0;
        rx_frame_cnt_q <= '0;
        rx_err_cnt_q   <= '0;
        test_ok_cnt_q  <= '0;
        test_err_cnt_q <= '0;
        lfsr_q         <= LFSR_SEED;
        chk_state_q    <= RX_ST_IDLE;
      end else begin
        if (i_gmii_rx_dv) begin
          rx_dv_seen_q <= 1'b1;
        end
        if (i_gmii_rx_dv && !rx_dv_prev_q) begin
          rx_frame_cnt_q <= rx_frame_cnt_q + 32'd1;
        end
        if (i_gmii_rx_er) begin
          rx_err_cnt_q <= rx_err_cnt_q + 32'd1;
        end

        if (!i_test_chk_en) begin
          chk_state_q   <= RX_ST_IDLE;
          lfsr_q        <= LFSR_SEED;
          test_synced_q <= 1'b0;
        end else begin
          case (chk_state_q)
            RX_ST_IDLE: begin
              if (i_gmii_rx_dv) begin
                if (i_gmii_rxd == SFD_BYTE) begin
                  chk_state_q <= RX_ST_PAYLOAD;
                end else begin
                  chk_state_q <= RX_ST_WAIT_SFD;
                end
              end
            end

            RX_ST_WAIT_SFD: begin
              if (!i_gmii_rx_dv) begin
                chk_state_q <= RX_ST_IDLE;
              end else if (i_gmii_rxd == SFD_BYTE) begin
                chk_state_q <= RX_ST_PAYLOAD;
              end
            end

            RX_ST_PAYLOAD: begin
              if (!i_gmii_rx_dv) begin
                chk_state_q <= RX_ST_IDLE;
              end else begin
                lfsr_q <= lfsr_next;
                if (!i_gmii_rx_er && (i_gmii_rxd == lfsr_q[7:0])) begin
                  test_ok_cnt_q <= test_ok_cnt_q + 32'd1;
                  test_synced_q <= 1'b1;
                end else begin
                  test_err_cnt_q <= test_err_cnt_q + 32'd1;
                end
              end
            end

            default: begin
              chk_state_q <= RX_ST_IDLE;
            end
          endcase
        end
      end
    end
  end

  assign o_rx_dv_seen_q   = rx_dv_seen_q;
  assign o_test_synced_q  = test_synced_q;
  assign o_rx_frame_cnt_q = rx_frame_cnt_q;
  assign o_rx_err_cnt_q   = rx_err_cnt_q;
  assign o_test_ok_cnt_q  = test_ok_cnt_q;
  assign o_test_err_cnt_q = test_err_cnt_q;
  assign o_rx_cycle_cnt_q = rx_cycle_cnt_q;
endmodule
