//------------------------------------------------------------------------------
// Tests 58-60: random traffic. rnd() gives the same sequence in both simulators.
//------------------------------------------------------------------------------
int n_rand = 40;

// Controller role: random segments, stretching, CMD pauses, NACK position, 7-bit addresses
task automatic t_rand_ctrl(input int n = n_rand, input int s = -1); /*verilator no_inline_task*/
  int seg, len, nk, ncrx, stop_at;
  bit rw, nacked;
  logic [7:0] d;
  logic [31:0] xc [0:127];
  logic [6:0] a;
  ip_init(s);
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  for (int t = 0; t < n; t++) begin
    a = 7'(8 + rnd(112));
    tgt.addr = a; tgt.tx_idx = 0; tgt.rx_cnt = 0;
    for (int i = 0; i < 64; i++) tgt.tx_mem[i] = 8'(rnd(256));
    tgt.stretch_ns = rnd(3) == 0 ? 100 + int'(rnd(500)) : 0;
    seg = 1 + int'(rnd(3)); ncrx = 0; nacked = 0; nk = 0;
    stop_at = (rnd(4) == 0) ? int'(rnd(3)) : -1;  // written byte index that is NACKed
    tgt.nack_idx = stop_at;
    ex_s();
    for (int g = 0; g < seg && !nacked; g++) begin
      if (g > 0) ex_sr();
      rw = rnd(2) != 0; len = 1 + int'(rnd(5));
      if (ncrx + len > FIFO_DEPTH) rw = 0;        // CRX is read after the transfer
      ex_a({a, rw});
      cmd(32'h100 | {a, rw});
      for (int i = 0; i < len; i++) begin
        if (rw) begin
          d = tgt.tx_mem[nk]; nk++;
          if (i == len - 1) ex_n_(d); else ex_a(d);
          xc[ncrx] = 32'(d) | (i == len - 1 ? 32'h100 : 0); ncrx++;
          cmd(K_READ | (i == len - 1 ? K_NACK : 0) | (i == len - 1 && g == seg - 1 ? K_STOP : 0));
        end else begin
          d = 8'(rnd(256));
          if (!nacked) begin if (i == stop_at) ex_n_(d); else ex_a(d); end
          cmd(32'(d) | (i == len - 1 && g == seg - 1 ? K_STOP : 0));
          if (i == stop_at) begin nacked = 1; break; end
        end
        if (rnd(8) == 0) #(rnd(1500));            // the CMD FIFO may run empty
      end
    end
    ex_p();
    wait_cmpl(400, nacked ? C_NACK_DATA : 0, $sformatf("random transfer %0d", t));
    check_bus($sformatf("random transfer %0d", t));
    crx_collect(ncrx, 10, "random transfer");
    for (int i = 0; i < ncrx; i++) check_eq($sformatf("random transfer %0d, CRX %0d", t, i), crx[i], xc[i]);
    rd_bits(A_STATUS, ST_CRX_EMPTY, ST_CRX_EMPTY, "no surplus CRX entry");
    clr_ev(); wr(A_CSTAT, C_ALL);
    ctrl_cmd(CTRL_CMD_FL); cfg_sync();
  end
endtask

// Target role: random frames with writes, reads, other devices and bus speeds
task automatic t_rand_tgt(); /*verilator no_inline_task*/
  int seg, len, kind;
  bit first, own;
  logic [7:0] d;
  tgt_init(TC_TTX_ACLR | TC_GC_EN);
  wr(A_BUSIDLE, busidle(FM));                     // the slowest speed used below
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  for (int t = 0; t < n_rand; t++) begin
    if (t == 0) ext.set_fm();                     // slow: once is enough
    else if (rnd(8) == 0) ext.set_fmp();
    else bfm_speed(fsp);
    seg = t == 0 ? 2 : 1 + int'(rnd(3)); own = 0; first = 1;
    ext.start();
    for (int s = 0; s < seg; s++) begin
      if (s > 0) ext.restart();
      len = 1 + int'(rnd(6)); kind = t == 0 ? 2 * s : int'(rnd(4));   // both directions in Fm
      case (kind)
        0, 1: begin                               // write to the IP
          xw(8'h74, 0, "address W"); et_add((first ? TG_START : TG_RSTART) | 32'h74); own = 1;
          for (int i = 0; i < len; i++) begin d = 8'(rnd(256)); xw(d, 0, "data"); et_add(32'(d)); trx_drain(); end
        end
        2: begin                                  // read from the IP
          for (int i = 0; i < len; i++) ttx[i] = 32'(8'(rnd(256)));
          et_add((first ? TG_START : TG_RSTART) | 32'h75); own = 1;
          fork
            begin xw(8'h75, 0, "address R"); for (int i = 0; i < len; i++) xr(i == len - 1, ttx[i][7:0], "read data"); end
            serve_tx(len, "random read");
          join
        end
        default: begin                            // another device
          xw(8'h20, 1, "another device"); xw(8'(rnd(256)), 1, "data of another device");
        end
      endcase
      first = 0;
    end
    ext.stop(); settle();
    if (own) et_add(TG_END);
    trx_drain();
    check_trx($sformatf("random frame %0d", t));
    rd_bits(A_INTR_STAT, I_BUS_ERR | I_TRX_OVF | I_TTX_UNF | I_TARB_LOST | I_FIFO_ERR, 0, "no error event");
    rd_bits(A_STATUS, ST_TGT_ACT | ST_BUS_BUSY, 0, "idle after a random frame");
    clr_ev();
  end
endtask
