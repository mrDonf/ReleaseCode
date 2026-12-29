//------------------------------------------------------------------------------
// i2c_pec : CRC-8 over the bytes on the bus, shared by both roles (12)
//------------------------------------------------------------------------------
module i2c_pec
  import apb_i2c_pkg::*;
#(parameter bit SF = 1'b0) (
  input  logic        clk, rst_n, soft_rst,     // clk: cg_bus
  input  logic        en, start_det, scl_rise, scl_fall, sda_f,
  input  logic [3:0]  bit_cnt,
  input  logic [7:0]  rx_byte,
  input  logic        addr_seen, zone_pec, pec_exp,
  input  logic        stat_ctrl, stat_tgt,      // PEC_ERR of the controller / the target: loads PEC_STAT
  output logic [7:0]  pec_byte,
  output logic        crc_zero, crc_nxt_zero,
  output logic [16:0] pec_stat,                 // {role, received, calculated}
  input  logic        sp_inj,
  output logic        sp_err
);
  logic [7:0]  r_crc, r_crc_new, r_crc_pre, crc_pre_n, crc_nxt, rx_q, rx_q_n;
  logic [16:0] r_pec_stat, pec_stat_n;
  logic        r_smp, r_addr_ph, crc_en, addr_end, restart;

  assign crc_en   = en & scl_fall & ~((bit_cnt == 4'd0) | (bit_cnt == 4'd9));
  assign addr_end = en & scl_fall & (bit_cnt == 4'd8) & r_addr_ph;
  assign restart  = ~addr_seen | ~rx_byte[0] | (zone_pec & (rx_byte == 8'h51));
  assign crc_nxt  = crc8_bit((addr_end & restart) ? r_crc_new : r_crc, r_smp);
  assign pec_byte = r_crc;
  assign crc_zero = (r_crc == 8'd0);
  assign crc_nxt_zero = (crc_nxt == 8'd0);

  assign rx_q_n = (en & scl_rise & (bit_cnt < 4'd8)) ? {rx_q[6:0], sda_f} : rx_q;
  // received PEC byte: shifted in parallel, so that it is available for both roles
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      r_crc <= '0; r_crc_new <= '0; r_smp <= 1'b1; r_addr_ph <= 1'b0; rx_q <= '0;
    end else begin
      if (en & scl_rise)     r_smp <= sda_f;
      if (en & start_det)    r_addr_ph <= 1'b1;
      else if (addr_end | ~en) r_addr_ph <= 1'b0;
      if (crc_en)            r_crc <= crc_nxt;
      if (en & start_det)    r_crc_new <= 8'd0;
      else if (crc_en & r_addr_ph) r_crc_new <= crc8_bit(r_crc_new, r_smp);
      rx_q <= rx_q_n;
    end

  assign crc_pre_n  = (crc_en & (bit_cnt == 4'd1) & pec_exp) ? r_crc : r_crc_pre;
  assign pec_stat_n = soft_rst ? 17'd0 : (stat_ctrl | stat_tgt) ? {stat_tgt, rx_q, r_crc_pre} : r_pec_stat;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin r_crc_pre <= '0; r_pec_stat <= '0; end
    else        begin r_crc_pre <= crc_pre_n; r_pec_stat <= pec_stat_n; end
  assign pec_stat = r_pec_stat;

  if (SF) begin : g_sp
    logic r_sp;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n) r_sp <= 1'b0; else r_sp <= ^{crc_pre_n, pec_stat_n, rx_q_n};
    assign sp_err = ^{r_crc_pre, r_pec_stat, rx_q} ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 1'b0;
  end
endmodule
