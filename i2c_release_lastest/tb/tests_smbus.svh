//------------------------------------------------------------------------------
// Tests 26-30: PEC, block, TACK, ARA, ARP. The byte values and the PEC of the figures
// of chapter 4 are used, so the CRC does not depend only on crc8() of the testbench.
//------------------------------------------------------------------------------

function automatic bit no_smbus(); /*verilator no_inline_task*/
  if (!SMBUS_EN) skipped = 1;
  return !SMBUS_EN;
endfunction

// 4.15.3, 4.16.3, 6.19
task automatic pec_ctrl_init(input logic [31:0] smb); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1; tgt.addr = 7'h5A;
  wr(A_SMB_CTRL, smb);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
endtask

task automatic t_pec_ctrl(); /*verilator no_inline_task*/
  if (no_smbus()) return;
  check(crc8(crc8(crc8(crc8(0, 8'hB4), 8'h21), 8'h34), 8'h12) == 8'h3B, "crc8() reproduces figure 4-16");
  pec_ctrl_init(32'h00FF_0001);
  // ---- Write Word, figure 4-16 ----
  cmd(32'h1B4); cmd(32'h021); cmd(32'h034); cmd(32'h012); cmd(32'h2200);
  wait_cmpl(100, 0, "Write Word with PEC");
  ex_s(); ex_a(8'hB4); ex_a(8'h21); ex_a(8'h34); ex_a(8'h12); ex_a(8'h3B); ex_p();
  check_bus("Write Word with PEC");
  rd_bits(A_CXFER, 32'hFFFF, 3, "CXFER excludes the PEC");
  clr_ev();
  // ---- Read Byte, figure 4-17 ----
  tgt.tx_mem[0] = 8'h3C; tgt.tx_mem[1] = 8'hE0; tgt.tx_idx = 0;
  cmd(32'h1B4); cmd(32'h08D); cmd(32'h1B5); cmd(32'h400); cmd(32'h2E00);
  wait_cmpl(100, 0, "Read Byte with PEC");
  ex_s(); ex_a(8'hB4); ex_a(8'h8D); ex_sr(); ex_a(8'hB5); ex_a(8'h3C); ex_n_(8'hE0); ex_p();
  check_bus("Read Byte with PEC");
  crx_collect(2, 5, "Read Byte with PEC");
  check_eq("CRX data", crx[0], 32'h03C);
  check_eq("CRX PEC byte: PEC and LAST set", crx[1], 32'h3E0);
  rd_bits(A_INTR_STAT, I_PEC_ERR, 0, "correct PEC");
  clr_ev();
  // ---- Read Byte with a wrong PEC: the transfer still ends normally ----
  tgt.tx_mem[1] = 8'hE1; tgt.tx_idx = 0;
  cmd(32'h1B4); cmd(32'h08D); cmd(32'h1B5); cmd(32'h400); cmd(32'h2E00);
  wait_cmpl(100, C_PEC_ERR, "Read Byte with a wrong PEC");
  rd_bits(A_INTR_STAT, I_PEC_ERR | I_NACK, I_PEC_ERR, "PEC_ERR");
  rd_eq(A_PEC_STAT, 32'h0000_E1E0, "PEC_STAT: SRC = 0, RECV, CALC");
  ex_s(); ex_a(8'hB4); ex_a(8'h8D); ex_sr(); ex_a(8'hB5); ex_a(8'h3C); ex_n_(8'hE1); ex_p();
  check_bus("Read Byte with a wrong PEC");
  crx_collect(2, 5, "wrong PEC");
  clr_ev(); wr(A_CSTAT, C_ALL);
  // ---- Block Write, figure 4-11 ----
  cmd(32'h1B4); cmd(32'h040); cmd(32'hA203); cmd(32'h011); cmd(32'h022); cmd(32'h033);
  wait_cmpl(120, 0, "Block Write with PEC");
  ex_s(); ex_a(8'hB4); ex_a(8'h40); ex_a(8'h03); ex_a(8'h11); ex_a(8'h22); ex_a(8'h33); ex_a(8'hCB); ex_p();
  check_bus("Block Write with PEC");
  rd_bits(A_CXFER, 32'hFFFF, 5, "CXFER.BYTES: command, count and data");
  clr_ev();
  // ---- Block Read, figure 4-12 ----
  tgt.tx_mem[0] = 8'h02; tgt.tx_mem[1] = 8'hA5; tgt.tx_mem[2] = 8'h5A; tgt.tx_mem[3] = 8'hFD; tgt.tx_idx = 0;
  cmd(32'h1B4); cmd(32'h040); cmd(32'h1B5); cmd(32'hAE00);
  wait_cmpl(120, 0, "Block Read with PEC");
  ex_s(); ex_a(8'hB4); ex_a(8'h40); ex_sr(); ex_a(8'hB5); ex_a(8'h02); ex_a(8'hA5); ex_a(8'h5A); ex_n_(8'hFD); ex_p();
  check_bus("Block Read with PEC");
  crx_collect(4, 5, "Block Read with PEC");
  check_eq("CRX byte count", crx[0], 32'h002);
  check_eq("CRX data 0",     crx[1], 32'h0A5);
  check_eq("CRX data 1",     crx[2], 32'h05A);
  check_eq("CRX PEC",        crx[3], 32'h3FD);
  rd_eq(A_CXFER, 32'h0002_0003, "CXFER: BLKLEN = 2, BYTES = 3");
  clr_ev();
  // ---- the PEC restarts at an Sr with a write address: Group Command, 6.21 ----
  tgt.addr = 7'h5A;
  cmd(32'h1B4); cmd(32'h001); cmd(32'h080); cmd(32'h2000);
  cmd(32'h1B4); cmd(32'h001); cmd(32'h080); cmd(32'h2200);
  wait_cmpl(150, 0, "Group Command");
  ex_s();  ex_a(8'hB4); ex_a(8'h01); ex_a(8'h80); ex_a(8'hDD);
  ex_sr(); ex_a(8'hB4); ex_a(8'h01); ex_a(8'h80); ex_a(8'hDD); ex_p();
  check_bus("PEC restart at Sr + W");
  // ---- byte count above BLK_MAX ----
  pec_ctrl_init(32'h0002_0001);                   // BLK_MAX = 2
  tgt.tx_mem[0] = 8'h03;
  cmd(32'h1B4); cmd(32'h040); cmd(32'h1B5); cmd(32'hAE00);
  wait_cmpl(120, C_BLK_ERR, "byte count above BLK_MAX");
  ex_s(); ex_a(8'hB4); ex_a(8'h40); ex_sr(); ex_a(8'hB5); ex_n_(8'h03); ex_p();
  check_bus("byte count above BLK_MAX");
endtask

// 4.16.4, TCFG.ACKCTL = 0
task automatic t_pec_tgt(); /*verilator no_inline_task*/
  if (no_smbus()) return;
  ip_init();
  wr(A_TADDR, 32'h0000_00DA);                     // 0x5A
  wr(A_TCFG, TC_TTX_ACLR);
  wr(A_SMB_CTRL, 32'h00FF_0001);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  // ---- correct, then wrong PEC: only the end entry tells the difference ----
  ext.start(); xw(8'hB4, 0, "address"); xw(8'h21, 0, "data"); xw(8'h34, 0, "data"); xw(8'h12, 0, "data");
  xw(8'h3B, 0, "correct PEC"); ext.stop();
  settle();
  trx_drain();
  check(trx_n == 6 && trx[5] === (TG_END | TG_PEC), "end entry with PEC = 1 after a correct PEC");
  trx_n = 0;
  ext.start(); xw(8'hB4, 0, "address"); xw(8'h21, 0, "data"); xw(8'h34, 0, "data"); xw(8'h12, 0, "data");
  xw(8'h3A, 0, "wrong PEC is ACKed with ACKCTL = 0"); ext.stop();
  settle();
  trx_drain();
  check(trx_n == 6 && trx[5] === TG_END, "end entry with PEC = 0 after a wrong PEC");
  trx_n = 0; clr_ev();
  // ---- the result belongs to the packet of the IP, figure 4-18 ----
  ext.start();   xw(8'hB4, 0, "packet 1"); xw(8'h01, 0, "data"); xw(8'h80, 0, "data"); xw(8'hDC, 0, "wrong PEC");
  ext.restart(); xw(8'hB6, 1, "packet 2, other device");
  xw(8'h01, 1, "data"); xw(8'h80, 1, "data"); xw(8'h0B, 1, "correct PEC of packet 2");
  ext.stop();
  settle();
  trx_drain();
  et_add(TG_START | 32'hB4); et_add(32'h01); et_add(32'h80); et_add(32'hDC); et_add(TG_END);
  check_trx("Group Command with a wrong PEC (figure 4-18)");
  ext.start();   xw(8'hB4, 0, "packet 1"); xw(8'h01, 0, "data"); xw(8'h80, 0, "data"); xw(8'hDD, 0, "correct PEC");
  ext.restart(); xw(8'hB6, 1, "packet 2, other device"); xw(8'h01, 1, "data");
  ext.stop();
  settle();
  trx_drain();
  check(trx_n == 5 && trx[4] === (TG_END | TG_PEC), "Group Command: PEC = 1 for the packet of the IP");
  trx_n = 0; clr_ev();
  // ---- transmit: TTXDATA.PEC, figure 4-17 seen from the target ----
  ttx[0] = 32'h03C; ttx[1] = 32'h200;
  fork
    begin
      ext.start();   xw(8'hB4, 0, "address W"); xw(8'h8D, 0, "command");
      ext.restart(); xw(8'hB5, 0, "address R"); xr(0, 8'h3C, "data"); xr(1, 8'hE0, "PEC sent by the IP");
      ext.stop();
    end
    serve_tx(2, "target transmits a PEC");
  join
  settle();
  rd_bits(A_TXFER, 32'hFFFF, 1, "TXFER excludes the PEC");
endtask

// 4.17, 6.20, figure 4-20
task automatic tack_wait(input logic [7:0] d, input string msg); /*verilator no_inline_task*/
  wait_ev(I_TACK_REQ, 60, {msg, ": TACK_REQ"});
  rd_eq(A_TACK, 32'h8000_0000 | (32'(d) << 16), {msg, ": TACK.HOLD and DATA"});
  check(scl === 1'b0 && scl_oe_o === 1'b1, {msg, ": SCL held before the ACK bit"});
  rd_bits(A_STATUS, ST_TGT_HOLD, ST_TGT_HOLD, {msg, ": TGT_HOLD"});
  wr(A_INTR_STAT, I_TACK_REQ);
endtask

// ---- late TACK (4.17, R43): a write while the target holds no byte is dropped ----
task automatic tack_init(input bit text); /*verilator no_inline_task*/
  ip_init();
  wr(A_TADDR, 32'h0000_00DA);
  wr(A_TCFG, TC_ACKCTL);
  wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS | (text ? SC_TEXT_EN : 0));
  if (text) wr(A_SMB_TLOW, 32'h0DBB_0001);        // TEXT_TOUT after 2.56 us
  else      wr(A_TIMEOUT, 32'h8000_0000 | 32'd150);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
endtask

task automatic tack_drop(input logic [31:0] v, input string msg); /*verilator no_inline_task*/
  logic [31:0] s0, s1;
  rd(A_INTR_STAT, s0);
  wr(A_TACK, v);                                  // wr checks PSLVERR = 0
  cfg_sync();
  rd_bits(A_TACK, 32'h8000_0000, 0, {msg, ": HOLD = 0 after the dropped write"});
  rd(A_INTR_STAT, s1);
  check((s1 & ~s0 & EVENT_MASK) === 0, {msg, ": no event from the dropped write"});
endtask

// Frame A is cut by a timeout while its byte is held, frame B follows. v is written: 0 before the STOP
// of A, 1 after it, 2 in the address byte of B, 3 in the data byte of B, 4 while B holds a byte
// (accepted, for the byte that is held now), 5 as the second write for one byte
task automatic tack_late(input int pos, input logic [31:0] v, input bit text); /*verilator no_inline_task*/
  string nm;
  bit    nk;
  nm = $sformatf("TACK = 0x%04h, late position %0d after %s", v, pos, text ? "TEXT_TOUT" : "SCL_TOUT");
  nk = pos == 4 && v[0];
  fork
    begin
      ext.start(); xw(8'hB4, 0, "address"); xw(8'h5A, 1, {nm, ": byte without a decision"});
      if (pos == 0) tack_drop(v, nm);
      ext.stop();
    end
    begin
      tack_wait(8'h5A, {nm, ", frame A"});
      wait_ev(text ? I_TEXT_TOUT : I_SCL_TOUT, 10, {nm, ": timeout"});
    end
  join
  settle();
  if (pos == 1) tack_drop(v, nm);
  trx_drain();                                    // the held byte was not ACKed: it is no lost byte
  et_add(TG_START | 32'hB4); et_add(TG_END | (text ? 32'h00 : 32'h01));
  check_trx({nm, ": frame A"});
  clr_ev(); mon.clear();
  fork
    begin
      ext.start(); xw(8'hB4, 0, "address"); xw(8'h6B, nk, {nm, ": byte 1 of frame B"});
      xw(8'h6C, nk, {nm, ": byte 2 of frame B"}); ext.stop();
    end
    begin
      if (pos == 2) begin wait_falls(3, 10, nm);  tack_drop(v, nm); end
      if (pos == 3) begin wait_falls(12, 10, nm); tack_drop(v, nm); end
      tack_wait(8'h6B, {nm, ", byte 1 of frame B"});
      wr(A_TACK, pos == 4 ? v : 32'h0);
      if (pos == 5) tack_drop(v, nm);
      if (pos != 4) begin                         // no NACK, CNT, PEC or LAST was kept
        tack_wait(8'h6C, {nm, ", byte 2 of frame B"}); wr(A_TACK, 32'h0);
      end
    end
  join
  settle();
  rd_bits(A_INTR_STAT, I_TACK_REQ | I_TEXT_TOUT | I_SCL_TOUT | I_TRX_OVF | I_PEC_ERR | I_BUS_ERR | I_TSTOP, I_TSTOP, {nm, ": events of frame B"});
  trx_drain();
  et_add(TG_START | 32'hB4); if (!nk) begin et_add(32'h6B); et_add(32'h6C); end et_add(TG_END);
  check_trx({nm, ": frame B"});
  clr_ev();
endtask

// The write is moved across the timeout in small steps. It is either accepted before the timeout or
// dropped, and it never changes the next frame
task automatic tack_race_tout(); /*verilator no_inline_task*/
  real   t0, len;
  logic  n;
  int    n_acc, n_drop;
  string nm;
  n_acc = 0; n_drop = 0; len = 0;
  tack_init(0);
  for (int i = -1; i < 14; i++) begin             // -1: only measures the length of the hold
    nm = $sformatf("TACK near SCL_TOUT, step %0d", i);
    fork
      begin ext.start(); xw(8'hB4, 0, "address"); ext.wr_byte(8'h5A, n); ext.stop(); end
      begin
        t0 = $realtime;
        while (scl_oe_o !== 1'b1 && ($realtime - t0) < 30_000.0) #1;
        t0 = $realtime;
        if (i < 0) begin
          while (scl_oe_o === 1'b1 && ($realtime - t0) < 10_000.0) #1;
          len = $realtime - t0;
        end else begin
          #(len - i * (12.0 + tsu_dat(fsp) * TI / 10.0));
          wr(A_TACK, 32'h0000_0300);              // ACK, CNT = 3
        end
      end
    join
    settle();
    if (n === 1'b0) n_acc++; else n_drop++;
    if (i < 0) check(n === 1'b1, {nm, ": NACK without a write"});
    rd_bits(A_INTR_STAT, I_SCL_TOUT, n === 1'b0 ? 0 : I_SCL_TOUT, {nm, ": SCL_TOUT exactly when the byte is not ACKed"});
    rd_bits(A_TACK, 32'h8000_0000, 0, {nm, ": HOLD = 0"});
    trx_drain();
    et_add(TG_START | 32'hB4);
    // accepted, but SCL_TOUT comes in TSU_DAT before SCL is released: the byte is in TRX already
    if (n === 1'b0 || (i >= 0 && trx_n == 3)) et_add(32'h5A);
    et_add(TG_END | (n === 1'b0 ? 32'h00 : 32'h01));
    check_trx({nm, ": TRX"});
    clr_ev();
    fork
      begin ext.start(); xw(8'hB4, 0, "address"); xw(8'h6B, 0, {nm, ": next frame"}); ext.stop(); end
      begin tack_wait(8'h6B, {nm, ", next frame"}); wr(A_TACK, 32'h0); end
    join
    settle(); trx_drain();
    et_add(TG_START | 32'hB4); et_add(32'h6B); et_add(TG_END); check_trx({nm, ": next frame"});
    clr_ev();
  end
  check(n_acc > 0 && n_drop > 1, $sformatf("TACK near SCL_TOUT: %0d accepted, %0d dropped, both must occur", n_acc, n_drop));
endtask

// The write (NACK) is moved across the start of the hold: dropped before it, accepted after it
task automatic tack_race_hold(); /*verilator no_inline_task*/
  logic        n;
  logic [31:0] d;
  int          n_acc, n_drop;
  string       nm;
  n_acc = 0; n_drop = 0;
  tack_init(0);
  for (int i = 0; i < 14; i++) begin
    nm = $sformatf("TACK near the start of the hold, step %0d", i);
    mon.clear();
    fork
      begin ext.start(); xw(8'hB4, 0, "address"); ext.wr_byte(8'h6B, n); ext.stop(); end
      begin
        wait_falls(17, 20, nm);                   // the hold begins after fall 18
        #(ext.t_low + ext.t_high - 180.0 + 20.0 * i);
        wr(A_TACK, 32'h0000_0001);
        #300 rd(A_TACK, d);
        if (d[31]) begin n_drop++; wr(A_TACK, 32'h0); end else n_acc++;
      end
    join
    settle();
    check(n === !d[31], {nm, d[31] ? ": dropped, the later ACK counts" : ": accepted, NACK"});
    rd_bits(A_INTR_STAT, I_SCL_TOUT | I_TRX_OVF, 0, {nm, ": no error event"});
    trx_drain();
    et_add(TG_START | 32'hB4); if (d[31]) et_add(32'h6B); et_add(TG_END); check_trx(nm);
    clr_ev();
  end
  check(n_acc > 0 && n_drop > 0, $sformatf("TACK near the start of the hold: %0d accepted, %0d dropped, both must occur", n_acc, n_drop));
endtask

task automatic t_tack(); /*verilator no_inline_task*/
  if (no_smbus()) return;
  ip_init();
  wr(A_TADDR, 32'h0000_00DA);
  wr(A_TCFG, TC_ACKCTL);
  wr(A_SMB_CTRL, 32'h00FF_0001);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  // ---- Write Word with PEC: one hold in the whole packet ----
  mon.reset_timing();
  fork
    begin
      ext.start(); xw(8'hB4, 0, "address"); xw(8'h21, 0, "command code"); xw(8'h34, 0, "data low");
      xw(8'h12, 0, "data high"); xw(8'h3B, 0, "correct PEC"); ext.stop();
    end
    begin
      tack_wait(8'h21, "command code");
      #500;
      check(scl === 1'b0, "SCL stays low until TACK is written");
      wr(A_TACK, 32'h0000_0202);                  // ACK, CNT = 2, PEC
    end
  join
  settle();
  check(mon.n_meas_str == 1, "SCL is held once in the packet");
  check_rng("R10 delay of the hold", mon.strdly_min, mon.strdly_max, (lat(spk(fsp)) + 1) * TI, (lat(spk(fsp)) + 2) * TI);
  check_min("R10: TSU_DAT between the ACK level and SCL release", mon.relsu_min, tsu_dat(fsp) * TI);
  rd_bits(A_INTR_STAT, I_TACK_REQ | I_PEC_ERR | I_TSTOP, I_TSTOP, "events of a correct packet");
  trx_drain();
  et_add(TG_START | 32'hB4); et_add(32'h21); et_add(32'h34); et_add(32'h12); et_add(TG_PEC | 32'h3B); et_add(TG_END | TG_PEC);
  check_trx("Write Word with TACK and PEC");
  clr_ev();
  // ---- wrong PEC: NACK and PEC_ERR ----
  fork
    begin
      ext.start(); xw(8'hB4, 0, "address"); xw(8'h21, 0, "command code"); xw(8'h34, 0, "data low");
      xw(8'h12, 0, "data high"); xw(8'h3A, 1, "wrong PEC"); ext.stop();
    end
    begin tack_wait(8'h21, "command code"); wr(A_TACK, 32'h0000_0202); end
  join
  settle();
  rd_bits(A_INTR_STAT, I_PEC_ERR, I_PEC_ERR, "PEC_ERR in the target role");
  rd_eq(A_PEC_STAT, 32'h0001_3A3B, "PEC_STAT: SRC = 1, RECV, CALC");
  trx_drain();
  et_add(TG_START | 32'hB4); et_add(32'h21); et_add(32'h34); et_add(32'h12); et_add(TG_END);
  check_trx("wrong PEC");
  clr_ev();
  // ---- NACK of an unsupported command: the byte is dropped, the following ones too ----
  fork
    begin
      ext.start(); xw(8'hB4, 0, "address"); xw(8'hFE, 1, "unsupported command"); xw(8'h01, 1, "next byte"); ext.stop();
    end
    begin tack_wait(8'hFE, "unsupported command"); wr(A_TACK, 32'h0000_0001); end
  join
  settle();
  trx_drain();
  et_add(TG_START | 32'hB4); et_add(TG_END);
  check_trx("TACK.NACK");
  clr_ev();
  // ---- ACKCNT = 1: hold at the second byte; LAST: NACK afterwards ----
  wr(A_TCFG, TC_ACKCTL | 32'h0000_0100); cfg_sync();
  fork
    begin
      ext.start(); xw(8'hB4, 0, "address"); xw(8'h41, 0, "ACKed by ACKCNT"); xw(8'h42, 0, "ACKed by TACK");
      xw(8'h43, 1, "after LAST"); ext.stop();
    end
    begin
      tack_wait(8'h42, "second byte");
      wr_x(A_TACK, 32'h0000_0001, 4'b1110, 1'b0); // without PSTRB[0]: ignored
      cfg_sync();
      rd_bits(A_TACK, 32'h8000_0000, 32'h8000_0000, "TACK write without PSTRB[0] is ignored");
      wr(A_TACK, 32'h0000_0004);
    end
  join
  settle();
  trx_drain();
  et_add(TG_START | 32'hB4); et_add(32'h41); et_add(32'h42); et_add(TG_END);
  check_trx("ACKCNT and LAST");
  for (int text = 0; text < 2; text++) begin
    tack_init(text != 0);
    for (int pos = 0; pos < 6; pos++)
      tack_late(pos, ((pos + text) & 1) != 0 ? 32'h0000_0306 : 32'h0000_0001, text != 0);
  end
  tack_race_tout();
  tack_race_hold();
endtask

// 4.22, 6.22
task automatic t_ara(); /*verilator no_inline_task*/
  if (no_smbus()) return;
  tgt_init(0);
  wr(A_SMB_CTRL, 32'h00FF_0031);                  // SMBUS, ARA_EN, ARA_PEC
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.start(); xw(8'h19, 1, "ARA without a request"); ext.stop();
  wr(A_SMB_ALERT, 1); cfg_sync();
  ext.start(); xw(8'h18, 1, "write to the ARA is always NACKed"); ext.stop();
  rd_bits(A_SMB_ALERT, 1, 1, "REQ still set");
  ext.start(); xw(8'h19, 0, "ARA with a request"); xr(1, 8'h74, "address of the IP"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_ARA_DONE | I_TADDR | I_TSTOP, I_ARA_DONE, "events of the ARA");
  rd_eq(A_SMB_ALERT, 0, "REQ cleared by hardware");
  rd_bits(A_STATUS, ST_TRX_EMPTY, ST_TRX_EMPTY, "the ARA does not write TRX");
  rd_eq(A_TSTAT, 0, "the ARA does not change TSTAT");
  ext.start(); xw(8'h19, 1, "ARA after the answer"); ext.stop();
  // with PEC
  clr_ev();
  wr(A_SMB_ALERT, 1); cfg_sync();
  ext.start(); xw(8'h19, 0, "ARA"); xr(0, 8'h74, "address of the IP");
  xr(1, crc8(crc8(0, 8'h19), 8'h74), "PEC of the ARA answer"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_ARA_DONE, I_ARA_DONE, "ARA_DONE with PEC");
  // arbitration lost: REQ stays 1, no TARB_LOST. The IP sends 0x74, another target 0x30
  clr_ev();
  wr(A_SMB_ALERT, 1); cfg_sync(); mon.clear();
  fork
    begin ext.start(); xw(8'h19, 0, "ARA"); xr(1, 8'h3F, "bit 6 pulled low by another target"); ext.stop(); end
    begin
      wait_bus(2, 2, 40, "bit 6 of the ARA answer");
      #(t_sda()) hold_sda = 1;
      wait_bus(2, 1, 10, "end of bit 6");
      #50 hold_sda = 0;
    end
  join
  settle();
  rd_bits(A_INTR_STAT, I_ARA_DONE | I_TARB_LOST, 0, "arbitration lost in the ARA");
  rd_bits(A_SMB_ALERT, 1, 1, "REQ stays 1 after arbitration lost");
  // withdrawn by software
  wr(A_SMB_ALERT, 0); cfg_sync();
  ext.start(); xw(8'h19, 1, "ARA after the request was withdrawn"); ext.stop();
endtask

// 4.23, 6.23
task automatic t_arp(); /*verilator no_inline_task*/
  logic [7:0] c, b;
  if (!ARP_EN) begin skipped = 1; return; end
  ip_init();
  wr(A_SMB_CTRL, 32'h00FF_0001);
  wr(A_TADDR, 0);
  wr(A_ARP_CTRL, 32'h3);                          // assignable address
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  // ---- Prepare to ARP: wrong PEC, then correct ----
  c = crc8(crc8(0, 8'hC2), 8'h01);
  ext.start(); xw(8'hC2, 0, "ARP address"); xw(8'h01, 0, "Prepare to ARP"); xw(~c, 1, "wrong PEC"); ext.stop();
  settle();
  rd_bits(A_ARP_STAT, 32'h1F00, 32'h1000, "ARP_STAT.REJ after a wrong PEC");
  rd_bits(A_INTR_STAT, I_ARP, I_ARP, "INTR_STAT.ARP");
  wr(A_ARP_STAT, 32'h1F00); clr_ev();
  ext.start(); xw(8'hC2, 0, "ARP address"); xw(8'h01, 0, "Prepare to ARP"); xw(c, 0, "PEC"); ext.stop();
  settle();
  rd_eq(A_ARP_STAT, 32'h0000_0100, "ARP_STAT.PREP, AV = AR = 0");
  rd_bits(A_INTR_STAT, I_ARP | I_TADDR | I_TSTOP, I_ARP, "ARP does not set TADDR or TSTOP");
  wr(A_ARP_STAT, 32'h1F00); clr_ev();
  // ---- Get UDID (general): 0x11, UDID, 0xFF because AV = 0, PEC ----
  c = crc8(crc8(crc8(crc8(0, 8'hC2), 8'h03), 8'hC3), 8'h11);
  ext.start();   xw(8'hC2, 0, "ARP address"); xw(8'h03, 0, "Get UDID");
  ext.restart(); xw(8'hC3, 0, "ARP address, read"); xr(0, 8'h11, "byte count");
  for (int i = 15; i >= 0; i--) begin
    b = UDID_RST[8*i +: 8];
    xr(0, b, $sformatf("UDID[%0d:%0d]", 8*i + 7, 8*i));
    c = crc8(c, b);
  end
  xr(0, 8'hFF, "address byte with AV = 0");
  c = crc8(c, 8'hFF);
  xr(1, c, "PEC of Get UDID");
  ext.stop();
  settle();
  rd_eq(A_ARP_STAT, 32'h0000_0400, "ARP_STAT.UDID");
  wr(A_ARP_STAT, 32'h1F00); clr_ev();
  // ---- Assign address: UDID of another device ----
  ext.start(); xw(8'hC2, 0, "ARP address"); xw(8'h04, 0, "Assign address"); xw(8'h11, 0, "byte count");
  xw(~UDID_RST[127:120], 1, "UDID mismatch"); ext.stop();
  settle();
  rd_eq(A_ARP_STAT, 0, "a UDID mismatch sets nothing");
  rd_bits(A_INTR_STAT, I_ARP, 0, "a UDID mismatch causes no interrupt");
  // ---- Assign address 0x3A ----
  c = crc8(crc8(crc8(0, 8'hC2), 8'h04), 8'h11);
  ext.start(); xw(8'hC2, 0, "ARP address"); xw(8'h04, 0, "Assign address"); xw(8'h11, 0, "byte count");
  for (int i = 15; i >= 0; i--) begin
    b = UDID_RST[8*i +: 8];
    xw(b, 0, "matching UDID byte");
    c = crc8(c, b);
  end
  xw(8'h74, 0, "new address"); c = crc8(c, 8'h74);
  xw(c, 0, "PEC of Assign address");
  settle();
  rd_bits(A_ARP_STAT, 32'h0800, 0, "R14: the address is assigned at the STOP, not earlier");
  ext.stop();
  settle();
  rd_eq(A_ARP_STAT, 32'h003A_0803, "ARP_STAT: ADDR, ASSIGN, AR, AV");
  rd_bits(A_TADDR, 32'hFF, 32'hBA, "TADDR.ADDR0 and ADDR0_EN assigned by hardware");
  rd_bits(A_STATUS, ST_TRX_EMPTY, ST_TRX_EMPTY, "ARP does not write TRX");
  // 4.23.3: a write to TADDR changes only slot 1
  wr(A_TADDR, 32'h0000_AB00); cfg_sync();
  rd_eq(A_TADDR, 32'h0000_ABBA, "ADDR0 is owned by hardware with EN = 1, MODE = 3");
  ext.start(); xw(8'h74, 0, "assigned address"); ext.stop();
  // ---- Reset device (general): the address is lost ----
  c = crc8(crc8(0, 8'hC2), 8'h02);
  ext.start(); xw(8'hC2, 0, "ARP address"); xw(8'h02, 0, "Reset device"); xw(c, 0, "PEC"); ext.stop();
  settle();
  rd_bits(A_ARP_STAT, 32'h0203, 32'h0200, "ARP_STAT.RST, AV = AR = 0");
  ext.start(); xw(8'h74, 1, "address after Reset device"); ext.stop();
endtask
