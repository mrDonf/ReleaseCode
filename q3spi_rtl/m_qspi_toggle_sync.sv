/*
 * Project      : QSPI_Controller
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-11-03
 * Description  : Transfers a source-domain event toggle to one destination pulse through a
 *                request/acknowledge handshake, retaining one pending event during CDC latency.
 */
`timescale 1ns/1ps

module m_qspi_toggle_sync (
  // Source event clock and reset
  input  wire  i_clk_src,
  input  wire  i_rst_n_src,
  input  wire  i_event_tgl_src,

  // Destination event clock and reset
  input  wire  i_clk_dst,
  input  wire  i_rst_n_dst,
  output logic o_event_pulse_dst
);

  logic reg_event_seen_src;
  logic reg_req_tgl_src;
  logic reg_src_pending;
  logic w_ack_sync_src;
  logic w_req_sync_dst;
  logic reg_req_seen_dst;
  logic reg_ack_tgl_dst;
  logic reg_event_pulse_dst;
  logic w_en_tgl_src;
  logic w_req_new_dst;
  logic w_en_tgl_dst;

  VLSIT_CELL_SYNC_2FF_RN u_dont_touch_ack_sync (
    .CK (i_clk_src),
    .RN (i_rst_n_src),
    .D  (reg_ack_tgl_dst),
    .Q  (w_ack_sync_src)
  );

  VLSIT_CELL_SYNC_2FF_RN u_dont_touch_req_sync (
    .CK (i_clk_dst),
    .RN (i_rst_n_dst),
    .D  (reg_req_tgl_src),
    .Q  (w_req_sync_dst)
  );

  // Capture a changed source toggle and hold the request until its destination acknowledgement.
  // Source handshake. Low power (CG-1): the original block already held its state between events,
  // but through nested branches that synthesis sees as an always-enabled reg_src_pending. The
  // explicit enable is the union of the two original update conditions (acknowledge seen while
  // pending, new event while idle); the next values are unchanged.
  assign w_en_tgl_src = reg_src_pending ? (w_ack_sync_src == reg_req_tgl_src)
                                        : (i_event_tgl_src != reg_event_seen_src);
  always_ff @(posedge i_clk_src, negedge i_rst_n_src) begin : p_ff_toggle_src
    if (!i_rst_n_src) begin
      reg_event_seen_src <= 1'b0;
      reg_req_tgl_src <= 1'b0;
      reg_src_pending <= 1'b0;
    end else if (w_en_tgl_src) begin
      // CG-5 AND/OR form of the original branches: pending -> clear pending; idle -> capture
      // the event level, toggle the request and set pending.
      reg_event_seen_src <= (reg_src_pending & reg_event_seen_src) |
                            (~reg_src_pending & i_event_tgl_src);
      reg_req_tgl_src <= reg_req_tgl_src ^ ~reg_src_pending;
      reg_src_pending <= ~reg_src_pending;
    end
  end

  // Destination handshake. Low power (CG-3, CG-6): the event pulse (originally cleared in every
  // cycle, always enabled) shares one enable with the request/acknowledge flags: the clock opens
  // on a request toggle (set) and in the cycle after it (pulse clear).
  // Original: reg_event_pulse_dst <= 1'b0; if (req != seen) {seen, ack, pulse} <= {req, req, 1}.
  assign w_req_new_dst = (w_req_sync_dst != reg_req_seen_dst);
  assign w_en_tgl_dst  = w_req_new_dst | reg_event_pulse_dst;
  always_ff @(posedge i_clk_dst, negedge i_rst_n_dst) begin : p_ff_toggle_dst
    if (!i_rst_n_dst) begin
      reg_req_seen_dst <= 1'b0;
      reg_ack_tgl_dst <= 1'b0;
      reg_event_pulse_dst <= 1'b0;
    end else if (w_en_tgl_dst) begin
      // seen and ack are loaded with the synchronized request: on a new request this is the
      // original assignment; otherwise the synchronized request already equals seen (no new
      // request) and ack (seen and ack are always loaded together with the same value).
      reg_event_pulse_dst <= w_req_new_dst;
      reg_req_seen_dst <= w_req_sync_dst;
      reg_ack_tgl_dst <= w_req_sync_dst;
    end
  end

`ifndef SYNTHESIS
  // CG-15 exactness: with an enable low, the original next values equal the held values.
  a_cg_tgl_src: assert property (@(posedge i_clk_src) disable iff (!i_rst_n_src)
    !w_en_tgl_src |-> (reg_src_pending ? (w_ack_sync_src != reg_req_tgl_src)
                                       : (i_event_tgl_src == reg_event_seen_src)))
    else $error("CG_ASSERT a_cg_tgl_src");
  a_cg_tgl_dst: assert property (@(posedge i_clk_dst) disable iff (!i_rst_n_dst)
    !w_en_tgl_dst |-> (!w_req_new_dst && (reg_event_pulse_dst == 1'b0)))
    else $error("CG_ASSERT a_cg_tgl_dst");
  // Invariant used by the simplified acknowledge load above.
  a_cg_tgl_dst_ack: assert property (@(posedge i_clk_dst) disable iff (!i_rst_n_dst)
    (reg_ack_tgl_dst == reg_req_seen_dst))
    else $error("CG_ASSERT a_cg_tgl_dst_ack");
`endif

  assign o_event_pulse_dst = reg_event_pulse_dst;

endmodule
