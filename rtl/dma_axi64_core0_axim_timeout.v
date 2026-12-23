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
//-- Low-power rewrite: the counter is split; the upper part is clocked only on a borrow of the lower part.
//--   A transfer accepted in its first cycle does not clock the counter at all.
//---------------------------------------------------------

module dma_axi64_core0_axim_timeout(clk,reset,act,VALID,READY,ID,axim_timeout_num,axim_timeout);

   parameter                  LO = 3;
   parameter                  HI = `TIMEOUT_BITS-LO;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the parent unit

   input                      VALID;
   input                      READY;
   input [`CMD_BITS-1:0]      ID;

   output [2:0]               axim_timeout_num;
   output                     axim_timeout;


   reg [LO-1:0]               counter_lo;
   reg [HI-1:0]               counter_hi;
   wire                       lo_en;
   wire                       hi_en;


   assign                     axim_timeout_num = ID[2:0];
   assign                     axim_timeout     = ({counter_hi, counter_lo} == 'd0);

   assign                     lo_en = READY ? (~(&counter_lo)) : 1'b1;
   assign                     hi_en = READY ? (~(&counter_hi)) : (counter_lo == 'd0);

   always @(posedge clk or posedge reset)
     if (reset)
       counter_lo <= #1 {LO{1'b1}};
     else if (act)
       if (VALID)
         if (lo_en)
           counter_lo <= #1 READY ? {LO{1'b1}} : counter_lo - 1'b1;

   always @(posedge clk or posedge reset)
     if (reset)
       counter_hi <= #1 {HI{1'b1}};
     else if (act)
       if (VALID)
         if (hi_en)
           counter_hi <= #1 READY ? {HI{1'b1}} : counter_hi - 1'b1;

   `CG_CHECK(act, VALID, "axim_timeout")

endmodule
