// -----------------------------------------------------------------------------
// dma_sys_if - side-band signals of dma_axi64 that are not AXI / APB:
//   peripheral request / clear buses, INT, idle, pclken, scan_en
//   + white-box probes of channel 0 (driven from dma_tb_top) used only by functional coverage
// -----------------------------------------------------------------------------
`ifndef DMA_SYS_IF_SV
`define DMA_SYS_IF_SV

interface dma_sys_if (input logic clk, input logic rst_n);
  // ---- DUT side band
  logic        pclken;
  logic        scan_en;
  logic        idle;
  logic [0:0]  int_o;
  logic [31:1] periph_tx_req;          // driven by the peripheral model (dma_periph_model)
  logic [31:1] periph_rx_req;
  logic [31:1] periph_tx_clr;          // driven by the DUT
  logic [31:1] periph_rx_clr;
  logic [3:0]  wid;                    // AXI3 WID of the DUT (the AXI5 VIP interface has no WID)
  logic        wvalid;                 // raw DUT write data channel (before the TB lane masking, see dma_tb_top)
  logic [63:0] wdata;
  logic [7:0]  wstrb;
  int unsigned n_inactive_x;           // W beats with X on byte lanes whose WSTRB is 0 (legal AXI, masked for the VIP)

  // ---- white-box probes of channel 0 (coverage only, never used for checking)
  logic        p_ch_enable;
  logic        p_ch_rd_active;
  logic        p_ch_wr_active;
  logic        p_ch_in_prog;           // a command is in progress (also while paused)
  logic [12:0] p_int_rawstat;
  logic [12:0] p_int_enable;
  logic [3:0]  p_int_count;
  logic        p_joint;                // channel works in joint mode
  logic        p_joint_burst;          // joint bursts currently active (RESTRICT[4])
  logic        p_simple_mem;
  logic        p_fifo_full;            // read gap of the FIFO reached 0 (FIFO completely full)

  initial begin
    pclken        = 1'b1;
    scan_en       = 1'b0;
    periph_tx_req = '0;
    periph_rx_req = '0;
  end

  clocking cb @(posedge clk);
    default input #1step output #1;
    output periph_tx_req, periph_rx_req;
    input  periph_tx_clr, periph_rx_clr, idle, int_o;
  endclocking

  clocking mon_cb @(posedge clk);
    default input #1step;
    input periph_tx_req, periph_rx_req, periph_tx_clr, periph_rx_clr, idle, int_o, wid;
    input p_ch_enable, p_ch_rd_active, p_ch_wr_active, p_ch_in_prog, p_int_rawstat, p_int_enable, p_int_count, p_joint, p_joint_burst,
          p_simple_mem, p_fifo_full;
  endclocking

  // ---- DUT side-band protocol checks
  // a clear pulse is one cycle long
  A_TX_CLR_PULSE: assert property (@(posedge clk) disable iff (!rst_n) |periph_tx_clr |=> !(periph_tx_clr & $past(periph_tx_clr)))
    else $error("[DMA_A_CLR] periph_tx_clr held for more than one cycle");
  A_RX_CLR_PULSE: assert property (@(posedge clk) disable iff (!rst_n) |periph_rx_clr |=> !(periph_rx_clr & $past(periph_rx_clr)))
    else $error("[DMA_A_CLR] periph_rx_clr held for more than one cycle");
  // no X on the outputs after reset
  A_NO_X: assert property (@(posedge clk) disable iff (!rst_n) !$isunknown({idle, int_o, periph_tx_clr, periph_rx_clr}))
    else $error("[DMA_A_NO_X] X/Z on idle / INT / periph_clr");
  // single core design: AXI ID bit 0 = core number = 0 (spec 8.2), WID == 0
  A_WID: assert property (@(posedge clk) disable iff (!rst_n) wid == 4'd0)
    else $error("[DMA_A_WID] WID0 is not 0");

  // write data: the byte lanes that carry data (WSTRB = 1) must be known; X is legal on the other lanes (AXI A3.4.3)
  function automatic bit active_lanes_known();
    for (int i = 0; i < 8; i++) if (wstrb[i] === 1'b1 && $isunknown(wdata[8*i +: 8])) return 0;
    return !$isunknown(wstrb);
  endfunction
  A_WDATA_ACTIVE_NO_X: assert property (@(posedge clk) disable iff (!rst_n) wvalid |-> active_lanes_known())
    else $error("[DMA_A_WDATA_X] X/Z on a write data byte lane with WSTRB = 1");
  always @(posedge clk) if (rst_n && wvalid === 1'b1 && $isunknown(wdata)) n_inactive_x++;
endinterface : dma_sys_if

`endif
