/*
 * Project      : QSPI_Controller
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-11-03
 * Description  : Packs serial response bytes into AXI narrow/full-width beats while preserving
 *                R-channel backpressure and converting controller aborts to SLVERR responses.
 */
`timescale 1ns/1ps

module m_qspi_xip_rsp_pack #(
  // Parameter Description: AXI XIP response data width.
  // Parameter values: 32, 64 or 128; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_DATA_W = 32'd32,
  // Parameter Description: AXI XIP response address width.
  // Parameter values: 32 through 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_ADDR_W = 32'd32,
  localparam logic [31:0] LPARA_FIFO_DATA_W = 32'd36,
  localparam logic [31:0] LPARA_BUS_BYTES = PARA_AXI_DATA_W / 32'd8,
  localparam logic [31:0] LPARA_BUS_BYTE_LSB = $clog2(LPARA_BUS_BYTES),
  localparam logic [31:0] LPARA_BYTE_W = 32'd8,
  localparam logic [31:0] LPARA_COUNT_W = 32'd3,
  localparam logic [31:0] LPARA_IDX_W = LPARA_BUS_BYTE_LSB + 32'd1,
  localparam logic [31:0] LPARA_FIFO_COUNT_LSB = 32'd32,
  localparam logic [31:0] LPARA_RESP_OKAY = 32'd0,
  localparam logic [31:0] LPARA_RESP_SLVERR = 32'd2,
  localparam logic [31:0] LPARA_LANE_ADDR_W = (LPARA_BUS_BYTE_LSB == 32'd0) ? 32'd1 : LPARA_BUS_BYTE_LSB
) (
  // AXI response clock and reset
  input  wire                          i_clk_axi,
  input  wire                          i_rst_n_axi,

  // Current accepted burst metadata from the AXI XIP subordinate
  input  wire                          i_burst_active,
  input  wire  [PARA_AXI_ADDR_W-1:0]   i_burst_addr,
  input  wire  [7:0]                   i_burst_len,
  input  wire  [2:0]                   i_burst_size,

  // Asynchronous FIFO read side
  input  wire  [LPARA_FIFO_DATA_W-1:0] i_fifo_data,
  input  wire                          i_fifo_empty,
  output logic                         o_fifo_pop,

  // AXI response stream toward the XIP subordinate
  output logic                         o_rsp_valid,
  input  wire                          i_rsp_ready,
  output logic [PARA_AXI_DATA_W-1:0]   o_rsp_data,
  output logic [1:0]                   o_rsp_resp,
  output logic                         o_rsp_last
);

  logic reg_active;
  logic reg_stream_err;
  logic reg_word_valid;
  logic [31:0] reg_word_data;
  logic [2:0] reg_word_bytes;
  logic [2:0] reg_word_byte_idx;
  logic [2:0] reg_beat_byte_count;
  logic [8:0] reg_beats_left;
  logic [2:0] reg_beat_size;
  // Only the byte-lane offset bits of the beat address are read (w_bus_lane_idx), and the upper
  // bits never feed them (carries only go upward), so the register keeps only those bits
  // (original: PARA_AXI_ADDR_W bits, upper bits unobservable).
  logic [LPARA_LANE_ADDR_W-1:0] reg_beat_addr;
  logic [PARA_AXI_DATA_W-1:0] reg_pack_data;
  logic [PARA_AXI_DATA_W-1:0] w_pack_data_nxt;
  logic [LPARA_BUS_BYTE_LSB:0] w_bus_lane_idx;
  logic [2:0] w_beat_bytes;
  logic w_fifo_pop;
  logic w_rsp_handshake;
  logic w_word_byte_consume;
  logic w_beat_complete;
  logic w_stream_err_rsp;
  logic reg_rsp_valid;
  logic [PARA_AXI_DATA_W-1:0] reg_rsp_data;
  logic [1:0] reg_rsp_resp;
  logic reg_rsp_last;
  logic w_n_active;
  logic w_n_stream_err;
  logic w_n_word_valid;
  logic [31:0] w_n_word_data;
  logic [2:0] w_n_word_bytes;
  logic [2:0] w_n_word_byte_idx;
  logic [2:0] w_n_beat_byte_count;
  logic [8:0] w_n_beats_left;
  logic [2:0] w_n_beat_size;
  logic [LPARA_LANE_ADDR_W-1:0] w_n_beat_addr;
  logic [PARA_AXI_DATA_W-1:0] w_n_pack_data;
  logic w_n_rsp_valid;
  logic [PARA_AXI_DATA_W-1:0] w_n_rsp_data;
  logic [1:0] w_n_rsp_resp;
  logic w_n_rsp_last;
  logic w_start;
  logic w_en_word;
  logic w_en_wdata;
  logic w_en_beat;
  logic w_en_burst;
  logic w_en_rsp;
  logic w_b_word_valid;
  logic w_b_rsp_valid;
  logic [2:0] w_b_word_bytes;
  logic [2:0] w_b_word_byte_idx;
  logic [PARA_AXI_DATA_W-1:0] w_b_rsp_data;
  logic [1:0] w_b_rsp_resp;
  logic w_b_rsp_last;

  // Read one FIFO word at a time and place each serial byte into its AXI lane.
  always_comb begin : p_com_xip_rsp
    w_beat_bytes = 3'd1 << reg_beat_size;
    w_bus_lane_idx = {{(LPARA_IDX_W-LPARA_COUNT_W){1'b0}},
                      reg_beat_addr[LPARA_BUS_BYTE_LSB-1:0]} +
                     {{(LPARA_IDX_W-LPARA_COUNT_W){1'b0}}, reg_beat_byte_count};
    w_pack_data_nxt = reg_pack_data;
    w_pack_data_nxt[(w_bus_lane_idx * LPARA_BYTE_W) +: LPARA_BYTE_W] =
      reg_word_data[(reg_word_byte_idx * LPARA_BYTE_W) +: LPARA_BYTE_W];
    w_fifo_pop = reg_active & ~reg_stream_err & ~reg_rsp_valid &
                 ~reg_word_valid & ~i_fifo_empty;
    o_fifo_pop = w_fifo_pop;
    w_word_byte_consume = reg_active & ~reg_stream_err & ~reg_rsp_valid &
                          reg_word_valid & (reg_word_bytes != 3'd0);
    w_beat_complete = w_word_byte_consume &
                      ((reg_beat_byte_count + 3'd1) >= w_beat_bytes);
    w_stream_err_rsp = reg_active & reg_stream_err & ~reg_rsp_valid;
    w_rsp_handshake = reg_rsp_valid & i_rsp_ready;
    o_rsp_valid = reg_rsp_valid;
    o_rsp_data = reg_rsp_data;
    o_rsp_resp = reg_rsp_resp;
    o_rsp_last = reg_rsp_last;
  end

  // Response packer next state: the original single always_ff body, unchanged except that it now
  // computes next values (w_n_*) that the grouped registers below load under exact enables.
  // Original: every register of this block was clocked in every AXI cycle with the result of this
  // logic, so reg_active, reg_stream_err, reg_word_valid and reg_beat_addr were always enabled.
  always_comb begin : p_com_xip_rsp_nxt
    w_n_active = reg_active;
    w_n_stream_err = reg_stream_err;
    w_n_word_valid = reg_word_valid;
    w_n_word_data = reg_word_data;
    w_n_word_bytes = reg_word_bytes;
    w_n_word_byte_idx = reg_word_byte_idx;
    w_n_beat_byte_count = reg_beat_byte_count;
    w_n_beats_left = reg_beats_left;
    w_n_beat_size = reg_beat_size;
    w_n_beat_addr = reg_beat_addr;
    w_n_pack_data = reg_pack_data;
    w_n_rsp_valid = reg_rsp_valid;
    w_n_rsp_data = reg_rsp_data;
    w_n_rsp_resp = reg_rsp_resp;
    w_n_rsp_last = reg_rsp_last;

    if (i_burst_active && !reg_active) begin
      w_n_active = 1'b1;
      w_n_stream_err = 1'b0;
      w_n_word_valid = 1'b0;
      w_n_word_bytes = 3'd0;
      w_n_word_byte_idx = 3'd0;
      w_n_beat_byte_count = 3'd0;
      w_n_beats_left = {1'b0, i_burst_len} + 9'd1;
      w_n_beat_size = i_burst_size;
      w_n_beat_addr = i_burst_addr[LPARA_LANE_ADDR_W-1:0];
      w_n_pack_data = '0;
      w_n_rsp_valid = 1'b0;
    end

    if (w_fifo_pop) begin
      if (i_fifo_data[LPARA_FIFO_DATA_W-1] ||
          (i_fifo_data[LPARA_FIFO_COUNT_LSB +: LPARA_COUNT_W] == 3'd0)) begin
        w_n_word_valid = 1'b0;
        w_n_word_bytes = 3'd0;
        w_n_word_byte_idx = 3'd0;
        w_n_stream_err = 1'b1;
      end else begin
        w_n_word_valid = 1'b1;
        w_n_word_data = i_fifo_data[31:0];
        w_n_word_bytes = i_fifo_data[LPARA_FIFO_COUNT_LSB +: LPARA_COUNT_W];
        w_n_word_byte_idx = 3'd0;
      end
    end

    if (w_word_byte_consume) begin
      w_n_pack_data = w_pack_data_nxt;
      w_n_beat_byte_count = reg_beat_byte_count + 3'd1;
      if (reg_word_bytes == 3'd1) begin
        w_n_word_valid = 1'b0;
        w_n_word_bytes = 3'd0;
        w_n_word_byte_idx = 3'd0;
      end else begin
        w_n_word_bytes = reg_word_bytes - 3'd1;
        w_n_word_byte_idx = reg_word_byte_idx + 3'd1;
      end
      if (w_beat_complete) begin
        w_n_rsp_valid = 1'b1;
        w_n_rsp_data = w_pack_data_nxt;
        w_n_rsp_resp = LPARA_RESP_OKAY[1:0];
        w_n_rsp_last = (reg_beats_left == 9'd1);
      end
    end

    if (w_stream_err_rsp) begin
      w_n_rsp_valid = 1'b1;
      w_n_rsp_data = '0;
      w_n_rsp_resp = LPARA_RESP_SLVERR[1:0];
      w_n_rsp_last = (reg_beats_left == 9'd1);
    end

    if (w_rsp_handshake) begin
      w_n_rsp_valid = 1'b0;
      if (reg_beats_left == 9'd1) begin
        w_n_active = 1'b0;
        w_n_beats_left = 9'd0;
      end else begin
        w_n_beats_left = reg_beats_left - 9'd1;
        w_n_beat_addr = reg_beat_addr + LPARA_LANE_ADDR_W'(32'd1 << reg_beat_size);
      end
      w_n_pack_data = '0;
      w_n_beat_byte_count = 3'd0;
    end
  end

  // Burst start condition of the original first branch.
  assign w_start = i_burst_active & ~reg_active;

  // Enable groups (CG-1, CG-6). Each enable covers every condition of the original block that
  // can write a member of the group:
  //   word  : start, FIFO pop, byte consume
  //   wdata : FIFO pop (word data is written only by a pop of a good word)
  //   beat  : start, byte consume, response handshake
  //   burst : start, FIFO pop (stream error), response handshake
  //   rsp   : start, beat complete, stream-error response, response handshake
  assign w_en_word  = w_start | w_fifo_pop | w_word_byte_consume;
  assign w_en_wdata = w_fifo_pop;
  assign w_en_beat  = w_start | w_word_byte_consume | w_rsp_handshake;
  assign w_en_burst = w_start | w_fifo_pop | w_rsp_handshake;
  assign w_en_rsp   = w_start | w_beat_complete | w_stream_err_rsp | w_rsp_handshake;

  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_xip_rsp_word
    if (!i_rst_n_axi) begin
      reg_word_valid    <= 1'b0;
      reg_word_bytes    <= 3'd0;
      reg_word_byte_idx <= 3'd0;
    end else if (w_en_word) begin
      reg_word_valid <= w_b_word_valid;
      reg_word_bytes <= w_b_word_bytes;
      reg_word_byte_idx <= w_b_word_byte_idx;
    end
  end

  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_xip_rsp_wdata
    if (!i_rst_n_axi)
      reg_word_data <= 32'd0;
    else if (w_en_wdata)
      reg_word_data <= w_n_word_data;
  end

  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_xip_rsp_beat
    if (!i_rst_n_axi) begin
      reg_beat_byte_count <= 3'd0;
      reg_pack_data       <= '0;
    end else if (w_en_beat) begin
      reg_beat_byte_count <= w_n_beat_byte_count;
      reg_pack_data <= w_n_pack_data;
    end
  end

  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_xip_rsp_burst
    if (!i_rst_n_axi) begin
      reg_active     <= 1'b0;
      reg_stream_err <= 1'b0;
      reg_beats_left <= 9'd0;
      reg_beat_size  <= 3'd0;
      reg_beat_addr  <= '0;
    end else if (w_en_burst) begin
      reg_active <= w_n_active;
      reg_stream_err <= w_n_stream_err;
      reg_beats_left <= w_n_beats_left;
      reg_beat_size <= w_n_beat_size;
      reg_beat_addr <= w_n_beat_addr;
    end
  end

  always_ff @(posedge i_clk_axi, negedge i_rst_n_axi) begin : p_ff_xip_rsp_rsp
    if (!i_rst_n_axi) begin
      reg_rsp_valid <= 1'b0;
      reg_rsp_data  <= '0;
      reg_rsp_resp  <= LPARA_RESP_SLVERR[1:0];
      reg_rsp_last  <= 1'b0;
    end else if (w_en_rsp) begin
      reg_rsp_valid <= w_b_rsp_valid;
      reg_rsp_data <= w_b_rsp_data;
      reg_rsp_resp <= w_b_rsp_resp;
      reg_rsp_last <= w_b_rsp_last;
    end
  end

`ifndef SYNTHESIS
  // CG-15 exactness: with a group enable low, the original next values equal the held values.
  a_cg_xip_rsp_word: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi)
    !w_en_word |-> ({w_n_word_valid, w_n_word_bytes, w_n_word_byte_idx} ==
                    {reg_word_valid, reg_word_bytes, reg_word_byte_idx}))
    else $error("CG_ASSERT a_cg_xip_rsp_word");
  a_cg_xip_rsp_wdata: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi)
    !w_en_wdata |-> (w_n_word_data == reg_word_data))
    else $error("CG_ASSERT a_cg_xip_rsp_wdata");
  a_cg_xip_rsp_beat: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi)
    !w_en_beat |-> ({w_n_beat_byte_count, w_n_pack_data} == {reg_beat_byte_count, reg_pack_data}))
    else $error("CG_ASSERT a_cg_xip_rsp_beat");
  a_cg_xip_rsp_burst: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi)
    !w_en_burst |-> ({w_n_active, w_n_stream_err, w_n_beats_left, w_n_beat_size, w_n_beat_addr} ==
                     {reg_active, reg_stream_err, reg_beats_left, reg_beat_size, reg_beat_addr}))
    else $error("CG_ASSERT a_cg_xip_rsp_burst");
  a_cg_xip_rsp_rsp: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi)
    !w_en_rsp |-> ({w_n_rsp_valid, w_n_rsp_data, w_n_rsp_resp, w_n_rsp_last} ==
                   {reg_rsp_valid, reg_rsp_data, reg_rsp_resp, reg_rsp_last}))
    else $error("CG_ASSERT a_cg_xip_rsp_rsp");
