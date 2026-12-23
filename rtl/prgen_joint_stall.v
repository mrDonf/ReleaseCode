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
//-- Low-power rewrite: all registers under the AXI write master node 'act'
//--   leaf flags : 4 pipeline flags, loaded on change
//--   leaf count : occupancy of the channel fifo
//---------------------------------------------------------

module prgen_joint_stall(clk,reset,act,joint_req_out,rd_transfer,rd_transfer_size,ch_fifo_rd,data_fullness_pre,HOLD,joint_fifo_rd_valid,rd_transfer_size_joint,rd_transfer_full,joint_stall,joint_stall_lead,joint_fifo_rd_lead,busy);

   parameter                  SIZE_BITS   = 1;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the parent unit

   input                      joint_req_out;
   input                      rd_transfer;
   input [SIZE_BITS-1:0]      rd_transfer_size;
   input                      ch_fifo_rd;
   input [2:0]                data_fullness_pre;
   input                      HOLD;

   output                     joint_fifo_rd_valid;
   output [SIZE_BITS-1:0]     rd_transfer_size_joint;
   output                     rd_transfer_full;
   output                     joint_stall;

   output                     joint_stall_lead;   //joint_stall changes on this edge
   output                     joint_fifo_rd_lead; //superset of joint_fifo_rd_valid of the next cycle
   output                     busy;               //a register of this module may change in the next cycle


   wire                       rd_transfer_joint;
   wire                       joint_fifo_rd;
   wire                       joint_fifo_rd_pend;
   wire [2:0]                 count_ch_fifo_pre;
   reg [2:0]                  count_ch_fifo;
   wire                       count_en;
   wire                       joint_stall_pre;
   wire                       joint_not_ready_pre;

   reg                        rd_transfer_joint_d;
   reg                        rd_transfer_joint_d2;
   reg                        joint_not_ready;
   reg                        joint_stall_reg;
   wire                       joint_stall_nxt;
   wire                       flags_en;


   assign                     rd_transfer_joint = joint_req_out & rd_transfer;
   assign                     joint_fifo_rd     = rd_transfer_joint_d2;
   assign                     count_ch_fifo_pre = count_ch_fifo + rd_transfer_joint - ch_fifo_rd;

   //count fullness of channel's fifo
   assign                     count_en = joint_req_out & (rd_transfer | ch_fifo_rd);

   always @(posedge clk or posedge reset)
     if (reset)
       count_ch_fifo <= #1 3'd0;
     else if (act)
       if (count_en)
         count_ch_fifo <= #1 count_ch_fifo_pre;

   //prevent read channel to overflow the channel's fifo
   assign                     joint_stall_pre     = joint_req_out & ((count_ch_fifo_pre > 'd2) | ((count_ch_fifo_pre == 'd2) & (data_fullness_pre > 'd1)) | HOLD);

   //prevent write channel to overflow the wr data fifo
   assign                     joint_not_ready_pre = joint_req_out & (data_fullness_pre > 'd1) & (~(rd_transfer_joint & joint_stall_pre));

   assign                     joint_stall_nxt     = joint_stall_pre | (joint_stall_reg & (count_ch_fifo_pre != 'd0));


   assign                     flags_en = {rd_transfer_joint,   rd_transfer_joint_d,  joint_not_ready_pre, joint_stall_nxt} !=
                                         {rd_transfer_joint_d, rd_transfer_joint_d2, joint_not_ready,     joint_stall_reg};

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          rd_transfer_joint_d  <= #1 1'b0;
          rd_transfer_joint_d2 <= #1 1'b0;
          joint_not_ready      <= #1 1'b0;
          joint_stall_reg      <= #1 1'b0;
       end
     else if (act)
       if (flags_en)
         begin
            rd_transfer_joint_d  <= #1 rd_transfer_joint;
            rd_transfer_joint_d2 <= #1 rd_transfer_joint_d;
            joint_not_ready      <= #1 joint_not_ready_pre;
            joint_stall_reg      <= #1 joint_stall_nxt;
         end

   assign                     joint_stall        = joint_stall_reg | (joint_req_out & HOLD);
   assign                     joint_stall_lead   = joint_stall_nxt ^ joint_stall_reg;
   assign                     joint_fifo_rd_lead = rd_transfer_joint_d | rd_transfer_joint_d2 | joint_fifo_rd_pend;
   assign                     busy               = flags_en | joint_fifo_rd_lead;


   prgen_fifo #(SIZE_BITS, 2)
   rd_transfer_fifo(
                    .clk(clk),
                    .reset(reset),
                    .act(act),
                    .push(rd_transfer_joint),
                    .pop(joint_fifo_rd_valid),
                    .din(rd_transfer_size),
                    .dout(rd_transfer_size_joint),
                    .empty(),
                    .full(rd_transfer_full)
                    );


   prgen_stall #(3) stall_joint_fifo_rd (.clk(clk), .reset(reset), .act(act), .din(joint_fifo_rd), .stall(joint_not_ready), .dout(joint_fifo_rd_valid), .pend(joint_fifo_rd_pend));

   `CG_CHECK(act, count_en | flags_en, "prgen_joint_stall")

endmodule
