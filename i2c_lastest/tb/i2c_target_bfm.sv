/* verilator lint_off IMPURE */  // the tasks of the testbench are marked no_inline_task
//------------------------------------------------------------------------------
// i2c_target_bfm : external I2C target seen by the controller role of the IP.
//   - ACKs {addr, R/W}; with addr = 0x7A / 0x7C / 0x0C it plays a 10-bit target, the
//     Device ID address or the ARA, because the bytes that follow are plain data.
//   - nack_idx  : index of the written data byte that is NACKed (-1 = never)
//   - stretch_ns: SCL is held for this time after the ACK bit of every byte
//------------------------------------------------------------------------------
`timescale 1ns/1ps
module i2c_target_bfm (
  input  logic scl, sda,                    // level of the bus
  output logic scl_drv, sda_drv             // 1 = pull the line low (open drain)
);

  bit         en         = 0;
  logic [6:0] addr       = 7'h50;
  int         nack_idx   = -1;
  int         stretch_ns = 0;
  real        t_hd       = 100.0;      // SCL fall -> SDA change
  logic [7:0] tx_mem [0:511];
  int         tx_idx     = 0;
  logic [7:0] rx_mem [0:511];
  int         rx_cnt     = 0;
  bit         stretching = 0;
  real        t_str      = 0;

  // the tasks write pull_*; an explicit process copies them (see apb_master_bfm)
  logic pull_scl = 0, pull_sda = 0;
  always begin
    scl_drv = pull_scl; sda_drv = pull_sda;
    @(pull_scl or pull_sda);
  end

  typedef enum int {T_IDLE, T_ADDR, T_RX, T_TX, T_WAIT} st_t;
  st_t        st  = T_IDLE;
  int         cnt = 0;                 // SCL rising edges seen in the current byte
  int         di  = 0;                 // data byte index since the last address
  logic [7:0] sh  = 0, tx_byte = 0;
  logic       rw  = 0, mack = 1;
  logic       p_scl = 1, p_sda = 1, c_scl, c_sda;

  task automatic reset(); /*verilator no_inline_task*/
    pull_scl = 0; pull_sda = 0; st = T_IDLE; cnt = 0; di = 0;
    nack_idx = -1; stretch_ns = 0; stretching = 0; tx_idx = 0; rx_cnt = 0; t_hd = 100.0;
  endtask

  task automatic load_tx(); /*verilator no_inline_task*/
    tx_byte = tx_mem[tx_idx % 512];
    tx_idx++;
    pull_sda = ~tx_byte[7];
  endtask

  task automatic on_scl_fall(); /*verilator no_inline_task*/
    bit ack;
    case (st)
      T_ADDR, T_RX:
        if (cnt == 8) begin
          if (st == T_ADDR) ack = en && sh[7:1] == addr && !(addr == 0 && sh[0]);
          else begin
            ack = (di != nack_idx);
            rx_mem[rx_cnt % 512] = sh;
            rx_cnt++;
            di++;
          end
          #(t_hd);
          if (ack) pull_sda = 1;
          else     st = T_WAIT;
        end else if (cnt == 9) begin
          if (st == T_ADDR) begin
            di = 0;
            rw = sh[0];
            st = rw ? T_TX : T_RX;
          end
          cnt = 0;
          if (stretch_ns > 0) begin
            pull_scl = 1; stretching = 1;
          end
          #(t_hd);
          if (st == T_TX) load_tx(); else pull_sda = 0;
          if (stretch_ns > 0) begin
            t_str = $realtime;           // reset() ends the stretch
            while (stretching && ($realtime - t_str) < stretch_ns) #1;
            pull_scl = 0; stretching = 0;
          end
        end
      T_TX:
        if (cnt < 8 && cnt > 0) begin
          #(t_hd);
          pull_sda = ~tx_byte[7 - cnt];
        end else if (cnt == 8) begin
          #(t_hd);
          pull_sda = 0;
        end else if (cnt == 9) begin
          cnt = 0;
          #(t_hd);
          if (mack == 1'b0) load_tx();
          else              st = T_WAIT;
        end
      default: ;
    endcase
  endtask

  always begin
    if (scl === p_scl && sda === p_sda) @(scl or sda);
    #0.1;                               // merge edges that occur at the same time
    c_scl = scl; c_sda = sda;
    if (p_scl === 1'b1 && c_scl === 1'b1 && p_sda !== c_sda) begin
      p_sda = c_sda;
      pull_sda = 0;
      cnt = 0;
      st = (c_sda === 1'b0) ? T_ADDR : T_IDLE;       // START : STOP
    end else if (p_scl !== 1'b1 && c_scl === 1'b1) begin
      p_scl = c_scl; p_sda = c_sda;
      if (st != T_IDLE) begin
        if (cnt < 8) sh = {sh[6:0], c_sda};
        else         mack = c_sda;
        cnt++;
      end
    end else if (p_scl !== 1'b0 && c_scl === 1'b0) begin
      p_scl = c_scl; p_sda = c_sda;
      on_scl_fall();
    end else begin
      p_scl = c_scl; p_sda = c_sda;
    end
  end

endmodule
