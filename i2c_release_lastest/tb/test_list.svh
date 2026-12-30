//------------------------------------------------------------------------------
// Test 0 (self-test of the testbench), list of tests, main program
//------------------------------------------------------------------------------

// Test 0: the bus models, the monitor and crc8() against each other, without the IP
task automatic t_selftest(); /*verilator no_inline_task*/
  logic [7:0] c;
  logic n;
  c = 0;
  for (int i = 1; i < 10; i++) c = crc8(c, 8'h30 + 8'(i));
  check(c == 8'hF4, "crc8() of 123456789");
  hw_reset();
  tgt.en = 1; tgt.addr = 7'h50; tgt.tx_mem[0] = 8'h3C; tgt.tx_mem[1] = 8'hA5;
  ext.set_sm(); mon.clear(); mon.reset_timing();  // Sm: only one byte, it is slow
  ext.start(); xw(8'hA0, 0, "write address in Sm"); ext.stop();
  ex_s(); ex_a(8'hA0); ex_p(); check_bus("bus models in Sm");
  check_rng("tLOW of the controller model in Sm", mon.low_min, mon.low_max, ext.t_low - 2, ext.t_low + 2);
  for (int s = 1; s < 5; s++) begin               // Fm, Fm+, Hs, FST
    case (s) 1: ext.set_fm(); 2: ext.set_fmp(); 3: ext.set_hs(); default: ext.set_fst(); endcase
    tgt.t_hd = s == 3 ? 20.0 : s == 4 ? 40.0 : 100.0; tgt.tx_idx = 0; tgt.rx_cnt = 0;
    mon.clear(); mon.reset_timing();
    ext.start(); xw(8'hA0, 0, "write address"); xw(8'h5A, 0, "data"); xw(8'h0F, 0, "data");
    ext.restart(); xw(8'hA1, 0, "read address"); xr(0, 8'h3C, "read 1"); xr(1, 8'hA5, "read 2");
    ext.stop();
    ex_s(); ex_a(8'hA0); ex_a(8'h5A); ex_a(8'h0F); ex_sr(); ex_a(8'hA1); ex_a(8'h3C); ex_n_(8'hA5); ex_p();
    check_bus("bus models");
    check(tgt.rx_cnt == 2 && tgt.rx_mem[0] == 8'h5A && tgt.rx_mem[1] == 8'h0F, "data received by the target model");
    check_rng("tLOW of the controller model", mon.low_min, mon.low_max, ext.t_low - 2, ext.t_low + 2);
    check(mon.high_min >= ext.t_high - 2, "tHIGH of the controller model");
  end
  ext.set_fmp(); tgt.t_hd = 100.0;
  // ---- NACK of an address and of a data byte, stretching ----
  tgt.nack_idx = 1; tgt.rx_cnt = 0; tgt.stretch_ns = 1500;
  ext.start(); xw(8'h20, 1, "other address"); ext.stop();
  ext.start(); xw(8'hA0, 0, "address"); check(1, "stretch"); xw(8'h11, 0, "data");
  check(ext.last_stretch < 100.0, "last bit of the byte is not stretched");
  xw(8'h22, 1, "NACKed data"); ext.stop();
  check(mon.low_max > 1500.0, "stretching is seen by the monitor");
  mon.clear(); tgt.reset();
  // ---- misplaced STOP is reported with the number of bits ----
  ext.start(); for (int i = 0; i < 3; i++) ext.bit_io(1'b0, n); ext.stop();
  check(mon.n_ev == 3 && mon.ev[0] == EV_S && mon.ev[1] == (EV_PART | 3) && mon.ev[2] == EV_P,
        "monitor: STOP after three bits");
  mon.clear();
  // ---- two controllers: the wired-AND level decides ----
  fork
    begin ext.start(); ext.wr_byte(8'hFF, n); ext.stop(); end
    begin wait_falls(3, 20, "third bit"); #150 hold_sda = 1; wait_falls(4, 5, "end of the bit"); #50 hold_sda = 0; end
  join
  check(mon.n_ev == 3 && mon.ev[1] == ('h100 | 'hDF), "monitor: bit 5 pulled low by another device");
  mon.clear();
  // ---- Ultra Fast-mode, SMBALERT#, stuck target model ----
  ext.set_ufm();
  ext.start(); ext.wr_byte(8'h74, n); ext.wr_byte(8'h31, n); ext.stop();
  ex_s(); ex_n_(8'h74); ex_n_(8'h31); ex_p(); check_bus("UFm model");
  check_min("UFm model: tHIGH", mon.high_min, 50);
  ext.set_fmp();
  hold_alert = 1; #10 check(smbalert_n === 1'b0, "SMBALERT# pulled low"); hold_alert = 0;
  #10 check(smbalert_n === 1'b1, "SMBALERT# released");
  dev_start(8'h0A, 2);
  #500 c = 8'(sda);
  for (int i = 0; i < 18 && dev_on; i++) begin
    hold_scl = 1; #450 c = {c[6:0], sda}; #50 hold_scl = 0; #500;
  end
  check(c === 8'b0_0_1_0_1_0_1, "stuck target: bits 5-0 of 0x0A, then the released ACK slot");
  check(!dev_on && sda === 1'b1, "stuck target leaves the bus in the ACK slot");
  mon.reset_state();
  // ---- slow edge ----
  t_rise = 120.0; hold_sda = 1; #500 hold_sda = 0; #100 check(sda === 1'b0, "slow edge: still low after 100 ns");
  #40 check(sda === 1'b1, "slow edge: high after 120 ns");
  t_rise = 0.0;
  // ---- odd parity of the APB BFM ----
  check(^{PSELCHK, PSEL} === 1'b1 && ^{PENABLECHK, PENABLE} === 1'b1 && ^{PSTRBCHK, PSTRB} === 1'b1 &&
        ^{PCTRLCHK, PPROT, PWRITE} === 1'b1 && ^{PADDRCHK, PADDR} === 1'b0, "odd parity of the APB check signals");
  mon.reset_state();
endtask

localparam int N_TEST = 74;

function automatic string test_name(input int id); /*verilator no_inline_task*/
  case (id)
    0:  return "self-test of the testbench (no IP needed)";
    1:  return "reset values and outputs during reset";
    2:  return "register access, strobes, EN lock, PSLVERR";
    3:  return "FIFO levels, thresholds, flush and errors";
    4:  return "interrupt status, mask, test and groups";
    5:  return "controller write";
    6:  return "controller read";
    7:  return "controller write-then-read (Sr)";
    8:  return "controller NACK handling, NAKOK, CMD FIFO lock";
    9:  return "controller command errors E1-E9";
    10: return "controller stall and external clock stretching";
    11: return "controller abort";
    12: return "bus timing in Sm, Fm, Fm+";
    13: return "controller Hs-mode";
    14: return "START byte";
    15: return "arbitration, role change, own address";
    16: return "multi-byte commands (CNT) and CXFER";
    17: return "Quick Command, both roles";
    18: return "target receive: slots, masks, Sr";
    19: return "target transmit: TX_REQ, TXFER, LAST, TTX_ACLR";
    20: return "target stretching, NOSTRETCH, TNACK";
    21: return "general call and reserved addresses";
    22: return "10-bit addressing, both roles";
    23: return "Device ID, both roles";
    24: return "target Hs-mode";
    25: return "target arbitration";
    26: return "PEC and block transfers, controller";
    27: return "PEC, target";
    28: return "per-byte ACK control (TACK)";
    29: return "Alert Response Address";
    30: return "ARP";
    31: return "SCL/SDA timeouts, TEXT, CEXT";
    32: return "bus clear and SMBus reset";
    33: return "misplaced START/STOP, bus free without STOP";
    34: return "bus busy, waiting START, BFT limit";
    35: return "glitch filter";
    36: return "DMA: controller write and read";
    37: return "DMA: target, end handshake, CLR, locks";
    38: return "DMA: two channels";
    39: return "soft reset";
    40: return "wake-up with PCLK stopped";
    41: return "loss of I2C_CLK (CLKMON)";
    42: return "BUSMON override";
    43: return "Ultra Fast-mode, controller";
    44: return "Ultra Fast-mode, target";
    45: return "SMBALERT# pin, both roles";
    46: return "waiting START: CTRL_WAIT, CMD_FLUSH, ABORT, BFT = 1, 2, 3";
    47: return "SDA or SCL stuck at START, Sr, STOP; second SCL_TOUT; EN = 0";
    48: return "bus recovery: BC_EARLY, aborts, waiting START, own target";
    49: return "timing corners: SCL_LOW < THD_DAT + 2, tBUF against IDLE_VAL";
    50: return "address corners: 10-bit, NAKOK, Hs code as an address";
    51: return "Quick/Receive Byte with data loaded in advance, ends of TACK.HOLD, TGT_EN = 0";
    52: return "SMBus protocols, Host Notify, Zone Read (or 2.4 with SMBUS_EN = 0)";
    53: return "ARP modes, directed commands, PTA, forbidden addresses";
    54: return "order of status and events, PCLK frequencies, PCLK stop";
    55: return "DMA sweep of BLK, request locks";
    56: return "FIFO read during a flush, SWRST rows, writes with I2C_CLK stopped";
    57: return "DFT pins without effect in the RTL";
    58: return "random traffic, controller";
    59: return "random traffic, target";
    60: return "random traffic, second seed, controller also in Fm+";
    61: return "safety: registers and lock";
    62: return "safety: fault injection table";
    63: return "safety: safe state and recovery";
    64: return "safety: parity inputs, pad monitor, watchdog, clock ratio";
    65: return "safety: no false alarm in functional tests";
    66: return "abort and CMD_ERR right after an ACKed read address";
    67: return "TTX flush on TARB_LOST and TEXT_TOUT, TXFER with NOSTRETCH";
    68: return "states across an Sr and at the end of a transaction (10-bit, Device ID, ARP, PEC)";
    69: return "writes refused while CLKMON.STALL = 1";
    70: return "SWRST clears every status and event, configuration retained";
    71: return "DMA: SEL that counts for the rule of two channels";
    72: return "SMB_ALERT.REQ written while the ARA answer is reported";
    73: return "safety: a fault survives SWRST and is reported once";
    74: return "safety: ID and INFO of the same fault, BUSMON shows the pins";
    default: return "?";
  endcase
endfunction

task automatic run_test(input int id); /*verilator no_inline_task*/
  int unsigned sva0;
  skipped = 0;
  err_at_begin = n_err;
  sva0 = chk.n_fail();
  $display("[%0t] TEST %0d: %s", $time, id, test_name(id));
  case (id)
    0:  t_selftest();
    1:  t_reset();          2:  t_regs();           3:  t_fifo();
    4:  t_intr();           5:  t_ctrl_write();     6:  t_ctrl_read();
    7:  t_ctrl_wr_rd();     8:  t_ctrl_nack();      9:  t_cmd_err();
    10: t_ctrl_stall();     11: t_abort();          12: t_timing();
    13: t_ctrl_hs();        14: t_start_byte();     15: t_arbitration();
    16: t_cnt();            17: t_quick();          18: t_tgt_rx();
    19: t_tgt_tx();         20: t_tgt_stretch();    21: t_general_call();
    22: t_addr10();         23: t_device_id();      24: t_tgt_hs();
    25: t_tgt_arb();        26: t_pec_ctrl();       27: t_pec_tgt();
    28: t_tack();           29: t_ara();            30: t_arp();
    31: t_timeouts();       32: t_bus_clear();      33: t_misplaced();
    34: t_bus_wait();       35: t_glitch();         36: t_dma_ctrl();
    37: t_dma_tgt();        38: t_dma_dual();       39: t_swrst();
    40: t_wakeup();         41: t_clkmon();         42: t_override();
    43: t_ufm_ctrl();       44: t_ufm_tgt();        45: t_alert();
    46: t_cmd_wait();       47: t_line_stuck();     48: t_recovery();
    49: t_timing_corner();  50: t_addr_corner();    51: begin t_quick_tgt(); t_hold_end(); end
    52: t_smb_proto();      53: t_arp_modes();      54: t_clocks();
    55: t_dma_sweep();      56: t_flush_swrst();    57: t_dft();
    58: t_rand_ctrl();      59: t_rand_tgt();
    60: begin seed = seed ^ 32'h5EED_0060; t_rand_ctrl(n_rand / 8, FMP); t_rand_ctrl(n_rand - n_rand / 8); t_rand_tgt(); end
    61: t_sf_regs();        62: t_sf_inject();      63: t_sf_safe();
    64: t_sf_inputs();      65: t_sf_noalarm();
    66: t_rd_addr_abort();  67: t_ttx_flush();      68: t_sr_states();
    69: t_stall_refuse();   70: t_swrst_all();      71: t_dma_sel_rule();
    72: t_alert_race();     73: t_sf_swrst();       74: t_sf_info();
    default: ;
  endcase
  n_err += chk.n_fail() - sva0;
  if (chk.n_fail() != sva0) $display("[%0t]   ERROR: %0d assertion failures in this test", $time, chk.n_fail() - sva0);
  if (ext.tout && id != 0) check(0, "SCL was held low longer than the external controller tolerates");
  if (skipped) begin
    n_skip++;
    $display("[%0t] TEST %0d: SKIPPED (function not present in this configuration)", $time, id);
  end else begin
    n_run++;
    if (n_err == err_at_begin) n_pass++;
    $display("[%0t] TEST %0d: %s", $time, id,
             n_err == err_at_begin ? "PASS" : $sformatf("FAIL (%0d errors)", n_err - err_at_begin));
  end
endtask

// The IP must answer an APB read of VERSION; an empty module does not
task automatic probe_dut(output bit ok); /*verilator no_inline_task*/
  logic [31:0] d;
  logic e;
  int   w;
  int unsigned h;
  h = apb.n_hang;
  hw_reset();
  apb.access(1'b0, A_VERSION, '0, '0, d, e, w);
  ok = (apb.n_hang == h) && !$isunknown(d);
endtask

// +VCD: the dump begins after the self-test and the probe, so it holds only the selected tests.
// Coverage and assertions are left out; the arrays of the scoreboards are not dumped by $dumpvars.
int vcd_lvl;                                      // $dumpvars accepts no automatic variable
task automatic vcd_start(); /*verilator no_inline_task*/
  if ($test$plusargs("VCD") == 0) return;
  if (!$value$plusargs("VCD_LVL=%d", vcd_lvl)) vcd_lvl = 0;
  $dumpfile("tb_top.vcd");
`ifdef VERILATOR
  $dumpvars;
`else
  $dumpvars(1, $root.tb_top, tgt, ext, mon, apb);
  $dumpvars(vcd_lvl, u_dut);
`endif
endtask

initial begin
  bit dut_ok;
  int first, last;
  $timeformat(-6, 3, " us", 12);
  verbose = $test$plusargs("VERBOSE") != 0;
  if (!$value$plusargs("TEST=%d", only_test)) only_test = -1;
  if (!$value$plusargs("FIRST=%d", first))    first = 1;
  if (!$value$plusargs("LAST=%d", last))      last = N_TEST;
  if (only_test >= 0) begin first = only_test; last = only_test; end
  if (!$value$plusargs("SEED=%d", seed))      seed = 1;
  if (!$value$plusargs("NRAND=%d", n_rand))   n_rand = 40;
  $display("tb_top: FIFO_DEPTH=%0d TFIFO_DEPTH=%0d SMBUS_EN=%0d ARP_EN=%0d ASYNC_CLK=%0d DMA_CH=%0d SYNC_STAGES=%0d CG_MODE=%0d SAFETY_LVL=%0d seed=%0d",
           FIFO_DEPTH, TFIFO_DEPTH, SMBUS_EN, ARP_EN, ASYNC_CLK, DMA_CH, SYNC_STAGES, CG_MODE, SAFETY_LVL, seed);
  if ($test$plusargs("FMP") != 0) fsp = FMP;
  if (only_test == 0) vcd_start();
  // the self-test does not depend on the IP: it is left out when only a part of the list is run
  if (first <= 1 || $test$plusargs("SELFTEST") != 0) run_test(0);
  if (n_err != 0) begin
    $display("RESULT: FAIL (the testbench itself is defective, the IP was not tested)");
    $finish;
  end else begin
    probe_dut(dut_ok);
    if (!dut_ok && $test$plusargs("NODUT_RUN") == 0) begin
      $display("--------------------------------------------------------------");
      $display("NO DUT: the module apb_i2c does not answer on the APB (empty module of tb_top.sv?).");
      $display("Tests 1-%0d were NOT run. Compile the RTL with +define+USE_RTL.", N_TEST);
      $display("RESULT: NO DUT");
      $finish;
    end else begin
      chk_on = dut_ok;
      n_run = 0; n_pass = 0;
      no_dut = !dut_ok;
      if (only_test != 0) vcd_start();
      for (int id = (first < 1 ? 1 : first); id <= last && id <= N_TEST; id++) run_test(id);
      cov.report(verbose);
      $display("--------------------------------------------------------------");
      $display("tests run %0d, passed %0d, failed %0d, skipped %0d; checks %0d, errors %0d",
               n_run, n_pass, n_run - n_pass, n_skip, n_chk, n_err);
      // separate calls: %s of a ?: of literals pads to the longest one, and the scripts search the text
      if (!dut_ok)         $display("RESULT: NO DUT");
      else if (only_test == 0) $display("RESULT: PASS");   // only the self-test was asked for
      else if (n_run == 0) $display("RESULT: FAIL (no test was run)");
      else if (n_err == 0) $display("RESULT: PASS");
      else                 $display("RESULT: FAIL");
      $finish;
    end
  end
end

initial begin                                     // global watchdog
  repeat (3000) #1_000_000.0;
  $display("[%0t] RESULT: FAIL (global watchdog)", $time);
  $finish;
end
