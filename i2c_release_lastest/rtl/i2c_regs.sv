//------------------------------------------------------------------------------
// i2c_regs : APB decode, CSRs, interrupts, status flops (10, 20.2, 20.3)
//   Configuration registers are a table: writable mask, reset value and lock class per word.
//   Registers that hardware also changes are the "special" words S_*.
//------------------------------------------------------------------------------
module i2c_regs
  import apb_i2c_pkg::*;
#(
  parameter int FIFO_DEPTH = 16, parameter int TFIFO_DEPTH = 16,
  parameter logic [23:0]  DEVID_RST = '0, parameter logic [31:0] VERSION = 32'h0003_0500,
  parameter logic [127:0] UDID_RST = '0,
  parameter bit SMBUS_EN = 1'b1, parameter bit ARP_EN = 1'b1, parameter bit ASYNC = 1'b1,
  parameter int DMA_CH = 2, parameter int SYNC_STAGES = 2, parameter int CG_MODE = 1, parameter int SAFETY_LVL = 0,
  localparam int NW = 80                                   // words decoded: 0x000-0x13C
) (
  input  logic        clk_cfg, clk_sw, rst_n,
  input  logic        l1_cfg, l1_sw, cg_dis,              // enables of the groups (CG_MODE = 0), CLKGATE.CG_DIS
  input  logic        swrst,
  // APB
  input  logic        psel, penable, pwrite,
  input  logic [11:0] paddr,
  input  logic [31:0] pwdata,
  input  logic [3:0]  pstrb,
  input  logic        apb_pe,
  output logic [31:0] prdata,
  output logic        pready, pslverr,
  output logic        apb_wr,                              // accepted write, completing cycle
  output logic [9:0]  wa,
  output logic [31:0] wd,                                  // PWDATA masked by PSTRB
  // clock boundary
  input  logic        cfg_busy, srst_busy, x_stall, clkmon_lost, clk_lost,
  output logic        cfg_acc, srst_go,
  output logic [3:0]  cfg_idx,
  input  logic        alert_hold, alert_sync,              // a write of SMB_ALERT is on its way; it has just been completed
  input  logic        ev_take,
  input  evt_pay_t    ev,                                  // ASYNC = 0: ev.lat is read directly
  input  lvl_t        lvl,
  input  logic [7:0]  tack_data,
  // FIFOs
  input  logic        cmd_full, crx_full, ttx_full, trx_full, crx_empty, trx_empty,
  input  logic [5:0]  cmd_lvl, crx_lvl, ttx_lvl, trx_lvl,
  input  logic [9:0]  crx_rdata,
  input  logic [10:0] trx_rdata,
  input  logic        crx_ue, trx_ue,
  output logic        cmd_push, ttx_push, crx_pop, trx_pop, crx_flush, trx_flush,
  output logic        rd_ue,
  // DMA channels
  input  logic [1:0]  dma_en, dma_busy, dma_req, dma_st_done, dma_st_deny, dma_st_end, dma_done, dma_csr_pe, dma_stat_pe,
  output logic [1:0][5:0] dma_cfg,                         // {SEL, -, END_EN, PFC, -}
  output logic [1:0][5:0] dma_blk,
  // interrupts, status
  output logic [3:0]  irq, irq_n,                          // {err, tgt, ctrl, any}
  output logic [31:0] intr_stat_o,
  output logic [9:0]  status_o,
  output logic        out_chg,
  // configuration
  output cfg_x1_t     x1,
  output logic [15:0][31:0] x2,
  output logic [15:0][3:0]  x2_p,
  output logic [2:0]  ovrd,
  output logic [15:0] clkmon_lim,
  output logic        clkmon_bg, clkmon_clr,
  output logic        cfg_en,
  // safety
  output logic        key_open,
  output logic [31:0] sf_ctrl,
  output logic [15:0] sf_win,
  output logic [25:0] sf_ien,
  output logic [7:0]  sf_thr,
  output logic        sf_lpbk,
  input  logic [25:0] fstat,
  input  logic [13:0] ffi,
  input  logic [7:0]  ce_cnt,
  input  logic [3:0]  sf_stat,
  input  logic [2:0]  sf_test,
  input  logic        inj_go,
  input  logic        inj_cfg,
  input  logic [6:0]  inj_cfg_ix,
  output logic        f_cfg, f_lock,
  output logic [7:0]  f_cfg_ix,
  output logic        cg_dis_o,
  output logic [4:0]  inj_id,
  output logic [7:0]  inj_arg,
  output logic [NW-1:0] par_map
);
  localparam bit SF = (SAFETY_LVL != 0);

  // ==== table of the configuration registers ====
  function automatic logic [31:0] f_mask(input int w);
    case (w)
      'h03: return 32'hFFFF_FFFF;                                                    // INTR_EN
      'h05: return 32'h3F3F_3F3F;                                                    // FIFO_CTRL
      'h0B: return 32'h0000_FF00;                                                    // TADDR, ADDR1
      'h0C: return 32'h0000_FFFF;                                                    // TCFG
      'h0D: return 32'h0000_0007;                                                    // HSCFG
      'h10, 'h11, 'h12, 'h13, 'h14, 'h15, 'h17: return 32'hFFFF_FFFF;                // TIM_*, HS_TIM_*
      'h16: return 32'h0000_FFFF;                                                    // HS_TIM_STO
      'h18, 'h1A: return 32'h0000_FFFF;                                              // FILTER, BUSIDLE
      'h19: return 32'h80FF_FFFF;                                                    // TIMEOUT
      'h1B: return 32'h00FF_FFFF;                                                    // DEVID
      'h1C: return 32'h0000_0700;                                                    // BUSMON
      'h1D: return (DMA_CH >= 1) ? 32'h36 : 32'h0;                                   // DMA_CTRL
      'h1E: return (DMA_CH >= 1) ? 32'h3F : 32'h0;                                   // DMA_BLK
      'h30: return (DMA_CH >= 2) ? 32'h36 : 32'h0;                                   // DMA1_CTRL
      'h31: return (DMA_CH >= 2) ? 32'h3F : 32'h0;                                   // DMA1_BLK
      'h20: return 32'h0000_FFFF;                                                    // TADDR2
      'h21: return 32'h7F7F_7F7F;                                                    // TMASK
      'h22: return 32'h0000_83FF;                                                    // TADDR10
      'h24: return SMBUS_EN ? 32'h00FF_00F7 : 32'h0;                                 // SMB_CTRL
      'h26: return SMBUS_EN ? 32'hFFFF_FFFF : 32'h0;                                 // SMB_TLOW
      'h27: return 32'hFFFF_007F;                                                    // RECOV
      'h29: return ARP_EN ? 32'h0000_7F0F : 32'h0;                                   // ARP_CTRL
      'h2C, 'h2D, 'h2E, 'h2F: return ARP_EN ? 32'hFFFF_FFFF : 32'h0;                 // UDID0-3
      'h33: return 32'h0000_001F;                                                    // WAKE_CTRL
      'h35: return 32'h0000_0001;                                                    // CLKGATE
      'h36: return ASYNC ? 32'h0001_FFFF : 32'h0;                                    // CLKMON
      'h38: return 32'h0000_0001;                                                    // UFMCFG
      'h39: return SMBUS_EN ? 32'h0000_0100 : 32'h0;                                 // SMB_APIN.IE
      'h42: return SF ? 32'h0000_013F : 32'h0;                                       // SF_CTRL
      'h45, 'h46: return SF ? (ASYNC ? 32'h0003_FFFF : 32'h0003_7FFF) : 32'h0;       // SF_FEN, SF_SEN; no LS_I with one clock (20.9)
      'h47: return SF ? 32'h0307_FFFF : 32'h0;                                       // SF_IEN
      'h48: return SF ? 32'h0000_FF00 : 32'h0;                                       // SF_CECNT.THR
      'h49, 'h4A, 'h4B: return SF ? 32'h0000_FFFF : 32'h0;                           // SF_WDG, SF_PAD, SF_CLK
      'h4C: return SF ? 32'hFFFF_FFFF : 32'h0;                                       // SF_CLKLIM
      'h4D: return SF ? 32'h0000_FF1F : 32'h0;                                       // SF_INJ
      'h4E: return SF ? 32'h0000_0002 : 32'h0;                                       // SF_TEST.LPBK
      default: return 32'h0;
    endcase
  endfunction
  function automatic logic [31:0] f_rst(input int w);
    case (w)
      'h0D: return 32'h0000_0001;
      'h10: return 32'h01EA_01F4;
      'h11: return 32'h01D6_0190;
      'h12: return 32'h01D6_0190;
      'h13: return 32'h007D_001E;
      'h14: return 32'h0005_0011;
      'h15: return 32'h0010_0010;
      'h16: return 32'h0000_0010;
      'h17: return 32'h0009_0001;
      'h18: return 32'h0000_0105;
      'h19: return 32'h0035_67E0;
      'h1A: return 32'h0000_157C;
      'h1B: return {8'h0, DEVID_RST};
      'h1C: return 32'h0000_0600;
      'h24: return 32'h00FF_0000;
      'h26: return 32'h0DBB_249F;
      'h27: return 32'h36EF_0000;
      'h2C: return UDID_RST[31:0];
      'h2D: return UDID_RST[63:32];
      'h2E: return UDID_RST[95:64];
      'h2F: return UDID_RST[127:96];
      'h36: return 32'h0001_0100;
      'h45: return 32'h0003_FFFF;
      'h46: return 32'h0003_D0BE;
      'h48: return 32'h0000_0800;
      'h49: return 32'h0000_3568;
      'h4A: return 32'h0000_0C40;
      'h4B: return 32'h0000_0400;
      'h4C: return 32'h0440_03C0;
      default: return 32'h0;
    endcase
  endfunction
  // written only while EN = 0
  function automatic bit f_lock_en(input int w);
    return (w >= 'h10 && w <= 'h18) || (w == 'h1A) || (w >= 'h20 && w <= 'h22) || (w == 'h24) || (w == 'h26) || (w == 'h27)
        || (w == 'h29) || (w >= 'h2C && w <= 'h2F) || (w == 'h38) || (w == 'h45) || (w == 'h46) || (w >= 'h49 && w <= 'h4C)
        || (w == 'h4E);
  endfunction
  function automatic bit f_key_sf(input int w);
    return (w == 'h42) || (w == 'h45) || (w == 'h46) || (w >= 'h48 && w <= 'h4E);
  endfunction
  // covered by SF_CTRL.CFG_LOCK (CLKMON is handled apart)
  function automatic bit f_key_cfg(input int w);
    return (w >= 'h0B && w <= 'h0D) || (w >= 'h10 && w <= 'h1C) || (w >= 'h20 && w <= 'h22) || (w == 'h24) || (w == 'h26)
        || (w == 'h27) || (w == 'h29) || (w >= 'h2C && w <= 'h2F) || (w == 'h35) || (w == 'h38);
  endfunction

  // ==== APB decode ====
  localparam logic [9:0] W_CMD = 10'h007, W_CRX = 10'h008, W_TTX = 10'h009, W_TRX = 10'h00A;
  logic apb_access, apb_ok, apb_rd, addr_mapped, fifo_err, key_err, wr_need_i, wr_ponly, cdc_err, apb_wait;
  logic wr_cmd, wr_ttx, rd_crx, rd_trx;
  logic [31:0] wdat;
  logic [NW-1:0] key_sf_v, key_cfg_v;
  for (genvar w = 0; w < NW; w++) begin : g_key
    assign key_sf_v[w]  = SF & f_key_sf(w);
    assign key_cfg_v[w] = SF & f_key_cfg(w) & (f_mask(w) != 32'h0);
  end
  assign wa          = paddr[11:2] & {10{psel}};           // no toggling behind the decoder without an access
  assign addr_mapped = (wa <= 10'h039) | ((wa >= 10'h03E) & (wa <= 10'h04F));
  assign apb_access  = psel & penable & pready;
  assign wdat        = pwdata & {32{psel & pwrite}};
  assign wd          = wdat & strb_mask(pstrb);
  assign wr_ponly    = (wa inside {10'h002, 10'h003, 10'h004, 10'h005, 10'h00E, 10'h02A, 10'h039, 10'h01D, 10'h01E, 10'h01F,
                                   10'h030, 10'h031, 10'h032, 10'h041, 10'h043, 10'h047, 10'h048});
  assign wr_need_i   = ASYNC & psel & pwrite & (wa != 10'h036) & (srst_busy | ((cfg_busy | x_stall) & ~wr_ponly));
  assign apb_wait    = wr_need_i & ~x_stall;               // a read never waits
  assign cdc_err     = wr_need_i & x_stall;
  assign pready      = ~apb_wait;
  assign key_err     = SF & pwrite & ~key_open & (wa < 10'(NW))
                     & (key_sf_v[wa[6:0]] | (sf_ctrl[8] & (key_cfg_v[wa[6:0]] | (ASYNC & (wa == 10'h036) & (|pstrb[2:0])))));
  assign apb_ok      = apb_access & ~apb_pe & ~key_err & ~cdc_err;
  assign apb_wr      = apb_ok & pwrite;
  assign apb_rd      = apb_ok & ~pwrite;
  assign f_lock      = apb_access & key_err & ~apb_pe;
  assign wr_cmd      = (wa == W_CMD) & (|pstrb);
  assign wr_ttx      = (wa == W_TTX) & (|pstrb);
  assign rd_crx      = (wa == W_CRX);
  assign rd_trx      = (wa == W_TRX);
  assign cmd_push    = apb_wr & wr_cmd;                    // the FIFO itself refuses a push while it is full
  assign ttx_push    = apb_wr & wr_ttx;
  assign crx_pop     = apb_rd & rd_crx;
  assign trx_pop     = apb_rd & rd_trx;
  assign fifo_err    = pwrite ? ((wr_cmd & cmd_full) | (wr_ttx & ttx_full)) : ((rd_crx & crx_empty) | (rd_trx & trx_empty));
  assign rd_ue       = SF & ~pwrite & ((rd_crx & ~crx_empty & crx_ue) | (rd_trx & ~trx_empty & trx_ue));
  assign pslverr     = apb_access & (~addr_mapped | fifo_err | cdc_err | apb_pe | key_err | rd_ue);

  // ==== plain configuration registers ====
  logic [NW-1:0][31:0] cw;
  logic [NW-1:0][3:0]  cwp;                                // stored odd parity of each byte lane
  logic [NW-1:0]       lk;                                 // write ignored at present
  always_comb begin
    lk = '0;
    for (int w = 0; w < NW; w++) if (f_lock_en(w)) lk[w] = cfg_en;
    lk['h1D] = dma_en[0] | dma_busy[0];
    lk['h1E] = lk['h1D];
    lk['h30] = dma_en[1] | dma_busy[1];
    lk['h31] = lk['h30];
  end
  for (genvar w = 0; w < NW; w++) begin : g_w
    for (genvar l = 0; l < 4; l++) begin : g_l
      localparam logic [31:0] M32 = f_mask(w);
      localparam logic [31:0] R32 = f_rst(w);
      localparam logic [7:0]  M   = M32[8*l +: 8];
      localparam logic [7:0]  R   = R32[8*l +: 8] & M;
      if (M != 8'h00) begin : g_r
        logic we;                                          // only the lanes that are written get a clock edge
        assign we = apb_wr & (wa == 10'(w)) & pstrb[l] & ~lk[w];
        logic [7:0] q;
        i2c_csr_lane #(.W(8), .RST(R), .SF(SF), .CG_MODE(CG_MODE)) u_q (.clk(clk_cfg), .rst_n, .l1(l1_cfg), .cg_dis, .en(we),
          .d(wdat[8*l +: 8] & M), .q, .p(cwp[w][l]));
        assign cw[w][8*l +: 8] = q & M;
      end else begin : g_z
        assign cw[w][8*l +: 8] = 8'h00;
        assign cwp[w][l]       = 1'b1;
      end
    end
  end

  // ==== special words ====
  localparam int S_CTRL = 0, S_TADDR = 1, S_ALERT = 2, S_INTR = 3, S_CSTAT = 4, S_TSTAT = 5, S_CXFER = 6, S_TXFER = 7,
                 S_ARP = 8, S_PEC = 9, S_APIN = 10, NS = 11;
  function automatic int f_sw(input int k);
    case (k)
      S_CTRL: return 'h00;  S_TADDR: return 'h0B; S_ALERT: return 'h25; S_INTR: return 'h02; S_CSTAT: return 'h0E;
      S_TSTAT: return 'h0F; S_CXFER: return 'h2B; S_TXFER: return 'h37; S_ARP: return 'h2A;  S_PEC: return 'h28;
      default: return 'h39;
    endcase
  endfunction
  logic [NS-1:0][31:0] sq, sn;                             // value and next value
  logic [NS-1:0][3:0]  sqp, sen;                           // stored parity, enable of each lane

  localparam logic [31:0] IR_MASK = 32'hFFFF_FCFC & ~(SMBUS_EN ? 32'h0 : 32'h3D00_0000) & ~(ARP_EN ? 32'h0 : 32'h0800_0000)
                                  & ~(ASYNC ? 32'h0 : 32'h0200_0000) & ~((DMA_CH > 0) ? 32'h0 : 32'h0020_0000);
  localparam logic [31:0] CS_MASK = SMBUS_EN ? 32'h3FFF : 32'h387F;
  function automatic logic [31:0] f_smask(input int k);    // bits that exist
    case (k)
      S_CTRL:  return 32'h0007_001F;
      S_TADDR: return 32'h0000_00FF;
      S_ALERT: return SMBUS_EN ? 32'h1 : 32'h0;
      S_INTR:  return IR_MASK;
      S_CSTAT: return CS_MASK;
      S_TSTAT: return ASYNC ? 32'h0000_3BFF : 32'h0;
      S_CXFER: return ASYNC ? 32'h00FF_FFFF : 32'h0;
      S_TXFER: return ASYNC ? 32'h0000_FFFF : 32'h0;
      S_ARP:   return (ARP_EN ? 32'h0000_1F00 : 32'h0) | ((ARP_EN && ASYNC) ? 32'h2 : 32'h0);
      S_PEC:   return (SMBUS_EN && ASYNC) ? 32'h0001_FFFF : 32'h0;
      S_APIN:  return SMBUS_EN ? 32'h3 : 32'h0;
      default: return 32'h0;
    endcase
  endfunction

  logic wr_ctrl, adr0_lock, arp_mode3, off;
  evt_acc_t ea;
  assign ea      = ev_take ? ev.acc : '0;
  assign wr_ctrl = apb_wr & (wa == 10'h000);
  assign srst_go = wr_ctrl & wd[31];
  assign cfg_en  = sq[S_CTRL][0];
  assign adr0_lock = ARP_EN & cfg_en & cw['h24][0] & ~cw['h38][0] & arp_mode3;
  assign arp_mode3 = (cw['h29][1:0] == 2'd3);
  assign off       = swrst | srst_go;                      // CTRL.EN, CTRL_EN, TGT_EN and the requests go to 0
  assign crx_flush = wr_ctrl & wd[9];
  assign trx_flush = wr_ctrl & wd[11];

  // ---- event flags: next = (old & ~W1C) | set; a set wins over W1C, a soft reset wins over both ----
  logic [31:0] intr_set, intr_w1c, cstat_w1c, arp_w1c;
  logic        wr_alert, arp_ld, wr_adr0, line_up;
  assign intr_w1c  = wd & {32{apb_wr & (wa == 10'h002)}};
  assign cstat_w1c = wd & {32{apb_wr & (wa == 10'h00E)}};
  assign arp_w1c   = wd & {32{apb_wr & (wa == 10'h02A)}};
  always_comb begin
    intr_set = ea.hw_ev | (wd & {32{apb_wr & (wa == 10'h004)}});
    intr_set[IR_CLK_LOST] |= clk_lost;
    intr_set[IR_DMA_DONE] |= |dma_done;
    intr_set[IR_FIFO_ERR] |= apb_ok & fifo_err;
  end
  assign sn[S_INTR]  = {32{~swrst}} & ((sq[S_INTR]  & ~intr_w1c)  | intr_set);
  assign sn[S_CSTAT] = {32{~swrst}} & ((sq[S_CSTAT] & ~cstat_w1c) | {18'd0, ea.cstat_set});

  // ---- CTRL ----
  logic       wr_ctrl_lo;
  logic [2:0] req_nxt;
  assign wr_ctrl_lo = wr_ctrl & pstrb[0];
  assign req_nxt    = {3{~off}} & ((sq[S_CTRL][18:16] & ~ea.clr[2:0]) | (wd[18:16] & {3{wr_ctrl}}));
  assign sn[S_CTRL] = {13'd0, req_nxt, 11'd0, wr_ctrl_lo ? wdat[4:3] : sq[S_CTRL][4:3], {3{~off}} & wdat[2:0]};

  // ---- TADDR.ADDR0: the ARP block has priority. SMB_ALERT.REQ ----
  assign arp_ld      = ARP_EN & arp_mode3 & (ea.arp_ev[1] | ea.arp_ev[3]);
  assign wr_adr0     = apb_wr & (wa == 10'h00B) & pstrb[0] & ~adr0_lock;
  assign sn[S_TADDR] = {24'd0, arp_ld ? ev.lat.arp_state[7:0] : wdat[7:0]};
  assign wr_alert    = apb_wr & (wa == 10'h025) & pstrb[0];
  // with two clock domains this is a copy: it takes the level of clk_i when the hardware has cleared REQ and after every
  // write, so the two cannot stay different. A write in the same cycle wins, because clk_i has not seen it yet
  if (ASYNC) begin : g_req_x
    assign sn[S_ALERT] = {31'd0, ~swrst & (wr_alert ? wdat[0] : ((ea.clr[3] | alert_sync) & ~alert_hold) ? lvl.alert_req
                                                              : sq[S_ALERT][0])};
  end else begin : g_req_d
    assign sn[S_ALERT] = {31'd0, ~swrst & ~ea.clr[3] & (wr_alert ? wdat[0] : sq[S_ALERT][0])};
  end

  // ---- SMB_APIN: {line_d, ALERT} ----
  assign line_up    = lvl.alert_line & ~sq[S_APIN][1];
  assign sn[S_APIN] = {30'd0, lvl.alert_line, ~swrst & (line_up | (sq[S_APIN][0] & ~(apb_wr & (wa == 10'h039) & wd[0])))};

  // ---- copies of the latest values, only with two clock domains ----
  assign sn[S_TSTAT] = {18'd0, ev.lat.tstat} & {32{~swrst}};
  assign sn[S_CXFER] = {8'd0, ev.lat.cxfer} & {32{~swrst}};
  assign sn[S_TXFER] = {16'd0, ev.lat.txfer} & {32{~swrst}};
  assign sn[S_PEC]   = {15'd0, ev.lat.pec_stat} & {32{~swrst}};
  assign sn[S_ARP]   = {19'd0, {5{~swrst}} & ((sq[S_ARP][12:8] & ~arp_w1c[12:8]) | ea.arp_ev),
                        6'd0, ~swrst & (ev_take ? ev.lat.arp_state[8] : sq[S_ARP][1]), 1'b0};

  // ---- enables: a strobe for data, a change for flags ----
  logic lat_ld;
  assign lat_ld = ev_take | swrst;
  for (genvar k = 0; k < NS; k++) begin : g_s
    localparam logic [31:0] SM = f_smask(k);
    for (genvar l = 0; l < 4; l++) begin : g_l
      localparam logic [7:0] M = SM[8*l +: 8];
      if (M == 8'h00) begin : g_none
        assign sen[k][l]         = 1'b0;
        assign sq[k][8*l +: 8]   = 8'h00;
        assign sqp[k][l]         = 1'b1;
      end else begin : g_r
        logic [7:0] q;
        if (k == S_CTRL && l == 0)                                                     assign sen[k][l] = wr_ctrl_lo | (off & (|sq[k][2:0]));
        else if (k == S_TADDR)                                                         assign sen[k][l] = arp_ld | wr_adr0;
        else if (k == S_TSTAT || k == S_CXFER || k == S_TXFER || k == S_PEC)           assign sen[k][l] = lat_ld;
        else                                                                           assign sen[k][l] = ((sn[k][8*l +: 8] & M) != q);
        i2c_csr_lane #(.W(8), .SF(SF), .CG_MODE(CG_MODE)) u_q (.clk(clk_sw), .rst_n, .l1(l1_sw), .cg_dis, .en(sen[k][l]),
          .d(sn[k][8*l +: 8] & M), .q, .p(sqp[k][l]));
        assign sq[k][8*l +: 8] = q & M;
      end
    end
  end

  // ==== X2 registers: transfer to the I2C part (14.2) ====
  logic x2_hit;
  always_comb begin
    x2_hit = 1'b1; cfg_idx = 4'd0;
    unique case (wa)
      10'h000: cfg_idx = X_CTRL;
      10'h00B: cfg_idx = X_TADDR;
      10'h00C: cfg_idx = X_TCFG;
      10'h00D: cfg_idx = X_HSCFG;
      10'h018: begin cfg_idx = X_FILTER; x2_hit = ~cfg_en; end
      10'h019: cfg_idx = X_TIMEOUT;
      10'h01B: cfg_idx = X_DEVID;
      10'h023: cfg_idx = X_TACK;
      10'h025: begin cfg_idx = X_SMBALERT; x2_hit = SMBUS_EN; end
      10'h033: cfg_idx = X_WAKECTRL;
      10'h034: cfg_idx = X_WAKESTAT;
      10'h035: cfg_idx = X_CLKGATE;
      10'h042: begin cfg_idx = X_SFCTRL; x2_hit = SF; end
      10'h04D: begin cfg_idx = X_SFINJ;  x2_hit = SF; end
      10'h04F: begin cfg_idx = X_SFSTAT; x2_hit = SF; end
      10'h04E: begin cfg_idx = X_SFTEST; x2_hit = SF; end
      default: x2_hit = 1'b0;
    endcase
  end
  assign cfg_acc = apb_wr & x2_hit;

  if (ASYNC) begin : g_x2_none
    assign x2 = '0;
    assign x2_p = '1;
  end else begin : g_x2_dir
    always_comb begin
      x2 = '0; x2_p = '1;
      x2[X_CTRL]     = sq[S_CTRL];                          x2_p[X_CTRL]     = sqp[S_CTRL];
      x2[X_TADDR]    = {cw['h0B][31:8], sq[S_TADDR][7:0]};  x2_p[X_TADDR]    = {cwp['h0B][3:1], sqp[S_TADDR][0]};
      x2[X_TCFG]     = cw['h0C];                            x2_p[X_TCFG]     = cwp['h0C];
      x2[X_HSCFG]    = cw['h0D];                            x2_p[X_HSCFG]    = cwp['h0D];
      x2[X_FILTER]   = cw['h18];                            x2_p[X_FILTER]   = cwp['h18];
      x2[X_TIMEOUT]  = cw['h19];                            x2_p[X_TIMEOUT]  = cwp['h19];
      x2[X_DEVID]    = cw['h1B];                            x2_p[X_DEVID]    = cwp['h1B];
      x2[X_SMBALERT] = sq[S_ALERT];                         x2_p[X_SMBALERT] = sqp[S_ALERT];
      x2[X_WAKECTRL] = cw['h33];                            x2_p[X_WAKECTRL] = cwp['h33];
      x2[X_CLKGATE]  = cw['h35];                            x2_p[X_CLKGATE]  = cwp['h35];
      x2[X_SFCTRL]   = cw['h42];                            x2_p[X_SFCTRL]   = cwp['h42];
      x2[X_SFTEST]   = cw['h4E];                            x2_p[X_SFTEST]   = cwp['h4E];
    end
  end

  // ==== static configuration (X1) ====
  always_comb begin
    x1 = '0;
    x1.tim_fs = '{scl_low: cw['h10][15:0], scl_high: cw['h10][31:16], thd_sta: cw['h11][15:0], tsu_sta: cw['h11][31:16],
                  tsu_sto: cw['h12][15:0], thd_dat: cw['h13][15:0], tsu_dat: cw['h13][31:16]};
    x1.tim_hs = '{scl_low: cw['h14][15:0], scl_high: cw['h14][31:16], thd_sta: cw['h15][15:0], tsu_sta: cw['h15][31:16],
                  tsu_sto: cw['h16][15:0], thd_dat: cw['h17][15:0], tsu_dat: cw['h17][31:16]};
    x1.tbuf = cw['h12][31:16];  x1.idle_val = cw['h1A][15:0];
    x1.taddr2 = cw['h20][15:0]; x1.tmask = cw['h21][30:0];
    x1.ta10 = cw['h22][9:0];    x1.ta10_en = cw['h22][15];
    {x1.alert_oe, x1.zone_pec, x1.ara_pec, x1.ara_en} = cw['h24][7:4];
    {x1.cext_en, x1.text_en, x1.smbus} = cw['h24][2:0];
    x1.blk_max = cw['h24][23:16];
    {x1.tlow_cext, x1.tlow_text} = cw['h26];
    {x1.bft, x1.sda_tout_en, x1.cmd_lock, x1.bc_rst, x1.bc_early, x1.tout_stop} = cw['h27][6:0];
    x1.rstlow = cw['h27][31:16];
    x1.arp_mode = cw['h29][1:0]; x1.arp_pta = cw['h29][2]; x1.arp_def_en = cw['h29][3]; x1.arp_def_addr = cw['h29][14:8];
    x1.udid = {cw['h2F], cw['h2E], cw['h2D], cw['h2C]};
    x1.ufm_en = cw['h38][0];
    x1.sf_fen = cw['h45][17:0]; x1.sf_sen = cw['h46][17:0];
    x1.sf_wdg = cw['h49][15:0]; x1.sf_pad = cw['h4A][15:0]; x1.sf_clklim = cw['h4C];
  end
  assign cg_dis_o   = cw['h35][0];
  assign inj_id     = cw['h4D][4:0];
  assign inj_arg    = cw['h4D][15:8];
  assign ovrd       = cw['h1C][10:8];
  assign clkmon_lim = cw['h36][15:0];
  assign clkmon_bg  = cw['h36][16];
  assign clkmon_clr = apb_wr & (wa == 10'h036) & wd[24];
  assign dma_cfg    = {cw['h30][5:0], cw['h1D][5:0]};
  assign dma_blk    = {cw['h31][5:0], cw['h1E][5:0]};
  assign sf_ctrl    = cw['h42];
  assign sf_win     = cw['h4B][15:0];
  assign sf_ien     = cw['h47][25:0];
  assign sf_thr     = cw['h48][15:8];
  assign sf_lpbk    = cw['h4E][1];

  // ==== levels, interrupts ====
  function automatic logic [5:0] clamp(input logic [5:0] v, input int m);
    return (v > 6'(m)) ? 6'(m) : v;
  endfunction
  logic [31:0] intr_stat, intr_pend;
  logic        irq_al, dma_ctrl, dma_tgt;
  always_comb begin
    intr_stat = sq[S_INTR];
    intr_stat[IR_CMD_THR] = (cmd_lvl <= clamp(cw['h05][5:0],   FIFO_DEPTH - 1));
    intr_stat[IR_CRX_THR] = (crx_lvl >  clamp(cw['h05][13:8],  FIFO_DEPTH - 1));
    intr_stat[IR_TTX_THR] = (ttx_lvl <= clamp(cw['h05][21:16], TFIFO_DEPTH - 1));
    intr_stat[IR_TRX_THR] = (trx_lvl >  clamp(cw['h05][29:24], TFIFO_DEPTH - 2));
  end
  assign intr_pend = intr_stat & cw['h03];
  assign dma_ctrl  = (dma_st_done[0] & ~cw['h1D][5]) | (dma_st_done[1] & ~cw['h30][5]);
  assign dma_tgt   = (dma_st_done[0] &  cw['h1D][5]) | (dma_st_done[1] &  cw['h30][5]);
  assign irq_al    = SMBUS_EN & sq[S_APIN][0] & cw['h39][8];
  assign irq_n[0]  = (|intr_pend) | irq_al;
  assign irq_n[1]  = (|(intr_pend & 32'h0000_00FF)) | (intr_pend[IR_DMA_DONE] & dma_ctrl) | irq_al;
  assign irq_n[2]  = (|(intr_pend & 32'h8CC0_FF00)) | (intr_pend[IR_DMA_DONE] & dma_tgt);
  assign irq_n[3]  = |(intr_pend & 32'h731F_0000);
  logic [9:0] status_n;
  assign status_n  = {cw['h30][5:4], cw['h1D][5:4], lvl.tgt_hold, lvl.tgt_act, lvl.ctrl_hold, lvl.ctrl_wait, lvl.ctrl_act, lvl.bus_busy};
  // ---- output flops: loaded only when a value changes ----
  logic       flag_en;
  logic [3:0] ist_en;
  assign flag_en = ({irq_n, status_n} != {irq, status_o});
  assign out_chg = flag_en | (|ist_en);
  i2c_csr_lane #(.W(14), .CG_MODE(CG_MODE)) u_out (.clk(clk_sw), .rst_n, .l1(l1_sw), .cg_dis, .en(flag_en), .d({irq_n, status_n}), .q({irq, status_o}), .p());
  for (genvar l = 0; l < 4; l++) begin : g_ist
    assign ist_en[l] = (intr_stat[8*l +: 8] != intr_stat_o[8*l +: 8]);
    i2c_csr_lane #(.W(8), .CG_MODE(CG_MODE)) u_q (.clk(clk_sw), .rst_n, .l1(l1_sw), .cg_dis, .en(ist_en[l]), .d(intr_stat[8*l +: 8]), .q(intr_stat_o[8*l +: 8]), .p());
  end

  // ==== read multiplexer ====
  logic [31:0] status_w, rmux, tstat_w;
  logic        pads_on;                                    // BUSMON shows the pins: 0 in the safe state and in loopback
  assign pads_on = ~sf_stat[0] & ~sf_lpbk;
  assign status_w = {11'h0, lvl.ctrl_wait, lvl.cmd_locked, cfg_busy, lvl.smbrst_act, 1'b0,
                     (trx_lvl == 6'd0), trx_full, (ttx_lvl == 6'd0), ttx_full, (crx_lvl == 6'd0), crx_full, (cmd_lvl == 6'd0), cmd_full,
                     lvl.busclr_act, lvl.hs_act, lvl.tgt_hold, lvl.tgt_rw, lvl.tgt_act, lvl.ctrl_hold, lvl.ctrl_act, lvl.bus_busy};
  assign tstat_w  = ASYNC ? sq[S_TSTAT] : {18'h0, ev.lat.tstat};
  localparam logic [31:0] PARAM = {8'(TFIFO_DEPTH), 2'b00, 2'(CG_MODE), (SYNC_STAGES == 3), 2'(SAFETY_LVL), (DMA_CH == 2), ASYNC,
                                   ARP_EN, SMBUS_EN, 1'b1, (DMA_CH >= 1), (DMA_CH >= 1), 2'b11, 8'(FIFO_DEPTH)};
  always_comb begin
    rmux = (wa < 10'(NW)) ? cw[wa[6:0]] : 32'h0;
    unique case (wa)
      10'h000: rmux = sq[S_CTRL] | {srst_busy, 31'h0};
      10'h001: rmux = status_w;
      10'h002: rmux = intr_stat;
      10'h006: rmux = {2'b0, trx_lvl, 2'b0, ttx_lvl, 2'b0, crx_lvl, 2'b0, cmd_lvl};
      W_CRX:   rmux = crx_empty ? 32'h0 : {22'h0, crx_rdata};
      W_TRX:   rmux = trx_empty ? 32'h0 : {21'h0, trx_rdata};
      10'h00B: rmux = cw['h0B] | sq[S_TADDR];
      10'h00E: rmux = sq[S_CSTAT];
      10'h00F: rmux = {tstat_w[31:11], lvl.devid_act, tstat_w[9:0]};
      10'h01C: rmux = cw['h1C] | {28'h0, {lvl.sda_oe, lvl.scl_oe} & {2{pads_on}}, lvl.sda_f, lvl.scl_f};
      10'h01D: rmux = cw['h1D] | {31'h0, dma_en[0]};
      10'h01F: rmux = {7'h0, dma_st_end[0], 7'h0, dma_st_deny[0], 7'h0, dma_st_done[0], 6'h0, dma_busy[0], dma_req[0]};
      10'h023: rmux = lvl.tack_hold ? {8'h80, tack_data, 16'h0} : 32'h0;
      10'h025: rmux = sq[S_ALERT];
      10'h028: rmux = SMBUS_EN ? (ASYNC ? sq[S_PEC] : {15'h0, ev.lat.pec_stat}) : 32'h0;
      10'h02A: rmux = ARP_EN ? {9'h0, sq[S_TADDR][6:0], 3'h0, sq[S_ARP][12:8], 6'h0, (ASYNC ? sq[S_ARP][1] : ev.lat.arp_state[8]), sq[S_TADDR][7]} : 32'h0;
      10'h02B: rmux = ASYNC ? sq[S_CXFER] : {8'h0, ev.lat.cxfer};
      10'h030: rmux = cw['h30] | {31'h0, dma_en[1]};
      10'h032: rmux = {7'h0, dma_st_end[1], 7'h0, dma_st_deny[1], 7'h0, dma_st_done[1], 6'h0, dma_busy[1], dma_req[1]};
      10'h034: rmux = {27'h0, lvl.wake};
      10'h036: rmux = ASYNC ? (cw['h36] | {6'h0, x_stall, clkmon_lost, 24'h0}) : 32'h0;
      10'h037: rmux = ASYNC ? sq[S_TXFER] : {16'h0, ev.lat.txfer};
      10'h039: rmux = SMBUS_EN ? (cw['h39] | {30'h0, lvl.alert_line, sq[S_APIN][0]}) : 32'h0;
      10'h03E: rmux = PARAM;
      10'h03F: rmux = VERSION;
      10'h040: rmux = (SAFETY_LVL == 2) ? 32'h0000_0212 : SF ? 32'h0000_0001 : 32'h0;
      10'h041: rmux = {31'h0, SF & key_open};
      10'h043: rmux = SF ? {6'h0, fstat} : 32'h0;
      10'h044: rmux = SF ? {16'h0, ffi[13:6], ffi[5], 2'b00, ffi[4:0]} : 32'h0;
      10'h048: rmux = SF ? (cw['h48] | {24'h0, ce_cnt}) : 32'h0;
      10'h04D: rmux = cw['h4D] | {SF & inj_go, 31'h0};
      10'h04E: rmux = SF ? (cw['h4E] | {21'h0, sf_test, 8'h0}) : 32'h0;
      10'h04F: rmux = SF ? {28'h0, sf_stat} : 32'h0;
      default: ;
    endcase
    prdata = (psel & ~pwrite & ~apb_pe & ~rd_ue) ? rmux : 32'h0;
  end

  // ==== key and parity (20.3) ====
  always_comb begin
    for (int w = 0; w < NW; w++) par_map[w] = SF & (f_mask(w) != 32'h0);
    for (int k = 0; k < NS; k++) par_map[f_sw(k)] = SF & (SMBUS_EN | ((k != S_ALERT) & (k != S_PEC) & (k != S_APIN)))
                                                       & (ARP_EN | (k != S_ARP));
    par_map['h1F] = SF & (DMA_CH >= 1);
    par_map['h32] = SF & (DMA_CH >= 2);
  end
  if (SF) begin : g_sf
    logic r_key;
    logic key_en, key_nxt;
    assign key_en  = apb_wr & (wa == 10'h041);
    assign key_nxt = (wdat == 32'h5AFE_12C0) & (&pstrb);
    i2c_csr_lane #(.W(1), .CG_MODE(CG_MODE)) u_key (.clk(clk_cfg), .rst_n, .l1(l1_cfg), .cg_dis, .en(key_en), .d(key_nxt), .q(r_key), .p());
    assign key_open = r_key;
    logic [NW-1:0] pe;
    always_comb begin
      for (int w = 0; w < NW; w++) pe[w] = |(odd4(cw[w]) ^ cwp[w]);
      for (int k = 0; k < NS; k++) pe[f_sw(k)] |= |(odd4(sq[k]) ^ sqp[k]);
      pe['h1D] |= dma_csr_pe[0];  pe['h1F] |= dma_stat_pe[0];
      pe['h30] |= dma_csr_pe[1];  pe['h32] |= dma_stat_pe[1];
      if (inj_cfg) pe[inj_cfg_ix] = ~pe[inj_cfg_ix];
    end
    assign f_cfg    = |pe;
    assign f_cfg_ix = low_idx(pe);
  end else begin : g_nsf
    assign key_open = 1'b0;
    assign f_cfg = 1'b0;
    assign f_cfg_ix = 8'h0;
  end
endmodule
