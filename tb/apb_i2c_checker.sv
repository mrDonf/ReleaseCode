//------------------------------------------------------------------------------
// apb_i2c_checker : port-level assertions, active in every test.
//   Every failure increments n_fail, which the testbench adds to its error count.
//------------------------------------------------------------------------------
`timescale 1ns/1ps

// One DMA channel: request handshake (4.9.3, R8) and end handshake (4.9.6)
module dma_ch_checker #(parameter bit PRESENT = 1, parameter int CH = 0) (
  input logic PCLK, PRESETn,
  input logic req, input logic [1:0] req_type, input logic ack,
  input logic clr,                      // DMA_CTRL.CLR is written in this cycle
  input logic end_req, input logic end_ack
);
  int unsigned n_fail = 0;

  logic ack_q, end_req_q;
  always_ff @(posedge PCLK or negedge PRESETn)
    if (!PRESETn) begin ack_q <= 1'b0; end_req_q <= 1'b0; end
    else          begin ack_q <= ack;  end_req_q <= end_req; end

  a_req_hold: assert property (@(posedge PCLK) disable iff (!PRESETn)
      req && !ack && !clr |=> req && $stable(req_type))
    else begin n_fail++; $error("R8 ch%0d: request withdrawn or its type changed before ack", CH); end
  a_req_drop: assert property (@(posedge PCLK) disable iff (!PRESETn)
      req && ack |=> !req)
    else begin n_fail++; $error("4.9.3 ch%0d: req still 1 one cycle after ack was sampled", CH); end
  a_req_clr:  assert property (@(posedge PCLK) disable iff (!PRESETn)
      req && !ack && clr |=> !req)
    else begin n_fail++; $error("R8/4.9.7 ch%0d: req still 1 in the cycle after a CLR write", CH); end
  a_no_early: assert property (@(posedge PCLK) disable iff (!PRESETn)
      !req && ack |=> !req)
    else begin n_fail++; $error("R8 ch%0d: new request while ack is still 1", CH); end
  a_gap:      assert property (@(posedge PCLK) disable iff (!PRESETn)
      !req && !ack && ack_q |=> !req)
    else begin n_fail++; $error("4.9.3 rule 4 ch%0d: request too early after ack = 0", CH); end
  if (PRESENT) begin : g_end
    a_end_ack: assert property (@(posedge PCLK) disable iff (!PRESETn)
      end_ack === end_req_q)
      else begin n_fail++; $error("4.9.6 ch%0d: end_ack = %b, expected end_req delayed by 1 cycle = %b", CH, end_ack, end_req_q); end
  end else begin : g_absent
    a_absent: assert property (@(posedge PCLK) disable iff (!PRESETn)
      !req && req_type == 2'b00 && !end_ack)
      else begin n_fail++; $error("2.4 ch%0d: output of an absent DMA channel is not 0", CH); end
  end
endmodule

module apb_i2c_checker
  import i2c_tb_pkg::*;
#(parameter bit ASYNC_CLK = 1, parameter int DMA_CH = 2) (
  input logic        PCLK, PRESETn, I2C_CLK, I2C_RSTn,
  input logic        PSEL, PENABLE, PWRITE,
  input logic [11:0] PADDR,
  input logic [31:0] PWDATA,
  input logic [3:0]  PSTRB,
  input logic [31:0] PRDATA,
  input logic        PREADY, PSLVERR,
  input logic        scl_oe_o, sda_oe_o, scl_cs_en_o, hs_mode_o,
  input logic        irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o, wakeup_o,
  input logic [31:0] status_intr_stat_o,
  input logic [1:0]  dma_req, input logic [3:0] dma_req_type,
  input logic [1:0]  dma_ack, dma_end_req, dma_end_ack
);
  int unsigned n_fail_own = 0;
  function automatic int unsigned n_fail();
    return n_fail_own + u_dma0.n_fail + u_dma1.n_fail;
  endfunction

  wire i2c_ck = ASYNC_CLK ? I2C_CLK  : PCLK;
  wire i2c_rn = ASYNC_CLK ? I2C_RSTn : PRESETn;
  wire apb_wr = PSEL & PENABLE & PWRITE & PREADY & ~PSLVERR;

  // ---- APB (3.6, 3.7) ----
  a_rd_nowait: assert property (@(posedge PCLK) disable iff (!PRESETn)
      PSEL && PENABLE && !PWRITE |-> PREADY)
    else begin n_fail_own++; $error("R24: wait state on an APB read of 0x%03h", PADDR); end
  a_slverr_wait: assert property (@(posedge PCLK) disable iff (!PRESETn)
      PSEL && PENABLE && !PREADY |-> !PSLVERR)
    else begin n_fail_own++; $error("3.7: PSLVERR = 1 during a wait state"); end
  if (!ASYNC_CLK) begin : g_sync
    a_wr_nowait: assert property (@(posedge PCLK) disable iff (!PRESETn) PREADY)
      else begin n_fail_own++; $error("3.1: PREADY must be constant 1 with ASYNC_CLK = 0"); end
  end

  // ---- no unknown value on an output after reset ----
  a_no_x_p: assert property (@(posedge PCLK) disable iff (!PRESETn)
      !$isunknown({PREADY, irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o, status_intr_stat_o,
                   dma_req, dma_req_type, dma_end_ack}))
    else begin n_fail_own++; $error("X/Z on a PCLK domain output"); end
  a_no_x_rd: assert property (@(posedge PCLK) disable iff (!PRESETn)
      PSEL && PENABLE && PREADY |-> !$isunknown(PSLVERR) && (PWRITE || !$isunknown(PRDATA)))
    else begin n_fail_own++; $error("X/Z on PRDATA/PSLVERR, address 0x%03h", PADDR); end
  a_no_x_i: assert property (@(posedge i2c_ck) disable iff (!i2c_rn)
      !$isunknown({scl_oe_o, sda_oe_o, scl_cs_en_o, hs_mode_o, wakeup_o}))
    else begin n_fail_own++; $error("X/Z on an I2C domain output"); end

  // ---- SCL current source (3.2, R3) ----
  a_cs_oe: assert property (@(posedge i2c_ck) disable iff (!i2c_rn) !(scl_cs_en_o && scl_oe_o))
    else begin n_fail_own++; $error("R3: scl_cs_en_o and scl_oe_o are both 1"); end
  a_cs_hs: assert property (@(posedge i2c_ck) disable iff (!i2c_rn) scl_cs_en_o |-> hs_mode_o)
    else begin n_fail_own++; $error("R3: scl_cs_en_o = 1 outside Hs-mode"); end

  // ---- interrupt lines (4.8.1) ----
  // irq_* and status_intr_stat_o are both INTR_STAT delayed by one flop, so in any cycle
  // irq_* = |(status_intr_stat_o & INTR_EN of the previous cycle). The group of DMA_DONE
  // depends on the channel (tested by the DMA tests), so it is left out here.
  logic [31:0] en_q, en_qq;
  always_ff @(posedge PCLK or negedge PRESETn)
    if (!PRESETn) begin
      en_q <= '0; en_qq <= '0;
    end else begin
      en_qq <= en_q;
      if (apb_wr && {PADDR[11:2], 2'b00} == A_INTR_EN)
        for (int b = 0; b < 4; b++) if (PSTRB[b]) en_q[8*b +: 8] <= PWDATA[8*b +: 8];
    end
  wire [31:0] pend   = status_intr_stat_o & en_qq;
  wire        no_dma = ~pend[21];

  a_irq: assert property (@(posedge PCLK) disable iff (!PRESETn) irq_o == |pend)
    else begin n_fail_own++; $error("4.8.1: irq_o = %b, pending = 0x%08h", irq_o, pend); end
  a_irq_ctrl: assert property (@(posedge PCLK) disable iff (!PRESETn)
      no_dma |-> irq_ctrl_o == |(pend & GRP_CTRL))
    else begin n_fail_own++; $error("4.8.1: irq_ctrl_o = %b, pending = 0x%08h", irq_ctrl_o, pend); end
  a_irq_tgt: assert property (@(posedge PCLK) disable iff (!PRESETn)
      no_dma |-> irq_tgt_o == |(pend & GRP_TGT))
    else begin n_fail_own++; $error("4.8.1: irq_tgt_o = %b, pending = 0x%08h", irq_tgt_o, pend); end
  a_irq_err: assert property (@(posedge PCLK) disable iff (!PRESETn)
      irq_err_o == |(pend & GRP_ERR))
    else begin n_fail_own++; $error("4.8.1: irq_err_o = %b, pending = 0x%08h", irq_err_o, pend); end

  // ---- DMA channels ----
  wire clr_w = apb_wr & PSTRB[0] & PWDATA[3];
  dma_ch_checker #(.PRESENT(DMA_CH >= 1), .CH(0)) u_dma0 (
    .PCLK, .PRESETn, .req(dma_req[0]), .req_type(dma_req_type[1:0]), .ack(dma_ack[0]),
    .clr(clr_w && {PADDR[11:2], 2'b00} == A_DMA_CTRL),
    .end_req(dma_end_req[0]), .end_ack(dma_end_ack[0]));
  dma_ch_checker #(.PRESENT(DMA_CH >= 2), .CH(1)) u_dma1 (
    .PCLK, .PRESETn, .req(dma_req[1]), .req_type(dma_req_type[3:2]), .ack(dma_ack[1]),
    .clr(clr_w && {PADDR[11:2], 2'b00} == A_DMA1_CTRL),
    .end_req(dma_end_req[1]), .end_ack(dma_end_ack[1]));

endmodule
