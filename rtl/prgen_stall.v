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
//-- Low-power rewrite: leaf 'count' under the parent node 'act'
//---------------------------------------------------------

module prgen_stall(clk,reset,act,din,stall,dout,pend);

   parameter                  DEPTH   = 1;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the parent unit

   input                      din;
   input                      stall;
   output                     dout;
   output                     pend;

   reg [DEPTH-1:0]            count;
   wire                       pend;
   wire                       count_en;


   assign                     pend     = (|count);
   assign                     dout     = (din | pend) & (~stall);
   assign                     count_en = stall ? din : pend;

   always @(posedge clk or posedge reset)
     if (reset)
       count <= #1 {DEPTH{1'b0}};
     else if (act)
       if (count_en)
         count <= #1 stall ? count + 1'b1 : count - 1'b1;

   `CG_CHECK(act, count_en, "prgen_stall")

endmodule
