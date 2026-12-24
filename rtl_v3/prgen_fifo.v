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
//-- Low-power rewrite: multi-stage clock-gating friendly coding
//--   node 'act' (from the parent)
//--     |- leaf ctl   : pointers + flags          push | pop
//--     |- leaf dout  : output register           push to an empty fifo | pop
//--     `- node fifo_push (not combined with act)
//--          `- leaf fifo[i] : storage            ptr_in == i
//---------------------------------------------------------

module prgen_fifo(clk,reset,act,push,pop,din,dout,empty,full);

   parameter                  WIDTH      = 8;
   parameter                  DEPTH_FULL = 8;

   parameter                  SINGLE     = DEPTH_FULL == 1;
   parameter                  DEPTH      = SINGLE ? 1 : DEPTH_FULL -1;
   parameter                  DEPTH_BITS =
                              (DEPTH <= 2)   ? 1 :
                              (DEPTH <= 4)   ? 2 :
                              (DEPTH <= 8)   ? 3 :
                              (DEPTH <= 16)  ? 4 :
                              (DEPTH <= 32)  ? 5 :
                              (DEPTH <= 64)  ? 6 :
                              (DEPTH <= 128) ? 7 :
                              (DEPTH <= 256) ? 8 : 0; //0 is ilegal

   parameter                  LAST_LINE  = DEPTH-1;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the parent unit
   input                      push;
   input                      pop;
   input [WIDTH-1:0]          din;
   output [WIDTH-1:0]         dout;
   output                     empty;
   output                     full;

   wire                       reg_push;
   wire                       reg_pop;
   wire                       fifo_push;
   wire                       fifo_pop;

   reg [WIDTH-1:0]            dout;
   reg                        dout_empty;
   reg [DEPTH_BITS-1:0]       ptr_in;
   reg [DEPTH_BITS-1:0]       ptr_out;
   reg [DEPTH-1:0]            fullness;

   wire                       dout_empty_nxt;
   wire [DEPTH_BITS-1:0]      ptr_in_nxt;
   wire [DEPTH_BITS-1:0]      ptr_out_nxt;
   reg [DEPTH-1:0]            fullness_in;
   reg [DEPTH-1:0]            fullness_out;
   wire [DEPTH-1:0]           fullness_nxt;

   wire [DEPTH*WIDTH-1:0]     rows;
   reg [WIDTH-1:0]            row_rd;
   wire [WIDTH-1:0]           dout_nxt;
   wire                       ctl_en;
   wire                       dout_en;
   wire                       fifo_empty;
   integer                    ri;


   assign                     fifo_empty = ~(|fullness);
   assign                     reg_push   = push & fifo_empty & (dout_empty | pop);
   assign                     reg_pop    = pop & fifo_empty;
   assign                     fifo_push  = !SINGLE & push & (~reg_push);
   assign                     fifo_pop   = !SINGLE & pop & (~reg_pop);


   //------------------------------------------------ leaf ctl: every control bit moves on push / pop only
   assign                     ctl_en         = push | pop;
   assign                     dout_empty_nxt = (~reg_push) & (reg_pop | (dout_empty & (~fifo_pop)));
   assign                     ptr_in_nxt     = fifo_push & (ptr_in == LAST_LINE)  ? {DEPTH_BITS{1'b0}} : ptr_in + fifo_push;
   assign                     ptr_out_nxt    = fifo_pop  & (ptr_out == LAST_LINE) ? {DEPTH_BITS{1'b0}} : ptr_out + fifo_pop;

   always @(fifo_push or ptr_in)
     begin
        fullness_in         = {DEPTH{1'b0}};
        fullness_in[ptr_in] = fifo_push;
     end

   always @(fifo_pop or ptr_out)
     begin
        fullness_out          = {DEPTH{1'b0}};
        fullness_out[ptr_out] = fifo_pop;
     end

   assign                     fullness_nxt = (fullness & (~fullness_out)) | fullness_in;

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          dout_empty <= #1 1'b1;
          ptr_in     <= #1 {DEPTH_BITS{1'b0}};
          ptr_out    <= #1 {DEPTH_BITS{1'b0}};
          fullness   <= #1 {DEPTH{1'b0}};
       end
     else if (act & ctl_en)
         begin
            dout_empty <= #1 dout_empty_nxt;
            ptr_in     <= #1 ptr_in_nxt;
            ptr_out    <= #1 ptr_out_nxt;
            fullness   <= #1 fullness_nxt;
         end


   //------------------------------------------------ leaf dout
   assign                     dout_en  = reg_push | fifo_pop | reg_pop;
   assign                     dout_nxt = reg_push ? din : fifo_pop ? row_rd : {WIDTH{1'b0}};

   always @(posedge clk or posedge reset)
     if (reset)
       dout <= #1 {WIDTH{1'b0}};
     else if (act & dout_en)
         dout <= #1 dout_nxt;


   //------------------------------------------------ node fifo_push -> storage (no reset: read only after written)
   //array write under one flat condition, as in the original RTL: the row decoder comes from the synthesis tool
   reg [WIDTH-1:0]            fifo [DEPTH-1:0];
   //the storage enable is fifo_push alone, as in the original RTL: a push only comes while act is high
   //a fifo with a single row has no row decoder and keeps act (constant selection, no logic is added)
   wire                       store_en;

   assign                     store_en = (DEPTH > 1) ? fifo_push : act & fifo_push;
   genvar                     gi;



   always @(posedge clk)
     if (store_en)
       fifo[ptr_in] <= #1 din;

   generate
      for (gi = 0; gi < DEPTH; gi = gi + 1)
        begin : row
           assign             rows[gi*WIDTH +: WIDTH] = fifo[gi];
        end
   endgenerate

   always @(ptr_out or rows)
     begin
        row_rd = rows[WIDTH-1:0];
        for (ri = 1; ri < DEPTH; ri = ri + 1)
          if (ptr_out == ri)
            row_rd = rows[ri*WIDTH +: WIDTH];
     end


   assign                     empty = fifo_empty & dout_empty;
   assign                     full  = SINGLE ? !dout_empty : &fullness;

   `CG_CHECK(act, push | pop, "prgen_fifo")

endmodule
