//------------------------------------------------------------------------------
// i2c_pec : CRC-8 over the bytes on the bus, shared by both roles (12)
//------------------------------------------------------------------------------
module i2c_pec
  import apb_i2c_pkg::*;
#(parameter bit SF = 1'b0, parameter int CG_MODE = 1) (
  input  logic        clk, rst_n, soft_rst,     // clk: cg_bus
  input  logic        l1_bus, cg_dis,
  input  logic        en, start_det, scl_rise, scl_fall, sda_f,
  input  logic [3:0]  bit_cnt,
  input  logic [7:0]  rx_byte, ctrl_byte,       // shift registers of the target and of the controller
  input  logic        addr_seen, zone_pec, pec_exp,
  input  logic        stat_ctrl, stat_tgt,      // PEC_ERR of the controller / the target: loads PEC_STAT
  output logic [7:0]  pec_byte,
  output logic        crc_zero, crc_nxt_zero,
  output logic [16:0] pec_stat,                 // {role, received, calculated}
  input  logic        sp_inj,
  output logic        sp_err
);
  logic [7:0]  r_crc, r_crc_new, r_crc_pre, crc_nxt, crc_new_nxt;
  logic [16:0] r_pec_stat, pec_stat_nxt;
  logic        r_smp, r_addr_ph, addr_ph_nxt, crc_en, addr_end, restart, smp_en, new_en, pre_en, stat_en;

  assign crc_en   = en & scl_fall & (bit_cnt != 4'd0) & (bit_cnt != 4'd9);
  assign addr_end = crc_en & (bit_cnt == 4'd8) & r_addr_ph;
  assign restart  = ~addr_seen | ~rx_byte[0] | (zone_pec & (rx_byte == 8'h51));
  assign crc_nxt  = crc8_bit((addr_end & restart) ? r_crc_new : r_crc, r_smp);
  assign pec_byte = r_crc;
  assign crc_zero = (r_crc == 8'd0);
  assign crc_nxt_zero = (crc_nxt == 8'd0);
  assign pec_stat = r_pec_stat;

  assign smp_en       = en & scl_rise & (sda_f ^ r_smp);
  // CRC of the address byte alone, from 0; it replaces r_crc where a packet starts
  assign new_en       = start_det | (crc_en & r_addr_ph) | (~en & r_addr_ph);
  assign crc_new_nxt  = start_det ? 8'd0 : crc8_bit(r_crc_new, r_smp);
  assign addr_ph_nxt  = start_det | (en & r_addr_ph & ~addr_end);
  assign pre_en       = crc_en & (bit_cnt == 4'd1) & pec_exp;
  assign stat_en      = soft_rst | stat_ctrl | stat_tgt;
  assign pec_stat_nxt = {17{~soft_rst}} & {stat_tgt, stat_tgt ? rx_byte : ctrl_byte, r_crc_pre};

  logic ck_crc, ck_new, ck_pre, ck_stat;
  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(4)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i({crc_en, new_en, pre_en, stat_en}),
    .clk_o({ck_crc, ck_new, ck_pre, ck_stat}));

  always_ff @(posedge clk or negedge rst_n)                 // single flop: no leaf gate of its own
    if (!rst_n)       r_smp <= 1'b1;
    else if (l1_bus)
      if (smp_en)     r_smp <= sda_f;

  always_ff @(posedge ck_crc or negedge rst_n)
    if (!rst_n)       r_crc <= '0;
    else if (l1_bus)
      if (crc_en)     r_crc <= crc_nxt;

  always_ff @(posedge ck_new or negedge rst_n)
    if (!rst_n)       {r_crc_new, r_addr_ph} <= '0;
    else if (l1_bus)
      if (new_en)     {r_crc_new, r_addr_ph} <= {crc_new_nxt, addr_ph_nxt};

  always_ff @(posedge ck_pre or negedge rst_n)
    if (!rst_n)       r_crc_pre <= '0;
    else if (l1_bus)
      if (pre_en)     r_crc_pre <= r_crc;

  always_ff @(posedge ck_stat or negedge rst_n)
    if (!rst_n)       r_pec_stat <= '0;
    else if (l1_bus)
      if (stat_en)    r_pec_stat <= pec_stat_nxt;

`ifdef CG_CHECK
  a_cg_p: assert property (@(posedge clk) disable iff (!rst_n) (smp_en | crc_en | new_en | pre_en | stat_en) |-> l1_bus);
`endif

  if (SF) begin : g_sp
    logic r_sp, sp_en, ck_sp;
    assign sp_en = pre_en | stat_en;
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_sp (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(sp_en), .clk_o(ck_sp));
    always_ff @(posedge ck_sp or negedge rst_n)
      if (!rst_n)     r_sp <= 1'b0;
      else if (l1_bus)
        if (sp_en)    r_sp <= ^{pre_en ? r_crc : r_crc_pre, stat_en ? pec_stat_nxt : r_pec_stat};
    assign sp_err = ^{r_crc_pre, r_pec_stat} ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 1'b0;
  end
endmodule
