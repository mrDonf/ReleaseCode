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
//-- Low-power rewrite of the data fifo storage
//--   node wr_act (fifo write path) -- node WR & row -- leaf byte (no read-modify-write path any more)
//--   node rd_act (fifo read path)  -- leaf DOUT
//---------------------------------------------------------

module dma_axi64_core0_ch_fifo (CLK,wr_act,rd_act,WR,RD,WR_ADDR,RD_ADDR,DIN,BSEL,DOUT);

   input                      CLK;
   input                      wr_act;  //clock-gating term of the fifo write path
   input                      rd_act;  //clock-gating term of the fifo read path

   input                      WR;
   input                      RD;
   input [5-3-1:0]            WR_ADDR;
   input [5-3-1:0]            RD_ADDR;
   input [64-1:0]             DIN;
   input [8-1:0]              BSEL;
   output [64-1:0]            DOUT;

   wire [4*64-1:0]            Mem;
   reg [64-1:0]               DOUT;


   genvar                     r, b;
   generate
      for (r = 0; r < 4; r = r + 1)
        begin : row
           wire               row_wr;

           assign             row_wr = WR & (WR_ADDR == r);

           for (b = 0; b < 8; b = b + 1)
             begin : lane
                reg [7:0]     byte_q;
                wire          byte_sel;

                assign        byte_sel = BSEL[b];
                assign        Mem[r*64+b*8 +: 8] = byte_q;

                always @(posedge CLK)
                  if (wr_act)
                    if (row_wr)
                      if (byte_sel)
                        byte_q <= #1 DIN[b*8 +: 8];
             end
        end
   endgenerate

   always @(posedge CLK)
     if (rd_act)
       if (RD)
         DOUT <= #1 Mem[RD_ADDR*64 +: 64];

endmodule
