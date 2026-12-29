//------------------------------------------------------------------------------
// i2c_smb : SMBus timers, ARA response, target side of ARP (13.1 - 13.5)
//------------------------------------------------------------------------------
module i2c_smb
  import apb_i2c_pkg::*;
#(parameter bit ARP_EN = 1'b1, parameter bit SF = 1'b0) (
  input  logic         clk, rst_n, soft_rst,    // clk: cg_smb
  input  logic         en,                      // core_en & SMBUS
  input  logic         ufm,
  input  logic         scl_f, scl_fall, start_det, stop_det, bus_busy, idle_end,
  input  logic [3:0]   bit_cnt,
  input  logic         ctrl_own, ctrl_scl_oe, ctrl_hold, tgt_scl_oe,
  input  logic         text_en, cext_en,
  input  logic [15:0]  lim_text, lim_cext,
  input  logic         ara_en, ara_pec,
  input  logic [1:0]   arp_mode,
  input  logic         pta, def_en,
  input  logic [6:0]   def_addr,
  input  logic [127:0] udid,
  input  logic [6:0]   taddr0,
  input  logic         taddr0_en, alert_req,
  input  logic [7:0]   rx_byte, pec_byte,
  input  logic         crc_nxt_zero,
  // target engine
  output logic         ara_on, ara_rdy, arp_on, arp_rd_rdy, sp_rx_ack,
  output logic [7:0]   sp_tx_byte,
  input  logic         sp_ara, sp_arpw, sp_arpr, sp_addr, sp_rx, sp_tx_load, sp_nack, sp_lost,
  input  logic         g_start, g_stop, g_idle, g_rel,
  // results
  output logic         text_tout, cext_tout, ev_ara_done, alert_req_clr,
  output logic [4:0]   ev_arp,                  // {REJ, ASSIGN, UDID, RST, PREP}
  output logic         ar, arp_addr_we, arp_addr_en,
  output logic [6:0]   arp_addr,
  input  logic         sp_inj,
  output logic         sp_err
);
  // ---- timers ----
  logic [23:0] r_text_cnt, r_cext_cnt;
  logic        r_text_hit, r_cext_hit, text_run, text_clr, cext_run, cext_clr;
  assign text_run  = en & text_en & ((ctrl_own & ~ctrl_scl_oe & ~scl_f) | (tgt_scl_oe & ~ctrl_own));
  assign text_clr  = ~en | stop_det | idle_end | (start_det & ~bus_busy);
  assign cext_run  = en & cext_en & ctrl_hold;
  assign cext_clr  = ~en | stop_det | idle_end | start_det | (scl_fall & (bit_cnt == 4'd9));
  assign text_tout = text_run & ~r_text_hit & (r_text_cnt[23:8] == min1(lim_text));
  assign cext_tout = cext_run & ~r_cext_hit & (r_cext_cnt[23:8] == min1(lim_cext));
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      r_text_cnt <= '0; r_text_hit <= 1'b0; r_cext_cnt <= '0; r_cext_hit <= 1'b0;
    end else begin
      r_text_cnt <= text_clr ? 24'd0 : (text_run & ~r_text_hit) ? r_text_cnt + 24'd1 : r_text_cnt;
      r_text_hit <= text_clr ? 1'b0  : (text_tout | r_text_hit);
      r_cext_cnt <= cext_clr ? 24'd0 : (cext_run & ~r_cext_hit) ? r_cext_cnt + 24'd1 : r_cext_cnt;
      r_cext_hit <= cext_clr ? 1'b0  : (cext_tout | r_cext_hit);
    end

  // ---- ARA ----
  logic       r_ara, ara_n;
  logic [4:0] r_idx, idx_n;
  assign ara_on  = en & ara_en & ~ufm;
  assign ara_rdy = ara_on & alert_req & taddr0_en;
  assign ara_n   = (sp_lost | sp_nack | g_start | g_stop | g_idle | g_rel) ? 1'b0 : sp_ara ? 1'b1 : r_ara;
  // the request has been served only if the address byte was sent
  assign ev_ara_done   = r_ara & sp_nack;
  assign alert_req_clr = ev_ara_done;

  // ---- ARP ----
  arp_state_t r_arp_st, arp_st_n;
  logic [1:0] r_arp_cmd, arp_cmd_n;
  logic [6:0] r_new_addr, new_addr_n;
  logic       r_ar, ar_n;
  logic [7:0] ub_rx, ub_tx;
  if (ARP_EN) begin : g_arp
    logic av, is_me, m2, m3;
    logic [6:0] ra;
    assign av    = taddr0_en;
    assign is_me = av & (rx_byte[7:1] == taddr0);
    assign ra    = rx_byte[7:1];
    assign m2    = arp_mode[1];
    assign m3    = (arp_mode == 2'd3);
    assign arp_on     = en & (arp_mode != 2'd0) & ~ufm;
    assign arp_rd_rdy = (r_arp_st == A_SEL);
    assign ub_rx = udid[8'd127 - {1'b0, r_idx[3:0], 3'b000} -: 8];
    always_comb begin
      arp_st_n = r_arp_st; arp_cmd_n = r_arp_cmd; new_addr_n = r_new_addr; ar_n = r_ar;
      sp_rx_ack = 1'b0; ev_arp = 5'd0; arp_addr_we = 1'b0; arp_addr = r_new_addr; arp_addr_en = 1'b1;
      case (r_arp_st)
        A_IDLE: if (sp_arpw) arp_st_n = A_CMD;
        A_CMD: if (sp_rx) begin
          arp_st_n = A_IDLE;
          if (rx_byte == 8'h01 && m2)               begin sp_rx_ack = 1'b1; arp_st_n = A_PEC; arp_cmd_n = 2'd0; end
          else if (rx_byte == 8'h02 && m2)          begin sp_rx_ack = 1'b1; arp_st_n = A_PEC; arp_cmd_n = 2'd1; end
          else if (rx_byte == 8'h03 && m2 && !r_ar) begin sp_rx_ack = 1'b1; arp_st_n = A_SEL; end
          else if (rx_byte == 8'h04 && m2)          begin sp_rx_ack = 1'b1; arp_st_n = A_CNT; arp_cmd_n = 2'd2; end
          else if (rx_byte[7:4] != 4'd0 && is_me && rx_byte[0])        begin sp_rx_ack = 1'b1; arp_st_n = A_SEL; end
          else if (rx_byte[7:4] != 4'd0 && is_me && !rx_byte[0] && m2) begin sp_rx_ack = 1'b1; arp_st_n = A_PEC; arp_cmd_n = 2'd1; end
        end
        A_CNT: if (sp_rx) begin
          if (rx_byte == 8'h11) begin sp_rx_ack = 1'b1; arp_st_n = A_CMP; end
          else                  begin ev_arp[4] = 1'b1; arp_st_n = A_IDLE; end
        end
        A_CMP: if (sp_rx) begin
          if (rx_byte == ub_rx) begin sp_rx_ack = 1'b1; arp_st_n = (r_idx == 5'd15) ? A_ADR : A_CMP; end
          else                  arp_st_n = A_IDLE;
        end
        A_ADR: if (sp_rx) begin
          if (!((ra[6:3] == 4'h0) | (ra[6:3] == 4'hF) | (ra == 7'h0C) | (ra == 7'h61)))
               begin sp_rx_ack = 1'b1; arp_st_n = A_PEC; new_addr_n = ra; end
          else begin ev_arp[4] = 1'b1; arp_st_n = A_IDLE; end
        end
        A_PEC: if (sp_rx) begin
          if (crc_nxt_zero) begin sp_rx_ack = 1'b1; arp_st_n = A_EXEC; end
          else              begin ev_arp[4] = 1'b1; arp_st_n = A_IDLE; end
        end
        A_EXEC: if (sp_rx) begin ev_arp[4] = 1'b1; arp_st_n = A_IDLE; end
        A_SEL:  if (sp_arpr) arp_st_n = A_TX;
                else if (sp_rx | sp_addr) arp_st_n = A_IDLE;
        A_TX:   if (sp_nack) begin ev_arp[2] = (r_idx == 5'd19); arp_st_n = A_IDLE; end
        default: arp_st_n = A_IDLE;
      endcase
      if (g_stop | g_start) begin
        if (r_arp_st == A_CNT || r_arp_st == A_CMP || r_arp_st == A_ADR || r_arp_st == A_PEC) ev_arp[4] = 1'b1;
        if (g_stop && r_arp_st == A_EXEC) begin
          case (r_arp_cmd)
            2'd0:    begin ev_arp[0] = 1'b1; ar_n = 1'b0; end
            2'd1:    begin
                       ev_arp[1] = 1'b1; ar_n = 1'b0;
                       arp_addr_we = m3 & ~pta; arp_addr = def_en ? def_addr : taddr0; arp_addr_en = def_en;
                     end
            default: begin ev_arp[3] = 1'b1; ar_n = 1'b1; arp_addr_we = m3; end
          endcase
        end
        if (!(g_start && r_arp_st == A_SEL)) arp_st_n = A_IDLE;
      end
      if (g_rel | g_idle | sp_lost) arp_st_n = A_IDLE;
      if (soft_rst) ar_n = 1'b0;
    end
    assign ub_tx = udid[8'd127 - {1'b0, 4'(r_idx[3:0] - 4'd1), 3'b000} -: 8];
    assign sp_tx_byte = r_ara ? ((r_idx == 5'd0) ? {taddr0, 1'b0} : ((r_idx == 5'd1) & ara_pec) ? pec_byte : 8'hFF)
                      : (r_idx == 5'd0)  ? 8'h11
                      : (r_idx <= 5'd16) ? ub_tx
                      : (r_idx == 5'd17) ? (av ? {taddr0, 1'b1} : 8'hFF)
                      : (r_idx == 5'd18) ? pec_byte : 8'hFF;
  end else begin : g_narp
    assign arp_on = 1'b0;
    assign arp_rd_rdy = 1'b0;
    assign sp_rx_ack = 1'b0;
    assign ev_arp = 5'd0;
    assign arp_addr_we = 1'b0;
    assign arp_addr = 7'd0;
    assign arp_addr_en = 1'b0;
    assign arp_st_n = A_IDLE;
    assign arp_cmd_n = 2'd0;
    assign new_addr_n = 7'd0;
    assign ar_n = 1'b0;
    assign ub_rx = 8'd0;
    assign ub_tx = 8'd0;
    assign sp_tx_byte = (r_idx == 5'd0) ? {taddr0, 1'b0} : ((r_idx == 5'd1) & ara_pec) ? pec_byte : 8'hFF;
  end
  assign idx_n = (sp_ara | sp_arpr | (sp_rx & (r_arp_st == A_CNT))) ? 5'd0
               : (sp_rx & (r_arp_st == A_CMP)) ? r_idx + 5'd1
               : (sp_tx_load & (r_idx != 5'd19)) ? r_idx + 5'd1 : r_idx;
  assign ar = r_ar;

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      r_ara <= 1'b0; r_idx <= '0; r_arp_st <= A_IDLE; r_arp_cmd <= '0; r_new_addr <= '0; r_ar <= 1'b0;
    end else begin
      r_ara <= ara_n; r_idx <= idx_n; r_arp_st <= arp_st_n; r_arp_cmd <= arp_cmd_n; r_new_addr <= new_addr_n; r_ar <= ar_n;
    end

  if (SF) begin : g_sp
    logic r_sp;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n) r_sp <= 1'b0; else r_sp <= ^{arp_st_n, arp_cmd_n, idx_n, new_addr_n, ar_n, ara_n};
    assign sp_err = ^{r_arp_st, r_arp_cmd, r_idx, r_new_addr, r_ar, r_ara} ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 1'b0;
  end
endmodule