`endif

  // CG-5: AND/OR next values (same function as the procedural w_n_* above, last
  // assignment wins) so that the flags stay in their enable group.
  assign w_b_word_valid = ~(w_word_byte_consume & (reg_word_bytes == 3'd1)) & ((w_fifo_pop & ~(i_fifo_data[LPARA_FIFO_DATA_W-1] | (i_fifo_data[LPARA_FIFO_COUNT_LSB +: LPARA_COUNT_W] == 3'd0))) | (~w_fifo_pop & ~w_start & reg_word_valid));
  assign w_b_rsp_valid = ~w_rsp_handshake & (w_beat_complete | w_stream_err_rsp | (~w_start & reg_rsp_valid));

`ifndef SYNTHESIS
  a_cg_xrsp_word_valid: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi) (w_b_word_valid == w_n_word_valid))
    else $error("CG_ASSERT a_cg_xrsp_word_valid");
  a_cg_xrsp_rsp_valid: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi) (w_b_rsp_valid == w_n_rsp_valid))
    else $error("CG_ASSERT a_cg_xrsp_rsp_valid");
`endif

  // CG-5: AND/OR next values (same function as the procedural w_n_* above, last
  // assignment wins) so that the flags stay in their enable group.
  assign w_b_word_bytes = ({3{w_fifo_pop & ~(i_fifo_data[LPARA_FIFO_DATA_W-1] | (i_fifo_data[LPARA_FIFO_COUNT_LSB +: LPARA_COUNT_W] == 3'd0))}} & i_fifo_data[LPARA_FIFO_COUNT_LSB +: LPARA_COUNT_W]) | ({3{w_word_byte_consume & ~(reg_word_bytes == 3'd1)}} & (reg_word_bytes - 3'd1)) | ({3{(~w_start & ~w_fifo_pop & ~w_word_byte_consume)}} & reg_word_bytes);
  assign w_b_word_byte_idx = ({3{w_word_byte_consume & ~(reg_word_bytes == 3'd1)}} & (reg_word_byte_idx + 3'd1)) | ({3{(~w_start & ~w_fifo_pop & ~w_word_byte_consume)}} & reg_word_byte_idx);
  assign w_b_rsp_data = ({PARA_AXI_DATA_W{w_beat_complete}} & w_pack_data_nxt) | ({PARA_AXI_DATA_W{~w_beat_complete & ~w_stream_err_rsp}} & reg_rsp_data);
  assign w_b_rsp_resp = ({2{w_beat_complete}} & LPARA_RESP_OKAY[1:0]) | ({2{w_stream_err_rsp}} & LPARA_RESP_SLVERR[1:0]) | ({2{~w_beat_complete & ~w_stream_err_rsp}} & reg_rsp_resp);
  assign w_b_rsp_last = ((w_beat_complete | w_stream_err_rsp) & (reg_beats_left == 9'd1)) | (~(w_beat_complete | w_stream_err_rsp) & reg_rsp_last);

`ifndef SYNTHESIS
  a_cg_xrsp2_word_bytes: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi) (w_b_word_bytes == w_n_word_bytes))
    else $error("CG_ASSERT a_cg_xrsp2_word_bytes");
  a_cg_xrsp2_word_byte_idx: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi) (w_b_word_byte_idx == w_n_word_byte_idx))
    else $error("CG_ASSERT a_cg_xrsp2_word_byte_idx");
  a_cg_xrsp2_rsp_data: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi) (w_b_rsp_data == w_n_rsp_data))
    else $error("CG_ASSERT a_cg_xrsp2_rsp_data");
  a_cg_xrsp2_rsp_resp: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi) (w_b_rsp_resp == w_n_rsp_resp))
    else $error("CG_ASSERT a_cg_xrsp2_rsp_resp");
  a_cg_xrsp2_rsp_last: assert property (@(posedge i_clk_axi) disable iff (!i_rst_n_axi) (w_b_rsp_last == w_n_rsp_last))
    else $error("CG_ASSERT a_cg_xrsp2_rsp_last");
`endif

endmodule
