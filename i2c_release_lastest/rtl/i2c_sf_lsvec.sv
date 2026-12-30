//------------------------------------------------------------------------------
// i2c_sf_lsvec : groups the outputs of one copy for the lockstep comparator, table of 20.9. Combinational.
//   vp : group vector of the clk_p pair (with ASYNC = 0: of the single pair), vi : of the clk_i pair.
//------------------------------------------------------------------------------
module i2c_sf_lsvec
  import apb_i2c_pkg::*;
#(parameter bit ASYNC = 1'b1) (
  input  cp_out_t    po,
  input  p2i_t       px,
  input  p2i_hold_t  ph,
  input  ci_out_t    io,
  input  i2p_t       ix,
  input  i2p_hold_t  ih,
  output logic [7:0][31:0] vp, vi
);
  logic [22:0] cmd_wd;
  logic [15:0] ttx_wd, crx_wd;
  logic [16:0] trx_wd;
  logic [6:0]  pads;
  logic [177:0] pay;
  assign cmd_wd = po.cmd_we ? po.cmd_wd : 23'd0;           // write data is defined only with the strobe
  assign ttx_wd = po.ttx_we ? po.ttx_wd : 16'd0;
  assign crx_wd = io.crx_we ? io.crx_wd : 16'd0;
  assign trx_wd = io.trx_we ? io.trx_wd : 17'd0;
  assign pads   = {io.scl_oe, io.sda_oe, io.cs_en, io.hs_mode, io.pp_en, io.alert_oe, io.wakeup};
  assign pay    = {ih.ev_par, ih.ev};
  if (ASYNC) begin : g_async
    always_comb begin
      vp = '0;
      vp[0] = 32'({po.pready, po.pslverr, po.irq, po.dma_req, po.dma_end_ack, po.dma_req_type, px.cfg_req_t, px.cfg_req_n,
                   px.ev_ack_t, px.ev_ack_n, px.srst_req, px.srst_req_n, px.bg_req_t, px.bg_req_n, px.key_open, ttx_wd[15:10]});
      vp[1] = po.prdata;
      vp[2] = 32'({ph.cfg_pay[39:32], po.cmd_we, po.ttx_we, po.cmd_wb, po.ttx_wb, cmd_wd[22:17]});
      vp[3] = ph.cfg_pay[31:0];
      vp[4] = 32'({cmd_wd[16:0], ttx_wd[9:0], ph.cfg_par});
      vp[5] = 32'({po.crx_rb, po.trx_rb, px.ovrd, ph.ttx_snap, ph.ttx_snap_p, po.status});
      vp[6] = po.intr_stat;
      vi = '0;
      vi[0] = 32'({ix.lvl.alert_req, pads, ix.lvl.wake[4], ix.lvl.alert_line, ix.lvl.ctrl_wait});
      vi[1] = {ix.cmd_rg, ix.ttx_rg, ix.lvl.cmd_locked, ix.lvl.wake[3:0], ix.lvl.tack_hold, ix.lvl.devid_act, ix.lvl.sda_oe, ix.lvl.scl_oe,
               ix.lvl.sda_f, ix.lvl.scl_f, ix.lvl.smbrst_act, ix.lvl.busclr_act, ix.lvl.hs_act, ix.lvl.tgt_hold, ix.lvl.tgt_rw,
               ix.lvl.tgt_act, ix.lvl.ctrl_hold, ix.lvl.ctrl_act, ix.lvl.bus_busy};
      vi[2] = 32'({io.crx_we, io.crx_wb, crx_wd, ix.cfg_ack_t, ix.cfg_ack_n, ix.ev_req_t, ix.ev_req_n, ix.srst_ack, ix.srst_ack_n,
                   ix.bg_ack_t, ix.bg_ack_n});
      vi[3] = 32'({io.trx_we, io.trx_wb, trx_wd, io.trx_we & io.trx_mark, io.crx_we & io.crx_mark});
      {vi[7], vi[6], vi[5], vi[4]} = pay[127:0] ^ 128'(pay[177:128]);
    end
  end else begin : g_sync
    always_comb begin
      vi = '0;
      vp = '0;
      vp[0] = 32'({pads, po.pslverr, po.irq, po.dma_req, po.dma_end_ack, po.dma_req_type});
      vp[1] = po.prdata;
      vp[2] = 32'({po.cmd_we, po.ttx_we, po.cmd_wb, po.ttx_wb, cmd_wd[22:17], ttx_wd[15:10], po.status[2]});
      vp[3] = 32'({cmd_wd[16:0], ttx_wd[9:0]});
      vp[4] = 32'({io.crx_we, io.crx_wb, crx_wd, po.status[9:3], po.status[1:0]});
      vp[5] = 32'({io.trx_we, io.trx_wb, trx_wd, io.trx_we & io.trx_mark});
      vp[6] = po.intr_stat;
      vp[7] = 32'({po.crx_rb, po.trx_rb, io.cmd_rb, io.ttx_rb});
    end
  end
endmodule
