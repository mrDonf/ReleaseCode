//------------------------------------------------------------------------------
// i2c_ctrl : controller engine (7). FSM, phase counter, byte engine, byte sequencer.
//------------------------------------------------------------------------------
module i2c_ctrl
  import apb_i2c_pkg::*;
#(parameter bit SMBUS_EN = 1'b1, parameter bit SF = 1'b0, parameter int CG_MODE = 1) (
  input  logic        clk, rst_n,               // clk: cg_ctrl
  input  logic        l1_ctrl, cg_dis,          // enable of the group (CG_MODE = 0), CLKGATE.CG_DIS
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
  output logic [7:0]  rx_data,                  // byte received, valid at the end of its ACK bit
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

  // ==== flops; the next values and enables of each unit are in layer 4 ====
  ctrl_state_t  r_state, state_nxt;
  ctrl_kind_t   r_kind, kind_nxt;
  ctrl_action_t r_action, action_nxt;
  xseq_t        r_xseq, xseq_nxt;
  logic [17:0]  r_cnt, cnt_nxt, r_wd_fs, r_wd_hs;
  logic [23:0]  r_bft_cnt, bft_cnt_nxt;
  logic [3:0]   r_bft_n, bft_n_nxt, r_bit_idx, bit_idx_nxt;
  logic [7:0]   r_byte, byte_nxt, r_blklen;
  logic [8:0]   r_xcnt, xcnt_nxt;
  logic [15:0]  r_bytes, bytes_nxt;
  logic [23:0]  r_cxfer, cxfer_nxt;
  logic r_tsel_hs, r_low_seen, r_sda_set, r_sda_oe, r_sda_smp;
  logic r_abort_pend, r_tout_pend, r_dummy, r_stall, r_quick, r_bc_round, r_smbrst, r_bc_ret, r_cmd_lock;
  logic r_cmd_stop, r_cmd_nakok, r_rd_nack, r_dir_rd, r_x_stop, r_x_nack, r_x_pec, r_is_pec;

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
  logic [17:0] cnt_lim, hd_load, cnt_sync;
  logic [15:0] thd_dat_nxt;
  logic cnt_hit, cnt_is0, scl_rose, hi_rose, hd_reached, low_see, low_done;
  always_comb begin
    unique case (r_state)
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
  assign cnt_is0     = (r_cnt == CNT_0);
  assign hd_load     = {2'b0, min1(tim.thd_dat)} + 18'd2;
  assign thd_dat_nxt = tsel_nxt ? tim_hs.thd_dat : tim_fs.thd_dat;
  assign cnt_sync    = (thd_dat_nxt[15:1] == 15'd0) ? CNT_0 : CNT_1;
  assign scl_rose    = scl_f & cnt_is0;
  assign hd_reached  = st_low & ~r_sda_set & ~scl_f & cnt_hit;
  assign low_see     = st_low & ~scl_f & ((r_cnt == {2'b0, tim.scl_low}) | (tim.scl_low[15:2] == 14'd0));
  assign low_done    = st_low & r_sda_set & ~scl_f & (cnt_hit | r_low_seen);

  // ==== layer 3: decisions ====
  logic g_tout, g_berr, run, go, t_rel, t_stop, t_abort, abort_acc, w_abort, w_flush, w_bc_go, w_rst_go, w_go, w_tout;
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
  assign go        = run & ~bc_abort;            // for the strobes that also occur during a bus clear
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
  assign hi_sync    = go & st_high & ~scl_f & ~cnt_is0 & ~no_arb;
  assign hi_done    = go & st_high & cnt_hit & (scl_f | ~cnt_is0) & ~hi_arb;
  assign bit_done   = hi_done | hi_sync;
  assign byte_done  = bit_done & ack_bit;
  assign rx_shift   = bit_done & ~ack_bit & kind_rd;
  assign low_wait   = run & st_low & (r_action == N_WAIT);
  assign low_setsda = go & st_low & (r_action != N_WAIT) & ~r_sda_set & hd_reached;
  assign low_end    = go & st_low & (r_action != N_WAIT) & r_sda_set & low_done;

  // STOP, bus clear, SMBus reset
  logic ph_end, ph_arb, ph_restart, pw_cmpl, pw_arb, qk_fall, wd_expired, bc_end;
  logic bc_early, bc_ok, bc_miss, bc_again, bc_fail, bc_to_rst, pw_bc_end;
  assign ph_arb     = run & st_p_h & ~scl_f & ~cnt_is0 & ~no_arb & ~busclr;
  assign ph_restart = go & st_p_h & ~scl_f & ~cnt_is0 & (no_arb | busclr);
  assign ph_end     = go & st_p_h & scl_f & cnt_hit;
  assign wd_expired = st_p_w & ~busclr & cnt_hit;
  assign bc_end     = st_p_w & busclr & cnt_hit;
  assign pw_cmpl    = run & st_p_w & ~busclr & stop_det;
  assign pw_arb     = run & st_p_w & ~busclr & ~stop_det & ((~scl_f & ~no_arb) | (wd_expired & (sda_f | ~r_quick)));
  assign qk_fall    = run & st_p_w & ~busclr & ~stop_det & scl_f & ~sda_f & wd_expired & r_quick;
  assign bc_early   = bit_done & (r_kind == K_BC) & cfg_bc_early & ~r_bc_round & smp_now;
  assign bc_ok      = go & st_p_w & busclr & (stop_det | (bc_end & sda_f));
  assign bc_miss    = go & st_p_w & busclr & ~stop_det & bc_end & ~sda_f;
  assign bc_again   = bc_miss & cfg_bc_early & ~r_bc_round & ~r_smbrst;
  assign bc_fail    = bc_miss & ~bc_again;
  assign bc_to_rst  = bc_fail & cfg_bc_rst & ~r_smbrst;
  assign pw_bc_end  = bc_ok | (bc_fail & ~bc_to_rst);
  assign go_wait    = en & r_bc_ret & ~sw_flush_cmd & ~bc_abort & (pw_bc_end | (g_tout & busclr));
  assign rst_end    = go & st_rst & rstlow_done;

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
  logic [7:0] n_dec, n_now, n_blk;
  logic n_big, n_zero;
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
  assign n_blk   = n_dec & {8{SMBUS_EN & (r_xseq == SQ_BLK)}};      // the comparators are quiet outside a byte count
  assign n_big   = (n_blk > blk_max);
  assign n_zero  = (n_blk == 8'd0);
  assign blk_dec = SMBUS_EN & rx_shift & (r_bit_idx == 4'd7) & (r_xseq == SQ_BLK);
  assign blk_bad = blk_dec & n_big;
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

  // ==== layer 4: units. Each unit has one enable, its next value and one flop block ====
  // The strobes of each `unique case (1'b1)` exclude each other, so every selection is one AND-OR level.

  // ---- u_state: FSM, loaded only when the state changes ----
  logic t_idle, t_wait, t_low, t_rst, t_any, state_en;
  assign t_idle = go_idle | w_abort | w_flush | w_tout | pw_cmpl | (pw_bc_end & ~go_wait);
  assign t_wait = go_wait | i_go;
  assign t_low  = bc_go | begin_byte | bit_done | bc_again | qk_fall | rst_end;
  assign t_rst  = rst_go | bc_to_rst;
  assign t_any  = t_idle | t_wait | w_go | t_low | t_rst | low_end | srh_end | ph_end;
  always_comb
    unique case (1'b1)
      t_idle:  state_nxt = C_IDLE;
      t_wait:  state_nxt = C_WAITBUS;
      w_go:    state_nxt = C_STA;
      t_low:   state_nxt = C_LOW;
      t_rst:   state_nxt = C_RST;
      low_end: state_nxt = (r_action == N_BIT) ? C_HIGH : (r_action == N_SR) ? C_SR_H : C_P_H;
      srh_end: state_nxt = C_SR_B;
      ph_end:  state_nxt = C_P_W;
      default: state_nxt = r_state;
    endcase
  assign state_en = (state_nxt != r_state);

  // ---- u_kind: kind and direction of the byte ----
  logic k_ad, k_rd, k_wr, kind_en, f_pop_byte;
  assign f_pop_byte = f_pop & ~c_start & ~c_cnt;
  assign k_ad    = i_go | begin_addr | go_wait;
  assign k_rd    = do_dummy | qk_fall | f_rdn | (f_pec & r_dir_rd) | (f_pop_byte & c_read);
  assign k_wr    = f_raw | (f_pec & ~r_dir_rd) | (f_pop_byte & ~c_read);
  assign kind_en = bc_go | rst_go | k_ad | begin_mc | begin_sb | k_rd | k_wr;
  always_comb
    unique case (1'b1)
      bc_go | rst_go: kind_nxt = K_BC;
      begin_mc:       kind_nxt = K_MC;
      begin_sb:       kind_nxt = K_SB;
      k_rd:           kind_nxt = K_RD;
      k_wr:           kind_nxt = K_WR;
      default:        kind_nxt = K_ADDR;
    endcase

  // ---- u_drv: low-phase action, SDA drive and sample ----
  logic a_wait, a_bit, a_sr, a_stop, sda_act, sda_rel, drv_en;
  logic low_seen_nxt, sda_set_nxt, sda_oe_nxt, sda_smp_nxt;
  assign a_wait = go_idle | go_wait | bd_to_wait;
  assign a_bit  = bc_go | begin_byte | (bit_done & ~ack_bit & ~bc_early) | do_dummy | f_byte | bc_again | qk_fall;
  assign a_sr   = bd_to_sr | (f_pop & c_start);
  assign a_stop = bd_to_stop | (f_end & ~rd_ack_pending) | rst_end;
  always_comb
    unique case (1'b1)
      a_wait:  action_nxt = N_WAIT;
      a_bit:   action_nxt = N_BIT;
      a_sr:    action_nxt = N_SR;
      a_stop:  action_nxt = N_STOP;
      default: action_nxt = r_action;
    endcase
  assign sda_act      = ((r_action == N_BIT) & ~bit_val) | (r_action == N_STOP);
  assign sda_rel      = bc_go | rst_go | (low_wait & hd_reached) | ph_end | go_idle | go_wait;
  assign sda_oe_nxt   = (r_sda_oe & ~sda_rel & ~low_setsda) | w_go | srh_end | (low_setsda & sda_act);
  assign sda_set_nxt  = low_setsda | (r_sda_set & ~(bc_go | begin_byte | bit_done | go_idle | go_wait | bc_again | qk_fall | rst_end));
  assign sda_smp_nxt  = hi_rose ? sda_f : r_sda_smp;
  assign low_seen_nxt = st_low & ~t_any & (r_low_seen | low_see);
  assign drv_en = |({action_nxt, sda_oe_nxt, sda_set_nxt, sda_smp_nxt, low_seen_nxt}
                  ^ {r_action,   r_sda_oe,   r_sda_set,   r_sda_smp,   r_low_seen});

  // ---- u_cnt: phase counter; it stops at the limit of the phase ----
  logic cnt_ld_sync, cnt_ld0, cnt_run, cnt_step, cnt_en;
  assign cnt_ld_sync = sta_sync | srb_sync | hi_sync;
  assign cnt_ld0     = (t_any & ~cnt_ld_sync) | srh_restart | ph_restart
                     | ((st_sta | st_sr_b) & scl_f & sda_f) | (st_low & scl_f);
  assign cnt_run     = ((st_sta | st_sr_b) & scl_f & ~sda_f) | (st_low & ~scl_f)
                     | ((st_high | st_sr_h | st_p_h) & scl_f) | st_p_w;
  assign cnt_step    = cnt_run & ~cnt_hit & ~cnt_ld0 & ~cnt_ld_sync & ~low_setsda;
  assign cnt_en      = cnt_ld_sync | low_setsda | cnt_step | (cnt_ld0 & ~cnt_is0);
  always_comb
    unique case (1'b1)
      cnt_ld_sync: cnt_nxt = cnt_sync;
      low_setsda:  cnt_nxt = hd_load;
      cnt_step:    cnt_nxt = r_cnt + 18'd1;
      default:     cnt_nxt = CNT_0;
    endcase

  // ---- u_bft: limit of the wait for a free bus and of the START phase. The upper 16 bits have their own unit ----
  logic bft_new, bft_ld, bft_dec, bft_lo_en, bft_hi_en, bft_n_en;
  assign bft_new   = (i_go | go_wait) & bft_on;
  assign bft_ld    = (bft_new | bft_hit) & ~w_go;
  assign bft_dec   = ((st_wait & bft_on) | sta_run) & ~w_go & ~bft_hit;
  assign bft_lo_en = w_go | srh_end | bft_ld | bft_dec;
  assign bft_hi_en = w_go | srh_end | bft_ld | (bft_dec & (r_bft_cnt[7:0] == 8'd0));
  assign bft_n_en  = bft_new | (bft_hit & (r_bft_n != 4'd0));
  always_comb
    unique case (1'b1)
      w_go:    bft_cnt_nxt = {6'd0, r_wd_fs};
      srh_end: bft_cnt_nxt = {6'd0, (r_tsel_hs ? r_wd_hs : r_wd_fs)};
      bft_ld:  bft_cnt_nxt = min1w(tout_val);
      default: bft_cnt_nxt = r_bft_cnt - 24'd1;
    endcase
  assign bft_n_nxt = bft_new ? {{2{cfg_bft == 2'd3}}, {2{cfg_bft[1]}}} : r_bft_n - 4'd1;    // 0, 3, 15

  // ---- u_wd: STOP watchdog limits, computed once when EN goes to 1 ----
  logic wd_en;
  assign wd_en = en & ~en_d;

  // ---- u_idx, u_byte: bit index and shift register ----
  logic idx_clr, idx_inc, idx_en, byte_ld_pec, byte_ld_cmd, byte_en;
  assign idx_clr     = bc_go | begin_byte | byte_done | bc_early | bc_again | f_pop | f_byte | do_dummy;
  assign idx_inc     = bit_done & ~ack_bit & ~bc_early;
  assign idx_en      = qk_fall | idx_inc | (idx_clr & (r_bit_idx != 4'd0));
  assign bit_idx_nxt = idx_inc ? r_bit_idx + 4'd1 : {3'd0, qk_fall};
  assign byte_ld_pec = f_pec | (f_pop & c_pec & ~c_read & sgl);
  assign byte_ld_cmd = (load_cmd | f_raw) & ~byte_ld_pec;
  assign byte_en     = byte_ld_pec | byte_ld_cmd | rx_shift;
  always_comb
    unique case (1'b1)
      byte_ld_pec: byte_nxt = pec_byte;
      byte_ld_cmd: byte_nxt = cmd_rdata[7:0];
      default:     byte_nxt = n_dec;
    endcase

  // ---- u_attr: attributes of the byte ----
  logic at_all, at_cmd, at_blkw, at_blkr, at_last, attr_en, cmd_stop_nxt, rd_nack_nxt, cmd_nakok_nxt;
  assign at_all  = do_dummy | qk_fall;
  assign at_cmd  = i_go | (f_pop & (c_start | sgl));
  assign at_blkw = f_pop & c_blk & ~c_read;
  assign at_blkr = f_pop & c_blk & c_read;
  assign at_last = rx_shift & (r_bit_idx == 4'd7) & ~blk_dec;
  assign attr_en = at_all | load_cmd | f_raw | f_rdn | f_pec | blk_dec | (at_last & stop_now);
  always_comb begin
    unique case (1'b1)
      at_all:        cmd_stop_nxt = 1'b1;
      at_cmd:        cmd_stop_nxt = c_stop;
      at_blkw:       cmd_stop_nxt = c_stop & ~c_pec & (cmd_rdata[7:0] == 8'd0);
      at_blkr:       cmd_stop_nxt = 1'b0;
      f_raw | f_rdn: cmd_stop_nxt = r_x_stop & x_last;
      f_pec:         cmd_stop_nxt = r_x_stop;
      blk_dec:       cmd_stop_nxt = n_big | (n_zero & ~r_x_pec & r_x_stop);
      default:       cmd_stop_nxt = r_cmd_stop;
    endcase
    unique case (1'b1)
      at_all:        rd_nack_nxt = 1'b1;
      at_cmd:        rd_nack_nxt = c_nack | c_stop;
      at_blkr:       rd_nack_nxt = 1'b0;
      f_rdn:         rd_nack_nxt = r_x_nack & x_last;
      f_pec:         rd_nack_nxt = r_x_nack;
      blk_dec:       rd_nack_nxt = n_big | (n_zero & ~r_x_pec & r_x_nack) | stop_now;
      at_last:       rd_nack_nxt = r_rd_nack | stop_now;
      default:       rd_nack_nxt = r_rd_nack;
    endcase
  end
  assign cmd_nakok_nxt = load_cmd ? c_nakok : r_cmd_nakok;

  // ---- u_flag: single flags ----
  logic abort_pend_nxt, tout_pend_nxt, dummy_nxt, stall_nxt, quick_nxt, bc_round_nxt, smbrst_nxt, bc_ret_nxt, cmd_lock_nxt;
  logic q_ld, flag_en;
  assign q_ld           = i_go | (f_pop & c_start);
  assign abort_pend_nxt = ~(go_idle | pw_cmpl) & (r_abort_pend | abort_acc | t_abort);
  assign tout_pend_nxt  = ~(go_idle | pw_cmpl) & (r_tout_pend | (t_abort & scl_tout));
  assign dummy_nxt      = do_dummy | qk_fall | (r_dummy & ~(go_idle | bd_rd | f_byte));
  assign stall_nxt      = ~(go_idle | pw_cmpl | f_cmd | f_raw) & (r_stall | f_stall);
  assign quick_nxt      = q_ld ? c_quick : r_quick & ~(qk_fall | go_idle | pw_cmpl);
  assign bc_round_nxt   = ~(bc_go | go_idle | go_wait | pw_bc_end) & (r_bc_round | bc_again);
  assign smbrst_nxt     = ~(go_idle | go_wait | pw_bc_end) & (r_smbrst | t_rst);
  assign bc_ret_nxt     = w_bc_go | w_rst_go | (r_bc_ret & ~(go_idle | go_wait | sw_flush_cmd | pw_bc_end));
  assign cmd_lock_nxt   = ~soft_rst & ((cmd_flush & cfg_cmd_lock) | (r_cmd_lock & ~sw_flush_cmd & ~(en & ~cfg_cmd_lock)));
  assign flag_en = |({abort_pend_nxt, tout_pend_nxt, dummy_nxt, stall_nxt, quick_nxt, bc_round_nxt, smbrst_nxt, bc_ret_nxt, cmd_lock_nxt}
                   ^ {r_abort_pend,   r_tout_pend,   r_dummy,   r_stall,   r_quick,   r_bc_round,   r_smbrst,   r_bc_ret,   r_cmd_lock});

  // ---- u_xseq, u_xcnt, u_xattr: byte sequencer ----
  logic x_more, x_tail, xseq_en, is_pec_nxt, xcnt_ld_c, xcnt_ld_b, xcnt_dec, xcnt_en, xattr_en;
  assign x_more = ((r_xseq == SQ_BLK) & (r_xcnt != 9'd0)) | ((r_xseq == SQ_DATA) & (r_xcnt != 9'd1));
  assign x_tail = ((r_xseq == SQ_BLK) | (r_xseq == SQ_DATA)) & ~x_more & r_x_pec;
  always_comb
    unique case (1'b1)
      x_clr:         xseq_nxt = SQ_SGL;
      f_pop & c_cnt: xseq_nxt = SQ_DATA;
      f_pop & c_blk: xseq_nxt = SQ_BLK;
      xs_adv:        xseq_nxt = x_more ? SQ_DATA : x_tail ? SQ_PEC : SQ_SGL;
      default:       xseq_nxt = r_xseq;
    endcase
  assign is_pec_nxt = f_pec | (f_pop & ~c_start & sgl & c_pec)
                    | (r_is_pec & ~(f_pop | f_raw | f_rdn | do_dummy | go_idle));
  assign xseq_en    = ({xseq_nxt, is_pec_nxt} != {r_xseq, r_is_pec});
  assign xcnt_ld_c  = f_pop & (c_cnt | (c_blk & ~c_read));
  assign xcnt_dec   = xs_adv & (r_xseq == SQ_DATA);
  assign xcnt_en    = xcnt_ld_c | blk_dec | xcnt_dec;
  always_comb
    unique case (1'b1)
      xcnt_ld_c: xcnt_nxt = {c_cnt & (cmd_rdata[7:0] == 8'd0), cmd_rdata[7:0]};
      blk_dec:   xcnt_nxt = {1'b0, n_dec};
      default:   xcnt_nxt = r_xcnt - 9'd1;
    endcase
  assign xattr_en   = f_pop & (c_cnt | c_blk);

  // ---- u_bytes, u_blklen, u_cxfer: byte counters ----
  logic bytes_clr, bytes_inc, bytes_en, cxfer_en;
  assign bytes_clr = i_go | begin_addr;
  assign bytes_inc = ((bd_tx & (r_kind == K_WR) & (~smp_now | ufm)) | (bd_rd & ~r_dummy)) & ~r_is_pec & ~(&r_bytes);
  assign bytes_en  = bytes_clr | bytes_inc;
  assign bytes_nxt = bytes_clr ? 16'd0 : r_bytes + 16'd1;
  assign cxfer_en  = soft_rst | (en & own_bus & (go_idle | pw_cmpl));
  assign cxfer_nxt = soft_rst ? 24'd0 : {r_blklen, r_bytes};

  // ---- leaf clocks (CG_MODE = 2) ----
  localparam int NU = 17;
  logic [NU-1:0] u_en;
  logic ck_state, ck_kind, ck_drv, ck_cnt, ck_bft_lo, ck_bft_hi, ck_bft_n, ck_wd, ck_idx, ck_byte, ck_attr, ck_flag,
        ck_xseq, ck_xcnt, ck_xattr, ck_bytes, ck_cxfer;
  assign u_en = {state_en, kind_en, drv_en, cnt_en, bft_lo_en, bft_hi_en, bft_n_en, wd_en, idx_en, byte_en, attr_en, flag_en,
                 xseq_en, xcnt_en, xattr_en, bytes_en, cxfer_en};
  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(NU)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(u_en),
    .clk_o({ck_state, ck_kind, ck_drv, ck_cnt, ck_bft_lo, ck_bft_hi, ck_bft_n, ck_wd, ck_idx, ck_byte, ck_attr, ck_flag,
            ck_xseq, ck_xcnt, ck_xattr, ck_bytes, ck_cxfer}));

  // ---- flops ----
  always_ff @(posedge ck_state or negedge rst_n)
    if (!rst_n)        {r_state, r_tsel_hs} <= {C_IDLE, 1'b0};
    else if (l1_ctrl)
      if (state_en)    {r_state, r_tsel_hs} <= {state_nxt, tsel_nxt};       // the timing set is fixed for the whole phase

  always_ff @(posedge ck_kind or negedge rst_n)
    if (!rst_n)        {r_kind, r_dir_rd} <= {K_ADDR, 1'b0};
    else if (l1_ctrl)
      if (kind_en)     {r_kind, r_dir_rd} <= {kind_nxt, begin_addr ? r_byte[0] : r_dir_rd};

  always_ff @(posedge ck_drv or negedge rst_n)
    if (!rst_n)        {r_action, r_sda_oe, r_sda_set, r_sda_smp, r_low_seen} <= {N_WAIT, 4'b0010};
    else if (l1_ctrl)
      if (drv_en)      {r_action, r_sda_oe, r_sda_set, r_sda_smp, r_low_seen}
                    <= {action_nxt, sda_oe_nxt, sda_set_nxt, sda_smp_nxt, low_seen_nxt};

  always_ff @(posedge ck_cnt or negedge rst_n)
    if (!rst_n)        r_cnt <= CNT_0;
    else if (l1_ctrl)
      if (cnt_en)      r_cnt <= cnt_nxt;

  always_ff @(posedge ck_bft_lo or negedge rst_n)
    if (!rst_n)        r_bft_cnt[7:0] <= '0;
    else if (l1_ctrl)
      if (bft_lo_en)   r_bft_cnt[7:0] <= bft_cnt_nxt[7:0];

  always_ff @(posedge ck_bft_hi or negedge rst_n)
    if (!rst_n)        r_bft_cnt[23:8] <= '0;
    else if (l1_ctrl)
      if (bft_hi_en)   r_bft_cnt[23:8] <= bft_cnt_nxt[23:8];

  always_ff @(posedge ck_bft_n or negedge rst_n)
    if (!rst_n)        r_bft_n <= '0;
    else if (l1_ctrl)
      if (bft_n_en)    r_bft_n <= bft_n_nxt;

  always_ff @(posedge ck_wd or negedge rst_n)
    if (!rst_n)        {r_wd_fs, r_wd_hs} <= '0;
    else if (l1_ctrl)
      if (wd_en) begin
        r_wd_fs <= {2'b0, min1(tim_fs.scl_low)} + {2'b0, min1(tim_fs.scl_high)} + {2'b0, min1(tim_fs.tsu_sto)} + 18'd1;
        r_wd_hs <= {2'b0, min1(tim_hs.scl_low)} + {2'b0, min1(tim_hs.scl_high)} + {2'b0, min1(tim_hs.tsu_sto)} + 18'd1;
      end

  always_ff @(posedge ck_idx or negedge rst_n)
    if (!rst_n)        r_bit_idx <= '0;
    else if (l1_ctrl)
      if (idx_en)      r_bit_idx <= bit_idx_nxt;

  always_ff @(posedge ck_byte or negedge rst_n)
    if (!rst_n)        r_byte <= '0;
    else if (l1_ctrl)
      if (byte_en)     r_byte <= byte_nxt;

  always_ff @(posedge ck_attr or negedge rst_n)
    if (!rst_n)        {r_cmd_stop, r_rd_nack, r_cmd_nakok} <= '0;
    else if (l1_ctrl)
      if (attr_en)     {r_cmd_stop, r_rd_nack, r_cmd_nakok} <= {cmd_stop_nxt, rd_nack_nxt, cmd_nakok_nxt};

  always_ff @(posedge ck_flag or negedge rst_n)
    if (!rst_n)        {r_abort_pend, r_tout_pend, r_dummy, r_stall, r_quick, r_bc_round, r_smbrst, r_bc_ret, r_cmd_lock} <= '0;
    else if (l1_ctrl)
      if (flag_en)     {r_abort_pend, r_tout_pend, r_dummy, r_stall, r_quick, r_bc_round, r_smbrst, r_bc_ret, r_cmd_lock}
                    <= {abort_pend_nxt, tout_pend_nxt, dummy_nxt, stall_nxt, quick_nxt, bc_round_nxt, smbrst_nxt, bc_ret_nxt, cmd_lock_nxt};

  always_ff @(posedge ck_xseq or negedge rst_n)
    if (!rst_n)        {r_xseq, r_is_pec} <= {SQ_SGL, 1'b0};
    else if (l1_ctrl)
      if (xseq_en)     {r_xseq, r_is_pec} <= {xseq_nxt, is_pec_nxt};

  always_ff @(posedge ck_xcnt or negedge rst_n)
    if (!rst_n)        r_xcnt <= '0;
    else if (l1_ctrl)
      if (xcnt_en)     r_xcnt <= xcnt_nxt;

  always_ff @(posedge ck_xattr or negedge rst_n)
    if (!rst_n)        {r_x_stop, r_x_nack, r_x_pec} <= '0;
    else if (l1_ctrl)
      if (xattr_en)    {r_x_stop, r_x_nack, r_x_pec} <= {c_stop, c_nack | c_stop, c_pec};

  always_ff @(posedge ck_bytes or negedge rst_n)
    if (!rst_n)        r_bytes <= '0;
    else if (l1_ctrl)
      if (bytes_en)    r_bytes <= bytes_nxt;

  always_ff @(posedge ck_cxfer or negedge rst_n)
    if (!rst_n)        r_cxfer <= '0;
    else if (l1_ctrl)
      if (cxfer_en)    r_cxfer <= cxfer_nxt;

  if (SMBUS_EN) begin : g_blk
    logic ck_blk;
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_blk (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(blk_dec), .clk_o(ck_blk));
    always_ff @(posedge ck_blk or negedge rst_n)
      if (!rst_n)      r_blklen <= '0;
      else if (l1_ctrl)
        if (blk_dec)   r_blklen <= n_dec;
  end else begin : g_nblk
    assign r_blklen = '0;
  end

`ifdef CG_CHECK
  a_cg_p:    assert property (@(posedge clk) disable iff (!rst_n) (|u_en | blk_dec) |-> l1_ctrl);
  a_cg_attr: assert property (@(posedge clk) disable iff (!rst_n)
                              !attr_en |-> {cmd_stop_nxt, rd_nack_nxt, cmd_nakok_nxt} == {r_cmd_stop, r_rd_nack, r_cmd_nakok});
  a_cg_cnt:  assert property (@(posedge clk) disable iff (!rst_n) (st_idle | st_wait | st_rst) |-> r_cnt == CNT_0);
`endif

  // ==== layer 5: outputs ====
  assign cmd_pop    = load_cmd | f_raw;
  assign cmd_flush  = (g_tout & own_bus) | g_berr | abort_acc | t_abort | i_abort | i_err | w_abort | w_tout | bc_abort
                    | bd_nack | blk_bad | f_err | do_arb;
  assign cmd_lock   = r_cmd_lock;
  assign crx_push   = hi_rose & kind_rd & (r_bit_idx == 4'd7) & ~r_dummy;
  assign crx_wdata  = {r_is_pec, r_rd_nack | blk_last, n_now};
  assign pec_exp    = r_is_pec;
  assign rx_data    = r_byte;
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

  // ==== parity of the control flops (20.6); loaded together with any flop of the groups ====
  if (SF) begin : g_sp
    logic [5:0] r_sp, sp_nxt, now;
    logic       sp_en, ck_sp;
    assign sp_en  = state_en | kind_en | drv_en | flag_en | idx_en | attr_en | xseq_en | xattr_en | xcnt_en | bytes_en | cxfer_en | blk_dec;
    assign sp_nxt = {^{xcnt_en ? xcnt_nxt : r_xcnt, bytes_en ? bytes_nxt : r_bytes, blk_dec ? n_dec : r_blklen, cxfer_en ? cxfer_nxt : r_cxfer},
                     ^(idx_en ? bit_idx_nxt : r_bit_idx),
                     ^{bc_round_nxt, smbrst_nxt, bc_ret_nxt, cmd_lock_nxt, cmd_stop_nxt, cmd_nakok_nxt, rd_nack_nxt, begin_addr ? r_byte[0] : r_dir_rd},
                     ^{xseq_nxt, xattr_en ? {c_stop, c_nack | c_stop, c_pec} : {r_x_stop, r_x_nack, r_x_pec}, is_pec_nxt, quick_nxt},
                     ^{action_nxt, sda_set_nxt, abort_pend_nxt, tout_pend_nxt, dummy_nxt, stall_nxt, state_en ? tsel_nxt : r_tsel_hs, low_seen_nxt},
                     ^{state_nxt, kind_en ? kind_nxt : r_kind}};
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_sp (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(sp_en), .clk_o(ck_sp));
    always_ff @(posedge ck_sp or negedge rst_n)
      if (!rst_n)      r_sp <= 6'd0;
      else if (l1_ctrl)
        if (sp_en)     r_sp <= sp_nxt;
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
