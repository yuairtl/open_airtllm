// Synchronizes async reset into clk_mig with equal-depth 2-stage leaf fanout.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_mig_rst_sync (
  (* airtl_clk = "i_clk_mig", airtl_rst = "none" *)
  input  logic i_clk_mig,
  (* airtl_clk = "async", airtl_rst = "none" *)
  input  logic i_rst_async_n,
  (* airtl_clk = "i_clk_mig", airtl_rst = "none" *)
  output logic o_rst_tile_root_n,
  (* airtl_clk = "i_clk_mig", airtl_rst = "none" *)
  output logic o_rst_mem_n,
  (* airtl_clk = "i_clk_mig", airtl_rst = "none" *)
  output logic o_rst_cdc_n
);
  localparam int unsigned RST_SYNC_STAGES = 3;

  logic rst_sync_a_n;

  // Stage-B non-ASYNC_REG Stage-1 root feeding tile submodules and local Stage-2 leaves.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic rst_root_q;

  // Stage-C flat Stage-2 leaves aligned to tile submodule local_rst_n_q release cycle.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic rst_mem_q;
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic rst_cdc_q;

  // Stage-A: 3-FF synchronous reset synchronizer into clk_mig (active-low, isAsync=false).
`ifdef SYNTHESIS
  xpm_cdc_sync_rst #(
    .DEST_SYNC_FF   (RST_SYNC_STAGES),
    .INIT           (0),
    .INIT_SYNC_FF   (1),
    .SIM_ASSERT_CHK (0)
  ) u_xpm_mig_rst_sync (
    .dest_clk (i_clk_mig),
    .src_rst  (i_rst_async_n),
    .dest_rst (rst_sync_a_n)
  );
`else
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [RST_SYNC_STAGES-1:0] rst_sync_pipe_q;

  // rtl-quality: allow sequential-block-without-reset -- 3-FF reset synchronizer input chain
  always_ff @(posedge i_clk_mig) begin
    rst_sync_pipe_q <= {rst_sync_pipe_q[RST_SYNC_STAGES-2:0], i_rst_async_n};
  end

  assign rst_sync_a_n = rst_sync_pipe_q[RST_SYNC_STAGES-1];
`endif

  // Stage-B and Stage-C synchronous reset tree registers (equal-depth release, zero BUFGCE).
  // rtl-quality: allow sequential-block-without-reset -- synchronous reset tree pipeline stages
  always_ff @(posedge i_clk_mig) begin
    rst_root_q <= rst_sync_a_n;
    rst_mem_q  <= rst_root_q;
    rst_cdc_q  <= rst_root_q;
  end

  assign o_rst_tile_root_n = rst_root_q;
  assign o_rst_mem_n       = rst_mem_q;
  assign o_rst_cdc_n       = rst_cdc_q;
endmodule
