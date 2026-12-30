//------------------------------------------------------------------------------
// Tests 66-71: rules that specification 3.5 adds or defines more exactly
//------------------------------------------------------------------------------

// 4.4.5 (E3), 4.4.9, 4.20.2: the target has ACKed the read address and already drives bit 7 of the
// first byte. The controller must read one dummy byte with NACK before the STOP
task automatic t_rd_addr_abort(); /*verilator no_inline_task*/
  string nm;
  logic [7:0]  b;
  logic [31:0] cause;
  for (int msb = 0; msb < 2; msb++) for (int k = 0; k < 7; k++) begin
    b  = msb != 0 ? 8'hA5 : 8'h25;                // MSB = 0: a STOP is impossible without the dummy byte
    nm = k == 0 ? "START command" : k == 1 ? "Sr with a read address" : k == 2 ? "ABORT, CMD empty" :
         k == 3 ? "CTRL_EN = 0, CMD empty" : k == 4 ? "SCL_TOUT, CMD empty" :
         k == 5 ? "ABORT in the address byte" : "CTRL_EN = 0 in the address byte";
    nm = $sformatf("read address, first byte 0x%02h, %s", b, nm);
    cause = k < 2 ? C_CMD_ERR : k == 4 ? C_SCL_TOUT : C_USER_ABORT;
    ip_init();
    tgt.en = 1; tgt.tx_mem[0] = b; tgt.tx_mem[1] = 8'h00;
    if (k == 4) begin
      wr(A_TIMEOUT, 32'h8000_0000 | 32'd200);
      wr(A_RECOV, 32'h36EF_0000 | RV_TOUT_STOP);
    end
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    cmd(32'h1A1);
    case (k)
      0:       begin cmd(32'h1A0); cmd(32'h255); end
      1:       begin cmd(32'h1A1); cmd(32'hE00); end
      2, 3, 4: wait_ev(I_CMD_STALL, 40, {nm, ": the controller waits for a command"});
      default: wait_falls(4, 40, {nm, ": address byte"});
    endcase
    if (k == 2 || k == 5) ctrl_cmd(CTRL_ABORT);
    if (k == 3 || k == 6) wr(A_CTRL, CTRL_EN);
    wait_cmpl(40, cause, nm);
    rd_bits(A_INTR_STAT, I_CMD_ERR | I_SCL_TOUT | I_ARB_LOST | I_BUS_ERR | I_NACK,
            k < 2 ? I_CMD_ERR : k == 4 ? I_SCL_TOUT : 0, {nm, ": events"});
    ex_s(); ex_a(8'hA1); ex_n_(b); ex_p();
    check_bus({nm, ": one dummy byte with NACK"});
    rd_bits(A_CXFER, 32'hFFFF, 0, {nm, ": the dummy byte is not counted"});
    rd_eq(A_FIFO_STAT, 0, {nm, ": CMD flushed, CRX empty"});
    poll(A_STATUS, ST_BUS_BUSY, 0, 5, {nm, ": bus free"});
    check(scl === 1'b1 && sda === 1'b1, {nm, ": both lines high"});
    quiet();
    check(mon.n_ev == 0, {nm, ": no further activity"});
    // the next transfer is not disturbed
    wr(A_CSTAT, C_ALL); clr_ev();
    wr(A_CTRL, CTRL_EN | CTRL_CTRL_EN); cfg_sync();
    cmd(32'h1A0); cmd(32'h25A);
    wait_cmpl(40, 0, {nm, ": next transfer"});
    ex_s(); ex_a(8'hA0); ex_a(8'h5A); ex_p(); check_bus({nm, ": next transfer"});
  end
  // ---- the read address is NACKed and NAKOK = 1: the target sends nothing, an Sr is legal ----
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A3 | K_NAKOK); cmd(32'h1A0); cmd(32'h211);
  wait_cmpl(60, 0, "NACKed read address with NAKOK = 1, then START");
  rd_bits(A_INTR_STAT, I_CMD_ERR | I_NACK, 0, "NACKed read address with NAKOK = 1: no error");
  ex_s(); ex_n_(8'hA3); ex_sr(); ex_a(8'hA0); ex_a(8'h11); ex_p();
  check_bus("NACKed read address with NAKOK = 1, then START");
endtask

// Another device pulls SDA low in the data bit that begins at SCL fall k after bus event n
task automatic pull_bit(input int n, input int k, input string msg); /*verilator no_inline_task*/
  wait_bus(n, k, 60, {msg, ": bit to be pulled low"});
  #(t_sda()) hold_sda = 1;
  wait_bus(n, 1, 10, {msg, ": end of the bit"});
  #50 hold_sda = 0;
endtask

task automatic ttx_lvl(input int n, input string msg); /*verilator no_inline_task*/
  rd_bits(A_FIFO_STAT, 32'h003F_0000, n << 16, {msg, ": entries in TTX"});
endtask

// 4.5.5, 4.18, 4.20.1
task automatic t_ttx_flush(); /*verilator no_inline_task*/
  string nm;
  for (int aclr = 0; aclr < 2; aclr++) begin
    nm = $sformatf("TTX_ACLR = %0d", aclr);
    // ---- arbitration lost while sending from TTX, in the second byte ----
    tgt_init(aclr != 0 ? TC_TTX_ACLR : 0);
    ip_enable(CTRL_EN | CTRL_TGT_EN);
    ttx[0] = 8'hC3; ttx[1] = 8'hE0; ttx[2] = 8'h99;
    fork
      begin
        ext.start(); xw(8'h75, 0, "address R"); xr(0, 8'hC3, "byte before the loss");
        xr(0, 8'hDF, "byte with the lost bit"); xr(1, 8'hFF, "released after the loss"); ext.stop();
      end
      begin serve_tx(3, {nm, ", arbitration"}); pull_bit(3, 3, {nm, ", arbitration"}); end
    join
    settle();
    rd_bits(A_INTR_STAT, I_TARB_LOST | I_TSTOP, I_TARB_LOST | I_TSTOP, {nm, ": arbitration lost"});
    ttx_lvl(0, {nm, ": TARB_LOST flushes the rest of the answer"});
    rd_bits(A_TXFER, 32'hFFFF, 1, {nm, ": TXFER after TARB_LOST"});
    trx_drain(); trx_n = 0; clr_ev();
    // the next answer starts with new data
    ttx[0] = 8'h5E;
    fork
      begin ext.start(); xw(8'h75, 0, "address R"); xr(1, 8'h5E, "read after TARB_LOST"); ext.stop(); end
      serve_tx(1, {nm, ", read after TARB_LOST"});
    join
    // ---- Device ID: TARB_LOST, TTX kept ----
    tgt_init(TC_DEVID | (aclr != 0 ? TC_TTX_ACLR : 0));
    ip_enable(CTRL_EN | CTRL_TGT_EN);
    wr(A_TTXDATA, 32'h0A1); wr(A_TTXDATA, 32'h0A2); cfg_sync();
    mon.clear();
    fork
      begin
        ext.start(); xw(8'hF8, 0, "Device ID address"); xw(8'h74, 0, "own address");
        ext.restart(); xw(8'hF9, 0, "Device ID read"); xr(1, 8'h3F, "0x5A with bit 6 pulled low"); ext.stop();
      end
      pull_bit(5, 2, {nm, ", Device ID"});
    join
    settle();
    rd_bits(A_INTR_STAT, I_TARB_LOST | I_TADDR | I_TSTOP, I_TARB_LOST, {nm, ": arbitration lost in the Device ID"});
    ttx_lvl(2, {nm, ": the Device ID never flushes TTX"});
    if (SMBUS_EN) begin
      // ---- target holds SCL and waits for TTX data: TEXT_TOUT ends the answer ----
      tgt_init(aclr != 0 ? TC_TTX_ACLR : 0);
      wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS | SC_TEXT_EN);
      wr(A_SMB_TLOW, 32'h0DBB_0001);              // 2.56 us
      ip_enable(CTRL_EN | CTRL_TGT_EN);
      ttx[0] = 8'hC3;
      fork
        begin
          ext.start(); xw(8'h75, 0, "address R"); xr(0, 8'hC3, "byte before TEXT_TOUT");
          xr(1, 8'hFF, "released after TEXT_TOUT"); ext.stop();
        end
        serve_tx(1, {nm, ", TEXT_TOUT"});
      join
      settle();
      rd_bits(A_INTR_STAT, I_TEXT_TOUT | I_TSTOP, I_TEXT_TOUT | I_TSTOP, {nm, ": TEXT_TOUT in an answer"});
      ttx_lvl(0, {nm, ": TTX empty after TEXT_TOUT in an answer"});
      rd_bits(A_TXFER, 32'hFFFF, 1, {nm, ": TXFER after TEXT_TOUT"});
      trx_drain(); trx_n = 0; clr_ev();
      // ---- target receives and holds SCL because TRX is full: TTX is kept ----
      wr(A_TTXDATA, 32'h0B1); wr(A_TTXDATA, 32'h0B2); cfg_sync();
      ext.start(); xw(8'h74, 0, "address W");
      for (int i = 0; i < TFIFO_DEPTH - 1; i++) xw(8'h20 + 8'(i), 0, "data");
      xw(8'hEE, 1, "data after TEXT_TOUT"); ext.stop();
      settle();
      rd_bits(A_INTR_STAT, I_TEXT_TOUT | I_TRX_OVF | I_TSTOP, I_TEXT_TOUT | I_TRX_OVF | I_TSTOP, {nm, ": TEXT_TOUT while receiving"});
      ttx_lvl(2, {nm, ": TEXT_TOUT while receiving keeps TTX"});
      trx_drain();
      et_add(TG_START | 32'h74); for (int i = 0; i < TFIFO_DEPTH - 2; i++) et_add(32'h20 + i);
      et_add(TG_END | 32'h80);                    // the byte that waited for space is lost (4.5.2, R44)
      check_trx({nm, ": frame cut by TEXT_TOUT, end entry with bit 7 = 1"});
      clr_ev();
      // ---- only the stretching of the IP counts, not SCL held by another device ----
      ext.start(); xw(8'h74, 0, "address W"); hold_scl = 1; #4000 hold_scl = 0; xw(8'h31, 0, "data"); ext.stop();
      settle();
      rd_bits(A_INTR_STAT, I_TEXT_TOUT, 0, {nm, ": SCL held by another device does not count"});
      trx_drain(); trx_n = 0;
      // ---- ARA: no TARB_LOST, TTX kept ----
      tgt_init(aclr != 0 ? TC_TTX_ACLR : 0);
      wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS | SC_ARA_EN);
      ip_enable(CTRL_EN | CTRL_TGT_EN);
      wr(A_TTXDATA, 32'h0C1); wr(A_TTXDATA, 32'h0C2);
      wr(A_SMB_ALERT, 1); cfg_sync(); mon.clear();
      fork
        begin ext.start(); xw(8'h19, 0, "ARA"); xr(1, 8'h3F, "0x74 with bit 6 pulled low"); ext.stop(); end
        pull_bit(2, 2, {nm, ", ARA"});
      join
      settle();
      rd_bits(A_INTR_STAT, I_TARB_LOST | I_ARA_DONE, 0, {nm, ": arbitration lost in the ARA"});
      ttx_lvl(2, {nm, ": the ARA never flushes TTX"});
    end
    if (ARP_EN) begin
      // ---- Get UDID: no TARB_LOST, TTX kept ----
      tgt_init(aclr != 0 ? TC_TTX_ACLR : 0);
      wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS);
      wr(A_ARP_CTRL, 32'h3);
      ip_enable(CTRL_EN | CTRL_TGT_EN);
      wr(A_TTXDATA, 32'h0D1); wr(A_TTXDATA, 32'h0D2); cfg_sync(); mon.clear();
      fork
        begin
          ext.start(); xw(8'hC2, 0, "ARP address"); xw(8'h03, 0, "Get UDID"); ext.restart(); xw(8'hC3, 0, "ARP read");
          xr(0, 8'h0F, "0x11 with bit 4 pulled low"); xr(1, 8'hFF, "released after the loss"); ext.stop();
        end
        pull_bit(5, 4, {nm, ", Get UDID"});
      join
      settle();
      rd_bits(A_INTR_STAT, I_TARB_LOST, 0, {nm, ": arbitration lost in Get UDID"});
      rd_bits(A_ARP_STAT, AS_UDID, 0, {nm, ": the UDID was not sent completely"});
      ttx_lvl(2, {nm, ": Get UDID never flushes TTX"});
    end
  end
  // ---- NOSTRETCH = 1: bytes 0xFF of the hardware are not counted ----
  tgt_init(TC_NOSTRETCH);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  wr(A_TTXDATA, 32'h05A); wr(A_TTXDATA, 32'h0C3); cfg_sync();
  ext.start(); xw(8'h75, 0, "address R"); xr(0, 8'h5A, "TTX byte 1"); xr(0, 8'hC3, "TTX byte 2");
  xr(0, 8'hFF, "TTX empty"); xr(1, 8'hFF, "TTX empty"); ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_TTX_UNF | I_TX_REQ | I_TTX_DONE, I_TTX_UNF | I_TTX_DONE, "TTX runs empty in a read with NOSTRETCH = 1");
  rd_bits(A_TXFER, 32'hFFFF, 2, "TXFER excludes the 0xFF bytes at the end");
  trx_drain(); trx_n = 0; clr_ev();
  wr(A_TTXDATA, 32'h05A); cfg_sync();
  fork
    begin
      ext.start(); xw(8'h75, 0, "address R"); xr(0, 8'h5A, "TTX byte 1"); xr(0, 8'hFF, "TTX empty");
      xr(1, 8'h96, "byte loaded late"); ext.stop();
    end
    begin wait_ev(I_TTX_UNF, 40, "TTX_UNF"); wr(A_TTXDATA, 32'h096); end
  join
  settle();
  rd_bits(A_TXFER, 32'hFFFF, 2, "TXFER excludes a 0xFF byte in the middle");
  trx_drain(); trx_n = 0; clr_ev();
  // ---- SDA low while a 0xFF byte of the hardware is sent: end of the transmission, no TARB_LOST ----
  wr(A_TTXDATA, 32'h13C); cfg_sync(); mon.clear();   // LAST = 1: 0xFF follows
  fork
    begin
      ext.start(); xw(8'h75, 0, "address R"); xr(0, 8'h3C, "last byte"); xr(0, 8'hDF, "0xFF after LAST with bit 5 pulled low");
      xr(1, 8'hFF, "released"); ext.stop();
    end
    pull_bit(3, 3, "0xFF after LAST");
  join
  settle();
  rd_bits(A_INTR_STAT, I_TARB_LOST | I_TTX_UNF | I_TSTOP, I_TSTOP, "SDA low in a 0xFF byte after LAST: no TARB_LOST");
  rd_bits(A_TXFER, 32'hFFFF, 1, "TXFER of an answer cut in the 0xFF bytes after LAST");
  trx_drain(); trx_n = 0; clr_ev();
  mon.clear();
  fork
    begin
      ext.start(); xw(8'h75, 0, "address R"); xr(0, 8'hDF, "0xFF with bit 5 pulled low");
      xr(1, 8'hFF, "released"); ext.stop();
    end
    pull_bit(2, 3, "0xFF inserted by the hardware");
  join
  settle();
  rd_bits(A_INTR_STAT, I_TARB_LOST | I_TSTOP, I_TSTOP, "SDA low in a 0xFF byte of the hardware: no TARB_LOST");
  rd_bits(A_TXFER, 32'hFFFF, 0, "TXFER of an answer without data");
  trx_drain();
  et_add(TG_START | 32'h75); et_add(TG_END);
  check_trx("SDA low in a 0xFF byte of the hardware");
endtask

// Select TADDR10 = 0x2A5 by a write with one data byte; the transaction stays open
task automatic a10_select(); /*verilator no_inline_task*/
  clr_ev();
  ext.start(); xw(8'hF4, 0, "10-bit prefix"); xw(8'hA5, 0, "second address byte"); xw(8'h11, 0, "data");
  et_add(TG_START | 32'hF4); et_add(32'h11);
endtask

// 4.19.3, 4.5.6, 4.16.4, 4.23.2
task automatic t_sr_states(); /*verilator no_inline_task*/
  tgt_init(TC_TTX_ACLR | TC_DEVID);
  wr(A_TADDR10, 32'h0000_82A5);
  wr(A_TIMEOUT, 32'h8000_0000 | 32'd200);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  // ---- only 1111 0xx1 with the same A9 A8 directly after an Sr keeps the selection ----
  a10_select();
  for (int i = 0; i < 2; i++) begin
    ttx[0] = 8'h61 + 8'(i);
    fork
      begin ext.restart(); xw(8'hF5, 0, "10-bit read"); xr(1, 8'h61 + 8'(i), "10-bit read"); end
      serve_tx(1, "10-bit read");
    join
    et_add(TG_RSTART | 32'hF5);
  end
  ext.stop(); settle(); trx_drain(); et_add(TG_END); check_trx("two 10-bit reads after one selection");
  // ---- another address in between clears it ----
  a10_select();
  ext.restart(); xw(8'h20, 1, "other device"); ext.restart(); xw(8'hF5, 1, "10-bit read after another address"); ext.stop();
  settle(); trx_drain(); et_add(TG_END); check_trx("10-bit selection, then the address of another device");
  rd_bits(A_INTR_STAT, I_TSTOP, I_TSTOP, "the target was addressed in this transaction: TSTOP");
  a10_select();
  ext.restart(); xw(8'h74, 0, "own 7-bit address"); xw(8'h22, 0, "data"); ext.restart(); xw(8'hF5, 1, "10-bit read after the own 7-bit address"); ext.stop();
  settle(); trx_drain(); et_add(TG_RSTART | 32'h74); et_add(32'h22); et_add(TG_END); check_trx("10-bit selection, then the own 7-bit address");
  a10_select();
  ext.restart(); xw(8'hF4, 0, "10-bit prefix W"); ext.restart(); xw(8'hF5, 1, "10-bit read without a second byte"); ext.stop();
  settle(); trx_drain(); et_add(TG_END); check_trx("10-bit selection, then only the write prefix");
  a10_select();
  ext.restart(); xw(8'hF3, 1, "other A9 A8"); ext.restart(); xw(8'hF5, 1, "10-bit read after another prefix"); ext.stop();
  settle(); trx_drain(); et_add(TG_END); check_trx("10-bit selection, then another prefix");
  // ---- every end of the transaction clears it ----
  a10_select(); ext.stop();
  ext.start(); xw(8'hF5, 1, "10-bit read after a STOP"); ext.stop();
  settle(); trx_drain(); et_add(TG_END); check_trx("10-bit selection, then a STOP");
  a10_select(); ext.leave();
  poll(A_STATUS, ST_BUS_BUSY, 0, 5, "bus free without a STOP");
  ext.start(); xw(8'hF5, 1, "10-bit read after a free bus"); ext.stop();
  settle(); trx_drain(); et_add(TG_END | 32'h02); check_trx("10-bit selection, then a free bus");
  a10_select(); hold_scl = 1;
  wait_ev(I_SCL_TOUT, 5, "SCL_TOUT after the selection"); hold_scl = 0;
  ext.restart(); xw(8'hF5, 1, "10-bit read after SCL_TOUT"); ext.stop();
  settle(); trx_drain(); et_add(TG_END | 32'h01); check_trx("10-bit selection, then SCL_TOUT");
  rd_bits(A_INTR_STAT, I_TSTOP, 0, "SCL_TOUT: no TSTOP");
  a10_select(); settle();
  wr(A_CTRL, 0); cfg_sync(); wr(A_CTRL, cfg); cfg_sync();
  ext.restart(); xw(8'hF5, 1, "10-bit read after EN = 0"); ext.stop();
  settle(); trx_drain(); check_trx("10-bit selection, then EN = 0: no end entry");
  a10_select(); settle();
  wr(A_CTRL, CTRL_SWRST); poll(A_CTRL, CTRL_SWRST, 0, 5, "SWRST finished"); wr(A_CTRL, cfg); cfg_sync();
  ext.restart(); xw(8'hF5, 1, "10-bit read after SWRST"); ext.stop();
  et_n = 0; settle(); trx_drain(); check_trx("10-bit selection, then SWRST: TRX empty");
  // ---- the states of the transaction are kept across other addresses ----
  a10_select();
  ext.restart(); xw(8'h20, 1, "other device"); ext.restart(); xw(8'h74, 0, "own address"); xw(8'h33, 0, "data"); ext.stop();
  settle(); trx_drain(); et_add(TG_RSTART | 32'h74); et_add(32'h33); et_add(TG_END); check_trx("TAG = 11 after another address");
  a10_select();
  ext.restart(); xw(8'hF8, 0, "Device ID address"); xw(8'h74, 0, "own address");
  ext.restart(); xw(8'hF9, 0, "Device ID read after a 10-bit selection"); xr(1, DEVID_RST[23:16], "ID byte 1");
  ext.restart(); xw(8'hF5, 1, "10-bit read after the Device ID"); ext.stop();
  settle(); trx_drain(); et_add(TG_END); check_trx("Device ID in the transaction: only one end entry");
  rd_bits(A_INTR_STAT, I_TSTOP | I_BUS_ERR, I_TSTOP, "TSTOP after the Device ID");
  if (!SMBUS_EN) return;
  tgt_init(TC_TTX_ACLR);
  wr(A_TADDR10, 32'h0000_82A5);
  wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS);
  if (ARP_EN) wr(A_ARP_CTRL, 32'h3);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  for (int bad = 0; bad < 2; bad++) begin         // PEC result of the packet that has ended
    ext.start(); xw(8'h74, 0, "own address"); xw(8'h10, 0, "data"); xw(crc8(crc8(0, 8'h74), 8'h10) ^ 8'(bad), 0, "PEC");
    ext.restart(); xw(8'hF5, 1, "10-bit read, not selected"); ext.restart(); xw(8'h20, 1, "other device"); ext.stop();
    settle(); trx_drain();
    et_add(TG_START | 32'h74); et_add(32'h10); et_add(32'(crc8(crc8(0, 8'h74), 8'h10) ^ 8'(bad))); et_add(TG_END | (bad == 0 ? TG_PEC : 0));
    check_trx($sformatf("PEC result kept across other addresses, wrong PEC = %0d", bad));
  end
  if (!ARP_EN) return;
  a10_select();
  ext.restart(); xw(8'hC2, 0, "ARP address"); xw(8'h03, 0, "Get UDID"); ext.restart(); xw(8'hC3, 0, "ARP read after a 10-bit selection");
  xr(0, 8'h11, "byte count"); xr(1, UDID_RST[127:120], "UDID"); ext.stop();
  settle(); trx_drain(); et_add(TG_END); check_trx("Get UDID in the transaction: only one end entry");
endtask

// 4.13.7: write that must be refused at once and must have no effect
task automatic wr_stall(input logic [11:0] a, input logic [31:0] d, input bit readback, input string msg); /*verilator no_inline_task*/
  logic [31:0] old, r;
  logic e;
  int   w;
  if (readback) rd(a, old);
  apb.access(1'b1, a, d, 4'hF, r, e, w);
  check(e === 1'b1, $sformatf("%s: write 0x%03h = 0x%08h refused with PSLVERR", msg, a, d));
  check(w <= 2, $sformatf("%s: write 0x%03h refused at once, %0d wait states", msg, a, w));
  if (readback) rd_eq(a, old, $sformatf("%s: register 0x%03h unchanged", msg, a));
endtask

task automatic t_stall_refuse(); /*verilator no_inline_task*/
  logic [11:0] x2 [0:8];
  logic [31:0] d, st;
  logic e;
  int   w;
  string nm;
  if (!ASYNC_CLK) begin skipped = 1; return; end
  x2 = '{A_TADDR, A_TCFG, A_HSCFG, A_TIMEOUT, A_DEVID, A_WAKE_CTRL, A_CLKGATE, A_SMB_ALERT, A_FILTER};
  for (int k = 0; k < 3; k++) begin               // STALL set by: 0 background check, 1 handshake, 2 handshake with EN = 0
    nm = k == 0 ? "STALL by the background check" : k == 1 ? "STALL by a handshake" : "STALL by a handshake, EN = 0";
    tgt_init(TC_TTX_ACLR); tgt.en = 1;
    if (SMBUS_EN) wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS);
    wr(A_CLKMON, k == 0 ? 32'h0001_0010 : 32'h0000_0010);
    if (k != 2) ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN); else cfg_sync();
    wr(A_WAKE_STAT, 32'h1F); cfg_sync(); mon.clear();
    @(negedge I2C_CLK) i2c_clk_run = 0;
    repeat (4) @(posedge PCLK);
    if (k == 0) wait_ev(I_CLK_LOST, 10, {nm, ": CLK_LOST"});       // no write before: the first one is refused as well
    else begin
      wr(A_TIMEOUT, 32'h0000_0777);                 // accepted, completes when the clock is back
      apb.access(1'b1, A_TADDR, 32'h0000_00CC, 4'hF, d, e, w);
      check(e === 1'b1 && w <= 16 * 16 + 2, $sformatf("%s: second write refused after %0d wait states", nm, w));
    end
    rd_bits(A_CLKMON, 32'h0300_0000, 32'h0300_0000, {nm, ": LOST and STALL"});
    rd_bits(A_INTR_STAT, I_CLK_LOST, I_CLK_LOST, {nm, ": CLK_LOST together with LOST and STALL"});
    rd(A_FIFO_STAT, st);
    wr_stall(A_CMD,     32'h1A0, 0, nm);
    wr_stall(A_CMD,     32'h255, 0, nm);
    wr_stall(A_TTXDATA, 32'h099, 0, nm);
    foreach (x2[i]) begin
      if (x2[i] == A_SMB_ALERT && !SMBUS_EN) continue;
      if (x2[i] == A_FILTER && k != 2) continue;  // locked by EN = 1
      rd(x2[i], d);
      wr_stall(x2[i], ~d, 1, nm);
    end
    wr_stall(A_WAKE_STAT, 32'h1F, 1, nm);
    wr_stall(A_TACK,      32'h1,  0, nm);
    wr_stall(A_CTRL,      32'h0,  1, nm);
    wr_stall(A_CTRL,      cfg | CTRL_CMD_FL, 1, nm);
    wr_stall(A_CTRL,      cfg | CTRL_ABORT,  1, nm);
    wr_stall(A_CTRL,      CTRL_SWRST,        1, nm);
    rd_eq(A_FIFO_STAT, st, {nm, ": FIFOs unchanged"});
    wr(A_INTR_EN, 32'h0); wr(A_FIFO_CTRL, 32'h0);  // PCLK domain: not refused
    wr(A_CLKMON, 32'h0100_0010);                  // LOST is cleared, BG_EN = 0: STALL must stay
    rd_bits(A_CLKMON, 32'h0201_0000, 32'h0200_0000, {nm, ": clearing LOST and BG_EN does not clear STALL"});
    wr_stall(A_TCFG, 32'h0000_0001, 1, {nm, ", BG_EN = 0"});
    rd_bits(A_INTR_STAT, I_FIFO_ERR, 0, {nm, ": no FIFO_ERR for refused writes"});
    // ---- the clock runs again ----
    i2c_clk_run = 1;
    poll(A_CLKMON, 32'h0200_0000, 0, 10, {nm, ": STALL returns to 0"});
    poll(A_STATUS, ST_CFG_BUSY, 0, 5, {nm, ": no write pending"});
    quiet();
    rd_eq(A_TADDR, 32'hBA, {nm, ": TADDR unchanged"});
    rd_eq(A_TCFG, TC_TTX_ACLR, {nm, ": TCFG unchanged"});
    if (k != 0) rd_eq(A_TIMEOUT, 32'h0000_0777, {nm, ": the first write has completed"});
    rd_eq(A_CTRL, cfg, {nm, ": CTRL unchanged"});
    rd_eq(A_FIFO_STAT, st, {nm, ": FIFOs unchanged after the clock returned"});
    check(mon.n_start == 0 && mon.n_fall == 0, {nm, ": no transfer on the bus"});
    if (k != 2) begin                             // the effective copies are unchanged as well
      clr_ev(); wr(A_CSTAT, C_ALL);
      ext.start(); xw(8'h74, 0, {nm, ": own address still valid"}); xw(8'h42, 0, "data"); ext.stop();
      settle(); trx_drain(); et_add(TG_START | 32'h74); et_add(32'h42); et_add(TG_END); check_trx(nm);
      cmd(32'h1A0); cmd(32'h25A); wait_cmpl(60, 0, {nm, ": transfer after the clock returned"});
    end
  end
endtask

// 5.2.1: every status is made different from its reset value, then SWRST
task automatic swrst_dma(input int ch); /*verilator no_inline_task*/
  wr(dma_reg(ch, A_DMA_CTRL), DC_CMD | DC_END_EN | DC_EN);
  poll(dma_reg(ch, A_DMA_STAT), DS_REQ, DS_REQ, 1, "request to be denied");
  @(posedge PCLK) #0.1 begin dma_ack[ch] = 1'b1; dma_atype[2*ch +: 2] = AK_DENY; end
  repeat (3) @(posedge PCLK);
  #0.1 dma_ack[ch] = 1'b0; dma_atype[2*ch +: 2] = AK_OKAY;
  repeat (4) @(posedge PCLK);
  #0.1 dma_end_req[ch] = 1'b1;
  repeat (2) @(posedge PCLK);
  #0.1 dma_end_req[ch] = 1'b0;
  poll(dma_reg(ch, A_DMA_STAT), DS_DENY | DS_END | DS_DONE, DS_DENY | DS_END | DS_DONE, 1, "DENY, END and DONE before SWRST");
  wr(dma_reg(ch, A_DMA_CTRL), DC_CLR);
  poll(dma_reg(ch, A_DMA_STAT), DS_BUSY, 0, 1, "channel idle before SWRST");
  wr(dma_reg(ch, A_DMA_BLK), 3);
  wr(dma_reg(ch, A_DMA_CTRL), (ch == 0 ? DC_CRX : DC_TRX) | DC_PFC | DC_EN);   // FIFO empty: no request
endtask

task automatic t_swrst_all(); /*verilator no_inline_task*/
  logic [7:0]  own;
  logic [31:0] d;
  for (int en = 1; en >= 0; en--) begin           // EN = 1 and EN = 0 when SWRST is written
    ip_init();
    tgt.en = 1; tgt.nack_idx = 1; tgt.tx_mem[0] = 8'h3C; tgt.tx_mem[1] = 8'h00;
    wr(A_TADDR, 32'h0000_00BA); wr(A_TCFG, TC_TTX_ACLR);
    wr(A_RECOV, 32'h0002_0000 | RV_CMD_LOCK);
    wr(A_WAKE_CTRL, 32'h1);
    if (SMBUS_EN) begin wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS); wr(A_SMB_APIN, AP_IE); end
    if (ARP_EN) wr(A_ARP_CTRL, 32'h3);
    ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
    // ---- ARP_STAT: AR and an event; the address comes from the ARP ----
    own = 8'h74;
    if (ARP_EN) begin arp_assign(8'h56, 0, "Assign before SWRST"); own = 8'h56; end
    if (SMBUS_EN) begin hold_alert = 1; #200 hold_alert = 0; #200; end
    // ---- TSTAT, TXFER, WAKE_STAT ----
    ttx[0] = 8'h11; ttx[1] = 8'h22;
    fork
      begin ext.start(); xw(own | 8'h01, 0, "address R"); xr(0, 8'h11, "read"); xr(1, 8'h22, "read"); ext.stop(); end
      serve_tx(2, "read before SWRST");
    join
    settle(); trx_drain(); trx_n = 0;
    // ---- PEC_STAT, then CSTAT, CXFER, CMD_LOCKED ----
    if (SMBUS_EN) begin
      cmd(32'h1A1); cmd(32'h400); cmd(32'h2E00);
      wait_cmpl(60, C_PEC_ERR, "wrong PEC before SWRST");
      clr_ev(); ctrl_cmd(CTRL_CRX_FL); cfg_sync();
    end
    cmd(32'h1A0); cmd(32'h011); cmd(32'h222);
    wait_cmpl(60, C_NACK_DATA | (SMBUS_EN ? C_PEC_ERR : 0), "NACK before SWRST");
    settle();
    for (int ch = 0; ch < DMA_CH; ch++) swrst_dma(ch);
    if (SMBUS_EN) wr(A_SMB_ALERT, 1);
    wr(A_TTXDATA, 32'h055);
    wr(A_INTR_TEST, 32'hFFFF_FFFF);
    if (en == 0) wr(A_CTRL, 0);
    cfg_sync();
    // ---- nothing is at its reset value ----
    rd(A_INTR_STAT, d);
    check((d & 32'h0000_FCFC) === 32'h0000_FCFC, "event bits set before SWRST");
    rd(A_CSTAT, d);    check(d !== 0, "CSTAT not 0 before SWRST");
    rd(A_TSTAT, d);    check(d !== 0, "TSTAT not 0 before SWRST");
    rd(A_CXFER, d);    check(d !== 0, "CXFER not 0 before SWRST");
    rd_bits(A_TXFER, 32'hFFFF, 2, "TXFER not 0 before SWRST");
    rd_eq(A_WAKE_STAT, 32'h1, "WAKE_STAT before SWRST");
    rd_bits(A_STATUS, ST_CMD_LOCKED, ST_CMD_LOCKED, "CMD_LOCKED before SWRST");
    if (SMBUS_EN) begin
      rd(A_PEC_STAT, d); check(d !== 0, "PEC_STAT not 0 before SWRST");
      rd_eq(A_SMB_ALERT, 1, "REQ before SWRST");
      rd_bits(A_SMB_APIN, AP_ALERT, AP_ALERT, "SMB_APIN.ALERT before SWRST");
    end
    if (ARP_EN) rd_eq(A_ARP_STAT, 32'h002B_0803, "ARP_STAT before SWRST");
    // ---- SWRST ----
    wr(A_CTRL, CTRL_SWRST);
    poll(A_CTRL, CTRL_SWRST, 0, 5, "SWRST returns to 0");
    settle();
    rd_eq(A_CTRL, 0, "CTRL after SWRST");
    rd_eq(A_INTR_STAT, 32'h0000_0201, "INTR_STAT after SWRST: only the FIFO levels");
    rd_eq(A_STATUS, 32'h0000_AA00, "STATUS after SWRST, CMD_LOCKED = 0");
    rd_eq(A_FIFO_STAT, 0, "FIFO_STAT after SWRST");
    rd_eq(A_CSTAT, 0, "CSTAT after SWRST");
    rd_eq(A_TSTAT, 0, "TSTAT after SWRST");
    rd_eq(A_CXFER, 0, "CXFER after SWRST");
    rd_eq(A_TXFER, 0, "TXFER after SWRST");
    rd_eq(A_WAKE_STAT, 0, "WAKE_STAT after SWRST");
    check(wakeup_o === 1'b0, "wakeup_o after SWRST");
    rd_eq(A_WAKE_CTRL, 32'h1, "WAKE_CTRL retained");
    rd_eq(A_TADDR, ARP_EN ? 32'hAB : 32'hBA, "TADDR retained, also when it was assigned by the ARP");
    rd_eq(A_TCFG, TC_TTX_ACLR, "TCFG retained");
    rd_eq(A_RECOV, 32'h0002_0000 | RV_CMD_LOCK, "RECOV retained");
    if (SMBUS_EN) begin
      rd_eq(A_PEC_STAT, 0, "PEC_STAT after SWRST");
      rd_eq(A_SMB_ALERT, 0, "SMB_ALERT.REQ after SWRST");
      rd_eq(A_SMB_APIN, AP_IE, "SMB_APIN after SWRST: ALERT = 0, IE retained");
      rd_eq(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS, "SMB_CTRL retained");
    end
    if (ARP_EN) begin
      rd_eq(A_ARP_STAT, 32'h002B_0001, "ARP_STAT after SWRST: AR and events 0, ADDR and AV unchanged");
      rd_eq(A_ARP_CTRL, 32'h3, "ARP_CTRL retained");
    end
    for (int ch = 0; ch < DMA_CH; ch++) begin
      rd_eq(dma_reg(ch, A_DMA_STAT), 0, $sformatf("DMA channel %0d: DONE, DENY, END after SWRST", ch));
      rd_eq(dma_reg(ch, A_DMA_CTRL), (ch == 0 ? DC_CRX : DC_TRX) | DC_PFC, $sformatf("DMA channel %0d: EN = 0, SEL and PFC retained", ch));
      rd_eq(dma_reg(ch, A_DMA_BLK), 3, $sformatf("DMA channel %0d: BLK retained", ch));
    end
    // ---- no late event of the old activity, and the IP works ----
    tgt.nack_idx = -1; tgt.rx_cnt = 0;
    mon.reset_state();
    ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
    rd_bits(A_INTR_STAT, EVENT_MASK, 0, "no event after the new enable");
    cmd(32'h1A0); cmd(32'h2C5);
    wait_cmpl(60, 0, "transfer after SWRST");
    ex_s(); ex_a(8'hA0); ex_a(8'hC5); ex_p(); check_bus("transfer after SWRST");
  end
  // ---- SWRST while an SMBus reset and a bus clear run: command bits 0, lines free, no event ----
  for (int k = 0; k < 2; k++) begin
    ip_init();
    wr(A_RECOV, 32'h0002_0000);
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    if (k == 1) begin hold_sda = 1; #300; end
    ctrl_cmd(k == 0 ? CTRL_SMBRST : CTRL_BUSCLR);
    wait_scl(1'b0, 5, "SCL low by the command");
    wr(A_CTRL, CTRL_SWRST);
    poll(A_CTRL, CTRL_SWRST, 0, 5, "SWRST returns to 0");
    check(scl_oe_o === 1'b0 && sda_oe_o === 1'b0, "SWRST releases the lines");
    rd_eq(A_CTRL, 0, "SWRST clears SMBRST and BUSCLR");
    quiet();
    rd_bits(A_INTR_STAT, EVENT_MASK, 0, "no BUSCLR_DONE after SWRST");
    rd_eq(A_CSTAT, 0, "CSTAT after SWRST of a bus clear");
    hold_sda = 0;
  end
endtask

// 4.24: the rule uses the value that SEL has after the write
task automatic dma_idle(input int ch); /*verilator no_inline_task*/
  wr(dma_reg(ch, A_DMA_CTRL), 0);
  wr(dma_reg(ch, A_DMA_CTRL), DC_CLR);
  poll(dma_reg(ch, A_DMA_STAT), DS_BUSY, 0, 1, "channel idle");
  wr(dma_reg(ch, A_DMA_CTRL), 0);
  rd_eq(dma_reg(ch, A_DMA_CTRL), 0, "channel at its reset value");
endtask

task automatic dma_pend(input int ch, input logic [31:0] sel); /*verilator no_inline_task*/     // BUSY = 1, EN = 0
  wr(dma_reg(ch, A_DMA_CTRL), sel | DC_EN);
  poll(dma_reg(ch, A_DMA_STAT), DS_REQ, DS_REQ, 1, "request pending");
  wr(dma_reg(ch, A_DMA_CTRL), 0);
  rd_bits(dma_reg(ch, A_DMA_STAT), DS_BUSY, DS_BUSY, "BUSY = 1 with EN = 0");
endtask

task automatic t_dma_sel_rule(); /*verilator no_inline_task*/
  logic [11:0] cx, cy;
  int y;
  if (no_dma_ch(2)) return;
  ip_init();
  ip_enable(CTRL_EN | CTRL_CTRL_EN);              // CMD and TTX empty: both can request
  for (int x = 0; x < 2; x++) begin
    y = 1 - x; cx = dma_reg(x, A_DMA_CTRL); cy = dma_reg(y, A_DMA_CTRL);
    // SEL of x is locked at TTX by its own request: the written SEL = CMD is ignored and does not count
    dma_pend(x, DC_TTX);
    wr(cy, DC_CMD | DC_EN);  rd_eq(cy, DC_CMD | DC_EN, "other channel serves CMD");
    wr(cx, DC_CMD | DC_EN);  rd_eq(cx, DC_TTX | DC_EN, $sformatf("channel %0d: SEL locked at TTX, EN accepted", x));
    dma_idle(x); dma_idle(y);
    // SEL locked at the FIFO of the other channel cannot happen; locked at CMD against TTX
    dma_pend(x, DC_CMD);
    wr(cy, DC_CMD | DC_EN);  rd_eq(cy, DC_CMD, $sformatf("channel %0d: refused, the other one is BUSY with CMD", y));
    wr(cy, DC_TTX | DC_EN);  rd_eq(cy, DC_TTX | DC_EN, $sformatf("channel %0d: TTX accepted", y));
    wr(cx, DC_TTX | DC_EN);  rd_eq(cx, DC_CMD | DC_EN, $sformatf("channel %0d: SEL locked at CMD, EN accepted", x));
    dma_idle(x); dma_idle(y);
    // SEL not locked: the new value counts, not the old one
    wr(cy, DC_CMD | DC_EN);
    wr(cx, DC_CRX | DC_EN);  rd_eq(cx, DC_CRX | DC_EN, $sformatf("channel %0d: old SEL equal, new SEL different", x));
    dma_idle(x);
    wr(cx, DC_CRX);
    wr(cx, DC_CMD | DC_PFC | DC_EN);
    rd_eq(cx, DC_CMD | DC_PFC, $sformatf("channel %0d: old SEL different, new SEL equal: only EN is ignored", x));
    dma_idle(x); dma_idle(y);
  end
  check(mon.n_fall == 0, "no transfer on the bus");
endtask
