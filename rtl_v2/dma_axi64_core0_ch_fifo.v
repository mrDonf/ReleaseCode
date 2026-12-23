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
//--   node wr_act (fifo write path) -- node mem_wr -- leaf row (64 bits, read-modify-write)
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


   //array write of a full row under one flat condition, as in the original RTL: bytes that are not selected keep their value
   reg [64-1:0]               mem [4-1:0];
   wire                       mem_wr;
   wire [64-1:0]              BitSEL;
   wire [64-1:0]              DIN_BitSEL;

   assign                     mem_wr     = wr_act & WR;
   assign                     BitSEL     = {{8{BSEL[7]}}, {8{BSEL[6]}}, {8{BSEL[5]}}, {8{BSEL[4]}},
                                            {8{BSEL[3]}}, {8{BSEL[2]}}, {8{BSEL[1]}}, {8{BSEL[0]}}};
   assign                     DIN_BitSEL = (mem[WR_ADDR] & ~BitSEL) | (DIN & BitSEL);
   assign                     Mem        = {mem[3], mem[2], mem[1], mem[0]};

   always @(posedge CLK)
     if (mem_wr)
       mem[WR_ADDR] <= #1 DIN_BitSEL;

   always @(posedge CLK)
     if (rd_act & RD)
         DOUT <= #1 Mem[RD_ADDR*64 +: 64];

endmodule
