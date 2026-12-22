// -----------------------------------------------------------------------------
// dma_env - environment of dma_axi64
//
//   apb      apb_env  (user APB VIP): requester agent on the DMA configuration port; no APB scoreboard (the DUT is not
//            a memory). Front door of the register model (apb_reg_adapter) + explicit predictor on its monitor.
//   axi      axi5_env (user AXI5 VIP): subordinate agent = system memory on the DMA AXI master port, with the VIP
//            reference-memory scoreboard (checks every DMA read returns memory content, tracks DMA writes) and the
//            VIP pin-level protocol checker (vip_axi5_if).
//   regmodel dma_reg_model (RAL)
//   sb       dma_scoreboard (DMA data path: read stream -> write stream, addresses, burst rules, command fetches)
//   cov      dma_coverage   (DMA functional coverage model)
//   periph   dma_periph_model (periph_req / periph_clr peripherals)
// -----------------------------------------------------------------------------
class dma_env_cfg extends uvm_object;
  `uvm_object_utils(dma_env_cfg)
  apb_agent_cfg  apb_cfg;
  axi5_agent_cfg axi_cfg;
  bit            has_cov     = 1;
  bit            has_axi_sb  = 1;       // VIP AXI5 reference-memory scoreboard
  function new(string name = "dma_env_cfg");
    super.new(name);
  endfunction
endclass : dma_env_cfg

class dma_env extends uvm_env;
  `uvm_component_utils(dma_env)

  dma_env_cfg                  cfg;
  apb_env                      apb;
  axi5_env                     axi;
  dma_reg_model                regmodel;
  apb_reg_adapter              adapter;
  uvm_reg_predictor #(apb_item) predictor;
  dma_scoreboard               sb;
  dma_coverage                 cov;
  dma_periph_model             periph;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    apb_env_cfg  acfg;
    axi5_env_cfg xcfg;
    super.build_phase(phase);
    if (!uvm_config_db #(dma_env_cfg)::get(this, "", "cfg", cfg)) `uvm_fatal("DMA_ENV", "no dma_env_cfg")

    acfg = apb_env_cfg::type_id::create("acfg");
    acfg.mst_cfg = cfg.apb_cfg;
    acfg.slv_cfg = null;
    acfg.has_scoreboard = 0;
    uvm_config_db #(apb_env_cfg)::set(this, "apb", "cfg", acfg);
    apb = apb_env::type_id::create("apb", this);

    xcfg = axi5_env_cfg::type_id::create("xcfg");
    xcfg.mst_cfg = null;
    xcfg.slv_cfg = cfg.axi_cfg;
    xcfg.has_scoreboard = cfg.has_axi_sb;
    uvm_config_db #(axi5_env_cfg)::set(this, "axi", "cfg", xcfg);
    axi = axi5_env::type_id::create("axi", this);

    regmodel = dma_reg_model::type_id::create("regmodel");
    regmodel.build();
    regmodel.lock_model();
    adapter   = apb_reg_adapter::type_id::create("adapter");
    predictor = uvm_reg_predictor #(apb_item)::type_id::create("predictor", this);

    sb     = dma_scoreboard::type_id::create("sb", this);
    periph = dma_periph_model::type_id::create("periph", this);
    if (cfg.has_cov) cov = dma_coverage::type_id::create("cov", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    regmodel.default_map.set_sequencer(apb.mst.sqr, adapter);
    regmodel.default_map.set_auto_predict(0);
    predictor.map     = regmodel.default_map;
    predictor.adapter = adapter;
    apb.mst.ap.connect(predictor.bus_in);

    sb.mem_cfg = cfg.axi_cfg;
    sb.vif     = cfg.axi_cfg.vif;
    axi.slv.ap.connect(sb.axi_imp);
    if (cov != null) begin
      sb.ap_done.connect(cov.desc_imp);
      axi.slv.ap.connect(cov.axi_imp);
      apb.mst.ap.connect(cov.apb_imp);
      apb.mst.mon.ap_setup.connect(cov.apb_setup_imp);
    end
  endfunction

  // ---------------------------------------------------------------- memory backdoor
  // The VIP subordinate memory (cfg.mem) and the VIP scoreboard reference memory (axi.sb.ref_mem) are separate objects:
  // a backdoor preload must go to both, otherwise the VIP scoreboard flags the DMA reads of preloaded data.
  function void mem_write(longint unsigned addr, byte unsigned d);
    cfg.axi_cfg.mem.write_byte(addr, d);
    if (axi.sb != null) axi.sb.ref_mem.write_byte(addr, d);
  endfunction

  function byte unsigned mem_read(longint unsigned addr);
    return cfg.axi_cfg.mem.read_byte(addr);
  endfunction

  function void mem_fill_random(longint unsigned addr, int unsigned n);
    for (int unsigned i = 0; i < n; i++) mem_write(addr + i, byte'($urandom));
  endfunction

  // a DMA command in memory (command lists): 4 little-endian 32-bit words
  function void mem_write_cmd(dma_desc d);
    bit [127:0] w = {d.cmd3(), 22'h0, d.size, d.wr_addr, d.rd_addr};
    for (int i = 0; i < 16; i++) mem_write(longint'(d.my_addr) + i, w[8*i +: 8]);
  endfunction
endclass : dma_env
