// -----------------------------------------------------------------------------
// dma_reg_model - UVM register model (RAL) of the dma_axi64 build under test
//   * front door: the user's APB VIP (apb_reg_adapter + apb_sequencer), explicit prediction from the APB monitor
//   * fields follow the implemented RTL build (features removed by the build read 0 and are modelled RO);
//     deviations of the RTL from the PR200 TRM rev 1.6 are listed in uvm_tb/doc/dma_tb.md and checked by
//     dma_reg_reset_test (they are reported as UVM_WARNING "SPEC_DEV" there, not as errors)
//   * volatile fields (status, HW-cleared) are not compared by mirror()
// -----------------------------------------------------------------------------
class dma_reg extends uvm_reg;
  `uvm_object_utils(dma_reg)

  function new(string name = "dma_reg");
    super.new(name, 32, UVM_NO_COVERAGE);
  endfunction

  // add one field: access = "RW" "RO" "WO" "W1S" ...
  function uvm_reg_field fld(string name, int unsigned size, int unsigned lsb, string access, bit volat, uvm_reg_data_t rst);
    uvm_reg_field f = uvm_reg_field::type_id::create(name, , get_full_name());
    f.configure(this, size, lsb, access, volat, rst, 1, 1, 0);
    return f;
  endfunction
endclass : dma_reg

class dma_ch_reg_block extends uvm_reg_block;
  `uvm_object_utils(dma_ch_reg_block)

  dma_reg cmd0, cmd1, cmd2, cmd3, static0, static1, static2, static3, static4;
  dma_reg restrict_r, rd_offsets, wr_offsets, fifo_fullness, cmd_outs, ch_enable, ch_start, ch_active, count;
  dma_reg int_rawstat, int_clear, int_enable, int_status;

  function new(string name = "dma_ch_reg_block");
    super.new(name, UVM_NO_COVERAGE);
  endfunction

  protected function dma_reg mk(string name, uvm_reg_addr_t ofs);
    dma_reg r = dma_reg::type_id::create(name, , get_full_name());
    r.configure(this, null, "");
    default_map.add_reg(r, ofs, "RW");
    return r;
  endfunction

  virtual function void build();
    uvm_reg_field f;
    default_map = create_map("map", 0, 4, UVM_LITTLE_ENDIAN, 1);

    cmd0 = mk("CMD_REG0", CH_CMD0);        f = cmd0.fld("RD_START_ADDR", 32, 0, "RW", 0, 0);
    cmd1 = mk("CMD_REG1", CH_CMD1);        f = cmd1.fld("WR_START_ADDR", 32, 0, "RW", 0, 0);
    cmd2 = mk("CMD_REG2", CH_CMD2);        f = cmd2.fld("BUFFER_SIZE", DMA_BUFF_BITS, 0, "RW", 0, 0);
    cmd3 = mk("CMD_REG3", CH_CMD3);        f = cmd3.fld("CMD_SET_INT", 1, 0, "RW", 0, 0);
                                           f = cmd3.fld("CMD_LAST", 1, 1, "RW", 0, 0);
                                           f = cmd3.fld("CMD_NEXT_ADDR", 30, 2, "RW", 0, 0);
    static0 = mk("STATIC_REG0", CH_STATIC0);
      f = static0.fld("RD_BURST_MAX_SIZE", 8, 0, "RW", 0, 0);
      f = static0.fld("RD_TOKENS", 6, 16, "RW", 0, 1);
      f = static0.fld("RD_OUTS_MAX", 4, 24, "RW", 0, 0);
      f = static0.fld("RD_OUTSTANDING", 1, 30, "RO", 0, 0);       // outstanding mode removed by the build
      f = static0.fld("RD_INCR", 1, 31, "RW", 0, 1);
    static1 = mk("STATIC_REG1", CH_STATIC1);
      f = static1.fld("WR_BURST_MAX_SIZE", 8, 0, "RW", 0, 0);
      f = static1.fld("WR_TOKENS", 6, 16, "RW", 0, 1);              // reads RD_TOKENS while the channel is in joint mode
      f = static1.fld("WR_OUTS_MAX", 4, 24, "RW", 0, 0);
      f = static1.fld("WR_OUTSTANDING", 1, 30, "RO", 0, 0);
      f = static1.fld("WR_INCR", 1, 31, "RW", 0, 1);
    static2 = mk("STATIC_REG2", CH_STATIC2);
      f = static2.fld("FRAME_WIDTH", 12, 0, "RO", 0, 0);            // block mode removed
      f = static2.fld("BLOCK", 1, 15, "RO", 0, 0);
      f = static2.fld("JOINT", 1, 16, "RW", 0, 1);
      f = static2.fld("AUTO_RETRY", 1, 17, "RO", 0, 0);
      f = static2.fld("RD_CMD_PORT_NUM", 1, 20, "RO", 0, 0);
      f = static2.fld("RD_PORT_NUM", 1, 21, "RO", 0, 0);
      f = static2.fld("WR_PORT_NUM", 1, 22, "RO", 0, 0);
      f = static2.fld("INT_NUM", 3, 24, "RO", 0, 0);                // single interrupt
      f = static2.fld("END_SWAP", 2, 28, "RW", 0, 0);
    static3 = mk("STATIC_REG3", CH_STATIC3);
      f = static3.fld("RD_WAIT_LIMIT", 12, 0, "RO", 0, 0);          // scheduler removed
      f = static3.fld("WR_WAIT_LIMIT", 12, 16, "RO", 0, 0);
    static4 = mk("STATIC_REG4", CH_STATIC4);
      f = static4.fld("RD_PERIPH_NUM", 5, 0, "RW", 0, 0);
      f = static4.fld("RD_PERIPH_DELAY", 3, 8, "RW", 0, 0);
      f = static4.fld("RD_PERIPH_BLOCK", 1, 15, "RO", 0, 0);
      f = static4.fld("WR_PERIPH_NUM", 5, 16, "RW", 0, 0);
      f = static4.fld("WR_PERIPH_DELAY", 3, 24, "RW", 0, 0);
      f = static4.fld("WR_PERIPH_BLOCK", 1, 31, "RO", 0, 0);
    restrict_r = mk("RESTRICT_REG", CH_RESTRICT);
      f = restrict_r.fld("RESTRICT", 9, 0, "RO", 1, 0);
    rd_offsets = mk("READ_OFFSET_REG", CH_RD_OFFSETS);
      f = rd_offsets.fld("RD_OFFSET", 10, 0, "RO", 1, 0);
      f = rd_offsets.fld("RD_Y_OFFSET", 2, 16, "RO", 1, 0);
    wr_offsets = mk("WRITE_OFFSET_REG", CH_WR_OFFSETS);
      f = wr_offsets.fld("WR_OFFSET", 10, 0, "RO", 1, 0);
      f = wr_offsets.fld("WR_Y_OFFSET", 2, 16, "RO", 1, 0);
    fifo_fullness = mk("FIFO_FULLNESS_REG", CH_FIFO_FULLNESS);
      f = fifo_fullness.fld("RD_GAP", 6, 0, "RO", 1, DMA_FIFO_BYTES);
      f = fifo_fullness.fld("WR_FULLNESS", 6, 16, "RO", 1, 0);
    cmd_outs = mk("CMD_OUTS_REG", CH_CMD_OUTS);
      f = cmd_outs.fld("RD_CMD_OUTS", 4, 0, "RO", 1, 0);
      f = cmd_outs.fld("WR_CMD_OUTS", 4, 8, "RO", 1, 0);
    ch_enable = mk("CH_ENABLE_REG", CH_ENABLE);
      f = ch_enable.fld("CH_ENABLE", 1, 0, "RW", 0, 1);
    ch_start = mk("CH_START_REG", CH_START);
      f = ch_start.fld("CH_START", 1, 0, "WO", 0, 0);
    ch_active = mk("CH_ACTIVE_REG", CH_ACTIVE);
      f = ch_active.fld("CH_RD_ACTIVE", 1, 0, "RO", 1, 0);
      f = ch_active.fld("CH_WR_ACTIVE", 1, 1, "RO", 1, 0);
    count = mk("COUNT_REG", CH_COUNT);
      f = count.fld("BUFF_COUNT", 12, 0, "RO", 1, 0);
      f = count.fld("INT_COUNT", 4, 16, "RO", 1, 0);
    int_rawstat = mk("INT_RAWSTAT_REG", CH_INT_RAWSTAT);
      f = int_rawstat.fld("INT_RAWSTAT", DMA_INT_NUM, 0, "W1S", 1, 0);
    int_clear = mk("INT_CLEAR_REG", CH_INT_CLEAR);
      f = int_clear.fld("INT_CLEAR", DMA_INT_NUM, 0, "WO", 0, 0);
    int_enable = mk("INT_ENABLE_REG", CH_INT_ENABLE);
      f = int_enable.fld("INT_ENABLE", DMA_INT_NUM, 0, "RW", 0, 13'h1FFF);
    int_status = mk("INT_STATUS_REG", CH_INT_STATUS);
      f = int_status.fld("INT_STATUS", DMA_INT_NUM, 0, "RO", 1, 0);

    // registers that the generic UVM register sequences must not touch
    uvm_resource_db #(bit)::set({"REG::", ch_start.get_full_name()},  "NO_REG_TESTS", 1, this);
    uvm_resource_db #(bit)::set({"REG::", int_clear.get_full_name()}, "NO_REG_TESTS", 1, this);
    uvm_resource_db #(bit)::set({"REG::", int_rawstat.get_full_name()}, "NO_REG_BIT_BASH_TEST", 1, this);
    uvm_resource_db #(bit)::set({"REG::", ch_enable.get_full_name()}, "NO_REG_BIT_BASH_TEST", 1, this);
  endfunction
endclass : dma_ch_reg_block

class dma_shared_reg_block extends uvm_reg_block;
  `uvm_object_utils(dma_shared_reg_block)

  dma_reg int0_status, core0_joint, core0_prio, core0_clkdiv, core0_start, periph_rx_ctrl, periph_tx_ctrl, idle;
  dma_reg user_def_stat, user_def0_stat0, user_def0_stat1;

  function new(string name = "dma_shared_reg_block");
    super.new(name, UVM_NO_COVERAGE);
  endfunction

  protected function dma_reg mk(string name, uvm_reg_addr_t ofs);
    dma_reg r = dma_reg::type_id::create(name, , get_full_name());
    r.configure(this, null, "");
    default_map.add_reg(r, ofs, "RW");
    return r;
  endfunction

  virtual function void build();
    uvm_reg_field f;
    default_map = create_map("map", 0, 4, UVM_LITTLE_ENDIAN, 1);
    int0_status    = mk("INT0_STATUS", SH_INT0_STATUS);          f = int0_status.fld("CORE0_CH_INT0_STAT", 8, 0, "RO", 1, 0);
    core0_joint    = mk("CORE0_JOINT_MODE", SH_CORE0_JOINT);     f = core0_joint.fld("CORE0_JOINT_MODE", 1, 0, "RW", 0, 0);
    core0_prio     = mk("CORE0_PRIORITY", SH_CORE0_PRIO);        f = core0_prio.fld("CORE0_PRIO", 16, 0, "RO", 0, 0);       // priority modes removed
    core0_clkdiv   = mk("CORE0_CLKDIV", SH_CORE0_CLKDIV);        f = core0_clkdiv.fld("CORE0_CLKDIV_RATIO", 4, 0, "RO", 0, 0); // no clock divider
    core0_start    = mk("CORE0_CH_START", SH_CORE0_START);       f = core0_start.fld("CORE0_CHANNEL_START", 8, 0, "WO", 0, 0);
    periph_rx_ctrl = mk("PERIPH_RX_CTRL", SH_PERIPH_RX_CTRL);    f = periph_rx_ctrl.fld("PERIPH_RX_REQ", 31, 1, "RW", 1, 0);
    periph_tx_ctrl = mk("PERIPH_TX_CTRL", SH_PERIPH_TX_CTRL);    f = periph_tx_ctrl.fld("PERIPH_TX_REQ", 31, 1, "RW", 1, 0);
    idle           = mk("IDLE", SH_IDLE);                         f = idle.fld("IDLE", 1, 0, "RO", 1, 1);
    user_def_stat   = mk("USER_DEF_STATUS", SH_USER_DEF_STAT);    f = user_def_stat.fld("USER_DEF", 32, 0, "RO", 0, DMA_USER_DEF_STAT);
    user_def0_stat0 = mk("USER_CORE0_DEF_STATUS0", SH_USER_DEF0_STAT0); f = user_def0_stat0.fld("USER_DEF0_0", 32, 0, "RO", 0, DMA_USER_DEF0_STAT0);
    user_def0_stat1 = mk("USER_CORE0_DEF_STATUS1", SH_USER_DEF0_STAT1); f = user_def0_stat1.fld("USER_DEF0_1", 32, 0, "RO", 0, DMA_USER_DEF0_STAT1);
    uvm_resource_db #(bit)::set({"REG::", core0_start.get_full_name()}, "NO_REG_TESTS", 1, this);
    // writing the peripheral request registers starts bursts of a configured channel
    uvm_resource_db #(bit)::set({"REG::", periph_rx_ctrl.get_full_name()}, "NO_REG_BIT_BASH_TEST", 1, this);
    uvm_resource_db #(bit)::set({"REG::", periph_tx_ctrl.get_full_name()}, "NO_REG_BIT_BASH_TEST", 1, this);
  endfunction
endclass : dma_shared_reg_block

class dma_reg_model extends uvm_reg_block;
  `uvm_object_utils(dma_reg_model)

  dma_ch_reg_block     ch0;
  dma_shared_reg_block sh;

  function new(string name = "dma_reg_model");
    super.new(name, UVM_NO_COVERAGE);
  endfunction

  virtual function void build();
    default_map = create_map("apb_map", 0, 4, UVM_LITTLE_ENDIAN, 1);
    ch0 = dma_ch_reg_block::type_id::create("ch0", , get_full_name());
    ch0.configure(this, "");
    ch0.build();
    default_map.add_submap(ch0.default_map, DMA_CH0_BASE);
    sh = dma_shared_reg_block::type_id::create("shared", , get_full_name());
    sh.configure(this, "");
    sh.build();
    default_map.add_submap(sh.default_map, DMA_SHARED_BASE);
  endfunction
endclass : dma_reg_model
