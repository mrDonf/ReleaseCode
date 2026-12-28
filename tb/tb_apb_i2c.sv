//------------------------------------------------------------------------------
// tb_apb_i2c : self-checking testbench for the apb_i2c IP (architecture_spec_en 2.9)
//
//   +TEST=<n>   run only test n          +VERBOSE   print every passed check
//   +VCD        dump tb_apb_i2c.vcd
//
// The IP is accessed only through its ports. See README.md for the test plan.
//------------------------------------------------------------------------------
`timescale 1ns/1ps
module tb_apb_i2c;
  import i2c_tb_pkg::*;

  // ---- configuration of the IP (2.3) ----
  parameter int           FIFO_DEPTH  = 16;
  parameter int           TFIFO_DEPTH = 16;
  parameter bit           SMBUS_EN    = 1;
  parameter bit           ARP_EN      = 1;
  parameter bit           ASYNC_CLK   = 1;
  parameter int           DMA_CH      = 2;
  parameter int           SYNC_STAGES = 2;
  parameter int           CG_MODE     = 1;
  // Not the default values: the reset values of DEVID and UDID must follow the parameters
  parameter logic [23:0]  DEVID_RST   = 24'h5A_31C6;
  parameter logic [127:0] UDID_RST    = 128'h9128_0004_1AF4_1100_A53C_0F96_D2E1_7B48;

  // ---- clocks: I2C_CLK = 100 MHz as in the examples of the specification ----
  localparam real TI = 10.0;
  parameter  real TP = ASYNC_CLK ? 7.3 : TI;      // with one clock, PCLK is the I2C clock

  logic PCLK = 0, I2C_CLK = 0, PRESETn = 0, I2C_RSTn = 0;
  bit   pclk_run = 1, i2c_clk_run = 1;            // a clock always stops at 0
  always #(TP/2.0) if (pclk_run    || PCLK)    PCLK    = ~PCLK;
  always #(TI/2.0) if (i2c_clk_run || I2C_CLK) I2C_CLK = ~I2C_CLK;

  // ---- APB ----
  logic        PSEL, PENABLE, PWRITE, PREADY, PSLVERR;
  logic [11:0] PADDR;
  logic [31:0] PWDATA, PRDATA;
  logic [3:0]  PSTRB;
  logic [2:0]  PPROT;
  logic [3:0]  PRDATACHK;
  logic        PREADYCHK, PSLVERRCHK;

  // ---- I2C bus: open drain with pull-up (3.2) ----
  tri1  scl, sda;
  logic scl_oe_o, sda_oe_o, scl_cs_en_o, hs_mode_o;
  logic hold_scl = 0, hold_sda = 0;               // a defective or stretching device
  logic glitch_scl = 0, glitch_sda = 0;           // spikes seen only by the IP
  assign scl = scl_oe_o ? 1'b0 : 1'bz;
  assign sda = sda_oe_o ? 1'b0 : 1'bz;
  assign scl = hold_scl ? 1'b0 : 1'bz;
  assign sda = hold_sda ? 1'b0 : 1'bz;
  wire  scl_i = scl ^ glitch_scl;
  wire  sda_i = sda ^ glitch_sda;

  // ---- interrupts, DMA, status, safety ----
  logic        irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o, wakeup_o;
  logic [1:0]  dma_req, dma_ack = 0, dma_end_req = 0, dma_end_ack;
  logic [1:0]  dma_rtype [0:1];
  logic [1:0]  dma_atype [0:1];
  logic [31:0] status_intr_stat_o;
  logic        status_bus_busy_o, status_ctrl_active_o, status_ctrl_hold_o;
  logic        status_tgt_active_o, status_tgt_hold_o;
  logic [1:0]  status_dma_sel_o, status_dma1_sel_o;
  logic [1:0]  sf_fault_p_o, sf_fault_i_o;
  logic        sf_safe_o, sf_ce_o, sf_irq_o, dma_chk_o, dma1_chk_o;
  logic [4:0]  irq_chk_o;
  initial begin dma_atype[0] = 0; dma_atype[1] = 0; end

  // ---- device under test ----
  apb_i2c #(
    .FIFO_DEPTH(FIFO_DEPTH), .TFIFO_DEPTH(TFIFO_DEPTH), .DEVID_RST(DEVID_RST),
    .UDID_RST(UDID_RST), .SMBUS_EN(SMBUS_EN), .ARP_EN(ARP_EN), .ASYNC_CLK(ASYNC_CLK),
    .DMA_CH(DMA_CH), .SYNC_STAGES(SYNC_STAGES), .CG_MODE(CG_MODE), .SAFETY_LVL(0)
  ) u_dut (
    .PCLK, .PRESETn, .PSEL, .PENABLE, .PWRITE, .PADDR, .PWDATA, .PSTRB, .PPROT,
    .PRDATA, .PREADY, .PSLVERR,
    .PSELCHK(1'b0), .PENABLECHK(1'b0), .PCTRLCHK(1'b0), .PADDRCHK(2'b0),
    .PWDATACHK(4'b0), .PSTRBCHK(1'b0), .PRDATACHK, .PREADYCHK, .PSLVERRCHK,
    .scl_i, .scl_oe_o, .sda_i, .sda_oe_o, .scl_cs_en_o, .hs_mode_o,
    .irq_o, .irq_ctrl_o, .irq_tgt_o, .irq_err_o,
    .dma_req_o(dma_req[0]),  .dma_req_type_o(dma_rtype[0]),  .dma_ack_i(dma_ack[0]),
    .dma_ack_type_i(dma_atype[0]),
    .dma_end_req_i(dma_end_req[0]),  .dma_end_ack_o(dma_end_ack[0]),
    .dma1_req_o(dma_req[1]), .dma1_req_type_o(dma_rtype[1]), .dma1_ack_i(dma_ack[1]),
    .dma1_ack_type_i(dma_atype[1]),
    .dma1_end_req_i(dma_end_req[1]), .dma1_end_ack_o(dma_end_ack[1]),
    .I2C_CLK(ASYNC_CLK ? I2C_CLK : 1'b0), .I2C_RSTn(ASYNC_CLK ? I2C_RSTn : 1'b1),
    .wakeup_o, .dft_test_mode_i(1'b0), .dft_scan_en_i(1'b0),
    .status_intr_stat_o, .status_bus_busy_o, .status_ctrl_active_o, .status_ctrl_hold_o,
    .status_tgt_active_o, .status_tgt_hold_o, .status_dma_sel_o, .status_dma1_sel_o,
    .sf_fault_p_o, .sf_fault_i_o, .sf_safe_o, .sf_ce_o, .sf_irq_o, .irq_chk_o,
    .dma_chk_o, .dma1_chk_o, .dma_chk_i(1'b0), .dma1_chk_i(1'b0)
  );

  // ---- verification components ----
  apb_master_bfm apb (.*);
  i2c_target_bfm     tgt (.scl(scl), .sda(sda));
  i2c_controller_bfm ext (.scl(scl), .sda(sda));
  i2c_bus_monitor    mon (.scl(scl), .sda(sda), .dut_scl_oe(scl_oe_o), .dut_sda_oe(sda_oe_o));
  apb_i2c_checker #(.ASYNC_CLK(ASYNC_CLK), .DMA_CH(DMA_CH)) chk (
    .dma_req_type({dma_rtype[1], dma_rtype[0]}), .*);

  // ---- SDA stuck low, released after stuck_rel SCL falling edges (0 = never) ----
  bit stuck_on = 0;
  int stuck_rel = 0, stuck_cnt = 0;
  always @(negedge scl) if (stuck_on) begin
    stuck_cnt++;
    if (stuck_cnt == stuck_rel) begin
      #50 hold_sda = 0;
      stuck_on = 0;
    end
  end
  // ---- 40 ns spikes on scl_i and sda_i in every SCL phase, away from the real edges ----
  bit glitch_on = 0;
  int n_glitch = 0;
  always @(scl) if (glitch_on) begin
    if (scl === 1'b1) #150; else #300;
    if (glitch_on) begin
      n_glitch++;
      if (n_glitch[1]) glitch_scl = 1; else glitch_sda = 1;
      #40;
      glitch_scl = 0; glitch_sda = 0;
    end
  end
  int n_cs_en = 0;                                // rising edges of scl_cs_en_o
  always @(posedge scl_cs_en_o) n_cs_en++;

  // ---- scoreboards: expected bus events, received and expected TRX entries ----
  int          ex  [0:1023];
  int          ex_n = 0;
  logic [31:0] trx [0:511];
  int          trx_n = 0;
  logic [31:0] et  [0:511];
  int          et_n = 0;

  // ==========================================================================
  // Reporting
  // ==========================================================================
  int unsigned n_err = 0, n_chk = 0, err_at_begin = 0;
  int          n_run = 0, n_pass = 0, n_skip = 0;
  int          only_test = -1;
  bit          verbose = 0, skipped = 0;

  function automatic void check(input bit ok, input string msg);
    n_chk++;
    if (!ok) begin
      n_err++;
      $display("[%0t]   ERROR: %s", $time, msg);
    end else if (verbose) $display("[%0t]   ok: %s", $time, msg);
  endfunction

  function automatic void check_eq(input string msg, input logic [31:0] got, input logic [31:0] exp);
    check(got === exp, $sformatf("%s: got 0x%08h, expected 0x%08h", msg, got, exp));
  endfunction

  function automatic void check_rng(input string msg, input real got_min, input real got_max,
                                    input real lo, input real hi);
    check(got_min >= lo - 0.5 && got_max <= hi + 0.5,
          $sformatf("%s: measured %0.1f .. %0.1f ns, allowed %0.1f .. %0.1f ns",
                    msg, got_min, got_max, lo, hi));
  endfunction

  function automatic void check_min(input string msg, input real got, input real lo);
    check(got >= lo - 0.5 && got < 1e8,           // 1e9 = nothing was measured
          $sformatf("%s: measured %0.1f ns, minimum %0.1f ns", msg, got, lo));
  endfunction

  // ==========================================================================
  // APB access
  // ==========================================================================
  // write / read with an expected PSLVERR
  task automatic wr_x(input logic [11:0] a, input logic [31:0] d, input logic [3:0] strb,
                      input logic exp_err);
    logic [31:0] r; logic e; int w;
    apb.access(1'b1, a, d, strb, r, e, w);
    check(e === exp_err, $sformatf("PSLVERR of write 0x%03h = 0x%08h: got %b, expected %b", a, d, e, exp_err));
  endtask
  task automatic rd_x(input logic [11:0] a, output logic [31:0] d, input logic exp_err);
    logic e; int w;
    apb.access(1'b0, a, '0, '0, d, e, w);
    check(e === exp_err, $sformatf("PSLVERR of read 0x%03h: got %b, expected %b", a, e, exp_err));
  endtask
  task automatic wr(input logic [11:0] a, input logic [31:0] d);
    wr_x(a, d, 4'hF, 1'b0);
  endtask
  task automatic rd(input logic [11:0] a, output logic [31:0] d);
    rd_x(a, d, 1'b0);
  endtask
  task automatic rd_eq(input logic [11:0] a, input logic [31:0] exp, input string msg);
    logic [31:0] d;
    rd(a, d);
    check_eq(msg, d, exp);
  endtask
  task automatic rd_bits(input logic [11:0] a, input logic [31:0] mask, input logic [31:0] exp,
                         input string msg);
    logic [31:0] d;
    rd(a, d);
    check((d & mask) === exp, $sformatf("%s: reg 0x%03h = 0x%08h, bits 0x%08h expected 0x%08h",
                                        msg, a, d, mask, exp));
  endtask
  // poll until (reg & mask) == val, at most us microseconds
  task automatic poll(input logic [11:0] a, input logic [31:0] mask, input logic [31:0] val,
                      input real us, input string msg);
    logic [31:0] d;
    real t0;
    t0 = $realtime;
    rd(a, d);
    while ((d & mask) !== val && ($realtime - t0) < us * 1000.0) begin
      repeat (4) @(posedge PCLK);
      rd(a, d);
    end
    check((d & mask) === val, $sformatf("%s: timeout after %0.0f us, reg 0x%03h = 0x%08h, bits 0x%08h expected 0x%08h",
                                        msg, us, a, d, mask, val));
  endtask
  task automatic wait_ev(input logic [31:0] ev, input real us, input string msg);
    poll(A_INTR_STAT, ev, ev, us, msg);
  endtask
  task automatic clr_ev();
    wr(A_INTR_STAT, EVENT_MASK);
  endtask

  // ==========================================================================
  // Reset and initialization (6.1, 6.2)
  // ==========================================================================
  logic [31:0] cfg = 0;                           // configuration bits of CTRL (4:0)
  localparam int DS = SYNC_STAGES - 2;            // 6.2: correction for SYNC3 = 1

  function automatic int lat(input int spklen);   // 4.2
    return spklen + SYNC_STAGES + 1;
  endfunction
  function automatic int scl_low (input int s); return (s == SM ? 500 : s == FM ? 135 : 50) - DS; endfunction
  function automatic int scl_high(input int s); return (s == SM ? 490 : s == FM ? 100 : 34) - DS; endfunction
  function automatic int thd_sta (input int s); return  s == SM ? 400 : s == FM ? 60  : 26; endfunction
  function automatic int tsu_sta (input int s); return  s == SM ? 470 : s == FM ? 60  : 26; endfunction
  function automatic int tsu_sto (input int s); return  s == SM ? 400 : s == FM ? 60  : 26; endfunction
  function automatic int t_buf   (input int s); return  s == SM ? 470 : s == FM ? 130 : 50; endfunction
  function automatic int thd_dat (input int s); return (s == FMP ? 10 : 30) - DS; endfunction
  function automatic int tsu_dat (input int s); return  s == SM ? 125 : s == FM ? 40  : 17; endfunction

  task automatic hw_reset();
    PRESETn = 0; I2C_RSTn = 0;
    pclk_run = 1; i2c_clk_run = 1;
    hold_scl = 0; hold_sda = 0; glitch_on = 0; glitch_scl = 0; glitch_sda = 0;
    stuck_on = 0; stuck_rel = 0; stuck_cnt = 0;
    dma_ack = 0; dma_end_req = 0; dma_atype[0] = 0; dma_atype[1] = 0;
    cfg = 0;
    tgt.reset(); tgt.en = 0; tgt.addr = 7'h50;
    ext.reset();
    #200;
    @(posedge PCLK);    PRESETn  <= 1;
    @(posedge I2C_CLK); I2C_RSTn <= 1;
    repeat (10) @(posedge PCLK);
    #100 mon.reset_state(); mon.reset_timing();
    ex_n = 0; trx_n = 0; et_n = 0; n_cs_en = 0;
  endtask

  // Hardware reset, then everything of 6.2 except the enable
  task automatic ip_init(input int s = FMP);
    hw_reset();
    wr(A_TIM_SCL, {16'(scl_high(s)), 16'(scl_low(s))});
    wr(A_TIM_STA, {16'(tsu_sta(s)),  16'(thd_sta(s))});
    wr(A_TIM_STO, {16'(t_buf(s)),    16'(tsu_sto(s))});
    wr(A_TIM_DAT, {16'(tsu_dat(s)),  16'(thd_dat(s))});
    wr(A_FILTER,  32'h0000_0105);
    // longer than the longest SCL-high phase of the bus; shortened to save time
    wr(A_BUSIDLE, s == SM ? 32'd1000 : 32'd300);
  endtask

  task automatic cfg_sync();                      // the last write is effective in the I2C part
    poll(A_STATUS, ST_CFG_BUSY, 0, 5, "CFG_BUSY returns to 0");
    repeat (8) @(posedge I2C_CLK);
    repeat (8) @(posedge PCLK);
  endtask

  task automatic ip_enable(input logic [31:0] c);
    cfg = c;
    wr(A_CTRL, cfg);
    cfg_sync();
    poll(A_STATUS, ST_BUS_BUSY, 0, 50, "bus idle after enable");
    clr_ev();
    wr(A_CSTAT, C_ALL);
    mon.clear();
  endtask

  task automatic ctrl_cmd(input logic [31:0] bits);
    wr(A_CTRL, cfg | bits);
  endtask

  // events of the I2C part have reached INTR_STAT (4.13.5)
  task automatic settle();
    #600;
  endtask

  // ==========================================================================
  // Controller role
  // ==========================================================================
  task automatic cmd(input logic [31:0] c);
    poll(A_STATUS, ST_CMD_FULL, 0, 2000, "space in the CMD FIFO");
    wr(A_CMD, c);
  endtask

  // End of a transfer that must finish with CMPL, then check CSTAT
  task automatic wait_cmpl(input real us, input logic [31:0] exp_cstat, input string msg);
    wait_ev(I_CMPL, us, {msg, ": CMPL"});
    rd_eq(A_CSTAT, exp_cstat, {msg, ": CSTAT"});
    // R27: CTRL_ACTIVE returns to 0 after the events, not together with them
    poll(A_STATUS, ST_CTRL_ACT, 0, 2, {msg, ": CTRL_ACTIVE = 0 after CMPL"});
  endtask

  // Collect n CRX entries into crx[]
  logic [31:0] crx [0:511];
  task automatic crx_collect(input int n, input real us, input string msg);
    logic [31:0] s;
    real t0;
    int  k;
    t0 = $realtime; k = 0;
    while (k < n && ($realtime - t0) < us * 1000.0) begin
      rd(A_STATUS, s);
      if (s & ST_CRX_EMPTY) repeat (4) @(posedge PCLK);
      else begin
        rd(A_CRXDATA, crx[k]);
        k++;
      end
    end
    check(k == n, $sformatf("%s: %0d of %0d CRX entries received", msg, k, n));
    while (k < n) begin crx[k] = 'x; k++; end
  endtask

  // ---- expected bus sequence ----
  function automatic void ex_add(input int e);  ex[ex_n] = e; ex_n++; endfunction
  function automatic void ex_s();  ex_add(EV_S);  endfunction
  function automatic void ex_sr(); ex_add(EV_SR); endfunction
  function automatic void ex_p();  ex_add(EV_P);  endfunction
  function automatic void ex_a(input logic [7:0] d); ex_add({24'h0, d});       endfunction  // byte + ACK
  function automatic void ex_n_(input logic [7:0] d); ex_add({23'h0, 1'b1, d}); endfunction // byte + NACK

  function automatic string ev_str(input int e);
    case (1'b1)
      e == EV_S:           return "S";
      e == EV_SR:          return "Sr";
      e == EV_P:           return "P";
      (e & EV_PART) != 0:  return $sformatf("(%0d bits)", e & 'hF);
      default:             return $sformatf("%02h%s", e & 'hFF, (e & 'h100) != 0 ? "/N" : "/A");
    endcase
  endfunction

  task automatic check_bus(input string msg);
    bit ok;
    string g, x;
    #100;
    ok = (mon.n_ev == ex_n);
    for (int i = 0; i < ex_n && i < mon.n_ev; i++) if (mon.ev[i] != ex[i]) ok = 0;
    g = ""; x = "";
    if (!ok) begin
      for (int i = 0; i < mon.n_ev && i < 48; i++) g = {g, " ", ev_str(mon.ev[i])};
      for (int i = 0; i < ex_n && i < 48; i++)     x = {x, " ", ev_str(ex[i])};
    end
    check(ok, $sformatf("%s: bus sequence\n      got     :%s\n      expected:%s", msg, g, x));
    mon.clear();
    ex_n = 0;
  endtask

  // wait until the monitor has seen n events, then k more falling edges of SCL
  task automatic wait_bus(input int n, input int k, input real us, input string msg);
    real t0;
    int  f0;
    t0 = $realtime;
    while (mon.n_ev < n && ($realtime - t0) < us * 1000.0) #10;
    f0 = mon.n_fall;
    while (mon.n_fall < f0 + k && ($realtime - t0) < us * 1000.0) #10;
    check(mon.n_ev >= n && mon.n_fall >= f0 + k, {msg, ": bus activity reached the expected point"});
  endtask

  // wait for a level on SCL, bounded
  task automatic wait_scl(input logic lvl, input real us, input string msg);
    real t0;
    t0 = $realtime;
    while (scl !== lvl && ($realtime - t0) < us * 1000.0) #1;
    check(scl === lvl, $sformatf("%s: SCL = %b", msg, lvl));
  endtask

  // ==========================================================================
  // Target role
  // ==========================================================================
  function automatic void et_add(input logic [31:0] e); et[et_n] = e; et_n++; endfunction

  task automatic trx_drain();                     // everything that is in TRX now
    logic [31:0] s;
    rd(A_STATUS, s);
    while ((s & ST_TRX_EMPTY) === 0 && trx_n < 512) begin
      rd(A_TRXDATA, trx[trx_n]);
      trx_n++;
      rd(A_STATUS, s);
    end
  endtask
  task automatic trx_until_end(input real us);    // drain until an end entry was read
    real t0;
    int  k;
    bit  done;
    t0 = $realtime; done = 0; k = trx_n;
    while (!done && ($realtime - t0) < us * 1000.0) begin
      trx_drain();
      for (; k < trx_n; k++) if ((trx[k] & 32'h300) === TG_END) done = 1;
      if (!done) repeat (8) @(posedge PCLK);
    end
    check(done, "TRX: end entry (TAG = 10) received");
  endtask
  task automatic check_trx(input string msg);
    bit ok;
    string g, x;
    ok = (trx_n == et_n);
    for (int i = 0; i < et_n && i < trx_n; i++) if (trx[i] !== et[i]) ok = 0;
    g = ""; x = "";
    if (!ok) begin
      for (int i = 0; i < trx_n && i < 40; i++) g = {g, $sformatf(" %03h", trx[i])};
      for (int i = 0; i < et_n  && i < 40; i++) x = {x, $sformatf(" %03h", et[i])};
    end
    check(ok, $sformatf("%s: TRX entries {PEC,TAG,DATA}\n      got     :%s\n      expected:%s", msg, g, x));
    trx_n = 0; et_n = 0;
  endtask

  // external controller: byte with an expected ACK level (0 = ACK)
  task automatic xw(input logic [7:0] d, input logic exp_nack, input string msg);
    logic n;
    ext.wr_byte(d, n);
    check(n === exp_nack, $sformatf("%s: byte 0x%02h %s, expected %s", msg, d,
                                    n ? "NACKed" : "ACKed", exp_nack ? "NACK" : "ACK"));
  endtask
  task automatic xr(input logic nack, input logic [7:0] exp, input string msg);
    logic [7:0] d;
    ext.rd_byte(nack, d);
    check(d === exp, $sformatf("%s: read byte 0x%02h, expected 0x%02h", msg, d, exp));
  endtask

  // Software side of a target read (6.11): wait for TX_REQ, drain TRX, load n bytes
  logic [31:0] ttx [0:63];
  task automatic serve_tx(input int n, input string msg);
    wait_ev(I_TX_REQ, 100, {msg, ": TX_REQ"});
    rd_bits(A_STATUS, ST_TGT_HOLD | ST_TGT_RW | ST_TGT_ACT, ST_TGT_HOLD | ST_TGT_RW | ST_TGT_ACT,
            {msg, ": STATUS while the target stretches"});
    check(status_tgt_hold_o === 1'b1, {msg, ": status_tgt_hold_o = 1"});
    check(scl === 1'b0 && scl_oe_o === 1'b1, {msg, ": SCL is held by the IP"});
    trx_drain();
    wr(A_INTR_STAT, I_TX_REQ);
    for (int i = 0; i < n; i++) wr(A_TTXDATA, ttx[i]);
  endtask

  // ==========================================================================
  // Tests
  // ==========================================================================
  `include "tests_regs.svh"
  `include "tests_ctrl.svh"
  `include "tests_tgt.svh"
  `include "tests_smbus.svh"
  `include "tests_error.svh"
  `include "tests_dma.svh"
  `include "tests_sys.svh"

  localparam int N_TEST = 42;

  task automatic run_test(input int id);
    string name;
    int unsigned sva0;
    skipped = 0;
    err_at_begin = n_err;
    sva0 = chk.n_fail();
    case (id)
      1:  name = "reset values and outputs during reset";
      2:  name = "register access, strobes, EN lock, PSLVERR";
      3:  name = "FIFO levels, thresholds, flush and errors";
      4:  name = "interrupt status, mask, test and groups";
      5:  name = "controller write";
      6:  name = "controller read";
      7:  name = "controller write-then-read (Sr)";
      8:  name = "controller NACK handling, NAKOK, CMD FIFO lock";
      9:  name = "controller command errors E1-E9";
      10: name = "controller stall and external clock stretching";
      11: name = "controller abort";
      12: name = "bus timing in Sm, Fm, Fm+";
      13: name = "controller Hs-mode";
      14: name = "START byte";
      15: name = "arbitration, role change, own address";
      16: name = "multi-byte commands (CNT) and CXFER";
      17: name = "Quick Command, both roles";
      18: name = "target receive: slots, masks, Sr";
      19: name = "target transmit: TX_REQ, TXFER, LAST, TTX_ACLR";
      20: name = "target stretching, NOSTRETCH, TNACK";
      21: name = "general call and reserved addresses";
      22: name = "10-bit addressing, both roles";
      23: name = "Device ID, both roles";
      24: name = "target Hs-mode";
      25: name = "target arbitration";
      26: name = "PEC and block transfers, controller";
      27: name = "PEC, target";
      28: name = "per-byte ACK control (TACK)";
      29: name = "Alert Response Address";
      30: name = "ARP";
      31: name = "SCL/SDA timeouts, TEXT, CEXT";
      32: name = "bus clear and SMBus reset";
      33: name = "misplaced START/STOP, bus free without STOP";
      34: name = "bus busy, waiting START, BFT limit";
      35: name = "glitch filter";
      36: name = "DMA: controller write and read";
      37: name = "DMA: target, end handshake, CLR, locks";
      38: name = "DMA: two channels";
      39: name = "soft reset";
      40: name = "wake-up with PCLK stopped";
      41: name = "loss of I2C_CLK (CLKMON)";
      42: name = "BUSMON override";
      default: name = "?";
    endcase
    $display("[%0t] TEST %0d: %s", $time, id, name);
    case (id)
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
      default: ;
    endcase
    n_err += chk.n_fail() - sva0;
    if (ext.tout) check(0, "SCL was held low longer than the external controller tolerates");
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

  initial begin
    $timeformat(-6, 3, " us", 12);
    verbose = $test$plusargs("VERBOSE");
    if ($test$plusargs("VCD")) begin
      $dumpfile("tb_apb_i2c.vcd");
      $dumpvars;
    end
    if (!$value$plusargs("TEST=%d", only_test)) only_test = -1;
    for (int id = 1; id <= N_TEST; id++)
      if (only_test < 0 || only_test == id) run_test(id);
    $display("--------------------------------------------------------------");
    $display("tests run %0d, passed %0d, failed %0d, skipped %0d; checks %0d, errors %0d",
             n_run, n_pass, n_run - n_pass, n_skip, n_chk, n_err);
    $display("RESULT: %s", (n_err == 0 && n_run > 0) ? "PASS" : "FAIL");
    $finish;
  end

  initial begin                                   // global watchdog
    #(200_000_000.0);
    $display("[%0t] RESULT: FAIL (global watchdog)", $time);
    $finish;
  end

endmodule
