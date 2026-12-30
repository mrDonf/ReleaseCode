//------------------------------------------------------------------------------
// i2c_tb_cov : functional coverage at the ports (11.1). Hand-written bins that work in every
//   simulator; Questa also gets covergroups for the crosses of CG1, CG4, CG6 and CG9.
//   Bins that cannot occur in the present configuration are left out of the total.
//------------------------------------------------------------------------------
`timescale 1ns/1ps
module i2c_tb_cov
  import i2c_tb_pkg::*;
#(parameter int FIFO_DEPTH = 16, parameter int TFIFO_DEPTH = 16, parameter bit SMBUS_EN = 1,
  parameter bit ARP_EN = 1, parameter bit ASYNC_CLK = 1, parameter int DMA_CH = 2,
  parameter int SAFETY_LVL = 0) (
  input logic        PCLK, PRESETn, PSEL, PENABLE, PWRITE,
  input logic [11:0] PADDR,
  input logic [31:0] PWDATA,
  input logic [3:0]  PSTRB,
  input logic [31:0] PRDATA,
  input logic        PREADY, PSLVERR,
  input logic [31:0] status_intr_stat_o,
  input logic        status_ctrl_active_o, status_tgt_active_o, hs_mode_o, wakeup_o,
  input logic [1:0]  dma_req, input logic [3:0] dma_rtype,
  input logic [1:0]  dma_ack, input logic [3:0] dma_atype,
  input logic [1:0]  dma_end_req,
  input logic [1:0]  status_dma_sel_o, status_dma1_sel_o,
  input bit          last_rw,
  input int          ext_mode,
  input real         tp
);
  wire        acc  = PRESETn & PSEL & PENABLE & (PREADY === 1'b1);
  wire        aw   = acc & PWRITE & (PSLVERR === 1'b0);
  wire        ar   = acc & ~PWRITE & (PSLVERR === 1'b0);
  wire [11:0] wa   = {PADDR[11:2], 2'b00};

  // one bit per bin
  bit [255:0] c_wr, c_rd;               // registers written, read (offset / 4)
  bit [31:0]  c_intr;                   // sources of INTR_STAT
  bit [13:0]  c_cstat;                  // termination causes (CG2)
  bit [19:0]  c_mode;                   // {role, R/W, mode}: CG1 without the address width
  bit [19:0]  c_lvl;                    // {FIFO, level class}: CG6
  bit [31:0]  c_dma;                    // {SEL, req_type, ack_type class}
  bit [15:0]  c_cmd;                    // kinds of commands: CG9
  bit [6:0]   c_ratio;                  // clock ratio: CG3
  bit [31:0]  c_inj;                    // SF_INJ.ID: CG8
  bit [1:0]   c_dend;                   // end handshake of each channel
  bit         c_wake;
  bit [4:0]   c_arp;                    // ARP_STAT events

  int  ctl_mode;                        // speed set in the timing registers
  bit  ufm;
  logic [1:0] ack_q;

  function automatic int lvl_class(input int l, input int depth);
    if (l == 0) return 0;
    if (l == 1) return 1;
    if (l == depth) return 4;
    if (l == depth - 1) return 3;
    return 2;
  endfunction

  function automatic int cmd_kind(input logic [31:0] c);
    if ((c & K_QUICK) != 0) return 0;
    if ((c & K_START) != 0) return (c & K_STOP) != 0 ? 1 : c[0] ? 2 : 3;
    if ((c & K_BLK) != 0)   return (c & K_READ) != 0 ? ((c & K_PEC) != 0 ? 4 : 5) : ((c & K_PEC) != 0 ? 6 : 7);
    if ((c & K_CNT) != 0)   return (c & K_READ) != 0 ? ((c & K_PEC) != 0 ? 8 : 9) : 10;
    if ((c & K_PEC) != 0)   return (c & K_READ) != 0 ? 11 : 12;
    if ((c & K_NAKOK) != 0) return 13;
    return (c & K_READ) != 0 ? 14 : 15;
  endfunction

  always @(posedge PCLK) begin
    ack_q <= dma_ack;
    if (!PRESETn) begin ufm <= 0; ctl_mode <= SM; end      // reset values of UFMCFG and TIM_SCL
    if (PRESETn) begin
      c_intr <= c_intr | status_intr_stat_o;
      if (wakeup_o === 1'b1) c_wake <= 1;
      if (aw) c_wr[wa[9:2]] <= 1;
      if (ar) c_rd[wa[9:2]] <= 1;
      if (aw && wa == A_CMD) c_cmd[cmd_kind(PWDATA)] <= 1;
      if (aw && wa == A_UFMCFG) ufm <= PWDATA[0];
      if (aw && wa == A_TIM_SCL && PSTRB == 4'hF)
        ctl_mode <= PWDATA[15:0] >= 400 ? SM : PWDATA[15:0] >= 100 ? FM : PWDATA[15:0] >= 40 ? FMP : FST;
      if (aw && wa == A_SF_INJ && PWDATA[31]) c_inj[PWDATA[4:0]] <= 1;
      if (ar && wa == A_CSTAT) c_cstat <= c_cstat | PRDATA[13:0];
      if (ar && wa == A_ARP_STAT) c_arp <= c_arp | PRDATA[12:8];
      if (ar && wa == A_FIFO_STAT) begin
        c_lvl[     lvl_class(int'(PRDATA[5:0]),   FIFO_DEPTH)]  <= 1;
        c_lvl[5  + lvl_class(int'(PRDATA[13:8]),  FIFO_DEPTH)]  <= 1;
        c_lvl[10 + lvl_class(int'(PRDATA[21:16]), TFIFO_DEPTH)] <= 1;
        c_lvl[15 + lvl_class(int'(PRDATA[29:24]), TFIFO_DEPTH)] <= 1;
      end
      // FST is no mode of the standard and is not counted
      if (status_ctrl_active_o === 1'b1 && (ufm || hs_mode_o === 1'b1 || ctl_mode != FST))
        c_mode[     5 * int'(last_rw) + (ufm ? UFM : hs_mode_o === 1'b1 ? HSM : ctl_mode)] <= 1;
      if (status_tgt_active_o === 1'b1 && (hs_mode_o === 1'b1 || ext_mode != FST))
        c_mode[10 + 5 * int'(last_rw) + (hs_mode_o === 1'b1 ? HSM : ext_mode)] <= 1;
      if (dma_ack[0] && !ack_q[0]) c_dma[{status_dma_sel_o,  dma_rtype[1:0], dma_atype[0]}] <= 1;
      if (dma_ack[1] && !ack_q[1]) c_dma[{status_dma1_sel_o, dma_rtype[3:2], dma_atype[2]}] <= 1;
      c_dend <= c_dend | dma_end_req;
      if (status_ctrl_active_o === 1'b1)
        c_ratio[tp < 3.0 ? 0 : tp < 6.0 ? 1 : tp < 9.0 ? 2 : tp < 12.0 ? 3 : tp < 40.0 ? 4 : tp < 100.0 ? 5 : 6] <= 1;
    end
  end

  int tot_hit = 0, tot_all = 0;
  function automatic void grp(input string nm, input bit [255:0] hit, input bit [255:0] goal, input bit holes);
    int h, g;
    h = 0; g = 0;
    for (int i = 0; i < 256; i++) if (goal[i]) begin
      g++;
      if (hit[i]) h++;
      else if (holes) $display("    not covered: %s, bin %0d", nm, i);
    end
    tot_hit += h; tot_all += g;
    if (g > 0) $display("  %-44s %3d / %3d", nm, h, g);
  endfunction

  function automatic void report(input bit holes);
    bit [255:0] g, w;
    logic [11:0] a;
    logic [31:0] ig;
    $display("--------------------------------------------------------------");
    $display("functional coverage (ports; see docs/verification_plan.md, 7)");
    g = '0; w = '0;
    for (int i = 0; i < 80; i++) begin
      a = 12'(i * 4);
      if (a inside {12'h0E8, 12'h0EC, 12'h0F0, 12'h0F4} || (a >= 12'h100 && SAFETY_LVL == 0)) continue;
      if (!(a inside {A_INTR_TEST, A_CMD, A_TTXDATA})) g[i] = 1;
      if (!(a inside {A_STATUS, A_FIFO_STAT, A_CRXDATA, A_TRXDATA, A_TSTAT, A_CXFER, A_TXFER, A_PARAM,
                      A_VERSION, A_PEC_STAT, A_SF_CAP, A_SF_FFI})) w[i] = 1;
    end
    grp("registers read", c_rd, g, holes);
    grp("registers written", c_wr, w, holes);
    ig = '1;
    if (!SMBUS_EN)   ig = ig & 32'hC2FF_FFFF;
    if (!ARP_EN)     ig = ig & ~I_ARP;
    if (!ASYNC_CLK)  ig = ig & ~I_CLK_LOST;
    if (DMA_CH == 0) ig = ig & ~I_DMA_DONE;
    grp("interrupt sources", 256'(c_intr), 256'(ig), holes);
    grp("CG2 termination causes (CSTAT)", 256'(c_cstat), SMBUS_EN ? 256'h3FFF : 256'h387F, holes);
    // UFm has no read direction: bins 9 (controller) and 19 (target) do not exist
    grp("CG1 role x direction x mode", 256'(c_mode), 256'(20'h7FDFF), holes);
    grp("CG3 clock ratio", 256'(c_ratio), ASYNC_CLK ? 256'h7F : 256'h0, holes);
    grp("CG6 FIFO level classes", 256'(c_lvl), 256'(20'hFFFFF), holes);
    grp("CG6 DMA: SEL x request x acknowledge", 256'(c_dma), DMA_CH == 0 ? 256'h0 : 256'h5555_0707, holes);
    grp("CG6 DMA end handshake", 256'(c_dend), 256'((1 << DMA_CH) - 1), holes);
    grp("CG9 kinds of commands", 256'(c_cmd), 256'hFFFF, holes);
    grp("ARP events", 256'(c_arp), ARP_EN ? 256'h1F : 256'h0, holes);
    grp("wake-up", 256'(c_wake), 256'h1, holes);
    grp("CG8 injected faults (SF_INJ.ID)", 256'(c_inj),
        SAFETY_LVL == 0 ? 256'h0 : 256'(32'h0102_07EF | (ASYNC_CLK ? 32'h2_1810 : 0) | (DMA_CH > 0 ? 32'h2000 : 0) |
        (SAFETY_LVL == 2 ? 32'h1_4000 | (ASYNC_CLK ? 32'h8000 : 0) : 0)) & ~(ASYNC_CLK ? 256'h0 : 256'h2_0000), holes);
    $display("  %-44s %3d / %3d", "total", tot_hit, tot_all);
  endfunction

`ifndef VERILATOR
  // ---- Questa: covergroups with crosses, stored in the UCDB ----
  int  m_c, m_t;
  assign m_c = ufm ? UFM : hs_mode_o === 1'b1 ? HSM : ctl_mode;
  assign m_t = hs_mode_o === 1'b1 ? HSM : ext_mode;

  covergroup cg1_ctrl @(posedge PCLK iff status_ctrl_active_o === 1'b1);
    mode: coverpoint m_c { bins sm = {SM}; bins fm = {FM}; bins fmp = {FMP}; bins hs = {HSM}; bins ufm = {UFM}; }
    dir:  coverpoint last_rw;
    tgt:  coverpoint status_tgt_active_o { bins no = {0}; }
    mode_dir: cross mode, dir { ignore_bins ufm_rd = binsof(mode.ufm) && binsof(dir) intersect {1}; }
  endgroup
  covergroup cg1_tgt @(posedge PCLK iff status_tgt_active_o === 1'b1);
    mode: coverpoint m_t { bins sm = {SM}; bins fm = {FM}; bins fmp = {FMP}; bins hs = {HSM}; bins ufm = {UFM}; }
    dir:  coverpoint last_rw;
    mode_dir: cross mode, dir { ignore_bins ufm_rd = binsof(mode.ufm) && binsof(dir) intersect {1}; }
  endgroup
  covergroup cg6_dma @(posedge PCLK iff (dma_ack[0] && !ack_q[0]));
    sel:  coverpoint status_dma_sel_o;
    rq:   coverpoint dma_rtype[1:0];
    ak:   coverpoint dma_atype[1:0] { bins okay = {0}; bins deny = {1}; bins last = {2}; }
    x:    cross sel, rq { ignore_bins tx_last = binsof(sel) intersect {0, 2} && binsof(rq) intersect {1, 3}; }
  endgroup
  covergroup cg9_cmd @(posedge PCLK iff (aw && wa == A_CMD));
    kind: coverpoint cmd_kind(PWDATA) { bins k[] = {[0:15]}; }
    pec:  coverpoint PWDATA[13];
    blk:  coverpoint PWDATA[15];
    pec_blk: cross pec, blk;
  endgroup
  covergroup cg4_cfg @(posedge PRESETn);
    smb: coverpoint SMBUS_EN;
    asy: coverpoint ASYNC_CLK;
    dma: coverpoint DMA_CH     { bins n[] = {0, 1, 2}; }
    sfl: coverpoint SAFETY_LVL { bins n[] = {0, 1, 2}; }
  endgroup
  cg1_ctrl u_cg1_ctrl = new;
  cg1_tgt  u_cg1_tgt  = new;
  cg6_dma  u_cg6_dma  = new;
  cg9_cmd  u_cg9_cmd  = new;
  cg4_cfg  u_cg4_cfg  = new;
`endif
endmodule
