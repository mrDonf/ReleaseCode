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
//-- Low-power rewrite: the operand pipeline is loaded only in the cycle after an operand changed ('en')
//---------------------------------------------------------

module prgen_min3(clk,reset,act,en,a,b,c,min);

   parameter                  WIDTH = 8;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the parent unit
   input                      en;      //a, b or c changed

   input [WIDTH-1:0]          a;
   input [WIDTH-1:0]          b;
   input [WIDTH-1:0]          c;

   output [WIDTH-1:0]         min;

   wire [WIDTH-1:0]           min_ab_pre;
   reg [WIDTH-1:0]            min_ab;
   reg [WIDTH-1:0]            min_c;


   prgen_min2 #(WIDTH) min2_ab(
                               .a(a),
                               .b(b),
                               .min(min_ab_pre)
                               );

   prgen_min2 #(WIDTH) min2_abc(
                                .a(min_ab),
                                .b(min_c),
                                .min(min)
                                );

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          min_ab <= #1 {WIDTH{1'b0}};
          min_c  <= #1 {WIDTH{1'b0}};
       end
     else if (act)
       if (en)
         begin
            min_ab <= #1 min_ab_pre;
            min_c  <= #1 c;
         end

   `CG_CHECK(act, en, "prgen_min3")

endmodule
