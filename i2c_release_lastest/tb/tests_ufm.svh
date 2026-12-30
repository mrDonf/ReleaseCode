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

task automatic t_ufm_tgt(); /*verilator no_inline_task*/
  int n;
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
  et_add(TG_START | 32'h74); for (int i = 0; i < TFIFO_DEPTH - 2; i++) et_add(32'h80 + i); et_add(TG_END);
  check_trx("UFm overrun"); clr_ev();
  ufm_frame(8'h74, 8'h21, 2); settle(); trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h21); et_add(32'h22); et_add(TG_END);
  check_trx("UFm frame after an overrun");
  check(n_scl_oe == 0 && n_sda_oe == 0 && ufm_pp_en_o === 1'b0, "R38: a UFm target never drives a line");
  if (!SMBUS_EN) return;
  // ---- PEC result only in the end entry (4.27.3) ----
  ip_init(UFM);
  wr(A_TADDR, 32'h0000_00DA); wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.set_ufm();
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
