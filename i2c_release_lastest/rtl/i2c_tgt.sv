//------------------------------------------------------------------------------
// i2c_tgt : target engine (8)
//------------------------------------------------------------------------------
module i2c_tgt
  import apb_i2c_pkg::*;
#(parameter bit ASYNC = 1'b1, parameter bit SF = 1'b0, parameter int CG_MODE = 1) (
  input  logic         clk, rst_n,              // clk: cg_tgt
  input  logic         l1_tgt, cg_dis,          // enable of the group (CG_MODE = 0), CLKGATE.CG_DIS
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
  // ==== flops; the next values and enables of each unit are in the section "units" ====
  tgt_state_t  r_state, state_nxt;
  tgt_mode_t   r_mode, mode_nxt;
  logic [15:0] r_cnt, cnt_nxt, r_tx_bytes, tx_bytes_nxt, r_txfer, tx_bytes_n;
  logic [3:0]  r_bit_cnt, bit_cnt_nxt;
  logic [7:0]  r_byte, byte_nxt, r_ackcnt, ackcnt_nxt;
  logic [1:0]  r_devid_idx, devid_idx_nxt;
  logic r_hd_ok, r_tsel, r_want, r_sda_oe;
  logic r_hold_valid, r_tx_loaded, r_tx_req_sent, r_drop, r_pec_exp, r_last, r_nak_rest, r_ack_go, r_tx_last, r_qk_first, r_ff, r_qk_cand;
  logic r_is_sr, r_addr_seen, r_addressed, r_active, r_devid_armed, r_first_data, r_pec_res, r_frm_ovf, r_a10_sel, r_hold_a10, r_hold_pec;
  logic r_tx_ph, r_ttx_hide, r_tx_dat, r_rq_wait, r_rq_fly;
  typedef struct packed {
    logic en; logic [6:0] addr0; logic addr0_en; logic [6:0] addr1; logic addr1_en; logic gc_en, devid_en, ackctl; logic [7:0] ackcnt;
  } cfg_lat_t;
  cfg_lat_t r_cfg, cfg_nxt;
  typedef struct packed { logic [1:0] slot; logic a10, addr1_hit, gc, rw; logic [6:0] match; } tst_t;
  tst_t     r_tst, tst_nxt;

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
  assign rx_addr   = r_byte[7:1] & {7{byte_end}};            // the comparators are quiet inside a byte
  assign rsvd_addr = (rx_addr[6:3] == 4'b0000) | (rx_addr[6:3] == 4'b1111);
  assign sp61      = arp_on & (rx_addr == 7'h61);
  assign sp0c      = ara_on & (rx_addr == 7'h0C);
  logic [3:0][6:0] sl_a;
  logic [3:0]      sl_e;
  assign sl_a = {sl_addr[3:2], r_cfg.addr1, r_cfg.addr0};
  assign sl_e = {sl_en[3:2], r_cfg.addr1_en, r_cfg.addr0_en};
  for (genvar n = 0; n < 4; n++) begin : g_slot
    assign slot[n] = sl_e[n] & (((rx_addr ^ sl_a[n]) & ~tmask[n]) == 7'd0) & ~rsvd_addr & ~sp61 & ~sp0c & ~(ufm & r_byte[0]);
  end
  assign slot_no   = {~slot[0] & ~slot[1], ~slot[0] & (slot[1] | ~slot[2])};    // lowest slot that matches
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
  assign tx_cnt_inc = r_tx_ph & txack_fall & mode_tx & r_tx_dat;
  assign tx_bytes_n = (tx_cnt_inc & ~(&r_tx_bytes)) ? r_tx_bytes + 16'd1 : r_tx_bytes;
  assign rq_done    = ASYNC ? (r_rq_fly & idle_hs) : (ev_tx_req & r_ttx_hide);
  assign rq_fly     = r_rq_fly;

  // ==== end of a frame ====
  logic stop_entry, tout_entry, idle_entry, end_entry, pkt_end, pec_res_n, trx_lost, frm_ovf_n;
  assign stop_entry = g_stop & r_addressed;
  assign tout_entry = en & scl_tout & r_addressed;
  assign idle_entry = g_idle & r_addressed;
  assign end_entry  = stop_entry | tout_entry | idle_entry;
  assign pkt_end    = r_active & ~st_addr & (g_stop | (g_start & ~new_txn));
  // a byte sent to the target has not reached TRX: the end entry of this transaction has DATA[7] = 1 (4.5.2, R44).
  // From then on the PEC result is 0, because the CRC covers the bus and not the entries of the FIFO (4.16.4)
  assign trx_lost   = ad_ovf | ad_drop | r_ovf | ((tg_tout | (en & scl_tout)) & r_hold_valid);
  assign frm_ovf_n  = r_frm_ovf | trx_lost;
  assign pec_res_n  = (pkt_end ? (smbus_on & crc_zero) : r_pec_res) & ~frm_ovf_n;

  // ==== units. Each unit has one enable, its next value and one flop block ====
  // The strobes of each `unique case (1'b1)` exclude each other, so every selection is one AND-OR level.

  // ---- u_state: FSM, loaded only when the state changes ----
  logic t_idle, t_addr, t_wait, t_rxack, t_rx, t_tx, t_hold, rx_hold, state_en;
  assign rx_hold = rxack_fall & mode_rx & r_hold_valid;
  assign t_idle  = g_rel | g_stop | g_idle | (run & (r_state > T_ACKW));
  assign t_addr  = g_start;
  assign t_wait  = tg_tout | (a_end & a_nak) | r_nack | tk_nak | tarb | (rxack_fall & (r_mode == M_DEVW)) | (txack_fall & ~tx_more);
  assign t_rxack = (a_end & ~a_nak) | (r_end & ~r_nack & ~r_ackw) | k_go;
  assign t_hold  = l_hold | l_req | rx_hold;
  assign t_tx    = (do_load & ~l_hold & ~l_req) | h_go;
  assign t_rx    = h_rx_go | (rxack_fall & ~do_load & ~rx_hold & (r_mode != M_DEVW));
  always_comb
    unique case (1'b1)
      t_idle:  state_nxt = T_IDLE;
      t_addr:  state_nxt = T_ADDR;
      t_wait:  state_nxt = T_WAIT;
      t_rxack: state_nxt = T_RXACK;
      r_ackw:  state_nxt = T_ACKW;
      t_hold:  state_nxt = T_HOLD;
      t_tx:    state_nxt = T_TX;
      t_rx:    state_nxt = T_RX;
      tx_last: state_nxt = T_TXACK;
      default: state_nxt = r_state;
    endcase
  assign state_en = (state_nxt != r_state);

  // ---- u_mode: mode, index of the Device ID byte ----
  logic mode_en;
  always_comb
    unique case (1'b1)
      g_start:          mode_nxt = M_RX;
      a_devt:           mode_nxt = M_DEVT;
      a_deva:           mode_nxt = M_DEVA;
      r_deva_ack:       mode_nxt = M_DEVW;
      ad_ack | ad_drop: mode_nxt = ad_byte[0] ? M_TX : M_RX;
      a_a10w:           mode_nxt = M_A10;
      a_sp:             mode_nxt = hit_arpw ? M_SPRX : M_SPTX;
      default:          mode_nxt = r_mode;
    endcase
  assign devid_idx_nxt = (l_devt & ~r_devid_idx[1]) ? r_devid_idx + 2'd1 : (l_devt | a_devt) ? 2'd0 : r_devid_idx;
  assign mode_en       = ({mode_nxt, devid_idx_nxt} != {r_mode, r_devid_idx});

  // ---- u_sda: wanted SDA value, SDA drive, hold time reached, timing set ----
  logic w_ack, w_bit, w_tx, w_zero, want_nxt, sda_oe_nxt, hd_ok_nxt, tsel_nxt, sda_en;
  assign w_ack  = a_devt | a_deva | ad_ack | ad_drop | a_sp | a_a10w | r_deva_ack | r_data | (sp_rx & sp_rx_ack);
  assign w_bit  = tx_fall & ~tx_last;
  assign w_tx   = h_load | l_ttx;
  assign w_zero = tarb | tk_nak | tx_last | h_ff | ((rxack_fall | txack_fall) & ~(l_ttx | l_devt | l_sp));
  assign want_nxt = run & ~ufm & ( w_ack | (w_bit & ~r_byte[7]) | (w_tx & ~tx_val[7]) | (l_devt & ~devid_byte[7]) | (l_sp & ~sp_tx_byte[7])
                                 | (r_want & ~(w_ack | w_bit | w_tx | l_devt | l_sp | w_zero)));
  assign sda_oe_nxt = run & (hd_ok ? want_nxt : r_sda_oe);
  assign hd_ok_nxt  = (t_act | g_start) ? hd_ok : r_hd_ok;
  assign tsel_nxt   = (g_start | (scl_f & t_act)) ? hs_active : r_tsel;
  assign sda_en     = |({want_nxt, sda_oe_nxt, hd_ok_nxt, tsel_nxt} ^ {r_want, r_sda_oe, r_hd_ok, r_tsel});

  // ---- u_cnt: hold and setup time; stops at the limit ----
  logic cnt_ld1, cnt_step, cnt_en;
  assign tsu_start = run & ~su_run & ((st_hold & (h_load | h_ff | r_tx_loaded) & (sda_oe_nxt == want_nxt))
                                      | (st_ackw & ~r_sda_oe & sda_oe_nxt));
  assign cnt_ld1   = tsu_start & ~scl_fall;
  assign cnt_step  = ~scl_f & ~scl_fall & ~tsu_start & ~(su_run ? su_hit : hd_ok);
  assign cnt_en    = t_act & (scl_fall | cnt_ld1 | cnt_step);
  always_comb
    unique case (1'b1)
      scl_fall: cnt_nxt = 16'd2;
      cnt_ld1:  cnt_nxt = 16'd1;
      default:  cnt_nxt = r_cnt + 16'd1;
    endcase

  // ---- u_bit, u_byte: bit counter, shift register shared by receive and transmit ----
  logic bit_clr, bit_inc, bit_en, byte_en;
  assign bit_clr     = g_start | do_load | h_rx_go | h_go | (rxack_fall & ~r_hold_valid);
  assign bit_inc     = shift_en & ~st_txack;
  assign bit_en      = bit_inc | (bit_clr & (r_bit_cnt != 4'd0));
  assign bit_cnt_nxt = bit_inc ? r_bit_cnt + 4'd1 : 4'd0;
  assign byte_en     = shift_en | w_tx | l_devt | l_sp | l_unf | l_ff | h_ff;
  always_comb
    unique case (1'b1)
      shift_en: byte_nxt = {r_byte[6:0], sda_f};
      w_tx:     byte_nxt = tx_val;
      l_devt:   byte_nxt = devid_byte;
      l_sp:     byte_nxt = sp_tx_byte;
      default:  byte_nxt = 8'hFF;
    endcase

  // ---- u_txn: flags of the transaction ----
  logic is_sr_nxt, addr_seen_nxt, addressed_nxt, active_nxt, devid_armed_nxt, first_data_nxt, pec_res_nxt, frm_ovf_nxt, a10_sel_nxt, hold_a10_nxt, hold_pec_nxt, txn_en;
  assign is_sr_nxt       = g_start ? (bus_busy & r_addr_seen) : r_is_sr;
  assign addr_seen_nxt   = ~txn_clr & (r_addr_seen | (a_end & a_isaddr));
  assign addressed_nxt   = ~txn_clr & (r_addressed | ad_ack);
  assign active_nxt      = ~txn_clr & ~act_clr & (r_active | ad_ack);
  assign devid_armed_nxt = ~txn_clr & ~(a_end & ~hit_devid_rd) & (r_devid_armed | r_deva_ack);
  assign first_data_nxt  = ad_ack | (r_first_data & ~r_data);
  assign pec_res_nxt     = ~txn_clr & pec_res_n;
  assign frm_ovf_nxt     = ~txn_clr & frm_ovf_n;
  assign a10_sel_nxt     = ~txn_clr & ~(a_end & ~hit_a10r) & (r_a10_sel | ((ad_ack | ad_drop) & mode_a10));
  assign hold_a10_nxt    = ad_ack ? mode_a10 : r_hold_a10;
  assign hold_pec_nxt    = r_data ? r_pok : r_hold_pec;
  assign txn_en = |({is_sr_nxt, addr_seen_nxt, addressed_nxt, active_nxt, devid_armed_nxt, first_data_nxt, pec_res_nxt, frm_ovf_nxt, a10_sel_nxt, hold_a10_nxt, hold_pec_nxt}
                  ^ {r_is_sr,   r_addr_seen,   r_addressed,   r_active,   r_devid_armed,   r_first_data,   r_pec_res,   r_frm_ovf,   r_a10_sel,   r_hold_a10,   r_hold_pec});

  // ---- u_flag: flags of the byte in progress ----
  logic hold_valid_nxt, tx_loaded_nxt, tx_req_sent_nxt, drop_nxt, pec_exp_nxt, last_nxt, nak_rest_nxt, ack_go_nxt, tx_last_nxt, qk_first_nxt, ff_nxt, qk_cand_nxt, flag_en;
  assign hold_valid_nxt  = run & ~h_push & ~tarb & (r_hold_valid | ((ad_ack | r_data) & ~trx_free2));
  assign tx_loaded_nxt   = run & ~h_go & ~do_load & ~tarb & (r_tx_loaded | h_load | h_ff);
  assign tx_req_sent_nxt = run & (h_req | l_req | (r_tx_req_sent & ~do_load));
  assign drop_nxt        = run & (r_drop | ad_drop);
  assign pec_exp_nxt     = (tk_ack & tack_pec & smbus_on) | (r_pec_exp & run & ~tk_ack & ~ad_ack & ~r_pok);
  assign last_nxt        = (tk_ack & tack_last) | (r_last & run & ~tk_ack & ~ad_ack);
  assign nak_rest_nxt    = run & ~ad_ack & (r_nak_rest | r_pok);
  assign ack_go_nxt      = run & ~k_go & (r_ack_go | tk_ack);
  assign tx_last_nxt     = (w_tx & (ttx_rdata[8] | tx_pec)) | (r_tx_last & run & ~w_tx & ~ad_ack);
  assign qk_first_nxt    = (ad_ack & quick_rd & r_byte[0] & ~mode_a10 & ~r_is_sr) | (r_qk_first & run & ~ad_ack & ~w_tx & ~tx_last);
  assign ff_nxt          = l_ff | h_ff | l_unf | (r_ff & run & ~do_load & ~h_load);     // any 0xFF inserted by hardware
  assign qk_cand_nxt     = run & ~((st_rx | st_tx) & scl_fall) & (r_qk_cand | (ad_ack & hit_slot & ~mode_a10));
  assign flag_en = |({hold_valid_nxt, tx_loaded_nxt, tx_req_sent_nxt, drop_nxt, pec_exp_nxt, last_nxt, nak_rest_nxt, ack_go_nxt, tx_last_nxt, qk_first_nxt, ff_nxt, qk_cand_nxt}
                   ^ {r_hold_valid,   r_tx_loaded,   r_tx_req_sent,   r_drop,   r_pec_exp,   r_last,   r_nak_rest,   r_ack_go,   r_tx_last,   r_qk_first,   r_ff,   r_qk_cand});

  // ---- u_ackcnt, u_cfg, u_tst: bytes to ACK automatically, configuration latched at every START, TSTAT ----
  logic ackcnt_dec, ackcnt_en, tst_en;
  assign ackcnt_dec = r_data0 & (r_ackcnt != 8'd0);
  assign ackcnt_en  = ad_ack | tk_ack | ackcnt_dec;
  assign ackcnt_nxt = ad_ack ? r_cfg.ackcnt : tk_ack ? tack : r_ackcnt - 8'd1;
  assign cfg_nxt    = '{en: tgt_en, addr0: sl_addr[0], addr0_en: sl_en[0], addr1: sl_addr[1], addr1_en: sl_en[1],
                        gc_en: gc_en, devid_en: devid_en, ackctl: ackctl, ackcnt: ackcnt};
  assign tst_en     = ad_ack | soft_rst;
  always_comb begin
    tst_nxt.match     = ad_byte[7:1];
    tst_nxt.rw        = ad_byte[0];
    tst_nxt.gc        = hit_gc & ~mode_a10;
    tst_nxt.addr1_hit = hit_slot & ~mode_a10 & (slot_no == 2'd1);
    tst_nxt.a10       = mode_a10 | hit_a10r;
    tst_nxt.slot      = slot_no & {2{hit_slot & ~mode_a10}};
    if (soft_rst) tst_nxt = '0;
  end

  // ---- u_ph, u_txb, u_txfer: transmission in progress, hidden TTX, TXFER ----
  logic tx_ph_nxt, ttx_hide_nxt, tx_dat_nxt, rq_wait_nxt, rq_fly_nxt, ph_en, txb_en, txfer_en;
  assign tx_ph_nxt    = ~tx_ph_end & (r_tx_ph | tx_ph_set);
  assign ttx_hide_nxt = ~tx_ph_end & (hide_set | (r_ttx_hide & ~rq_done));
  assign tx_dat_nxt   = (w_tx & ~tx_pec) | (r_tx_dat & run & ~w_tx & ~do_load & ~h_ff);       // the byte comes from TTX and is not the PEC
  assign rq_wait_nxt  = ASYNC & ~tx_ph_end & ~tx_ph_set & ((ev_tx_req & r_ttx_hide) | (r_rq_wait & ~launch));
  assign rq_fly_nxt   = ASYNC & ~tx_ph_end & ~tx_ph_set & ((launch & r_rq_wait) | (r_rq_fly & ~rq_done));
  assign ph_en        = |({tx_ph_nxt, ttx_hide_nxt, tx_dat_nxt, rq_wait_nxt, rq_fly_nxt} ^ {r_tx_ph, r_ttx_hide, r_tx_dat, r_rq_wait, r_rq_fly});
  assign txb_en       = tx_ph_set | soft_rst | (tx_cnt_inc & ~(&r_tx_bytes));
  assign tx_bytes_nxt = tx_bytes_n & {16{~(tx_ph_set | soft_rst)}};
  assign txfer_en     = tx_ph_end | soft_rst;

  // ---- leaf clocks (CG_MODE = 2) ----
  localparam int NU = 13;
  logic [NU-1:0] u_en;
  logic ck_state, ck_mode, ck_sda, ck_cnt, ck_bit, ck_byte, ck_txn, ck_flag, ck_ackcnt, ck_cfg, ck_tst, ck_txb, ck_txfer, ck_ph;
  assign u_en = {state_en, mode_en, sda_en, cnt_en, bit_en, byte_en, txn_en, flag_en, ackcnt_en, g_start, tst_en, txb_en, txfer_en};
  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(NU+1)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i({u_en, ph_en}),
    .clk_o({ck_state, ck_mode, ck_sda, ck_cnt, ck_bit, ck_byte, ck_txn, ck_flag, ck_ackcnt, ck_cfg, ck_tst, ck_txb, ck_txfer, ck_ph}));

  // ---- flops ----
  always_ff @(posedge ck_state or negedge rst_n)
    if (!rst_n)       r_state <= T_IDLE;
    else if (l1_tgt)
      if (state_en)   r_state <= state_nxt;

  always_ff @(posedge ck_mode or negedge rst_n)
    if (!rst_n)       {r_mode, r_devid_idx} <= {M_RX, 2'd0};
    else if (l1_tgt)
      if (mode_en)    {r_mode, r_devid_idx} <= {mode_nxt, devid_idx_nxt};

  always_ff @(posedge ck_sda or negedge rst_n)
    if (!rst_n)       {r_want, r_sda_oe, r_hd_ok, r_tsel} <= '0;
    else if (l1_tgt)
      if (sda_en)     {r_want, r_sda_oe, r_hd_ok, r_tsel} <= {want_nxt, sda_oe_nxt, hd_ok_nxt, tsel_nxt};

  always_ff @(posedge ck_cnt or negedge rst_n)
    if (!rst_n)       r_cnt <= '0;
    else if (l1_tgt)
      if (cnt_en)     r_cnt <= cnt_nxt;

  always_ff @(posedge ck_bit or negedge rst_n)
    if (!rst_n)       r_bit_cnt <= '0;
    else if (l1_tgt)
      if (bit_en)     r_bit_cnt <= bit_cnt_nxt;

  always_ff @(posedge ck_byte or negedge rst_n)
    if (!rst_n)       r_byte <= '0;
    else if (l1_tgt)
      if (byte_en)    r_byte <= byte_nxt;

  always_ff @(posedge ck_txn or negedge rst_n)
    if (!rst_n)       {r_is_sr, r_addr_seen, r_addressed, r_active, r_devid_armed, r_first_data, r_pec_res, r_frm_ovf, r_a10_sel, r_hold_a10, r_hold_pec} <= '0;
    else if (l1_tgt)
      if (txn_en)     {r_is_sr, r_addr_seen, r_addressed, r_active, r_devid_armed, r_first_data, r_pec_res, r_frm_ovf, r_a10_sel, r_hold_a10, r_hold_pec}
                   <= {is_sr_nxt, addr_seen_nxt, addressed_nxt, active_nxt, devid_armed_nxt, first_data_nxt, pec_res_nxt, frm_ovf_nxt, a10_sel_nxt, hold_a10_nxt, hold_pec_nxt};

  always_ff @(posedge ck_flag or negedge rst_n)
    if (!rst_n)       {r_hold_valid, r_tx_loaded, r_tx_req_sent, r_drop, r_pec_exp, r_last, r_nak_rest, r_ack_go, r_tx_last, r_qk_first, r_ff, r_qk_cand} <= '0;
    else if (l1_tgt)
      if (flag_en)    {r_hold_valid, r_tx_loaded, r_tx_req_sent, r_drop, r_pec_exp, r_last, r_nak_rest, r_ack_go, r_tx_last, r_qk_first, r_ff, r_qk_cand}
                   <= {hold_valid_nxt, tx_loaded_nxt, tx_req_sent_nxt, drop_nxt, pec_exp_nxt, last_nxt, nak_rest_nxt, ack_go_nxt, tx_last_nxt, qk_first_nxt, ff_nxt, qk_cand_nxt};

  always_ff @(posedge ck_ackcnt or negedge rst_n)
    if (!rst_n)       r_ackcnt <= '0;
    else if (l1_tgt)
      if (ackcnt_en)  r_ackcnt <= ackcnt_nxt;

  always_ff @(posedge ck_cfg or negedge rst_n)
    if (!rst_n)       r_cfg <= '0;
    else if (l1_tgt)
      if (g_start)    r_cfg <= cfg_nxt;

  always_ff @(posedge ck_tst or negedge rst_n)
    if (!rst_n)       r_tst <= '0;
    else if (l1_tgt)
      if (tst_en)     r_tst <= tst_nxt;

  always_ff @(posedge ck_txb or negedge rst_n)
    if (!rst_n)       r_tx_bytes <= '0;
    else if (l1_tgt)
      if (txb_en)     r_tx_bytes <= tx_bytes_nxt;

  always_ff @(posedge ck_txfer or negedge rst_n)
    if (!rst_n)       r_txfer <= '0;
    else if (l1_tgt)
      if (txfer_en)   r_txfer <= soft_rst ? 16'd0 : tx_bytes_n;

  always_ff @(posedge ck_ph or negedge rst_n)
    if (!rst_n)       {r_tx_ph, r_ttx_hide, r_tx_dat} <= '0;
    else if (l1_tgt)
      if (ph_en)      {r_tx_ph, r_ttx_hide, r_tx_dat} <= {tx_ph_nxt, ttx_hide_nxt, tx_dat_nxt};

  if (ASYNC) begin : g_rq                                   // way of the TX_REQ mark to clk_p and back (8.16)
    always_ff @(posedge ck_ph or negedge rst_n)
      if (!rst_n)     {r_rq_wait, r_rq_fly} <= '0;
      else if (l1_tgt)
        if (ph_en)    {r_rq_wait, r_rq_fly} <= {rq_wait_nxt, rq_fly_nxt};
  end else begin : g_nrq
    assign {r_rq_wait, r_rq_fly} = '0;
  end

`ifdef CG_CHECK
  a_cg_p:   assert property (@(posedge clk) disable iff (!rst_n) (|{u_en, ph_en}) |-> l1_tgt);
`endif

  // ==== outputs ====
  logic [7:0]  held_ad;
  logic [10:0] addr_entry, data_entry, held_entry;
  assign held_ad    = r_hold_a10 ? {5'b11110, ta10[9:8], 1'b0} : r_byte;
  assign addr_entry = {r_pec_res, r_is_sr, 1'b1, ad_byte};
  assign data_entry = {r_pok, TAG_DATA, r_byte};
  assign held_entry = r_first_data ? {r_pec_res, r_is_sr, 1'b1, held_ad} : {r_hold_pec, TAG_DATA, r_byte};
  assign trx_push   = (end_entry & trx_free1) | ((ad_ack | r_data) & trx_free2) | h_push;
  always_comb
    unique case (1'b1)
      end_entry: trx_wdata = {stop_entry & pec_res_n, TAG_STOP, frm_ovf_n, 5'b0, idle_entry, tout_entry};
      ad_ack:    trx_wdata = addr_entry;
      r_data:    trx_wdata = data_entry;
      default:   trx_wdata = held_entry;
    endcase
  assign ttx_flush  = (tarb & mode_tx & ~r_ff) | (tg_tout & mode_tx) | aclr_flush | (~ASYNC & rq_done);
  assign ttx_pop    = h_load | l_ttx;
  assign scl_oe     = st_hold | st_ackw;
  assign sda_oe     = r_sda_oe;
  assign hold       = st_hold | st_ackw;
  assign active     = r_active;
  assign rw         = r_tst.rw;
  assign ackw       = st_ackw & ~r_ack_go;
  assign tstat      = {r_tst.slot, r_tst.a10, r_devid_armed, r_tst.addr1_hit, r_tst.gc, r_tst.rw, r_tst.match};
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
  assign ev_gc_swrst = r_data & r_tst.gc & r_first_data & (r_byte == 8'h06);
  assign ev_trx_ovf  = (end_entry & ~trx_free1) | trx_lost;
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

  // ==== parity of the control flops (20.6); loaded together with any flop of the groups ====
  if (SF) begin : g_sp
    logic [4:0] r_sp, sp_nxt, now;
    logic       sp_en, ck_sp;
    tst_t       tst_d;
    assign sp_en  = state_en | mode_en | sda_en | bit_en | txn_en | flag_en | ackcnt_en | g_start | tst_en | txb_en | txfer_en | ph_en;
    assign tst_d  = tst_en ? tst_nxt : r_tst;
    assign sp_nxt = {^{g_start ? cfg_nxt : r_cfg, tst_d.match, tst_d.a10, devid_armed_nxt, tx_ph_nxt, tx_dat_nxt, ttx_hide_nxt, rq_wait_nxt, rq_fly_nxt,
                       txb_en ? tx_bytes_nxt : r_tx_bytes, txfer_en ? tx_bytes_n & {16{~soft_rst}} : r_txfer},
                     ^{bit_en ? bit_cnt_nxt : r_bit_cnt, ackcnt_en ? ackcnt_nxt : r_ackcnt},
                     ^{want_nxt, drop_nxt, tx_loaded_nxt, tx_req_sent_nxt, tx_last_nxt, last_nxt, qk_first_nxt, qk_cand_nxt, ff_nxt, hold_valid_nxt,
                       pec_exp_nxt, nak_rest_nxt, ack_go_nxt},
                     ^{addressed_nxt, active_nxt, is_sr_nxt, addr_seen_nxt, first_data_nxt, pec_res_nxt, frm_ovf_nxt, hold_pec_nxt, a10_sel_nxt, hold_a10_nxt,
                       tst_d.gc, tst_d.rw, tst_d.slot, tst_d.addr1_hit},
                     ^{state_nxt, mode_nxt, hd_ok_nxt, tsel_nxt, devid_idx_nxt}};
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_sp (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(sp_en), .clk_o(ck_sp));
    always_ff @(posedge ck_sp or negedge rst_n)
      if (!rst_n)     r_sp <= 5'd0;
      else if (l1_tgt)
        if (sp_en)    r_sp <= sp_nxt;
    assign now = {^{r_cfg, r_tst.match, r_tst.a10, r_devid_armed, r_tx_ph, r_tx_dat, r_tx_bytes, r_txfer, r_ttx_hide, r_rq_wait, r_rq_fly},
                  ^{r_bit_cnt, r_ackcnt},
                  ^{r_want, r_drop, r_tx_loaded, r_tx_req_sent, r_tx_last, r_last, r_qk_first, r_qk_cand, r_ff, r_hold_valid,
                    r_pec_exp, r_nak_rest, r_ack_go},
                  ^{r_addressed, r_active, r_is_sr, r_addr_seen, r_first_data, r_pec_res, r_frm_ovf, r_hold_pec, r_a10_sel, r_hold_a10,
                    r_tst.gc, r_tst.rw, r_tst.slot, r_tst.addr1_hit},
                  ^{r_state, r_mode, r_hd_ok, r_tsel, r_devid_idx}};
    assign sp_err = now ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 5'd0;
  end
endmodule
