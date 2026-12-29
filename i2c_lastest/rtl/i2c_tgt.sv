//------------------------------------------------------------------------------
// i2c_tgt : target engine (8)
//------------------------------------------------------------------------------
module i2c_tgt
  import apb_i2c_pkg::*;
#(parameter bit ASYNC = 1'b1, parameter bit SF = 1'b0) (
  input  logic         clk, rst_n,              // clk: cg_tgt
  input  logic         en, soft_rst, tgt_en,
  // bus
  input  logic         scl_f, sda_f, scl_rise, scl_fall, start_det, stop_det, bus_busy, scl_tout, idle_end,
  input  logic         ctrl_owner, text_tout, hs_active, ufm,
  // configuration
  input  logic [3:0][6:0] sl_addr,
  input  logic [3:0]   sl_en,
  input  logic [3:0][6:0] tmask,
  input  logic [9:0]   ta10,
  input  logic         ta10_en, gc_en, nostretch, tnack, devid_en, aack, ackctl, quick_rd, ttx_aclr, smbus_on,
  input  logic [7:0]   ackcnt,
  input  logic [23:0]  devid,
  input  logic         tack_wr,
  input  logic [7:0]   tack,                    // TACK.CNT
  input  logic         tack_nack, tack_last, tack_pec,
  input  i2c_timing_t  tim_fs, tim_hs,
  // PEC
  input  logic [7:0]   pec_byte,
  input  logic         crc_nxt_zero, crc_zero,
  output logic [7:0]   rx_byte,
  output logic         addr_seen, pec_now,
  // SMBus
  input  logic         ara_on, ara_rdy, arp_on, arp_rd_rdy, sp_rx_ack,
  input  logic [7:0]   sp_tx_byte,
  output logic         sp_ara, sp_arpw, sp_arpr, sp_addr, sp_rx, sp_tx_load, sp_nack, sp_lost,
  output logic         o_g_start, o_g_stop, o_g_idle, o_g_rel,
  // FIFOs
  input  logic         trx_free1, trx_free2,
  output logic         trx_push,
  output logic [10:0]  trx_wdata,
  input  logic         ttx_empty,
  input  logic [9:0]   ttx_rdata,
  output logic         ttx_pop, ttx_flush, rq_done, rq_fly, tx_ph_end,
  input  logic         launch, idle_hs,         // event handshake (14.3), ASYNC = 1 only
  // drive, status
  output logic         scl_oe, sda_oe, active, rw, hold, ackw,
  output logic [15:0]  txfer,
  output logic [13:0]  tstat,
  output logic         t_act_o,
  // events
  output logic         ev_tx_req, ev_taddr, ev_tstop, ev_ttx_done, ev_gc_swrst, ev_trx_ovf, ev_ttx_unf,
  output logic         ev_tack_req, ev_tarb, ev_quick, ev_pec_err, ev_addr_own, ev_addr_gc,
  // to the bus checker
  output logic [7:0]   ck_tx_val,
  output logic         ck_ff, ck_tarb, ck_tg_tout, ck_trx_chk,
  // parity of the state flops: {group 18, group 8..5}
  input  logic [4:0]   sp_inj,
  output logic [4:0]   sp_err
);
  // ==== flops ====
  tgt_state_t  r_state, state_n;
  tgt_mode_t   r_mode, mode_n;
  logic [15:0] r_cnt, cnt_n, r_tx_bytes, tx_bytes_q, r_txfer, txfer_n, tx_bytes_n;
  logic [3:0]  r_bit_cnt, bit_cnt_n;
  logic [7:0]  r_byte, byte_n, r_ackcnt, ackcnt_n;
  logic [1:0]  r_devid_idx, devid_idx_n, r_slot, slot_n;
  logic [6:0]  r_match_addr, match_n;
  logic r_hd_ok, hd_ok_n, r_tsel, tsel_n, r_want, want_nxt, r_sda_oe, sda_oe_nxt;
  logic r_hold_valid, hold_valid_n, r_tx_loaded, tx_loaded_n, r_tx_req_sent, tx_req_sent_n;
  logic r_is_sr, is_sr_n, r_addr_seen, addr_seen_n, r_addressed, addressed_n, r_active, active_n;
  logic r_devid_armed, devid_armed_n, r_first_data, first_data_n, r_pec_res, pec_res_q;
  logic r_a10_sel, a10_sel_n, r_hold_a10, hold_a10_n, r_drop, drop_n, r_pec_exp, pec_exp_n, r_last, last_n;
  logic r_nak_rest, nak_rest_n, r_ack_go, ack_go_n, r_tx_last, tx_last_n, r_qk_first, qk_first_n, r_ff, ff_n;
  logic r_unf, unf_n;                                      // the byte is a 0xFF inserted for an empty TTX: not counted in TXFER
  logic r_qk_cand, qk_cand_n, r_hold_pec, hold_pec_n, r_rw, rw_n, r_gc, gc_n, r_addr1_hit, addr1_hit_n, r_a10, a10_n;
  logic r_tx_ph, tx_ph_n, r_ttx_hide, ttx_hide_n, r_rq_wait, rq_wait_n, r_rq_fly, rq_fly_n, r_tx_pec, tx_pec_n;
  typedef struct packed {
    logic en; logic [6:0] addr0; logic addr0_en; logic [6:0] addr1; logic addr1_en; logic gc_en, devid_en, ackctl; logic [7:0] ackcnt;
  } cfg_lat_t;
  cfg_lat_t r_cfg, cfg_n;

  // ==== decode ====
  logic st_idle, st_addr, st_rx, st_rxack, st_tx, st_txack, st_hold, st_wait, st_ackw, t_act;
  logic mode_rx, mode_tx, mode_devt, mode_a10, mode_sptx;
  logic [15:0] t_hddat, t_sudat, low_cnt;
  logic hd_hit, hd_ok, tx_setup, su_run, su_hit, byte_end;
  assign st_idle  = (r_state == T_IDLE);
  assign st_addr  = (r_state == T_ADDR);
  assign st_rx    = (r_state == T_RX);
  assign st_rxack = (r_state == T_RXACK);
  assign st_tx    = (r_state == T_TX);
  assign st_txack = (r_state == T_TXACK);
  assign st_hold  = (r_state == T_HOLD);
  assign st_wait  = (r_state == T_WAIT);
  assign st_ackw  = (r_state == T_ACKW);
  assign mode_rx   = (r_mode == M_RX);
  assign mode_tx   = (r_mode == M_TX);
  assign mode_devt = (r_mode == M_DEVT);
  assign mode_a10  = (r_mode == M_A10);
  assign mode_sptx = (r_mode == M_SPTX);
  assign t_act    = ~(st_idle | st_wait) | r_sda_oe;
  assign t_act_o  = t_act;

  assign t_hddat  = min1(r_tsel ? tim_hs.thd_dat : tim_fs.thd_dat);
  assign t_sudat  = min1(r_tsel ? tim_hs.tsu_dat : tim_fs.tsu_dat);
  assign low_cnt  = scl_fall ? 16'd1 : r_cnt;
  assign hd_hit   = ~scl_f & ~r_hd_ok & (low_cnt == t_hddat);
  assign hd_ok    = ~scl_f & (r_hd_ok | hd_hit);
  assign tx_setup = st_hold & r_tx_loaded & (r_sda_oe == r_want);
  assign su_run   = tx_setup | (st_ackw & r_ack_go & r_sda_oe);
  assign su_hit   = su_run & (r_cnt == t_sudat);
  assign byte_end = scl_fall & (r_bit_cnt == 4'd8);

  // ==== priorities ====
  logic g_rel, tg_tout, g_stop, g_start, g_idle, run, release_bus, new_txn, shift_en, txn_clr;
  assign g_rel   = ~en | scl_tout;
  assign tg_tout = ~g_rel & text_tout & ~ctrl_owner & (st_hold | st_ackw);
  assign g_stop  = ~g_rel & ~tg_tout & stop_det;
  assign g_start = ~g_rel & ~tg_tout & ~stop_det & start_det;
  assign g_idle  = ~g_rel & ~tg_tout & idle_end;
  assign run     = ~(g_rel | tg_tout | g_stop | g_start | g_idle);
  assign release_bus = ~run;
  assign new_txn = g_start & ~bus_busy;
  assign txn_clr = g_rel | g_stop | g_idle | new_txn;
  assign shift_en = run & scl_rise & (st_addr | st_rx | st_tx | st_txack);
  assign {o_g_start, o_g_stop, o_g_idle, o_g_rel} = {g_start, g_stop, g_idle, g_rel};

  // ==== address decode (8.11) ====
  logic [6:0] rx_addr;
  logic [7:0] ad_byte;
  logic [3:0] slot;
  logic [1:0] slot_no;
  logic rsvd_addr, sp61, sp0c, hit_slot, hit_ara, hit_arpw, hit_arpr, a10_hdr, hit_a10w, hit_a10r, hit_gc, hit_devid_wr, hit_devid_rd;
  logic a_end, a_blocked, a_devt, a_deva, a_free, ad_hit, room, ad_ack, ad_drop, ad_ovf, a_sp, a_a10w, a_nak, act_clr, a_isaddr;
  assign rx_addr   = r_byte[7:1];
  assign rsvd_addr = (rx_addr[6:3] == 4'b0000) | (rx_addr[6:3] == 4'b1111);
  assign sp61      = arp_on & (rx_addr == 7'h61);
  assign sp0c      = ara_on & (rx_addr == 7'h0C);
  always_comb begin
    for (int n = 0; n < 4; n++) begin
      slot[n] = ((n == 0) ? (r_cfg.addr0_en & (((rx_addr ^ r_cfg.addr0) & ~tmask[0]) == 7'd0)) :
                 (n == 1) ? (r_cfg.addr1_en & (((rx_addr ^ r_cfg.addr1) & ~tmask[1]) == 7'd0)) :
                            (sl_en[n] & (((rx_addr ^ sl_addr[n]) & ~tmask[n]) == 7'd0)))
              & ~rsvd_addr & ~sp61 & ~sp0c & ~(ufm & r_byte[0]);
    end
    slot_no = slot[0] ? 2'd0 : slot[1] ? 2'd1 : slot[2] ? 2'd2 : 2'd3;
  end
  assign hit_slot  = |slot;
  assign hit_ara   = sp0c &  r_byte[0] & ara_rdy;
  assign hit_arpw  = sp61 & ~r_byte[0];
  assign hit_arpr  = sp61 &  r_byte[0] & arp_rd_rdy;
  assign a10_hdr   = ta10_en & (r_byte[7:3] == 5'b11110) & (r_byte[2:1] == ta10[9:8]);
  assign hit_a10w  = a10_hdr & ~r_byte[0];
  assign hit_a10r  = a10_hdr &  r_byte[0] & r_a10_sel & ~ufm;
  assign hit_gc       = r_cfg.gc_en & (r_byte == 8'h00);
  assign hit_devid_wr = r_cfg.devid_en & (r_byte == 8'hF8);
  assign hit_devid_rd = r_cfg.devid_en & r_devid_armed & (r_byte == 8'hF9);

  logic r_end;
  assign a_end     = run & st_addr & byte_end;
  assign r_end     = run & st_rx & byte_end;
  assign a_blocked = ~r_cfg.en | ctrl_owner;
  assign a_devt    = a_end & ~a_blocked & hit_devid_rd;
  assign a_deva    = a_end & ~a_blocked & ~hit_devid_rd & hit_devid_wr;
  assign a_free    = a_end & ~a_blocked & ~hit_devid_rd & ~hit_devid_wr;
  assign ad_hit    = (a_free & (hit_gc | hit_slot | hit_a10r)) | (r_end & mode_a10 & (r_byte == ta10[7:0]));
  assign room      = trx_free2 | ~nostretch;
  assign ad_ack    = ad_hit & room;
  assign ad_drop   = ad_hit & ~room & aack;
  assign ad_ovf    = ad_hit & ~room & ~aack;
  assign a_sp      = a_free & (hit_ara | hit_arpw | hit_arpr);
  assign a_a10w    = a_free & hit_a10w;
  assign a_nak     = (a_end & ~(a_devt | a_deva | ad_ack | ad_drop | a_sp | a_a10w)) | (r_end & mode_a10 & ~ad_ack & ~ad_drop);
  assign act_clr   = (a_end | (r_end & mode_a10)) & ~ad_ack;
  assign ad_byte   = mode_a10 ? {5'b11110, ta10[9:8], 1'b0} : r_byte;
  assign a_isaddr  = (r_byte != 8'h01) & (r_byte[7:3] != 5'b00001);

  // ==== received data byte (8.12, 8.13) ====
  logic r_rx, nk, ctl, free_ack, r_pok, r_data0, r_data, r_ovf, r_pbad, r_lnak, r_ackw, r_deva_ack, r_nack;
  logic tk_ack, tk_nak, k_go;
  assign r_deva_ack = r_end & (r_mode == M_DEVA) & hit_slot;
  assign sp_rx      = r_end & (r_mode == M_SPRX);
  assign r_rx       = r_end & mode_rx;
  assign nk         = tnack | r_drop | r_nak_rest;
  assign ctl        = r_cfg.ackctl & ~hs_active & ~nostretch;
  assign free_ack   = ~ctl | (r_ackcnt != 8'd0);
  assign r_pok      = r_rx & ~nk & ~free_ack & r_pec_exp & crc_nxt_zero;
  assign r_data0    = (r_rx & ~nk & free_ack & room) | r_pok;
  assign r_ovf      = r_rx & ~nk & free_ack & ~room;
  assign r_pbad     = r_rx & ~nk & ~free_ack & r_pec_exp & ~crc_nxt_zero;
  assign r_lnak     = r_rx & ~nk & ~free_ack & ~r_pec_exp & r_last;
  assign r_ackw     = r_rx & ~nk & ~free_ack & ~r_pec_exp & ~r_last;
  assign tk_nak     = run & st_ackw & ~r_ack_go & tack_wr & tack_nack;
  assign tk_ack     = run & st_ackw & ~r_ack_go & tack_wr & ~tack_nack;
  assign k_go       = run & st_ackw & r_ack_go & su_hit;
  assign r_data     = r_data0 | tk_ack;
  assign r_nack     = r_end & ~(r_data0 | r_deva_ack | ad_ack | ad_drop | (sp_rx & sp_rx_ack) | r_ackw);

  // ==== transmit (8.14, 8.15) ====
  logic rxack_fall, tx_fall, tx_last, txack_fall, tx_more, do_load, l_devt, l_sp, l_ff, l_hold, l_ttx, l_unf, l_req, l_rdy;
  logic h_tx, h_push, h_rx_go, h_load, h_req, h_ff, h_go, tarb, tx_pec, ttx_e, tsu_start;
  logic tx_ph_set, aclr_flush, hide_set, tx_cnt_inc;
  logic [7:0] tx_val, devid_byte;
  assign ttx_e      = ttx_empty | r_ttx_hide;
  assign rxack_fall = run & st_rxack & scl_fall;
  assign tx_fall    = run & st_tx & scl_fall & ~tarb;
  assign tx_last    = tx_fall & (r_bit_cnt == 4'd8);
  assign txack_fall = run & st_txack & scl_fall;
  assign tx_more    = txack_fall & ~r_byte[0];
  assign do_load    = (rxack_fall & (mode_tx | mode_devt | mode_sptx)) | tx_more;
  assign l_devt     = do_load & mode_devt;
  assign l_sp       = do_load & mode_sptx;
  assign l_ff       = do_load & mode_tx & (r_drop | r_tx_last | (~r_hold_valid & ttx_e & r_qk_first));
  assign l_hold     = do_load & mode_tx & ~r_drop & ~r_tx_last & r_hold_valid;
  assign l_rdy      = do_load & mode_tx & ~l_ff & ~l_hold;
  assign l_ttx      = l_rdy & ~ttx_e;
  assign l_unf      = l_rdy & ttx_e & nostretch;
  assign l_req      = l_rdy & ttx_e & ~nostretch;
  assign h_push     = run & st_hold & r_hold_valid & trx_free2;
  assign h_rx_go    = run & st_hold & ~r_hold_valid & mode_rx & (r_sda_oe == r_want);
  assign h_tx       = run & st_hold & ~r_hold_valid & ~mode_rx;
  assign h_load     = h_tx & ~r_tx_loaded & ~ttx_e;
  assign h_req      = h_tx & ~r_tx_loaded & ttx_e & ~r_tx_req_sent & ~r_qk_first;
  assign h_ff       = h_tx & ~r_tx_loaded & ttx_e & r_qk_first;
  assign h_go       = h_tx & su_hit;
  assign tx_pec     = ttx_rdata[9] & smbus_on;
  assign tx_val     = tx_pec ? pec_byte : ttx_rdata[7:0];
  assign devid_byte = (r_devid_idx == 2'd0) ? devid[23:16] : (r_devid_idx == 2'd1) ? devid[15:8] : devid[7:0];
  assign tarb       = run & st_tx & ~r_sda_oe & ~hs_active
                    & ((~r_qk_cand & scl_rise & ~sda_f) | (r_qk_cand & scl_fall & ~r_byte[0]));

  assign tx_ph_set  = ad_ack & ad_byte[0];
  assign tx_ph_end  = r_tx_ph & ((txack_fall & ~tx_more) | tarb | release_bus);
  assign aclr_flush = ttx_aclr & tx_ph_end;
  assign hide_set   = ttx_aclr & tx_ph_set & ~nostretch & ~(quick_rd & ~r_is_sr & ~mode_a10);
  assign tx_cnt_inc = r_tx_ph & txack_fall & mode_tx & ~r_ff & ~r_unf & ~r_tx_pec;
  assign tx_bytes_n = (tx_cnt_inc & ~(&r_tx_bytes)) ? r_tx_bytes + 16'd1 : r_tx_bytes;
  assign rq_done    = ASYNC ? (r_rq_fly & idle_hs) : (ev_tx_req & r_ttx_hide);
  assign rq_fly     = r_rq_fly;

  // ==== next state ====
  always_comb begin
    state_n = r_state;
    if (g_rel)                  state_n = T_IDLE;
    else if (tg_tout)           state_n = T_WAIT;
    else if (g_stop | g_idle)   state_n = T_IDLE;
    else if (g_start)           state_n = T_ADDR;
    else case (r_state)
      T_IDLE, T_WAIT: ;
      T_ADDR:  if (a_end) state_n = a_nak ? T_WAIT : T_RXACK;
      T_RX:    if (r_end) state_n = r_ackw ? T_ACKW : r_nack ? T_WAIT : T_RXACK;
      T_ACKW:  if (tk_nak) state_n = T_WAIT; else if (k_go) state_n = T_RXACK;
      T_RXACK: if (rxack_fall) begin
                 if (do_load)                     state_n = (l_hold | l_req) ? T_HOLD : T_TX;
                 else if (r_mode == M_DEVW)       state_n = T_WAIT;
                 else if (mode_rx & r_hold_valid) state_n = T_HOLD;
                 else                             state_n = T_RX;
               end
      T_TX:    if (tarb) state_n = T_WAIT; else if (tx_last) state_n = T_TXACK;
      T_TXACK: if (txack_fall) state_n = ~tx_more ? T_WAIT : (l_hold | l_req) ? T_HOLD : T_TX;
      T_HOLD:  if (h_rx_go) state_n = T_RX; else if (h_go) state_n = T_TX;
      default: state_n = T_IDLE;
    endcase

    mode_n = r_mode;
    if (g_start)               mode_n = M_RX;
    else if (a_devt)           mode_n = M_DEVT;
    else if (a_deva)           mode_n = M_DEVA;
    else if (r_deva_ack)       mode_n = M_DEVW;
    else if (ad_ack | ad_drop) mode_n = ad_byte[0] ? M_TX : M_RX;
    else if (a_a10w)           mode_n = M_A10;
    else if (a_sp)             mode_n = hit_arpw ? M_SPRX : M_SPTX;
    devid_idx_n = a_devt ? 2'd0 : l_devt ? ((r_devid_idx == 2'd2) ? 2'd0 : r_devid_idx + 2'd1) : r_devid_idx;
  end

  // ---- SDA ----
  always_comb begin
    want_nxt = r_want;
    if (release_bus | ufm)                 want_nxt = 1'b0;
    else if (a_devt | a_deva | ad_ack | ad_drop | a_sp | a_a10w | r_deva_ack | r_data | (sp_rx & sp_rx_ack)) want_nxt = 1'b1;
    else if (tarb | tk_nak)                want_nxt = 1'b0;
    else if (tx_fall & ~tx_last)           want_nxt = ~r_byte[7];
    else if (h_load | l_ttx)               want_nxt = ~tx_val[7];
    else if (l_devt)                       want_nxt = ~devid_byte[7];
    else if (l_sp)                         want_nxt = ~sp_tx_byte[7];
    else if (rxack_fall | tx_last | txack_fall | h_ff) want_nxt = 1'b0;
  end
  assign sda_oe_nxt = release_bus ? 1'b0 : hd_ok ? want_nxt : r_sda_oe;
  assign tsu_start  = run & ~su_run & ((st_hold & (h_load | h_ff | r_tx_loaded) & (sda_oe_nxt == want_nxt))
                                       | (st_ackw & ~r_sda_oe & sda_oe_nxt));
  always_comb begin
    cnt_n = r_cnt;
    if (t_act) begin
      if (scl_fall)                                    cnt_n = 16'd2;
      else if (tsu_start)                              cnt_n = 16'd1;
      else if (~scl_f & ~(su_run ? su_hit : hd_ok))    cnt_n = r_cnt + 16'd1;
    end
    hd_ok_n = (t_act | g_start) ? hd_ok : r_hd_ok;
    tsel_n  = (g_start | (scl_f & t_act)) ? hs_active : r_tsel;

    bit_cnt_n = r_bit_cnt;
    if (g_start | do_load | h_rx_go | h_go | (rxack_fall & ~r_hold_valid)) bit_cnt_n = 4'd0;
    else if (shift_en & ~st_txack)                     bit_cnt_n = r_bit_cnt + 4'd1;
    byte_n = r_byte;
    if (shift_en)                                      byte_n = {r_byte[6:0], sda_f};
    else if (h_load | l_ttx)                           byte_n = tx_val;
    else if (l_devt)                                   byte_n = devid_byte;
    else if (l_sp)                                     byte_n = sp_tx_byte;
    else if (l_unf | l_ff | h_ff)                      byte_n = 8'hFF;
  end

  // ---- flags ----
  logic stop_entry, tout_entry, idle_entry, end_entry, pkt_end, pec_res_n;
  assign stop_entry = g_stop & r_addressed;
  assign tout_entry = en & scl_tout & r_addressed;
  assign idle_entry = g_idle & r_addressed;
  assign end_entry  = stop_entry | tout_entry | idle_entry;
  assign pkt_end    = r_active & ~st_addr & (g_stop | (g_start & ~new_txn));
  assign pec_res_n  = pkt_end ? (smbus_on & crc_zero) : r_pec_res;

  assign hold_valid_n  = (release_bus | h_push | tarb) ? 1'b0 : ((ad_ack | r_data) & ~trx_free2) ? 1'b1 : r_hold_valid;
  assign tx_loaded_n   = (release_bus | h_go | do_load | tarb) ? 1'b0 : (h_load | h_ff) ? 1'b1 : r_tx_loaded;
  assign tx_req_sent_n = release_bus ? 1'b0 : (h_req | l_req) ? 1'b1 : do_load ? 1'b0 : r_tx_req_sent;
  assign is_sr_n       = g_start ? (bus_busy & r_addr_seen) : r_is_sr;
  assign addr_seen_n   = txn_clr ? 1'b0 : (a_end & a_isaddr) ? 1'b1 : r_addr_seen;
  assign addressed_n   = txn_clr ? 1'b0 : ad_ack ? 1'b1 : r_addressed;
  assign active_n      = (txn_clr | act_clr) ? 1'b0 : ad_ack ? 1'b1 : r_active;
  assign devid_armed_n = (txn_clr | (a_end & ~hit_devid_rd)) ? 1'b0 : r_deva_ack ? 1'b1 : r_devid_armed;
  assign first_data_n  = ad_ack ? 1'b1 : r_data ? 1'b0 : r_first_data;
  assign pec_res_q     = txn_clr ? 1'b0 : pec_res_n;
  assign a10_sel_n     = (txn_clr | (a_end & ~hit_a10r)) ? 1'b0 : ((ad_ack | ad_drop) & mode_a10) ? 1'b1 : r_a10_sel;
  assign hold_a10_n    = ad_ack ? mode_a10 : r_hold_a10;
  assign drop_n        = release_bus ? 1'b0 : ad_drop ? 1'b1 : r_drop;
  assign hold_pec_n    = r_data ? r_pok : r_hold_pec;
  assign ackcnt_n      = ad_ack ? r_cfg.ackcnt : tk_ack ? tack[7:0] : (r_data0 & (r_ackcnt != 8'd0)) ? r_ackcnt - 8'd1 : r_ackcnt;
  assign pec_exp_n     = tk_ack ? (tack_pec & smbus_on) : (ad_ack | release_bus | r_pok) ? 1'b0 : r_pec_exp;
  assign last_n        = tk_ack ? tack_last : (ad_ack | release_bus) ? 1'b0 : r_last;
  assign nak_rest_n    = (ad_ack | release_bus) ? 1'b0 : r_pok ? 1'b1 : r_nak_rest;
  assign ack_go_n      = (release_bus | k_go) ? 1'b0 : tk_ack ? 1'b1 : r_ack_go;
  assign tx_last_n     = (h_load | l_ttx) ? (ttx_rdata[8] | tx_pec) : (ad_ack | release_bus) ? 1'b0 : r_tx_last;
  assign qk_first_n    = ad_ack ? (quick_rd & r_byte[0] & ~mode_a10 & ~r_is_sr) : (h_load | l_ttx | tx_last | release_bus) ? 1'b0 : r_qk_first;
  assign ff_n          = (l_ff | h_ff) ? 1'b1 : (do_load | h_load | release_bus) ? 1'b0 : r_ff;
  assign unf_n         = l_unf ? 1'b1 : (do_load | h_load | h_ff | release_bus) ? 1'b0 : r_unf;
  assign qk_cand_n     = (((st_rx | st_tx) & scl_fall) | release_bus) ? 1'b0 : (ad_ack & hit_slot & ~mode_a10) ? 1'b1 : r_qk_cand;
  assign tx_pec_n      = (h_load | l_ttx) ? tx_pec : (ad_ack | release_bus) ? 1'b0 : r_tx_pec;
  assign tx_ph_n       = tx_ph_end ? 1'b0 : tx_ph_set ? 1'b1 : r_tx_ph;
  assign ttx_hide_n    = tx_ph_end ? 1'b0 : hide_set ? 1'b1 : rq_done ? 1'b0 : r_ttx_hide;
  assign rq_wait_n     = ASYNC & ((tx_ph_end | tx_ph_set) ? 1'b0 : (ev_tx_req & r_ttx_hide) ? 1'b1 : launch ? 1'b0 : r_rq_wait);
  assign rq_fly_n      = ASYNC & ((tx_ph_end | tx_ph_set) ? 1'b0 : (launch & r_rq_wait) ? 1'b1 : rq_done ? 1'b0 : r_rq_fly);
  assign tx_bytes_q    = (tx_ph_set | soft_rst) ? 16'd0 : tx_bytes_n;
  assign txfer_n       = soft_rst ? 16'd0 : tx_ph_end ? tx_bytes_n : r_txfer;
  assign cfg_n         = g_start ? '{en: tgt_en, addr0: sl_addr[0], addr0_en: sl_en[0], addr1: sl_addr[1], addr1_en: sl_en[1],
                                     gc_en: gc_en, devid_en: devid_en, ackctl: ackctl, ackcnt: ackcnt} : r_cfg;
  always_comb begin
    {match_n, rw_n, gc_n, addr1_hit_n, a10_n, slot_n} = {r_match_addr, r_rw, r_gc, r_addr1_hit, r_a10, r_slot};
    if (soft_rst) {match_n, rw_n, gc_n, addr1_hit_n, a10_n, slot_n} = '0;
    else if (ad_ack) begin
      match_n     = ad_byte[7:1];
      rw_n        = ad_byte[0];
      gc_n        = hit_gc & ~mode_a10;
      addr1_hit_n = hit_slot & ~mode_a10 & (slot_no == 2'd1);
      a10_n       = mode_a10 | hit_a10r;
      slot_n      = (hit_slot & ~mode_a10) ? slot_no : 2'd0;
    end
  end

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      r_state <= T_IDLE; r_mode <= M_RX; r_cnt <= '0; r_tx_bytes <= '0; r_txfer <= '0; r_bit_cnt <= '0; r_byte <= '0;
      r_ackcnt <= '0; r_devid_idx <= '0; r_slot <= '0; r_match_addr <= '0; r_cfg <= '0;
      {r_hd_ok, r_tsel, r_want, r_sda_oe, r_hold_valid, r_tx_loaded, r_tx_req_sent, r_is_sr, r_addr_seen, r_addressed, r_active} <= '0;
      {r_devid_armed, r_first_data, r_pec_res, r_a10_sel, r_hold_a10, r_drop, r_pec_exp, r_last, r_nak_rest, r_ack_go, r_tx_last} <= '0;
      {r_qk_first, r_ff, r_unf, r_qk_cand, r_hold_pec, r_rw, r_gc, r_addr1_hit, r_a10, r_tx_ph, r_ttx_hide, r_rq_wait, r_rq_fly, r_tx_pec} <= '0;
    end else begin
      r_state <= state_n; r_mode <= mode_n; r_cnt <= cnt_n; r_tx_bytes <= tx_bytes_q; r_txfer <= txfer_n;
      r_bit_cnt <= bit_cnt_n; r_byte <= byte_n; r_ackcnt <= ackcnt_n; r_devid_idx <= devid_idx_n; r_slot <= slot_n;
      r_match_addr <= match_n; r_cfg <= cfg_n; r_hd_ok <= hd_ok_n; r_tsel <= tsel_n; r_want <= want_nxt; r_sda_oe <= sda_oe_nxt;
      r_hold_valid <= hold_valid_n; r_tx_loaded <= tx_loaded_n; r_tx_req_sent <= tx_req_sent_n; r_is_sr <= is_sr_n;
      r_addr_seen <= addr_seen_n; r_addressed <= addressed_n; r_active <= active_n; r_devid_armed <= devid_armed_n;
      r_first_data <= first_data_n; r_pec_res <= pec_res_q; r_a10_sel <= a10_sel_n; r_hold_a10 <= hold_a10_n; r_drop <= drop_n;
      r_pec_exp <= pec_exp_n; r_last <= last_n; r_nak_rest <= nak_rest_n; r_ack_go <= ack_go_n; r_tx_last <= tx_last_n;
      r_qk_first <= qk_first_n; r_ff <= ff_n; r_unf <= unf_n; r_qk_cand <= qk_cand_n; r_hold_pec <= hold_pec_n; r_rw <= rw_n; r_gc <= gc_n;
      r_addr1_hit <= addr1_hit_n; r_a10 <= a10_n; r_tx_ph <= tx_ph_n; r_ttx_hide <= ttx_hide_n; r_rq_wait <= rq_wait_n;
      r_rq_fly <= rq_fly_n; r_tx_pec <= tx_pec_n;
    end

  // ==== outputs ====
  logic [7:0]  held_ad;
  logic [10:0] addr_entry, data_entry, held_entry;
  assign held_ad    = r_hold_a10 ? {5'b11110, ta10[9:8], 1'b0} : r_byte;
  assign addr_entry = {r_pec_res, r_is_sr, 1'b1, ad_byte};
  assign data_entry = {r_pok, TAG_DATA, r_byte};
  assign held_entry = r_first_data ? {r_pec_res, r_is_sr, 1'b1, held_ad} : {r_hold_pec, TAG_DATA, r_byte};
  assign trx_push   = (end_entry & trx_free1) | ((ad_ack | r_data) & trx_free2) | h_push;
  assign trx_wdata  = end_entry ? {stop_entry & pec_res_n, TAG_STOP, 6'b0, idle_entry, tout_entry}
                    : ad_ack ? addr_entry : r_data ? data_entry : held_entry;
  assign ttx_flush  = (tarb & mode_tx & ~r_ff) | (tg_tout & mode_tx) | aclr_flush | (~ASYNC & rq_done);
  assign ttx_pop    = h_load | l_ttx;
  assign scl_oe     = st_hold | st_ackw;
  assign sda_oe     = r_sda_oe;
  assign hold       = st_hold | st_ackw;
  assign active     = r_active;
  assign rw         = r_rw;
  assign ackw       = st_ackw & ~r_ack_go;
  assign tstat      = {r_slot, r_a10, r_devid_armed, r_addr1_hit, r_gc, r_rw, r_match_addr};
  assign txfer      = r_txfer;
  assign rx_byte    = r_byte;
  assign addr_seen  = r_addr_seen;
  assign pec_now    = st_rx & mode_rx & r_pec_exp & (r_ackcnt == 8'd0);

  assign sp_ara     = a_free & hit_ara;
  assign sp_arpw    = a_free & hit_arpw;
  assign sp_arpr    = a_free & hit_arpr;
  assign sp_addr    = a_end;
  assign sp_tx_load = l_sp;
  assign sp_nack    = txack_fall & ~tx_more & mode_sptx;
  assign sp_lost    = tarb & mode_sptx;

  assign ev_tx_req   = h_req | l_req;
  assign ev_taddr    = ad_ack;
  assign ev_tstop    = stop_entry | idle_entry;
  assign ev_ttx_done = txack_fall & ~tx_more & mode_tx & ~r_drop;
  assign ev_gc_swrst = r_data & r_gc & r_first_data & (r_byte == 8'h06);
  assign ev_trx_ovf  = (end_entry & ~trx_free1) | ad_ovf | ad_drop | r_ovf | ((tg_tout | (en & scl_tout)) & r_hold_valid);
  assign ev_ttx_unf  = l_unf | (tx_last & r_ff & r_qk_first);
  assign ev_tack_req = r_ackw;
  assign ev_tarb     = tarb & (mode_tx | mode_devt) & ~r_ff;
  assign ev_quick    = r_qk_cand & (g_stop | (g_start & ~new_txn));
  assign ev_pec_err  = r_pbad;
  assign ev_addr_gc  = ad_ack & hit_gc & ~mode_a10;
  assign ev_addr_own = ad_ack & ~(hit_gc & ~mode_a10);

  assign ck_tx_val   = tx_val;
  assign ck_ff       = l_ff | h_ff;
  assign ck_tarb     = tarb;
  assign ck_tg_tout  = tg_tout;
  assign ck_trx_chk  = trx_push & ~end_entry & ~(ad_ack & mode_a10) & ~(h_push & r_first_data & r_hold_a10);

  // ==== parity of the control flops (20.6) ====
  if (SF) begin : g_sp
    logic [4:0] r_sp, now;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n) r_sp <= 5'd0;
      else        r_sp <= {^{cfg_n, match_n, a10_n, devid_armed_n, tx_ph_n, tx_pec_n, tx_bytes_q, txfer_n, ttx_hide_n, rq_wait_n, rq_fly_n, unf_n},
                           ^{bit_cnt_n, ackcnt_n},
                           ^{want_nxt, drop_n, tx_loaded_n, tx_req_sent_n, tx_last_n, last_n, qk_first_n, qk_cand_n, ff_n, hold_valid_n,
                             pec_exp_n, nak_rest_n, ack_go_n},
                           ^{addressed_n, active_n, is_sr_n, addr_seen_n, first_data_n, pec_res_q, hold_pec_n, a10_sel_n, hold_a10_n,
                             gc_n, rw_n, slot_n, addr1_hit_n},
                           ^{state_n, mode_n, hd_ok_n, tsel_n, devid_idx_n}};
    assign now = {^{r_cfg, r_match_addr, r_a10, r_devid_armed, r_tx_ph, r_tx_pec, r_tx_bytes, r_txfer, r_ttx_hide, r_rq_wait, r_rq_fly, r_unf},
                  ^{r_bit_cnt, r_ackcnt},
                  ^{r_want, r_drop, r_tx_loaded, r_tx_req_sent, r_tx_last, r_last, r_qk_first, r_qk_cand, r_ff, r_hold_valid,
                    r_pec_exp, r_nak_rest, r_ack_go},
                  ^{r_addressed, r_active, r_is_sr, r_addr_seen, r_first_data, r_pec_res, r_hold_pec, r_a10_sel, r_hold_a10,
                    r_gc, r_rw, r_slot, r_addr1_hit},
                  ^{r_state, r_mode, r_hd_ok, r_tsel, r_devid_idx}};
    assign sp_err = now ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 5'd0;
  end
endmodule
