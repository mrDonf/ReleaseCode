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
//-- Low-power rewrite: leaf {outs, stall} on change; timeout counter split, upper part clocked on a borrow only
//---------------------------------------------------------

module dma_axi64_core0_ch_outs(clk,reset,act,busy,cmd,clr,outs_max,outs,outs_empty,stall,timeout);

   parameter                  LO = 3;
   parameter                  HI = `TIMEOUT_BITS-LO;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the channel
   output                     busy;

   input                      cmd;
   input                      clr;
   input [`OUT_BITS-1:0]      outs_max;
   output [`OUT_BITS-1:0]     outs;
   output                     outs_empty;
   output                     stall;
   output                     timeout;


   reg [`OUT_BITS-1:0]        outs;
   reg                        stall;
   reg [LO-1:0]               counter_lo;
   reg [HI-1:0]               counter_hi;
   wire                       stall_nxt;
   wire                       outs_en;
   wire                       cnt_act;
   wire                       lo_en;
   wire                       hi_en;


   assign                     outs_empty = outs == 'd0;

   assign                     stall_nxt  = (|outs_max) ? (outs >= outs_max) : stall;
   assign                     outs_en    = (cmd ^ clr) | (stall_nxt ^ stall);

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          outs  <= #1 'd0;
          stall <= #1 1'b0;
       end
     else if (act)
       if (outs_en)
         begin
            outs  <= #1 outs + cmd - clr;
            stall <= #1 stall_nxt;
         end


   assign                     timeout = ({counter_hi, counter_lo} == 'd0);

   assign                     cnt_act = clr | (~outs_empty);
   assign                     lo_en   = clr ? (~(&counter_lo)) : 1'b1;
   assign                     hi_en   = clr ? (~(&counter_hi)) : (counter_lo == 'd0);

   always @(posedge clk or posedge reset)
     if (reset)
       counter_lo <= #1 {LO{1'b1}};
     else if (act)
       if (cnt_act)
         if (lo_en)
           counter_lo <= #1 clr ? {LO{1'b1}} : counter_lo - 1'b1;

   always @(posedge clk or posedge reset)
     if (reset)
       counter_hi <= #1 {HI{1'b1}};
     else if (act)
       if (cnt_act)
         if (hi_en)
           counter_hi <= #1 clr ? {HI{1'b1}} : counter_hi - 1'b1;


   assign                     busy = outs_en | cnt_act;

   `CG_CHECK(act, busy, "ch_outs")

endmodule
