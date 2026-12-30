//------------------------------------------------------------------------------
// Tests 18-25: target role. ext = external controller, tgt is disabled
//------------------------------------------------------------------------------

task automatic tgt_init(input logic [31:0] tcfg, input int s = -1); /*verilator no_inline_task*/
  ip_init(s);
  wr(A_TADDR, 32'h0000_00BA);                     // slot 0 = 0x3A
  wr(A_TCFG, tcfg);
endtask

// 4.5.1, 4.5.2, 4.5.3, 4.19.1, 6.10
task automatic t_tgt_rx(); /*verilator no_inline_task*/
  logic [6:0] a [0:4];
  int         sl [0:4];
  a  = '{7'h3A, 7'h2B, 7'h44, 7'h60, 7'h63};
  sl = '{0, 1, 2, 3, 3};
  ip_init();
  wr(A_TADDR,  32'h0000_ABBA);                    // slot 0 = 0x3A, slot 1 = 0x2B
  wr(A_TADDR2, 32'h0000_E0C4);                    // slot 2 = 0x44, slot 3 = 0x60
  wr(A_TMASK,  32'h0300_0000);                    // slot 3 matches 0x60-0x63
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  for (int i = 0; i < 5; i++) begin
    ext.start();
    xw({a[i], 1'b0}, 0, $sformatf("own address 0x%02h", a[i]));
    settle();
    rd_bits(A_STATUS, ST_TGT_ACT | ST_TGT_RW | ST_BUS_BUSY, ST_TGT_ACT | ST_BUS_BUSY, "STATUS while addressed");
    check(status_tgt_active_o === 1'b1, "status_tgt_active_o = 1");
    rd_bits(A_INTR_STAT, I_TADDR | I_TSTOP, I_TADDR, "TADDR after the address");
    rd_eq(A_TSTAT, a[i] | (sl[i] == 1 ? 32'h200 : 0) | (sl[i] << 12), "TSTAT: MATCH_ADDR, ADDR1_HIT, SLOT");
    xw(8'hC0 + 8'(i), 0, "data byte 1");
    xw(8'h0F, 0, "data byte 2");
    ext.stop();
    settle();
    rd_bits(A_INTR_STAT, I_TSTOP | I_BUS_ERR, I_TSTOP, "TSTOP after the STOP");
    rd_bits(A_STATUS, ST_TGT_ACT | ST_BUS_BUSY, 0, "STATUS after the STOP");
    trx_drain();
    et_add(TG_START | {a[i], 1'b0}); et_add(32'hC0 + i); et_add(32'h0F); et_add(TG_END);
    check_trx($sformatf("write to 0x%02h", a[i]));
    clr_ev();
  end
  // ---- addresses that do not match ----
  ext.start(); xw(8'h76, 1, "address 0x3B"); ext.stop();
  ext.start(); xw(8'hC8, 1, "address 0x64"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_TADDR | I_TSTOP, 0, "no event for another address");
  rd_bits(A_STATUS, ST_TRX_EMPTY, ST_TRX_EMPTY, "no TRX entry for another address");
  // ---- Sr: another device first, then the IP; TAG = 11 (4.5.2, R23) ----
  ext.start(); xw(8'h20, 1, "other device");
  ext.restart(); xw(8'h74, 0, "own address after Sr"); xw(8'h61, 0, "data");
  ext.restart(); xw(8'h56, 0, "second own address after Sr"); xw(8'h62, 0, "data");
  ext.stop();
  settle();
  trx_drain();
  et_add(TG_RSTART | 32'h74); et_add(32'h61); et_add(TG_RSTART | 32'h56); et_add(32'h62); et_add(TG_END);
  check_trx("packets after Sr");
  clr_ev();
  // ---- TRX_THR level bit ----
  wr(A_FIFO_CTRL, 32'h0100_0000);                 // TRX_THR = 1
  ext.start(); xw(8'h74, 0, "own address"); settle();
  rd_bits(A_INTR_STAT, I_TRX_THR, 0, "TRX_THR = 0 at level = threshold");
  xw(8'h01, 0, "data"); settle();
  rd_bits(A_INTR_STAT, I_TRX_THR, I_TRX_THR, "TRX_THR = 1 above the threshold");
  // ---- TGT_EN = 0 in a transaction: this transaction is still completed (4.5.9) ----
  wr(A_CTRL, CTRL_EN); cfg_sync();
  xw(8'h02, 0, "data after TGT_EN = 0");
  ext.stop(); settle();
  trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h01); et_add(32'h02); et_add(TG_END);
  check_trx("transaction completed after TGT_EN = 0");
  ext.start(); xw(8'h74, 1, "own address with TGT_EN = 0"); settle();
  rd_bits(A_STATUS, ST_BUS_BUSY | ST_TGT_ACT, ST_BUS_BUSY, "R5: BUS_BUSY is reported with TGT_EN = 0");
  ext.stop();
endtask

// 4.5.4, 4.5.5, 6.11, R1, R25
task automatic t_tgt_tx(); /*verilator no_inline_task*/
  tgt_init(TC_TTX_ACLR);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  // ---- register read, one byte more loaded than read ----
  mon.reset_timing();
  ttx[0] = 8'h2D; ttx[1] = 8'hC3; ttx[2] = 8'h99; ttx[3] = 8'h77;
  fork
    begin
      ext.start();   xw(8'h74, 0, "address W"); xw(8'h10, 0, "register");
      ext.restart(); xw(8'h75, 0, "address R");
      xr(0, 8'h2D, "read 1"); xr(0, 8'hC3, "read 2"); xr(1, 8'h99, "read 3");
      ext.stop();
    end
    serve_tx(4, "register read");
  join
  settle();
  rd_bits(A_INTR_STAT, I_TTX_DONE | I_TSTOP | I_TX_REQ | I_TTX_UNF, I_TTX_DONE | I_TSTOP, "events of a read");
  rd_bits(A_TXFER, 32'hFFFF, 3, "TXFER.BYTES");
  rd_bits(A_FIFO_STAT, 32'h003F_0000, 0, "TTX_ACLR = 1: the surplus byte is flushed");
  rd_bits(A_TSTAT, 32'hFF, 32'hBA, "TSTAT: RW = 1, MATCH_ADDR");
  trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h10); et_add(TG_RSTART | 32'h75); et_add(TG_END);
  check_trx("register read");
  // R1: scl_oe_o rises LAT + 2 cycles after the edge at the pad (minus the sampling cycle)
  check_rng("R1 delay of the stretch", mon.strdly_min, mon.strdly_max, (lat(spk(fsp)) + 1) * TI, (lat(spk(fsp)) + 2) * TI);
  check_min("TSU_DAT before SCL is released", mon.relsu_min, tsu_dat(fsp) * TI);
  clr_ev();
  // ---- R25: a byte loaded before TX_REQ is discarded; refill in the middle of a read ----
  wr(A_TTXDATA, 32'hEE);
  fork
    begin
      ext.start(); xw(8'h75, 0, "address R");
      xr(0, 8'h11, "first byte loaded after TX_REQ"); xr(1, 8'h22, "byte loaded at the 2nd TX_REQ");
      ext.stop();
    end
    begin
      ttx[0] = 8'h11; serve_tx(1, "first load");
      ttx[0] = 8'h22; serve_tx(1, "second load");
    end
  join
  settle();
  rd_bits(A_TXFER, 32'hFFFF, 2, "TXFER.BYTES");
  trx_drain();
  et_add(TG_START | 32'h75); et_add(TG_END);
  check_trx("read directly after S");
  clr_ev();
  // ---- LAST: the controller reads on and gets 0xFF, without stretching or events ----
  ttx[0] = 8'h33; ttx[1] = 32'h144;
  fork
    begin
      ext.start(); xw(8'h75, 0, "address R");
      xr(0, 8'h33, "read 1"); xr(0, 8'h44, "read 2 (LAST)"); xr(0, 8'hFF, "after LAST"); xr(1, 8'hFF, "after LAST");
      ext.stop();
    end
    serve_tx(2, "LAST");
  join
  settle();
  rd_bits(A_INTR_STAT, I_TX_REQ | I_TTX_UNF, 0, "no TX_REQ and no TTX_UNF after LAST");
  rd_bits(A_TXFER, 32'hFFFF, 2, "TXFER.BYTES excludes the 0xFF bytes");
  trx_drain(); trx_n = 0;
  clr_ev();
  // ---- TTX_ACLR = 0: the surplus is kept and sent in the next read ----
  wr(A_TCFG, 0);
  ttx[0] = 8'h55; ttx[1] = 8'h66;
  fork
    begin ext.start(); xw(8'h75, 0, "address R"); xr(1, 8'h55, "read 1"); ext.stop(); end
    serve_tx(2, "TTX_ACLR = 0");
  join
  settle();
  rd_bits(A_FIFO_STAT, 32'h003F_0000, 32'h0001_0000, "TTX_ACLR = 0: the surplus byte is kept");
  ext.start(); xw(8'h75, 0, "address R"); xr(1, 8'h66, "kept byte"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_TX_REQ, 0, "no TX_REQ when TTX has data");
endtask

// 4.5.2, 4.5.3, 4.5.4, 4.19.5
task automatic t_tgt_stretch(); /*verilator no_inline_task*/
  int   n;
  logic nk;
  // ---- TRX full: the target holds SCL, nothing is lost ----
  tgt_init(0);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  n = TFIFO_DEPTH + 4;
  fork
    begin
      ext.start(); xw(8'h74, 0, "address W");
      for (int i = 0; i < n; i++) xw(8'h80 + 8'(i), 0, "data");
      ext.stop();
    end
    begin
      poll(A_STATUS, ST_TGT_HOLD, ST_TGT_HOLD, 12.0 * n, "TGT_HOLD with TRX full");
      #500;
      check(scl === 1'b0 && scl_oe_o === 1'b1, "SCL held by the target");
      rd_bits(A_FIFO_STAT, 32'h3F00_0000, (TFIFO_DEPTH - 1) << 24, "TRX holds depth - 1 entries (4.5.2)");
      rd_bits(A_STATUS, ST_TRX_FULL, 0, "TRX_FULL = 0: one place is reserved for the end entry");
      trx_until_end(12.0 * n);
    end
  join
  settle();
  et_add(TG_START | 32'h74);
  for (int i = 0; i < n; i++) et_add(32'h80 + i);
  et_add(TG_END);
  check_trx("write longer than TRX");
  rd_bits(A_INTR_STAT, I_TRX_OVF, 0, "no TRX_OVF with stretching");
  // ---- NOSTRETCH = 1, TRX full: NACK and TRX_OVF ----
  tgt_init(TC_NOSTRETCH);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  mon.reset_timing();
  ext.start(); xw(8'h74, 0, "address W");
  for (int i = 0; i < TFIFO_DEPTH - 2; i++) xw(8'h80 + 8'(i), 0, "data while TRX has space");
  xw(8'hEE, 1, "data without TRX space");
  ext.stop();
  settle();
  check(mon.n_meas_str == 0, "the target never pulls SCL with NOSTRETCH = 1");
  rd_bits(A_INTR_STAT, I_TRX_OVF, I_TRX_OVF, "TRX_OVF");
  rd_bits(A_STATUS, ST_TRX_FULL, ST_TRX_FULL, "the end entry uses the reserved place");
  // TRX is full: the address is NACKed too (4.5.1) ...
  clr_ev();
  ext.start(); xw(8'h74, 1, "address without TRX space"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF | I_TADDR | I_TSTOP, I_TRX_OVF, "events of a NACKed address");
  // ... and ACKed with AACK = 1, without any other trace (4.19.5)
  wr(A_TCFG, TC_NOSTRETCH | TC_AACK); cfg_sync(); clr_ev();
  ext.start(); xw(8'h74, 0, "address with AACK = 1"); xw(8'h55, 1, "data with AACK = 1"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF | I_TADDR | I_TSTOP, I_TRX_OVF, "events with AACK = 1");
  trx_drain();
  et_add(TG_START | 32'h74);
  for (int i = 0; i < TFIFO_DEPTH - 2; i++) et_add(32'h80 + i);
  et_add(TG_END | 32'h80);                        // R44; the two frames without space leave no entry
  check_trx("NOSTRETCH write: end entry with bit 7 = 1");
  // ---- 4.5.2, R44: only the address after an Sr is lost, NACKed (AACK = 0) or ACKed (AACK = 1) ----
  for (int k = 0; k < 2; k++) begin
    wr(A_TCFG, TC_NOSTRETCH | (k != 0 ? TC_AACK : 0)); cfg_sync(); clr_ev();
    ext.start(); xw(8'h74, 0, "address W");
    for (int i = 0; i < TFIFO_DEPTH - 2; i++) xw(8'h40 + 8'(i), 0, "data while TRX has space");
    settle();
    rd_bits(A_INTR_STAT, I_TRX_OVF, 0, "no TRX_OVF before the Sr");
    ext.restart(); xw(8'h74, k == 0, "address after the Sr without TRX space"); xw(8'h55, 1, "data after a lost address");
    ext.stop(); settle();
    rd_bits(A_INTR_STAT, I_TRX_OVF | I_TSTOP, I_TRX_OVF | I_TSTOP, "events: address lost after an Sr");
    trx_drain();
    et_add(TG_START | 32'h74); for (int i = 0; i < TFIFO_DEPTH - 2; i++) et_add(32'h40 + i); et_add(TG_END | 32'h80);
    check_trx($sformatf("address lost after an Sr, AACK = %0d", k));
    ext.start(); xw(8'h74, 0, "next frame"); xw(8'h66, 0, "data of the next frame"); ext.stop(); settle();
    trx_drain(); et_add(TG_START | 32'h74); et_add(32'h66); et_add(TG_END);
    check_trx("frame after a frame that lost a byte: bit 7 = 0");
  end
  // ---- NOSTRETCH = 1, TTX empty: 0xFF and TTX_UNF ----
  clr_ev();
  ext.start(); xw(8'h75, 0, "address R"); xr(1, 8'hFF, "TTX empty"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_TTX_UNF, I_TTX_UNF, "TTX_UNF");
  rd_bits(A_TXFER, 32'hFFFF, 0, "TXFER does not count the inserted 0xFF");
  check(mon.n_meas_str == 0, "the target never pulls SCL with NOSTRETCH = 1");
  trx_drain(); trx_n = 0;
  // ---- TNACK = 1: address ACKed, data NACKed and dropped ----
  wr(A_TCFG, TC_TNACK); cfg_sync(); clr_ev();
  ext.start(); xw(8'h74, 0, "address with TNACK"); ext.wr_byte(8'h12, nk); ext.stop();
  check(nk === 1'b1, "TNACK = 1: data byte NACKed");
  settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF, 0, "no TRX_OVF with TNACK");
  trx_drain();
  et_add(TG_START | 32'h74); et_add(TG_END);     // a byte NACKed on purpose is not a lost byte
  check_trx("TNACK");
  // ---- an ACKed byte waits for space and is dropped by SCL_TOUT: end entry 0x81 (4.5.2) ----
  tgt_init(0);
  wr(A_TIMEOUT, 32'h8000_0000 | 32'd200);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.start(); xw(8'h74, 0, "address W");
  for (int i = 0; i < TFIFO_DEPTH - 1; i++) xw(8'hA0 + 8'(i), 0, "data, the last byte waits for space");
  xw(8'hEE, 1, "data after SCL_TOUT"); ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_SCL_TOUT | I_TRX_OVF | I_TSTOP, I_SCL_TOUT | I_TRX_OVF, "events: waiting byte dropped by SCL_TOUT");
  trx_drain();
  et_add(TG_START | 32'h74); for (int i = 0; i < TFIFO_DEPTH - 2; i++) et_add(32'hA0 + i); et_add(TG_END | 32'h81);
  check_trx("waiting byte dropped by SCL_TOUT: end entry 0x81");
endtask

// 4.5.1, 4.5.3, 6.8
task automatic t_general_call(); /*verilator no_inline_task*/
  tgt_init(TC_GC_EN);
  wr(A_TADDR, 32'h0000_82BA);                     // slot 1 = 0x02, in the reserved range
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.start(); xw(8'h00, 0, "general call"); xw(8'h06, 0, "software reset code"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_GC_SWRST | I_TADDR | I_TSTOP, I_GC_SWRST | I_TADDR | I_TSTOP, "events of a general call");
  rd_eq(A_TSTAT, 32'h0000_0100, "TSTAT.GC");
  rd_bits(A_CTRL, 32'h1F, CTRL_EN | CTRL_TGT_EN, "the IP does not reset itself");
  trx_drain();
  et_add(TG_START); et_add(32'h06); et_add(TG_END);
  check_trx("general call 0x06");
  clr_ev();
  ext.start(); xw(8'h00, 0, "general call"); xw(8'h04, 0, "code 0x04"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_GC_SWRST, 0, "GC_SWRST only for 0x06");
  trx_drain();
  et_add(TG_START); et_add(32'h04); et_add(TG_END);
  check_trx("general call 0x04");
  // the same byte in an ordinary write is only data
  ext.start(); xw(8'h74, 0, "own address"); xw(8'h06, 0, "data 0x06"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_GC_SWRST, 0, "no GC_SWRST in an ordinary write");
  trx_drain(); trx_n = 0; clr_ev();
  // reserved addresses are never ACKed, not even from a slot
  ext.start(); xw(8'h01, 1, "START byte");
  ext.restart(); xw(8'h02, 1, "CBUS address");
  ext.restart(); xw(8'h04, 1, "reserved address in slot 1");
  ext.restart(); xw(8'hF0, 1, "10-bit prefix with TADDR10.EN = 0");
  ext.restart(); xw(8'hF8, 1, "Device ID with DEVID_EN = 0");
  ext.stop();
  wr(A_TCFG, 0); cfg_sync();
  ext.start(); xw(8'h00, 1, "general call with GC_EN = 0"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_TADDR | I_TSTOP, 0, "no event for reserved addresses");
  rd_bits(A_STATUS, ST_TRX_EMPTY, ST_TRX_EMPTY, "no TRX entry for reserved addresses");
endtask

// 4.19.3
task automatic t_addr10(); /*verilator no_inline_task*/
  tgt_init(TC_TTX_ACLR);
  wr(A_TADDR10, 32'h0000_82A5);                   // A[9:8] = 10, A[7:0] = 0xA5
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.start(); xw(8'hF4, 0, "10-bit prefix"); xw(8'hA5, 0, "second address byte"); xw(8'h3C, 0, "data"); ext.stop();
  settle();
  rd_eq(A_TSTAT, 32'h0000_087A, "TSTAT.A10 and MATCH_ADDR");
  rd_bits(A_INTR_STAT, I_TADDR | I_TSTOP, I_TADDR | I_TSTOP, "events of a 10-bit write");
  trx_drain();
  et_add(TG_START | 32'hF4); et_add(32'h3C); et_add(TG_END);
  check_trx("10-bit write");
  clr_ev();
  ttx[0] = 8'h3C;
  fork
    begin
      ext.start();   xw(8'hF4, 0, "10-bit prefix W"); xw(8'hA5, 0, "second address byte");
      ext.restart(); xw(8'hF5, 0, "10-bit prefix R"); xr(1, 8'h3C, "10-bit read");
      ext.stop();
    end
    serve_tx(1, "10-bit read");
  join
  settle();
  trx_drain();
  et_add(TG_START | 32'hF4); et_add(TG_RSTART | 32'hF5); et_add(TG_END);
  check_trx("10-bit read (figure 4-22)");
  clr_ev();
  ext.start();   xw(8'hF2, 1, "other A[9:8]");
  ext.restart(); xw(8'hF4, 0, "matching prefix"); xw(8'hA4, 1, "other A[7:0]");
  ext.restart(); xw(8'hF5, 1, "read prefix without a selected address");
  ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_TADDR | I_TSTOP, 0, "no event for another 10-bit address");
  rd_bits(A_STATUS, ST_TRX_EMPTY, ST_TRX_EMPTY, "no TRX entry for another 10-bit address");
  // ---- controller role: ordinary commands ----
  ip_init();
  tgt.en = 1; tgt.addr = 7'h7A; tgt.tx_mem[0] = 8'h3C;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1F4); cmd(32'h0A5); cmd(32'h1F5); cmd(32'hE00);
  wait_cmpl(100, 0, "10-bit read by the controller");
  ex_s(); ex_a(8'hF4); ex_a(8'hA5); ex_sr(); ex_a(8'hF5); ex_n_(8'h3C); ex_p();
  check_bus("10-bit read by the controller");
endtask

// 4.5.6, 6.9
task automatic t_device_id(); /*verilator no_inline_task*/
  tgt_init(TC_DEVID);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.start(); xw(8'hF8, 0, "Device ID address"); xw(8'h75, 0, "own address, LSB don't care");
  settle();
  rd_bits(A_TSTAT, 32'h400, 32'h400, "TSTAT.DEVID_ACTIVE = 1");
  ext.restart(); xw(8'hF9, 0, "Device ID read");
  xr(0, DEVID_RST[23:16], "ID byte 1"); xr(0, DEVID_RST[15:8], "ID byte 2"); xr(0, DEVID_RST[7:0], "ID byte 3");
  xr(1, DEVID_RST[23:16], "ID wraps around");
  ext.stop();
  settle();
  rd_bits(A_TSTAT, 32'h400, 0, "TSTAT.DEVID_ACTIVE = 0 after the STOP");
  // D4, D6, D9: not armed
  ext.start();   xw(8'hF8, 0, "Device ID address"); xw(8'h20, 1, "address of another device");
  ext.restart(); xw(8'hF9, 1, "Device ID read, not armed");
  ext.restart(); xw(8'hF8, 0, "Device ID address"); 
  ext.restart(); xw(8'hF9, 1, "Device ID read without an address byte");
  ext.stop();
  // D10: another address after Sr disarms
  ext.start();   xw(8'hF8, 0, "Device ID address"); xw(8'h74, 0, "own address");
  ext.restart(); xw(8'h20, 1, "another address disarms");
  ext.restart(); xw(8'hF9, 1, "Device ID read, disarmed");
  ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_TADDR | I_TSTOP | I_TX_REQ, 0, "the Device ID creates no event");
  rd_bits(A_STATUS, ST_TRX_EMPTY, ST_TRX_EMPTY, "the Device ID creates no TRX entry");
  // new value of the register
  wr(A_DEVID, 32'h00AB_CDEF); cfg_sync();
  ext.start();   xw(8'hF8, 0, "Device ID address"); xw(8'h74, 0, "own address");
  ext.restart(); xw(8'hF9, 0, "Device ID read");
  xr(0, 8'hAB, "ID byte 1"); xr(0, 8'hCD, "ID byte 2"); xr(1, 8'hEF, "ID byte 3");
  ext.stop();
  // ---- controller role ----
  ip_init();
  tgt.en = 1; tgt.addr = 7'h7C;
  tgt.tx_mem[0] = 8'h01; tgt.tx_mem[1] = 8'h23; tgt.tx_mem[2] = 8'h45;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1F8); cmd(32'h0A0); cmd(32'h1F9); cmd(32'h400); cmd(32'h400); cmd(32'hE00);
  wait_cmpl(100, 0, "Device ID read by the controller");
  ex_s(); ex_a(8'hF8); ex_a(8'hA0); ex_sr(); ex_a(8'hF9); ex_a(8'h01); ex_a(8'h23); ex_n_(8'h45); ex_p();
  check_bus("Device ID read by the controller");
endtask

// 4.3.4, 4.5.7
task automatic t_tgt_hs(); /*verilator no_inline_task*/
  tgt_init(TC_TTX_ACLR);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ttx[0] = 8'h1E; ttx[1] = 8'hE1;
  fork
    begin
      ext.start(); xw(8'h0C, 1, "Hs controller code");
      ext.set_hs();
      ext.restart(); xw(8'h74, 0, "address W in Hs"); xw(8'hA6, 0, "data in Hs"); xw(8'h59, 0, "data in Hs");
      check(hs_mode_o === 1'b1, "hs_mode_o = 1 in Hs-mode");
      ext.restart(); xw(8'h75, 0, "address R in Hs"); xr(0, 8'h1E, "Hs read 1"); xr(1, 8'hE1, "Hs read 2");
      ext.stop();
      bfm_speed(fsp);
    end
    serve_tx(2, "Hs read");
  join
  settle();
  check(hs_mode_o === 1'b0, "hs_mode_o = 0 after the STOP");
  rd_bits(A_INTR_STAT, I_HS_DET | I_TTX_DONE | I_TSTOP | I_BUS_ERR, I_HS_DET | I_TTX_DONE | I_TSTOP, "events in Hs-mode");
  trx_drain();
  et_add(TG_START | 32'h74); et_add(32'hA6); et_add(32'h59); et_add(TG_RSTART | 32'h75); et_add(TG_END);
  check_trx("Hs-mode target");
  check(n_cs_en == 0, "the target never enables the current source");
endtask

// 4.18, R12
task automatic t_tgt_arb(); /*verilator no_inline_task*/
  tgt_init(TC_TTX_ACLR);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ttx[0] = 8'hE0; ttx[1] = 8'h00;                 // 1110_0000
  fork
    begin
      // The third bit is pulled low by another target: 11 0 and then released: 11111
      ext.start(); xw(8'h75, 0, "address R");
      xr(0, 8'hDF, "byte after the lost bit is released by the IP");
      xr(1, 8'hFF, "R12: nothing is driven after the loss");
      ext.stop();
    end
    begin
      serve_tx(2, "target arbitration");
      wait_bus(2, 2, 20, "third data bit");       // S, address; then the falls after bits 7 and 6
      #(t_sda()) hold_sda = 1;
      wait_bus(2, 1, 10, "end of the third data bit");
      #50 hold_sda = 0;
    end
  join
  settle();
  rd_bits(A_INTR_STAT, I_TARB_LOST | I_TTX_DONE | I_TSTOP, I_TARB_LOST | I_TSTOP, "events of a lost arbitration");
  rd_bits(A_FIFO_STAT, 32'h003F_0000, 0, "TTX flushed after TARB_LOST");
  trx_drain();
  et_add(TG_START | 32'h75); et_add(TG_END);
  check_trx("target arbitration");
endtask
