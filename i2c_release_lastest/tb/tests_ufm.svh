//------------------------------------------------------------------------------
// Tests 43, 44: Ultra Fast-mode (4.27, 6.32, R38). The 9th bit is always high, so the bus
// monitor reports every byte as NACKed.
//------------------------------------------------------------------------------

task automatic t_ufm_ctrl(); /*verilator no_inline_task*/
  real l;
  ip_init(UFM);
  wr(A_TADDR, 32'h0000_00D0);                     // slot 0 = 0x50: the own target must not listen
  if (SMBUS_EN) wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS);
  check(ufm_pp_en_o === 1'b0, "ufm_pp_en_o = 0 with EN = 0");
  ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
  check(ufm_pp_en_o === 1'b1, "ufm_pp_en_o = 1 in the controller role");
  mon.reset_timing();
  // ---- write, two transfers back to back, timing of 4.27.4 ----
  cmd(32'h1A0); cmd(32'h012); cmd(32'h234);
  cmd(32'h1A0); cmd(32'h2A5);
  poll(A_STATUS, ST_CMD_EMPTY | ST_CTRL_ACT | ST_CTRL_WAIT, ST_CMD_EMPTY, 60, "UFm writes finished");
  wait_cmpl(5, 0, "UFm write");
  rd_bits(A_INTR_STAT, I_NACK | I_ARB_LOST | I_BUS_ERR | I_TADDR, 0, "no NACK, ARB_LOST, BUS_ERR, TADDR");
  ex_s(); ex_n_(8'hA0); ex_n_(8'h12); ex_n_(8'h34); ex_p();
  ex_s(); ex_n_(8'hA0); ex_n_(8'hA5); ex_p();
  check_bus("UFm write");
  rd_bits(A_CXFER, 32'hFFFF, 1, "CXFER.BYTES = bytes sent");
  rd_bits(A_STATUS, ST_TRX_EMPTY | ST_TGT_ACT, ST_TRX_EMPTY, "TGT_EN = 1 beside CTRL_EN = 1: nothing received");
  l = lat(1);
  check_rng("UFm tLOW",  mon.low_min,  mon.low_max,  (l + 10 - 1) * TI, (l + 10) * TI);
  check_rng("UFm tHIGH", mon.high_min, mon.high_max, (l + 2 - 1)  * TI, (l + 2)  * TI);
  check_min("UFm tLOW",    mon.low_min,   50);
  check_min("UFm tHIGH",   mon.high_min,  50);
  check_min("UFm tHD;STA", mon.hdsta_min, 50);
  check_min("UFm tSU;STO", mon.susto_min, 50);
  check_min("UFm tBUF",    mon.buf_min,   80);
  check_min("UFm tSU;DAT", mon.sudat_min, 30);
  check_min("UFm tHD;DAT", mon.hddat_min, 10);
  check_min("UFm 1/fSCL",  mon.per_min,   200);
  clr_ev();
  // ---- general call reset, 10-bit address, CNT ----
  cmd(32'h100); cmd(32'h206);
  wait_cmpl(20, 0, "UFm general call");
  ex_s(); ex_n_(8'h00); ex_n_(8'h06); ex_p(); check_bus("UFm general call"); clr_ev();
  cmd(32'h1F4); cmd(32'h0A5); cmd(32'h23C);
  wait_cmpl(20, 0, "UFm 10-bit write");
  ex_s(); ex_n_(8'hF4); ex_n_(8'hA5); ex_n_(8'h3C); ex_p(); check_bus("UFm 10-bit write"); clr_ev();
  cmd(32'h1A0); cmd(K_CNT | K_STOP | 32'd3); cmd(32'h0C1); cmd(32'h0C2); cmd(32'h0C3);
  wait_cmpl(20, 0, "UFm CNT write");
  ex_s(); ex_n_(8'hA0); ex_n_(8'hC1); ex_n_(8'hC2); ex_n_(8'hC3); ex_p(); check_bus("UFm CNT write");
  rd_bits(A_CXFER, 32'hFFFF, 3, "CXFER.BYTES of a UFm CNT write");
  clr_ev();
  if (SMBUS_EN) begin                             // Block Write of figure 4-11
    cmd(32'h1B4); cmd(32'h040); cmd(32'hA203); cmd(32'h011); cmd(32'h022); cmd(32'h033);
    wait_cmpl(20, 0, "UFm Block Write with PEC");
    ex_s(); ex_n_(8'hB4); ex_n_(8'h40); ex_n_(8'h03); ex_n_(8'h11); ex_n_(8'h22); ex_n_(8'h33); ex_n_(8'hCB); ex_p();
    check_bus("UFm Block Write with PEC"); clr_ev();
  end
  // ---- the Hs controller code never switches a UFm bus to Hs-mode (4.3.4) ----
  cmd(32'h30A);
  wait_cmpl(20, 0, "UFm byte 0000_1010");
  rd_bits(A_INTR_STAT, I_HS_DET, 0, "no HS_DET in UFm");
  check(hs_mode_o === 1'b0, "hs_mode_o = 0 in UFm");
  ex_s(); ex_n_(8'h0A); ex_p(); check_bus("UFm byte 0000_1010"); clr_ev();
  // ---- SDA pulled low in the 9th bit: not sampled ----
  fork
    begin cmd(32'h1A0); cmd(32'h255); end
    begin
      wait_falls(9, 20, "9th bit of the address");
      #40 hold_sda = 1;
      wait_falls(10, 2, "end of the 9th bit");
      hold_sda = 0;
    end
  join
  wait_cmpl(20, 0, "UFm with SDA low in the 9th bit");
  rd_bits(A_INTR_STAT, I_NACK | I_ARB_LOST, 0, "9th bit not sampled");
  ex_s(); ex_a(8'hA0); ex_n_(8'h55); ex_p(); check_bus("UFm with SDA low in the 9th bit"); clr_ev();
  // ---- E10: read address ----
  cmd(32'h1A1);
  wait_ev(I_CMD_ERR, 5, "E10 first START: CMD_ERR");
  quiet();
  rd_eq(A_CSTAT, C_CMD_ERR, "E10 first START: CSTAT");
  rd_bits(A_INTR_STAT, I_CMPL, 0, "E10 first START: no CMPL");
  check(mon.n_ev == 0, "E10 first START: nothing sent");
  clr_ev(); wr(A_CSTAT, C_ALL);
  cmd(32'h1_03A1);
  wait_ev(I_CMD_ERR, 5, "E10 Quick Command read: CMD_ERR");
  quiet(); check(mon.n_ev == 0, "E10 Quick Command read: nothing sent");
  clr_ev(); wr(A_CSTAT, C_ALL);
  cmd(32'h1A0); cmd(32'h1A1);
  wait_ev(I_CMD_ERR, 20, "E10 at an Sr: CMD_ERR");
  wait_cmpl(20, C_CMD_ERR, "E10 at an Sr");
  ex_s(); ex_n_(8'hA0); ex_p(); check_bus("E10 at an Sr");
  clr_ev(); wr(A_CSTAT, C_ALL);
  cmd(32'h1A0); cmd(32'hE00);
  wait_ev(I_CMD_ERR, 20, "E2 in UFm: CMD_ERR");
  wait_cmpl(20, C_CMD_ERR, "E2 in UFm");
  clr_ev(); wr(A_CSTAT, C_ALL); mon.clear();
  // ---- BUSCLR and SMBRST are refused ----
  ctrl_cmd(CTRL_BUSCLR); poll(A_CTRL, CTRL_BUSCLR, 0, 5, "BUSCLR refused in UFm");
  ctrl_cmd(CTRL_SMBRST); poll(A_CTRL, CTRL_SMBRST, 0, 5, "SMBRST refused in UFm");
  quiet();
  rd_bits(A_INTR_STAT, I_BUSCLR, 0, "no BUSCLR_DONE in UFm");
  check(mon.n_fall == 0, "no pulse in UFm for BUSCLR or SMBRST");
  // ---- CTRL_EN = 0 in a transfer: push-pull until the STOP ----
  fork
    begin cmd(32'h1A0); cmd(32'h000); cmd(32'h000); cmd(32'h200); end
    begin
      wait_falls(3, 20, "UFm transfer running");
      wr(A_CTRL, CTRL_EN);
      cfg_sync();
      check(ufm_pp_en_o === 1'b1, "ufm_pp_en_o = 1 until the STOP");
    end
  join
  wait_cmpl(20, C_USER_ABORT, "CTRL_EN = 0 in UFm");
  check(mon.n_stop == 1, "STOP after CTRL_EN = 0");
  settle();
  check(ufm_pp_en_o === 1'b0, "ufm_pp_en_o = 0 after the STOP");
  // ---- START byte works, HS_EN is ignored ----
  ip_init(UFM);
  ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_SBYTE);
  mon.reset_timing();
  cmd(32'h1A0); cmd(32'h277);
  wait_cmpl(20, 0, "UFm START byte");
  ex_s(); ex_n_(8'h01); ex_sr(); ex_n_(8'hA0); ex_n_(8'h77); ex_p(); check_bus("UFm START byte");
  check_min("UFm tSU;STA", mon.susta_min, 50);
  clr_ev();
  wr(A_CTRL, CTRL_EN | CTRL_CTRL_EN | CTRL_HS_EN); cfg_sync();
  cmd(32'h1A0); cmd(32'h278);
  wait_cmpl(20, 0, "UFm with HS_EN = 1");
  ex_s(); ex_n_(8'hA0); ex_n_(8'h78); ex_p(); check_bus("HS_EN ignored in UFm");
  check(n_cs_en == 0, "scl_cs_en_o stays 0 in UFm");
  // ---- SDA open: START and STOP cannot complete (R42) ----
  clr_ev(); mon.clear();
  cut_sda = 1;
  cmd(32'h1A0); cmd(32'h200);
  wait_ev(I_ARB_LOST, 20, "UFm START with SDA stuck high: ARB_LOST");
  poll(A_STATUS, ST_CTRL_ACT, 0, 2, "controller idle after ARB_LOST in UFm");
  cut_sda = 0;
endtask

// UFm frame of n bytes d0, d0+1, ... from the external controller; nothing is ever ACKed
task automatic ufm_frame(input logic [7:0] a, input logic [7:0] d0, input int n); /*verilator no_inline_task*/
  ext.start();
  xw(a, 1, "UFm address");
  for (int i = 0; i < n; i++) xw(d0 + 8'(i), 1, "UFm data");
  ext.stop();
endtask

// 4.5.2, R44: end entry of a frame that has lost a byte. TRX_OVF = 1 in this very transaction, PEC = 0
localparam logic [31:0] TG_END_LOST = TG_END | 32'h80;

// 4.27.3: several frames in TRX, only some of them have lost a byte. k = place in frame 2 where TRX
// has no space: 0 address, 1 first data byte, 2 last data byte, 3 frame 2 just fits
task automatic ufm_lost(input int k); /*verilator no_inline_task*/
  string nm;
  int    p;
  nm = $sformatf("UFm, no space for byte %0d of frame 2", k);
  p  = TFIFO_DEPTH - 3 - k;                       // frame 1 leaves k + 1 free entries
  ufm_frame(8'h74, 8'h30, p); settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF | I_TSTOP, I_TSTOP, {nm, ": events of frame 1"}); clr_ev();
  ufm_frame(8'h56, 8'hC1, 2); settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF, k < 3 ? I_TRX_OVF : 0, {nm, ": TRX_OVF"}); clr_ev();
  ufm_frame(8'h74, 8'hD1, 1); settle();           // frame 3: no space even for the address, no entry at all
  rd_bits(A_INTR_STAT, I_TRX_OVF, I_TRX_OVF, {nm, ": TRX_OVF in frame 3"}); clr_ev();
  for (int i = 0; i < p + 2; i++) begin           // software takes only frame 1
    rd(A_TRXDATA, trx[trx_n]); trx_n++;
  end
  settle();
  ufm_frame(8'h56, 8'hE1, 1); settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF | I_TSTOP, I_TSTOP, {nm, ": events of frame 4"}); clr_ev();
  trx_drain();
  et_add(TG_START | 32'h74); for (int i = 0; i < p; i++) et_add(32'h30 + i); et_add(TG_END);
  if (k > 0) begin
    et_add(TG_START | 32'h56); for (int i = 0; i < k - 1 && i < 2; i++) et_add(32'hC1 + i);
    et_add(k < 3 ? TG_END_LOST : TG_END);
  end
  et_add(TG_START | 32'h56); et_add(32'hE1); et_add(TG_END);
  check_trx({nm, ": bit 7 only in the end entry of frame 2"});
endtask

task automatic t_ufm_tgt(); /*verilator no_inline_task*/
  int n;
  logic [7:0] c;
  ip_init(UFM);
  wr(A_TADDR,   32'h0000_ABBA);                   // slots 0x3A, 0x2B
  wr(A_TADDR10, 32'h0000_82A5);
  wr(A_TCFG,    TC_GC_EN | TC_ACKCTL | TC_DEVID); // ACKCTL and DEVID_EN have no effect in UFm
  wr(A_WAKE_CTRL, 32'h1);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.set_ufm();
  // ---- ordinary write, 7-bit slots ----
  ufm_frame(8'h74, 8'h11, 3); settle();
  rd_bits(A_INTR_STAT, I_TADDR | I_TSTOP | I_BUS_ERR | I_TRX_OVF | I_TACK_REQ, I_TADDR | I_TSTOP, "events of a UFm write");
  rd_eq(A_TSTAT, 32'h3A, "TSTAT of a UFm write");
  rd_bits(A_WAKE_STAT, 32'h1, 32'h1, "wake-up by a UFm address match");
  trx_drain();
  et_add(TG_START | 32'h74); for (int i = 0; i < 3; i++) et_add(32'h11 + i); et_add(TG_END);
  check_trx("UFm write"); clr_ev();
  ufm_frame(8'h56, 8'hFE, 2); settle(); trx_drain();
  et_add(TG_START | 32'h56); et_add(32'hFE); et_add(32'hFF); et_add(TG_END);
  check_trx("UFm write to slot 1"); clr_ev();
  // ---- other address, read address, Device ID: ignored ----
  ufm_frame(8'h20, 8'h00, 1); ufm_frame(8'h75, 8'hFF, 1); ufm_frame(8'hF8, 8'h74, 1); settle();
  rd_bits(A_INTR_STAT, I_TADDR | I_TSTOP | I_TX_REQ, 0, "UFm: other, read and Device ID addresses ignored");
  rd_bits(A_STATUS, ST_TRX_EMPTY, ST_TRX_EMPTY, "UFm: no entry for ignored addresses");
  // ---- general call, 10-bit, address only ----
  ufm_frame(8'h00, 8'h06, 1); settle();
  rd_bits(A_INTR_STAT, I_GC_SWRST, I_GC_SWRST, "GC_SWRST in UFm");
  trx_drain(); et_add(TG_START); et_add(32'h06); et_add(TG_END); check_trx("UFm general call"); clr_ev();
  ufm_frame(8'hF4, 8'hA5, 3); settle(); trx_drain();
  et_add(TG_START | 32'hF4); et_add(32'hA6); et_add(32'hA7); et_add(TG_END);
  check_trx("UFm 10-bit write"); clr_ev();
  ufm_frame(8'h74, 0, 0); settle();
  rd_bits(A_INTR_STAT, I_QUICK | I_TSTOP, I_QUICK | I_TSTOP, "QUICK in UFm");
  trx_drain(); et_add(TG_START | 32'h74); et_add(TG_END); check_trx("UFm address only"); clr_ev();
  // ---- 0000_1xxx does not switch to Hs-mode ----
  ext.start(); xw(8'h0B, 1, "0000_1011"); ext.restart(); xw(8'h74, 1, "address"); xw(8'h3C, 1, "data"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_HS_DET, 0, "no HS_DET in a UFm target");
  check(hs_mode_o === 1'b0, "hs_mode_o = 0 in a UFm target");
  trx_drain();
  check(trx_n == 3 && (trx[0] & 32'h1FF) === 32'h174 && trx[1] === 32'h03C && trx[2] === TG_END,
        "UFm frame after 0000_1011");
  trx_n = 0; clr_ev();
  // ---- TRX overrun: the rest of the frame is lost, the end entry is written, next frame good ----
  n = TFIFO_DEPTH + 2;
  ufm_frame(8'h74, 8'h80, n); settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF | I_TSTOP, I_TRX_OVF | I_TSTOP, "events of a UFm overrun");
  trx_drain();
  et_add(TG_START | 32'h74); for (int i = 0; i < TFIFO_DEPTH - 2; i++) et_add(32'h80 + i); et_add(TG_END_LOST);
  check_trx("UFm overrun: end entry with bit 7 = 1"); clr_ev();
  ufm_frame(8'h74, 8'h21, 2); settle(); trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h21); et_add(32'h22); et_add(TG_END);
  check_trx("UFm frame after an overrun"); clr_ev();
  for (int k = 0; k < 4 && k < TFIFO_DEPTH - 3; k++) ufm_lost(k);
  // ---- bit 7 covers the whole transaction, across every Sr ----
  ext.start(); xw(8'h74, 1, "address");           // lost data byte, then a complete part after the Sr
  for (int i = 0; i < TFIFO_DEPTH - 1; i++) xw(8'h40 + 8'(i), 1, "data");
  settle(); trx_drain(); settle();
  ext.restart(); xw(8'h56, 1, "address after the Sr"); xw(8'h5A, 1, "data"); ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF | I_TSTOP, I_TRX_OVF | I_TSTOP, "events: byte lost before an Sr");
  trx_drain();
  et_add(TG_START | 32'h74); for (int i = 0; i < TFIFO_DEPTH - 2; i++) et_add(32'h40 + i);
  et_add(TG_RSTART | 32'h56); et_add(32'h5A); et_add(TG_END_LOST);
  check_trx("UFm byte lost before an Sr"); clr_ev();
  ext.start(); xw(8'h74, 1, "address");           // everything fits, only the address after the Sr is lost
  for (int i = 0; i < TFIFO_DEPTH - 2; i++) xw(8'h60 + 8'(i), 1, "data");
  settle(); rd_bits(A_INTR_STAT, I_TRX_OVF, 0, "no TRX_OVF before the Sr");
  ext.restart(); xw(8'h56, 1, "address after the Sr"); ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF | I_TSTOP, I_TRX_OVF | I_TSTOP, "events: address lost after an Sr"); clr_ev();
  et_add(TG_START | 32'h74); for (int i = 0; i < TFIFO_DEPTH - 2; i++) et_add(32'h60 + i); et_add(TG_END_LOST);
  // TRX is full now: the first address of the next frame is lost, the one after its Sr is accepted
  ext.start(); xw(8'h74, 1, "address without space"); settle(); trx_drain(); settle();
  ext.restart(); xw(8'h56, 1, "address after the Sr"); xw(8'hA5, 1, "data"); ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF | I_TSTOP, I_TRX_OVF | I_TSTOP, "events: first address lost"); clr_ev();
  trx_drain();
  et_add(TG_RSTART | 32'h56); et_add(32'hA5); et_add(TG_END_LOST);
  check_trx("UFm address lost after an Sr, then before an Sr");
  check(n_scl_oe == 0 && n_sda_oe == 0 && ufm_pp_en_o === 1'b0, "R38: a UFm target never drives a line");
  if (!SMBUS_EN) return;
  // ---- PEC result only in the end entry (4.27.3) ----
  ip_init(UFM);
  wr(A_TADDR, 32'h0000_00DA); wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.set_ufm();
  // correct PEC on the bus, but TRX lacks a byte: PEC = 0 in the end entry (4.5.2, 4.16.4)
  ext.start(); xw(8'hB4, 1, "address"); c = crc8(8'h00, 8'hB4);
  for (int i = 0; i < TFIFO_DEPTH - 1; i++) begin
    xw(8'h10 + 8'(i), 1, "data"); c = crc8(c, 8'h10 + 8'(i));
  end
  xw(c, 1, "PEC"); ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_TRX_OVF | I_PEC_ERR, I_TRX_OVF, "events: correct PEC, byte lost"); clr_ev();
  trx_drain();
  et_add(TG_START | 32'hB4); for (int i = 0; i < TFIFO_DEPTH - 2; i++) et_add(32'h10 + i); et_add(TG_END_LOST);
  check_trx("UFm packet with a correct PEC and a lost byte: PEC = 0, bit 7 = 1");
  for (int bad = 0; bad < 2; bad++) begin
    ext.start(); xw(8'hB4, 1, "address"); xw(8'h21, 1, "data"); xw(8'h34, 1, "data"); xw(8'h12, 1, "data");
    xw(8'h3B ^ 8'(bad), 1, "PEC"); ext.stop(); settle();
    trx_drain();
    et_add(TG_START | 32'hB4); et_add(32'h21); et_add(32'h34); et_add(32'h12); et_add(32'h3B ^ bad);
    et_add(TG_END | (bad == 0 ? TG_PEC : 0));
    check_trx($sformatf("UFm packet, wrong PEC = %0d", bad));
    rd_bits(A_INTR_STAT, I_PEC_ERR, 0, "PEC_ERR is not set in UFm");
  end
endtask
