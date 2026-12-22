// -----------------------------------------------------------------------------
// dma_periph_model - peripheral side of the periph_req / periph_clr flow control (spec 2.4, 4.3)
//   One model for the 31 RX and 31 TX peripheral lines. Each line has a mode:
//     PER_OFF        request low (a channel waiting on it never starts: watchdog scenario)
//     PER_ALWAYS     request permanently high (what the original testbench did with 'h7FFF_FFFF)
//     PER_SW         request low, the channel is driven by the PERIPH_RX_CTRL / PERIPH_TX_CTRL register (spec 4.12)
//     PER_HANDSHAKE  request raised after req_delay cycles, dropped by the periph_clr pulse, raised again after
//                    gap_min..gap_max cycles while bursts remain (n_bursts = 0: endless)
//   Every line records the request -> clear latency (performance, ported from dma_perf_monitor) and the number of
//   clear pulses. A clear on a line whose request is low is reported (protocol error of the DUT).
// -----------------------------------------------------------------------------
typedef enum { PER_OFF, PER_ALWAYS, PER_HANDSHAKE, PER_SW } dma_periph_mode_e;   // PER_SW: request comes from PERIPH_xX_CTRL

class dma_periph_line;
  dma_periph_mode_e mode      = PER_OFF;
  int unsigned      gap_min   = 0;
  int unsigned      gap_max   = 0;
  int unsigned      n_bursts  = 0;        // handshake: number of requests to give (0 = endless)
  int unsigned      given;                // requests raised so far
  int unsigned      n_clr;                // clear pulses seen
  bit               req;
  int unsigned      wait_cnt;             // cycles until the request is raised again
  longint unsigned  req_cycle;            // cycle the current request was raised
  longint unsigned  lat_sum, lat_max;
endclass

class dma_periph_model extends uvm_component;
  `uvm_component_utils(dma_periph_model)

  virtual dma_sys_if vif;
  dma_periph_line    rx[32], tx[32];      // index 1..31
  longint unsigned   cyc;
  int unsigned       n_spurious_clr;
  uvm_analysis_port #(dma_perf_item) ap;  // one item per clear pulse (latency of the request)

  function new(string name, uvm_component parent);
    super.new(name, parent);
    foreach (rx[i]) begin rx[i] = new(); tx[i] = new(); end
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap = new("ap", this);
    if (!uvm_config_db #(virtual dma_sys_if)::get(this, "", "sys_vif", vif)) `uvm_fatal("PERIPH", "no sys_vif")
  endfunction

  // ---------------------------------------------------------------- API
  function void set_line(bit is_tx, int unsigned num, dma_periph_mode_e mode, int unsigned gap_min = 0, int unsigned gap_max = 0,
                         int unsigned n_bursts = 0, int unsigned first_delay = 0);
    dma_periph_line l = is_tx ? tx[num] : rx[num];
    if (num < 1 || num > 31) `uvm_fatal("PERIPH", $sformatf("peripheral number %0d out of 1..31", num))
    l.mode = mode; l.gap_min = gap_min; l.gap_max = gap_max; l.n_bursts = n_bursts; l.given = 0;
    l.wait_cnt = first_delay;
    if (mode != PER_HANDSHAKE) l.req = (mode == PER_ALWAYS);
    else if (first_delay == 0 && !l.req) begin l.req = 1; l.given = 1; l.req_cycle = cyc; end
  endfunction

  function void all_off();
    for (int i = 1; i < 32; i++) begin set_line(0, i, PER_OFF); set_line(1, i, PER_OFF); end
  endfunction

  function void all_on();          // the tie-off of the original testbench (periph_*_req = 'h7FFF_FFFF)
    for (int i = 1; i < 32; i++) begin set_line(0, i, PER_ALWAYS); set_line(1, i, PER_ALWAYS); end
  endfunction

  function int unsigned clr_count(bit is_tx, int unsigned num);
    return is_tx ? tx[num].n_clr : rx[num].n_clr;
  endfunction

  // ---------------------------------------------------------------- engine
  task run_phase(uvm_phase phase);
    vif.periph_rx_req <= '0;
    vif.periph_tx_req <= '0;
    forever begin
      @(vif.cb);
      cyc++;
      if (vif.rst_n !== 1'b1) begin
        continue;                                   // requests are kept over a reset (the peripheral is not reset)
      end
      for (int i = 1; i < 32; i++) begin
        step(rx[i], vif.cb.periph_rx_clr[i], 0, i);
        step(tx[i], vif.cb.periph_tx_clr[i], 1, i);
      end
      begin
        bit [31:1] r, t;
        for (int i = 1; i < 32; i++) begin r[i] = rx[i].req; t[i] = tx[i].req; end
        vif.cb.periph_rx_req <= r;
        vif.cb.periph_tx_req <= t;
      end
    end
  endtask

  protected function void step(dma_periph_line l, logic clr, bit is_tx, int unsigned num);
    if (clr === 1'b1) begin
      dma_perf_item p = dma_perf_item::type_id::create("perf");
      l.n_clr++;
      p.is_tx = is_tx; p.num = num; p.req2clr_cycles = int'(cyc - l.req_cycle);
      if (l.mode == PER_OFF) begin
        n_spurious_clr++;
        `uvm_error("PERIPH", $sformatf("%s periph_clr[%0d] while the peripheral does not request", is_tx ? "TX" : "RX", num))
      end
      if (l.req) begin
        l.lat_sum += p.req2clr_cycles;
        if (p.req2clr_cycles > l.lat_max) l.lat_max = p.req2clr_cycles;
        ap.write(p);
      end
      if (l.mode == PER_HANDSHAKE) begin
        l.req = 0;
        l.wait_cnt = (l.gap_max <= l.gap_min) ? l.gap_min : $urandom_range(l.gap_max, l.gap_min);
      end else if (l.mode == PER_ALWAYS) l.req_cycle = cyc;
      return;
    end
    if (l.mode == PER_HANDSHAKE && !l.req && (l.n_bursts == 0 || l.given < l.n_bursts)) begin
      if (l.wait_cnt == 0) begin l.req = 1; l.given++; l.req_cycle = cyc; end
      else l.wait_cnt--;
    end
  endfunction

  function void report_phase(uvm_phase phase);
    // DMA performance report (as printed by the original dma_perf_collector), per active line
    for (int i = 1; i < 32; i++) begin
      if (rx[i].n_clr != 0)
        `uvm_info("DMA_PERF", $sformatf("RX periph %0d: transfers=%0d avg req->clr=%0d max=%0d cycles", i, rx[i].n_clr,
                  rx[i].lat_sum / rx[i].n_clr, rx[i].lat_max), UVM_LOW)
      if (tx[i].n_clr != 0)
        `uvm_info("DMA_PERF", $sformatf("TX periph %0d: transfers=%0d avg req->clr=%0d max=%0d cycles", i, tx[i].n_clr,
                  tx[i].lat_sum / tx[i].n_clr, tx[i].lat_max), UVM_LOW)
    end
  endfunction
endclass : dma_periph_model
