// -----------------------------------------------------------------------------
// dma_tests - UVM tests of dma_axi64. Every test = environment configuration + one or more virtual sequences.
// -----------------------------------------------------------------------------
class dma_base_test extends uvm_test;
  `uvm_component_utils(dma_base_test)

  dma_env                env;
  dma_env_cfg            cfg;
  virtual dma_sys_if     sys;
  virtual vip_clk_rst_if crif;
  string                 vseq_names[$];      // virtual sequences run in order
  int unsigned           axi_ready_pct = 100;  // default subordinate behaviour (changed by the backpressure tests)
  int unsigned           axi_delay_max = 0;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void configure();
  endfunction

  function void build_phase(uvm_phase phase);
    apb_vif_t  av;
    axi5_vif_t xv;
    super.build_phase(phase);
    if (!uvm_config_db #(apb_vif_t)::get(this, "", "apb_vif", av))  `uvm_fatal("DMA_TEST", "no apb_vif")
    if (!uvm_config_db #(axi5_vif_t)::get(this, "", "axi_vif", xv)) `uvm_fatal("DMA_TEST", "no axi_vif")
    if (!uvm_config_db #(virtual dma_sys_if)::get(this, "", "sys_vif", sys)) `uvm_fatal("DMA_TEST", "no sys_vif")
    if (!uvm_config_db #(virtual vip_clk_rst_if)::get(this, "", "crif", crif)) `uvm_fatal("DMA_TEST", "no crif")

    cfg = dma_env_cfg::type_id::create("cfg");
    // APB VIP: requester on the DMA configuration port
    cfg.apb_cfg = apb_agent_cfg::type_id::create("apb_cfg");
    cfg.apb_cfg.vif         = av;
    cfg.apb_cfg.role        = VIP_MASTER;
    cfg.apb_cfg.checks_en   = 1;
    cfg.apb_cfg.coverage_en = 0;         // generic APB4 coverage: wait-state / PPROT / PSTRB bins unreachable (DUT APB3, 0 wait)
    // AXI5 VIP: subordinate memory on the DMA AXI master port
    cfg.axi_cfg = axi5_agent_cfg::type_id::create("axi_cfg");
    cfg.axi_cfg.vif          = xv;
    cfg.axi_cfg.role         = VIP_SLAVE;
    cfg.axi_cfg.checks_en    = 1;
    cfg.axi_cfg.coverage_en  = 0;        // generic AXI5 coverage: AXI5-only / WRAP / FIXED / lock / cache ... bins unreachable
    cfg.axi_cfg.datachk_en   = 0;        // the DUT has no Check_Type parity
    cfg.axi_cfg.wakeup_en    = 0;        // no AWAKEUP
    cfg.axi_cfg.atomics_en   = 0;
    cfg.axi_cfg.poison_en    = 0;
    cfg.axi_cfg.exclusive_en = 0;
    cfg.axi_cfg.timeout_cycles = 20000;  // the timeout tests stall a channel on purpose for > 1024 cycles
    configure();
    cfg.axi_cfg.awready_pct = axi_ready_pct; cfg.axi_cfg.wready_pct = axi_ready_pct; cfg.axi_cfg.arready_pct = axi_ready_pct;
    cfg.axi_cfg.r_delay_max = axi_delay_max; cfg.axi_cfg.b_delay_max = axi_delay_max;
    uvm_config_db #(dma_env_cfg)::set(this, "env", "cfg", cfg);
    env = dma_env::type_id::create("env", this);
  endfunction

  function void end_of_elaboration_phase(uvm_phase phase);
    if (uvm_report_enabled(UVM_HIGH)) uvm_top.print_topology();
  endfunction

  task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    wait (crif.rst_n === 1'b1);
    repeat (5) @(posedge crif.clk);
    foreach (vseq_names[i]) begin
      uvm_object o = uvm_factory::get().create_object_by_name(vseq_names[i], get_full_name(), vseq_names[i]);
      dma_base_vseq v;
      if (!$cast(v, o)) `uvm_fatal("DMA_TEST", {"unknown virtual sequence ", vseq_names[i]})
      v.init(env, sys, crif);
      `uvm_info("DMA_TEST", {"running ", vseq_names[i]}, UVM_LOW)
      v.start(null);
    end
    repeat (50) @(posedge crif.clk);
    phase.drop_objection(this);
  endtask

  function void report_phase(uvm_phase phase);
    uvm_report_server rs = uvm_report_server::get_server();
    int n = rs.get_severity_count(UVM_ERROR) + rs.get_severity_count(UVM_FATAL);
    if (env.axi.slv.cfg.vif.viol_cnt != 0) begin
      `uvm_error("DMA_TEST", $sformatf("%0d AXI protocol violation(s) flagged by the VIP interface checker", env.axi.slv.cfg.vif.viol_cnt))
      n++;
    end
    if (n == 0) `uvm_info("DMA_TEST", "** TEST PASSED **", UVM_NONE)
    else        `uvm_info("DMA_TEST", $sformatf("** TEST FAILED ** (%0d error(s))", n), UVM_NONE)
  endfunction
endclass : dma_base_test

`define DMA_TEST(NAME, VSEQS, CFG) \
class NAME extends dma_base_test; \
  `uvm_component_utils(NAME) \
  function new(string name, uvm_component parent); super.new(name, parent); vseq_names = VSEQS; endfunction \
  virtual function void configure(); CFG endfunction \
endclass

// ---- ported from the original testbench
`DMA_TEST(dma_reset_test,                   '{"dma_reset_vseq"}, )
`DMA_TEST(dma_directed_reg_write_read_test, '{"dma_directed_vseq"}, )
// ---- registers
`DMA_TEST(dma_reg_access_test,              '{"dma_reg_access_vseq"}, )
// ---- transfers
`DMA_TEST(dma_mem2mem_test,                 '{"dma_mem2mem_vseq"}, )
`DMA_TEST(dma_mem2mem_joint_test,           '{"dma_mem2mem_joint_vseq"}, )
`DMA_TEST(dma_mem2mem_rand_test,            '{"dma_mem2mem_rand_vseq"}, )
`DMA_TEST(dma_burst_test,                   '{"dma_burst_vseq"}, )
`DMA_TEST(dma_4k_test,                      '{"dma_4k_vseq"}, )
`DMA_TEST(dma_list_test,                    '{"dma_list_vseq"}, )
`DMA_TEST(dma_power_down_test,              '{"dma_power_down_vseq"}, )
`DMA_TEST(dma_endian_test,                  '{"dma_endian_vseq"}, )
`DMA_TEST(dma_joint_4k_test,                '{"dma_joint_4k_vseq"}, )          // reproduces a DUT issue (fails)
`DMA_TEST(dma_fixed_addr_test,              '{"dma_fixed_addr_vseq"}, )        // reproduces a DUT issue (fails)
`DMA_TEST(dma_joint_small_burst_test,       '{"dma_joint_small_burst_vseq"}, ) // reproduces a DUT issue (fails)
`DMA_TEST(dma_endian_narrow_test,           '{"dma_endian_narrow_vseq"}, )     // reproduces a DUT issue (fails)
`DMA_TEST(dma_periph_test,                  '{"dma_periph_vseq"}, )
`DMA_TEST(dma_swctrl_test,                  '{"dma_swctrl_vseq"}, )
`DMA_TEST(dma_backpressure_test,            '{"dma_mem2mem_rand_vseq"}, axi_ready_pct = 40; axi_delay_max = 12;)
`DMA_TEST(dma_slow_mem_test,                '{"dma_mem2mem_rand_vseq", "dma_list_vseq"}, axi_ready_pct = 75; axi_delay_max = 40;)
// ---- interrupts, errors, timeouts, watchdog
`DMA_TEST(dma_int_test,                     '{"dma_int_vseq"}, )
`DMA_TEST(dma_axi_err_test,                 '{"dma_axi_err_vseq"}, )
`DMA_TEST(dma_timeout_test,                 '{"dma_timeout_vseq"}, )
`DMA_TEST(dma_wdt_test,                     '{"dma_wdt_vseq"}, )
// ---- channel control
`DMA_TEST(dma_pause_test,                   '{"dma_pause_vseq"}, )
`DMA_TEST(dma_power_down_enable_test,       '{"dma_power_down_enable_vseq"}, ) // reproduces a DUT issue (fails)
`DMA_TEST(dma_restart_test,                 '{"dma_restart_vseq"}, )
`DMA_TEST(dma_reset_active_test,            '{"dma_reset_active_vseq"}, )
// ---- random regression
`DMA_TEST(dma_random_test,                  '{"dma_random_vseq"}, )
