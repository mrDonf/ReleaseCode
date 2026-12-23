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
//-- Low-power rewrite: combinational only, the synchronising register of periph_ready is in the flag group of the channel
//---------------------------------------------------------

module dma_axi64_core0_ch_periph_mux(clken,periph_req,periph_clr,periph_ready_pre,periph_num,clr_valid,clr);

   input                      clken;
   input [31:1]               periph_req;
   output [31:1]              periph_clr;
   output                     periph_ready_pre;
   input [4:0]                periph_num;
   input                      clr_valid;
   input                      clr;

   wire [31:0]                periph_clr_full;
   wire [31:0]                periph_req_full;


   assign                     periph_clr_full  = {{31{1'b0}}, clr & clr_valid & clken} << periph_num;
   assign                     periph_clr       = periph_clr_full[31:1]; //bit 0 is memory

   assign                     periph_req_full  = {periph_req, 1'b1};    //bit 0 is memory
   assign                     periph_ready_pre = periph_req_full[periph_num];

endmodule
