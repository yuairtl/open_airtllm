// Provides AXI4-Lite control, Gray-synchronized clock frequency meters, and link counters.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module rgmii_lvds_diag_axil #(
  parameter int unsigned GateCycles = 10_000_000,
  parameter int unsigned FreqScale  = 10
) (
  (* airtl_clk = "s_axi_aclk", airtl_rst = "none" *)
  input  logic        s_axi_aclk,
  (* airtl_clk = "s_axi_aclk", airtl_rst = "none" *)
  input  logic        s_axi_aresetn,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic        i_clk_tx,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  input  logic        i_clk_tx_quad,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic        i_clk_rx,
  (* airtl_clk = "async", airtl_rst = "none" *)
  input  logic        i_mmcm_locked,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic        i_rx_dv_seen,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic        i_test_synced,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic [27:0] i_tx_cycle_cnt,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic [27:0] i_rx_cycle_cnt,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic [31:0] i_tx_frame_cnt,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic [31:0] i_rx_frame_cnt,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic [31:0] i_rx_err_cnt,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic [31:0] i_test_ok_cnt,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic [31:0] i_test_err_cnt,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output logic        o_tx_cnt_clear,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  output logic        o_rx_cnt_clear,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output logic        o_tx_test_gen_en,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  output logic        o_rx_test_chk_en,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  output logic        o_txc_rise,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  output logic        o_txc_fall,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [7:0]  s_axi_awaddr,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [2:0]  s_axi_awprot,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic        s_axi_awvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic        s_axi_awready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [31:0] s_axi_wdata,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [3:0]  s_axi_wstrb,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic        s_axi_wvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic        s_axi_wready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic [1:0]  s_axi_bresp,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic        s_axi_bvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic        s_axi_bready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [7:0]  s_axi_araddr,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [2:0]  s_axi_arprot,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic        s_axi_arvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic        s_axi_arready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic [31:0] s_axi_rdata,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic [1:0]  s_axi_rresp,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic        s_axi_rvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic        s_axi_rready
);
  localparam [31:0]       MAGIC_ID_VALUE    = 32'h4C56_4453;
  localparam int unsigned GATE_LAST         = GateCycles - 1;
  localparam [1:0]        AXI_RESP_OKAY     = 2'b00;
  localparam [5:0]        ADDR_MAGIC_ID     = 6'h00;
  localparam [5:0]        ADDR_CTRL         = 6'h01;
  localparam [5:0]        ADDR_STATUS       = 6'h02;
  localparam [5:0]        ADDR_TX_FREQ      = 6'h03;
  localparam [5:0]        ADDR_RX_FREQ      = 6'h04;
  localparam [5:0]        ADDR_TX_FRAME_CNT = 6'h05;
  localparam [5:0]        ADDR_RX_FRAME_CNT = 6'h06;
  localparam [5:0]        ADDR_RX_ERR_CNT   = 6'h07;
  localparam [5:0]        ADDR_TEST_OK_CNT  = 6'h08;
  localparam [5:0]        ADDR_TEST_ERR_CNT = 6'h09;

  logic [31:0] ctrl_reg_q;
  logic        tx_phase_inv_sync;
  logic        mmcm_locked_sync;
  logic        rx_dv_seen_sync;
  logic        test_synced_sync;
  logic [27:0] tx_cycle_cnt_sync;
  logic [27:0] rx_cycle_cnt_sync;
  logic [31:0] tx_frame_cnt_sync;
  logic [31:0] rx_frame_cnt_sync;
  logic [31:0] rx_err_cnt_sync;
  logic [31:0] test_ok_cnt_sync;
  logic [31:0] test_err_cnt_sync;

  logic [31:0] gate_cnt_q;
  logic [27:0] tx_cycle_prev_q;
  logic [27:0] rx_cycle_prev_q;
  logic [27:0] tx_cycle_delta;
  logic [27:0] rx_cycle_delta;
  logic [31:0] tx_freq_hz_q;
  logic [31:0] rx_freq_hz_q;
  logic        rx_link_alive_q;

  logic        aw_hold_valid_q;
  logic [5:0]  aw_hold_word_q;
  logic        w_hold_valid_q;
  logic [31:0] w_hold_data_q;
  logic [3:0]  w_hold_strb_q;
  logic        b_valid_q;
  logic        r_valid_q;
  logic [31:0] r_data_q;

  logic        aw_fire;
  logic        w_fire;
  logic        wr_commit;
  logic [5:0]  wr_word_addr;
  logic [31:0] wr_data;
  logic [3:0]  wr_strb;
  logic        ar_fire;
  logic [31:0] rd_mux_data;
  logic        unused_prot;

  assign unused_prot = (^s_axi_awprot) ^ (^s_axi_arprot) ^ (^s_axi_awaddr[1:0]) ^
      (^s_axi_araddr[1:0]);

  // Single-bit control CDC from AXI-Lite clock into TX, TX-quadrature, and RX domains.
  xpm_cdc_single #(
    .DEST_SYNC_FF   (2),
    .INIT_SYNC_FF   (0),
    .SIM_ASSERT_CHK (0),
    .SRC_INPUT_REG  (1)
  ) u_cdc_tx_clear (
    .dest_out (o_tx_cnt_clear),
    .dest_clk (i_clk_tx),
    .src_clk  (s_axi_aclk),
    .src_in   (ctrl_reg_q[0])
  );

  xpm_cdc_single #(
    .DEST_SYNC_FF   (2),
    .INIT_SYNC_FF   (0),
    .SIM_ASSERT_CHK (0),
    .SRC_INPUT_REG  (1)
  ) u_cdc_rx_clear (
    .dest_out (o_rx_cnt_clear),
    .dest_clk (i_clk_rx),
    .src_clk  (s_axi_aclk),
    .src_in   (ctrl_reg_q[0])
  );

  xpm_cdc_single #(
    .DEST_SYNC_FF   (2),
    .INIT_SYNC_FF   (0),
    .SIM_ASSERT_CHK (0),
    .SRC_INPUT_REG  (1)
  ) u_cdc_test_gen (
    .dest_out (o_tx_test_gen_en),
    .dest_clk (i_clk_tx),
    .src_clk  (s_axi_aclk),
    .src_in   (ctrl_reg_q[1])
  );

  xpm_cdc_single #(
    .DEST_SYNC_FF   (2),
    .INIT_SYNC_FF   (0),
    .SIM_ASSERT_CHK (0),
    .SRC_INPUT_REG  (1)
  ) u_cdc_test_chk (
    .dest_out (o_rx_test_chk_en),
    .dest_clk (i_clk_rx),
    .src_clk  (s_axi_aclk),
    .src_in   (ctrl_reg_q[2])
  );

  xpm_cdc_single #(
    .DEST_SYNC_FF   (2),
    .INIT_SYNC_FF   (0),
    .SIM_ASSERT_CHK (0),
    .SRC_INPUT_REG  (1)
  ) u_cdc_tx_inv (
    .dest_out (tx_phase_inv_sync),
    .dest_clk (i_clk_tx_quad),
    .src_clk  (s_axi_aclk),
    .src_in   (ctrl_reg_q[3])
  );

  assign o_txc_rise = ~tx_phase_inv_sync;
  assign o_txc_fall = tx_phase_inv_sync;

  // Single-bit status CDC into AXI-Lite clock domain.
  xpm_cdc_single #(
    .DEST_SYNC_FF   (2),
    .INIT_SYNC_FF   (0),
    .SIM_ASSERT_CHK (0),
    .SRC_INPUT_REG  (0)
  ) u_cdc_mmcm_locked (
    .dest_out (mmcm_locked_sync),
    .dest_clk (s_axi_aclk),
    .src_clk  (1'b0),
    .src_in   (i_mmcm_locked)
  );

  xpm_cdc_single #(
    .DEST_SYNC_FF   (2),
    .INIT_SYNC_FF   (0),
    .SIM_ASSERT_CHK (0),
    .SRC_INPUT_REG  (1)
  ) u_cdc_rx_dv_seen (
    .dest_out (rx_dv_seen_sync),
    .dest_clk (s_axi_aclk),
    .src_clk  (i_clk_rx),
    .src_in   (i_rx_dv_seen)
  );

  xpm_cdc_single #(
    .DEST_SYNC_FF   (2),
    .INIT_SYNC_FF   (0),
    .SIM_ASSERT_CHK (0),
    .SRC_INPUT_REG  (1)
  ) u_cdc_test_synced (
    .dest_out (test_synced_sync),
    .dest_clk (s_axi_aclk),
    .src_clk  (i_clk_rx),
    .src_in   (i_test_synced)
  );

  // Gray-coded monotonic counter CDC from TX/RX clock domains into AXI-Lite clock domain.
  xpm_cdc_gray #(
    .DEST_SYNC_FF          (2),
    .INIT_SYNC_FF          (0),
    .REG_OUTPUT            (1),
    .SIM_ASSERT_CHK        (0),
    .SIM_LOSSLESS_GRAY_CHK (0),
    .WIDTH                 (28)
  ) u_cdc_tx_cycle_cnt (
    .dest_out_bin (tx_cycle_cnt_sync),
    .dest_clk     (s_axi_aclk),
    .src_clk      (i_clk_tx),
    .src_in_bin   (i_tx_cycle_cnt)
  );

  xpm_cdc_gray #(
    .DEST_SYNC_FF          (2),
    .INIT_SYNC_FF          (0),
    .REG_OUTPUT            (1),
    .SIM_ASSERT_CHK        (0),
    .SIM_LOSSLESS_GRAY_CHK (0),
    .WIDTH                 (28)
  ) u_cdc_rx_cycle_cnt (
    .dest_out_bin (rx_cycle_cnt_sync),
    .dest_clk     (s_axi_aclk),
    .src_clk      (i_clk_rx),
    .src_in_bin   (i_rx_cycle_cnt)
  );

  xpm_cdc_gray #(
    .DEST_SYNC_FF          (2),
    .INIT_SYNC_FF          (0),
    .REG_OUTPUT            (1),
    .SIM_ASSERT_CHK        (0),
    .SIM_LOSSLESS_GRAY_CHK (0),
    .WIDTH                 (32)
  ) u_cdc_tx_frame_cnt (
    .dest_out_bin (tx_frame_cnt_sync),
    .dest_clk     (s_axi_aclk),
    .src_clk      (i_clk_tx),
    .src_in_bin   (i_tx_frame_cnt)
  );

  xpm_cdc_gray #(
    .DEST_SYNC_FF          (2),
    .INIT_SYNC_FF          (0),
    .REG_OUTPUT            (1),
    .SIM_ASSERT_CHK        (0),
    .SIM_LOSSLESS_GRAY_CHK (0),
    .WIDTH                 (32)
  ) u_cdc_rx_frame_cnt (
    .dest_out_bin (rx_frame_cnt_sync),
    .dest_clk     (s_axi_aclk),
    .src_clk      (i_clk_rx),
    .src_in_bin   (i_rx_frame_cnt)
  );

  xpm_cdc_gray #(
    .DEST_SYNC_FF          (2),
    .INIT_SYNC_FF          (0),
    .REG_OUTPUT            (1),
    .SIM_ASSERT_CHK        (0),
    .SIM_LOSSLESS_GRAY_CHK (0),
    .WIDTH                 (32)
  ) u_cdc_rx_err_cnt (
    .dest_out_bin (rx_err_cnt_sync),
    .dest_clk     (s_axi_aclk),
    .src_clk      (i_clk_rx),
    .src_in_bin   (i_rx_err_cnt)
  );

  xpm_cdc_gray #(
    .DEST_SYNC_FF          (2),
    .INIT_SYNC_FF          (0),
    .REG_OUTPUT            (1),
    .SIM_ASSERT_CHK        (0),
    .SIM_LOSSLESS_GRAY_CHK (0),
    .WIDTH                 (32)
  ) u_cdc_test_ok_cnt (
    .dest_out_bin (test_ok_cnt_sync),
    .dest_clk     (s_axi_aclk),
    .src_clk      (i_clk_rx),
    .src_in_bin   (i_test_ok_cnt)
  );

  xpm_cdc_gray #(
    .DEST_SYNC_FF          (2),
    .INIT_SYNC_FF          (0),
    .REG_OUTPUT            (1),
    .SIM_ASSERT_CHK        (0),
    .SIM_LOSSLESS_GRAY_CHK (0),
    .WIDTH                 (32)
  ) u_cdc_test_err_cnt (
    .dest_out_bin (test_err_cnt_sync),
    .dest_clk     (s_axi_aclk),
    .src_clk      (i_clk_rx),
    .src_in_bin   (i_test_err_cnt)
  );

  assign tx_cycle_delta = tx_cycle_cnt_sync - tx_cycle_prev_q;
  assign rx_cycle_delta = rx_cycle_cnt_sync - rx_cycle_prev_q;

  // Periodic frequency gate in s_axi_aclk domain (defaults to 100 ms -> delta * 10 = Hz).
  always_ff @(posedge s_axi_aclk) begin
    if (!s_axi_aresetn) begin
      gate_cnt_q      <= '0;
      tx_cycle_prev_q <= '0;
      rx_cycle_prev_q <= '0;
      tx_freq_hz_q    <= '0;
      rx_freq_hz_q    <= '0;
      rx_link_alive_q <= 1'b0;
    end else if (gate_cnt_q >= GATE_LAST[31:0]) begin
      gate_cnt_q      <= '0;
      tx_cycle_prev_q <= tx_cycle_cnt_sync;
      rx_cycle_prev_q <= rx_cycle_cnt_sync;
      tx_freq_hz_q    <= {4'd0, tx_cycle_delta} * FreqScale[31:0];
      rx_freq_hz_q    <= {4'd0, rx_cycle_delta} * FreqScale[31:0];
      rx_link_alive_q <= (rx_cycle_delta != 28'd0);
    end else begin
      gate_cnt_q <= gate_cnt_q + 32'd1;
    end
  end

  // AXI4-Lite write channel supporting independent AW and W arrival.
  assign s_axi_awready = !aw_hold_valid_q && !b_valid_q;
  assign s_axi_wready  = !w_hold_valid_q && !b_valid_q;
  assign aw_fire       = s_axi_awvalid && s_axi_awready;
  assign w_fire        = s_axi_wvalid && s_axi_wready;
  assign wr_commit     = (aw_hold_valid_q || aw_fire) && (w_hold_valid_q || w_fire);
  assign wr_word_addr  = aw_hold_valid_q ? aw_hold_word_q : s_axi_awaddr[7:2];
  assign wr_data       = w_hold_valid_q ? w_hold_data_q : s_axi_wdata;
  assign wr_strb       = w_hold_valid_q ? w_hold_strb_q : s_axi_wstrb;

  always_ff @(posedge s_axi_aclk) begin
    if (!s_axi_aresetn) begin
      aw_hold_valid_q <= 1'b0;
      aw_hold_word_q  <= '0;
      w_hold_valid_q  <= 1'b0;
      w_hold_data_q   <= '0;
      w_hold_strb_q   <= '0;
      b_valid_q       <= 1'b0;
      ctrl_reg_q      <= '0;
    end else begin
      if (wr_commit) begin
        aw_hold_valid_q <= 1'b0;
        w_hold_valid_q  <= 1'b0;
        b_valid_q       <= 1'b1;
        if (wr_word_addr == ADDR_CTRL) begin
          if (wr_strb[0]) begin
            ctrl_reg_q[7:0] <= wr_data[7:0];
          end
          if (wr_strb[1]) begin
            ctrl_reg_q[15:8] <= wr_data[15:8];
          end
          if (wr_strb[2]) begin
            ctrl_reg_q[23:16] <= wr_data[23:16];
          end
          if (wr_strb[3]) begin
            ctrl_reg_q[31:24] <= wr_data[31:24];
          end
        end
      end else begin
        if (aw_fire) begin
          aw_hold_valid_q <= 1'b1;
          aw_hold_word_q  <= s_axi_awaddr[7:2];
        end
        if (w_fire) begin
          w_hold_valid_q <= 1'b1;
          w_hold_data_q  <= s_axi_wdata;
          w_hold_strb_q  <= s_axi_wstrb;
        end
        if (b_valid_q && s_axi_bready) begin
          b_valid_q <= 1'b0;
        end
      end
    end
  end

  assign s_axi_bvalid = b_valid_q;
  assign s_axi_bresp  = AXI_RESP_OKAY;

  // AXI4-Lite read channel.
  assign s_axi_arready = !r_valid_q;
  assign ar_fire       = s_axi_arvalid && s_axi_arready;

  always_comb begin
    case (s_axi_araddr[7:2])
      ADDR_MAGIC_ID: begin
        rd_mux_data = MAGIC_ID_VALUE;
      end
      ADDR_CTRL: begin
        rd_mux_data = ctrl_reg_q;
      end
      ADDR_STATUS: begin
        rd_mux_data = {
          28'd0, test_synced_sync, rx_dv_seen_sync, rx_link_alive_q, mmcm_locked_sync
        };
      end
      ADDR_TX_FREQ: begin
        rd_mux_data = tx_freq_hz_q;
      end
      ADDR_RX_FREQ: begin
        rd_mux_data = rx_freq_hz_q;
      end
      ADDR_TX_FRAME_CNT: begin
        rd_mux_data = tx_frame_cnt_sync;
      end
      ADDR_RX_FRAME_CNT: begin
        rd_mux_data = rx_frame_cnt_sync;
      end
      ADDR_RX_ERR_CNT: begin
        rd_mux_data = rx_err_cnt_sync;
      end
      ADDR_TEST_OK_CNT: begin
        rd_mux_data = test_ok_cnt_sync;
      end
      ADDR_TEST_ERR_CNT: begin
        rd_mux_data = test_err_cnt_sync;
      end
      default: begin
        rd_mux_data = 32'd0;
      end
    endcase
  end

  always_ff @(posedge s_axi_aclk) begin
    if (!s_axi_aresetn) begin
      r_valid_q <= 1'b0;
      r_data_q  <= '0;
    end else if (ar_fire) begin
      r_valid_q <= 1'b1;
      r_data_q  <= rd_mux_data;
    end else if (r_valid_q && s_axi_rready) begin
      r_valid_q <= 1'b0;
    end
  end

  assign s_axi_rvalid = r_valid_q;
  assign s_axi_rdata  = r_data_q;
  assign s_axi_rresp  = AXI_RESP_OKAY;
endmodule
