//------------------------------------------------------------------------------
// i2c_bus_mon : START/STOP, bus busy/free, bit counter, Hs-mode detection, timeouts (5)
//------------------------------------------------------------------------------
module i2c_bus_mon
  import apb_i2c_pkg::*;
#(parameter bit SF = 1'b0) (
  input  logic        clk, rst_n,               // clk: cg_bus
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

  // ---- busy / free / tBUF ----
  logic [15:0] r_idle_cnt, idle_cnt_n, tbuf_lim;
  logic        r_busy, busy_n, r_tbuf_done, tbuf_done_n, idle_hit, tbuf_hit;
  assign tbuf_lim = (tbuf == 16'hFFFF) ? 16'hFFFF : min1(tbuf) + 16'd1;
  assign idle_hit = (r_idle_cnt == min1(idle_val));
  assign tbuf_hit = (r_idle_cnt == tbuf_lim);
  assign bus_busy = r_busy;
  assign bus_free = ~r_busy & r_tbuf_done;
  assign tbuf_done = r_tbuf_done;
  assign idle_end = en & en_d & r_busy & idle_hit & ~start_det;

  always_comb begin
    if (!en || !(scl_f & sda_f))   idle_cnt_n = 16'd0;
    else if (bus_free & ~stop_det) idle_cnt_n = r_idle_cnt;
    else                           idle_cnt_n = r_idle_cnt + 16'd1;

    if      (!en)       busy_n = 1'b0;
    else if (!en_d)     busy_n = 1'b1;          // just enabled: the state of the bus is unknown
    else if (start_det) busy_n = 1'b1;
    else if (stop_det)  busy_n = 1'b0;
    else if (idle_hit)  busy_n = 1'b0;
    else if (!scl_f)    busy_n = 1'b1;          // SCL low without a START
    else                busy_n = r_busy;

    tbuf_done_n = r_tbuf_done;
    if (!en || !en_d || stop_det) tbuf_done_n = 1'b0;
    else if (!start_det && ((r_busy && idle_hit) || (!r_busy && tbuf_hit))) tbuf_done_n = 1'b1;
  end

  // ---- bit counter, bus error ----
  logic [3:0] r_bit_cnt, bit_cnt_n;
  logic       r_bit_valid, bit_valid_n, ack_clk_end;
  assign ack_clk_end = scl_fall & (r_bit_cnt == 4'd9);
  assign bit_cnt     = r_bit_cnt;
  assign bus_err     = en & ~busclr_active & r_bit_valid & (start_det | stop_det) & (r_bit_cnt[3:1] != 3'd0);
  always_comb begin
    bit_cnt_n = r_bit_cnt;
    if (!en | busclr_active | start_det | stop_det | idle_end) bit_cnt_n = 4'd0;
    else if (scl_rise && r_bit_cnt != 4'd9)                    bit_cnt_n = r_bit_cnt + 4'd1;
    else if (ack_clk_end)                                      bit_cnt_n = 4'd0;
    bit_valid_n = r_bit_valid;
    if (!en | busclr_active | stop_det | idle_end) bit_valid_n = 1'b0;
    else if (start_det)                            bit_valid_n = 1'b1;
  end

  // ---- Hs-mode: first byte 0000_1xxx + NACK ----
  logic r_hs_code, hs_code_n, r_hs_active, hs_active_n, hs_bit_ok;
  always_comb begin
    case (r_bit_cnt)
      4'd0, 4'd1, 4'd2, 4'd3: hs_bit_ok = ~sda_f;
      4'd4:                   hs_bit_ok = sda_f;
      4'd5, 4'd6, 4'd7:       hs_bit_ok = 1'b1;
      4'd8:                   hs_bit_ok = sda_f | own_mc;
      default:                hs_bit_ok = 1'b0;
    endcase
    hs_code_n = r_hs_code;
    if (!en | stop_det | idle_end)      hs_code_n = 1'b0;
    else if (start_det)                 hs_code_n = ~r_hs_active & ~ufm;
    else if (scl_rise)                  hs_code_n = r_hs_code & hs_bit_ok;
    else if (ack_clk_end)               hs_code_n = 1'b0;
    hs_active_n = r_hs_active;
    if (!en | stop_det | idle_end)      hs_active_n = 1'b0;
    else if (hs_det)                    hs_active_n = 1'b1;
  end
  assign hs_det    = en & r_hs_code & ack_clk_end;
  assign hs_active = r_hs_active;

  // ---- SCL timeout, stuck SDA, SMBus reset: one counter, counts down from the limit ----
  logic [23:0] r_low_cnt, low_cnt_n, lim, cnt_now;
  logic [1:0]  r_hit_n, hit_n_n, hit_now, n_max;
  logic        r_rst_d, r_run_d, w_scl, w_sda, w_rst, cnt_run, restart, rep;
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
  always_comb begin
    if (!cnt_run)              low_cnt_n = r_low_cnt;
    else if (rep)              low_cnt_n = lim;
    else if (hit_now == n_max) low_cnt_n = r_low_cnt;
    else                       low_cnt_n = cnt_now - 24'd1;
    if (!cnt_run)              hit_n_n = 2'd0;
    else if (rep)              hit_n_n = hit_now + 2'd1;
    else                       hit_n_n = hit_now;
  end

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      r_idle_cnt <= 16'd0; r_busy <= 1'b0; r_tbuf_done <= 1'b0; r_bit_cnt <= 4'd0; r_bit_valid <= 1'b0;
      r_hs_code <= 1'b0; r_hs_active <= 1'b0; r_low_cnt <= 24'd0; r_hit_n <= 2'd0;
      r_rst_d <= 1'b0; r_run_d <= 1'b0;
    end else begin
      r_idle_cnt <= idle_cnt_n; r_busy <= busy_n; r_tbuf_done <= tbuf_done_n;
      r_bit_cnt <= bit_cnt_n; r_bit_valid <= bit_valid_n;
      r_hs_code <= hs_code_n; r_hs_active <= hs_active_n;
      r_low_cnt <= low_cnt_n; r_hit_n <= hit_n_n; r_rst_d <= w_rst; r_run_d <= cnt_run;
    end

  // ---- parity of the control flops, groups 9 and 10 (20.6) ----
  if (SF) begin : g_sp
    logic [1:0] r_sp;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n) r_sp <= 2'b00;
      else        r_sp <= {^{hs_active_n, hs_code_n, hit_n_n, w_rst, cnt_run, en},
                           ^{busy_n, tbuf_done_n, bit_valid_n, bit_cnt_n}};
    assign sp_err = {^{r_hs_active, r_hs_code, r_hit_n, r_rst_d, r_run_d, en_d},
                     ^{r_busy, r_tbuf_done, r_bit_valid, r_bit_cnt}} ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 2'b00;
  end
endmodule
