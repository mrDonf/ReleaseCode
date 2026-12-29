//------------------------------------------------------------------------------
// i2c_ctrl : controller engine (7). FSM, phase counter, byte engine, byte sequencer.
//------------------------------------------------------------------------------
module i2c_ctrl
  import apb_i2c_pkg::*;
#(parameter bit SMBUS_EN = 1'b1, parameter bit SF = 1'b0) (
  input  logic        clk, rst_n,               // clk: cg_ctrl
  // configuration
  input  logic        en, en_d, ctrl_en, hs_en, sb_en, ufm,
  input  logic [2:0]  mcode,
  input  logic        abort_req, busclr_req, smbrst_req,
  input  logic        smbus_on, tout_stop, cfg_bc_early, cfg_bc_rst, cfg_cmd_lock,
  input  logic        sw_flush_cmd, soft_rst,
  input  logic [7:0]  blk_max,
  input  logic [1:0]  cfg_bft,
  input  logic [23:0] tout_val,
  input  i2c_timing_t tim_fs, tim_hs,
  // FIFOs
  input  logic        cmd_empty,
  input  logic [16:0] cmd_rdata,
  output logic        cmd_pop, cmd_flush, cmd_lock,
  input  logic        crx_full,
  output logic        crx_push,
  output logic [9:0]  crx_wdata,
  // bus
  input  logic        scl_f, sda_f, stop_det, bus_free, hs_active, scl_tout, bus_err,
  input  logic        rstlow_done, text_tout, cext_tout,
  // PEC
  input  logic [7:0]  pec_byte,
  input  logic        crc_zero,
  output logic        pec_exp,
  // drive
  output logic        scl_oe, sda_oe, cs_en,
  // status
  output logic        owner, busclr_active, hold, ctrl_wait, wait_set, wait_drop,
  output logic        st_idle, st_rst, own_mc, smbrst_active,
  output logic [23:0] cxfer,
  output logic        abort_clr, busclr_clr, smbrst_clr,
  // events
  output logic        ev_cmpl, ev_nack, ev_arb, ev_cmderr, ev_stall, ev_bcdone, ev_pec_err,
  output logic [13:0] cstat_set,
  // to the bus checker
  output logic        ck_f_pec, ck_begin_addr, ck_begin_ms,
  // parity of the state flops: {group 17, group 4..0}
  input  logic [5:0]  sp_inj,
  output logic [5:0]  sp_err
);
  localparam logic [17:0] CNT_0 = 18'd2, CNT_1 = 18'd3;

  // ==== flops ====
  ctrl_state_t  r_state, state_n;
  ctrl_kind_t   r_kind, kind_n;
  ctrl_action_t r_action, action_n;
  xseq_t        r_xseq, xseq_n;
  logic [17:0]  r_cnt, cnt_n, r_wd_fs, r_wd_hs;
  logic [23:0]  r_bft_cnt, bft_cnt_n;
  logic [3:0]   r_bft_n, bft_n_n, r_bit_idx, bit_idx_n;
  logic [7:0]   r_byte, byte_n, r_blklen, blklen_n;
  logic [8:0]   r_xcnt, xcnt_n;
  logic [15:0]  r_bytes, bytes_n;
  logic [23:0]  r_cxfer, cxfer_n;
  logic r_tsel_hs, tsel_hs_n, r_low_seen, low_seen_n, r_sda_set, sda_set_n, r_sda_oe, sda_oe_n, r_sda_smp, sda_smp_n;
  logic r_abort_pend, abort_pend_n, r_tout_pend, tout_pend_n, r_dummy, dummy_n, r_stall, stall_n;
  logic r_cmd_stop, cmd_stop_n, r_cmd_nakok, cmd_nakok_n, r_rd_nack, rd_nack_n, r_dir_rd, dir_rd_n;
  logic r_x_stop, x_stop_n, r_x_nack, x_nack_n, r_x_pec, x_pec_n, r_is_pec, is_pec_n, r_quick, quick_n;
  logic r_bc_round, bc_round_n, r_smbrst, smbrst_n, r_bc_ret, bc_ret_n, r_cmd_lock, cmd_lock_n;

  // ==== layer 1: decode ====
  logic st_wait, st_sta, st_low, st_high, st_sr_h, st_sr_b, st_p_h, st_p_w, st_valid;
  logic busclr, own_bus, kind_rd, tx_kind, ack_bit, drives_bit, bit_val, rd_ack_pending, rd_nack_no_stop, no_arb;
  logic tsel_nxt, bc_rq, rst_rq, stop_now;
  logic [7:0] tx_byte;
  i2c_timing_t tim;

  assign st_idle  = (r_state == C_IDLE);
  assign st_wait  = (r_state == C_WAITBUS);
  assign st_sta   = (r_state == C_STA);
  assign st_low   = (r_state == C_LOW);
  assign st_high  = (r_state == C_HIGH);
  assign st_sr_h  = (r_state == C_SR_H);
  assign st_sr_b  = (r_state == C_SR_B);
  assign st_p_h   = (r_state == C_P_H);
  assign st_p_w   = (r_state == C_P_W);
  assign st_rst   = (r_state == C_RST);
  assign st_valid = (r_state <= C_RST);

  assign busclr   = (r_kind == K_BC) & ~st_idle;
  assign own_bus  = ~st_idle & ~st_wait & ~busclr;
  assign kind_rd  = (r_kind == K_RD);
  assign tx_kind  = ~kind_rd & (r_kind != K_BC);
  assign ack_bit  = r_bit_idx[3];
  assign drives_bit = ack_bit ? kind_rd : tx_kind;
  assign tx_byte  = (r_kind == K_MC) ? {5'b00001, mcode} : (r_kind == K_SB) ? 8'h01 : r_byte;
  assign bit_val  = ack_bit ? (kind_rd ? r_rd_nack : 1'b1) : (tx_kind ? tx_byte[3'd7 - r_bit_idx[2:0]] : 1'b1);
  assign rd_ack_pending  = (kind_rd & ~r_rd_nack) | ((r_kind == K_ADDR) & r_dir_rd & ~r_sda_smp);
  assign rd_nack_no_stop = kind_rd & r_rd_nack & ~r_cmd_stop;
  assign no_arb   = hs_active | ufm;
  assign tim      = r_tsel_hs ? tim_hs : tim_fs;
  assign bc_rq    = busclr_req & ~ufm;
  assign rst_rq   = smbrst_req & ~ufm;
  assign stop_now = r_abort_pend | ~ctrl_en;

  // ==== layer 2: phase counter ====
  logic [17:0] cnt_lim, cnt_inc, hd_load, cnt_sync;
  logic [15:0] thd_dat_nxt;
  logic cnt_hit, cnt_is0, scl_rose, hi_rose, hd_reached, low_see, low_done;
  always_comb begin
    cnt_lim = CNT_0;
    case (r_state)
      C_STA, C_SR_B: cnt_lim = {2'b0, min1(tim.thd_sta)} + 18'd1;
      C_LOW:         cnt_lim = r_sda_set ? {2'b0, tim.scl_low} : {2'b0, min1(tim.thd_dat)} + 18'd1;
      C_HIGH:        cnt_lim = (tim.scl_high[15:1] == 15'd0) ? 18'd2 : {2'b0, tim.scl_high};
      C_SR_H:        cnt_lim = {2'b0, min1(tim.tsu_sta)} + 18'd1;
      C_P_H:         cnt_lim = {2'b0, min1(tim.tsu_sto)} + 18'd1;
      C_P_W:         cnt_lim = r_tsel_hs ? r_wd_hs : r_wd_fs;
      default:       cnt_lim = CNT_0;
    endcase
  end
  assign cnt_hit     = (r_cnt == cnt_lim);
  assign cnt_inc     = cnt_hit ? r_cnt : r_cnt + 18'd1;
  assign cnt_is0     = (r_cnt == CNT_0);
  assign hd_load     = {2'b0, min1(tim.thd_dat)} + 18'd2;
  assign thd_dat_nxt = tsel_nxt ? tim_hs.thd_dat : tim_fs.thd_dat;
  assign cnt_sync    = (thd_dat_nxt[15:1] == 15'd0) ? CNT_0 : CNT_1;
  assign scl_rose    = scl_f & cnt_is0;
  assign hd_reached  = st_low & ~r_sda_set & ~scl_f & cnt_hit;
  assign low_see     = st_low & ~scl_f & ((r_cnt == {2'b0, tim.scl_low}) | (tim.scl_low[15:2] == 14'd0));
  assign low_done    = st_low & r_sda_set & ~scl_f & (cnt_hit | r_low_seen);

  // ==== layer 3: decisions ====
  logic g_tout, g_berr, run, t_rel, t_stop, t_abort, abort_acc, w_abort, w_flush, w_bc_go, w_rst_go, w_go, w_tout;
  logic i_bc_go, i_rst_go, i_rst_rej, i_bc_rej, i_go, i_err, i_abort, i_cmd, i_cmd_bad, bc_go, rst_go, bc_abort;
  logic busclr_rej, rst_rej, go_idle, go_wait, do_arb, rst_end;
  logic c_start, c_stop, c_read, c_nack, c_nakok, c_pec, c_cnt, c_blk, c_quick;
  assign {c_quick, c_blk, c_cnt, c_pec, c_nakok, c_nack, c_read, c_stop, c_start} = cmd_rdata[16:8];

  assign t_rel   = scl_tout & (~tout_stop | r_tout_pend | busclr);
  assign g_tout  = en & (own_bus | busclr) & t_rel;
  assign g_berr  = en & ~g_tout & bus_err & own_bus;
  assign run     = en & ~g_tout & ~g_berr;
  assign t_stop  = tout_stop & own_bus & ((scl_tout & ~r_tout_pend) | text_tout | cext_tout);
  assign t_abort = run & t_stop;

  assign abort_acc = run & own_bus & (abort_req | ~ctrl_en) & ~r_abort_pend;
  assign w_abort   = run & st_wait & (abort_req | ~ctrl_en);
  assign w_flush   = run & st_wait & ~w_abort & sw_flush_cmd;
  assign w_bc_go   = run & st_wait & ~w_abort & ~w_flush & bc_rq;
  assign w_rst_go  = run & st_wait & ~w_abort & ~w_flush & ~bc_rq & rst_rq;
  assign w_go      = run & st_wait & ~w_abort & ~w_flush & ~w_bc_go & ~w_rst_go & bus_free & scl_f & sda_f;

  assign i_bc_go   = run & st_idle & bc_rq & ctrl_en;
  assign i_bc_rej  = run & st_idle & bc_rq & ~ctrl_en;
  assign i_rst_go  = run & st_idle & ~bc_rq & rst_rq & ctrl_en;
  assign i_rst_rej = run & st_idle & rst_rq & ~ctrl_en;
  assign i_abort   = run & st_idle & ~bc_rq & ~rst_rq & abort_req;
  assign i_cmd     = run & st_idle & ctrl_en & ~cmd_empty & ~abort_req & ~bc_rq & ~rst_rq & ~sw_flush_cmd;
  assign i_cmd_bad = ~c_start | c_read | c_pec | c_cnt | c_blk | (c_quick & (~c_stop | ~cmd_rdata[0])) | (ufm & cmd_rdata[0]);
  assign i_go      = i_cmd & ~i_cmd_bad;
  assign i_err     = i_cmd & i_cmd_bad;
  assign bc_go     = i_bc_go | w_bc_go;
  assign rst_go    = i_rst_go | w_rst_go;
  assign bc_abort  = run & busclr & (abort_req | ~ctrl_en);
  assign busclr_rej = run & bc_rq & own_bus;
  assign rst_rej   = run & rst_rq & (own_bus | (busclr & ~r_smbrst));
  assign tsel_nxt  = hs_active & ~busclr & ~(bc_go | rst_go);

  // limit of the wait for a free bus, and of the START phase
  logic bft_on, bft_hit, sta_run, sta_miss;
  assign bft_on   = (cfg_bft != 2'd0);
  assign bft_hit  = st_wait & bft_on & (r_bft_cnt == 24'd1);
  assign w_tout   = run & bft_hit & (r_bft_n == 4'd0) & ~w_go & ~w_abort & ~w_flush & ~w_bc_go & ~w_rst_go;
  assign sta_run  = (st_sta | st_sr_b) & scl_f & sda_f & (r_bft_cnt != 24'd1);
  assign sta_miss = run & (st_sta | st_sr_b) & scl_f & sda_f & (r_bft_cnt == 24'd1);

  // START, Repeated START
  logic sta_end, sta_sync, sta_arb, srb_end, srb_sync, srb_arb, srh_end, srh_arb, srh_restart, begin_byte;
  assign sta_end     = run & st_sta & scl_f & ~sda_f & cnt_hit;
  assign sta_sync    = run & st_sta & ~scl_f & ~sda_f;
  assign sta_arb     = run & st_sta & ~scl_f & sda_f & ~no_arb;
  assign srb_end     = run & st_sr_b & scl_f & ~sda_f & cnt_hit;
  assign srb_sync    = run & st_sr_b & ~scl_f & ~sda_f;
  assign srb_arb     = run & st_sr_b & ~scl_f & sda_f & ~no_arb;
  assign srh_arb     = run & st_sr_h & ~no_arb & ((scl_f & ~sda_f) | (~scl_f & ~cnt_is0));
  assign srh_restart = run & st_sr_h & no_arb & ~scl_f & ~cnt_is0;
  assign srh_end     = run & st_sr_h & scl_f & cnt_hit & ~srh_arb;
  assign begin_byte  = sta_end | sta_sync | srb_end | srb_sync;

  // bit
  logic hi_arb, hi_done, hi_sync, bit_done, byte_done, smp_now, rx_shift, low_wait, low_setsda, low_end;
  assign hi_rose    = run & st_high & scl_rose;
  assign smp_now    = scl_rose ? sda_f : r_sda_smp;
  assign hi_arb     = run & st_high & scl_f & ~sda_f & drives_bit & bit_val & ~no_arb;
  assign hi_sync    = run & st_high & ~scl_f & ~cnt_is0 & ~no_arb;
  assign hi_done    = run & st_high & cnt_hit & (scl_f | ~cnt_is0) & ~hi_arb;
  assign bit_done   = hi_done | hi_sync;
  assign byte_done  = bit_done & ack_bit;
  assign rx_shift   = bit_done & ~ack_bit & kind_rd;
  assign low_wait   = run & st_low & (r_action == N_WAIT);
  assign low_setsda = run & st_low & (r_action != N_WAIT) & ~r_sda_set & hd_reached;
  assign low_end    = run & st_low & (r_action != N_WAIT) & r_sda_set & low_done;

  // STOP, bus clear, SMBus reset
  logic ph_end, ph_arb, ph_restart, pw_cmpl, pw_arb, qk_fall, wd_expired, bc_end;
  logic bc_early, bc_ok, bc_miss, bc_again, bc_fail, bc_to_rst, pw_bc_end;
  assign ph_arb     = run & st_p_h & ~scl_f & ~cnt_is0 & ~no_arb & ~busclr;
  assign ph_restart = run & st_p_h & ~scl_f & ~cnt_is0 & (no_arb | busclr);
  assign ph_end     = run & st_p_h & scl_f & cnt_hit;
  assign wd_expired = st_p_w & ~busclr & cnt_hit;
  assign bc_end     = st_p_w & busclr & cnt_hit;
  assign pw_cmpl    = run & st_p_w & ~busclr & stop_det;
  assign pw_arb     = run & st_p_w & ~busclr & ~stop_det & ((~scl_f & ~no_arb) | (wd_expired & (sda_f | ~r_quick)));
  assign qk_fall    = run & st_p_w & ~busclr & ~stop_det & scl_f & ~sda_f & wd_expired & r_quick;
  assign bc_early   = bit_done & (r_kind == K_BC) & cfg_bc_early & ~r_bc_round & smp_now;
  assign bc_ok      = run & st_p_w & busclr & (stop_det | (bc_end & sda_f));
  assign bc_miss    = run & st_p_w & busclr & ~stop_det & bc_end & ~sda_f;
  assign bc_again   = bc_miss & cfg_bc_early & ~r_bc_round & ~r_smbrst;
  assign bc_fail    = bc_miss & ~bc_again;
  assign bc_to_rst  = bc_fail & cfg_bc_rst & ~r_smbrst;
  assign pw_bc_end  = bc_ok | (bc_fail & ~bc_to_rst);
  assign go_wait    = en & r_bc_ret & ~sw_flush_cmd & ~bc_abort & (pw_bc_end | (g_tout & busclr));
  assign rst_end    = run & st_rst & rstlow_done;

  // end of a byte
  logic tx_ok, bd_tx, bd_rd, bd_nack, bd_tx_end, bd_dummy, bd_to_sr, bd_to_stop, bd_to_wait;
  assign tx_ok      = ~smp_now | r_cmd_nakok | ufm;
  assign bd_tx      = byte_done & ((r_kind == K_ADDR) | (r_kind == K_WR));
  assign bd_rd      = byte_done & kind_rd;
  assign bd_nack    = bd_tx & ~tx_ok;
  assign bd_tx_end  = bd_tx & tx_ok & (stop_now | r_cmd_stop);
  assign bd_dummy   = bd_tx_end & (r_kind == K_ADDR) & r_dir_rd & ~smp_now & ~r_quick;
  assign bd_to_sr   = byte_done & ((r_kind == K_MC) | (r_kind == K_SB));
  assign bd_to_stop = bd_nack | (bd_tx_end & ~bd_dummy) | (bd_rd & r_rd_nack & r_cmd_stop)
                    | ((byte_done | bc_early) & (r_kind == K_BC));
  assign bd_to_wait = (bd_tx & tx_ok & ~bd_tx_end) | (bd_rd & ~(r_rd_nack & r_cmd_stop));

  // command fetch and byte sequencer
  logic lw, f_abort, f_cmd, f_stall, f_bad, f_err, f_pop, f_raw, f_rdn, f_pec, f_byte, f_end, f_dummy, do_dummy;
  logic load_cmd, blk_dec, blk_bad, blk_last, x_last, x_clr, xs_adv, pec_bad, sgl;
  logic [7:0] n_dec, n_now;
  assign lw      = low_wait & ~stop_now;
  assign f_abort = low_wait & stop_now;
  assign f_cmd   = lw & (r_xseq == SQ_SGL) & ~cmd_empty;
  assign f_bad   = (c_start & c_read) | (c_start & rd_ack_pending) | (~c_start & rd_nack_no_stop)
                 | (~c_start & (c_read != r_dir_rd)) | (c_start & (c_pec | c_cnt | c_blk))
                 | (c_quick & (~c_start | ~c_stop | c_read | ~cmd_rdata[0])) | (c_cnt & c_blk)
                 | ((c_pec | c_blk) & ~smbus_on) | (ufm & c_start & cmd_rdata[0]);
  assign f_err   = f_cmd & f_bad;
  assign f_pop   = f_cmd & ~f_bad & (c_start | ~c_read | c_cnt | ~crx_full);
  assign f_raw   = lw & (r_xseq == SQ_DATA) & ~r_dir_rd & ~cmd_empty;
  assign f_rdn   = lw & (r_xseq == SQ_DATA) &  r_dir_rd & ~crx_full;
  assign f_pec   = lw & (r_xseq == SQ_PEC) & (~r_dir_rd | ~crx_full);
  assign f_stall = lw & ((r_xseq == SQ_SGL) | ((r_xseq == SQ_DATA) & ~r_dir_rd)) & cmd_empty & ~r_stall;
  assign sgl     = ~c_cnt & ~c_blk;
  assign f_byte  = (f_pop & ~c_start & ~c_cnt) | f_raw | f_rdn | f_pec;
  assign f_end   = f_abort | f_err;
  assign f_dummy = f_end & rd_ack_pending;
  assign do_dummy = bd_dummy | f_dummy;
  assign load_cmd = i_go | f_pop;
  assign n_dec   = {r_byte[6:0], smp_now};
  assign n_now   = {r_byte[6:0], sda_f};
  assign blk_dec = SMBUS_EN & rx_shift & (r_bit_idx == 4'd7) & (r_xseq == SQ_BLK);
  assign blk_bad = blk_dec & (n_dec > blk_max);
  assign blk_last = SMBUS_EN & (r_xseq == SQ_BLK) & ((n_now > blk_max) | ((n_now == 8'd0) & ~r_x_pec & r_x_nack));
  assign x_last  = (r_xcnt == 9'd1) & ~r_x_pec;
  assign x_clr   = go_idle | bd_to_stop | f_end | do_dummy | i_go;
  assign xs_adv  = byte_done & ~bd_to_stop & ((r_kind == K_WR) | (r_kind == K_RD));
  assign pec_bad = bd_rd & r_is_pec & ~crc_zero;

  assign do_arb  = sta_arb | srb_arb | hi_arb | srh_arb | ph_arb | pw_arb | sta_miss;
  assign go_idle = ~en | (g_tout & ~go_wait) | g_berr | do_arb | bc_abort | (run & ~st_valid);

  logic begin_mc, begin_sb, begin_addr;
  assign begin_mc   = begin_byte & st_sta & hs_en & ~hs_active & ~ufm;
  assign begin_sb   = begin_byte & st_sta & ~(hs_en & ~hs_active & ~ufm) & sb_en;
  assign begin_addr = begin_byte & ~begin_mc & ~begin_sb;

  // ==== layer 4: next state ====
  always_comb begin
    state_n = r_state;
    if (go_idle)      state_n = C_IDLE;
    else if (go_wait) state_n = C_WAITBUS;
    else case (r_state)
      C_IDLE:    if (i_bc_go) state_n = C_LOW; else if (i_rst_go) state_n = C_RST; else if (i_go) state_n = C_WAITBUS;
      C_WAITBUS: if (w_abort | w_flush | w_tout) state_n = C_IDLE;
                 else if (w_bc_go)  state_n = C_LOW;
                 else if (w_rst_go) state_n = C_RST;
                 else if (w_go)     state_n = C_STA;
      C_STA, C_SR_B: if (begin_byte) state_n = C_LOW;
      C_LOW:     if (low_end) state_n = (r_action == N_BIT) ? C_HIGH : (r_action == N_SR) ? C_SR_H : C_P_H;
      C_HIGH:    if (bit_done) state_n = C_LOW;
      C_SR_H:    if (srh_end)  state_n = C_SR_B;
      C_P_H:     if (ph_end)   state_n = C_P_W;
      C_P_W:     if (pw_cmpl | pw_bc_end)     state_n = C_IDLE;
                 else if (bc_again | qk_fall) state_n = C_LOW;
                 else if (bc_to_rst)          state_n = C_RST;
      C_RST:     if (rst_end)  state_n = C_LOW;
      default:   state_n = C_IDLE;
    endcase
  end

  always_comb begin
    cnt_n = r_cnt;
    if (go_idle | go_wait | bc_go | rst_go) cnt_n = CNT_0;
    else case (r_state)
      C_STA, C_SR_B:
        if (sta_sync | srb_sync)    cnt_n = cnt_sync;
        else if (sta_end | srb_end) cnt_n = CNT_0;
        else if (scl_f)             cnt_n = sda_f ? CNT_0 : cnt_inc;
      C_LOW:
        if (low_setsda)             cnt_n = hd_load;
        else if (low_end | scl_f)   cnt_n = CNT_0;
        else                        cnt_n = cnt_inc;
      C_HIGH:
        if (hi_sync)                cnt_n = cnt_sync;
        else if (hi_done)           cnt_n = CNT_0;
        else if (scl_f)             cnt_n = cnt_inc;
      C_SR_H, C_P_H:
        if (srh_end | srh_restart | ph_end | ph_restart) cnt_n = CNT_0;
        else if (scl_f)             cnt_n = cnt_inc;
      C_P_W:
        cnt_n = (state_n != C_P_W) ? CNT_0 : cnt_inc;
      default: cnt_n = CNT_0;
    endcase
  end
  assign tsel_hs_n  = (state_n != r_state) ? tsel_nxt : r_tsel_hs;
  assign low_seen_n = (go_idle | (state_n != C_LOW)) ? 1'b0 : low_see ? 1'b1 : r_low_seen;

  always_comb begin
    bft_cnt_n = r_bft_cnt;
    if (w_go)                                              bft_cnt_n = {6'd0, r_wd_fs};
    else if (srh_end)                                      bft_cnt_n = {6'd0, (r_tsel_hs ? r_wd_hs : r_wd_fs)};
    else if (((i_go | go_wait) & bft_on) | bft_hit)        bft_cnt_n = min1w(tout_val);
    else if ((st_wait & bft_on) | sta_run)                 bft_cnt_n = r_bft_cnt - 24'd1;
    bft_n_n = r_bft_n;
    if ((i_go | go_wait) & bft_on)                         bft_n_n = (cfg_bft == 2'd1) ? 4'd0 : (cfg_bft == 2'd2) ? 4'd3 : 4'd15;
    else if (bft_hit & (r_bft_n != 4'd0))                  bft_n_n = r_bft_n - 4'd1;
  end

  always_comb begin
    kind_n = r_kind;
    if (bc_go | rst_go)                     kind_n = K_BC;
    else if (i_go | begin_addr | go_wait)   kind_n = K_ADDR;
    else if (begin_mc)                      kind_n = K_MC;
    else if (begin_sb)                      kind_n = K_SB;
    else if (do_dummy | qk_fall)            kind_n = K_RD;
    else if (f_byte)                        kind_n = (f_raw | (f_pec & ~r_dir_rd) | (f_pop & ~c_read)) ? K_WR : K_RD;

    bit_idx_n = r_bit_idx;
    if (qk_fall)                            bit_idx_n = 4'd1;
    else if (bc_go | begin_byte | byte_done | bc_early | bc_again | f_pop | f_byte | do_dummy) bit_idx_n = 4'd0;
    else if (bit_done)                      bit_idx_n = r_bit_idx + 4'd1;

    byte_n = r_byte;
    if (f_pec | (f_pop & c_pec & ~c_read & sgl)) byte_n = pec_byte;
    else if (load_cmd | f_raw)              byte_n = cmd_rdata[7:0];
    else if (rx_shift)                      byte_n = n_dec;

    dir_rd_n = begin_addr ? r_byte[0] : r_dir_rd;

    // attributes of the byte
    cmd_stop_n = r_cmd_stop;
    rd_nack_n  = r_rd_nack;
    if (do_dummy | qk_fall)                 begin cmd_stop_n = 1'b1; rd_nack_n = 1'b1; end
    else if (i_go | (f_pop & (c_start | sgl))) begin cmd_stop_n = c_stop; rd_nack_n = c_nack | c_stop; end
    else if (f_pop & c_blk & ~c_read)       cmd_stop_n = c_stop & (cmd_rdata[7:0] == 8'd0) & ~c_pec;
    else if (f_pop & c_blk)                 begin cmd_stop_n = 1'b0; rd_nack_n = 1'b0; end
    else if (f_raw)                         cmd_stop_n = r_x_stop & x_last;
    else if (f_rdn)                         begin cmd_stop_n = r_x_stop & x_last; rd_nack_n = r_x_nack & x_last; end
    else if (f_pec)                         begin cmd_stop_n = r_x_stop; rd_nack_n = r_x_nack; end
    else if (blk_dec) begin
      cmd_stop_n = (n_dec > blk_max) | ((n_dec == 8'd0) & ~r_x_pec & r_x_stop);
      rd_nack_n  = (n_dec > blk_max) | ((n_dec == 8'd0) & ~r_x_pec & r_x_nack) | stop_now;
    end
    else if (rx_shift & (r_bit_idx == 4'd7)) rd_nack_n = r_rd_nack | stop_now;
    cmd_nakok_n = load_cmd ? c_nakok : r_cmd_nakok;
  end

  logic a_wait, a_bit, a_sr, a_stop, sda_act;
  assign a_wait = go_idle | go_wait | bd_to_wait;
  assign a_bit  = bc_go | begin_byte | (bit_done & ~ack_bit & ~bc_early) | do_dummy | f_byte | bc_again | qk_fall;
  assign a_sr   = bd_to_sr | (f_pop & c_start);
  assign a_stop = bd_to_stop | (f_end & ~rd_ack_pending) | rst_end;
  always_comb begin
    action_n = r_action;
    if (a_wait)      action_n = N_WAIT;
    else if (a_bit)  action_n = N_BIT;
    else if (a_sr)   action_n = N_SR;
    else if (a_stop) action_n = N_STOP;
    case (r_action)
      N_BIT:   sda_act = ~bit_val;
      N_STOP:  sda_act = 1'b1;
      default: sda_act = 1'b0;
    endcase
    sda_set_n = r_sda_set;
    if (bc_go | begin_byte | bit_done | go_idle | go_wait | bc_again | qk_fall | rst_end) sda_set_n = 1'b0;
    else if (low_setsda) sda_set_n = 1'b1;
    sda_oe_n = r_sda_oe;
    if (bc_go | rst_go | (low_wait & hd_reached) | ph_end | go_idle | go_wait) sda_oe_n = 1'b0;
    else if (w_go | srh_end) sda_oe_n = 1'b1;
    else if (low_setsda)     sda_oe_n = sda_act;
    sda_smp_n = hi_rose ? sda_f : r_sda_smp;
  end

  assign abort_pend_n = (go_idle | pw_cmpl) ? 1'b0 : (r_abort_pend | abort_acc | t_abort);
  assign tout_pend_n  = (go_idle | pw_cmpl) ? 1'b0 : (r_tout_pend | (t_abort & scl_tout));
  assign dummy_n      = (do_dummy | qk_fall) ? 1'b1 : (go_idle | bd_rd | f_byte) ? 1'b0 : r_dummy;
  assign stall_n      = (go_idle | pw_cmpl | f_cmd | f_raw) ? 1'b0 : (r_stall | f_stall);
  assign quick_n      = (qk_fall | go_idle | pw_cmpl) ? 1'b0 : (i_go | (f_pop & c_start)) ? c_quick : r_quick;
  assign bc_round_n   = (bc_go | go_idle | go_wait | pw_bc_end) ? 1'b0 : (r_bc_round | bc_again);
  assign smbrst_n     = (go_idle | go_wait | pw_bc_end) ? 1'b0 : (r_smbrst | rst_go | bc_to_rst);
  assign bc_ret_n     = (w_bc_go | w_rst_go) ? 1'b1 : (go_idle | go_wait | sw_flush_cmd | pw_bc_end) ? 1'b0 : r_bc_ret;
  assign cmd_lock_n   = soft_rst ? 1'b0 : (cmd_flush & cfg_cmd_lock) ? 1'b1 : sw_flush_cmd ? 1'b0
                      : (en & ~cfg_cmd_lock) ? 1'b0 : r_cmd_lock;

  always_comb begin
    xseq_n = r_xseq;
    if (x_clr)               xseq_n = SQ_SGL;
    else if (f_pop & c_cnt)  xseq_n = SQ_DATA;
    else if (f_pop & c_blk)  xseq_n = SQ_BLK;
    else if (xs_adv) case (r_xseq)
      SQ_BLK:  xseq_n = (r_xcnt != 9'd0) ? SQ_DATA : r_x_pec ? SQ_PEC : SQ_SGL;
      SQ_DATA: xseq_n = (r_xcnt != 9'd1) ? SQ_DATA : r_x_pec ? SQ_PEC : SQ_SGL;
      default: xseq_n = SQ_SGL;
    endcase
    xcnt_n = r_xcnt;
    if (f_pop & c_cnt)                 xcnt_n = {cmd_rdata[7:0] == 8'd0, cmd_rdata[7:0]};
    else if (f_pop & c_blk & ~c_read)  xcnt_n = {1'b0, cmd_rdata[7:0]};
    else if (blk_dec)                  xcnt_n = {1'b0, n_dec};
    else if (xs_adv & (r_xseq == SQ_DATA)) xcnt_n = r_xcnt - 9'd1;
    {x_stop_n, x_nack_n, x_pec_n} = {r_x_stop, r_x_nack, r_x_pec};
    if (f_pop & (c_cnt | c_blk)) {x_stop_n, x_nack_n, x_pec_n} = {c_stop, c_nack | c_stop, c_pec};
    is_pec_n = r_is_pec;
    if (f_pop & ~c_start & sgl) is_pec_n = c_pec;
    else if (f_pec)             is_pec_n = 1'b1;
    else if (f_raw | f_rdn | f_pop | do_dummy | go_idle) is_pec_n = 1'b0;
  end

  logic cx_upd;
  assign cx_upd = en & own_bus & (go_idle | pw_cmpl);
  always_comb begin
    bytes_n = r_bytes;
    if (i_go | begin_addr) bytes_n = 16'd0;
    else if (((bd_tx & (r_kind == K_WR) & (~smp_now | ufm)) | (bd_rd & ~r_dummy)) & ~r_is_pec & (r_bytes != 16'hFFFF))
      bytes_n = r_bytes + 16'd1;
    blklen_n = blk_dec ? n_dec : r_blklen;
    cxfer_n  = soft_rst ? 24'd0 : cx_upd ? {r_blklen, r_bytes} : r_cxfer;
  end

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      r_state <= C_IDLE; r_kind <= K_ADDR; r_action <= N_WAIT; r_xseq <= SQ_SGL; r_cnt <= CNT_0;
      r_wd_fs <= '0; r_wd_hs <= '0; r_bft_cnt <= '0; r_bft_n <= '0; r_bit_idx <= '0; r_byte <= '0; r_blklen <= '0;
      r_xcnt <= '0; r_bytes <= '0; r_cxfer <= '0; r_tsel_hs <= 1'b0; r_low_seen <= 1'b0; r_sda_set <= 1'b0;
      r_sda_oe <= 1'b0; r_sda_smp <= 1'b1; r_abort_pend <= 1'b0; r_tout_pend <= 1'b0; r_dummy <= 1'b0; r_stall <= 1'b0;
      r_cmd_stop <= 1'b0; r_cmd_nakok <= 1'b0; r_rd_nack <= 1'b0; r_dir_rd <= 1'b0; r_x_stop <= 1'b0; r_x_nack <= 1'b0;
      r_x_pec <= 1'b0; r_is_pec <= 1'b0; r_quick <= 1'b0; r_bc_round <= 1'b0; r_smbrst <= 1'b0; r_bc_ret <= 1'b0; r_cmd_lock <= 1'b0;
    end else begin
      r_state <= state_n; r_kind <= kind_n; r_action <= action_n; r_xseq <= xseq_n; r_cnt <= cnt_n;
      if (en & ~en_d) begin
        r_wd_fs <= {2'b0, min1(tim_fs.scl_low)} + {2'b0, min1(tim_fs.scl_high)} + {2'b0, min1(tim_fs.tsu_sto)} + 18'd1;
        r_wd_hs <= {2'b0, min1(tim_hs.scl_low)} + {2'b0, min1(tim_hs.scl_high)} + {2'b0, min1(tim_hs.tsu_sto)} + 18'd1;
      end
      r_bft_cnt <= bft_cnt_n; r_bft_n <= bft_n_n; r_bit_idx <= bit_idx_n; r_byte <= byte_n; r_blklen <= blklen_n;
      r_xcnt <= xcnt_n; r_bytes <= bytes_n; r_cxfer <= cxfer_n; r_tsel_hs <= tsel_hs_n; r_low_seen <= low_seen_n;
      r_sda_set <= sda_set_n; r_sda_oe <= sda_oe_n; r_sda_smp <= sda_smp_n; r_abort_pend <= abort_pend_n;
      r_tout_pend <= tout_pend_n; r_dummy <= dummy_n; r_stall <= stall_n; r_cmd_stop <= cmd_stop_n;
      r_cmd_nakok <= cmd_nakok_n; r_rd_nack <= rd_nack_n; r_dir_rd <= dir_rd_n; r_x_stop <= x_stop_n;
      r_x_nack <= x_nack_n; r_x_pec <= x_pec_n; r_is_pec <= is_pec_n; r_quick <= quick_n; r_bc_round <= bc_round_n;
      r_smbrst <= smbrst_n; r_bc_ret <= bc_ret_n; r_cmd_lock <= cmd_lock_n;
    end

  // ==== layer 5: outputs ====
  assign cmd_pop    = load_cmd | f_raw;
  assign cmd_flush  = (g_tout & own_bus) | g_berr | abort_acc | t_abort | i_abort | i_err | w_abort | w_tout | bc_abort
                    | bd_nack | blk_bad | f_err | do_arb;
  assign cmd_lock   = r_cmd_lock;
  assign crx_push   = hi_rose & kind_rd & (r_bit_idx == 4'd7) & ~r_dummy;
  assign crx_wdata  = {r_is_pec, r_rd_nack | blk_last, n_now};
  assign pec_exp    = r_is_pec;
  assign abort_clr  = (~en & abort_req) | i_abort | ((w_abort | bc_abort) & abort_req)
                    | ((g_tout | g_berr | pw_cmpl | do_arb) & r_abort_pend);
  assign busclr_clr = (~en & busclr_req) | (g_tout & busclr) | bc_abort | busclr_rej | i_bc_rej | pw_bc_end | (ufm & busclr_req);
  assign smbrst_clr = (~en & smbrst_req) | (g_tout & busclr) | bc_abort | rst_rej | i_rst_rej | pw_bc_end | (ufm & smbrst_req);
  assign own_mc     = own_bus & (r_kind == K_MC);
  assign owner      = own_bus;
  assign busclr_active = busclr;
  assign smbrst_active = r_smbrst;
  assign scl_oe     = st_low | st_rst;
  assign sda_oe     = r_sda_oe;
  assign hold       = st_low & (r_action == N_WAIT) & own_bus;
  assign ctrl_wait  = st_wait | st_sta | r_bc_ret;
  assign wait_set   = ctrl_wait | i_go;
  assign wait_drop  = w_flush | (r_bc_ret & sw_flush_cmd & ~bc_abort);
  assign cs_en      = hs_active & own_bus & ((st_high & (scl_f | (r_bit_idx != 4'd0)))
                                           | ((st_sr_h | st_sr_b | st_p_h | st_p_w) & scl_f));
  assign cxfer      = r_cxfer;
  assign ck_f_pec      = f_pec;
  assign ck_begin_addr = begin_addr;
  assign ck_begin_ms   = begin_mc | begin_sb;

  assign ev_cmpl    = pw_cmpl | w_tout;
  assign ev_nack    = bd_nack;
  assign ev_arb     = do_arb;
  assign ev_cmderr  = i_err | f_err;
  assign ev_stall   = f_stall;
  assign ev_bcdone  = (g_tout & busclr) | pw_bc_end | bc_abort;
  assign ev_pec_err = pec_bad;
  always_comb begin
    cstat_set = '0;
    cstat_set[CS_NACK_ADDR]  = bd_nack & (r_kind == K_ADDR);
    cstat_set[CS_NACK_DATA]  = bd_nack & (r_kind == K_WR);
    cstat_set[CS_ARB_LOST]   = do_arb;
    cstat_set[CS_USER_ABORT] = abort_acc | i_abort | w_abort | bc_abort;
    cstat_set[CS_CMD_ERR]    = i_err | f_err;
    cstat_set[CS_SCL_TOUT]   = (g_tout & own_bus) | (t_abort & scl_tout);
    cstat_set[CS_BUS_ERR]    = g_berr;
    cstat_set[CS_PEC_ERR]    = pec_bad;
    cstat_set[CS_BLK_ERR]    = blk_bad;
    cstat_set[CS_TEXT_TOUT]  = t_abort & text_tout;
    cstat_set[CS_CEXT_TOUT]  = t_abort & cext_tout;
    cstat_set[CS_QUICK_ERR]  = qk_fall;
    cstat_set[CS_BC_FAIL]    = (bc_fail & ~bc_to_rst) | (g_tout & busclr) | bc_abort;
    cstat_set[CS_BUS_TOUT]   = w_tout;
  end

  // ==== parity of the control flops (20.6) ====
  if (SF) begin : g_sp
    logic [5:0] r_sp, now;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n) r_sp <= 6'd0;
      else        r_sp <= {^{xcnt_n, bytes_n, blklen_n, cxfer_n}, ^bit_idx_n,
                           ^{bc_round_n, smbrst_n, bc_ret_n, cmd_lock_n, cmd_stop_n, cmd_nakok_n, rd_nack_n, dir_rd_n},
                           ^{xseq_n, x_nack_n, x_stop_n, x_pec_n, is_pec_n, quick_n},
                           ^{action_n, sda_set_n, abort_pend_n, tout_pend_n, dummy_n, stall_n, tsel_hs_n, low_seen_n},
                           ^{state_n, kind_n}};
    assign now = {^{r_xcnt, r_bytes, r_blklen, r_cxfer}, ^r_bit_idx,
                  ^{r_bc_round, r_smbrst, r_bc_ret, r_cmd_lock, r_cmd_stop, r_cmd_nakok, r_rd_nack, r_dir_rd},
                  ^{r_xseq, r_x_nack, r_x_stop, r_x_pec, r_is_pec, r_quick},
                  ^{r_action, r_sda_set, r_abort_pend, r_tout_pend, r_dummy, r_stall, r_tsel_hs, r_low_seen},
                  ^{r_state, r_kind}};
    assign sp_err = now ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 6'd0;
  end
endmodule
