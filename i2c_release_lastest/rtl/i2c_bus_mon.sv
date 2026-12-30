//------------------------------------------------------------------------------
// i2c_bus_mon : START/STOP, bus busy/free, bit counter, Hs-mode detection, timeouts (5)
//------------------------------------------------------------------------------
module i2c_bus_mon
  import apb_i2c_pkg::*;
#(parameter bit SF = 1'b0, parameter int CG_MODE = 1) (
  input  logic        clk, rst_n,               // clk: cg_bus
  input  logic        l1_bus, cg_dis,           // enable of the group (CG_MODE = 0), CLKGATE.CG_DIS
  input  logic        en, en_d,
  input  logic        busclr_active, st_rst, own_mc, ufm,
  input  logic        tout_stop, sda_tout_en,
  input  logic [15:0] rstlow, tbuf, idle_val,
  input  logic        tout_en,
  input  logic [23:0] tout_val,
  input  logic        scl_f, sda_f, scl_rise, scl_fall, sda_rise, sda_fall,
  output logic        start_det, stop_det, bus_busy, bus_free, tbuf_done,
  output logic        hs_active, hs_det, bus_err, scl_tout, sda_tout, rstlow_done, idle_end,
  output logic [3:0]  bit_cnt,
  input  logic [1:0]  sp_inj,                   // fault injection: parity groups 9, 10
  output logic [1:0]  sp_err
);
  // ---- START / STOP ----
  assign start_det = en & sda_fall & scl_f & ~scl_rise;
  assign stop_det  = en & sda_rise & scl_f & ~scl_rise;

  // ---- u_idle: time with SCL and SDA high; stops when the bus is free ----
  logic [15:0] r_idle_cnt, tbuf_lim;
  logic        r_busy, r_tbuf_done, idle_hit, tbuf_hit, bus_high, idle_step, idle_en;
  assign tbuf_lim  = (tbuf == 16'hFFFF) ? 16'hFFFF : min1(tbuf) + 16'd1;
  assign idle_hit  = (r_idle_cnt == min1(idle_val));
  assign tbuf_hit  = (r_idle_cnt == tbuf_lim);
  assign bus_busy  = r_busy;
  assign bus_free  = ~r_busy & r_tbuf_done;
  assign tbuf_done = r_tbuf_done;
  assign idle_end  = en & en_d & r_busy & idle_hit & ~start_det;
  assign bus_high  = en & scl_f & sda_f;
  assign idle_step = bus_high & (~bus_free | stop_det);
  assign idle_en   = idle_step | (~bus_high & (r_idle_cnt != 16'd0));

  // ---- u_bit: SCL pulses in the byte ----
  logic [3:0] r_bit_cnt;
  logic       r_bit_valid, ack_clk_end, end_txn, bit_clr, bit_step, bit_en;
  assign end_txn     = ~en | stop_det | idle_end;
  assign ack_clk_end = scl_fall & (r_bit_cnt == 4'd9);
  assign bit_cnt     = r_bit_cnt;
  assign bus_err     = en & ~busclr_active & r_bit_valid & (start_det | stop_det) & (r_bit_cnt[3:1] != 3'd0);
  assign bit_clr     = end_txn | busclr_active | start_det | ack_clk_end;
  assign bit_step    = scl_rise & (r_bit_cnt != 4'd9) & ~bit_clr;
  assign bit_en      = bit_step | (bit_clr & (r_bit_cnt != 4'd0));

  // ---- u_flag: bus state, Hs-mode (first byte 0000_1xxx + NACK) ----
  logic r_hs_code, r_hs_active, hs_bit_ok, busy_nxt, tbuf_done_nxt, bit_valid_nxt, hs_code_nxt, hs_active_nxt, flag_en;
  always_comb
    unique case (r_bit_cnt)
      4'd0, 4'd1, 4'd2, 4'd3: hs_bit_ok = ~sda_f;
      4'd4:                   hs_bit_ok = sda_f;
      4'd5, 4'd6, 4'd7:       hs_bit_ok = 1'b1;
      4'd8:                   hs_bit_ok = sda_f | own_mc;
      default:                hs_bit_ok = 1'b0;
    endcase
  // just enabled: the state of the bus is unknown, so busy; SCL low without a START also makes it busy
  assign busy_nxt      = en & (~en_d | start_det | (~stop_det & ~idle_hit & (r_busy | ~scl_f)));
  assign tbuf_done_nxt = en & en_d & ~stop_det & (r_tbuf_done | (~start_det & (r_busy ? idle_hit : tbuf_hit)));
  assign bit_valid_nxt = ~end_txn & ~busclr_active & (r_bit_valid | start_det);
  assign hs_code_nxt   = ~end_txn & (start_det ? (~r_hs_active & ~ufm) : r_hs_code & (~scl_rise | hs_bit_ok) & ~ack_clk_end);
  assign hs_active_nxt = ~end_txn & (r_hs_active | hs_det);
  assign hs_det        = en & r_hs_code & ack_clk_end;
  assign hs_active     = r_hs_active;

  // ---- u_low: SCL timeout, stuck SDA, SMBus reset: one counter, counts down from the limit ----
  logic [23:0] r_low_cnt, low_cnt_nxt, lim, cnt_now;
  logic [1:0]  r_hit_n, hit_n_nxt, hit_now, n_max;
  logic        r_rst_d, r_run_d, w_scl, w_sda, w_rst, cnt_run, restart, rep, low_en, low_hi_en;
  assign w_scl   = en & tout_en & ~st_rst & ~scl_f;
  assign w_sda   = en & sda_tout_en & ~st_rst & scl_f & ~sda_f;
  assign w_rst   = en & st_rst;
  assign cnt_run = w_scl | w_sda | w_rst;
  assign lim     = w_rst ? {min1(rstlow), 8'h00} : min1w(tout_val);
  assign restart = scl_rise | scl_fall | (w_rst ^ r_rst_d) | (cnt_run & ~r_run_d);
  assign cnt_now = restart ? lim  : r_low_cnt;
  assign hit_now = restart ? 2'd0 : r_hit_n;
  assign n_max   = (tout_stop & w_scl) ? 2'd2 : 2'd1;
  assign rep     = cnt_run & (cnt_now == 24'd1) & (hit_now != n_max);
  assign scl_tout    = rep & w_scl;
  assign sda_tout    = rep & w_sda;
  assign rstlow_done = rep & w_rst;
  assign low_cnt_nxt = rep ? lim : cnt_now - 24'd1;
  assign low_en      = cnt_run & (hit_now != n_max);       // stops after the last report
  assign low_hi_en   = low_en & (restart | rep | (r_low_cnt[7:0] == 8'd0));
  assign hit_n_nxt   = {2{cnt_run}} & (hit_now + {1'b0, rep});

  assign flag_en = |({busy_nxt, tbuf_done_nxt, bit_valid_nxt, hs_code_nxt, hs_active_nxt, hit_n_nxt, w_rst,   cnt_run}
                   ^ {r_busy,   r_tbuf_done,   r_bit_valid,   r_hs_code,   r_hs_active,   r_hit_n,   r_rst_d, r_run_d});

  // ---- flops ----
  logic ck_idle, ck_bit, ck_flag, ck_low, ck_low_hi;
  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(5)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i({idle_en, bit_en, flag_en, low_en, low_hi_en}),
    .clk_o({ck_idle, ck_bit, ck_flag, ck_low, ck_low_hi}));

  always_ff @(posedge ck_idle or negedge rst_n)
    if (!rst_n)       r_idle_cnt <= '0;
    else if (l1_bus)
      if (idle_en)    r_idle_cnt <= idle_step ? r_idle_cnt + 16'd1 : 16'd0;

  always_ff @(posedge ck_bit or negedge rst_n)
    if (!rst_n)       r_bit_cnt <= '0;
    else if (l1_bus)
      if (bit_en)     r_bit_cnt <= bit_step ? r_bit_cnt + 4'd1 : 4'd0;

  always_ff @(posedge ck_flag or negedge rst_n)
    if (!rst_n)       {r_busy, r_tbuf_done, r_bit_valid, r_hs_code, r_hs_active, r_hit_n, r_rst_d, r_run_d} <= '0;
    else if (l1_bus)
      if (flag_en)    {r_busy, r_tbuf_done, r_bit_valid, r_hs_code, r_hs_active, r_hit_n, r_rst_d, r_run_d}
                   <= {busy_nxt, tbuf_done_nxt, bit_valid_nxt, hs_code_nxt, hs_active_nxt, hit_n_nxt, w_rst, cnt_run};

  always_ff @(posedge ck_low or negedge rst_n)
    if (!rst_n)       r_low_cnt[7:0] <= '0;
    else if (l1_bus)
      if (low_en)     r_low_cnt[7:0] <= low_cnt_nxt[7:0];

  always_ff @(posedge ck_low_hi or negedge rst_n)
    if (!rst_n)       r_low_cnt[23:8] <= '0;
    else if (l1_bus)
      if (low_hi_en)  r_low_cnt[23:8] <= low_cnt_nxt[23:8];

`ifdef CG_CHECK
  a_cg_p:   assert property (@(posedge clk) disable iff (!rst_n) (idle_en | bit_en | flag_en | low_en) |-> l1_bus);
  a_cg_low: assert property (@(posedge clk) disable iff (!rst_n) low_en && !low_hi_en |-> low_cnt_nxt[23:8] == r_low_cnt[23:8]);
`endif

  // ---- parity of the control flops, groups 9 and 10 (20.6) ----
  if (SF) begin : g_sp
    logic [1:0] r_sp, sp_nxt;
    logic       sp_en, ck_sp;
    assign sp_en  = flag_en | bit_en | (en ^ en_d);
    assign sp_nxt = {^{hs_active_nxt, hs_code_nxt, hit_n_nxt, w_rst, cnt_run, en},
                     ^{busy_nxt, tbuf_done_nxt, bit_valid_nxt, bit_en ? (bit_step ? r_bit_cnt + 4'd1 : 4'd0) : r_bit_cnt}};
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_sp (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(sp_en), .clk_o(ck_sp));
    always_ff @(posedge ck_sp or negedge rst_n)
      if (!rst_n)     r_sp <= 2'b00;
      else if (l1_bus)
        if (sp_en)    r_sp <= sp_nxt;
    assign sp_err = {^{r_hs_active, r_hs_code, r_hit_n, r_rst_d, r_run_d, en_d},
                     ^{r_busy, r_tbuf_done, r_bit_valid, r_bit_cnt}} ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 2'b00;
  end
endmodule
