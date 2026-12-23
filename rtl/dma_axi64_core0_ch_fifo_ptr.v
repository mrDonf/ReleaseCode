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
//-- Low-power rewrite: three leaves (write pointer, read pointer, level and status); unused joint_delay register removed
//---------------------------------------------------------

module dma_axi64_core0_ch_fifo_ptr(clk,reset,act,busy,joint_in_prog,ch_update,fifo_rd,fifo_rsize,slice_wr,slice_wsize,slice_rd,slice_rsize,wr_clr_line,wr_next_size,rd_ptr,wr_ptr,rd_line_remain,fifo_wr_ready,fifo_overflow,fifo_underflow);

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the channel
   output                     busy;

   input                      joint_in_prog;
   input                      ch_update;
   input                      fifo_rd;
   input [4-1:0]              fifo_rsize;
   input                      slice_wr;
   input [4-1:0]              slice_wsize;
   input                      slice_rd;
   input [4-1:0]              slice_rsize;
   input                      wr_clr_line;
   input [4-1:0]              wr_next_size;

   output [5-1:0]             rd_ptr;
   output [5-1:0]             wr_ptr;
   output [4-1:0]             rd_line_remain;
   output                     fifo_wr_ready;
   output                     fifo_overflow;
   output                     fifo_underflow;


   reg [5-1:0]                rd_ptr;
   reg [5-1:0]                wr_ptr;
   reg [4-1:0]                rd_line_remain;
   reg [5+1:0]                fullness; //signed
   reg                        fifo_wr_ready;
   reg                        fifo_overflow;
   reg                        fifo_underflow;

   wire                       wr_ptr_en;
   wire                       rd_ptr_en;
   wire                       level_en;
   wire                       status_en;
   wire                       level_upd;
   wire [5+1:0]               fullness_pre; //signed
   wire                       fifo_wr_ready_nxt;
   wire                       status_hold;
   wire                       fifo_overflow_nxt;
   wire                       fifo_underflow_nxt;


   //------------------------------------------------ leaf write pointer
   assign                     wr_ptr_en = ch_update | slice_wr;

   always @(posedge clk or posedge reset)
     if (reset)
       wr_ptr <= #1 {5{1'b0}};
     else if (act)
       if (wr_ptr_en)
         wr_ptr <= #1 ch_update ? {5{1'b0}} : wr_ptr + slice_wsize;


   //------------------------------------------------ leaf read pointer
   assign                     rd_ptr_en = ch_update | wr_clr_line | slice_rd;

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          rd_ptr         <= #1 {5{1'b0}};
          rd_line_remain <= #1 4'd8;
       end
     else if (act)
       if (rd_ptr_en)
         begin
            rd_ptr         <= #1
                              ch_update ? {5{1'b0}} :
                              slice_rd  ? rd_ptr + slice_rsize : rd_ptr;
            rd_line_remain <= #1
                              ch_update | wr_clr_line | (rd_line_remain == slice_rsize) ? 4'd8 : rd_line_remain - slice_rsize;
         end


   //------------------------------------------------ leaf level and status
   assign                     fullness_pre = fullness +
                              ({4{slice_wr}} & slice_wsize) -
                              ({4{fifo_rd}} & fifo_rsize);

   assign                     level_upd          = fifo_rd | slice_wr;
   assign                     level_en           = ch_update | level_upd;

   assign                     fifo_wr_ready_nxt  =
                              joint_in_prog   ? 1'b0 :
                              (|wr_next_size) ? fullness_pre >= wr_next_size : fifo_wr_ready;

   assign                     status_hold        = fifo_overflow | fifo_underflow;
   assign                     fifo_overflow_nxt  = ch_update ? 1'b0 : status_hold ? fifo_overflow  : (~fullness[5+1]) & (fullness[5:0] > 32);
   assign                     fifo_underflow_nxt = ch_update ? 1'b0 : status_hold ? fifo_underflow : fullness[5+1];

   assign                     status_en          = {fifo_wr_ready_nxt, fifo_overflow_nxt, fifo_underflow_nxt} !=
                                                   {fifo_wr_ready,     fifo_overflow,     fifo_underflow};

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          fullness       <= #1 {5+2{1'b0}};
          fifo_wr_ready  <= #1 1'b0;
          fifo_overflow  <= #1 1'b0;
          fifo_underflow <= #1 1'b0;
       end
     else if (act)
       if (level_en | status_en)
         begin
            fullness       <= #1
                              ch_update ? {5+2{1'b0}} :
                              level_upd ? fullness_pre : fullness;
            fifo_wr_ready  <= #1 fifo_wr_ready_nxt;
            fifo_overflow  <= #1 fifo_overflow_nxt;
            fifo_underflow <= #1 fifo_underflow_nxt;
         end


   assign                     busy = wr_ptr_en | rd_ptr_en | level_en | status_en;

   `CG_CHECK(act, busy, "ch_fifo_ptr")

endmodule
