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
//-- Low-power rewrite: the read-data beat registers live in axim_rd (one group), only the block-line logic is here
//---------------------------------------------------------

module dma_axi64_core0_axim_rdata(clk,reset,act,joint_stall,ch_fifo_wr,ch_fifo_wdata,ch_fifo_wsize,ch_fifo_wr_num,rd_transfer_num,rd_transfer,rd_transfer_size,rd_burst_cmd,load_wr,load_wr_num,load_wdata,rd_clr_line,rd_clr_line_num,line_busy,ARVALID,ARREADY,ARID,RID,RDATA,RLAST,RVALID,RREADY,RREADY_out);

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the parent unit

   input                      joint_stall;

   output                     ch_fifo_wr;
   output [64-1:0]            ch_fifo_wdata;
   output [4-1:0]             ch_fifo_wsize;
   output [2:0]               ch_fifo_wr_num;
   output [2:0]               rd_transfer_num;
   output                     rd_transfer;
   input [4-1:0]              rd_transfer_size;
   output                     rd_burst_cmd;

   output                     load_wr;
   output [2:0]               load_wr_num;
   output [64-1:0]            load_wdata;

   output                     rd_clr_line;
   output [2:0]               rd_clr_line_num;
   output                     line_busy;

   input                      ARVALID;
   input                      ARREADY;
   input [`CMD_BITS-1:0]      ARID;

   input [`CMD_BITS-1:0]      RID;
   input [64-1:0]             RDATA;
   input                      RLAST;
   input                      RVALID;
   input                      RREADY;
   output                     RREADY_out;


   wire                       beat;
   wire                       load_cmd_id;
   wire                       rd_clr_line_pre;
   reg                        rd_clr_line_pre_d;
   reg                        rd_clr_line;
   reg [2:0]                  ch_fifo_wr_num_d;
   reg [2:0]                  rd_clr_line_num;


   assign                     beat              = RVALID & RREADY;
   assign                     load_cmd_id       = RID[3];

   assign                     RREADY_out        = (~rd_clr_line_pre) & (~rd_clr_line_pre_d) & (~joint_stall);

   assign                     rd_transfer_num   = RID[2:0];
   assign                     rd_transfer       = beat & (~load_cmd_id);
   assign                     rd_burst_cmd      = rd_transfer & RID[5];

   assign                     ch_fifo_wr        = rd_transfer;
   assign                     ch_fifo_wdata     = RDATA;
   assign                     ch_fifo_wsize     = rd_transfer_size;
   assign                     ch_fifo_wr_num    = RID[2:0];

   assign                     load_wr           = beat & load_cmd_id;
   assign                     load_wr_num       = RID[2:0];
   assign                     load_wdata        = RDATA;


   //------------------------------------------------ end of line (block mode builds only, constant 0 in this build)
   assign                     rd_clr_line_pre   = beat & RLAST & RID[6] & (~RID[3]);
   assign                     line_busy         = rd_clr_line_pre | rd_clr_line_pre_d | rd_clr_line;

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          rd_clr_line_pre_d <= #1 1'b0;
          rd_clr_line       <= #1 1'b0;
          ch_fifo_wr_num_d  <= #1 3'b000;
          rd_clr_line_num   <= #1 3'b000;
       end
     else if (act)
       if (line_busy)
         begin
            rd_clr_line_pre_d <= #1 rd_clr_line_pre;
            rd_clr_line       <= #1 rd_clr_line_pre_d;
            ch_fifo_wr_num_d  <= #1 rd_clr_line_pre   ? ch_fifo_wr_num   : ch_fifo_wr_num_d;
            rd_clr_line_num   <= #1 rd_clr_line_pre_d ? ch_fifo_wr_num_d : rd_clr_line_num;
         end

endmodule
