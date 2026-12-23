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
//-- Low-power rewrite: one leaf, clocked only by a register write or by a status bit that is not set yet
//---------------------------------------------------------

module  prgen_rawstat (clk,reset,act,clear,write,pwdata,int_bus,rawstat);

   parameter                  SIZE = 32;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the parent block

   input                      clear;
   input                      write;
   input [SIZE-1:0]           pwdata;
   input [SIZE-1:0]           int_bus;

   output [SIZE-1:0]          rawstat;

   reg [SIZE-1:0]             rawstat;
   wire [SIZE-1:0]            write_bus;
   wire [SIZE-1:0]            clear_bus;
   wire [SIZE-1:0]            rawstat_nxt;
   wire                       rawstat_en;


   assign                     write_bus   = {SIZE{write}} & pwdata;
   assign                     clear_bus   = {SIZE{clear}} & pwdata;
   assign                     rawstat_nxt = (rawstat | int_bus | write_bus) & (~clear_bus);
   assign                     rawstat_en  = write | clear | (|(int_bus & (~rawstat)));

   always @(posedge clk or posedge reset)
     if (reset)
       rawstat <= #1 {SIZE{1'b0}};
     else if (act)
       if (rawstat_en)
         rawstat <= #1 rawstat_nxt;

   `CG_CHECK(act, rawstat_en, "prgen_rawstat")

endmodule
