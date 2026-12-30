//------------------------------------------------------------------------------
// apb_i2c_checker : port-level assertions, active in every test.
//   Every failure increments n_fail, which the testbench adds to its error count. The counters
//   use += 1: Verilator 5.020 stops with an internal error on ++ in the else part of an assertion.
//   $display and not $error: $error ends the simulation in Verilator.
//------------------------------------------------------------------------------
`timescale 1ns/1ps

// One DMA channel: request handshake (4.9.3, R8) and end handshake (4.9.6)
module dma_ch_checker
  import i2c_tb_pkg::*;
#(parameter bit PRESENT = 1, parameter int CH = 0) (
  input logic PCLK, PRESETn, on,
  input logic req, input logic [1:0] req_type, input logic ack,
  input logic clr,                      // DMA_CTRL.CLR is written in this cycle
  input logic end_req, input logic end_ack,
  input logic pe_exp                    // the test makes this cycle a parity error: it counts as no end_req (12.6.11)
);
  int unsigned n_fail = 0;

  logic ack_q, end_req_q;
  always_ff @(posedge PCLK or negedge PRESETn)
    if (!PRESETn) begin ack_q <= 1'b0; end_req_q <= 1'b0; end
    else          begin ack_q <= ack;  end_req_q <= end_req & ~pe_exp; end

  a_req_hold: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      req && !ack && !clr |=> req && $stable(req_type))
    else begin n_fail += 1; if (n_fail <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R8 ch%0d: request withdrawn or its type changed before ack", $time, CH); end
  a_req_drop: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      req && ack |=> !req)
    else begin n_fail += 1; if (n_fail <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 4.9.3 ch%0d: req still 1 one cycle after ack was sampled", $time, CH); end
  a_req_clr:  assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      req && !ack && clr |=> !req)
    else begin n_fail += 1; if (n_fail <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R8/4.9.7 ch%0d: req still 1 in the cycle after a CLR write", $time, CH); end
  a_no_early: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      !req && ack |=> !req)
    else begin n_fail += 1; if (n_fail <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R8 ch%0d: new request while ack is still 1", $time, CH); end
  a_gap:      assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      !req && !ack && ack_q |=> !req)
    else begin n_fail += 1; if (n_fail <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 4.9.3 rule 4 ch%0d: request too early after ack = 0", $time, CH); end
  if (PRESENT) begin : g_end
    a_end_ack: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      end_ack === end_req_q)
      else begin n_fail += 1; if (n_fail <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 4.9.6 ch%0d: end_ack = %b, expected end_req delayed by 1 cycle = %b", $time, CH, end_ack, end_req_q); end
  end else begin : g_absent
    a_absent: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      !req && req_type == 2'b00 && !end_ack)
      else begin n_fail += 1; if (n_fail <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 2.4 ch%0d: output of an absent DMA channel is not 0", $time, CH); end
  end
endmodule

module apb_i2c_checker
  import i2c_tb_pkg::*;
#(parameter bit ASYNC_CLK = 1, parameter int DMA_CH = 2, parameter int SAFETY_LVL = 0) (
  input logic        chk_on,             // 0: no IP to check
  input logic        PCLK, PRESETn, I2C_CLK, I2C_RSTn,
  input logic        PSEL, PENABLE, PWRITE,
  input logic [11:0] PADDR,
  input logic [31:0] PWDATA,
  input logic [3:0]  PSTRB,
  input logic [31:0] PRDATA,
  input logic        PREADY, PSLVERR,
  input logic [3:0]  PRDATACHK,
  input logic        PREADYCHK, PSLVERRCHK,
  input logic        scl, sda,
  input logic        scl_oe_o, sda_oe_o, scl_cs_en_o, hs_mode_o, ufm_pp_en_o, smbalert_oe_o,
  input logic        irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o, wakeup_o,
  input logic [31:0] status_intr_stat_o,
  input logic        status_ctrl_active_o, status_ctrl_wait_o,
  input logic [1:0]  dma_req, input logic [3:0] dma_rtype,
  input logic [1:0]  dma_ack, dma_end_req, dma_end_ack, dma_pe_exp,
  input logic [1:0]  sf_fault_p_o, sf_fault_i_o,
  input logic        sf_safe_o, sf_ce_o, sf_irq_o, dma_chk_o, dma1_chk_o,
  input logic [4:0]  irq_chk_o
);
  wire on = chk_on;
  int unsigned n_fail_own = 0;
  function automatic int unsigned n_fail();
    return n_fail_own + u_dma0.n_fail + u_dma1.n_fail;
  endfunction

  wire i2c_ck = ASYNC_CLK ? I2C_CLK  : PCLK;
  wire i2c_rn = ASYNC_CLK ? I2C_RSTn : PRESETn;
  wire apb_wr = PSEL & PENABLE & PWRITE & PREADY & ~PSLVERR;

  // ---- APB (3.6, 3.7) ----
  a_rd_nowait: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      PSEL && PENABLE && !PWRITE |-> PREADY)
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R24: wait state on an APB read of 0x%03h", $time, PADDR); end
  a_slverr_wait: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      PSEL && PENABLE && !PREADY |-> !PSLVERR)
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 3.7: PSLVERR = 1 during a wait state", $time); end
  if (!ASYNC_CLK) begin : g_sync
    a_wr_nowait: assert property (@(posedge PCLK) disable iff (!PRESETn || !on) PREADY)
      else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 3.1: PREADY must be constant 1 with ASYNC_CLK = 0", $time); end
  end

  // ---- no unknown value on an output after reset ----
  a_no_x_p: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      !$isunknown({PREADY, irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o, status_intr_stat_o,
                   dma_req, dma_rtype, dma_end_ack}))
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion X/Z on a PCLK domain output", $time); end
  a_no_x_rd: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      PSEL && PENABLE && PREADY |-> !$isunknown(PSLVERR) && (PWRITE || !$isunknown(PRDATA)))
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion X/Z on PRDATA/PSLVERR, address 0x%03h", $time, PADDR); end
  a_no_x_i: assert property (@(posedge i2c_ck) disable iff (!i2c_rn || !on)
      !$isunknown({scl_oe_o, sda_oe_o, scl_cs_en_o, hs_mode_o, ufm_pp_en_o, smbalert_oe_o, wakeup_o}))
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion X/Z on an I2C domain output", $time); end

  // ---- SCL current source (3.2, R3) ----
  a_cs_oe: assert property (@(posedge i2c_ck) disable iff (!i2c_rn || !on) !(scl_cs_en_o && scl_oe_o))
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R3: scl_cs_en_o and scl_oe_o are both 1", $time); end
  a_cs_hs: assert property (@(posedge i2c_ck) disable iff (!i2c_rn || !on) scl_cs_en_o |-> hs_mode_o)
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R3: scl_cs_en_o = 1 outside Hs-mode", $time); end

  a_cs_pp: assert property (@(posedge i2c_ck) disable iff (!i2c_rn || !on) !(scl_cs_en_o && ufm_pp_en_o))
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 3.2: scl_cs_en_o and ufm_pp_en_o are both 1", $time); end

  // ---- shadow of the registers that the assertions need ----
  wire [11:0] wa = {PADDR[11:2], 2'b00};
  logic        s_en, s_tgt, s_ufm, s_smbus, s_aloe, s_req, s_ie, s_ie_q, s_ovrd;
  logic [15:0] s_lim;
  always_ff @(posedge PCLK or negedge PRESETn)
    if (!PRESETn) begin
      s_en <= 0; s_tgt <= 0; s_ufm <= 0; s_smbus <= 0; s_aloe <= 0; s_req <= 0; s_ie <= 0; s_ie_q <= 0;
      s_ovrd <= 0; s_lim <= 16'h0100;
    end else begin
      s_ie_q <= s_ie;
      if (apb_wr) begin
        if (wa == A_CTRL && PSTRB[0])     begin s_en <= PWDATA[0]; s_tgt <= PWDATA[2]; end
        if (wa == A_CTRL && PSTRB[3] && PWDATA[31]) begin s_en <= 0; s_tgt <= 0; s_req <= 0; end
        if (wa == A_UFMCFG && PSTRB[0])   s_ufm <= PWDATA[0] | s_ufm;     // locked while EN = 1: keep 1
        if (wa == A_SMB_CTRL && PSTRB[0]) begin s_smbus <= PWDATA[0]; s_aloe <= PWDATA[7]; end
        if (wa == A_SMB_ALERT && PSTRB[0]) s_req <= PWDATA[0];
        if (wa == A_SMB_APIN && PSTRB[1]) s_ie <= PWDATA[8];
        if (wa == A_BUSMON && PSTRB[1])   s_ovrd <= PWDATA[10];
        if (wa == A_CLKMON && PSTRB[0])   s_lim[7:0]  <= PWDATA[7:0];
        if (wa == A_CLKMON && PSTRB[1])   s_lim[15:8] <= PWDATA[15:8];
      end
    end

  // ---- R19: limit of the wait states of a write ----
  int unsigned n_wait;
  always_ff @(posedge PCLK or negedge PRESETn)
    if (!PRESETn) n_wait <= 0;
    else n_wait <= (PSEL && PENABLE && !PREADY) ? n_wait + 1 : 0;
  a_wait_lim: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      n_wait <= 16 * 32'(s_lim) + 2)
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R19: %0d wait states", $time, n_wait); end

  // ---- R38, R39 ----
  a_pp: assert property (@(posedge i2c_ck) disable iff (!i2c_rn || !on) ufm_pp_en_o |-> s_ufm)
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R38: ufm_pp_en_o = 1 with UFM_EN = 0", $time); end
  int unsigned n_noal;                  // PCLK cycles since a condition of R39 was lost
  // al_on itself is looked at as well: with a slow PCLK the pin follows the write before n_noal has been cleared
  wire al_on = s_en && s_tgt && s_smbus && s_aloe && s_req;
  always_ff @(posedge PCLK or negedge PRESETn)
    if (!PRESETn) n_noal <= 100;
    else if (al_on) n_noal <= 0;
    else if (n_noal < 100) n_noal <= n_noal + 1;
  a_alert: assert property (@(posedge PCLK) disable iff (!PRESETn || !on) smbalert_oe_o |-> al_on || n_noal < 100)
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R39: smbalert_oe_o = 1 although a condition is 0", $time); end

  // ---- R40: SDA is pulled with SCL high (START, Sr) only when SDA was high ----
  // Looked at 1 ns later: the IP itself changes SDA at the same time, in an order that differs
  // between the simulators
  realtime t_sda = 0, t_oe = 0;
  always @(posedge sda or negedge sda) t_sda = $realtime;   // edges: Verilator does not run @(sda) here
  always @(posedge sda_oe_o) begin
    t_oe = $realtime;
    #1;
    if (on && I2C_RSTn && !s_ovrd && scl === 1'b1 && sda === 1'b0 && t_oe - t_sda > 200.0) begin
      n_fail_own += 1;
      $display("[%0t]   ERROR: assertion R40: START generated although SDA was already low", $time);
    end
  end

  // ---- 4.4.3, R41: a START command is either waiting or running ----
  a_wait_act: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      !$isunknown({status_ctrl_wait_o, status_ctrl_active_o}))
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion X on status_ctrl_wait_o or status_ctrl_active_o", $time); end

  // ---- check outputs and fault codes (3.1.1, 3.11, R34) ----
  if (SAFETY_LVL > 0) begin : g_sf
    a_rdy_chk: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
        PREADYCHK == ~PREADY && PSLVERRCHK == ~PSLVERR)
      else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 3.1.1: parity of PREADY or PSLVERR", $time); end
    a_rd_chk: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
        PSEL && PENABLE && PREADY && !PWRITE |->
        PRDATACHK == {~^PRDATA[31:24], ~^PRDATA[23:16], ~^PRDATA[15:8], ~^PRDATA[7:0]})
      else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 3.1.1: parity of PRDATA", $time); end
    a_irq_chk: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
        irq_chk_o == ~{sf_irq_o, irq_err_o, irq_tgt_o, irq_ctrl_o, irq_o})
      else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 3.11: irq_chk_o", $time); end
    a_dma_chk: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
        dma_chk_o == ~^{dma_req[0], dma_rtype[1:0], dma_end_ack[0]} &&
        dma1_chk_o == ~^{dma_req[1], dma_rtype[3:2], dma_end_ack[1]})
      else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 3.11: dma_chk_o", $time); end
    a_code_p: assert property (@(posedge PCLK) disable iff (!on) sf_fault_p_o == 2'b01 || sf_fault_p_o == 2'b10)
      else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R34: sf_fault_p_o = %b", $time, sf_fault_p_o); end
    a_code_i: assert property (@(posedge i2c_ck) disable iff (!on) sf_fault_i_o == 2'b01 || sf_fault_i_o == 2'b10)
      else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R34: sf_fault_i_o = %b", $time, sf_fault_i_o); end
    a_safe: assert property (@(posedge i2c_ck) disable iff (!i2c_rn || !on)
        sf_safe_o |-> !scl_oe_o && !sda_oe_o && !scl_cs_en_o && !ufm_pp_en_o && !smbalert_oe_o)
      else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion R33: a pad output is 1 in the safe state", $time); end
  end else begin : g_nosf
    a_sf0: assert property (@(posedge PCLK) disable iff (!on)
        {sf_fault_p_o, sf_fault_i_o, sf_safe_o, sf_ce_o, sf_irq_o, irq_chk_o, dma_chk_o, dma1_chk_o,
         PRDATACHK, PREADYCHK, PSLVERRCHK} == 20'b0)
      else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 2.4: a safety output is not 0 with SAFETY_LVL = 0", $time); end
  end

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

  // SMB_APIN.ALERT & IE is a further source of irq_o and irq_ctrl_o (4.26); it is not visible at a
  // port, so an extra 1 is accepted while IE = 1 and checked by the SMBALERT# test.
  wire        extra  = s_ie | s_ie_q;
  a_irq: assert property (@(posedge PCLK) disable iff (!PRESETn || !on) irq_o == |pend || (extra && irq_o))
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 4.8.1: irq_o = %b, pending = 0x%08h", $time, irq_o, pend); end
  a_irq_ctrl: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      no_dma |-> irq_ctrl_o == |(pend & GRP_CTRL) || (extra && irq_ctrl_o))
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 4.8.1: irq_ctrl_o = %b, pending = 0x%08h", $time, irq_ctrl_o, pend); end
  a_irq_tgt: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      no_dma |-> irq_tgt_o == |(pend & GRP_TGT))
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 4.8.1: irq_tgt_o = %b, pending = 0x%08h", $time, irq_tgt_o, pend); end
  a_irq_err: assert property (@(posedge PCLK) disable iff (!PRESETn || !on)
      irq_err_o == |(pend & GRP_ERR))
    else begin n_fail_own += 1; if (n_fail_own <= MAX_SVA_PRINT) $display("[%0t]   ERROR: assertion 4.8.1: irq_err_o = %b, pending = 0x%08h", $time, irq_err_o, pend); end

  // ---- DMA channels ----
  wire clr_w = apb_wr & PSTRB[0] & PWDATA[3];
  dma_ch_checker #(.PRESENT(DMA_CH >= 1), .CH(0)) u_dma0 (
    .PCLK, .PRESETn, .on, .req(dma_req[0]), .req_type(dma_rtype[1:0]), .ack(dma_ack[0]),
    .clr(clr_w && {PADDR[11:2], 2'b00} == A_DMA_CTRL),
    .end_req(dma_end_req[0]), .end_ack(dma_end_ack[0]), .pe_exp(dma_pe_exp[0]));
  dma_ch_checker #(.PRESENT(DMA_CH >= 2), .CH(1)) u_dma1 (
    .PCLK, .PRESETn, .on, .req(dma_req[1]), .req_type(dma_rtype[3:2]), .ack(dma_ack[1]),
    .clr(clr_w && {PADDR[11:2], 2'b00} == A_DMA1_CTRL),
    .end_req(dma_end_req[1]), .end_ack(dma_end_ack[1]), .pe_exp(dma_pe_exp[1]));

endmodule
