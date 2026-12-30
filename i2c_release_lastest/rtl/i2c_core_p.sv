//------------------------------------------------------------------------------
// i2c_core_p : everything that runs on clk_p and is duplicated by the lockstep: CSRs, DMA channels,
//              software side of the FIFOs, clk_p halves of the blocks across the clock boundary (14).
//------------------------------------------------------------------------------
module i2c_core_p
  import apb_i2c_pkg::*;
#(
  parameter int FIFO_DEPTH = 16, parameter int TFIFO_DEPTH = 16,
  parameter logic [23:0]  DEVID_RST = '0, parameter logic [31:0] VERSION = 32'h0003_0500,
  parameter logic [127:0] UDID_RST = '0,
  parameter bit SMBUS_EN = 1'b1, parameter bit ARP_EN = 1'b1, parameter bit ASYNC = 1'b1,
  parameter int DMA_CH = 2, parameter int SYNC_STAGES = 2, parameter int CG_MODE = 1, parameter int SAFETY_LVL = 0
) (
  input  logic        clk, rst_n,
  input  cp_in_t      i,
  input  logic [15:0] crx_rd,                              // {check bits, data}
  input  logic [16:0] trx_rd,
  input  logic [31:0] crx_marks, trx_marks,
  input  i2p_t        s,                                   // synchronized (ASYNC = 1) or direct
  input  i2p_hold_t   sh,
  output cp_out_t     o,
  output p2i_t        x,                                   // flops that cross to clk_i
  output p2i_hold_t   xh,
  output cfg_x1_t     x1,
  output logic [79:0] par_map                              // registers that have parity flops, constant
);
  localparam bit SF = (SAFETY_LVL != 0);

  logic swrst, srst_busy, srst_go, cfg_busy, ev_take, x_stall, clkmon_lost, clk_lost, cfg_acc, clkmon_bg, clkmon_clr, alert_hold, alert_sync;
  logic [3:0]  cfg_idx, rail_flt;
  logic [15:0] clkmon_lim;
  logic        cg_dis;
  evt_pay_t    ev;

  // ==== clocks (15.2) ====
  logic clk_cfg, clk_sw, clk_dma, l1_cfg, l1_sw, l1_dma, r_sw_d, r_dma_d, sw_act, dma_act, out_chg, fifo_chg, sts_com, sts_chg, x_act;
  logic [1:0] dma_en, dma_busy, dma_idle, dma_done;
  logic       r_line_d, r_line_chg, crx_drain, trx_drain;
  // sts_chg: something on the software side changes in this cycle without an APB access
  assign sts_com = (|dma_done) | clk_lost | swrst | r_line_chg | alert_sync;
  if (ASYNC) begin : g_sts                                 // only comparators behind clk_p flops: short path to the clock gate
    logic [23:0] ptr_s, r_ptr_d;
    logic        ptr_chg, lvl_chg, ck_ptr;
    assign ptr_s   = {s.cmd_rg, s.ttx_rg, s.crx_wg, s.trx_wg};
    assign ptr_chg = (ptr_s != r_ptr_d);
    assign lvl_chg = ({s.lvl.tgt_hold, s.lvl.tgt_act, s.lvl.ctrl_hold, s.lvl.ctrl_wait, s.lvl.ctrl_act, s.lvl.bus_busy} != o.status[5:0]);
    assign sts_chg = sts_com | ev_take | lvl_chg | ptr_chg | crx_drain | trx_drain | x_act;
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_ptr (.clk_i(clk_sw), .cg_dis_i(cg_dis), .en_i(ptr_chg), .clk_o(ck_ptr));
    always_ff @(posedge ck_ptr or negedge rst_n)
      if (!rst_n)       r_ptr_d <= '0;
      else if (l1_sw)
        if (ptr_chg)    r_ptr_d <= ptr_s;
  end else begin : g_nsts
    assign sts_chg = sts_com | ev_take | out_chg | fifo_chg;
  end
  assign sw_act  = i.psel | sts_chg;
  assign dma_act = (|dma_en) | ~(&dma_idle) | (i.psel & i.pwrite) | swrst;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                                     {r_sw_d, r_dma_d} <= 2'b10;   // cg_sw is open once: the threshold bits go to the pins
    else if ({sw_act, dma_act} != {r_sw_d, r_dma_d}) {r_sw_d, r_dma_d} <= {sw_act, dma_act};
  i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_cfg (.clk_i(clk), .en_i(i.psel & i.pwrite), .cg_dis_i(cg_dis), .clk_o(clk_cfg), .l1_o(l1_cfg));
  i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_sw  (.clk_i(clk), .en_i(sw_act | r_sw_d),   .cg_dis_i(cg_dis), .clk_o(clk_sw),  .l1_o(l1_sw));
  i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_dma (.clk_i(clk), .en_i(dma_act | r_dma_d), .cg_dis_i(cg_dis), .clk_o(clk_dma), .l1_o(l1_dma));

  // ==== registers ====
  logic [9:0]  wa;
  logic [31:0] wd, sf_ctrl;
  logic        apb_wr, key_open, cfg_en;
  logic        cmd_push, ttx_push, crx_pop, trx_pop, crx_flush, trx_flush, rd_ue;
  logic        cmd_full, ttx_full, crx_empty, trx_empty, crx_ue, trx_ue, crx_ce, trx_ce;
  logic [5:0]  cmd_lvl, crx_lvl, ttx_lvl, trx_lvl, crx_mpos, trx_mpos;
  logic [9:0]  crx_data;
  logic [10:0] trx_data;
  logic [1:0]  st_done, st_deny, st_end, csr_pe, stat_pe;
  logic [1:0][5:0] dma_cfg, dma_blk;
  logic [2:0]  ovrd;
  i2c_regs #(.FIFO_DEPTH(FIFO_DEPTH), .TFIFO_DEPTH(TFIFO_DEPTH), .DEVID_RST(DEVID_RST), .VERSION(VERSION), .UDID_RST(UDID_RST),
             .SMBUS_EN(SMBUS_EN), .ARP_EN(ARP_EN), .ASYNC(ASYNC), .DMA_CH(DMA_CH), .SYNC_STAGES(SYNC_STAGES), .CG_MODE(CG_MODE),
             .SAFETY_LVL(SAFETY_LVL)) u_regs (
    .clk_cfg, .clk_sw, .rst_n, .l1_cfg, .l1_sw, .cg_dis, .swrst,
    .psel(i.psel), .penable(i.penable), .pwrite(i.pwrite), .paddr(i.paddr), .pwdata(i.pwdata), .pstrb(i.pstrb), .apb_pe(i.apb_pe),
    .prdata(o.prdata), .pready(o.pready), .pslverr(o.pslverr), .apb_wr, .wa, .wd,
    .cfg_busy, .srst_busy, .x_stall, .clkmon_lost, .clk_lost, .cfg_acc, .srst_go, .cfg_idx, .alert_hold, .alert_sync,
    .ev_take, .ev, .lvl(s.lvl), .tack_data(sh.tack_data),
    .cmd_full, .crx_full(crx_lvl == 6'(FIFO_DEPTH)), .ttx_full, .trx_full(trx_lvl == 6'(TFIFO_DEPTH)), .crx_empty, .trx_empty,
    .cmd_lvl, .crx_lvl, .ttx_lvl, .trx_lvl, .crx_rdata(crx_data), .trx_rdata(trx_data), .crx_ue, .trx_ue,
    .cmd_push, .ttx_push, .crx_pop, .trx_pop, .crx_flush, .trx_flush, .rd_ue,
    .dma_en, .dma_busy, .dma_req(o.dma_req), .dma_st_done(st_done), .dma_st_deny(st_deny), .dma_st_end(st_end), .dma_done,
    .dma_csr_pe(csr_pe), .dma_stat_pe(stat_pe), .dma_cfg, .dma_blk,
    .irq(o.irq), .irq_n(o.irq_n), .intr_stat_o(o.intr_stat), .status_o(o.status), .out_chg,
    .x1, .x2(xh.x2), .x2_p(xh.x2_p), .ovrd, .clkmon_lim, .clkmon_bg, .clkmon_clr, .cfg_en,
    .key_open, .sf_ctrl, .sf_win(o.win), .sf_ien(o.ien), .sf_thr(o.ce_thr), .sf_lpbk(o.lpbk),
    .fstat(i.fstat), .ffi(i.ffi), .ce_cnt(i.ce_cnt), .sf_stat(i.sf_stat), .sf_test(i.sf_test), .inj_go(i.inj_go),
    .inj_cfg(i.inj_cfg), .inj_cfg_ix(i.inj_cfg_ix), .f_cfg(o.f_cfg), .f_lock(o.f_lock), .f_cfg_ix(o.f_cfg_ix), .cg_dis_o(cg_dis),
    .inj_id(o.inj_id), .inj_arg(o.inj_arg), .par_map);
  // SMBALERT# changes without an APB access
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)          r_line_d <= 1'b0;
    else if (r_line_chg) r_line_d <= s.lvl.alert_line;
  assign r_line_chg = s.lvl.alert_line ^ r_line_d;
  assign o.apb_wr    = apb_wr;
  assign o.cg_dis    = cg_dis;
  assign o.cfg_en    = cfg_en;
  assign o.apbchk_en = sf_ctrl[0];
  assign o.dmachk_en = sf_ctrl[1];
  assign o.clk_en    = sf_ctrl[5];

  // ==== DMA channels ====
  logic [3:0] dma_sp_err;
  for (genvar n = 0; n < 2; n++) begin : g_dma
    localparam logic [9:0] WC = (n == 0) ? 10'h01D : 10'h030;
    if (n < DMA_CH) begin : g_ch
      i2c_dma_ch #(.FIFO_DEPTH(FIFO_DEPTH), .TFIFO_DEPTH(TFIFO_DEPTH), .SF(SF), .CG_MODE(CG_MODE)) u_ch (
        .clk(clk_dma), .rst_n, .l1_dma, .cg_dis, .swrst, .srst_busy(srst_busy | swrst),
        .wr_ctrl(apb_wr & (wa == WC) & i.pstrb[0]), .wr_stat(apb_wr & (wa == WC + 10'd2)), .wdata(wd),
        .cfg_pfc(dma_cfg[n][1]), .cfg_end_en(dma_cfg[n][2]), .sel(dma_cfg[n][5:4]), .cfg_blk(dma_blk[n]),
        .other_on(dma_en[1-n] | dma_busy[1-n]), .other_sel(dma_cfg[1-n][5:4]), .cmd_dma_clr(ev_take & ev.acc.cmd_dma_clr),
        .cmd_lvl, .crx_lvl, .ttx_lvl, .trx_lvl, .crx_mpos, .trx_mpos, .tgt_hold(s.lvl.tgt_hold),
        .req(o.dma_req[n]), .end_ack(o.dma_end_ack[n]), .req_type(o.dma_req_type[n]), .par_n(o.dma_par_n[n]),
        .ack(i.dma_ack[n]), .end_req(i.dma_end_req[n]), .ack_type(i.dma_ack_type[n]),
        .en(dma_en[n]), .busy(dma_busy[n]), .idle(dma_idle[n]), .st_done(st_done[n]), .st_deny(st_deny[n]), .st_end(st_end[n]),
        .done(dma_done[n]), .sp_inj(i.inj_fsm[2*n +: 2]), .sp_err(dma_sp_err[2*n +: 2]), .csr_pe(csr_pe[n]), .stat_pe(stat_pe[n]));
    end else begin : g_nch
      assign o.dma_req[n] = 1'b0;
      assign o.dma_end_ack[n] = 1'b0;
      assign o.dma_req_type[n] = 2'b00;
      assign o.dma_par_n[n] = 1'b1;
      assign dma_en[n] = 1'b0;
      assign dma_busy[n] = 1'b0;
      assign dma_idle[n] = 1'b1;
      assign st_done[n] = 1'b0;
      assign st_deny[n] = 1'b0;
      assign st_end[n] = 1'b0;
      assign dma_done[n] = 1'b0;
      assign dma_sp_err[2*n +: 2] = 2'b00;
      assign csr_pe[n] = 1'b0;
      assign stat_pe[n] = 1'b0;
    end
  end

  // ==== FIFOs, software side ====
  logic [3:0]  ptr_err;                                    // {TRX, CRX, TTX, CMD}
  logic        crx_re, trx_re, crx_chg, trx_chg, crx_e, trx_e;
  logic [5:0]  ttx_wbin_nxt;
  logic [16:0] cmd_wdata;
  logic [9:0]  ttx_wdata;
  assign cmd_wdata = wd[16:0];
  assign ttx_wdata = wd[9:0];
  i2c_fifo_wside #(.DEPTH(FIFO_DEPTH), .SF(SF), .CG_MODE(CG_MODE)) u_cmd_w (.clk(clk_sw), .rst_n, .l1_grp(l1_sw), .cg_dis, .srst(swrst), .push(cmd_push), .rgray_s(s.cmd_rg),
    .we(o.cmd_we), .wbin(o.cmd_wb), .wbin_nxt(xh.cmd_wbin_nxt), .wgray(x.cmd_wg), .full(cmd_full), .level(cmd_lvl),
    .inj_p(i.inj_ptr[0]), .ptr_err(ptr_err[0]));
  i2c_fifo_wside #(.DEPTH(TFIFO_DEPTH), .SF(SF), .CG_MODE(CG_MODE)) u_ttx_w (.clk(clk_sw), .rst_n, .l1_grp(l1_sw), .cg_dis, .srst(swrst), .push(ttx_push), .rgray_s(s.ttx_rg),
    .we(o.ttx_we), .wbin(o.ttx_wb), .wbin_nxt(ttx_wbin_nxt), .wgray(x.ttx_wg), .full(ttx_full), .level(ttx_lvl),
    .inj_p(i.inj_ptr[1]), .ptr_err(ptr_err[1]));
  assign xh.ttx_wbin_nxt = ttx_wbin_nxt;
  logic crx_mp_en, trx_mp_en;
  assign crx_mp_en = (dma_en[0] & (dma_cfg[0][5:4] == 2'd1) & dma_cfg[0][1]) | (dma_en[1] & (dma_cfg[1][5:4] == 2'd1) & dma_cfg[1][1]);
  assign trx_mp_en = (dma_en[0] & (dma_cfg[0][5:4] == 2'd3) & dma_cfg[0][1]) | (dma_en[1] & (dma_cfg[1][5:4] == 2'd3) & dma_cfg[1][1]);
  logic [5:0] crx_lvl_i, trx_lvl_i;
  i2c_fifo_rside #(.DEPTH(FIFO_DEPTH), .ASYNC(ASYNC), .MARK(1'b1), .SF(SF), .CG_MODE(CG_MODE)) u_crx_r (.clk(clk_sw), .rst_n, .l1_grp(l1_sw), .cg_dis, .srst(swrst),
    .pop(crx_pop & ~crx_empty), .flush(crx_flush), .discard(1'b0), .flush_to(1'b0), .flush_ptr(6'd0), .wgray_s(s.crx_wg),
    .wbin_nxt(sh.crx_wbin_nxt), .mpos_en(crx_mp_en), .marks(crx_marks), .re(crx_re), .empty(crx_e), .drain(crx_drain), .ptr_chg(crx_chg),
    .disc_step(), .rbin(o.crx_rb), .rgray(x.crx_rg), .level(crx_lvl_i), .mpos(crx_mpos), .inj_p(i.inj_ptr[2]), .ptr_err(ptr_err[2]));
  i2c_fifo_rside #(.DEPTH(TFIFO_DEPTH), .ASYNC(ASYNC), .MARK(1'b1), .SF(SF), .CG_MODE(CG_MODE)) u_trx_r (.clk(clk_sw), .rst_n, .l1_grp(l1_sw), .cg_dis, .srst(swrst),
    .pop(trx_pop & ~trx_empty), .flush(trx_flush), .discard(1'b0), .flush_to(1'b0), .flush_ptr(6'd0), .wgray_s(s.trx_wg),
    .wbin_nxt(sh.trx_wbin_nxt), .mpos_en(trx_mp_en), .marks(trx_marks), .re(trx_re), .empty(trx_e), .drain(trx_drain), .ptr_chg(trx_chg),
    .disc_step(), .rbin(o.trx_rb), .rgray(x.trx_rg), .level(trx_lvl_i), .mpos(trx_mpos), .inj_p(i.inj_ptr[3]), .ptr_err(ptr_err[3]));
  assign crx_empty = crx_e | srst_busy;
  assign trx_empty = trx_e | srst_busy;
  assign crx_lvl   = srst_busy ? 6'd0 : crx_lvl_i;
  assign trx_lvl   = srst_busy ? 6'd0 : trx_lvl_i;
  assign fifo_chg  = crx_chg | trx_chg | crx_drain | trx_drain;

  // ---- ECC (20.4) ----
  if (SF) begin : g_ecc
    logic [5:0]  cmd_chk, ttx_chk;
    logic [22:0] em;
    logic [15:0] em_t;
    assign em   = i.inj_ue ? (23'd3 << i.inj_bit) : (23'd1 << i.inj_bit);
    assign em_t = em[15:0];
    i2c_sf_edc #(.W(17)) u_cmd_enc (.data_i(cmd_wdata), .ptr_i(o.cmd_wb), .chk_i(6'd0), .chk_o(cmd_chk), .data_o(), .ce(), .ue());
    i2c_sf_edc #(.W(10)) u_ttx_enc (.data_i(ttx_wdata), .ptr_i(o.ttx_wb), .chk_i(6'd0), .chk_o(ttx_chk), .data_o(), .ce(), .ue());
    assign o.cmd_wd = {cmd_chk, cmd_wdata} ^ (i.inj_ecc[0] ? em : 23'd0);
    assign o.ttx_wd = {ttx_chk, ttx_wdata} ^ (i.inj_ecc[1] ? em_t : 16'd0);
    logic crx_c, crx_u, trx_c, trx_u, crx_mk, trx_mk;
    i2c_sf_edc #(.W(10)) u_crx_dec (.data_i(crx_rd[9:0]),  .ptr_i(o.crx_rb), .chk_i(crx_rd[15:10]), .chk_o(), .data_o(crx_data), .ce(crx_c), .ue(crx_u));
    i2c_sf_edc #(.W(11)) u_trx_dec (.data_i(trx_rd[10:0]), .ptr_i(o.trx_rb), .chk_i(trx_rd[16:11]), .chk_o(), .data_o(trx_data), .ce(trx_c), .ue(trx_u));
    assign crx_ue = ~crx_empty & crx_u;
    assign trx_ue = ~trx_empty & trx_u;
    assign crx_ce = crx_re & crx_c;
    assign trx_ce = trx_re & trx_c;
    // the mark must agree with the corrected entry
    assign crx_mk = crx_re & ~crx_u & (crx_marks[5'(o.crx_rb & 6'(FIFO_DEPTH-1))]  != crx_data[8]);
    assign trx_mk = trx_re & ~trx_u & (trx_marks[5'(o.trx_rb & 6'(TFIFO_DEPTH-1))] != (trx_data[9:8] == TAG_STOP));
    // CRX before TRX before the pointers; pointer errors in the order CMD, TTX, CRX, TRX
    logic       crx_bad, trx_bad, trx_new, ptr_new;
    logic [4:0] crx_row, trx_row;
    assign crx_row   = 5'(o.crx_rb & 6'(FIFO_DEPTH-1));
    assign trx_row   = 5'(o.trx_rb & 6'(TFIFO_DEPTH-1));
    assign crx_bad   = crx_mk | (crx_re & crx_u);
    assign trx_bad   = trx_mk | (trx_re & trx_u);
    assign trx_new   = trx_bad & ~crx_bad;
    assign ptr_new   = (|ptr_err) & ~crx_bad & ~trx_bad;
    assign o.f_ue    = (|ptr_err) | crx_bad | trx_bad;
    assign o.f_ue_ix = ({8{crx_bad}} & {crx_row, 3'd1}) | ({8{trx_new}} & {trx_row, 3'd3})
                     | ({8{ptr_new}} & {6'd1, ptr_err[0] ? 2'd0 : ptr_err[1] ? 2'd2 : ptr_err[2] ? 2'd1 : 2'd3});
    assign o.f_ce    = crx_ce | trx_ce;
    assign o.f_ce_ix = ({8{crx_ce}} & {crx_row, 3'd1}) | ({8{trx_ce & ~crx_ce}} & {trx_row, 3'd3});
  end else begin : g_necc
    assign o.cmd_wd = {6'd0, cmd_wdata};
    assign o.ttx_wd = {6'd0, ttx_wdata};
    assign crx_data = crx_rd[9:0];
    assign trx_data = trx_rd[10:0];
    assign {crx_ue, trx_ue, crx_ce, trx_ce} = 4'b0;
    assign o.f_ue = 1'b0;
    assign o.f_ue_ix = 8'h0;
    assign o.f_ce = 1'b0;
    assign o.f_ce_ix = 8'h0;
  end

  // ==== clock boundary ====
  logic [39:0] pay_now;
  logic [4:0]  par_now;
  assign pay_now = {cfg_idx, i.pstrb, i.pwdata};
  assign par_now = {~^{cfg_idx, i.pstrb}, odd4(i.pwdata)};
  assign x.ovrd     = ovrd;
  assign x.key_open = key_open;
  assign o.cfg_busy = cfg_busy;
  assign o.cfg_acc  = cfg_acc;
  assign o.ev_take  = ev_take;
  assign o.ev_flt   = ev_take ? ev.acc.flt : 14'd0;
  assign o.ev_info  = ev.acc.flt_info;
  assign o.f_lost   = clk_lost;

  if (ASYNC) begin : g_async
    logic ack_s, srst_ack_s, ev_req_s, bg_ack_s;
    i2c_sf_rail #(.SF(SF)) u_r0 (.clk, .rst_n, .s_t(s.cfg_ack_t), .s_n(s.cfg_ack_n),  .inj(i.inj_rail[0]), .x_s(ack_s),      .flt(rail_flt[0]));
    i2c_sf_rail #(.SF(SF)) u_r1 (.clk, .rst_n, .s_t(s.ev_req_t),  .s_n(s.ev_req_n),   .inj(i.inj_rail[1]), .x_s(ev_req_s),   .flt(rail_flt[1]));
    i2c_sf_rail #(.SF(SF)) u_r2 (.clk, .rst_n, .s_t(s.srst_ack),  .s_n(s.srst_ack_n), .inj(i.inj_rail[2]), .x_s(srst_ack_s), .flt(rail_flt[2]));
    i2c_sf_rail #(.SF(SF)) u_r3 (.clk, .rst_n, .s_t(s.bg_ack_t),  .s_n(s.bg_ack_n),   .inj(i.inj_rail[3]), .x_s(bg_ack_s),   .flt(rail_flt[3]));

    // ---- configuration writes (14.2). A soft reset also loads the payload: CTRL[4:3] of that write
    //      are taken by the I2C part when it enters reset, without the two-phase handshake ----
    logic r_req_t, r_req_n, req_nxt;
    assign req_nxt = ~swrst & (r_req_t ^ (cfg_acc & ~srst_go));
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)                  {r_req_t, r_req_n} <= 2'b01;
      else if (req_nxt != r_req_t) {r_req_t, r_req_n} <= {req_nxt, ~req_nxt};
    logic [39:0] r_cfg_pay;
    logic [4:0]  r_cfg_par;
    logic        ck_pay;
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_pay (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(cfg_acc), .clk_o(ck_pay));
    always_ff @(posedge ck_pay or negedge rst_n)
      if (!rst_n)       r_cfg_pay <= '0;
      else if (cfg_acc) r_cfg_pay <= pay_now;
    if (SF) begin : g_par
      always_ff @(posedge ck_pay or negedge rst_n)
        if (!rst_n)       r_cfg_par <= 5'h1F;
        else if (cfg_acc) r_cfg_par <= par_now ^ {4'b0, i.inj_pay};
    end else begin : g_npar
      assign r_cfg_par = 5'h1F;
    end
    assign cfg_busy     = r_req_t ^ ack_s;
    assign x.cfg_req_t  = r_req_t;
    assign x.cfg_req_n  = r_req_n;
    assign xh.cfg_pay   = r_cfg_pay;
    assign xh.cfg_par   = r_cfg_par;
    assign xh.cfg_now   = 1'b0;
    // SMB_ALERT.REQ: while a write is on its way the copy keeps the written value; one cycle after the handshake the level
    // of clk_i is certainly up to date, and the copy takes it
    logic       al_fly;
    logic [1:0] r_al;
    assign al_fly = cfg_busy & (r_cfg_pay[39:36] == X_SMBALERT) & r_cfg_pay[32];
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)                        r_al <= 2'b00;
      else if ({r_al[0], al_fly} != r_al) r_al <= {r_al[0], al_fly};
    assign alert_hold = al_fly | r_al[0];
    assign alert_sync = r_al[1] & ~r_al[0];

    // ---- soft reset (14.5) ----
    logic r_srst_req, r_srst_req_n, srst_nxt;
    assign srst_nxt = srst_go | (r_srst_req & ~srst_ack_s);
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)                      {r_srst_req, r_srst_req_n} <= 2'b01;
      else if (srst_nxt != r_srst_req) {r_srst_req, r_srst_req_n} <= {srst_nxt, ~srst_nxt};
    assign srst_busy    = r_srst_req | srst_ack_s;
    assign swrst        = srst_ack_s;
    assign x.srst_req   = r_srst_req;
    assign x.srst_req_n = r_srst_req_n;
    assign xh.swrst     = 1'b0;

    // ---- events (14.3) ----
    logic        r_ev_ack_t, r_ev_ack_n, ack_ld;
    logic [5:0]  r_ttx_snap, snap_nxt;
    logic        r_ttx_snap_p, ck_snap;
    logic [19:0] ev_bad;
    assign ev_take  = (ev_req_s ^ r_ev_ack_t) & ~srst_busy;
    assign ack_ld   = ev_take | swrst;
    assign snap_nxt = ttx_wbin_nxt & {6{~swrst}};
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)      {r_ev_ack_t, r_ev_ack_n} <= 2'b01;
      else if (ack_ld) {r_ev_ack_t, r_ev_ack_n} <= {ev_req_s & ~swrst, ~ev_req_s | swrst};
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_snap (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(ack_ld), .clk_o(ck_snap));
    always_ff @(posedge ck_snap or negedge rst_n)
      if (!rst_n)      {r_ttx_snap, r_ttx_snap_p} <= '0;
      else if (ack_ld) {r_ttx_snap, r_ttx_snap_p} <= {snap_nxt, ^snap_nxt};
    if (SAFETY_LVL == 2) begin : g_dly                     // the second copy loads the payload 2 cycles later
      logic [1:0] r_t, r_n, t_nxt;
      assign t_nxt = {2{~swrst}} & {r_t[0], r_ev_ack_t};
      always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)            {r_t, r_n} <= 4'b0011;
        else if (t_nxt != r_t) {r_t, r_n} <= {t_nxt, ~t_nxt};
      assign x.ev_ack_t = r_t[1];
      assign x.ev_ack_n = r_n[1];
    end else begin : g_ndly
      assign x.ev_ack_t = r_ev_ack_t;
      assign x.ev_ack_n = r_ev_ack_n;
    end
    assign xh.ttx_snap   = r_ttx_snap;
    assign xh.ttx_snap_p = r_ttx_snap_p;
    assign xh.ev_ack     = r_ev_ack_t;
    assign ev_bad = SF ? (ev_parity(sh.ev) ^ sh.ev_par) : 20'h0;
    logic [159:0] ev_v;                                    // wrong bytes are dropped
    for (genvar b = 0; b < 20; b++) begin : g_ev
      if (SF) assign ev_v[8*b +: 8] = 8'(160'(sh.ev) >> (8*b)) & {8{~ev_bad[b]}};
      else    assign ev_v[8*b +: 8] = 8'(160'(sh.ev) >> (8*b));
    end
    assign ev = evt_pay_t'(ev_v[$bits(evt_pay_t)-1:0]);

    i2c_clkmon #(.CG_MODE(CG_MODE)) u_clkmon (.clk, .rst_n, .cg_dis, .x_act, .cfg_busy, .srst_busy, .cfg_en, .bg_en(clkmon_bg), .lost_clr(clkmon_clr), .lim(clkmon_lim),
      .bg_ack_s, .inj_bg(i.inj_bg), .bg_req_t(x.bg_req_t), .bg_req_n(x.bg_req_n), .x_stall, .lost(clkmon_lost), .lost_set(clk_lost));

    logic ev_wrong;                                        // INFO 1: payload, 2 to 5: rails
    assign ev_wrong   = SF & ev_take & (|ev_bad);
    assign o.f_cdc    = ev_wrong | (|rail_flt);
    assign o.f_cdc_ix = low_idx(80'({rail_flt, ev_wrong, 1'b0}));
  end else begin : g_sync
    assign rail_flt = 4'd0;
    assign cfg_busy = 1'b0;
    assign {x.cfg_req_t, x.ev_ack_t, x.srst_req, x.bg_req_t} = 4'h0;
    assign {x.cfg_req_n, x.ev_ack_n, x.srst_req_n, x.bg_req_n} = 4'hF;
    assign xh.cfg_pay = pay_now;
    assign xh.cfg_par = SF ? par_now : 5'h1F;
    assign xh.cfg_now = cfg_acc;
    assign {alert_hold, alert_sync} = 2'b00;
    assign xh.ev_ack  = 1'b0;
    assign srst_busy  = 1'b0;
    assign swrst      = srst_go;
    assign xh.swrst   = srst_go;
    assign ev_take    = |sh.ev.acc;
    assign ev         = sh.ev;
    assign xh.ttx_snap   = 6'd0;
    assign xh.ttx_snap_p = 1'b0;
    assign {x_stall, clkmon_lost, clk_lost, x_act} = 4'b0000;
    assign o.f_cdc    = 1'b0;
    assign o.f_cdc_ix = 8'd0;
  end

  // ==== parity of the control flops ====
  if (SF) begin : g_fsm
    logic r_d_p, d_err;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)                                      r_d_p <= 1'b1;
      else if ({sw_act, dma_act} != {r_sw_d, r_dma_d}) r_d_p <= sw_act ^ dma_act;
    assign d_err      = r_sw_d ^ r_dma_d ^ r_d_p;
    assign o.f_fsm    = (|dma_sp_err) | d_err;
    assign o.f_fsm_ix = (|dma_sp_err) ? {6'b000011, 2'(low_idx(80'(dma_sp_err)))} : 8'd13;
  end else begin : g_nfsm
    assign o.f_fsm = 1'b0;
    assign o.f_fsm_ix = 8'd0;
  end
endmodule
