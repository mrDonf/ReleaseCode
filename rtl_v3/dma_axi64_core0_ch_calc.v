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
//-- Low-power rewrite: change events (operand_chg) replace the free running calculation pipeline
//---------------------------------------------------------

module dma_axi64_core0_ch_calc(clk,reset,act,busy,axim_wake,burst_max_size_chg,joint_chg,ch_update_d,ch_update_d2,ch_update_d3,load_addr_en,load_in_prog,load_req_in_prog,load_addr,ch_update,ch_end,ch_end_flush,go_next_line,burst_start,incr,wr_cmd_pending,outs_empty,burst_max_size,start_addr,frame_width,x_size,x_remain,fifo_wr_ready,fifo_remain,burst_last,burst_addr,burst_size,burst_ready,single,joint_ready_out,joint_ready_in,joint_line_req_in,joint_line_req_out,joint_burst_req_in,joint_burst_req_out,joint_line_req_clr,joint,page_cross,joint_cross,joint_flush,joint_flush_in);

   parameter                READ = 0;


   input             clk;
   input             reset;
   input                      act;                //clock-gating term of the channel
   output                     busy;
   output                     axim_wake;          //burst_addr or burst_size changes at this edge
   input                      burst_max_size_chg; //a burst size limit changes at this edge
   input                      joint_chg;
   input                      ch_update_d;
   input                      ch_update_d2;
   input                      ch_update_d3;
   input                      load_addr_en;

   input             load_in_prog;
   input             load_req_in_prog;
   input [32-1:0]    load_addr;

   input             ch_update;
   input             ch_end;
   input             ch_end_flush;
   input             go_next_line;
   input             burst_start;
   input             incr;

   input             wr_cmd_pending;
   input             outs_empty;
   input [8-1:0]   burst_max_size;
   input [32-1:0]    start_addr;
   input [`FRAME_BITS-1:0]  frame_width;
   input [`X_BITS-1:0]         x_size;
   input [10-1:0]    x_remain;
   input             fifo_wr_ready;
   input [5:0]         fifo_remain;

   output             burst_last;
   output [32-1:0]   burst_addr;
   output [8-1:0]  burst_size;
   output             burst_ready;
   output             single;

   output             joint_ready_out;
   input             joint_ready_in;
   input             joint_line_req_in;
   output             joint_line_req_out;
   input             joint_burst_req_in;
   output             joint_burst_req_out;
   input             joint_line_req_clr;
   input             joint;
   input             page_cross;
   input             joint_cross;
   output             joint_flush;
   input             joint_flush_in;

   //outputs of calc_addr
   wire [32-1:0]     burst_addr;

   //outputs of calc_size
   wire [8-1:0]    burst_size;
   wire                       burst_addr_en;
   wire                       burst_size_en;
   wire                       operand_chg;
   wire                       size_busy;


   assign                     operand_chg = burst_addr_en | ch_update | burst_start | burst_max_size_chg;
   assign                     axim_wake   = burst_addr_en | burst_size_en;
   assign                     busy        = size_busy | operand_chg;


   dma_axi64_core0_ch_calc_addr
   dma_axi64_ch_calc_addr (
            .clk(clk),
            .reset(reset),
                             .act(act),
                             .burst_addr_en(burst_addr_en),
                             .load_addr_en(load_addr_en),
            .ch_update_d(ch_update_d),
            .load_in_prog(load_in_prog),
            .load_addr(load_addr),
            .burst_start(burst_start),
            .incr(incr),
            .start_addr(start_addr),
            .burst_size(burst_size),
            .burst_addr(burst_addr)
            );


   dma_axi64_core0_ch_calc_size #(.READ(READ))
   dma_axi64_ch_calc_size (
            .clk(clk),
            .reset(reset),
                             .act(act),
                             .busy(size_busy),
                             .operand_chg(operand_chg),
                             .joint_chg(joint_chg),
                             .single(single),
                             .burst_size_en(burst_size_en),
            .ch_update(ch_update),
            .ch_update_d(ch_update_d),
            .ch_update_d2(ch_update_d2),
            .ch_update_d3(ch_update_d3),
            .ch_end(ch_end),
            .ch_end_flush(ch_end_flush),
            .joint_line_req_clr(joint_line_req_clr),
            .wr_cmd_pending(wr_cmd_pending),
            .outs_empty(outs_empty),
            .load_in_prog(load_in_prog),
            .load_req_in_prog(load_req_in_prog),
            .burst_start(burst_start),
            .burst_addr(burst_addr),
            .burst_max_size(burst_max_size),
            .x_remain(x_remain),
            .fifo_wr_ready(fifo_wr_ready),
            .fifo_remain(fifo_remain),
            .burst_size(burst_size),
            .burst_ready(burst_ready),
            .burst_last(burst_last),
            .joint_ready_out(joint_ready_out),
            .joint_ready_in(joint_ready_in),
            .joint_line_req_in(joint_line_req_in),
            .joint_line_req_out(joint_line_req_out),
            .joint_burst_req_in(joint_burst_req_in),
            .joint_burst_req_out(joint_burst_req_out),
            .joint(joint),
            .page_cross(page_cross),
            .joint_cross(joint_cross),
            .joint_flush(joint_flush),
            .joint_flush_in(joint_flush_in)
            );


endmodule
