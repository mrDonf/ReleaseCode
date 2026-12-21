/*
 * Project      : QSPI_Controller
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-11-02
 * Description  : APB target TX head for first-bit setup and tokenized sample-domain acknowledgement
 *                (DEC-017, DEC-018). Payload stays stable until the full word is sampled.
 */
`timescale 1ns/1ps

module m_qspi_target_tx_head (
  // APB source clock and reset
  input  wire         i_clk_apb,
  input  wire         i_rst_n_apb,

  // APB write and status
  input  wire         i_head_push,
  input  wire  [31:0] i_head_data,
  output logic        o_head_full,
  output logic [31:0] o_head_data,
  output logic        o_head_token,

  // Target sample-edge clock and reset
  input  wire         i_clk_tgt_sample,
  input  wire         i_rst_n_tgt_sample,

  // Target consumption event
  input  wire         i_head_pop
);

  // APB-owned payload and valid state; payload remains stable during the bundled-data transfer.
  logic [31:0] reg_head_data_apb;
  logic reg_head_full_apb;
  logic reg_head_token_apb;
  logic reg_ack_tgl_tgt;
  logic reg_ack_sync_1;
  logic reg_ack_sync_2;
  logic reg_ack_seen_apb;

  logic w_head_ack_new;
  logic w_head_load;
  logic w_en_head_flags;
  logic w_n_ack_seen_apb;
  logic w_n_head_full_apb;
  logic w_n_head_token_apb;
  logic [31:0] w_n_head_data_apb;

  // Target acknowledgement synchronization and APB head-slot update.
  always_ff @(posedge i_clk_apb, negedge i_rst_n_apb) begin : p_ff_head_apb
    if (!i_rst_n_apb) begin
      reg_ack_sync_1 <= 1'b0;
      reg_ack_sync_2 <= 1'b0;
    end else begin
      reg_ack_sync_1 <= reg_ack_tgl_tgt;
      reg_ack_sync_2 <= reg_ack_sync_1;
    end
  end

  // Low power (CG-3, CG-5, CG-6): the head slot (data, full, token, acknowledge-seen) is one
  // group. Originally data+token shared the push enable while full and ack_seen each had a
  // private 1-bit enable below the gating width. The enable is the union of the original
  // acknowledge and push conditions; next values are in AND/OR form (no feedback multiplexer).
  assign w_head_ack_new  = (reg_ack_sync_2 != reg_ack_seen_apb);
  assign w_head_load     = ~w_head_ack_new & i_head_push & ~reg_head_full_apb;
  assign w_en_head_flags = w_head_ack_new | w_head_load;
  assign w_n_ack_seen_apb   = reg_ack_sync_2;
  assign w_n_head_full_apb  = w_head_load;
  assign w_n_head_token_apb = reg_head_token_apb ^ w_head_load;
  assign w_n_head_data_apb  = ({32{w_head_load}} & i_head_data) |
                              ({32{~w_head_load}} & reg_head_data_apb);

  always_ff @(posedge i_clk_apb, negedge i_rst_n_apb) begin : p_ff_head_apb_slot
    if (!i_rst_n_apb) begin
      reg_head_data_apb <= 32'd0;
      reg_head_full_apb <= 1'b0;
      reg_head_token_apb <= 1'b0;
      reg_ack_seen_apb <= 1'b0;
    end else if (w_en_head_flags) begin
      reg_head_data_apb <= w_n_head_data_apb;
      reg_head_full_apb <= w_n_head_full_apb;
      reg_head_token_apb <= w_n_head_token_apb;
      reg_ack_seen_apb <= w_n_ack_seen_apb;
    end
  end

`ifndef SYNTHESIS
  // Original next values: ack_new -> {ack_seen, full} <= {sync_2, 0};
  // else push & ~full -> {data, full, token} <= {i_head_data, 1, ~token}.
  logic w_o_full, w_o_tok, w_o_seen; logic [31:0] w_o_data;
  assign w_o_seen = w_head_ack_new ? reg_ack_sync_2 : reg_ack_seen_apb;
  assign w_o_full = w_head_ack_new ? 1'b0 : (w_head_load ? 1'b1 : reg_head_full_apb);
  assign w_o_tok  = w_head_load ? ~reg_head_token_apb : reg_head_token_apb;
  assign w_o_data = w_head_load ? i_head_data : reg_head_data_apb;
  // CG-15: with the enable low the original next values equal the held values; with it high the
  // AND/OR next values equal the original ones.
  a_cg_head_flags: assert property (@(posedge i_clk_apb) disable iff (!i_rst_n_apb)
    !w_en_head_flags |-> ({w_o_data, w_o_full, w_o_tok, w_o_seen} ==
                          {reg_head_data_apb, reg_head_full_apb, reg_head_token_apb, reg_ack_seen_apb}))
    else $error("CG_ASSERT a_cg_head_flags");
  a_cg_head_flags_bool: assert property (@(posedge i_clk_apb) disable iff (!i_rst_n_apb)
    w_en_head_flags |-> ({w_n_head_data_apb, w_n_head_full_apb, w_n_head_token_apb, w_n_ack_seen_apb} ==
                         {w_o_data, w_o_full, w_o_tok, w_o_seen}))
    else $error("CG_ASSERT a_cg_head_flags_bool");
`endif

  // Target acknowledges a head token once, after its full word has been sampled.
  always_ff @(posedge i_clk_tgt_sample, negedge i_rst_n_tgt_sample) begin : p_ff_head_tgt
    if (!i_rst_n_tgt_sample)
      reg_ack_tgl_tgt <= 1'b0;
    else if (i_head_pop)
      reg_ack_tgl_tgt <= o_head_token;
  end

  // Bundled-data outputs are stable while full; the target consumes the head before the APB slot
  // is released by the synchronized acknowledgement.
  always_comb begin : p_com_head_out
    o_head_full = reg_head_full_apb;
    o_head_data = reg_head_data_apb;
    o_head_token = reg_head_token_apb;
  end

endmodule
