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
//-- Low-power rewrite: all registers under the node 'act' of the AXI read / write master
//--   leaf flags : handshake and page-cross state, loaded on change
//--   leaf cmd   : command attributes              burst_start
//--   leaf addr  : AADDR, ALEN                     burst_start | next_burst_start
//--   leaf reach / max / next : page-cross data    (rare events)
//--   leaf timeout counter (2 parts)
//---------------------------------------------------------

module dma_axi64_core0_axim_cmd(clk,reset,act,ch_num,burst_start,burst_addr,burst_size,end_line_cmd,extra_bit,cmd_port,joint_req,joint_pending,cmd_pending,cmd_full,cmd_split,cmd_num,cmd_line,page_cross,busy,AID,AADDR,APORT,ALEN,ASIZE,AVALID,AREADY,AWVALID,AJOINT,axim_timeout_num,axim_timeout);

   parameter                  AXI_WORD_SIZE = 0 ? 2'b10 : 2'b11;
   parameter                  AXI_3 = 0 ? 2 : 3;

   input                      clk;
   input                      reset;
   input                      act;     //clock-gating term of the parent unit

   input [2:0]                ch_num;
   input                      burst_start;
   input [32-1:0]             burst_addr;
   input [8-1:0]              burst_size;
   input                      end_line_cmd;
   input                      extra_bit;
   input                      cmd_port;
   input                      joint_req;
   output                     joint_pending;
   output                     cmd_pending;
   input                      cmd_full;
   output                     cmd_split;
   output [2:0]               cmd_num;
   output                     cmd_line;
   output                     page_cross;
   output                     busy;    //a register of this module may change in the next cycle

   output [`CMD_BITS-1:0]     AID;
   output [32-1:0]            AADDR;
   output                     APORT;
   output [`LEN_BITS-1:0]     ALEN;
   output [1:0]               ASIZE;
   output                     AVALID;
   input                      AREADY;
   input                      AWVALID;
   output                     AJOINT;

   output [2:0]               axim_timeout_num;
   output                     axim_timeout;


   reg [`CMD_BITS-1:0]        AID;
   reg [`CMD_BITS-1:0]        AID_reg;
   reg [32-1:0]               AADDR;
   reg                        APORT;
   reg [`LEN_BITS-1:0]        ALEN;
   reg [1:0]                  ASIZE;
   reg                        AVALID_reg;
   reg                        AJOINT;

   wire [`CMD_BITS-1:0]       AID_pre;
   wire [32-1:0]              AADDR_pre;
   wire [1:0]                 ASIZE_pre;
   wire [`LEN_BITS-1:0]       ALEN_pre;
   wire [8-1:0]               burst_length;
   wire                       cmd;
   reg                        cmd_pending;
   reg                        cmd_line;
   wire                       cmd_line_pre;

   wire                       high_addr_pre;
   reg                        high_addr;
   wire [8:0]                 burst_reach_pre;
   reg [8:0]                  burst_reach;
   wire                       page_cross;
   wire                       cross_start;
   reg                        cross_start_d;
   wire [8:0]                 max_burst;
   reg [8:0]                  max_burst_d;
   reg                        next_burst;
   reg [8-1:0]                next_burst_size;
   wire                       next_burst_start;

   wire                       next_burst_nxt;
   wire                       cmd_pending_nxt;
   wire                       AVALID_nxt;
   wire                       flags_en;
   wire                       addr_en;
   wire                       reach_en;


   assign                     high_addr_pre    = burst_addr[11:8] == 4'hf;
   assign                     burst_reach_pre  = burst_addr[7:0] + burst_size;
   assign                     page_cross       = high_addr & (burst_reach > {1'b1, {8{1'b0}}});
   assign                     max_burst        = {1'b1, {8{1'b0}}} - burst_addr[7:0];
   assign                     next_burst_start = next_burst & (~AVALID_reg) & (~cmd_full);
   assign                     cross_start      = burst_start & page_cross;

   assign                     cmd_split        = cross_start_d;
   assign                     cmd              = AVALID & AREADY;
   assign                     cmd_num          = AID[2:0];
   assign                     cmd_line_pre     = cmd & AID[6];
   assign                     joint_pending    = AVALID & (~AREADY) & AJOINT;


   //------------------------------------------------ leaf flags
   assign                     next_burst_nxt  = (~next_burst_start) & (cross_start | next_burst);
   assign                     cmd_pending_nxt = burst_start | (cmd_pending & (~(cmd & (~next_burst))));
   assign                     AVALID_nxt      = (~cmd) & ((burst_start & (|burst_size)) | next_burst_start | AVALID_reg);

   assign                     flags_en = {high_addr_pre, cross_start,   next_burst_nxt, cmd_pending_nxt, cmd_line_pre, AVALID_nxt} !=
                                         {high_addr,     cross_start_d, next_burst,     cmd_pending,     cmd_line,     AVALID_reg};

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          high_addr     <= #1 1'b0;
          cross_start_d <= #1 1'b0;
          next_burst    <= #1 1'b0;
          cmd_pending   <= #1 1'b0;
          cmd_line      <= #1 1'b0;
          AVALID_reg    <= #1 1'b0;
       end
     else if (act)
       if (flags_en)
         begin
            high_addr     <= #1 high_addr_pre;
            cross_start_d <= #1 cross_start;
            next_burst    <= #1 next_burst_nxt;
            cmd_pending   <= #1 cmd_pending_nxt;
            cmd_line      <= #1 cmd_line_pre;
            AVALID_reg    <= #1 AVALID_nxt;
         end


   //------------------------------------------------ leaves of the page-cross data
   assign                     reach_en = high_addr_pre & (burst_reach_pre != burst_reach);

   always @(posedge clk or posedge reset)
     if (reset)
       burst_reach <= #1 {9{1'b0}};
     else if (act)
       if (reach_en)
         burst_reach <= #1 burst_reach_pre;

   always @(posedge clk or posedge reset)
     if (reset)
       max_burst_d <= #1 {9{1'b0}};
     else if (act)
       if (cross_start)
         max_burst_d <= #1 max_burst;

   always @(posedge clk or posedge reset)
     if (reset)
       next_burst_size <= #1 {8{1'b0}};
     else if (act)
       if (cross_start | cross_start_d)
         next_burst_size <= #1 cross_start ? burst_size : next_burst_size - max_burst_d;


   //------------------------------------------------ leaf cmd
   assign                     AID_pre = {
                                         end_line_cmd,   //[6]
                                         ASIZE_pre[1:0], //[5:4]
                                         extra_bit,      //[3]
                                         ch_num[2:0]     //[2:0]
                                         };

   assign                     AADDR_pre = burst_addr;

   assign                     ASIZE_pre =
                              burst_size == 'd1 ? 2'b00 :
                              burst_size == 'd2 ? 2'b01 :
                              burst_size == 'd4 ? 2'b10 :
                              AXI_WORD_SIZE;

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          AID_reg <= #1 {`CMD_BITS{1'b0}};
          ASIZE   <= #1 {2{1'b0}};
          AJOINT  <= #1 1'b0;
          APORT   <= #1 1'b0;
       end
     else if (act)
       if (burst_start)
         begin
            AID_reg <= #1 AID_pre;
            ASIZE   <= #1 ASIZE_pre;
            AJOINT  <= #1 joint_req;
            APORT   <= #1 cmd_port;
         end

   always @(AID_reg or next_burst)
     begin
        AID               = AID_reg;
        AID[`ID_END_LINE] = AID_reg[`ID_END_LINE] & (~next_burst);
        AID[`ID_LAST]     = AID_reg[`ID_LAST] & (~next_burst);
     end


   //------------------------------------------------ leaf addr
   assign                     burst_length =
                              next_burst    ? next_burst_size :
                              page_cross    ? max_burst       : burst_size;

   assign                     ALEN_pre =
                              burst_length[8-1:AXI_3] == 'd0 ? {`LEN_BITS{1'b0}} :
                              burst_length[8-1:AXI_3] - 1'b1;

   assign                     addr_en = burst_start | next_burst_start;

   always @(posedge clk or posedge reset)
     if (reset)
       begin
          AADDR <= #1 {32{1'b0}};
          ALEN  <= #1 {`LEN_BITS{1'b0}};
       end
     else if (act)
       if (addr_en)
         begin
            AADDR <= #1 next_burst_start ? {AADDR[32-1:12] + 1'b1, {12{1'b0}}} : AADDR_pre; //next 4KB page
            ALEN  <= #1 ALEN_pre;
         end


   assign                     AVALID = AJOINT ? AVALID_reg & (~AWVALID) : AVALID_reg;

   assign                     busy   = flags_en | reach_en | AVALID_reg | next_burst | cross_start_d | cmd_pending;


   dma_axi64_core0_axim_timeout  dma_axi64_axim_timeout (
                         .clk(clk),
                         .reset(reset),
                         .act(act),
                         .VALID(AVALID),
                         .READY(AREADY),
                         .ID(AID),
                         .axim_timeout_num(axim_timeout_num),
                         .axim_timeout(axim_timeout)
                         );

   `CG_CHECK(act, flags_en | reach_en | addr_en | cross_start_d, "axim_cmd")

endmodule
