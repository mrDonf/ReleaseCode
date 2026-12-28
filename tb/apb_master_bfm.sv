//------------------------------------------------------------------------------
// apb_master_bfm : APB4 requester. access() may be called from several processes
//                  (CPU thread, DMAC threads); a ticket lock serves them in order.
//------------------------------------------------------------------------------
`timescale 1ns/1ps
module apb_master_bfm #(parameter int WAIT_MAX = 5000) (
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
  input  logic        PSLVERR
);
  int unsigned ticket = 0, serving = 0;
  int unsigned n_hang = 0;      // accesses that never got PREADY = 1

  initial begin
    PSEL = 0; PENABLE = 0; PWRITE = 0; PADDR = '0; PWDATA = '0; PSTRB = '0; PPROT = '0;
  end

  task automatic access(input  logic        we,
                        input  logic [11:0] addr,
                        input  logic [31:0] wdata,
                        input  logic [3:0]  strb,
                        output logic [31:0] rdata,
                        output logic        slverr,
                        output int          waits);
    int unsigned my;
    my = ticket;
    ticket++;
    while (my != serving) @(posedge PCLK);
    @(posedge PCLK);
    PSEL <= 1'b1; PENABLE <= 1'b0; PWRITE <= we; PADDR <= addr;
    PWDATA <= we ? wdata : '0;
    PSTRB  <= we ? strb  : '0;              // AMBA: PSTRB must be 0 on a read
    @(posedge PCLK);
    PENABLE <= 1'b1;
    waits = 0;
    @(posedge PCLK);
    while (PREADY !== 1'b1 && waits < WAIT_MAX) begin
      waits++;
      @(posedge PCLK);
    end
    if (PREADY !== 1'b1) begin
      n_hang++;
      $display("[%0t] ERROR: APB %s 0x%03h: PREADY not 1 after %0d wait states",
               $time, we ? "write" : "read", addr, waits);
    end
    rdata  = PRDATA;
    slverr = PSLVERR;
    PSEL <= 1'b0; PENABLE <= 1'b0; PWRITE <= 1'b0; PSTRB <= '0;
    serving++;
  endtask

endmodule
