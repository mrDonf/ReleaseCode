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
//-- Low-power rewrite: response pulses form one group, clocked on the edge that sets and the edge that clears them
//---------------------------------------------------------

module dma_axi64_core0_axim_resp(clk,reset,act,slverr,decerr,clr,clr_last,ch_num_resp,resp_full,busy,AID,AVALID,AREADY,RESP,ID,VALID,READY,LAST);

   parameter                  CMD_DEPTH = 8;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the parent unit

   output                     slverr;
   output                     decerr;
   output                     clr;
   output                     clr_last;
   output [2:0]               ch_num_resp;
   output                     resp_full;
   output                     busy;    //responses outstanding or being returned

   input [`CMD_BITS-1:0]      AID;
   input                      AVALID;
   input                      AREADY;

   input [1:0]                RESP;
   output [`CMD_BITS-1:0]     ID;
   input                      VALID;
   input                      READY;
   input                      LAST;


   parameter                  RESP_SLVERR = 2'b10;
   parameter                  RESP_DECERR = 2'b11;


   reg                        slverr;
   reg                        decerr;
   reg                        clr;
   reg                        clr_last;
   reg [2:0]                  ch_num_resp;
   wire                       resp_push;
   wire                       resp_pop;
   wire                       resp_empty;
   wire                       pulse_en;


   assign                     resp_push = AVALID & AREADY;
   assign                     resp_pop  = VALID & READY & LAST;
   assign                     pulse_en  = resp_pop | clr;

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          clr         <= #1 1'b0;
          clr_last    <= #1 1'b0;
          slverr      <= #1 1'b0;
          decerr      <= #1 1'b0;
          ch_num_resp <= #1 3'b000;
       end
     else if (act)
       if (pulse_en)
         begin
            clr         <= #1 resp_pop;
            clr_last    <= #1 resp_pop & ID[3];
            slverr      <= #1 resp_pop & RESP == RESP_SLVERR;
            decerr      <= #1 resp_pop & RESP == RESP_DECERR;
            ch_num_resp <= #1 resp_pop ? ID[2:0] : ch_num_resp;
         end

   prgen_fifo #(`CMD_BITS, CMD_DEPTH)
   resp_fifo(
             .clk(clk),
             .reset(reset),
             .act(act),
             .push(resp_push),
             .pop(resp_pop),
             .din(AID),
             .dout(ID),
             .empty(resp_empty),
             .full(resp_full)
             );

   assign                     busy = (~resp_empty) | resp_pop | clr;

   `CG_CHECK(act, pulse_en, "axim_resp")

endmodule
