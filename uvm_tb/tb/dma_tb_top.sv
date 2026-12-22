// -----------------------------------------------------------------------------
// dma_tb_top - UVM testbench of dma_axi64 (opencores AXI DMA, PR200 build: 1 core, 1 channel, 64-bit AXI)
//
//   APB3 slave port  <-  apb_agent   (user APB VIP,  VIP_MASTER, +define+APB_ADDR_W=13)
//   AXI master port  ->  axi5_agent  (user AXI5 VIP, VIP_SLAVE = memory, +define+AXI5_DATA_W=64)
//   periph / INT / idle  <->  dma_sys_if (peripheral model + side-band monitor)
//
//   The DUT AXI port is AXI3-like (4-bit AxLEN, 2-bit AxSIZE, WID, no AxBURST / AxLOCK / AxCACHE ...). The signals the
//   AXI5 VIP interface has and the DUT does not are tied off here (the DUT always issues INCR bursts, spec 8.1); the
//   AXI5-only extensions (atomics, poison, data check, IDUNQ, trace, loop, wakeup) are tied to their inactive values.
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
module dma_tb_top;
  import uvm_pkg::*;
  import vip_common_pkg::*;
  import apb_pkg::*;
  import axi5_pkg::*;
  import dma_env_pkg::*;
  import dma_test_pkg::*;

  // ---------------------------------------------------------------- clock / reset (shared VIP clock generator)
  vip_clk_rst_if crif();

  vip_apb_if  #(APB_ADDR_W, APB_DATA_W)                                         apb_vif (.pclk(crif.clk), .presetn(crif.rst_n));
  vip_axi5_if #(AXI5_ADDR_W, AXI5_DATA_W, AXI5_ID_W, AXI5_USER_W, AXI5_LOOP_W) axi_vif (.aclk(crif.clk), .aresetn(crif.rst_n));
  dma_sys_if                                                                    sys_if  (.clk(crif.clk), .rst_n(crif.rst_n));

  // ---------------------------------------------------------------- DUT AXI wires
  wire [3:0]  AWID0, WID0, ARID0;
  wire [31:0] AWADDR0, ARADDR0;
  wire [3:0]  AWLEN0, ARLEN0;
  wire [1:0]  AWSIZE0, ARSIZE0;
  wire        AWVALID0, WVALID0, WLAST0, BREADY0, ARVALID0, RREADY0;
  wire [63:0] WDATA0;
  wire [7:0]  WSTRB0;

  dma_axi64 u_dut (
    .clk           (crif.clk),
    .reset         (~crif.rst_n),
    .scan_en       (sys_if.scan_en),
    .idle          (sys_if.idle),
    .INT           (sys_if.int_o),
    .periph_tx_req (sys_if.periph_tx_req),
    .periph_tx_clr (sys_if.periph_tx_clr),
    .periph_rx_req (sys_if.periph_rx_req),
    .periph_rx_clr (sys_if.periph_rx_clr),
    .pclken        (sys_if.pclken),
    .psel          (apb_vif.psel),
    .penable       (apb_vif.penable),
    .paddr         (apb_vif.paddr[12:0]),
    .pwrite        (apb_vif.pwrite),
    .pwdata        (apb_vif.pwdata),
    .prdata        (apb_vif.prdata),
    .pslverr       (apb_vif.pslverr),
    .pready        (apb_vif.pready),
    .AWID0   (AWID0),   .AWADDR0 (AWADDR0), .AWLEN0 (AWLEN0), .AWSIZE0 (AWSIZE0), .AWVALID0 (AWVALID0), .AWREADY0 (axi_vif.awready),
    .WID0    (WID0),    .WDATA0  (WDATA0),  .WSTRB0 (WSTRB0), .WLAST0  (WLAST0),  .WVALID0  (WVALID0),  .WREADY0  (axi_vif.wready),
    .BID0    (axi_vif.bid), .BRESP0 (axi_vif.bresp), .BVALID0 (axi_vif.bvalid), .BREADY0 (BREADY0),
    .ARID0   (ARID0),   .ARADDR0 (ARADDR0), .ARLEN0 (ARLEN0), .ARSIZE0 (ARSIZE0), .ARVALID0 (ARVALID0), .ARREADY0 (axi_vif.arready),
    .RID0    (axi_vif.rid), .RDATA0 (axi_vif.rdata), .RRESP0 (axi_vif.rresp), .RLAST0 (axi_vif.rlast), .RVALID0 (axi_vif.rvalid),
    .RREADY0 (RREADY0)
  );

  // ---------------------------------------------------------------- AXI3 DUT -> AXI5 VIP interface
  // write address
  assign axi_vif.awid     = AWID0;
  assign axi_vif.awaddr   = AWADDR0;
  assign axi_vif.awlen    = {4'b0000, AWLEN0};
  assign axi_vif.awsize   = {1'b0, AWSIZE0};
  assign axi_vif.awburst  = 2'b01;                 // INCR only (spec 8.1)
  assign axi_vif.awlock   = 1'b0;
  assign axi_vif.awcache  = 4'b0000;
  assign axi_vif.awprot   = 3'b000;
  assign axi_vif.awqos    = 4'b0000;
  assign axi_vif.awregion = 4'b0000;
  assign axi_vif.awuser   = '0;
  assign axi_vif.awatop   = 6'b000000;
  assign axi_vif.awidunq  = 1'b0;
  assign axi_vif.awtrace  = 1'b0;
  assign axi_vif.awloop   = '0;
  assign axi_vif.awvalid  = AWVALID0;
  // write data (WID0 goes to the side-band interface, the AXI5 interface has no WID)
  // WDATA byte lanes with WSTRB = 0 carry no data and the DUT leaves them X (FIFO RAM content). The VIP checker flags X on
  // the whole WDATA bus (AXI_A_NO_X): those lanes are forced to 0 here; dma_sys_if checks the raw lanes with WSTRB = 1.
  wire [63:0] wdata_lanes;
  for (genvar gl = 0; gl < 8; gl++) begin : g_wlane
    assign wdata_lanes[8*gl +: 8] = (WSTRB0[gl] === 1'b0) ? 8'h00 : WDATA0[8*gl +: 8];
  end
  assign axi_vif.wdata    = wdata_lanes;
  assign axi_vif.wstrb    = WSTRB0;
  assign axi_vif.wlast    = WLAST0;
  assign axi_vif.wuser    = '0;
  assign axi_vif.wpoison  = '0;
  assign axi_vif.wdatachk = '0;                    // Check_Type not present (datachk_en = 0)
  assign axi_vif.wtrace   = 1'b0;
  assign axi_vif.wvalid   = WVALID0;
  // write response
  assign axi_vif.bready   = BREADY0;
  // read address
  assign axi_vif.arid     = ARID0;
  assign axi_vif.araddr   = ARADDR0;
  assign axi_vif.arlen    = {4'b0000, ARLEN0};
  assign axi_vif.arsize   = {1'b0, ARSIZE0};
  assign axi_vif.arburst  = 2'b01;
  assign axi_vif.arlock   = 1'b0;
  assign axi_vif.arcache  = 4'b0000;
  assign axi_vif.arprot   = 3'b000;
  assign axi_vif.arqos    = 4'b0000;
  assign axi_vif.arregion = 4'b0000;
  assign axi_vif.aruser   = '0;
  assign axi_vif.aridunq  = 1'b0;
  assign axi_vif.artrace  = 1'b0;
  assign axi_vif.arloop   = '0;
  assign axi_vif.arvalid  = ARVALID0;
  // read data
  assign axi_vif.rready   = RREADY0;
  // wakeup not present (wakeup_en = 0)
  assign axi_vif.awakeup  = 1'b0;

  assign sys_if.wid    = WID0;
  assign sys_if.wvalid = WVALID0;
  assign sys_if.wdata  = WDATA0;
  assign sys_if.wstrb  = WSTRB0;

  // APB4 signals the APB3 DUT does not have: PSTRB / PPROT are ignored by the DUT (they stay driven by the VIP)

  // ---------------------------------------------------------------- white-box probes (coverage only)
  `define DMA_CH0 u_dut.dma_axi64_dual_core.dma_axi64_core0_top.dma_axi64_core0.dma_axi64_core0_channels.dma_axi64_core0_ch0
  assign sys_if.p_ch_enable    = `DMA_CH0.dma_axi64_ch_reg.ch_enable;
  assign sys_if.p_ch_rd_active = `DMA_CH0.dma_axi64_ch_reg.ch_rd_active;
  assign sys_if.p_ch_wr_active = `DMA_CH0.dma_axi64_ch_reg.ch_wr_active;
  assign sys_if.p_ch_in_prog   = `DMA_CH0.dma_axi64_ch_reg.ch_in_prog;
  assign sys_if.p_int_rawstat  = `DMA_CH0.dma_axi64_ch_reg.int_rawstat;
  assign sys_if.p_int_enable   = `DMA_CH0.dma_axi64_ch_reg.int_enable;
  assign sys_if.p_int_count    = `DMA_CH0.dma_axi64_ch_reg.int_counter;
  assign sys_if.p_joint        = `DMA_CH0.dma_axi64_ch_reg.joint;
  assign sys_if.p_joint_burst  = `DMA_CH0.dma_axi64_ch_reg.allow_joint_burst;
  assign sys_if.p_simple_mem   = `DMA_CH0.dma_axi64_ch_reg.simple_mem;
  assign sys_if.p_fifo_full    = (`DMA_CH0.dma_axi64_ch_reg.rd_gap == 0);
  `undef DMA_CH0

  // ---------------------------------------------------------------- UVM
  initial begin
    uvm_config_db #(apb_vif_t)::set(null, "*", "apb_vif", apb_vif);
    uvm_config_db #(axi5_vif_t)::set(null, "*", "axi_vif", axi_vif);
    uvm_config_db #(virtual dma_sys_if)::set(null, "*", "sys_vif", sys_if);
    uvm_config_db #(virtual vip_clk_rst_if)::set(null, "*", "crif", crif);
    run_test();
  end

`ifdef DMA_DUMP
  initial begin
    $dumpfile("dma_tb.vcd");
    $dumpvars(0, dma_tb_top);
  end
`endif
endmodule : dma_tb_top
