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
//-- Low-power rewrite: the register is clocked only when the burst size limit really changes
//---------------------------------------------------------

module dma_axi64_core0_ch_reg_size(clk,reset,act,update,start_addr,burst_max_size_reg,burst_max_size_other,allow_full_burst,allow_full_fifo,joint_flush,burst_max_size,burst_max_size_en);

   parameter                  MAX_BURST  = 0 ? 64 : 128; //16 strobes
   parameter                  HALF_BYTES = 32/2;
   parameter                  LARGE_FIFO = 32 > MAX_BURST;
   parameter                  SMALL_FIFO = 32 == 16;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the channel

   input                      update;

   input [32-1:0]             start_addr;
   input [8-1:0]              burst_max_size_reg;
   input [8-1:0]              burst_max_size_other;

   input                      allow_full_burst;
   input                      allow_full_fifo;
   input                      joint_flush;
   output [8-1:0]             burst_max_size;
   output                     burst_max_size_en;


   wire [8-1:0]               burst_max_size_fifo;
   wire [8-1:0]               burst_max_size_pre;
   wire [8-1:0]               burst_max_size_nxt;
   reg [8-1:0]                burst_max_size;


   assign                     burst_max_size_fifo =
                              allow_full_burst | LARGE_FIFO ? MAX_BURST  :
                              joint_flush & SMALL_FIFO      ? HALF_BYTES :
                              (burst_max_size_other > HALF_BYTES) & (burst_max_size_reg > HALF_BYTES) & (burst_max_size_other != burst_max_size_reg)
                                                            ? HALF_BYTES :
                              allow_full_fifo               ? 32 : HALF_BYTES;

   prgen_min2 #(8) min2_max(
                            .a(burst_max_size_reg),
                            .b(burst_max_size_fifo),
                            .min(burst_max_size_pre)
                            );

   assign                     burst_max_size_nxt = burst_max_size_pre > MAX_BURST ? MAX_BURST : burst_max_size_pre;
   assign                     burst_max_size_en  = update & (burst_max_size_nxt != burst_max_size);

   always @(posedge clk or posedge reset)
     if (reset)
       burst_max_size <= #1 {8{1'b0}};
     else if (act)
       if (burst_max_size_en)
         burst_max_size <= #1 burst_max_size_nxt;

   `CG_CHECK(act, burst_max_size_en, "ch_reg_size")

endmodule
