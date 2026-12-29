/* verilator lint_off IMPURE */  // the tasks of the testbench are marked no_inline_task
//------------------------------------------------------------------------------
// apb_master_bfm : APB4 requester with the check signals of APB5 (3.1.1).
//   access() may be called from several processes (CPU thread, DMAC threads);
//   a ticket lock serves them in order.
//   chk_err selects the check bits that are inverted during the next access:
//   [0] PSEL [1] PENABLE [2] PCTRL [4:3] PADDR [8:5] PWDATA [9] PSTRB
//------------------------------------------------------------------------------
`timescale 1ns/1ps
module apb_master_bfm #(parameter int WAIT_MAX = 6000) (
  input  logic        PCLK,
  output logic        PSEL,
  output logic        PENABLE,
  output logic        PWRITE,
  output logic [11:0] PADDR,
  output logic [31:0] PWDATA,
  output logic [3:0]  PSTRB,
  output logic [2:0]  PPROT,
  input  logic [31:0] PRDATA,
  input  logic        PREADY,
  input  logic        PSLVERR,
  output logic        PSELCHK,
  output logic        PENABLECHK,
  output logic        PCTRLCHK,
  output logic [1:0]  PADDRCHK,
  output logic [3:0]  PWDATACHK,
  output logic        PSTRBCHK
);
  int unsigned ticket = 0, serving = 0;
  int unsigned n_hang = 0;      // accesses that never got PREADY = 1
  logic [9:0]  chk_err = '0;    // used by one access, then cleared
  logic [9:0]  bad     = '0;
  bit          bad_idle = 0;    // wrong PSELCHK while PSEL = 0

  // access() changes q_* shortly after the clock edge; this process copies them to the ports. An
  // explicit process, and not assign, because Verilator does not see a write from a task that is
  // not inlined as a trigger of combinational logic.
  localparam realtime SKEW = 0.1ns;
  logic        q_sel = 0, q_en = 0, q_wr = 0;
  logic [11:0] q_addr = '0;
  logic [31:0] q_wdata = '0;
  logic [3:0]  q_strb = '0;
  logic [2:0]  q_prot = '0;
  always begin
    PSEL = q_sel; PENABLE = q_en; PWRITE = q_wr; PADDR = q_addr; PWDATA = q_wdata;
    PSTRB = q_strb; PPROT = q_prot;
    // odd parity: ones in the group plus the check bit are odd
    PSELCHK    = ~q_sel ^ bad[0] ^ (bad_idle & ~q_sel);
    PENABLECHK = ~q_en ^ bad[1];
    PCTRLCHK   = ~^{q_prot, q_wr} ^ bad[2];
    PADDRCHK   = {~^q_addr[11:8], ~^q_addr[7:0]} ^ bad[4:3];
    PWDATACHK  = {~^q_wdata[31:24], ~^q_wdata[23:16], ~^q_wdata[15:8], ~^q_wdata[7:0]} ^ bad[8:5];
    PSTRBCHK   = ~^q_strb ^ bad[9];
    @(q_sel or q_en or q_wr or q_addr or q_wdata or q_strb or q_prot or bad or bad_idle);
  end

  task automatic access(input  logic        we,
                        input  logic [11:0] addr,
                        input  logic [31:0] wdata,
                        input  logic [3:0]  strb,
                        output logic [31:0] rdata,
                        output logic        slverr,
                        output int          waits); /*verilator no_inline_task*/
    int unsigned my;
    int          lim;
    my = ticket;
    ticket++;
    while (my != serving) @(posedge PCLK);
    lim = (n_hang > 2) ? 4 : WAIT_MAX;      // a dead DUT must not cost simulation time
    @(posedge PCLK);
    #(SKEW);
    q_sel = 1'b1; q_en = 1'b0; q_wr = we; q_addr = addr;
    q_wdata = we ? wdata : '0;
    q_strb  = we ? strb  : '0;              // AMBA: PSTRB must be 0 on a read
    q_prot  = 3'(my);                       // every protection level is accepted
    bad     = chk_err;
    chk_err = '0;
    @(posedge PCLK);
    #(SKEW) q_en = 1'b1;
    waits = 0;
    @(posedge PCLK);
    while (PREADY !== 1'b1 && waits < lim) begin
      waits++;
      @(posedge PCLK);
    end
    if (PREADY !== 1'b1) begin
      n_hang++;
      if (n_hang <= 3)
        $display("[%0t]   ERROR: APB %s 0x%03h: PREADY not 1 after %0d wait states",
                 $time, we ? "write" : "read", addr, waits);
    end
    rdata  = PRDATA;
    slverr = PSLVERR;
    #(SKEW) q_sel = 1'b0; q_en = 1'b0; q_wr = 1'b0; q_strb = '0; bad = '0;
    serving++;
  endtask

endmodule
