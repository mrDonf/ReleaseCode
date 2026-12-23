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
//-- Low-power rewrite
//--   channel node - leaf ctl
//--               `- node wr_act (registered: a fifo write is in the pipeline)
//--                    |- leaf align_wdata_d   : only for unaligned transfers
//--                    |- leaf slice stage 1, leaf slice stage 2
//--                    `- fifo rows (dma_axi64_core0_ch_fifo)
//---------------------------------------------------------

module  dma_axi64_core0_ch_wr_slicer (clk,reset,act,busy,fifo_wr_lead,wr_act,ch_update,rd_clr_line,fifo_wr,fifo_wdata,fifo_wsize,wr_align,wr_ptr,rd_incr,end_swap,slice_wr,slice_wr_fifo,slice_wr_ptr,slice_bsel,slice_wdata,slice_wsize);

   input               clk;
   input               reset;
   input                      act;          //clock-gating term of the channel
   output                     busy;
   input                      fifo_wr_lead; //superset of fifo_wr of the next cycle
   output                     wr_act;       //clock-gating term of the fifo write path

   input               ch_update;
   input               rd_clr_line;

   input               fifo_wr;
   input [64-1:0]      fifo_wdata;
   input [4-1:0]      fifo_wsize;
   input [3-1:0]      wr_align;
   input [5-1:0]      wr_ptr;
   input               rd_incr;
   input [1:0]               end_swap;

   output               slice_wr;
   output               slice_wr_fifo;
   output [5-1:0]     slice_wr_ptr;
   output [8-1:0]     slice_bsel;
   output [64-1:0]     slice_wdata;
   output [4-1:0]     slice_wsize;


   reg [4-1:0]           line_remain;
   wire [4-1:0]       join_wsize;
   wire [4-1:0]       append_wsize;
   wire [4-1:0]       direct_wsize;
   reg                   append;
   reg [4-1:0]           next_size;

   reg [64-1:0]           align_wdata;
   reg [64-1:0]           align_wdata_d;
   wire [3-1:0]       wr_align_valid;
   reg [64-1:0]           next_wdata;
   wire [8-1:0]       bsel_dec;
   reg [8-1:0]           bsel_shift;

   wire               next_wr;

   reg                        wr_act_reg;
   wire                       wr_act_nxt;
   wire                       ctl_en;
   wire                       leftover;
   wire                       align_en;
   wire [4-1:0]               line_remain_nxt;
   wire [4-1:0]               next_size_nxt;
   wire                       append_nxt;

   wire               slice_wr_pre;
   wire [5-1:0]       slice_wr_ptr_pre;
   wire [8-1:0]       slice_bsel_pre;
   wire [8-1:0]       slice_bsel_swap;
   wire [64-1:0]       slice_wdata_pre;
   reg [64-1:0]           slice_wdata_pre_d;
   wire [64-1:0]       slice_wdata_swap;
   wire [4-1:0]       slice_wsize_pre;
   reg                        slice_wr;
   reg                        slice_wr_fifo;
   reg [5-1:0]           slice_wr_ptr;
   reg [8-1:0]           slice_bsel;
   reg [64-1:0]           slice_wdata;
   reg [4-1:0]           slice_wsize;


   assign               join_wsize = next_size + fifo_wsize;

   prgen_min2 #(4) min2_append(
                     .a(join_wsize),
                     .b(4'd8),
                     .min(append_wsize)
                     );

   prgen_min2 #(4) min2_direct(
                     .a(line_remain),
                     .b(fifo_wsize),
                     .min(direct_wsize)
                     );


   //WDATA


   assign               wr_align_valid =
                  rd_incr ? wr_align :
                  wr_align - wr_ptr[3-1:0];

   //always @(/*AUTOSENSE*/) - no AUTOSENSE because of fifo_wr
   always @(fifo_wdata or wr_align_valid or fifo_wr)
     begin
    case (wr_align_valid[3-1:0])
      3'd0 : align_wdata = fifo_wdata;
      3'd1 : align_wdata = {fifo_wdata[7:0],  fifo_wdata[63:8]};
      3'd2 : align_wdata = {fifo_wdata[15:0], fifo_wdata[63:16]};
      3'd3 : align_wdata = {fifo_wdata[23:0], fifo_wdata[63:24]};
      3'd4 : align_wdata = {fifo_wdata[31:0], fifo_wdata[63:32]};
      3'd5 : align_wdata = {fifo_wdata[39:0], fifo_wdata[63:40]};
      3'd6 : align_wdata = {fifo_wdata[47:0], fifo_wdata[63:48]};
      3'd7 : align_wdata = {fifo_wdata[55:0], fifo_wdata[63:56]};
    endcase
     end


   always @(/*AUTOSENSE*/align_wdata or align_wdata_d or next_size)
     begin
    case (next_size[3-1:0])
      3'd0 : next_wdata = align_wdata_d;
      3'd1 : next_wdata = {align_wdata[63:8],  align_wdata_d[7:0]};
      3'd2 : next_wdata = {align_wdata[63:16], align_wdata_d[15:0]};
      3'd3 : next_wdata = {align_wdata[63:24], align_wdata_d[23:0]};
      3'd4 : next_wdata = {align_wdata[63:32], align_wdata_d[31:0]};
      3'd5 : next_wdata = {align_wdata[63:40], align_wdata_d[39:0]};
      3'd6 : next_wdata = {align_wdata[63:48], align_wdata_d[47:0]};
      3'd7 : next_wdata = {align_wdata[63:56], align_wdata_d[55:0]};
    endcase
     end


   //BSEL
   assign bsel_dec =
      slice_wsize == 4'd1 ? 8'b00000001 :
      slice_wsize == 4'd2 ? 8'b00000011 :
      slice_wsize == 4'd3 ? 8'b00000111 :
      slice_wsize == 4'd4 ? 8'b00001111 :
      slice_wsize == 4'd5 ? 8'b00011111 :
      slice_wsize == 4'd6 ? 8'b00111111 :
      slice_wsize == 4'd7 ? 8'b01111111 :
      slice_wsize == 4'd8 ? 8'b11111111 :
             {8{1'b0}};


   always @(/*AUTOSENSE*/bsel_dec or wr_ptr)
     begin
    case (wr_ptr[3-1:0])
      3'd0 : bsel_shift = bsel_dec;
      3'd1 : bsel_shift = {bsel_dec[6:0], 1'b0};
      3'd2 : bsel_shift = {bsel_dec[5:0], 2'b0};
      3'd3 : bsel_shift = {bsel_dec[4:0], 3'b0};
      3'd4 : bsel_shift = {bsel_dec[3:0], 4'b0};
      3'd5 : bsel_shift = {bsel_dec[2:0], 5'b0};
      3'd6 : bsel_shift = {bsel_dec[1:0], 6'b0};
      3'd7 : bsel_shift = {bsel_dec[0],   7'b0};
    endcase
     end


   //CMD
   assign next_wr             = (~fifo_wr) & (|next_size);

   assign slice_wr_pre        = fifo_wr | next_wr;

   assign slice_wsize_pre     =
      next_wr ? next_size    :
      append  ? append_wsize : direct_wsize;

   assign slice_wr_ptr_pre    = wr_ptr;

   assign slice_wdata_pre     = append ? next_wdata : align_wdata;

   assign slice_bsel_pre      = bsel_shift;


   prgen_swap64 swap64(
               .end_swap(end_swap),
               .data_in(slice_wdata_pre_d),
               .data_out(slice_wdata_swap),
               .bsel_in(slice_bsel_pre),
               .bsel_out(slice_bsel_swap)
               );


   //------------------------------------------------ leaf ctl (channel node): bookkeeping and the activity flag of the path
   assign                     leftover        = slice_wsize_pre != join_wsize; //bytes of this beat wait for the next line

   assign                     line_remain_nxt =
                              ch_update | rd_clr_line                             ? 4'd8 :
                              slice_wr_pre & (line_remain == slice_wsize_pre)     ? 4'd8 :
                              slice_wr_pre                                        ? line_remain - slice_wsize_pre : line_remain;

   assign                     append_nxt      = fifo_wr ? leftover : next_wr ? 1'b0 : append;
   assign                     next_size_nxt   = fifo_wr ? join_wsize - slice_wsize_pre : next_wr ? {4{1'b0}} : next_size;

   assign                     wr_act_nxt      = fifo_wr_lead | slice_wr_pre | slice_wr;

   assign                     ctl_en          = ch_update | rd_clr_line | slice_wr_pre | slice_wr | slice_wr_fifo | (wr_act_nxt ^ wr_act_reg);

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          line_remain   <= #1 4'd8;
          append        <= #1 1'b0;
          next_size     <= #1 {4{1'b0}};
          slice_wr      <= #1 1'b0;
          slice_wr_fifo <= #1 1'b0;
          wr_act_reg    <= #1 1'b0;
       end
     else if (act)
       if (ctl_en)
         begin
            line_remain   <= #1 line_remain_nxt;
            append        <= #1 append_nxt;
            next_size     <= #1 next_size_nxt;
            slice_wr      <= #1 slice_wr_pre;
            slice_wr_fifo <= #1 slice_wr;
            wr_act_reg    <= #1 wr_act_nxt;
         end

   assign                     wr_act = act & wr_act_reg;
   assign                     busy   = ctl_en;


   //------------------------------------------------ data leaves (node wr_act)
   //the alignment register is needed only when bytes are left over
   assign                     align_en = fifo_wr & leftover;

   always @(posedge clk or posedge reset)
     if (reset)
       align_wdata_d <= #1 {64{1'b0}};
     else if (wr_act)
       if (align_en)
         align_wdata_d <= #1 align_wdata;

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          slice_wsize       <= #1 {4{1'b0}};
          slice_wdata_pre_d <= #1 {64{1'b0}};
       end
     else if (wr_act)
       if (slice_wr_pre)
         begin
            slice_wsize       <= #1 slice_wsize_pre;
            slice_wdata_pre_d <= #1 slice_wdata_pre;
         end

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          slice_wdata  <= #1 {64{1'b0}};
          slice_wr_ptr <= #1 {5{1'b0}};
          slice_bsel   <= #1 {8{1'b0}};
       end
     else if (wr_act)
       if (slice_wr)
         begin
            slice_wdata  <= #1 slice_wdata_swap;
            slice_wr_ptr <= #1 slice_wr_ptr_pre;
            slice_bsel   <= #1 slice_bsel_swap;
         end

   `CG_CHECK(act, ctl_en, "ch_wr_slicer ctl")
   `CG_CHECK(wr_act, slice_wr_pre | slice_wr | slice_wr_fifo, "ch_wr_slicer data")

endmodule
