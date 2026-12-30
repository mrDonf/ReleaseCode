//------------------------------------------------------------------------------
// i2c_core_i : everything that runs on clk_i and is duplicated by the lockstep: filters, bus monitor,
//              engines, PEC, SMBus, wake-up, output stage, engine side of the FIFOs, effective copies
//              of the X2 registers, clk_i halves of the blocks across the clock boundary (14).
//------------------------------------------------------------------------------
module i2c_core_i
  import apb_i2c_pkg::*;
#(
  parameter int FIFO_DEPTH = 16, parameter int TFIFO_DEPTH = 16,
  parameter logic [23:0] DEVID_RST = '0,
  parameter bit SMBUS_EN = 1'b1, parameter bit ARP_EN = 1'b1, parameter bit ASYNC = 1'b1,
  parameter int CG_MODE = 1, parameter int SAFETY_LVL = 0
) (
  input  logic       clk, rst_n,
  input  ci_in_t     i,
  input  p2i_t       s,                                    // synchronized (ASYNC = 1) or direct
  input  p2i_hold_t  sh,
  input  cfg_x1_t    x1_i,
  output ci_out_t    o,
  output i2p_t       x,                                    // flops that cross to clk_p
  output i2p_hold_t  xh
);
  localparam bit SF = (SAFETY_LVL != 0);

  // group clocks and, for CG_MODE = 0, the enables that every flop of the group ANDs in (15.2)
  logic clk_bus, clk_ctrl, clk_tgt, clk_smb, clk_rxm, l1_bus, l1_ctrl, l1_tgt, l1_smb, l1_rxm;

  // ==========================================================================
  // Configuration and soft reset arriving from clk_p
  // ==========================================================================
  logic [15:0][31:0] c;                                    // effective value of the X2 registers, by X_*
  logic [15:0][3:0]  cp;
  logic        cfg_ap, cfg_go, cfg_bad, swrst, drain_busy, cg_dis, req_s, ev_ack_s;
  logic [3:0]  cidx, cstb;
  logic [31:0] cdat;
  logic        abort_clr, busclr_clr, smbrst_clr, alert_req_clr, arp_addr_we, arp_addr_en, adr0_lock;
  logic [6:0]  arp_addr;
  logic [1:0]  rail_flt;                                   // reported with INFO 2 (cfg), 3 (ev)
  logic        rail_flt_s, rail_flt_b, bg_req_s, srst_req_s, srst_start;
  assign {cidx, cstb, cdat} = sh.cfg_pay;
  assign cfg_bad = SF & ({~^{cidx, cstb}, odd4(cdat)} != sh.cfg_par);
  assign cfg_ap  = cfg_go & ~cfg_bad;

  // effective copies: existing bits and reset values
  function automatic logic [31:0] xm(input int k);
    case (k)
      X_CTRL:     return 32'h0007_001F;
      X_TADDR:    return 32'h0000_FFFF;
      X_TCFG:     return 32'h0000_FFFF;
      X_HSCFG:    return 32'h0000_0007;
      X_FILTER:   return 32'h0000_FFFF;
      X_TIMEOUT:  return 32'h80FF_FFFF;
      X_DEVID:    return 32'h00FF_FFFF;
      X_SMBALERT: return SMBUS_EN ? 32'h1 : 32'h0;
      X_WAKECTRL: return 32'h0000_001F;
      X_CLKGATE:  return 32'h0000_0001;
      X_SFCTRL:   return SF ? 32'h0000_003C : 32'h0;
      X_SFTEST:   return SF ? 32'h0000_0002 : 32'h0;
      default:    return 32'h0;
    endcase
  endfunction
  function automatic logic [31:0] xr(input int k);
    case (k)
      X_HSCFG:   return 32'h0000_0001;
      X_FILTER:  return 32'h0000_0105;
      X_TIMEOUT: return 32'h0035_67E0;
      X_DEVID:   return {8'h0, DEVID_RST};
      default:   return 32'h0;
    endcase
  endfunction

  if (ASYNC) begin : g_async
    // ---- soft reset (14.5) ----
    logic r_srst_ack, r_srst_ack_n;
    i2c_sf_rail #(.SF(SF)) u_r2 (.clk, .rst_n, .s_t(s.srst_req), .s_n(s.srst_req_n), .inj(1'b0), .x_s(srst_req_s), .flt(rail_flt_s));
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)                       {r_srst_ack, r_srst_ack_n} <= 2'b01;
      else if (srst_req_s ^ r_srst_ack) {r_srst_ack, r_srst_ack_n} <= {srst_req_s, ~srst_req_s};
    assign swrst       = srst_req_s | r_srst_ack;
    assign srst_start  = srst_req_s & ~r_srst_ack;
    assign x.srst_ack   = r_srst_ack;
    assign x.srst_ack_n = r_srst_ack_n;

    // ---- configuration writes (14.2) ----
    logic r_done, r_ack_t, r_ack_n, done_nxt, ack_nxt;
    i2c_sf_rail #(.SF(SF)) u_r0 (.clk, .rst_n, .s_t(s.cfg_req_t), .s_n(s.cfg_req_n), .inj(1'b0), .x_s(req_s), .flt(rail_flt[0]));
    assign cfg_go   = (req_s ^ r_done) & ~drain_busy & ~swrst;
    assign done_nxt = ~swrst & (r_done ^ cfg_go);
    assign ack_nxt  = ~swrst & (drain_busy ? r_ack_t : r_done);
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)                                        {r_done, r_ack_t, r_ack_n} <= 3'b001;
      else if ({done_nxt, ack_nxt} != {r_done, r_ack_t}) {r_done, r_ack_t, r_ack_n} <= {done_nxt, ack_nxt, ~ack_nxt};
    if (SAFETY_LVL == 2) begin : g_dly                     // the second copy loads the payload 2 cycles later
      logic [1:0] r_t, r_n, t_nxt;
      assign t_nxt = {2{~swrst}} & {r_t[0], r_ack_t};
      always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)            {r_t, r_n} <= 4'b0011;
        else if (t_nxt != r_t) {r_t, r_n} <= {t_nxt, ~t_nxt};
      assign x.cfg_ack_t = r_t[1];
      assign x.cfg_ack_n = r_n[1];
    end else begin : g_ndly
      assign x.cfg_ack_t = r_ack_t;
      assign x.cfg_ack_n = r_ack_n;
    end

    // ---- background check of the clock (14.6) ----
    logic r_bg_t, r_bg_n;
    i2c_sf_rail #(.SF(SF)) u_r3 (.clk, .rst_n, .s_t(s.bg_req_t), .s_n(s.bg_req_n), .inj(1'b0), .x_s(bg_req_s), .flt(rail_flt_b));
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)                 {r_bg_t, r_bg_n} <= 2'b01;
      else if (bg_req_s ^ r_bg_t) {r_bg_t, r_bg_n} <= {bg_req_s, ~bg_req_s};
    assign x.bg_ack_t = r_bg_t;
    assign x.bg_ack_n = r_bg_n;

    // ---- effective copies: one unit per byte lane, loaded only by a write of that lane ----
    logic             clk_cfi, l1_cfi, wr_ctrl, wr_adr0, wr_alert;
    logic [2:0]       req_set;
    logic [15:0]      sel;
    logic [63:0]      lane_en, ck_lane;
    logic [63:0][7:0] lane_d;
    i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_cfi (.clk_i(clk), .en_i(cfg_ap | arp_addr_we | alert_req_clr | abort_clr | busclr_clr | smbrst_clr | swrst),
      .cg_dis_i(cg_dis), .clk_o(clk_cfi), .l1_o(l1_cfi));
    i2c_cg_tree #(.CG_MODE(CG_MODE), .N(64)) u_cg_tree (.clk_i(clk_cfi), .cg_dis_i(cg_dis), .en_i(lane_en), .clk_o(ck_lane));
    assign sel      = {15'd0, cfg_ap} << cidx;
    assign wr_ctrl  = sel[X_CTRL] & cstb[0];
    assign wr_adr0  = sel[X_TADDR] & cstb[0] & ~adr0_lock & ~arp_addr_we;
    assign wr_alert = sel[X_SMBALERT] & cstb[0];
    assign req_set  = {3{sel[X_CTRL] & cstb[2]}} & cdat[18:16];
    for (genvar k = 0; k < 16; k++) begin : g_x2
      localparam logic [31:0] XM = xm(k);
      localparam logic [31:0] XR = xr(k);
      for (genvar l = 0; l < 4; l++) begin : g_l
        localparam int         N = 4*k + l;
        localparam logic [7:0] M = XM[8*l +: 8];
        localparam logic [7:0] R = XR[8*l +: 8] & M;
        logic [7:0] q;
        assign q = c[k][8*l +: 8];
        // ---- enable and next value ----
        if (M == 8'h00) begin : g_none
          assign lane_en[N] = 1'b0;
          assign lane_d[N]  = 8'h00;
        end else if (k == X_CTRL && l == 0) begin : g_en         // CTRL[4:3] written together with SWRST are taken
          assign lane_en[N] = wr_ctrl | (swrst & (|q[2:0])) | (srst_start & cstb[0] & ~cfg_bad);
          assign lane_d[N]  = {3'd0, srst_req_s & ~(srst_start & cstb[0] & ~cfg_bad) ? q[4:3] : cdat[4:3], cdat[2:0] & {3{~swrst}}};
        end else if (k == X_CTRL && l == 2) begin : g_req        // set by software, cleared by hardware or a soft reset
          assign lane_en[N] = (lane_d[N][2:0] != q[2:0]);
          assign lane_d[N]  = {5'd0, {3{~swrst}} & ((q[2:0] & ~{smbrst_clr, busclr_clr, abort_clr}) | req_set)};
        end else if (k == X_TADDR && l == 0) begin : g_adr0      // the ARP block has priority
          assign lane_en[N] = arp_addr_we | wr_adr0;
          assign lane_d[N]  = arp_addr_we ? {arp_addr_en, arp_addr_en ? arp_addr : q[6:0]} : cdat[7:0];
        end else if (k == X_SMBALERT) begin : g_alert
          assign lane_en[N] = (lane_d[N][0] != q[0]);
          assign lane_d[N]  = {7'd0, ~swrst & ~alert_req_clr & (wr_alert ? cdat[0] : q[0])};
        end else begin : g_plain
          assign lane_en[N] = sel[k] & cstb[l] & ((k != X_SFTEST) | ~c[X_CTRL][0]);
          assign lane_d[N]  = cdat[8*l +: 8] & M;
        end
        // ---- flops ----
        if (M != 8'h00) begin : g_r
          logic [7:0] r_q;
          always_ff @(posedge ck_lane[N] or negedge rst_n)
            if (!rst_n)         r_q <= R;
            else if (l1_cfi)
              if (lane_en[N])   r_q <= lane_d[N];
          assign c[k][8*l +: 8] = r_q & M;
        end else begin : g_z
          assign c[k][8*l +: 8] = 8'h00;
        end
        if (SF && M != 8'h00) begin : g_p
          logic r_p;
          always_ff @(posedge ck_lane[N] or negedge rst_n)
            if (!rst_n)         r_p <= ~^R;
            else if (l1_cfi)
              if (lane_en[N])   r_p <= ~^lane_d[N];
          assign cp[k][l] = r_p;
        end else begin : g_np
          assign cp[k][l] = 1'b1;
        end
      end
    end
`ifdef CG_CHECK
    a_cg_cfi: assert property (@(posedge clk) disable iff (!rst_n) (|lane_en) |-> l1_cfi);
`endif
  end else begin : g_sync
    assign swrst    = sh.swrst;
    assign cfg_go   = sh.cfg_now;
    assign c        = sh.x2;
    assign cp       = sh.x2_p;
    assign rail_flt = 2'b00;
    assign {rail_flt_s, rail_flt_b, bg_req_s, srst_req_s, srst_start, req_s} = 6'b0;
    assign {x.cfg_ack_t, x.srst_ack, x.bg_ack_t}       = 3'b000;
    assign {x.cfg_ack_n, x.srst_ack_n, x.bg_ack_n}     = 3'b111;
  end

  // ---- decode of the configuration ----
  logic cfg_en, cfg_ctrl_en, cfg_tgt_en, core_en, r_core_en_d, ufm, smbus_on, sw_flush_cmd, sw_flush_ttx, tack_wr;
  logic [4:0] wake_w1c;
  cfg_x1_t x1;
  assign cfg_en      = c[X_CTRL][0];
  assign cfg_ctrl_en = c[X_CTRL][1];
  assign cfg_tgt_en  = c[X_CTRL][2];
  assign core_en     = cfg_en & ~swrst & ~i.safe;
  assign x1          = core_en ? x1_i : '0;                // X1 values are used only while the core is enabled
  assign ufm         = x1.ufm_en;
  assign smbus_on    = SMBUS_EN & x1.smbus;
  assign adr0_lock   = ARP_EN & cfg_en & x1_i.smbus & ~x1_i.ufm_en & (x1_i.arp_mode == 2'd3);
  assign cg_dis      = c[X_CLKGATE][0];
  assign sw_flush_cmd = cfg_ap & (cidx == X_CTRL) & cstb[1] & cdat[8]  & ~swrst;
  assign sw_flush_ttx = cfg_ap & (cidx == X_CTRL) & cstb[1] & cdat[10] & ~swrst;
  assign tack_wr      = cfg_ap & (cidx == X_TACK) & cstb[0];
  assign wake_w1c     = (cfg_ap & (cidx == X_WAKESTAT) & cstb[0]) ? cdat[4:0] : 5'd0;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                      r_core_en_d <= 1'b0;
    else if (core_en ^ r_core_en_d)  r_core_en_d <= core_en;

  // ==========================================================================
  // Input filters
  // ==========================================================================
  logic scl_f, sda_f, alert_f, scl_rise, scl_fall, sda_rise, sda_fall, hs_active;
  logic [7:0] spklen;
  assign spklen = hs_active ? c[X_FILTER][15:8] : c[X_FILTER][7:0];
  i2c_in_filter #(.CG_MODE(CG_MODE)) u_scl_filt (.clk, .rst_n, .cg_dis, .din_s(i.scl_s), .spklen, .dout(scl_f), .rise(scl_rise), .fall(scl_fall));
  i2c_in_filter #(.CG_MODE(CG_MODE)) u_sda_filt (.clk, .rst_n, .cg_dis, .din_s(i.sda_s), .spklen, .dout(sda_f), .rise(sda_rise), .fall(sda_fall));
  if (SMBUS_EN) begin : g_alert
    i2c_in_filter #(.CG_MODE(CG_MODE)) u_alert_filt (.clk, .rst_n, .cg_dis, .din_s(i.alert_s), .spklen(c[X_FILTER][7:0]), .dout(alert_f), .rise(), .fall());
  end else begin : g_nalert
    assign alert_f = 1'b1;
  end

  // ==========================================================================
  // Bus monitor, engines, PEC, SMBus, wake-up
  // ==========================================================================
  logic start_det, stop_det, bus_busy, bus_free, tbuf_done, hs_det, bus_err, scl_tout, sda_tout, rstlow_done, idle_end;
  logic [3:0] bit_cnt;
  logic [20:0] sp;                                         // parity errors by group
  logic busclr, st_rst, st_idle, own_mc, owner, smbrst_act, ctrl_hold, ctrl_wait, wait_set, wait_drop;
  logic c_scl_oe, c_sda_oe, c_cs_en, t_scl_oe, t_sda_oe;
  logic text_tout, cext_tout, crc_zero, crc_nxt_zero, pec_exp_c, pec_exp_t;
  logic [7:0]  pec_byte, c_rx_data;
  logic [16:0] pec_stat;
  logic [23:0] cxfer;
  assign sp[15:12] = 4'd0;                                 // DMA channels, clk_p

  i2c_bus_mon #(.SF(SF), .CG_MODE(CG_MODE)) u_bus_mon (
    .clk(clk_bus), .rst_n, .l1_bus, .cg_dis, .en(core_en), .en_d(r_core_en_d), .busclr_active(busclr), .st_rst, .own_mc, .ufm,
    .tout_stop(x1.tout_stop), .sda_tout_en(x1.sda_tout_en), .rstlow(x1.rstlow), .tbuf(x1.tbuf), .idle_val(x1.idle_val),
    .tout_en(c[X_TIMEOUT][31]), .tout_val(c[X_TIMEOUT][23:0]), .scl_f, .sda_f, .scl_rise, .scl_fall, .sda_rise, .sda_fall,
    .start_det, .stop_det, .bus_busy, .bus_free, .tbuf_done, .hs_active, .hs_det, .bus_err, .scl_tout, .sda_tout, .rstlow_done,
    .idle_end, .bit_cnt, .sp_inj(i.inj_fsm[10:9]), .sp_err(sp[10:9]));

  logic        cmd_e, cmd_pop, cmd_flush, cmd_lock, crx_full, crx_push;
  logic [16:0] cmd_data;
  logic [9:0]  crx_wdata;
  logic ev_cmpl, ev_nack, ev_arb, ev_cmderr, ev_stall, ev_bcdone, ev_pec_c;
  logic [13:0] cstat_set;
  logic ck_f_pec, ck_begin_addr, ck_begin_ms;
  i2c_ctrl #(.SMBUS_EN(SMBUS_EN), .SF(SF), .CG_MODE(CG_MODE)) u_ctrl (
    .clk(clk_ctrl), .rst_n, .l1_ctrl, .cg_dis, .en(core_en), .en_d(r_core_en_d), .ctrl_en(cfg_ctrl_en), .hs_en(c[X_CTRL][3] & ~ufm), .sb_en(c[X_CTRL][4]), .ufm,
    .mcode(c[X_HSCFG][2:0]), .abort_req(c[X_CTRL][16]), .busclr_req(c[X_CTRL][17]), .smbrst_req(c[X_CTRL][18]),
    .smbus_on, .tout_stop(x1.tout_stop), .cfg_bc_early(x1.bc_early), .cfg_bc_rst(x1.bc_rst), .cfg_cmd_lock(x1.cmd_lock),
    .sw_flush_cmd, .soft_rst(swrst), .blk_max(x1.blk_max), .cfg_bft(x1.bft), .tout_val(c[X_TIMEOUT][23:0]),
    .tim_fs(x1.tim_fs), .tim_hs(x1.tim_hs), .cmd_empty(cmd_e), .cmd_rdata(cmd_data), .cmd_pop, .cmd_flush, .cmd_lock,
    .crx_full, .crx_push, .crx_wdata, .scl_f, .sda_f, .stop_det, .bus_free, .hs_active, .scl_tout, .bus_err, .rstlow_done,
    .text_tout, .cext_tout, .pec_byte, .crc_zero, .pec_exp(pec_exp_c), .rx_data(c_rx_data), .scl_oe(c_scl_oe), .sda_oe(c_sda_oe), .cs_en(c_cs_en),
    .owner, .busclr_active(busclr), .hold(ctrl_hold), .ctrl_wait, .wait_set, .wait_drop, .st_idle, .st_rst, .own_mc,
    .smbrst_active(smbrst_act), .cxfer, .abort_clr, .busclr_clr, .smbrst_clr, .ev_cmpl, .ev_nack, .ev_arb, .ev_cmderr, .ev_stall,
    .ev_bcdone, .ev_pec_err(ev_pec_c), .cstat_set, .ck_f_pec, .ck_begin_addr, .ck_begin_ms,
    .sp_inj({i.inj_fsm[17], i.inj_fsm[4:0]}), .sp_err({sp[17], sp[4:0]}));

  logic t_owner, tgt_scl_tout, tgt_en;
  assign t_owner      = owner & ~o.lpbk;                   // loopback: the target answers its own controller
  assign tgt_scl_tout = scl_tout | rstlow_done;
  assign tgt_en       = cfg_tgt_en & ~(ufm & cfg_ctrl_en);
  logic [7:0]  t_rx_byte, sp_tx_byte;
  logic        addr_seen, ara_on, ara_rdy, arp_on, arp_rd_rdy, sp_rx_ack;
  logic        sp_ara, sp_arpw, sp_arpr, sp_addr, sp_rx, sp_tx_load, sp_nack, sp_lost, g_start, g_stop, g_idle, g_rel;
  logic        trx_free1, trx_free2, trx_push, ttx_e, ttx_pop, ttx_flush, rq_done, rq_fly, tx_ph_end, launch, idle_hs;
  logic [10:0] trx_wdata;
  logic [9:0]  ttx_data;
  logic        tgt_active, tgt_rw, tgt_hold, ackw, t_act;
  logic [15:0] txfer;
  logic [13:0] tstat;
  logic ev_tx_req, ev_taddr, ev_tstop, ev_ttx_done, ev_gc_swrst, ev_trx_ovf, ev_ttx_unf, ev_tack_req, ev_tarb, ev_quick, ev_pec_t, ev_own, ev_gc;
  logic [7:0]  ck_tx_val;
  logic        ck_ff, ck_tarb, ck_tg_tout, ck_trx_chk;
  i2c_tgt #(.ASYNC(ASYNC), .SF(SF), .CG_MODE(CG_MODE)) u_tgt (
    .clk(clk_tgt), .rst_n, .l1_tgt, .cg_dis, .en(core_en), .soft_rst(swrst), .tgt_en,
    .scl_f, .sda_f, .scl_rise, .scl_fall, .start_det, .stop_det, .bus_busy, .scl_tout(tgt_scl_tout), .idle_end,
    .ctrl_owner(t_owner), .text_tout, .hs_active, .ufm,
    .sl_addr({x1.taddr2[14:8], x1.taddr2[6:0], c[X_TADDR][14:8], c[X_TADDR][6:0]}),
    .sl_en({x1.taddr2[15], x1.taddr2[7], c[X_TADDR][15], c[X_TADDR][7]}),
    .tmask({x1.tmask[30:24], x1.tmask[22:16], x1.tmask[14:8], x1.tmask[6:0]}),
    .ta10(x1.ta10), .ta10_en(x1.ta10_en), .gc_en(c[X_TCFG][0]), .nostretch(c[X_TCFG][1] | ufm), .tnack(c[X_TCFG][2]),
    .devid_en(c[X_TCFG][3] & ~ufm), .aack(c[X_TCFG][4] & ~ufm), .ackctl(c[X_TCFG][5] & ~ufm), .quick_rd(c[X_TCFG][6] & ~ufm),
    .ttx_aclr(c[X_TCFG][7]), .smbus_on, .ackcnt(c[X_TCFG][15:8]), .devid(c[X_DEVID][23:0]),
    .tack_wr, .tack(cstb[1] ? cdat[15:8] : 8'd0), .tack_nack(cdat[0]), .tack_last(cdat[2]), .tack_pec(cdat[1]),
    .tim_fs(x1.tim_fs), .tim_hs(x1.tim_hs), .pec_byte, .crc_nxt_zero, .crc_zero, .rx_byte(t_rx_byte), .addr_seen, .pec_now(pec_exp_t),
    .ara_on, .ara_rdy, .arp_on, .arp_rd_rdy, .sp_rx_ack, .sp_tx_byte, .sp_ara, .sp_arpw, .sp_arpr, .sp_addr, .sp_rx, .sp_tx_load,
    .sp_nack, .sp_lost, .o_g_start(g_start), .o_g_stop(g_stop), .o_g_idle(g_idle), .o_g_rel(g_rel),
    .trx_free1, .trx_free2, .trx_push, .trx_wdata, .ttx_empty(ttx_e), .ttx_rdata(ttx_data), .ttx_pop, .ttx_flush, .rq_done, .rq_fly,
    .tx_ph_end, .launch, .idle_hs, .scl_oe(t_scl_oe), .sda_oe(t_sda_oe), .active(tgt_active), .rw(tgt_rw), .hold(tgt_hold), .ackw,
    .txfer, .tstat, .t_act_o(t_act), .ev_tx_req, .ev_taddr, .ev_tstop, .ev_ttx_done, .ev_gc_swrst, .ev_trx_ovf, .ev_ttx_unf,
    .ev_tack_req, .ev_tarb, .ev_quick, .ev_pec_err(ev_pec_t), .ev_addr_own(ev_own), .ev_addr_gc(ev_gc),
    .ck_tx_val, .ck_ff, .ck_tarb, .ck_tg_tout, .ck_trx_chk,
    .sp_inj({i.inj_fsm[18], i.inj_fsm[8:5]}), .sp_err({sp[18], sp[8:5]}));

  logic       ev_ara_done, ar;
  logic [4:0] ev_arp;
  if (SMBUS_EN) begin : g_smb
    logic crc_z, crc_nz;
    i2c_pec #(.SF(SF), .CG_MODE(CG_MODE)) u_pec (
      .clk(clk_bus), .rst_n, .l1_bus, .cg_dis, .soft_rst(swrst), .en(core_en), .start_det, .scl_rise, .scl_fall, .sda_f, .bit_cnt,
      .rx_byte(t_rx_byte), .ctrl_byte(c_rx_data), .addr_seen, .zone_pec(x1.zone_pec), .pec_exp(pec_exp_c | pec_exp_t), .stat_ctrl(ev_pec_c), .stat_tgt(ev_pec_t),
      .pec_byte, .crc_zero(crc_z), .crc_nxt_zero(crc_nz), .pec_stat, .sp_inj(i.inj_fsm[19]), .sp_err(sp[19]));
    assign crc_zero     = crc_z;
    assign crc_nxt_zero = crc_nz;
    i2c_smb #(.ARP_EN(ARP_EN), .SF(SF), .CG_MODE(CG_MODE)) u_smb (
      .clk(clk_smb), .rst_n, .l1_smb, .cg_dis, .soft_rst(swrst), .en(smbus_on), .ufm, .scl_f, .scl_fall, .start_det, .stop_det, .bus_busy, .idle_end,
      .bit_cnt, .ctrl_own(owner), .ctrl_scl_oe(c_scl_oe), .ctrl_hold, .tgt_scl_oe(t_scl_oe),
      .text_en(x1.text_en), .cext_en(x1.cext_en), .lim_text(x1.tlow_text), .lim_cext(x1.tlow_cext),
      .ara_en(x1.ara_en), .ara_pec(x1.ara_pec), .arp_mode(x1.arp_mode), .pta(x1.arp_pta), .def_en(x1.arp_def_en),
      .def_addr(x1.arp_def_addr), .udid(x1.udid), .taddr0(c[X_TADDR][6:0]), .taddr0_en(c[X_TADDR][7]), .alert_req(c[X_SMBALERT][0]),
      .rx_byte(t_rx_byte), .pec_byte, .crc_nxt_zero, .ara_on, .ara_rdy, .arp_on, .arp_rd_rdy, .sp_rx_ack, .sp_tx_byte,
      .sp_ara, .sp_arpw, .sp_arpr, .sp_addr, .sp_rx, .sp_tx_load, .sp_nack, .sp_lost, .g_start, .g_stop, .g_idle, .g_rel,
      .text_tout, .cext_tout, .ev_ara_done, .alert_req_clr, .ev_arp, .ar, .arp_addr_we, .arp_addr_en, .arp_addr,
      .sp_inj(i.inj_fsm[11]), .sp_err(sp[11]));
  end else begin : g_nsmb
    assign {pec_byte, pec_stat, crc_zero, crc_nxt_zero, sp[19], sp[11]} = '0;
    assign {ara_on, ara_rdy, arp_on, arp_rd_rdy, sp_rx_ack, sp_tx_byte, text_tout, cext_tout} = '0;
    assign {ev_ara_done, alert_req_clr, ev_arp, ar, arp_addr_we, arp_addr_en, arp_addr} = '0;
  end

  logic [4:0] wake;
  logic       alert_low;
  i2c_wake #(.SMBUS_EN(SMBUS_EN), .SF(SF), .CG_MODE(CG_MODE)) u_wake (
    .clk, .rst_n, .cg_dis, .soft_rst(swrst), .core_en, .ev_addr_own(ev_own), .ev_addr_gc(ev_gc), .start_free(start_det & ~bus_busy),
    .ev_smb(sp_ara | sp_arpw | sp_arpr), .wake_ctrl(c[X_WAKECTRL][4:0]), .w1c(wake_w1c), .tgt_en(cfg_tgt_en), .smbus_on,
    .alert_oe_cfg(x1.alert_oe), .alert_req(c[X_SMBALERT][0]), .alert_f, .wake, .wakeup(o.wakeup), .alert_oe(o.alert_oe), .alert_low,
    .sp_inj(i.inj_fsm[16]), .sp_err(sp[16]));

  // ==========================================================================
  // FIFOs, engine side
  // ==========================================================================
  logic cmd_empty, ttx_empty, cmd_drain, ttx_drain, cmd_disc, cmd_ce, cmd_ue, ttx_ce, ttx_ue, cmd_re, ttx_re, cmd_chg, ttx_chg;
  logic [3:0] ptr_err;                                     // {TRX, CRX, TTX, CMD}
  logic [5:0] crx_lvl_w, trx_lvl_w;
  logic       trx_full;
  i2c_fifo_rside #(.DEPTH(FIFO_DEPTH), .ASYNC(ASYNC), .SF(SF), .CG_MODE(CG_MODE)) u_cmd_r (.clk(clk_ctrl), .rst_n, .l1_grp(l1_ctrl), .cg_dis, .srst(swrst),
    .pop(cmd_pop), .flush(cmd_flush | sw_flush_cmd), .discard(cmd_lock), .flush_to(1'b0), .flush_ptr(6'd0), .wgray_s(s.cmd_wg),
    .wbin_nxt(sh.cmd_wbin_nxt), .mpos_en(1'b0), .marks(32'd0), .re(cmd_re), .empty(cmd_empty), .drain(cmd_drain), .ptr_chg(cmd_chg),
    .disc_step(cmd_disc), .rbin(o.cmd_rb), .rgray(x.cmd_rg), .level(), .mpos(), .inj_p(i.inj_ptr[0]), .ptr_err(ptr_err[0]));
  i2c_fifo_rside #(.DEPTH(TFIFO_DEPTH), .ASYNC(ASYNC), .SF(SF), .CG_MODE(CG_MODE)) u_ttx_r (.clk(clk_tgt), .rst_n, .l1_grp(l1_tgt), .cg_dis, .srst(swrst),
    .pop(ttx_pop), .flush(ttx_flush | sw_flush_ttx), .discard(1'b0), .flush_to(ASYNC & rq_done), .flush_ptr(sh.ttx_snap), .wgray_s(s.ttx_wg),
    .wbin_nxt(sh.ttx_wbin_nxt), .mpos_en(1'b0), .marks(32'd0), .re(ttx_re), .empty(ttx_empty), .drain(ttx_drain), .ptr_chg(ttx_chg),
    .disc_step(), .rbin(o.ttx_rb), .rgray(x.ttx_rg), .level(), .mpos(), .inj_p(i.inj_ptr[1]), .ptr_err(ptr_err[1]));
  i2c_fifo_wside #(.DEPTH(FIFO_DEPTH), .SF(SF), .CG_MODE(CG_MODE)) u_crx_w (.clk(clk_rxm), .rst_n, .l1_grp(l1_rxm), .cg_dis, .srst(swrst), .push(crx_push), .rgray_s(s.crx_rg),
    .we(o.crx_we), .wbin(o.crx_wb), .wbin_nxt(xh.crx_wbin_nxt), .wgray(x.crx_wg), .full(crx_full), .level(crx_lvl_w),
    .inj_p(i.inj_ptr[2]), .ptr_err(ptr_err[2]));
  i2c_fifo_wside #(.DEPTH(TFIFO_DEPTH), .SF(SF), .CG_MODE(CG_MODE)) u_trx_w (.clk(clk_rxm), .rst_n, .l1_grp(l1_rxm), .cg_dis, .srst(swrst), .push(trx_push), .rgray_s(s.trx_rg),
    .we(o.trx_we), .wbin(o.trx_wb), .wbin_nxt(xh.trx_wbin_nxt), .wgray(x.trx_wg), .full(trx_full), .level(trx_lvl_w),
    .inj_p(i.inj_ptr[3]), .ptr_err(ptr_err[3]));
  assign trx_free1  = ~trx_full;
  assign trx_free2  = (trx_lvl_w <= 6'(TFIFO_DEPTH - 2));
  assign o.crx_mark = crx_wdata[8];
  assign o.trx_mark = (trx_wdata[9:8] == TAG_STOP);
  assign drain_busy = cmd_drain | ttx_drain | rq_fly;

  if (SF) begin : g_ecc
    logic [5:0]  crx_chk, trx_chk;
    logic [16:0] em;
    logic        r_cmd_seen, r_ttx_seen, snap_err;
    assign em = i.inj_ue ? (17'd3 << i.inj_bit) : (17'd1 << i.inj_bit);
    i2c_sf_edc #(.W(17)) u_cmd_dec (.data_i(i.cmd_rd[16:0]), .ptr_i(o.cmd_rb), .chk_i(i.cmd_rd[22:17]), .chk_o(), .data_o(cmd_data), .ce(cmd_ce), .ue(cmd_ue));
    i2c_sf_edc #(.W(10)) u_ttx_dec (.data_i(i.ttx_rd[9:0]),  .ptr_i(o.ttx_rb), .chk_i(i.ttx_rd[15:10]), .chk_o(), .data_o(ttx_data), .ce(ttx_ce), .ue(ttx_ue));
    i2c_sf_edc #(.W(10)) u_crx_enc (.data_i(crx_wdata), .ptr_i(o.crx_wb), .chk_i(6'd0), .chk_o(crx_chk), .data_o(), .ce(), .ue());
    i2c_sf_edc #(.W(11)) u_trx_enc (.data_i(trx_wdata), .ptr_i(o.trx_wb), .chk_i(6'd0), .chk_o(trx_chk), .data_o(), .ce(), .ue());
    assign o.crx_wd = {crx_chk, crx_wdata} ^ (i.inj_ecc[0] ? em[15:0] : 16'd0);
    assign o.trx_wd = {trx_chk, trx_wdata} ^ (i.inj_ecc[1] ? em : 17'd0);
    // an entry that cannot be corrected is not shown to the engine
    logic cmd_bad, ttx_bad;
    assign cmd_bad  = ~cmd_empty & cmd_ue;
    assign ttx_bad  = ~ttx_empty & ttx_ue;
    assign cmd_e    = cmd_empty | cmd_bad;
    assign ttx_e    = ttx_empty | ttx_bad;
    assign snap_err = ASYNC & rq_done & (^{sh.ttx_snap, sh.ttx_snap_p});
    logic [1:0] seen_nxt;
    assign seen_nxt = {cmd_bad & ~cmd_chg, ttx_bad & ~ttx_chg};
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)                                    {r_cmd_seen, r_ttx_seen} <= 2'b00;
      else if (seen_nxt != {r_cmd_seen, r_ttx_seen}) {r_cmd_seen, r_ttx_seen} <= seen_nxt;
    // CMD before TTX before the pointers; pointer errors in the order CMD, TTX, CRX, TRX
    logic       cmd_new, ttx_new, cmd_fix, ttx_fix, ptr_new;
    logic [3:0] ptr_bad;
    logic [4:0] cmd_row, ttx_row;
    assign cmd_row = 5'(o.cmd_rb & 6'(FIFO_DEPTH-1));
    assign ttx_row = 5'(o.ttx_rb & 6'(TFIFO_DEPTH-1));
    // in a soft reset the read pointers are 0 before the write pointers of clk_p: the head is an old row, not a fault
    assign cmd_new = cmd_bad & ~r_cmd_seen & ~swrst;
    assign ttx_new = ttx_bad & ~r_ttx_seen & ~cmd_new & ~swrst;
    assign cmd_fix = cmd_re & cmd_ce;
    assign ttx_fix = ttx_re & ttx_ce;
    assign ptr_bad = ptr_err | {2'b00, snap_err, 1'b0};
    assign ptr_new = (|ptr_bad) & ~cmd_new & ~ttx_new;
    assign o.f_ue    = (|ptr_bad) | cmd_new | ttx_new;
    assign o.f_ue_ix = ({8{cmd_new}} & {cmd_row, 3'd0}) | ({8{ttx_new}} & {ttx_row, 3'd2})
                     | ({8{ptr_new}} & {6'd1, ptr_bad[0] ? 2'd0 : ptr_bad[1] ? 2'd2 : ptr_bad[2] ? 2'd1 : 2'd3});
    assign o.f_ce    = cmd_fix | ttx_fix;
    assign o.f_ce_ix = ({8{cmd_fix}} & {cmd_row, 3'd0}) | ({8{ttx_fix & ~cmd_fix}} & {ttx_row, 3'd2});
  end else begin : g_necc
    assign cmd_data = i.cmd_rd[16:0];
    assign ttx_data = i.ttx_rd[9:0];
    assign cmd_e    = cmd_empty;
    assign ttx_e    = ttx_empty;
    assign o.crx_wd = {6'd0, crx_wdata};
    assign o.trx_wd = {6'd0, trx_wdata};
    assign {cmd_ce, cmd_ue, ttx_ce, ttx_ue} = 4'b0;
    assign {o.f_ue, o.f_ue_ix, o.f_ce, o.f_ce_ix} = '0;
  end

  // ==========================================================================
  // Output stage (11.1)
  // ==========================================================================
  logic r_scl_oe, r_sda_oe, r_cs_en, r_hs_mode, r_pp_en, scl_n, sda_n, cs_n, hs_n, pp_n, out_chg;
  assign scl_n = cfg_en ? (c_scl_oe | (t_scl_oe & ~t_owner)) : (s.ovrd[0] & ~s.ovrd[1]);
  assign sda_n = cfg_en ? (c_sda_oe | (t_sda_oe & ~t_owner)) : (s.ovrd[0] & ~s.ovrd[2]);
  assign cs_n  = cfg_en & c_cs_en & ~scl_n;
  assign hs_n  = cfg_en & hs_active;
  assign pp_n  = cfg_en & ufm & (cfg_ctrl_en | owner);
  assign out_chg = ({scl_n, sda_n, cs_n, hs_n, pp_n} != {r_scl_oe, r_sda_oe, r_cs_en, r_hs_mode, r_pp_en});
  logic ck_out;
  i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_out (.clk_i(clk_bus), .cg_dis_i(cg_dis), .en_i(out_chg), .clk_o(ck_out));
  always_ff @(posedge ck_out or negedge rst_n)
    if (!rst_n)       {r_scl_oe, r_sda_oe, r_cs_en, r_hs_mode, r_pp_en} <= 5'd0;
    else if (l1_bus)
      if (out_chg)    {r_scl_oe, r_sda_oe, r_cs_en, r_hs_mode, r_pp_en} <= {scl_n, sda_n, cs_n, hs_n, pp_n};
  assign {o.scl_oe, o.sda_oe, o.cs_en, o.hs_mode, o.pp_en} = {r_scl_oe, r_sda_oe, r_cs_en, r_hs_mode, r_pp_en};

  // ==========================================================================
  // Clock gating (15.2)
  // ==========================================================================
  logic en_chg, en_bus, en_ctrl, en_tgt, en_smb, en_rxm;
  assign en_chg  = core_en ^ r_core_en_d;
  assign en_bus  = (core_en & (bus_busy | ~tbuf_done | ~scl_f | ~sda_f | scl_rise | scl_fall | sda_rise | sda_fall | st_rst))
                 | en_chg | out_chg | swrst;
  assign en_ctrl = ~st_idle | en_chg | (cfg_ctrl_en & ~cmd_e) | (|c[X_CTRL][18:16]) | swrst | sw_flush_cmd | cmd_drain
                 | (cmd_lock & (cmd_disc | (core_en & ~x1.cmd_lock)));
  assign en_tgt  = start_det | stop_det | idle_end | t_act | tgt_scl_tout | (~core_en & r_core_en_d) | swrst | sw_flush_ttx | ttx_drain;
  assign en_smb  = (smbus_on & (bus_busy | start_det)) | en_chg | swrst;
  assign en_rxm  = crx_push | trx_push | swrst;
  i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_bus  (.clk_i(clk), .en_i(en_bus), .cg_dis_i(cg_dis), .clk_o(clk_bus), .l1_o(l1_bus));
  i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_ctrl (.clk_i(clk), .en_i(en_ctrl), .cg_dis_i(cg_dis), .clk_o(clk_ctrl), .l1_o(l1_ctrl));
  i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_tgt  (.clk_i(clk), .en_i(en_tgt), .cg_dis_i(cg_dis), .clk_o(clk_tgt), .l1_o(l1_tgt));
  i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_smb  (.clk_i(clk), .en_i(en_smb), .cg_dis_i(cg_dis), .clk_o(clk_smb), .l1_o(l1_smb));
  i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_rxm  (.clk_i(clk), .en_i(en_rxm), .cg_dis_i(cg_dis), .clk_o(clk_rxm), .l1_o(l1_rxm));

  // ==========================================================================
  // Events and levels to clk_p (14.3, 14.7)
  // ==========================================================================
  evt_acc_t ev_now;
  evt_lat_t lat;
  always_comb begin
    ev_now = '0;
    ev_now.hw_ev[IR_CMPL]      = ev_cmpl;
    ev_now.hw_ev[IR_NACK]      = ev_nack;
    ev_now.hw_ev[IR_ARB_LOST]  = ev_arb;
    ev_now.hw_ev[IR_CMD_ERR]   = ev_cmderr;
    ev_now.hw_ev[IR_CMD_STALL] = ev_stall;
    ev_now.hw_ev[IR_BUSCLR]    = ev_bcdone;
    ev_now.hw_ev[IR_TX_REQ]    = ev_tx_req;
    ev_now.hw_ev[IR_TADDR]     = ev_taddr;
    ev_now.hw_ev[IR_TSTOP]     = ev_tstop;
    ev_now.hw_ev[IR_TTX_DONE]  = ev_ttx_done;
    ev_now.hw_ev[IR_GC_SWRST]  = ev_gc_swrst;
    ev_now.hw_ev[IR_HS_DET]    = hs_det;
    ev_now.hw_ev[IR_TRX_OVF]   = ev_trx_ovf;
    ev_now.hw_ev[IR_TTX_UNF]   = ev_ttx_unf;
    ev_now.hw_ev[IR_SCL_TOUT]  = scl_tout;
    ev_now.hw_ev[IR_BUS_ERR]   = bus_err;
    ev_now.hw_ev[IR_TACK_REQ]  = ev_tack_req;
    ev_now.hw_ev[IR_TARB_LOST] = ev_tarb;
    ev_now.hw_ev[IR_PEC_ERR]   = ev_pec_c | ev_pec_t;
    ev_now.hw_ev[IR_ARA_DONE]  = ev_ara_done;
    ev_now.hw_ev[IR_ARP]       = |ev_arp;
    ev_now.hw_ev[IR_TEXT_TOUT] = text_tout;
    ev_now.hw_ev[IR_CEXT_TOUT] = cext_tout;
    ev_now.hw_ev[IR_SDA_TOUT]  = sda_tout;
    ev_now.hw_ev[IR_QUICK]     = ev_quick;
    ev_now.cstat_set   = cstat_set;
    ev_now.arp_ev      = ev_arp;
    ev_now.clr         = {alert_req_clr, smbrst_clr, busclr_clr, abort_clr};
    ev_now.cmd_dma_clr = cmd_flush;
    ev_now.flt         = i.flt;
    ev_now.flt_info    = i.flt_info;
    lat.tstat     = tstat;
    lat.cxfer     = cxfer;
    lat.txfer     = txfer;
    lat.pec_stat  = pec_stat;
    lat.arp_state = {ar, c[X_TADDR][7:0]};
    if (~ASYNC & arp_addr_we) lat.arp_state[7:0] = {arp_addr_en, arp_addr_en ? arp_addr : c[X_TADDR][6:0]};
  end

  lvl_t lv;
  always_comb begin
    lv = '0;
    lv.alert_line = alert_low;
    lv.alert_req  = c[X_SMBALERT][0];
    lv.cmd_locked = cmd_lock;
    lv.wake       = wake;
    lv.devid_act  = tstat[10];
    {lv.sda_oe, lv.scl_oe, lv.sda_f, lv.scl_f} = {r_sda_oe, r_scl_oe, sda_f, scl_f};
    lv.smbrst_act = smbrst_act;
    lv.hs_act     = hs_active;
    lv.tgt_rw     = tgt_rw;
    lv.bus_busy   = bus_busy;
  end

  if (ASYNC) begin : g_evt
    evt_acc_t r_acc, acc_n;
    evt_pay_t r_pay;
    logic [19:0] r_par;
    logic r_any, any_nxt, r_req_t, r_req_n, ev_any, ev_pend, acc_en, lvl_en, pay_lost, ck_acc, ck_pay;
    logic r_ctrl_act, r_tgt_act, r_ctrl_wait, r_ctrl_hold, r_tgt_hold, r_tack_hold, r_busclr_act;
    logic [6:0] lvl_nxt;
    i2c_sf_rail #(.SF(SF)) u_r1 (.clk, .rst_n, .s_t(s.ev_ack_t), .s_n(s.ev_ack_n), .inj(1'b0), .x_s(ev_ack_s), .flt(rail_flt[1]));
    assign idle_hs = (r_req_t == ev_ack_s);
    assign launch  = r_any & idle_hs & ~swrst;
    assign ev_any  = |ev_now;

    // ---- u_acc: accumulator. A soft reset drops the events, but not the faults (SWRST does not affect SF_FSTAT).
    //      The faults of a payload that clk_p has not taken come back: sh.ev_ack has not changed since the request of
    //      the soft reset and is cleared only after r_srst_ack, so it can be read in the first cycle of the reset ----
    evt_acc_t    acc_old;
    logic [21:0] flt_back;
    assign pay_lost = srst_start & (r_req_t ^ sh.ev_ack);
    assign acc_en  = ev_any | launch | swrst;
    assign acc_old = r_acc & {$bits(evt_acc_t){~launch}};
    assign flt_back = flt_merge(r_pay.acc.flt & {14{pay_lost}}, r_pay.acc.flt_info, acc_old.flt, acc_old.flt_info);
    always_comb begin
      acc_n          = (acc_old | ev_now) & {$bits(evt_acc_t){~swrst}};
      {acc_n.flt, acc_n.flt_info} = flt_merge(flt_back[21:8], flt_back[7:0], ev_now.flt, ev_now.flt_info);
    end
    assign any_nxt = swrst ? (|acc_n.flt) : (ev_any | tx_ph_end | (r_any & ~launch));
    i2c_cg_tree #(.CG_MODE(CG_MODE), .N(2)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i({acc_en, launch}), .clk_o({ck_acc, ck_pay}));
    always_ff @(posedge ck_acc or negedge rst_n)
      if (!rst_n)      r_acc <= '0;
      else if (acc_en) r_acc <= acc_n;

    // ---- u_pay: payload, held until the acknowledge ----
    always_ff @(posedge ck_pay or negedge rst_n)
      if (!rst_n)      r_pay <= '0;
      else if (launch) r_pay <= '{acc: r_acc, lat: lat};
    if (SF) begin : g_par
      logic [19:0] r_par;
      always_ff @(posedge ck_pay or negedge rst_n)
        if (!rst_n)      r_par <= 20'hFFFFF;
        else if (launch) r_par <= ev_parity('{acc: r_acc, lat: lat}) ^ {19'd0, i.inj_pay};
      assign xh.ev_par = r_par;
    end else begin : g_npar
      assign xh.ev_par = 20'hFFFFF;
    end

    // ---- u_req: request toggle, two rails ----
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)                          {r_req_t, r_req_n} <= 2'b01;
      else if (launch | (swrst & r_req_t)) {r_req_t, r_req_n} <= {launch & ~r_req_t, ~launch | r_req_t};

    // ---- u_lvl: levels that must not run ahead of the events (14.7) ----
    assign ev_pend = ev_any | r_any | ~idle_hs;
    assign lvl_nxt = {owner | busclr | (r_ctrl_act & ev_pend), tgt_active | (r_tgt_act & ev_pend),
                      ~wait_drop & (wait_set | (r_ctrl_wait & ev_pend & ~owner)), ctrl_hold, tgt_hold, ackw, busclr & ~smbrst_act};
    assign lvl_en  = ({any_nxt, lvl_nxt} != {r_any, r_ctrl_act, r_tgt_act, r_ctrl_wait, r_ctrl_hold, r_tgt_hold, r_tack_hold, r_busclr_act});
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)      {r_any, r_ctrl_act, r_tgt_act, r_ctrl_wait, r_ctrl_hold, r_tgt_hold, r_tack_hold, r_busclr_act} <= '0;
      else if (lvl_en) {r_any, r_ctrl_act, r_tgt_act, r_ctrl_wait, r_ctrl_hold, r_tgt_hold, r_tack_hold, r_busclr_act} <= {any_nxt, lvl_nxt};
    assign x.ev_req_t = r_req_t;
    assign x.ev_req_n = r_req_n;
    assign xh.ev      = r_pay;
    always_comb begin
      x.lvl = lv;
      x.lvl.ctrl_act = r_ctrl_act;   x.lvl.tgt_act   = r_tgt_act;   x.lvl.ctrl_wait  = r_ctrl_wait;
      x.lvl.ctrl_hold = r_ctrl_hold; x.lvl.tgt_hold  = r_tgt_hold;  x.lvl.tack_hold  = r_tack_hold;
      x.lvl.busclr_act = r_busclr_act;
    end
    if (SF) begin : g_sp
      logic r_sp;
      always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)               r_sp <= 1'b0;
        else if (acc_en | lvl_en) r_sp <= ^{acc_en ? acc_n : r_acc, any_nxt, lvl_nxt};
      assign sp[20] = ^{r_acc, r_any, r_ctrl_act, r_tgt_act, r_ctrl_wait, r_ctrl_hold, r_tgt_hold, r_tack_hold, r_busclr_act} ^ r_sp ^ i.inj_fsm[20];
    end else begin : g_nsp
      assign sp[20] = 1'b0;
    end
  end else begin : g_nevt
    assign ev_ack_s   = 1'b0;
    assign idle_hs    = 1'b1;
    assign launch     = 1'b0;
    assign x.ev_req_t = 1'b0;
    assign x.ev_req_n = 1'b1;
    assign xh.ev      = '{acc: ev_now, lat: lat};
    assign xh.ev_par  = 20'd0;
    always_comb begin
      x.lvl = lv;
      x.lvl.ctrl_act = owner | busclr; x.lvl.tgt_act  = tgt_active; x.lvl.ctrl_wait = ctrl_wait;
      x.lvl.ctrl_hold = ctrl_hold;     x.lvl.tgt_hold = tgt_hold;   x.lvl.tack_hold = ackw;
      x.lvl.busclr_act = busclr & ~smbrst_act;
    end
    assign sp[20] = SF & i.inj_fsm[20];
  end
  assign xh.tack_data = t_rx_byte;

  // ==========================================================================
  // To the safety blocks
  // ==========================================================================
  assign o.cg_dis   = cg_dis;
  assign o.cfg_ap   = cfg_ap;
  assign o.launch   = launch;
  assign o.lpbk     = SF & c[X_SFTEST][1];
  assign o.bus_en   = c[X_SFCTRL][2];
  assign o.pad_en   = c[X_SFCTRL][3];
  assign o.wdg_en   = c[X_SFCTRL][4];
  assign o.clk_en   = c[X_SFCTRL][5];
  assign o.zone_pec = x1.zone_pec;
  if (SF) begin : g_bc
    assign o.bc = '{scl_f: scl_f, sda_f: sda_f, core_en: core_en, cfg_en: cfg_en, ovrd_en: s.ovrd[0], idle_end: idle_end, bus_busy: bus_busy,
                    scl_tout: scl_tout, tgt_scl_tout: tgt_scl_tout, hs_active: hs_active, ufm: ufm, smbus_on: smbus_on, bit_cnt: bit_cnt,
                    owner: owner, busclr: busclr, st_idle: st_idle, ctrl_scl_oe: c_scl_oe, busclr_req: c[X_CTRL][17], smbrst_req: c[X_CTRL][18],
                    cmd_pop: cmd_pop, cmd_rdata: cmd_data, f_pec: ck_f_pec, begin_addr: ck_begin_addr, begin_ms: ck_begin_ms,
                    pec_byte: pec_byte, ttx_pop: ttx_pop, tx_val: ck_tx_val, tgt_ff: ck_ff, tarb: ck_tarb, tg_tout: ck_tg_tout,
                    tgt_active: tgt_active, crx_push: crx_push, crx_byte: crx_wdata[7:0], trx_chk: ck_trx_chk, trx_byte: trx_wdata[7:0],
                    r_scl_oe: r_scl_oe, r_sda_oe: r_sda_oe};
  end else begin : g_nbc
    assign o.bc = '0;
  end
  if (SF) begin : g_flt
    logic [15:0] pe;
    logic [4:0]  cdc;                                      // {bg, srst, ev, cfg rails, payload}: INFO 5, 4, 3, 2, 0
    for (genvar k = 0; k < 16; k++) begin : g_pe
      assign pe[k] = (|(odd4(c[k]) ^ cp[k])) ^ i.inj_cfgi[k];
    end
    assign o.f_cfgi    = |pe;
    assign o.f_cfgi_ix = low_idx(80'(pe));
    assign o.f_fsm     = |sp;
    assign o.f_fsm_ix  = low_idx(80'(sp));
    // the payload is used by a configuration write (cfg_go) and at the start of a soft reset (CTRL[4:3])
    assign cdc         = {rail_flt_b, rail_flt_s, rail_flt[1], rail_flt[0], ASYNC & (cfg_go | srst_start) & cfg_bad};
    assign o.f_cdc     = |cdc;
    assign o.f_cdc_ix  = low_idx(80'({cdc[4:1], 1'b0, cdc[0]}));
  end else begin : g_nflt
    assign {o.f_cfgi, o.f_cfgi_ix, o.f_fsm, o.f_fsm_ix, o.f_cdc, o.f_cdc_ix} = '0;
  end
endmodule
