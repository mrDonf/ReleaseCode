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
//-- Low-power rewrite: four event leaves instead of free running registers
//--   leaf rd_size / wr_size : burst_start, and once more to clear
//--   leaf gap / fullness    : only when an operand is not zero
//---------------------------------------------------------

module dma_axi64_core0_ch_remain(clk,reset,act,busy,ch_update,load_req_in_prog,rd_burst_start,rd_burst_size,rd_transfer,rd_transfer_size,wr_burst_start,wr_burst_size,wr_transfer,wr_transfer_size,rd_gap,wr_fullness);

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the channel
   output                     busy;

   input                      ch_update;
   input                      load_req_in_prog;

   input                      rd_burst_start;
   input [8-1:0]              rd_burst_size;
   input                      rd_transfer;
   input [4-1:0]              rd_transfer_size;

   input                      wr_burst_start;
   input [8-1:0]              wr_burst_size;
   input                      wr_transfer;
   input [4-1:0]              wr_transfer_size;

   output [5:0]               rd_gap;
   output [5:0]               wr_fullness;


   reg [5+1:0]                rd_gap_reg;      //signed
   reg [5+1:0]                wr_fullness_reg; //signed
   reg [8-1:0]                rd_burst_size_valid;
   reg [8-1:0]                wr_burst_size_valid;

   wire                       rd_burst_qual;
   wire                       rd_size_pend;
   wire                       wr_size_pend;
   wire                       rd_size_en;
   wire                       wr_size_en;
   wire                       gap_en;
   wire                       fullness_en;
   wire [4-1:0]               rd_transfer_size_valid;
   wire [4-1:0]               wr_transfer_size_valid;


   assign                     rd_burst_qual = rd_burst_start & (~load_req_in_prog);
   assign                     rd_size_pend  = |rd_burst_size_valid;
   assign                     wr_size_pend  = |wr_burst_size_valid;
   assign                     rd_size_en    = rd_burst_qual  | rd_size_pend;
   assign                     wr_size_en    = wr_burst_start | wr_size_pend;

   always @(posedge clk or posedge reset)
     if (reset)
       rd_burst_size_valid <= #1 {8{1'b0}};
     else if (act)
       if (rd_size_en)
         rd_burst_size_valid <= #1 {8{rd_burst_qual}} & rd_burst_size;

   always @(posedge clk or posedge reset)
     if (reset)
       wr_burst_size_valid <= #1 {8{1'b0}};
     else if (act)
       if (wr_size_en)
         wr_burst_size_valid <= #1 {8{wr_burst_start}} & wr_burst_size;


   assign                     rd_transfer_size_valid = {4{rd_transfer}} & rd_transfer_size;
   assign                     wr_transfer_size_valid = {4{wr_transfer}} & wr_transfer_size;

   //for rd bursts
   assign                     gap_en = ch_update | rd_size_pend | wr_transfer;

   always @(posedge clk or posedge reset)
     if (reset)
       rd_gap_reg <= #1 {1'b0, 1'b1, {5{1'b0}}};
     else if (act)
       if (gap_en)
         rd_gap_reg <= #1 ch_update ? {1'b0, 1'b1, {5{1'b0}}} :
                       rd_gap_reg - rd_burst_size_valid + wr_transfer_size_valid;

   assign                     rd_gap = rd_gap_reg[5+1] ? 'd0 : rd_gap_reg[5:0];

   //for wr bursts
   assign                     fullness_en = ch_update | wr_size_pend | rd_transfer;

   always @(posedge clk or posedge reset)
     if (reset)
       wr_fullness_reg <= #1 {5+2{1'b0}};
     else if (act)
       if (fullness_en)
         wr_fullness_reg <= #1 ch_update ? {5+2{1'b0}} :
                            wr_fullness_reg - wr_burst_size_valid + rd_transfer_size_valid;

   assign                     wr_fullness = wr_fullness_reg[5+1] ? 'd0 : wr_fullness_reg[5:0];


   assign                     busy = rd_size_en | wr_size_en | gap_en | fullness_en;

   `CG_CHECK(act, busy, "ch_remain")

endmodule
