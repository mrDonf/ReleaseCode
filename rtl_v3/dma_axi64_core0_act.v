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
//-- New module: activity controller of the core (TRM 4.16, clock gate 1)
//--   The only always-clocked registers of the core. Every flag is a registered superset of
//--   "a register of the unit may change in this cycle", computed one cycle ahead:
//--      a unit may stop when none of its registers changed in this cycle (fixpoint) and none of its
//--      inputs changes; it is woken by an APB write, a channel start or a running neighbour.
//--   Clock-gating tree seen by synthesis (the AND terms below are the common enables of the stages):
//--      core_act -+- core control and watchdog leaves
//--                +- ch_act[i] -- channel leaves / fifo write path / fifo read path
//--                +- rdm_act   -- AXI read master leaves / fifo rows
//--                `- wrm_act   -- AXI write master leaves / fifo rows
//---------------------------------------------------------

module dma_axi64_core0_act(clk,reset,cfg_wr,ch_busy,ch_rd_wake,ch_wr_wake,rdm_busy,wrm_busy,joint_stall_lead,ctrl_busy,wdt_busy,core_act,ch_act,rdm_act,wrm_act);

   input                      clk;
   input                      reset;

   input                      cfg_wr;           //write access to the general or to a channel configuration block
   input [7:0]                ch_busy;          //channel is running, or one of its registers changes in this cycle
   input [7:0]                ch_rd_wake;       //channel may start a read burst, or its read address / size changes
   input [7:0]                ch_wr_wake;       //channel may start a write burst, or its write address / size changes
   input                      rdm_busy;
   input                      wrm_busy;
   input                      joint_stall_lead; //joint_stall (input of the read master) changes
   input                      ctrl_busy;
   input                      wdt_busy;

   output                     core_act;
   output [7:0]               ch_act;
   output                     rdm_act;
   output                     wrm_act;

   reg                        core_act_reg;
   reg                        ch_act_reg;
   reg                        rdm_act_reg;
   reg                        wrm_act_reg;

   wire                       core_nxt;
   wire                       ch_nxt;
   wire                       rdm_nxt;
   wire                       wrm_nxt;


   assign                     rdm_nxt  = rdm_busy | (|ch_rd_wake) | joint_stall_lead;
   assign                     wrm_nxt  = wrm_busy | (|ch_wr_wake);
   assign                     ch_nxt   = cfg_wr | (|ch_busy) | rdm_nxt | wrm_nxt; //one flag: single channel build
   assign                     core_nxt = ch_nxt | ctrl_busy | wdt_busy;

   //all units run after reset until they have settled
   always @(posedge clk or posedge reset)
     if (reset)
       begin
          core_act_reg <= #1 1'b1;
          ch_act_reg   <= #1 1'b1;
          rdm_act_reg  <= #1 1'b1;
          wrm_act_reg  <= #1 1'b1;
       end
     else
       begin
          core_act_reg <= #1 core_nxt;
          ch_act_reg   <= #1 ch_nxt;
          rdm_act_reg  <= #1 rdm_nxt;
          wrm_act_reg  <= #1 wrm_nxt;
       end

   assign                     core_act = core_act_reg;
   assign                     ch_act   = {8{ch_act_reg}}; //one register, no AND: core_nxt covers ch_nxt, rdm_nxt and wrm_nxt,
   assign                     rdm_act  = rdm_act_reg;     //so core_act is always high when one of these is high
   assign                     wrm_act  = wrm_act_reg;

endmodule
