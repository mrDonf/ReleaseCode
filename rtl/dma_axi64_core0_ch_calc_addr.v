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
//-- Low-power rewrite: a pending command load writes the address once (load_addr_en) instead of every cycle
//---------------------------------------------------------

module dma_axi64_core0_ch_calc_addr(clk,reset,act,ch_update_d,load_in_prog,load_addr_en,load_addr,burst_start,incr,start_addr,burst_size,burst_addr,burst_addr_en);

   input                      clk;
   input                      reset;
   input                      act;          //clock-gating term of the channel

   input                      ch_update_d;
   input                      load_in_prog;
   input                      load_addr_en; //load_addr is new
   input [32-1:0]             load_addr;

   input                      burst_start;
   input                      incr;
   input [32-1:0]             start_addr;
   input [8-1:0]              burst_size;
   output [32-1:0]            burst_addr;
   output                     burst_addr_en;

   reg [32-1:0]               burst_addr;


   assign                     burst_addr_en = load_in_prog ? load_addr_en : ch_update_d | (burst_start & incr);

   always @(posedge clk or posedge reset)
     if (reset)
       burst_addr <= #1 {32{1'b0}};
     else if (act)
       if (burst_addr_en)
         burst_addr <= #1
                       load_in_prog ? load_addr  :
                       ch_update_d  ? start_addr : burst_addr + burst_size;

   `CG_CHECK(act, burst_addr_en, "ch_calc_addr")

endmodule
