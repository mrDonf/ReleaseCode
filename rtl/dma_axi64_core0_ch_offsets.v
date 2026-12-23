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
//-- Low-power rewrite: one leaf {x_remain, ch_end}, clocked by a channel start or by a burst
//---------------------------------------------------------

module dma_axi64_core0_ch_offsets(clk,reset,act,ch_update,burst_start,burst_last,burst_size,load_req_in_prog,x_size,y_size,x_offset,y_offset,x_remain,clr_remain,ch_end,go_next_line,incr,clr_line,line_empty,empty,start_align,width_align,align);

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the channel

   input                      ch_update;
   input                      burst_start;
   input                      burst_last;
   input [8-1:0]              burst_size;
   input                      load_req_in_prog;

   input [10-1:0]             x_size;
   input [10-`X_BITS-1:0]     y_size;

   output [10-1:0]            x_offset;
   output [10-`X_BITS-1:0]    y_offset;
   output [10-1:0]            x_remain;
   output [10-`X_BITS-1:0]    clr_remain;
   output                     ch_end;
   output                     go_next_line;
   input                      incr;
   input                      clr_line;
   output                     line_empty;
   output                     empty;

   input [3-1:0]              start_align;
   input [3-1:0]              width_align;
   output [3-1:0]             align;


   reg [10-1:0]               x_remain;
   reg                        ch_end;
   wire                       ch_end_pre;
   wire                       x_update;
   wire                       remain_en;


   assign                     ch_end_pre   = burst_start & burst_last;
   assign                     go_next_line = 1'b0;
   assign                     line_empty   = 1'b0;
   assign                     empty        = ch_end_pre | ch_end;

   assign                     x_update     = burst_start & (~load_req_in_prog);
   assign                     remain_en    = ch_update | x_update | ch_end_pre;

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          x_remain <= #1 {10{1'b0}};
          ch_end   <= #1 1'b0;
       end
     else if (act)
       if (remain_en)
         begin
            x_remain <= #1
                        ch_update ? x_size :
                        x_update  ? x_remain - burst_size : x_remain;
            ch_end   <= #1 (~ch_update) & (ch_end_pre | ch_end);
         end


   assign                     x_offset   = {10{1'b0}};
   assign                     y_offset   = {10-`X_BITS{1'b0}};
   assign                     clr_remain = {10-`X_BITS{1'b0}};
   assign                     align      = start_align;

   `CG_CHECK(act, remain_en, "ch_offsets")

endmodule
