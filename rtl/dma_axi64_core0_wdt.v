/////////////////////////////////////////////////////////////////////
////                                                             ////
////  Author: Eyal Hochberg                                      ////
////          eyal@provartec.com                                 ////
////                                                             ////
////  Downloaded from: http://www.opencores.org                  ////
/////////////////////////////////////////////////////////////////////
////                                                             ////
//// Copyright (C) 2010 Provartec LTD                            ////
//// www.provartec.com                                           ////
//// info@provartec.com                                          ////
////                                                             ////
//// This source file may be used and distributed without        ////
//// restriction provided that this copyright statement is not   ////
//// removed from the file and that any derivative work contains ////
//// the original copyright notice and the associated disclaimer.////
////                                                             ////
//// This source file is free software; you can redistribute it  ////
//// and/or modify it under the terms of the GNU Lesser General  ////
//// Public License as published by the Free Software Foundation.////
////                                                             ////
//// This source is distributed in the hope that it will be      ////
//// useful, but WITHOUT ANY WARRANTY; without even the implied  ////
//// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR     ////
//// PURPOSE.  See the GNU Lesser General Public License for more////
//// details. http://www.gnu.org/licenses/lgpl.html              ////
////                                                             ////
/////////////////////////////////////////////////////////////////////
//---------------------------------------------------------
//-- Modified for multi-stage clock gating inference (plain RTL, no clock-gating cell)
//-- Low-power rewrite: watchdog under the core node 'act'
//--   When every channel has ended the counter stays on its reload value, so the core clock can stop (TRM 4.16).
//--   The 3-bit round-robin pointer is outside the core node: it keeps turning while idle, as in the original RTL,
//--   because its position at a channel start decides in which cycle a watchdog timeout is reported.
//---------------------------------------------------------

module dma_axi64_core0_wdt(clk,reset,act,busy,ch_active,rd_burst_start,rd_ch_num,wr_burst_start,wr_ch_num,wdt_timeout,wdt_ch_num);

   parameter                  LO = 3;
   parameter                  HI = `WDT_BITS-LO;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the core
   output                     busy;    //counter runs

   input [7:0]                ch_active;
   input                      rd_burst_start;
   input [2:0]                rd_ch_num;
   input                      wr_burst_start;
   input [2:0]                wr_ch_num;

   output                     wdt_timeout;
   output [2:0]               wdt_ch_num;


   reg [LO-1:0]               counter_lo;
   reg [HI-1:0]               counter_hi;
   reg [2:0]                  wdt_ch_num;
   wire                       current_ch_active;
   wire                       current_burst_start;
   wire                       advance;
   wire                       idle;
   wire                       reload;
   wire                       lo_en;
   wire                       hi_en;


   assign                     idle              = ch_active == 8'd0;
   assign                     current_ch_active = ch_active[wdt_ch_num];

   assign                     current_burst_start =
                              (rd_burst_start & (rd_ch_num == wdt_ch_num)) |
                              (wr_burst_start & (wr_ch_num == wdt_ch_num));

   assign                     advance     = (!current_ch_active) | current_burst_start | wdt_timeout;
   assign                     reload      = advance | idle;
   assign                     wdt_timeout = ({counter_hi, counter_lo} == 'd0);

   always @(posedge clk or posedge reset)
     if (reset)
       wdt_ch_num <= #1 3'd0;
     else if (advance)
       wdt_ch_num <= #1 wdt_ch_num + 1'b1;

   assign                     lo_en = reload ? (~(&counter_lo)) : 1'b1;
   assign                     hi_en = reload ? (~(&counter_hi)) : (counter_lo == 'd0);

   always @(posedge clk or posedge reset)
     if (reset)
       counter_lo <= #1 {LO{1'b1}};
     else if (act)
       if (lo_en)
         counter_lo <= #1 reload ? {LO{1'b1}} : counter_lo - 1'b1;

   always @(posedge clk or posedge reset)
     if (reset)
       counter_hi <= #1 {HI{1'b1}};
     else if (act)
       if (hi_en)
         counter_hi <= #1 reload ? {HI{1'b1}} : counter_hi - 1'b1;

   assign                     busy = lo_en | hi_en;

   `CG_CHECK(act, lo_en | hi_en, "core0_wdt")

endmodule
