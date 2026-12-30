//------------------------------------------------------------------------------
// Tests 49-57: corner cases of timing, addressing, Quick, SMBus protocols, ARP, order of status
// and events, clocks, DMA sweeps, flush and soft reset, DFT
//------------------------------------------------------------------------------

// 4.4.2, 4.3.3, R32: SCL_LOW against THD_DAT + 2; tBUF against IDLE_VAL
task automatic t_timing_corner(); /*verilator no_inline_task*/
  int lo [0:7], hd [0:7], idl [0:2], eff;
  lo = '{0, 1, 5, 11, 12, 13, 20, 18};
  hd = '{0, 4, 16, 10, 10, 10, 8, 16};
  for (int i = 0; i < 8; i++) begin
    ip_init(FMP);
    tgt.en = 1; tgt.t_hd = 20;
    wr(A_TIM_SCL, {16'(scl_high(FMP)), 16'(lo[i])});
    wr(A_TIM_DAT, {16'd2, 16'(hd[i])});
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    mon.reset_timing();
    cmd(32'h1A0); cmd(32'h05A); cmd(32'h2A5);
    wait_cmpl(100, 0, $sformatf("SCL_LOW = %0d, THD_DAT = %0d", lo[i], hd[i]));
    eff = (hd[i] == 0 ? 1 : hd[i]) + 2;           // THD_DAT = 0 is used as 1 (4.4.2)
    if (lo[i] > eff) eff = lo[i];
    check_rng($sformatf("tLOW with SCL_LOW = %0d, THD_DAT = %0d", lo[i], hd[i]), mon.low_min, mon.low_max,
              (lat(5) + eff - 1) * TI, (lat(5) + eff) * TI);
    ex_s(); ex_a(8'hA0); ex_a(8'h5A); ex_a(8'hA5); ex_p();
    check_bus("short SCL low phase");
  end
  idl = '{60, 100, 200};
  foreach (idl[i]) begin
    ip_init(FMP);
    tgt.en = 1;
    wr(A_TIM_SCL, {16'd20, 16'(scl_low(FMP))});   // shorter than every IDLE_VAL used here
    wr(A_TIM_STO, {16'd100, 16'd26});
    wr(A_BUSIDLE, idl[i]);
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    mon.reset_timing();
    for (int k = 0; k < 3; k++) begin cmd(32'h1A0); cmd(32'h2FF); end
    poll(A_STATUS, ST_CMD_EMPTY | ST_CTRL_ACT | ST_CTRL_WAIT, ST_CMD_EMPTY, 150, "three transfers");
    check(mon.n_stop == 3, "three transfers on the bus");
    check_min($sformatf("R32: tBUF = 100 cycles with IDLE_VAL = %0d", idl[i]), mon.buf_min, 100 * TI);
  end
endtask

// 4.19.3, 4.4.4, 4.3.4
task automatic t_addr_corner(); /*verilator no_inline_task*/
  logic [7:0] lo [0:5];
  lo = '{8'h00, 8'h06, 8'h74, 8'h75, 8'hF9, 8'hC2};
  // ---- second byte that looks like another address ----
  foreach (lo[i]) begin
    tgt_init(TC_GC_EN | TC_DEVID | TC_TTX_ACLR);
    wr(A_TADDR10, 32'h0000_8200 | lo[i]);
    ip_enable(CTRL_EN | CTRL_TGT_EN);
    ext.start(); xw(8'hF4, 0, "10-bit prefix"); xw(lo[i], 0, "second address byte"); xw(8'h06, 0, "data"); ext.stop();
    settle();
    rd_bits(A_INTR_STAT, I_GC_SWRST | I_TX_REQ | I_BUS_ERR | I_TADDR | I_TSTOP, I_TADDR | I_TSTOP,
            $sformatf("10-bit address 0x2%02h: events", lo[i]));
    rd_bits(A_TSTAT, 32'h3F80, 32'h0800, "TSTAT: only A10 is set");
    trx_drain();
    et_add(TG_START | 32'hF4); et_add(32'h06); et_add(TG_END);
    check_trx($sformatf("write to the 10-bit address 0x2%02h", lo[i]));
  end
  // ---- header that is not completed, then another frame after S or Sr ----
  tgt_init(TC_GC_EN | TC_TTX_ACLR);
  wr(A_TADDR10, 32'h0000_82A5);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  for (int part = 0; part < 2; part++)            // 0: second byte differs, 1: header only
    for (int sr = 0; sr < 2; sr++)
      for (int nxt = 0; nxt < 4; nxt++) begin
        string nm;
        logic [31:0] tag;
        nm  = $sformatf("incomplete header %0d, Sr = %0d, next frame %0d", part, sr, nxt);
        tag = sr != 0 ? TG_RSTART : TG_START;
        clr_ev();
        ext.start(); xw(8'hF4, 0, "10-bit prefix");
        if (part == 0) xw(8'hA4, 1, "second byte of another device");
        if (sr != 0) ext.restart(); else begin ext.stop(); ext.start(); end
        case (nxt)
          0: begin
               xw(8'h74, 0, {nm, ": address W"}); xw(8'h5A, 0, nm); ext.stop();
               et_add(tag | 32'h74); et_add(32'h5A);
             end
          1: begin
               ttx[0] = 8'h96;
               fork
                 begin xw(8'h75, 0, {nm, ": address R"}); xr(1, 8'h96, nm); ext.stop(); end
                 serve_tx(1, nm);
               join
               et_add(tag | 32'h75);
             end
          2: begin
               xw(8'h00, 0, {nm, ": general call"}); xw(8'h06, 0, nm); ext.stop();
               et_add(tag); et_add(32'h06);
             end
          default: begin
               xw(8'hF4, 0, {nm, ": prefix"}); xw(8'hA5, 0, nm); xw(8'h3C, 0, nm); ext.stop();
               et_add(tag | 32'hF4); et_add(32'h3C);
             end
        endcase
        et_add(TG_END);
        settle();
        rd_bits(A_INTR_STAT, I_GC_SWRST | I_BUS_ERR, nxt == 2 ? I_GC_SWRST : 0, {nm, ": GC_SWRST"});
        rd_bits(A_TSTAT, 32'h0900, nxt == 2 ? 32'h100 : nxt == 3 ? 32'h800 : 0, {nm, ": TSTAT.GC, A10"});
        trx_drain();
        check_trx(nm);
      end
  // ---- NAKOK = 1 with a NACK of the address, a middle and the last byte ----
  for (int k = 0; k < 3; k++) begin
    ip_init();
    tgt.en = (k != 0); tgt.nack_idx = k - 1;
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    cmd(32'h1A0 | K_NAKOK); cmd(32'h011 | K_NAKOK); cmd(32'h222 | K_NAKOK);
    wait_cmpl(60, 0, "NAKOK = 1");
    rd_bits(A_INTR_STAT, I_NACK, 0, "NAKOK = 1: no NACK event");
    check(mon.n_ev == 5 && mon.n_stop == 1, $sformatf("NAKOK = 1, case %0d: all three bytes sent", k));
  end
  // ---- the Hs controller code is only an address when HS_EN = 0 ----
  for (int a = 4; a < 8; a++) begin
    ip_init();
    tgt.en = 1; tgt.addr = 7'(a);
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    cmd(32'h100 | (a << 1)); cmd(32'h25A);
    wait_cmpl(60, 0, "ACKed address 0x04-0x07");
    check(hs_mode_o === 1'b0, "bus stays in F/S");
    rd_bits(A_STATUS, ST_HS_ACT, 0, "HS_ACTIVE = 0");
    rd_bits(A_INTR_STAT, I_HS_DET, 0, "no HS_DET when the code is ACKed");
    ex_s(); ex_a(8'(a << 1)); ex_a(8'h5A); ex_p();
    check_bus("address 0x04-0x07 in F/S");
  end
endtask

// 4.19.4, 4.18: read address of the IP with TTX empty or loaded in advance
task automatic t_quick_tgt(); /*verilator no_inline_task*/
  tgt_init(TC_QUICK);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  // the controller reads the complete byte although TTX is empty
  ext.start(); xw(8'h75, 0, "address R"); xr(1, 8'hFF, "byte with TTX empty"); ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_TTX_UNF | I_QUICK | I_TX_REQ | I_TSTOP, I_TTX_UNF | I_TSTOP, "Receive Byte with TTX empty and QUICK_RD = 1");
  trx_drain(); trx_n = 0; clr_ev();
  // MSB = 1: the STOP is possible, the byte is lost
  wr(A_TTXDATA, 32'h0C3); cfg_sync();
  ext.start(); xw(8'h75, 0, "address R"); ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_QUICK | I_TARB_LOST | I_TSTOP, I_QUICK | I_TSTOP, "Quick read, MSB = 1 loaded in advance");
  rd_bits(A_FIFO_STAT, 32'h003F_0000, 0, "the byte is lost");
  trx_drain(); trx_n = 0; clr_ev();
  // MSB = 0: the controller has to read the byte
  wr(A_TTXDATA, 32'h03C); cfg_sync();
  ext.start(); xw(8'h75, 0, "address R"); xr(1, 8'h3C, "byte loaded in advance"); ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_QUICK | I_TARB_LOST | I_TTX_DONE, I_TTX_DONE, "Receive Byte, loaded in advance");
  trx_drain(); trx_n = 0; clr_ev();
  // a read address after an Sr is not affected by QUICK_RD
  ttx[0] = 8'h69;
  fork
    begin ext.start(); xw(8'h74, 0, "address W"); xw(8'h01, 0, "command"); ext.restart();
          xw(8'h75, 0, "address R"); xr(1, 8'h69, "Read Byte"); ext.stop(); end
    serve_tx(1, "read address after an Sr with QUICK_RD = 1");
  join
  settle(); trx_drain(); trx_n = 0;
endtask

// R5, R11: bus monitor with TGT_EN = 0; every way to end TACK.HOLD
task automatic t_hold_end(); /*verilator no_inline_task*/
  logic n;
  ip_init();
  wr(A_TADDR, 32'h0000_00BA);
  ip_enable(CTRL_EN);
  ext.start(); #100;
  rd_bits(A_STATUS, ST_BUS_BUSY | ST_TGT_ACT, ST_BUS_BUSY, "R5: BUS_BUSY follows the bus with TGT_EN = 0");
  xw(8'h74, 1, "TGT_EN = 0: the address is not ACKed"); ext.stop(); settle();
  rd_bits(A_STATUS, ST_BUS_BUSY | ST_TRX_EMPTY, ST_TRX_EMPTY, "R5: bus free after the STOP");
  check(n_sda_oe == 0 && n_scl_oe == 0, "TGT_EN = 0: nothing is driven");
  for (int k = 0; k < 4; k++) begin               // timeout, EN = 0, SWRST, TACK
    tgt_init(TC_ACKCTL);
    if (k == 0) wr(A_TIMEOUT, 32'h8000_0000 | 32'd400);
    ip_enable(CTRL_EN | CTRL_TGT_EN);
    fork
      begin ext.start(); xw(8'h74, 0, "address"); ext.wr_byte(8'h5A, n); ext.stop(); end
      begin
        poll(A_TACK, 32'h8000_0000, 32'h8000_0000, 40, "TACK.HOLD = 1");
        #500;
        case (k)
          0: wait_ev(I_SCL_TOUT, 15, "SCL_TOUT ends the hold");
          1: wr(A_CTRL, 0);
          2: wr(A_CTRL, CTRL_SWRST);
          default: wr(A_TACK, 32'h0);
        endcase
        settle();
        rd_bits(A_TACK, 32'h8000_0000, 0, $sformatf("R11: end %0d of TACK.HOLD", k));
      end
    join
    check(n === (k != 3), $sformatf("R11: end %0d: %s", k, k == 3 ? "ACK" : "NACK"));
    settle();
    check(scl === 1'b1 && sda === 1'b1, "lines free after the hold");
    if (k == 0) begin
      trx_drain(); et_add(TG_START | 32'h74); et_add(TG_END | 32'h01); check_trx("SCL_TOUT during TACK.HOLD");
    end
  end
endtask

// 2.4: SMBUS_EN = 0
task automatic t_no_smbus(); /*verilator no_inline_task*/
  ip_init(); tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  for (int k = 0; k < 2; k++) begin
    cmd(32'h1A0); cmd(k == 0 ? 32'h2200 : 32'h8201);
    wait_cmpl(60, C_CMD_ERR, "E9: PEC or BLK without SMBus");
    ex_s(); ex_a(8'hA0); ex_p(); check_bus("E9 without SMBus");
    wr(A_CSTAT, C_ALL); clr_ev();
  end
  wr(A_INTR_TEST, 32'hFFFF_FFFF); settle();
  rd_bits(A_INTR_STAT, 32'h3D00_0000, 0, "SMBus sources are always 0");
  // 0x0C and 0x61 are ordinary addresses; TTXDATA.PEC is ignored and is not the last byte
  ip_init();
  wr(A_TADDR, 32'h0000_E18C); wr(A_TCFG, TC_TTX_ACLR);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.start(); xw(8'h18, 0, "0x0C is an ordinary address"); ext.stop();
  ext.start(); xw(8'hC2, 0, "0x61 is an ordinary address"); ext.stop();
  settle(); trx_drain(); trx_n = 0; clr_ev();
  ttx[0] = 32'h25A; ttx[1] = 32'h0A5;
  fork
    begin ext.start(); xw(8'h19, 0, "address R"); xr(0, 8'h5A, "DATA instead of a PEC"); xr(1, 8'hA5, "next byte"); ext.stop(); end
    serve_tx(2, "TTXDATA.PEC without SMBus");
  join
endtask

// 4.15.3, 4.16.2, 6.19, 6.21 with the PEC of crc8()
logic [7:0] pc;
function automatic logic [7:0] pec(input logic [7:0] d); /*verilator no_inline_task*/  pc = crc8(pc, d); return d; endfunction

task automatic t_smb_proto(); /*verilator no_inline_task*/
  logic [7:0] p1;
  int n;
  if (!SMBUS_EN) begin t_no_smbus(); return; end
  // ---- every write protocol of 6.19: Send Byte, Write Byte, Word, 32, 64 ----
  pec_ctrl_init(SC_BLK_MAX | SC_SMBUS);
  for (int k = 0; k < 5; k++) begin
    n = k == 0 ? 0 : 1 << (k - 1);
    pc = 0; ex_s(); ex_a(pec(8'hB4)); ex_a(pec(8'h30 + 8'(k)));
    cmd(32'h1B4); cmd(32'h030 + k);
    for (int i = 0; i < n; i++) begin cmd(32'h0C0 + i); ex_a(pec(8'hC0 + 8'(i))); end
    ex_a(pc); ex_p();
    cmd(32'h2200);
    wait_cmpl(200, 0, $sformatf("SMBus write of %0d data bytes", n));
    check_bus($sformatf("SMBus write of %0d data bytes", n));
    clr_ev();
  end
  // ---- Receive Byte, Read Byte, Word, 32, 64 with CNT and PEC ----
  // CRX is read after the STOP, so the data and the PEC must fit: with CRX full the controller holds SCL (4.4.1)
  for (int k = 0; k < (FIFO_DEPTH >= 16 ? 5 : FIFO_DEPTH >= 8 ? 4 : 3); k++) begin
    n = k == 0 ? 1 : 1 << (k - 1);
    pc = 0; tgt.tx_idx = 0;
    ex_s();
    if (k > 0) begin
      ex_a(pec(8'hB4)); ex_a(pec(8'h40)); ex_sr();
      cmd(32'h1B4); cmd(32'h040);
    end
    ex_a(pec(8'hB5)); cmd(32'h1B5); cmd(32'h6E00 + n);
    for (int i = 0; i < n; i++) begin tgt.tx_mem[i] = 8'h71 + 8'(i * 5); ex_a(pec(tgt.tx_mem[i])); end
    tgt.tx_mem[n] = pc; ex_n_(pc); ex_p();
    wait_cmpl(200, 0, $sformatf("SMBus read of %0d data bytes", n));
    check_bus($sformatf("SMBus read of %0d data bytes", n));
    crx_collect(n + 1, 5, "SMBus read");
    check_eq("CRX PEC entry", crx[n], 32'h300 | tgt.tx_mem[n]);
    clr_ev();
  end
  // ---- Process Call, Block Process Call ----
  tgt.tx_idx = 0; tgt.tx_mem[0] = 8'h9A; tgt.tx_mem[1] = 8'hBC; pc = 0;
  ex_s(); ex_a(pec(8'hB4)); ex_a(pec(8'h51)); ex_a(pec(8'h01)); ex_a(pec(8'h02)); ex_sr(); ex_a(pec(8'hB5));
  ex_a(pec(8'h9A)); ex_a(pec(8'hBC)); ex_n_(pc); ex_p(); tgt.tx_mem[2] = pc;
  cmd(32'h1B4); cmd(32'h051); cmd(32'h001); cmd(32'h002); cmd(32'h1B5); cmd(32'h6E02);
  wait_cmpl(200, 0, "Process Call"); check_bus("Process Call"); crx_collect(3, 5, "Process Call"); clr_ev();
  tgt.tx_idx = 0; tgt.tx_mem[0] = 8'h02; tgt.tx_mem[1] = 8'hDE; tgt.tx_mem[2] = 8'hAD; pc = 0;
  ex_s(); ex_a(pec(8'hB4)); ex_a(pec(8'h52)); ex_a(pec(8'h02)); ex_a(pec(8'h0A)); ex_a(pec(8'h0B)); ex_sr();
  ex_a(pec(8'hB5)); ex_a(pec(8'h02)); ex_a(pec(8'hDE)); ex_a(pec(8'hAD)); ex_n_(pc); ex_p(); tgt.tx_mem[3] = pc;
  cmd(32'h1B4); cmd(32'h052); cmd(32'h8002); cmd(32'h00A); cmd(32'h00B); cmd(32'h1B5); cmd(32'hAE00);
  wait_cmpl(250, 0, "Block Process Call"); check_bus("Block Process Call");
  crx_collect(4, 5, "Block Process Call");
  rd_eq(A_CXFER, 32'h0002_0003, "CXFER of a Block Process Call"); clr_ev();
  // ---- block with N = 0: with PEC, and without PEC where N is the last byte ----
  pc = 0; ex_s(); ex_a(pec(8'hB4)); ex_a(pec(8'h53)); ex_a(pec(8'h00)); ex_a(pc); ex_p();
  cmd(32'h1B4); cmd(32'h053); cmd(32'hA200);
  wait_cmpl(100, 0, "Block Write, N = 0"); check_bus("Block Write, N = 0"); clr_ev();
  tgt.tx_idx = 0; tgt.tx_mem[0] = 8'h00; pc = 0;
  ex_s(); ex_a(pec(8'hB4)); ex_a(pec(8'h54)); ex_sr(); ex_a(pec(8'hB5)); ex_a(pec(8'h00)); ex_n_(pc); ex_p();
  tgt.tx_mem[1] = pc;
  cmd(32'h1B4); cmd(32'h054); cmd(32'h1B5); cmd(32'hAE00);
  wait_cmpl(100, 0, "Block Read, N = 0, PEC"); check_bus("Block Read, N = 0, PEC");
  crx_collect(2, 5, "Block Read, N = 0"); clr_ev();
  tgt.tx_idx = 0;
  ex_s(); ex_a(8'hB4); ex_a(8'h54); ex_sr(); ex_a(8'hB5); ex_n_(8'h00); ex_p();
  cmd(32'h1B4); cmd(32'h054); cmd(32'h1B5); cmd(32'h8E00);
  wait_cmpl(100, 0, "Block Read, N = 0, no PEC"); check_bus("Block Read, N = 0, no PEC");
  crx_collect(1, 5, "Block Read, N = 0, no PEC");
  check_eq("the byte count is the last byte", crx[0], 32'h100); clr_ev();
  // ---- Host Notify ----
  tgt.addr = 7'h08;
  cmd(32'h110); cmd(32'h0B4); cmd(32'h011); cmd(32'h222);
  wait_cmpl(100, 0, "Host Notify");
  ex_s(); ex_a(8'h10); ex_a(8'hB4); ex_a(8'h11); ex_a(8'h22); ex_p(); check_bus("Host Notify");
  // ---- Zone Read: address 0x28 + R after an Sr, ZONE_PEC = 0 and 1 (4.16.2) ----
  for (int z = 0; z < 2; z++) begin
    pec_ctrl_init(SC_BLK_MAX | SC_SMBUS | (z != 0 ? SC_ZONE_PEC : 0));
    tgt.addr = 7'h28; tgt.tx_mem[0] = 8'h5E;
    pc = 0; void'(pec(8'h50)); void'(pec(8'h07));
    if (z != 0) pc = 0;
    void'(pec(8'h51)); void'(pec(8'h5E));
    tgt.tx_mem[1] = pc; p1 = pc;
    cmd(32'h150); cmd(32'h007); cmd(32'h151); cmd(32'h400); cmd(32'h2E00);
    wait_cmpl(120, 0, $sformatf("Zone Read, ZONE_PEC = %0d", z));
    ex_s(); ex_a(8'h50); ex_a(8'h07); ex_sr(); ex_a(8'h51); ex_a(8'h5E); ex_n_(p1); ex_p();
    check_bus($sformatf("Zone Read, ZONE_PEC = %0d", z));
  end
  // ---- the reference value of 4.16.1 ----
  pc = 0;
  for (int i = 1; i < 10; i++) void'(pec(8'h30 + 8'(i)));
  check(pc == 8'hF4, "CRC-8 check value of 123456789");
endtask

// 4.23: fixed and discoverable devices, directed commands, PTA, default address, forbidden ones
task automatic arp_short(input logic [7:0] c, input bit nack_c, input logic [31:0] exp_stat, input string msg); /*verilator no_inline_task*/
  logic [7:0] p;
  p = crc8(crc8(0, 8'hC2), c);
  ext.start(); xw(8'hC2, 0, {msg, ": ARP address"}); xw(c, nack_c, {msg, ": command"});
  if (!nack_c) xw(p, 0, {msg, ": PEC"});
  ext.stop(); settle();
  rd_bits(A_ARP_STAT, 32'h1F03, exp_stat, {msg, ": ARP_STAT"});
  wr(A_ARP_STAT, AS_EV); clr_ev();
endtask

task automatic arp_udid(input logic [7:0] c, input logic [7:0] exp_addr, input string msg); /*verilator no_inline_task*/
  logic [7:0] p;
  p = crc8(crc8(crc8(crc8(0, 8'hC2), c), 8'hC3), 8'h11);
  ext.start(); xw(8'hC2, 0, msg); xw(c, 0, {msg, ": command"}); ext.restart(); xw(8'hC3, 0, {msg, ": read"});
  xr(0, 8'h11, {msg, ": byte count"});
  for (int i = 15; i >= 0; i--) begin xr(0, UDID_RST[8*i +: 8], {msg, ": UDID"}); p = crc8(p, UDID_RST[8*i +: 8]); end
  xr(0, exp_addr, {msg, ": address byte"}); p = crc8(p, exp_addr);
  xr(1, p, {msg, ": PEC"}); ext.stop(); settle();
  rd_bits(A_ARP_STAT, AS_EV, AS_UDID, {msg, ": ARP_STAT.UDID"});
  wr(A_ARP_STAT, AS_EV); clr_ev();
endtask

task automatic arp_assign(input logic [7:0] a, input bit rej, input string msg); /*verilator no_inline_task*/
  logic [7:0] p;
  p = crc8(crc8(crc8(0, 8'hC2), 8'h04), 8'h11);
  ext.start(); xw(8'hC2, 0, msg); xw(8'h04, 0, {msg, ": command"}); xw(8'h11, 0, {msg, ": byte count"});
  for (int i = 15; i >= 0; i--) begin xw(UDID_RST[8*i +: 8], 0, {msg, ": UDID"}); p = crc8(p, UDID_RST[8*i +: 8]); end
  xw(a, rej, {msg, ": address byte"});
  if (!rej) xw(crc8(p, a), 0, {msg, ": PEC"});
  ext.stop(); settle();
  rd_bits(A_ARP_STAT, AS_ASGN | AS_REJ, rej ? AS_REJ : AS_ASGN, {msg, ": ARP_STAT"});
endtask

task automatic arp_init(input logic [31:0] ctrl); /*verilator no_inline_task*/
  ip_init();
  wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS);
  wr(A_TADDR, 32'h0000_00BA);                     // 0x3A
  wr(A_ARP_CTRL, ctrl);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
endtask

task automatic t_arp_modes(); /*verilator no_inline_task*/
  logic [7:0] bad [0:6];
  if (!ARP_EN) begin skipped = 1; return; end
  // ---- MODE 0: 0x61 is not decoded ----
  arp_init(0);
  ext.start(); xw(8'hC2, 1, "MODE = 0"); ext.stop();
  // ---- MODE 1: only the directed Get UDID ----
  arp_init(32'h1);
  ext.start(); xw(8'hC2, 0, "ARP address"); xw(8'h01, 1, "MODE = 1: Prepare is NACKed"); ext.stop(); settle();
  rd_bits(A_ARP_STAT, AS_PREP | AS_AV, AS_AV, "MODE = 1: Prepare is not executed");
  wr(A_ARP_STAT, AS_EV); clr_ev();
  arp_udid(8'h75, 8'h75, "MODE = 1, directed Get UDID");
  // ---- MODE 2: discoverable, keeps its address ----
  arp_init(32'h2);
  arp_short(8'h01, 0, AS_PREP | AS_AV, "MODE = 2, Prepare");
  arp_udid(8'h03, 8'h75, "MODE = 2, general Get UDID");
  arp_assign(8'h56, 0, "MODE = 2, Assign");
  rd_bits(A_ARP_STAT, AS_AR | AS_AV, AS_AR | AS_AV, "MODE = 2: AR is set");
  rd_bits(A_TADDR, 32'hFF, 32'hBA, "MODE = 2: the address is kept");
  wr(A_ARP_STAT, AS_EV);
  ext.start(); xw(8'hC2, 0, "ARP address"); xw(8'h03, 1, "general Get UDID with AR = 1"); ext.stop(); settle();
  wr(A_ARP_STAT, AS_EV); clr_ev();
  arp_short(8'h74, 0, AS_RST | AS_AV, "MODE = 2, directed Reset");
  // ---- MODE 3: default address, PTA ----
  arp_init(32'h3 | 32'h8 | (32'h44 << 8));
  arp_assign(8'h56, 0, "MODE = 3, Assign 0x2B"); wr(A_ARP_STAT, AS_EV);
  rd_bits(A_TADDR, 32'hFF, 32'hAB, "MODE = 3: new address");
  arp_short(8'h56, 0, AS_RST | AS_AV, "MODE = 3, directed Reset, DEF_EN = 1");
  rd_bits(A_TADDR, 32'hFF, 32'hC4, "back to the default address");
  arp_init(32'h3 | 32'h4);
  arp_assign(8'h57, 0, "MODE = 3, PTA = 1, bit 0 of the address byte ignored"); wr(A_ARP_STAT, AS_EV);
  arp_short(8'h02, 0, AS_RST | AS_AV, "PTA = 1, general Reset");
  rd_bits(A_TADDR, 32'hFF, 32'hAB, "PTA = 1: the address survives a Reset device");
  // ---- forbidden addresses ----
  bad = '{8'h00, 8'h0E, 8'hF0, 8'hFE, 8'h18, 8'hC2, 8'h06};
  foreach (bad[i]) begin
    arp_init(32'h3);
    arp_assign(bad[i], 1, $sformatf("forbidden address 0x%02h", bad[i][7:1]));
    rd_bits(A_TADDR, 32'hFF, 32'hBA, "a refused Assign changes nothing");
  end
endtask

// 4.13.5, R15, R27, R41; R20: PCLK with other frequencies and stopped
task automatic order_run(input string msg); /*verilator no_inline_task*/
  logic [31:0] s, i, c;
  int idle;
  real t0;
  for (int k = 0; k < 4; k++) begin
    tgt.nack_idx = (k == 3) ? 0 : -1;
    clr_ev(); wr(A_CSTAT, C_ALL);
    if (k == 2) begin cmd(32'h1A1); cmd(32'hE00); end
    else        begin cmd(32'h1A0); cmd(32'h255); end
    idle = 0; t0 = $realtime;
    while (idle < 2 && $realtime - t0 < lim_ns(200)) begin
      rd(A_STATUS, s);
      if ((s & (ST_CMD_EMPTY | ST_CTRL_WAIT | ST_CTRL_ACT)) === ST_CMD_EMPTY) idle++; else idle = 0;
    end
    rd(A_INTR_STAT, i); rd(A_CSTAT, c); rd(A_STATUS, s);
    check((i & I_CMPL) !== 0, {msg, ": R27, R41: CMPL is set before the controller looks idle"});
    check(c === (k == 3 ? C_NACK_DATA : 0), {msg, ": R27: the cause is in CSTAT"});
    if (k == 2) begin
      check((s & ST_CRX_EMPTY) === 0, {msg, ": R15: the CRX entry is visible with the event"});
      crx_collect(1, 5, msg);
    end
  end
  tgt.nack_idx = -1;
endtask

task automatic t_clocks(); /*verilator no_inline_task*/
  real p [0:5];
  if (!ASYNC_CLK) begin
    ip_init(); tgt.en = 1; ip_enable(CTRL_EN | CTRL_CTRL_EN);
    order_run("one clock");
    return;
  end
  p = '{2.5, 5.0, 10.0, 20.0, 80.0, 200.0};       // 1:4 ... 20:1
  foreach (p[i]) begin
    ip_init();
    tgt.en = 1; tgt.tx_mem[0] = 8'h6D;
    tp = p[i];
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    mon.reset_timing();
    order_run($sformatf("PCLK period %0.1f ns", p[i]));
    if (i == 1) begin                             // the commands are in the FIFO before the first STALL
      check_rng("R20: tHIGH", mon.high_min, mon.high_max, (lat(spk(fsp)) + scl_high(fsp) - 1) * TI, (lat(spk(fsp)) + scl_high(fsp)) * TI);
    end
  end
  // ---- PCLK stopped and changed in the middle of a queued transfer ----
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  mon.reset_timing();
  cmd(32'h1A0); cmd(32'h013); cmd(32'h224);
  wait_falls(4, 20, "transfer running");
  @(negedge PCLK) pclk_run = 0;
  #(12.0 * bit_ns()) tp = 23.0; pclk_run = 1;
  wait_falls(20, 40, "transfer still running");
  tp = 3.0;
  wait_cmpl(60, 0, "PCLK stopped in a transfer");
  ex_s(); ex_a(8'hA0); ex_a(8'h13); ex_a(8'h24); ex_p();
  check_bus("PCLK stopped in a transfer");
  check_rng("R20: tLOW",  mon.low_min,  mon.low_max,  (lat(spk(fsp)) + scl_low(fsp) - 1) * TI,  (lat(spk(fsp)) + scl_low(fsp)) * TI);
  check_rng("R20: tHIGH", mon.high_min, mon.high_max, (lat(spk(fsp)) + scl_high(fsp) - 1) * TI, (lat(spk(fsp)) + scl_high(fsp)) * TI);
endtask

// 4.9.2, 4.24, R8, R26
task automatic t_dma_sweep(); /*verilator no_inline_task*/
  int n;
  if (no_dma_ch(1)) return;
  // ---- SEL = TRX, PFC = 1, every BLK, frames of 1 to more than one FIFO of bytes ----
  for (int blk = 0; blk < TFIFO_DEPTH; blk += (TFIFO_DEPTH > 8 ? 3 : 1)) begin
    tgt_init(TC_TTX_ACLR);
    ip_enable(CTRL_EN | CTRL_TGT_EN);
    for (int f = 0; f < 3; f++) begin
      n = f == 0 ? 1 : f == 1 ? 2 * blk + 1 : TFIFO_DEPTH + 3;
      dma_start(0, DC_TRX | DC_PFC, blk);
      fork
        begin
          ext.start(); xw(8'h74, 0, "address");
          for (int i = 0; i < n; i++) xw(8'(i * 7 + f), 0, "data");
          ext.stop();
        end
        dmac_run(0, DC_TRX, 0, blk, 1, 0, 400 + 25 * TFIFO_DEPTH, $sformatf("R26: BLK = %0d, %0d bytes", blk, n));
      join
      trx_n = dcnt[0];
      for (int i = 0; i < trx_n; i++) trx[i] = dmem[0][i];
      et_add(TG_START | 32'h74); for (int i = 0; i < n; i++) et_add(32'({24'h0, 8'(i * 7 + f)})); et_add(TG_END);
      check_trx($sformatf("frame of %0d bytes by DMA, BLK = %0d", n, blk));
      check(ext.last_stretch < 100_000, "R26: the target does not stretch for long");
      dma_finished(0, DC_TRX | DC_PFC, "SEL = TRX");
    end
  end
  // ---- R8: a pending request survives a flush and SWRST ----
  ip_init();
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  wr(A_DMA_CTRL, DC_CMD | DC_EN);
  poll(A_DMA_STAT, DS_REQ, DS_REQ, 1, "request for an empty CMD FIFO");
  wr(A_CTRL, CTRL_SWRST); poll(A_CTRL, CTRL_SWRST, 0, 5, "SWRST finished");
  check(dma_req[0] === 1'b1, "R8: the request is kept by SWRST");
  wr(A_DMA_CTRL, DC_CLR);
  poll(A_DMA_STAT, DS_REQ | DS_BUSY, 0, 1, "request withdrawn by CLR");
  if (DMA_CH < 2) return;
  // ---- 4.24: the new SEL decides, not the old one; BUSY counts like EN ----
  ip_init();
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  wr(A_DMA_CTRL, DC_CMD | DC_EN);
  poll(A_DMA_STAT, DS_REQ, DS_REQ, 1, "channel 0 serves CMD");
  wr(A_DMA1_CTRL, DC_CMD | DC_EN);
  rd_bits(A_DMA1_CTRL, DC_EN, 0, "same SEL: EN of channel 1 ignored");
  wr(A_DMA1_CTRL, DC_CRX | DC_PFC | DC_EN);
  rd_eq(A_DMA1_CTRL, DC_CRX | DC_PFC | DC_EN, "0x13 enables channel 1 although its old SEL was equal");
  wr(A_DMA1_CTRL, 0); wr(A_DMA1_CTRL, 0);
  wr(A_DMA_CTRL, 0);                              // EN = 0, the request is still pending
  rd_bits(A_DMA_STAT, DS_BUSY, DS_BUSY, "channel 0 still busy");
  wr(A_DMA1_CTRL, DC_CMD | DC_PFC | DC_EN);
  rd_eq(A_DMA1_CTRL, DC_CMD | DC_PFC, "BUSY of channel 0: only EN is ignored");
  wr(A_DMA_CTRL, DC_CLR);
  poll(A_DMA_STAT, DS_BUSY, 0, 1, "channel 0 idle");
  wr(A_DMA1_CTRL, DC_CMD | DC_EN);
  rd_bits(A_DMA1_CTRL, DC_EN, DC_EN, "channel 1 may serve CMD now");
  poll(A_DMA1_STAT, DS_REQ, DS_REQ, 1, "request of channel 1");
  wr(A_DMA1_CTRL, DC_CLR);
endtask

// 3.7, 4.13.6, 4.13.7, 5.2.1, R24
task automatic t_flush_swrst(); /*verilator no_inline_task*/
  logic [31:0] d;
  logic e;
  int   w;
  for (int k = 0; k < 4; k++) begin               // {CG_DIS, EN}
    ip_init();
    tgt.en = 1; tgt.tx_mem[0] = 8'h12; tgt.tx_mem[1] = 8'h34;
    wr(A_CLKGATE, k >> 1);
    if (SMBUS_EN) begin wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS); wr(A_SMB_ALERT, 1); end
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    cmd(32'h1A1); cmd(32'h400); cmd(32'hE00);
    wait_cmpl(60, 0, "read before the reset");
    wr(A_TTXDATA, 32'h77);
    if (!k[0]) begin wr(A_CTRL, 0); cfg_sync(); end
    if (DMA_CH > 0) wr(A_DMA_STAT, 32'hFFFF_FFFF);
    wr(A_CTRL, CTRL_SWRST);
    apb.access(1'b0, A_CRXDATA, 0, 0, d, e, w);
    check(e === 1'b1 && w == 0, "R24: CRXDATA during SWRST: PSLVERR, no wait state");
    apb.access(1'b0, A_TRXDATA, 0, 0, d, e, w);
    check(e === 1'b1 && w == 0, "R24: TRXDATA during SWRST: PSLVERR, no wait state");
    poll(A_CTRL, CTRL_SWRST, 0, 5, "SWRST returns to 0");
    rd_eq(A_FIFO_STAT, 0, "all FIFOs empty after SWRST");
    rd_eq(A_CXFER, 0, "CXFER after SWRST");
    rd_eq(A_CLKGATE, k >> 1, "CLKGATE retained");
    if (SMBUS_EN) begin
      rd_eq(A_SMB_ALERT, 0, "SMB_ALERT.REQ after SWRST");
      rd_eq(A_PEC_STAT, 0, "PEC_STAT after SWRST");
      rd_bits(A_ARP_STAT, AS_AR | AS_EV, 0, "ARP_STAT after SWRST");
    end
    if (DMA_CH > 0) rd_eq(A_DMA_STAT, 0, "DMA_STAT after SWRST");
  end
  // ---- CRX flush: a read right behind the command gets PSLVERR, no old data ----
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A1); cmd(32'h400); cmd(32'h400); cmd(32'hE00);
  wait_cmpl(80, 0, "read before the flush");
  ctrl_cmd(CTRL_CRX_FL);
  apb.access(1'b0, A_CRXDATA, 0, 0, d, e, w);
  check(e === 1'b1 && w == 0, "R24: CRXDATA during CRX_FLUSH: PSLVERR, no wait state");
  cfg_sync();
  rd_bits(A_FIFO_STAT, 32'h3F00, 0, "CRX empty after the flush");
  // ---- writes refused while I2C_CLK is stopped leave no trace ----
  if (!ASYNC_CLK) return;
  tgt_init(0); tgt.en = 1;
  wr(A_CLKMON, 32'h0001_0010);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  @(negedge I2C_CLK) i2c_clk_run = 0;
  wait_ev(I_CLK_LOST, 10, "CLK_LOST");
  wr_x(A_CMD,     32'h1A0, 4'hF, 1'b1);
  wr_x(A_CMD,     32'h255, 4'hF, 1'b1);
  wr_x(A_TTXDATA, 32'h099, 4'hF, 1'b1);
  wr_x(A_TADDR,   32'h000, 4'hF, 1'b1);
  wr_x(A_TCFG,    32'h001, 4'hF, 1'b1);
  wr_x(A_CTRL,    32'h000, 4'hF, 1'b1);
  i2c_clk_run = 1;
  poll(A_CLKMON, 32'h0200_0000, 0, 10, "STALL returns to 0");
  quiet();
  rd_eq(A_FIFO_STAT, 0, "refused writes: FIFOs unchanged");
  rd_eq(A_TADDR, 32'hBA, "refused write: TADDR unchanged");
  rd_eq(A_TCFG, 0, "refused write: TCFG unchanged");
  rd_eq(A_CTRL, cfg, "refused write: CTRL unchanged");
  check(mon.n_start == 0, "refused writes: no transfer on the bus");
endtask

// 3.10, 10.2: in the RTL the four DFT pins are connected to no logic. A netlist with inserted DFT
// logic (+DFT_NETLIST, 10.6) forces the outputs that control pads to 0 in the test mode
bit dft_toggle = 0;
logic [31:0] dft_r;
always @(negedge I2C_CLK) if (dft_toggle) begin
  dft_clk = ~dft_clk;
  dft_r = rnd(32);
  if (dft_r[4:3] == 2'd0) {dft_rst_n, dft_scan_en_i, dft_test_en_i} = dft_r[2:0];
end

task automatic t_dft(); /*verilator no_inline_task*/
  real l;
  if ($test$plusargs("DFT_NETLIST") != 0) begin
    ip_init();
    tgt.en = 1;
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    cmd(32'h1A0); cmd(32'h000);                   // then the controller holds SCL
    wait_ev(I_CMD_STALL, 60, "the controller holds SCL");
    check(scl_oe_o === 1'b1, "SCL pulled low by the IP");
    dft_test_en_i = 1; #1;
    check({scl_oe_o, sda_oe_o, scl_cs_en_o, ufm_pp_en_o, smbalert_oe_o} === 5'b0,
          "pad outputs are 0 with dft_test_en_i = 1");
    for (int i = 0; i < 20; i++) begin
      dft_scan_en_i = 1'(rnd(2));
      #37 check({scl_oe_o, sda_oe_o, scl_cs_en_o, ufm_pp_en_o, smbalert_oe_o} === 5'b0, "pad outputs stay 0");
    end
    return;
  end
  // ---- RTL: the pins change all the time, both roles work and the waveform is the same ----
  ip_init();
  dft_toggle = 1;
  tgt.en = 1; tgt.tx_mem[0] = 8'h2C;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  mon.reset_timing();
  cmd(32'h1A0); cmd(32'h05A); cmd(32'h1A1); cmd(32'hE00);
  wait_cmpl(80, 0, "controller while the DFT pins change");
  ex_s(); ex_a(8'hA0); ex_a(8'h5A); ex_sr(); ex_a(8'hA1); ex_n_(8'h2C); ex_p();
  check_bus("controller while the DFT pins change");
  crx_collect(1, 5, "controller while the DFT pins change");
  check_eq("CRX while the DFT pins change", crx[0], 32'h12C);
  l = lat(spk(fsp));
  check_rng("tLOW while the DFT pins change",  mon.low_min,  mon.low_max,  (l + scl_low(fsp) - 1) * TI,  (l + scl_low(fsp)) * TI);
  check_rng("tHIGH while the DFT pins change", mon.high_min, mon.high_max, (l + scl_high(fsp) - 1) * TI, (l + scl_high(fsp)) * TI);
  dft_toggle = 0;
  tgt_init(TC_TTX_ACLR);
  dft_toggle = 1;
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ttx[0] = 8'h71;
  fork
    begin
      ext.start();   xw(8'h74, 0, "address W"); xw(8'h3E, 0, "data");
      ext.restart(); xw(8'h75, 0, "address R"); xr(1, 8'h71, "read data"); ext.stop();
    end
    serve_tx(1, "target while the DFT pins change");
  join
  settle();
  trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h3E); et_add(TG_RSTART | 32'h75); et_add(TG_END);
  check_trx("target while the DFT pins change");
  rd_eq(A_TADDR, 32'hBA, "registers unchanged by the DFT pins");
  // ---- no output reacts to a steady test mode either ----
  dft_toggle = 0;
  @(posedge I2C_CLK) #1;
  dft_rst_n = 0; dft_test_en_i = 1; dft_scan_en_i = 1;
  ext.start(); xw(8'h74, 0, "address, dft_rst_n = 0 and dft_test_en_i = 1"); ext.stop();
  dft_rst_n = 1; dft_test_en_i = 0; dft_scan_en_i = 0;
endtask
