/* verilator lint_off IMPURE */  // the tasks of the testbench are marked no_inline_task
//------------------------------------------------------------------------------
// tb_top : self-checking testbench for the apb_i2c IP (architecture_spec_en, IP 0x0003_0500)
//
//   +TEST=<n>   run only test n              +VERBOSE     print every check
//   +FIRST=<n> +LAST=<n>  range of tests, to run parts of the list in parallel
//   +SEED=<n>   seed of the random tests     +NRAND=<n>   transactions per random test
//   +FMP        functional tests at 1 MHz (Fm+) instead of about 3.3 MHz
//   +VCD        dump tb_top.vcd, from the first selected test on
//   +VCD_LVL=<n>  0: all signals of the IP, 1: ports of the IP and bus only, n: n levels of the IP
//   +SELFTEST   run test 0 first also with +TEST or +FIRST (always run in the full list)
//   +NODUT_RUN  run the tests although no DUT answers
//   +DFT_NETLIST  the DUT is a netlist with inserted DFT logic (10.6): test 57 checks the test mode
//
// The IP is accessed only through its ports. Test plan: docs/testplan.md.
// Without +define+USE_RTL the module apb_i2c below is an EMPTY shell: it exists only so that
// the testbench compiles. With +define+USE_RTL the real RTL must be compiled as well.
//------------------------------------------------------------------------------
`timescale 1ns/1ps

`ifndef USE_RTL
// ---- empty device under test: ports and parameters of chapters 2.3 and 3, no logic ----
module apb_i2c #(
  parameter int           FIFO_DEPTH  = 16,
  parameter int           TFIFO_DEPTH = FIFO_DEPTH,
  parameter int           APB_AW      = 12,
  parameter logic [23:0]  DEVID_RST   = 24'h000000,
  parameter logic [31:0]  VERSION     = 32'h0003_0500,
  parameter logic [127:0] UDID_RST    = 128'h0,
  parameter bit           SMBUS_EN    = 1,
  parameter bit           ARP_EN      = 1,
  parameter bit           ASYNC_CLK   = 1,
  parameter int           DMA_CH      = 2,
  parameter int           SYNC_STAGES = 2,
  parameter int           CG_MODE     = 1,
  parameter int           SAFETY_LVL  = 0
) (
  // APB4 and check signals (3.1)
  input  logic              PCLK, PRESETn, PSEL, PENABLE, PWRITE,
  input  logic [APB_AW-1:0] PADDR,
  input  logic [31:0]       PWDATA,
  input  logic [3:0]        PSTRB,
  input  logic [2:0]        PPROT,
  output logic [31:0]       PRDATA,
  output logic              PREADY, PSLVERR,
  input  logic              PSELCHK, PENABLECHK, PCTRLCHK,
  input  logic [1:0]        PADDRCHK,
  input  logic [3:0]        PWDATACHK,
  input  logic              PSTRBCHK,
  output logic [3:0]        PRDATACHK,
  output logic              PREADYCHK, PSLVERRCHK,
  // I2C bus, UFm, SMBALERT# (3.2)
  input  logic              scl_i, sda_i, smbalert_i,
  output logic              scl_oe_o, sda_oe_o, scl_cs_en_o, hs_mode_o, ufm_pp_en_o, smbalert_oe_o,
  // interrupts (3.3)
  output logic              irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o,
  // DMA channels 0 and 1 (3.4, 3.8)
  output logic              dma_req_o,
  output logic [1:0]        dma_req_type_o,
  input  logic              dma_ack_i,
  input  logic [1:0]        dma_ack_type_i,
  input  logic              dma_end_req_i,
  output logic              dma_end_ack_o,
  output logic              dma1_req_o,
  output logic [1:0]        dma1_req_type_o,
  input  logic              dma1_ack_i,
  input  logic [1:0]        dma1_ack_type_i,
  input  logic              dma1_end_req_i,
  output logic              dma1_end_ack_o,
  // status (3.5)
  output logic [31:0]       status_intr_stat_o,
  output logic              status_bus_busy_o, status_ctrl_active_o, status_ctrl_wait_o,
  output logic              status_ctrl_hold_o, status_tgt_active_o, status_tgt_hold_o,
  output logic [1:0]        status_dma_sel_o, status_dma1_sel_o,
  // I2C clock, wake-up, DFT (3.9, 3.10)
  input  logic              I2C_CLK, I2C_RSTn,
  output logic              wakeup_o,
  input  logic              dft_clk, dft_rst_n, dft_scan_en_i, dft_test_en_i,
  // functional safety (3.11)
  output logic [1:0]        sf_fault_p_o, sf_fault_i_o,
  output logic              sf_safe_o, sf_ce_o, sf_irq_o,
  output logic [4:0]        irq_chk_o,
  output logic              dma_chk_o, dma1_chk_o,
  input  logic              dma_chk_i, dma1_chk_i
);
endmodule
`endif

module tb_top;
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
  parameter int           SAFETY_LVL  = 0;
  // Not the default values: the reset values of DEVID and UDID must follow the parameters
  parameter logic [23:0]  DEVID_RST   = 24'h5A_31C6;
  parameter logic [127:0] UDID_RST    = 128'h9128_0004_1AF4_1100_A53C_0F96_D2E1_7B48;

  // ---- clocks: I2C_CLK = 100 MHz as in the examples of the specification ----
  localparam real TI = 10.0;
  localparam real TP = ASYNC_CLK ? 7.3 : TI;      // with one clock, PCLK is the I2C clock
  real  tp = 7.3;                                 // present PCLK period, changed by some tests

  logic PCLK = 0, I2C_CLK = 0, PRESETn = 0, I2C_RSTn = 0;
  bit   pclk_run = 1, i2c_clk_run = 1;            // a clock always stops at 0
  initial tp = TP;
  always #(tp/2.0) if (pclk_run    || PCLK)    PCLK    = ~PCLK;
  always #(TI/2.0) if (i2c_clk_run || I2C_CLK) I2C_CLK = ~I2C_CLK;

  // ---- APB ----
  logic        PSEL, PENABLE, PWRITE, PREADY, PSLVERR;
  logic [11:0] PADDR;
  logic [31:0] PWDATA, PRDATA;
  logic [3:0]  PSTRB;
  logic [2:0]  PPROT;
  logic        PSELCHK, PENABLECHK, PCTRLCHK, PSTRBCHK;
  logic [1:0]  PADDRCHK;
  logic [3:0]  PWDATACHK, PRDATACHK;
  logic        PREADYCHK, PSLVERRCHK;

  // ---- I2C bus. Every device only pulls low, so the wired-AND needs no tri-state net and
  //      behaves in the same way in Verilator (2-state) and Questa. In UFm the pads of the IP
  //      are push-pull (3.2): the level is the same, only the rise time disappears. ----
  logic scl = 1, sda = 1, smbalert_n;
  logic scl_oe_o, sda_oe_o, scl_cs_en_o, hs_mode_o, ufm_pp_en_o, smbalert_oe_o;
  logic tgt_scl, tgt_sda, ext_scl, ext_sda;
  logic hold_scl = 0, hold_sda = 0;               // a defective or stretching device
  logic dev_sda = 0;                              // target stuck in the middle of a byte
  logic hold_alert = 0;                           // another device pulls SMBALERT#
  logic glitch_scl = 0, glitch_sda = 0;           // spikes seen only by the IP
  logic cut_sda = 0;                              // the SDA output of the IP is disconnected
  real  t_rise = 0.0;                             // rise time of the open-drain bus

  // Signals that the test tasks write reach the IP and the bus through explicit processes and not
  // through assign: the tasks are not inlined (Verilator would generate 200 MB of code), and then
  // a write from a task does not trigger combinational logic in that simulator.
  logic scl_low_w = 0, sda_low_w = 0;
  always begin
    scl_low_w = (scl_oe_o === 1'b1) | tgt_scl | ext_scl | hold_scl;
    sda_low_w = (sda_oe_o === 1'b1 && !cut_sda) | tgt_sda | ext_sda | hold_sda | dev_sda;
    @(scl_oe_o or sda_oe_o or cut_sda or tgt_scl or tgt_sda or ext_scl or ext_sda or
      hold_scl or hold_sda or dev_sda);
  end

  task automatic rise_wait(input bit is_scl); /*verilator no_inline_task*/     // ends early when the line is pulled again
    real t0;
    t0 = $realtime;
    if (ufm_pp_en_o !== 1'b1)
      while (($realtime - t0) < t_rise && !(is_scl ? scl_low_w : sda_low_w)) #1;
  endtask
  always @(scl_low_w) begin
    if (scl_low_w) scl = 1'b0;
    else begin
      if (t_rise > 0) rise_wait(1);
      if (!scl_low_w) scl = 1'b1;
    end
  end
  always @(sda_low_w) begin
    if (sda_low_w) sda = 1'b0;
    else begin
      if (t_rise > 0) rise_wait(0);
      if (!sda_low_w) sda = 1'b1;
    end
  end
  logic scl_i = 1, sda_i = 1;
  always begin
    scl_i = scl ^ glitch_scl; sda_i = sda ^ glitch_sda;
    @(scl or sda or glitch_scl or glitch_sda);
  end
  always begin
    smbalert_n = ~((smbalert_oe_o === 1'b1) | hold_alert);
    @(smbalert_oe_o or hold_alert);
  end

  // ---- interrupts, DMA, status, DFT, safety ----
  logic        irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o, wakeup_o;
  logic [1:0]  dma_req, dma_ack = 0, dma_end_req = 0, dma_end_ack;
  logic [3:0]  dma_rtype, dma_atype = 0;          // two bits per channel
  logic [1:0]  dma_chk_bad = 0;                   // wrong parity on the DMA inputs
  logic [1:0]  dma_pe_exp  = 0;                   // this cycle of end_req is a parity error, for the checker
  logic [31:0] status_intr_stat_o;
  logic        status_bus_busy_o, status_ctrl_active_o, status_ctrl_wait_o, status_ctrl_hold_o;
  logic        status_tgt_active_o, status_tgt_hold_o;
  logic [1:0]  status_dma_sel_o, status_dma1_sel_o;
  // connected to no logic in the RTL (3.10); normal operation: 0, 1, 0, 0
  logic        dft_clk = 0, dft_rst_n = 1, dft_scan_en_i = 0, dft_test_en_i = 0;
  logic [1:0]  sf_fault_p_o, sf_fault_i_o;
  logic        sf_safe_o, sf_ce_o, sf_irq_o, dma_chk_o, dma1_chk_o;
  logic [4:0]  irq_chk_o;
  logic        dma_chk_i, dma1_chk_i, presetn_d = 0, i2c_rstn_d = 0;
  logic [3:0]  dft_d = 4'b0100;                   // {dft_clk, dft_rst_n, dft_scan_en_i, dft_test_en_i}
  logic [1:0]  dma_ack_d = 0, dma_end_req_d = 0;
  logic [3:0]  dma_atype_d = 0;
  // Tasks change these inputs 0.1 ns after a clock edge
  always begin
    dma_ack_d = dma_ack; dma_atype_d = dma_atype; dma_end_req_d = dma_end_req;
    dma_chk_i  = ~^{dma_ack[0], dma_atype[1:0], dma_end_req[0]} ^ dma_chk_bad[0];
    dma1_chk_i = ~^{dma_ack[1], dma_atype[3:2], dma_end_req[1]} ^ dma_chk_bad[1];
    @(dma_ack or dma_atype or dma_end_req or dma_chk_bad);
  end
  always begin
    presetn_d = PRESETn; i2c_rstn_d = I2C_RSTn;
    dft_d = {dft_clk, dft_rst_n, dft_scan_en_i, dft_test_en_i};
    @(PRESETn or I2C_RSTn or dft_clk or dft_rst_n or dft_scan_en_i or dft_test_en_i);
  end

  // ---- device under test ----
  apb_i2c #(
    .FIFO_DEPTH(FIFO_DEPTH), .TFIFO_DEPTH(TFIFO_DEPTH), .DEVID_RST(DEVID_RST),
    .UDID_RST(UDID_RST), .SMBUS_EN(SMBUS_EN), .ARP_EN(ARP_EN), .ASYNC_CLK(ASYNC_CLK),
    .DMA_CH(DMA_CH), .SYNC_STAGES(SYNC_STAGES), .CG_MODE(CG_MODE), .SAFETY_LVL(SAFETY_LVL)
  ) u_dut (
    .PCLK, .PRESETn(presetn_d), .PSEL, .PENABLE, .PWRITE, .PADDR, .PWDATA, .PSTRB, .PPROT,
    .PRDATA, .PREADY, .PSLVERR,
    .PSELCHK, .PENABLECHK, .PCTRLCHK, .PADDRCHK, .PWDATACHK, .PSTRBCHK,
    .PRDATACHK, .PREADYCHK, .PSLVERRCHK,
    .scl_i, .scl_oe_o, .sda_i, .sda_oe_o, .scl_cs_en_o, .hs_mode_o, .ufm_pp_en_o,
    .smbalert_i(smbalert_n), .smbalert_oe_o,
    .irq_o, .irq_ctrl_o, .irq_tgt_o, .irq_err_o,
    .dma_req_o(dma_req[0]),  .dma_req_type_o(dma_rtype[1:0]),  .dma_ack_i(dma_ack_d[0]),
    .dma_ack_type_i(dma_atype_d[1:0]),
    .dma_end_req_i(dma_end_req_d[0]),  .dma_end_ack_o(dma_end_ack[0]),
    .dma1_req_o(dma_req[1]), .dma1_req_type_o(dma_rtype[3:2]), .dma1_ack_i(dma_ack_d[1]),
    .dma1_ack_type_i(dma_atype_d[3:2]),
    .dma1_end_req_i(dma_end_req_d[1]), .dma1_end_ack_o(dma_end_ack[1]),
    .I2C_CLK(ASYNC_CLK ? I2C_CLK : 1'b0), .I2C_RSTn(ASYNC_CLK ? i2c_rstn_d : 1'b1),
    .wakeup_o,
    .dft_clk(dft_d[3]), .dft_rst_n(dft_d[2]), .dft_scan_en_i(dft_d[1]), .dft_test_en_i(dft_d[0]),
    .status_intr_stat_o, .status_bus_busy_o, .status_ctrl_active_o, .status_ctrl_wait_o,
    .status_ctrl_hold_o, .status_tgt_active_o, .status_tgt_hold_o,
    .status_dma_sel_o, .status_dma1_sel_o,
    .sf_fault_p_o, .sf_fault_i_o, .sf_safe_o, .sf_ce_o, .sf_irq_o, .irq_chk_o,
    .dma_chk_o, .dma1_chk_o, .dma_chk_i, .dma1_chk_i
  );

  bit chk_on = 0;                                 // the assertions are enabled once an IP answers

  // ---- verification components ----
  apb_master_bfm apb (
    .PCLK, .PSEL, .PENABLE, .PWRITE, .PADDR, .PWDATA, .PSTRB, .PPROT, .PRDATA, .PREADY, .PSLVERR,
    .PSELCHK, .PENABLECHK, .PCTRLCHK, .PADDRCHK, .PWDATACHK, .PSTRBCHK);
  i2c_target_bfm     tgt (.scl, .sda, .scl_drv(tgt_scl), .sda_drv(tgt_sda));
  i2c_controller_bfm ext (.scl, .sda, .scl_drv(ext_scl), .sda_drv(ext_sda));
  i2c_bus_monitor    mon (.scl, .sda, .dut_scl_oe(scl_oe_o), .dut_sda_oe(sda_oe_o));
  apb_i2c_checker #(.ASYNC_CLK(ASYNC_CLK), .DMA_CH(DMA_CH), .SAFETY_LVL(SAFETY_LVL)) chk (.*);
  i2c_tb_cov #(.FIFO_DEPTH(FIFO_DEPTH), .TFIFO_DEPTH(TFIFO_DEPTH), .SMBUS_EN(SMBUS_EN),
               .ARP_EN(ARP_EN), .ASYNC_CLK(ASYNC_CLK), .DMA_CH(DMA_CH), .SAFETY_LVL(SAFETY_LVL)) cov (
    .PCLK, .PRESETn, .PSEL, .PENABLE, .PWRITE, .PADDR, .PWDATA, .PSTRB, .PRDATA, .PREADY, .PSLVERR,
    .status_intr_stat_o, .status_ctrl_active_o, .status_tgt_active_o, .hs_mode_o, .wakeup_o,
    .dma_req, .dma_rtype, .dma_ack, .dma_atype, .dma_end_req, .status_dma_sel_o, .status_dma1_sel_o,
    .last_rw(mon.last_rw), .ext_mode(ext.mode), .tp);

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
  // ---- transmitting target that is stuck in the middle of a byte (4.21.1): it shifts one bit at
  //      each SCL fall and leaves the bus only when it samples a NACK in the 9th pulse ----
  bit         dev_on = 0;
  logic [7:0] dev_byte = 0;
  int         dev_pos = 0;                        // bit on the bus: 0 = MSB ... 7 = LSB, 8 = ACK
  always @(negedge scl) if (dev_on) begin
    dev_pos = (dev_pos == 8) ? 0 : dev_pos + 1;
    #50 if (dev_on) dev_sda = (dev_pos == 8) ? 1'b0 : ~dev_byte[(7 - dev_pos) & 7];
  end
  always @(posedge scl) if (dev_on && dev_pos == 8) begin
    #20 if (sda === 1'b1) begin dev_on = 0; dev_sda = 0; end
  end
  always @(posedge sda) if (dev_on && scl === 1'b1) dev_on = 0;   // a STOP resets it as well
  task automatic dev_start(input logic [7:0] b, input int pos); /*verilator no_inline_task*/
    dev_byte = b; dev_pos = pos; dev_on = 1; dev_sda = ~b[7 - pos];
  endtask
  // ---- edges of the outputs of the IP, counted since the last hw_reset() ----
  int n_cs_en = 0, n_scl_oe = 0, n_sda_oe = 0;
  always @(posedge scl_cs_en_o) n_cs_en++;
  always @(posedge scl_oe_o)    n_scl_oe++;
  always @(posedge sda_oe_o)    n_sda_oe++;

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
  bit          no_dut = 0;                        // +NODUT_RUN with an empty DUT
  localparam int MAX_PRINT = 40;                  // errors printed per test without +VERBOSE

  // time limit in ns; without an IP every wait would run into its limit
  function automatic real lim_ns(input real us); /*verilator no_inline_task*/
    return (no_dut && us > 1.0) ? 1000.0 : us * 1000.0;
  endfunction

  function automatic void check(input bit ok, input string msg); /*verilator no_inline_task*/
    n_chk++;
    if (!ok) begin
      n_err++;
      if (verbose || n_err - err_at_begin <= MAX_PRINT) $display("[%0t]   ERROR: %s", $time, msg);
      if (!verbose && n_err - err_at_begin == MAX_PRINT)
        $display("            further errors of this test are only counted (+VERBOSE prints them)");
    end else if (verbose) $display("[%0t]   ok: %s", $time, msg);
  endfunction

  function automatic void check_eq(input string msg, input logic [31:0] got, input logic [31:0] exp); /*verilator no_inline_task*/
    check(got === exp, $sformatf("%s: got 0x%08h, expected 0x%08h", msg, got, exp));
  endfunction

  function automatic void check_rng(input string msg, input real got_min, input real got_max,
                                    input real lo, input real hi); /*verilator no_inline_task*/
    check(got_min >= lo - 0.5 && got_max <= hi + 0.5,
          $sformatf("%s: measured %0.1f .. %0.1f ns, allowed %0.1f .. %0.1f ns",
                    msg, got_min, got_max, lo, hi));
  endfunction

  // random numbers that are the same in every simulator
  int unsigned seed = 1;
  function automatic int unsigned rnd(input int unsigned n); /*verilator no_inline_task*/   // 0 .. n-1
    seed = seed * 32'd1103515245 + 32'd12345;
    return (seed >> 8) % n;
  endfunction

  function automatic void check_min(input string msg, input real got, input real lo); /*verilator no_inline_task*/
    check(got >= lo - 0.5 && got < 1e8,           // 1e9 = nothing was measured
          $sformatf("%s: measured %0.1f ns, minimum %0.1f ns", msg, got, lo));
  endfunction

  // ==========================================================================
  // APB access
  // ==========================================================================
  // write / read with an expected PSLVERR
  task automatic wr_x(input logic [11:0] a, input logic [31:0] d, input logic [3:0] strb,
                      input logic exp_err); /*verilator no_inline_task*/
    logic [31:0] r; logic e; int w;
    apb.access(1'b1, a, d, strb, r, e, w);
    check(e === exp_err, $sformatf("PSLVERR of write 0x%03h = 0x%08h: got %b, expected %b", a, d, e, exp_err));
  endtask
  task automatic rd_x(input logic [11:0] a, output logic [31:0] d, input logic exp_err); /*verilator no_inline_task*/
    logic e; int w;
    apb.access(1'b0, a, '0, '0, d, e, w);
    check(e === exp_err, $sformatf("PSLVERR of read 0x%03h: got %b, expected %b", a, e, exp_err));
  endtask
  task automatic wr(input logic [11:0] a, input logic [31:0] d); /*verilator no_inline_task*/
    wr_x(a, d, 4'hF, 1'b0);
  endtask
  task automatic rd(input logic [11:0] a, output logic [31:0] d); /*verilator no_inline_task*/
    rd_x(a, d, 1'b0);
  endtask
  task automatic rd_eq(input logic [11:0] a, input logic [31:0] exp, input string msg); /*verilator no_inline_task*/
    logic [31:0] d;
    rd(a, d);
    check_eq(msg, d, exp);
  endtask
  task automatic rd_bits(input logic [11:0] a, input logic [31:0] mask, input logic [31:0] exp,
                         input string msg); /*verilator no_inline_task*/
    logic [31:0] d;
    rd(a, d);
    check((d & mask) === exp, $sformatf("%s: reg 0x%03h = 0x%08h, bits 0x%08h expected 0x%08h",
                                        msg, a, d, mask, exp));
  endtask
  // poll until (reg & mask) == val, at most us microseconds
  task automatic poll(input logic [11:0] a, input logic [31:0] mask, input logic [31:0] val,
                      input real us, input string msg); /*verilator no_inline_task*/
    logic [31:0] d;
    real t0;
    t0 = $realtime;
    rd(a, d);
    while ((d & mask) !== val && ($realtime - t0) < lim_ns(us)) begin
      repeat (4) @(posedge PCLK);
      rd(a, d);
    end
    check((d & mask) === val, $sformatf("%s: timeout after %0.0f us, reg 0x%03h = 0x%08h, bits 0x%08h expected 0x%08h",
                                        msg, us, a, d, mask, val));
  endtask
  task automatic wait_ev(input logic [31:0] ev, input real us, input string msg); /*verilator no_inline_task*/
    poll(A_INTR_STAT, ev, ev, us, msg);
  endtask
  task automatic clr_ev(); /*verilator no_inline_task*/
    wr(A_INTR_STAT, EVENT_MASK);
  endtask

  // ==========================================================================
  // Reset and initialization (6.1, 6.2)
  // ==========================================================================
  logic [31:0] cfg = 0;                           // configuration bits of CTRL (4:0)
  localparam int DS = SYNC_STAGES - 2;            // 6.2: correction for SYNC3 = 1

  // Speed of the functional tests: FST, or FMP with +FMP. ip_init(s) with an explicit speed
  // is used where the timing itself is checked
  int fsp   = FST;
  int cur_s = FST;                                // speed set by the last ip_init()

  function automatic int lat(input int spklen); /*verilator no_inline_task*/   // 4.2
    return spklen + SYNC_STAGES + 1;
  endfunction
  function automatic int spk(input int s); /*verilator no_inline_task*/ return (s == UFM || s == FST) ? 1 : 5; endfunction   // SPKLEN_FS
  function automatic int scl_low (input int s); /*verilator no_inline_task*/ return (s == UFM ? 10 : s == FST ? 16 - DS : (s == SM ? 500 : s == FM ? 135 : 50) - DS); endfunction
  function automatic int scl_high(input int s); /*verilator no_inline_task*/ return (s == UFM ? 2 : s == FST ? 6 - DS : (s == SM ? 490 : s == FM ? 100 : 34) - DS); endfunction
  function automatic int thd_sta (input int s); /*verilator no_inline_task*/ return  s == SM ? 400 : s == FM ? 60  : s == UFM ? 5 : s == FST ? 14 : 26; endfunction
  function automatic int tsu_sta (input int s); /*verilator no_inline_task*/ return  s == SM ? 470 : s == FM ? 60  : s == UFM ? 5 : s == FST ? 14 : 26; endfunction
  function automatic int tsu_sto (input int s); /*verilator no_inline_task*/ return  s == SM ? 400 : s == FM ? 60  : s == UFM ? 5 : s == FST ? 14 : 26; endfunction
  function automatic int t_buf   (input int s); /*verilator no_inline_task*/ return  s == SM ? 470 : s == FM ? 130 : s == UFM ? 8 : s == FST ? 20 : 50; endfunction
  function automatic int thd_dat (input int s); /*verilator no_inline_task*/ return  s == UFM ? 1 : (s == FST ? 3 : s == FMP ? 10 : 30) - DS; endfunction
  function automatic int tsu_dat (input int s); /*verilator no_inline_task*/ return  s == SM ? 125 : s == FM ? 40  : s == UFM ? 1 : s == FST ? 5 : 17; endfunction
  // longer than the longest phase with SCL = SDA = 1 inside a transfer, so as not to end it
  function automatic int busidle (input int s); /*verilator no_inline_task*/ return  s == SM ? 700 : s == FM ? 150 : s == FMP ? 100 : 60; endfunction

  // times that follow the speed of the bus, in ns
  function automatic real bit_ns(); /*verilator no_inline_task*/  return (2 * lat(spk(fsp)) + scl_low(fsp) + scl_high(fsp)) * TI; endfunction
  function automatic real t_sda(); /*verilator no_inline_task*/   return fsp == FST ? 120.0 : 250.0; endfunction   // SCL fall -> middle of the low phase, SDA of the IP is stable
  function automatic real t_mid_h(); /*verilator no_inline_task*/ return fsp == FST ? 40.0 : 100.0; endfunction    // SCL rise -> inside the high phase
  function automatic real t_hdb(); /*verilator no_inline_task*/   return fsp == FST ? 40.0 : 100.0; endfunction    // data hold time of the external devices

  // long enough for a START that the IP should not send: IDLE_VAL, tBUF and two bits
  task automatic quiet(); /*verilator no_inline_task*/
    #((busidle(fsp) + t_buf(fsp)) * TI + 2.0 * bit_ns() + 200.0);
  endtask

  task automatic bfm_speed(input int s); /*verilator no_inline_task*/          // external devices
    if (s == FST) ext.set_fst(); else ext.set_fmp();
    tgt.t_hd = (s == FST) ? 40.0 : 100.0;
  endtask

  bit  sf_all = 0;                                // every safety mechanism on, no fault expected
  bit  sf_on  = 0;

  task automatic hw_reset(); /*verilator no_inline_task*/
    if (sf_on) begin                              // R35: nothing was reported since sf_enable()
      rd_bits(A_SF_FSTAT, 32'h0007_FFFF, 0, "R35: no false alarm in SF_FSTAT");
      sf_on = 0;
    end
    PRESETn = 0; I2C_RSTn = 0;
    pclk_run = 1; i2c_clk_run = 1; tp = TP;
    hold_scl = 0; hold_sda = 0; glitch_on = 0; glitch_scl = 0; glitch_sda = 0;
    stuck_on = 0; stuck_rel = 0; stuck_cnt = 0;
    dev_on = 0; dev_sda = 0; hold_alert = 0; cut_sda = 0; t_rise = 0.0;
    dft_clk = 0; dft_rst_n = 1; dft_scan_en_i = 0; dft_test_en_i = 0;
    dma_ack = 0; dma_end_req = 0; dma_atype = 0; dma_chk_bad = 0; dma_pe_exp = 0;
    cfg = 0;
    tgt.reset(); tgt.en = 0; tgt.addr = 7'h50;
    ext.reset();
    bfm_speed(fsp);
    #110;                                         // longer than half of the slowest PCLK period
    @(posedge PCLK);    #0.1 PRESETn  = 1;
    @(posedge I2C_CLK); #0.1 I2C_RSTn = 1;
    repeat (10) @(posedge PCLK);
    #50 mon.reset_state(); mon.reset_timing();
    ex_n = 0; trx_n = 0; et_n = 0; n_cs_en = 0; n_scl_oe = 0; n_sda_oe = 0;
  endtask

  // Hardware reset, then everything of 6.2 except the enable
  task automatic ip_init(input int sp = -1); /*verilator no_inline_task*/
    int s;
    s = sp < 0 ? fsp : sp;
    cur_s = s;
    hw_reset();
    bfm_speed(s);
    wr(A_TIM_SCL, {16'(scl_high(s)), 16'(scl_low(s))});
    wr(A_TIM_STA, {16'(tsu_sta(s)),  16'(thd_sta(s))});
    wr(A_TIM_STO, {16'(t_buf(s)),    16'(tsu_sto(s))});
    wr(A_TIM_DAT, {16'(tsu_dat(s)),  16'(thd_dat(s))});
    wr(A_FILTER,  32'h0000_0100 | spk(s));
    if (s == UFM) wr(A_UFMCFG, 32'h1);
    wr(A_BUSIDLE, busidle(s));                    // 50 us in the standard; shortened to save time
    if (sf_all) sf_enable();
  endtask

  task automatic cfg_sync(); /*verilator no_inline_task*/                      // the last write is effective in the I2C part
    poll(A_STATUS, ST_CFG_BUSY, 0, 5, "CFG_BUSY returns to 0");
    repeat (8) @(posedge I2C_CLK);
    repeat (8) @(posedge PCLK);
  endtask

  task automatic ip_enable(input logic [31:0] c); /*verilator no_inline_task*/
    cfg = c;
    wr(A_CTRL, cfg);
    cfg_sync();
    poll(A_STATUS, ST_BUS_BUSY, 0, 50, "bus idle after enable");
    clr_ev();
    wr(A_CSTAT, C_ALL);
    mon.clear();
  endtask

  task automatic ctrl_cmd(input logic [31:0] bits); /*verilator no_inline_task*/
    wr(A_CTRL, cfg | bits);
  endtask

  // events of the I2C part have reached INTR_STAT (4.13.5)
  task automatic settle(); /*verilator no_inline_task*/
    #300;
  endtask

  // ==========================================================================
  // Controller role
  // ==========================================================================
  task automatic cmd(input logic [31:0] c); /*verilator no_inline_task*/
    poll(A_STATUS, ST_CMD_FULL, 0, 2000, "space in the CMD FIFO");
    wr(A_CMD, c);
  endtask

  // End of a transfer that must finish with CMPL, then check CSTAT
  task automatic wait_cmpl(input real us, input logic [31:0] exp_cstat, input string msg); /*verilator no_inline_task*/
    wait_ev(I_CMPL, us, {msg, ": CMPL"});
    rd_eq(A_CSTAT, exp_cstat, {msg, ": CSTAT"});
    // R27: CTRL_ACTIVE returns to 0 after the events, not together with them
    poll(A_STATUS, ST_CTRL_ACT, 0, 2, {msg, ": CTRL_ACTIVE = 0 after CMPL"});
  endtask

  // Collect n CRX entries into crx[]
  logic [31:0] crx [0:511];
  task automatic crx_collect(input int n, input real us, input string msg); /*verilator no_inline_task*/
    logic [31:0] s;
    real t0;
    int  k;
    t0 = $realtime; k = 0;
    while (k < n && ($realtime - t0) < lim_ns(us)) begin
      rd(A_STATUS, s);
      if ((s & ST_CRX_EMPTY) != 0) repeat (4) @(posedge PCLK);
      else begin
        rd(A_CRXDATA, crx[k]);
        k++;
      end
    end
    check(k == n, $sformatf("%s: %0d of %0d CRX entries received", msg, k, n));
    while (k < n) begin crx[k] = 'x; k++; end
  endtask

  // ---- expected bus sequence ----
  function automatic void ex_add(input int e); /*verilator no_inline_task*/  ex[ex_n] = e; ex_n++; endfunction
  function automatic void ex_s(); /*verilator no_inline_task*/  ex_add(EV_S);  endfunction
  function automatic void ex_sr(); /*verilator no_inline_task*/ ex_add(EV_SR); endfunction
  function automatic void ex_p(); /*verilator no_inline_task*/  ex_add(EV_P);  endfunction
  function automatic void ex_a(input logic [7:0] d); /*verilator no_inline_task*/ ex_add({24'h0, d});       endfunction  // byte + ACK
  function automatic void ex_n_(input logic [7:0] d); /*verilator no_inline_task*/ ex_add({23'h0, 1'b1, d}); endfunction // byte + NACK

  function automatic string ev_str(input int e); /*verilator no_inline_task*/
    case (1'b1)
      e == EV_S:           return "S";
      e == EV_SR:          return "Sr";
      e == EV_P:           return "P";
      (e & EV_PART) != 0:  return $sformatf("(%0d bits)", e & 'hF);
      default:             return $sformatf("%02h%s", e & 'hFF, (e & 'h100) != 0 ? "/N" : "/A");
    endcase
  endfunction

  task automatic check_bus(input string msg); /*verilator no_inline_task*/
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
  task automatic wait_bus(input int n, input int k, input real us, input string msg); /*verilator no_inline_task*/
    real t0;
    int  f0;
    t0 = $realtime;
    while (mon.n_ev < n && ($realtime - t0) < lim_ns(us)) #5;
    f0 = mon.n_fall;
    while (mon.n_fall < f0 + k && ($realtime - t0) < lim_ns(us)) #5;
    check(mon.n_ev >= n && mon.n_fall >= f0 + k, {msg, ": bus activity reached the expected point"});
  endtask

  // wait until SCL has fallen n times since mon.clear(). In a transfer that starts from an idle
  // bus, fall 9*b + 1 begins byte b and fall 9*b + 9 begins its ACK bit
  task automatic wait_falls(input int n, input real us, input string msg); /*verilator no_inline_task*/
    real t0;
    t0 = $realtime;
    while (mon.n_fall < n && ($realtime - t0) < lim_ns(us)) #2;
    check(mon.n_fall >= n, $sformatf("%s: SCL fall %0d reached", msg, n));
  endtask

  // wait for a level on SCL, bounded
  task automatic wait_scl(input logic lvl, input real us, input string msg); /*verilator no_inline_task*/
    real t0;
    t0 = $realtime;
    while (scl !== lvl && ($realtime - t0) < lim_ns(us)) #1;
    check(scl === lvl, $sformatf("%s: SCL = %b", msg, lvl));
  endtask

  // ==========================================================================
  // Target role
  // ==========================================================================
  function automatic void et_add(input logic [31:0] e); /*verilator no_inline_task*/ et[et_n] = e; et_n++; endfunction

  task automatic trx_drain(); /*verilator no_inline_task*/                     // everything that is in TRX now
    logic [31:0] s;
    rd(A_STATUS, s);
    while ((s & ST_TRX_EMPTY) === 0 && trx_n < 512) begin
      rd(A_TRXDATA, trx[trx_n]);
      trx_n++;
      rd(A_STATUS, s);
    end
  endtask
  task automatic trx_until_end(input real us); /*verilator no_inline_task*/    // drain until an end entry was read
    real t0;
    int  k;
    bit  done;
    t0 = $realtime; done = 0; k = trx_n;
    while (!done && ($realtime - t0) < lim_ns(us)) begin
      trx_drain();
      for (; k < trx_n; k++) if ((trx[k] & 32'h300) === TG_END) done = 1;
      if (!done) repeat (8) @(posedge PCLK);
    end
    check(done, "TRX: end entry (TAG = 10) received");
  endtask
  task automatic check_trx(input string msg); /*verilator no_inline_task*/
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
  task automatic xw(input logic [7:0] d, input logic exp_nack, input string msg); /*verilator no_inline_task*/
    logic n;
    ext.wr_byte(d, n);
    check(n === exp_nack, $sformatf("%s: byte 0x%02h %s, expected %s", msg, d,
                                    n ? "NACKed" : "ACKed", exp_nack ? "NACK" : "ACK"));
  endtask
  task automatic xr(input logic nack, input logic [7:0] exp, input string msg); /*verilator no_inline_task*/
    logic [7:0] d;
    ext.rd_byte(nack, d);
    check(d === exp, $sformatf("%s: read byte 0x%02h, expected 0x%02h", msg, d, exp));
  endtask

  // Safety: open the lock and set up every mechanism (6.28), CTRL.EN = 0
  task automatic sf_enable(); /*verilator no_inline_task*/
    real n;
    n = 256.0 * TP / TI;
    wr(A_SF_KEY,    SF_KEY_OPEN);
    wr(A_SF_FSTAT,  '1);
    wr(A_SF_STAT,   32'hD);
    wr(A_SF_WDG,    32'h0000_0100);               // 655 us
    // more than LAT + 2 and less than the SCL low phase (12.6.7): 36 cycles in Fm+, 12 in FST
    wr(A_SF_PAD,    cur_s == FST ? 32'h0000_0C0C : 32'h0000_0C24);
    wr(A_SF_CLK,    32'd256);
    wr(A_SF_CLKLIM, {16'($rtoi(n * 1.02) + 4), 16'($rtoi(n * 0.98) - 3)});
    wr(A_SF_CTRL,   SFC_APB | SFC_DMA | SFC_BUS | SFC_PAD | SFC_WDG | SFC_CLK);
    cfg_sync();
    sf_on = 1;
  endtask

  // Software side of a target read (6.11): wait for TX_REQ, drain TRX, load n bytes
  logic [31:0] ttx [0:63];
  task automatic serve_tx(input int n, input string msg); /*verilator no_inline_task*/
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
  `include "tests_ufm.svh"
  `include "tests_alert.svh"
  `include "tests_wait.svh"
  `include "tests_corner.svh"
  `include "tests_random.svh"
  `include "tests_safety.svh"
  `include "tests_v35.svh"
  `include "test_list.svh"

endmodule
