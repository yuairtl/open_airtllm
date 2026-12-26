// Buffers CH2 activation and result streams in symmetric 512x133b SDP BRAM FIFOs.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_ch2_sync_fifo (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_act_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_act_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_act_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_act_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_act_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_act_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_act_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_res_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_res_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_tlast
);
  localparam int unsigned FIFO_DEPTH      = 512;
  localparam int unsigned ADDR_W          = 9;
  localparam int unsigned CNT_W           = 10;
  localparam int unsigned PACK_W          = 133;
  localparam int unsigned DATA_HI         = 127;
  localparam int unsigned USER_LO         = 128;
  localparam int unsigned USER_HI         = 131;
  localparam int unsigned LAST_BIT        = 132;
  localparam bit [CNT_W-1:0]  DEPTH_FULL  = CNT_W'(FIFO_DEPTH);
  localparam bit [CNT_W-1:0]  CNT_ZERO    = '0;
  localparam bit [CNT_W-1:0]  CNT_ONE     = CNT_W'(1);
  localparam bit [ADDR_W-1:0] ADDR_ONE    = ADDR_W'(1);

  // Activation lane storage (2.0 BRAM36 SDP, RSTRAM/RSTREG=0, count-guarded collision-free).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [PACK_W-1:0] act_mem [0:FIFO_DEPTH-1];
  logic [PACK_W-1:0] act_wr_din;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [PACK_W-1:0] act_ram_dout_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [PACK_W-1:0] act_out_data_q;
  logic [ADDR_W-1:0] act_wr_ptr_q;
  logic [ADDR_W-1:0] act_rd_ptr_q;
  logic [CNT_W-1:0]  act_count_q;
  logic [CNT_W-1:0]  act_count_d;
  logic              act_ready_q;
  logic              act_empty_q;
  logic              act_ram_valid_q;
  logic              act_out_valid_q;
  logic              act_wr_fire;
  logic              act_out_can_load;
  logic              act_out_load;
  logic              act_ram_can_read;
  logic              act_ram_rd_en;
  logic              act_wr_only;
  logic              act_rd_only;

  // Result lane storage (2.0 BRAM36 SDP, RSTRAM/RSTREG=0, count-guarded collision-free).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [PACK_W-1:0] res_mem [0:FIFO_DEPTH-1];
  logic [PACK_W-1:0] res_wr_din;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [PACK_W-1:0] res_ram_dout_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [PACK_W-1:0] res_out_data_q;
  logic [ADDR_W-1:0] res_wr_ptr_q;
  logic [ADDR_W-1:0] res_rd_ptr_q;
  logic [CNT_W-1:0]  res_count_q;
  logic [CNT_W-1:0]  res_count_d;
  logic              res_ready_q;
  logic              res_empty_q;
  logic              res_ram_valid_q;
  logic              res_out_valid_q;
  logic              res_wr_fire;
  logic              res_out_can_load;
  logic              res_out_load;
  logic              res_ram_can_read;
  logic              res_ram_rd_en;
  logic              res_wr_only;
  logic              res_rd_only;

  // Activation lane (512 x 133b SDP BRAM + registered II=1 FWFT output stage).
  assign act_wr_din        = {s_axis_act_tlast, s_axis_act_tuser, s_axis_act_tdata};
  assign s_axis_act_tready = act_ready_q;
  assign act_wr_fire       = s_axis_act_tvalid && act_ready_q;
  assign act_out_can_load  = !act_out_valid_q || m_axis_act_tready;
  assign act_out_load      = act_out_can_load && act_ram_valid_q;
  assign act_ram_can_read  = !act_ram_valid_q || act_out_can_load;
  assign act_ram_rd_en     = !act_empty_q && act_ram_can_read;
  assign act_wr_only       = act_wr_fire && !act_ram_rd_en;
  assign act_rd_only       = !act_wr_fire && act_ram_rd_en;

  always_comb begin
    if (act_wr_only) begin
      act_count_d = act_count_q + CNT_ONE;
    end else if (act_rd_only) begin
      act_count_d = act_count_q - CNT_ONE;
    end else begin
      act_count_d = act_count_q;
    end
  end

  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      act_wr_ptr_q    <= '0;
      act_rd_ptr_q    <= '0;
      act_count_q     <= CNT_ZERO;
      act_ready_q     <= 1'b0;
      act_empty_q     <= 1'b1;
      act_ram_valid_q <= 1'b0;
      act_out_valid_q <= 1'b0;
    end else begin
      if (act_wr_fire) begin
        act_wr_ptr_q <= act_wr_ptr_q + ADDR_ONE;
      end
      if (act_ram_rd_en) begin
        act_rd_ptr_q <= act_rd_ptr_q + ADDR_ONE;
      end
      act_count_q <= act_count_d;
      act_ready_q <= (act_count_d != DEPTH_FULL);
      act_empty_q <= (act_count_d == CNT_ZERO);
      if (act_ram_can_read) begin
        act_ram_valid_q <= !act_empty_q;
      end
      if (act_out_can_load) begin
        act_out_valid_q <= act_ram_valid_q;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- SDP RAMB36E2 array (RSTRAM/RSTREG=0)
  always_ff @(posedge i_clk) begin
    if (act_wr_fire) begin
      act_mem[act_wr_ptr_q] <= act_wr_din;
    end
    if (act_ram_rd_en) begin
      act_ram_dout_q <= act_mem[act_rd_ptr_q];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free AXIS output slice payload
  always_ff @(posedge i_clk) begin
    if (act_out_load) begin
      act_out_data_q <= act_ram_dout_q;
    end
  end

  assign m_axis_act_tvalid = act_out_valid_q;
  assign m_axis_act_tdata  = act_out_data_q[DATA_HI:0];
  assign m_axis_act_tuser  = act_out_data_q[USER_HI:USER_LO];
  assign m_axis_act_tlast  = act_out_data_q[LAST_BIT];

  // Result lane (512 x 133b SDP BRAM + registered II=1 FWFT output stage).
  assign res_wr_din        = {s_axis_res_tlast, s_axis_res_tuser, s_axis_res_tdata};
  assign s_axis_res_tready = res_ready_q;
  assign res_wr_fire       = s_axis_res_tvalid && res_ready_q;
  assign res_out_can_load  = !res_out_valid_q || m_axis_res_tready;
  assign res_out_load      = res_out_can_load && res_ram_valid_q;
  assign res_ram_can_read  = !res_ram_valid_q || res_out_can_load;
  assign res_ram_rd_en     = !res_empty_q && res_ram_can_read;
  assign res_wr_only       = res_wr_fire && !res_ram_rd_en;
  assign res_rd_only       = !res_wr_fire && res_ram_rd_en;

  always_comb begin
    if (res_wr_only) begin
      res_count_d = res_count_q + CNT_ONE;
    end else if (res_rd_only) begin
      res_count_d = res_count_q - CNT_ONE;
    end else begin
      res_count_d = res_count_q;
    end
  end

  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      res_wr_ptr_q    <= '0;
      res_rd_ptr_q    <= '0;
      res_count_q     <= CNT_ZERO;
      res_ready_q     <= 1'b0;
      res_empty_q     <= 1'b1;
      res_ram_valid_q <= 1'b0;
      res_out_valid_q <= 1'b0;
    end else begin
      if (res_wr_fire) begin
        res_wr_ptr_q <= res_wr_ptr_q + ADDR_ONE;
      end
      if (res_ram_rd_en) begin
        res_rd_ptr_q <= res_rd_ptr_q + ADDR_ONE;
      end
      res_count_q <= res_count_d;
      res_ready_q <= (res_count_d != DEPTH_FULL);
      res_empty_q <= (res_count_d == CNT_ZERO);
      if (res_ram_can_read) begin
        res_ram_valid_q <= !res_empty_q;
      end
      if (res_out_can_load) begin
        res_out_valid_q <= res_ram_valid_q;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- SDP RAMB36E2 array (RSTRAM/RSTREG=0)
  always_ff @(posedge i_clk) begin
    if (res_wr_fire) begin
      res_mem[res_wr_ptr_q] <= res_wr_din;
    end
    if (res_ram_rd_en) begin
      res_ram_dout_q <= res_mem[res_rd_ptr_q];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free AXIS output slice payload
  always_ff @(posedge i_clk) begin
    if (res_out_load) begin
      res_out_data_q <= res_ram_dout_q;
    end
  end

  assign m_axis_res_tvalid = res_out_valid_q;
  assign m_axis_res_tdata  = res_out_data_q[DATA_HI:0];
  assign m_axis_res_tuser  = res_out_data_q[USER_HI:USER_LO];
  assign m_axis_res_tlast  = res_out_data_q[LAST_BIT];
endmodule
