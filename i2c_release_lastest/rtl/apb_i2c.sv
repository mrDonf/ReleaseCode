//------------------------------------------------------------------------------
// apb_i2c : I2C controller and target with an APB4 port, SMBus/PMBus, UFm, two DMA channels, two clock
//           domains, clock gating and functional safety. Top level: synchronizers, FIFO memories, the two
//           cores, the safety blocks and the gates in front of the pads.
//------------------------------------------------------------------------------
module apb_i2c
  import apb_i2c_pkg::*;
#(
  parameter int           FIFO_DEPTH  = 16,
  parameter int           TFIFO_DEPTH = FIFO_DEPTH,
  parameter int           APB_AW      = 12,
  parameter logic [23:0]  DEVID_RST   = 24'h000000,
  parameter logic [31:0]  VERSION     = 32'h0003_0500,
  parameter logic [127:0] UDID_RST    = 128'h0,
  parameter bit           SMBUS_EN    = 1'b1,
  parameter bit           ARP_EN      = 1'b1,
  parameter bit           ASYNC_CLK   = 1'b1,
  parameter int           DMA_CH      = 2,
  parameter int           SYNC_STAGES = 2,
  parameter int           CG_MODE     = 1,
  parameter int           SAFETY_LVL  = 0
) (
  // APB4 and check signals
  input  logic              PCLK, PRESETn, PSEL, PENABLE, PWRITE,
  input  logic [APB_AW-1:0] PADDR,
  input  logic [31:0]       PWDATA,
  input  logic [3:0]        PSTRB,
  input  logic [2:0]        PPROT,
  output logic [31:0]       PRDATA,
  output logic              PREADY, PSLVERR,
  input  logic              PSELCHK, PENABLECHK, PCTRLCHK,
  input  logic [1:0]        PADDRCHK,
  input  logic [3:0]        PWDATACHK,
  input  logic              PSTRBCHK,
  output logic [3:0]        PRDATACHK,
  output logic              PREADYCHK, PSLVERRCHK,
  // I2C bus, UFm, SMBALERT#
  input  logic              scl_i, sda_i, smbalert_i,
  output logic              scl_oe_o, sda_oe_o, scl_cs_en_o, hs_mode_o, ufm_pp_en_o, smbalert_oe_o,
  // interrupts
  output logic              irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o,
  // DMA channels
  output logic              dma_req_o,
  output logic [1:0]        dma_req_type_o,
  input  logic              dma_ack_i,
  input  logic [1:0]        dma_ack_type_i,
  input  logic              dma_end_req_i,
  output logic              dma_end_ack_o,
  output logic              dma1_req_o,
  output logic [1:0]        dma1_req_type_o,
  input  logic              dma1_ack_i,
  input  logic [1:0]        dma1_ack_type_i,
  input  logic              dma1_end_req_i,
  output logic              dma1_end_ack_o,
  // status
  output logic [31:0]       status_intr_stat_o,
  output logic              status_bus_busy_o, status_ctrl_active_o, status_ctrl_wait_o,
  output logic              status_ctrl_hold_o, status_tgt_active_o, status_tgt_hold_o,
  output logic [1:0]        status_dma_sel_o, status_dma1_sel_o,
  // I2C clock, wake-up. The DFT ports are for the scan insertion; no RTL uses them
  input  logic              I2C_CLK, I2C_RSTn,
  output logic              wakeup_o,
  input  logic              dft_clk, dft_rst_n, dft_scan_en_i, dft_test_en_i,
  // functional safety
  output logic [1:0]        sf_fault_p_o, sf_fault_i_o,
  output logic              sf_safe_o, sf_ce_o, sf_irq_o,
  output logic [4:0]        irq_chk_o,
  output logic              dma_chk_o, dma1_chk_o,
  input  logic              dma_chk_i, dma1_chk_i
);
  localparam bit SF = (SAFETY_LVL != 0);
  localparam bit LS = (SAFETY_LVL == 2);

  // ---- legal parameter values (2.3) ----
  if (!(FIFO_DEPTH inside {4, 8, 16, 32}))        $fatal(1, "apb_i2c: FIFO_DEPTH must be 4, 8, 16 or 32");
  if (!(TFIFO_DEPTH inside {4, 8, 16, 32}))       $fatal(1, "apb_i2c: TFIFO_DEPTH must be 4, 8, 16 or 32");
  if (APB_AW < 12)                                $fatal(1, "apb_i2c: APB_AW must be at least 12");
  if (DMA_CH < 0 || DMA_CH > 2)                   $fatal(1, "apb_i2c: DMA_CH must be 0, 1 or 2");
  if (SYNC_STAGES != 2 && SYNC_STAGES != 3)       $fatal(1, "apb_i2c: SYNC_STAGES must be 2 or 3");
  if (CG_MODE < 0 || CG_MODE > 2)                 $fatal(1, "apb_i2c: CG_MODE must be 0, 1 or 2");
  if (SAFETY_LVL < 0 || SAFETY_LVL > 2)           $fatal(1, "apb_i2c: SAFETY_LVL must be 0, 1 or 2");
  if (ARP_EN && !SMBUS_EN)                        $fatal(1, "apb_i2c: ARP_EN = 1 needs SMBUS_EN = 1");

  // values of the lockstep vectors of the main copies during reset (i2c_sf_lsvec)
  function automatic logic [7:0][31:0] f_vp_rst();
    f_vp_rst = '0;
    if (ASYNC_CLK) begin
      f_vp_rst[0] = 32'({1'b1, 1'b0, 4'd0, 2'd0, 2'd0, 4'd0, 8'b0101_0101, 1'b0, 6'd0});
      f_vp_rst[4] = 32'h1F;
      f_vp_rst[5] = 32'({6'd0, 6'd0, 3'b110, 7'd0, 10'd0});
    end
  endfunction
  function automatic logic [7:0][31:0] f_vi_rst();
    logic [177:0] pay;
    f_vi_rst = '0;
    if (ASYNC_CLK) begin
      f_vi_rst[1] = 32'h0000_0600;                     // SDA_F, SCL_F
      f_vi_rst[2] = 32'h0000_0055;
      pay = {20'hFFFFF, 158'd0};
      {f_vi_rst[7], f_vi_rst[6], f_vi_rst[5], f_vi_rst[4]} = pay[127:0] ^ 128'(pay[177:128]);
    end
  endfunction

  // ---- clocks and resets: selected at elaboration ----
  logic clk_p, clk_i, rst_p_n, rst_i_n;
  assign clk_p   = PCLK;
  assign rst_p_n = PRESETn;
  if (ASYNC_CLK) begin : g_clk_async
    assign clk_i   = I2C_CLK;
    assign rst_i_n = I2C_RSTn;
  end else begin : g_clk_sync
    assign clk_i   = PCLK;
    assign rst_i_n = PRESETn;
  end

  // ==========================================================================
  // Main copy of the two cores
  // ==========================================================================
  cp_in_t    pi;
  cp_out_t   po;
  ci_in_t    ii;
  ci_out_t   io;
  p2i_t      px, px_s;                                     // flops of clk_p; after the synchronizers
  i2p_t      ix, ix_s;
  p2i_hold_t ph;
  i2p_hold_t ih;
  cfg_x1_t   x1;
  logic [79:0] par_map;
  logic [22:0] cmd_rd;
  logic [15:0] ttx_rd, crx_rd;
  logic [16:0] trx_rd;
  logic [31:0] crx_marks, trx_marks;

  i2c_core_p #(.FIFO_DEPTH(FIFO_DEPTH), .TFIFO_DEPTH(TFIFO_DEPTH), .DEVID_RST(DEVID_RST), .VERSION(VERSION), .UDID_RST(UDID_RST),
               .SMBUS_EN(SMBUS_EN), .ARP_EN(ARP_EN), .ASYNC(ASYNC_CLK), .DMA_CH(DMA_CH), .SYNC_STAGES(SYNC_STAGES), .CG_MODE(CG_MODE),
               .SAFETY_LVL(SAFETY_LVL)) u_core_p (
    .clk(clk_p), .rst_n(rst_p_n), .i(pi), .crx_rd, .trx_rd, .crx_marks, .trx_marks, .s(ix_s), .sh(ih), .o(po), .x(px), .xh(ph), .x1, .par_map);

  i2c_core_i #(.FIFO_DEPTH(FIFO_DEPTH), .TFIFO_DEPTH(TFIFO_DEPTH), .DEVID_RST(DEVID_RST), .SMBUS_EN(SMBUS_EN), .ARP_EN(ARP_EN),
               .ASYNC(ASYNC_CLK), .CG_MODE(CG_MODE), .SAFETY_LVL(SAFETY_LVL)) u_core_i (
    .clk(clk_i), .rst_n(rst_i_n), .i(ii), .s(px_s), .sh(ph), .x1_i(x1), .o(io), .x(ix), .xh(ih));

  // ==========================================================================
  // Synchronizers (14.1)
  // ==========================================================================
  logic lpbk;
  assign lpbk = io.lpbk;
  i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(1'b1), .JITTER(1'b0)) u_sync_scl (.clk(clk_i), .rst_n(rst_i_n), .d(lpbk ? ~io.scl_oe : scl_i), .q(ii.scl_s));
  i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(1'b1), .JITTER(1'b0)) u_sync_sda (.clk(clk_i), .rst_n(rst_i_n), .d(lpbk ? ~io.sda_oe : sda_i), .q(ii.sda_s));
  if (SMBUS_EN) begin : g_sync_alert
    i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(1'b1)) u_sync (.clk(clk_i), .rst_n(rst_i_n), .d(smbalert_i), .q(ii.alert_s));
  end else begin : g_no_alert
    assign ii.alert_s = 1'b1;
  end
  if (ASYNC_CLK) begin : g_cdc
    for (genvar n = 0; n < $bits(p2i_t); n++) begin : g_p2i
      i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(P2I_RST[n])) u_sync (.clk(clk_i), .rst_n(rst_i_n), .d(px[n]), .q(px_s[n]));
    end
    for (genvar n = 0; n < $bits(i2p_t); n++) begin : g_i2p
      i2c_sync2 #(.STAGES(SYNC_STAGES), .EXTRA(I2P_EXTRA[n] ? 1 : 0), .RST_VAL(I2P_RST[n])) u_sync (.clk(clk_p), .rst_n(rst_p_n), .d(ix[n]), .q(ix_s[n]));
    end
  end else begin : g_no_cdc
    assign px_s = px;
    assign ix_s = ix;
  end

  // ==========================================================================
  // FIFO memories: {check bits, data}. The six check bits are removed with SAFETY_LVL = 0.
  // ==========================================================================
  localparam int EB = SF ? 6 : 0;
  if (!SF) begin : g_no_ecc_bits
    assign cmd_rd[22:17] = 6'd0;
    assign ttx_rd[15:10] = 6'd0;
    assign crx_rd[15:10] = 6'd0;
    assign trx_rd[16:11] = 6'd0;
  end
  // the memories have their own L1 gates: they are open only in the cycle of a write (15.2)
  logic clk_mem, clk_rxm, l1_mem, l1_rxm;
  i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_mem (.clk_i(clk_p), .en_i(po.cmd_we | po.ttx_we), .cg_dis_i(po.cg_dis), .clk_o(clk_mem), .l1_o(l1_mem));
  i2c_cg_grp #(.CG_MODE(CG_MODE)) u_cg_rxm (.clk_i(clk_i), .en_i(io.crx_we | io.trx_we), .cg_dis_i(io.cg_dis), .clk_o(clk_rxm), .l1_o(l1_rxm));
  i2c_fifo_mem #(.DEPTH(FIFO_DEPTH), .WIDTH(17 + EB), .CG_MODE(CG_MODE)) u_cmd_mem (.wclk(clk_mem), .l1_mem, .cg_dis(po.cg_dis),
    .we(po.cmd_we), .waddr(po.cmd_wb[4:0]), .wdata(po.cmd_wd[16+EB:0]), .raddr(io.cmd_rb[4:0]), .rdata(cmd_rd[16+EB:0]));
  i2c_fifo_mem #(.DEPTH(TFIFO_DEPTH), .WIDTH(10 + EB), .CG_MODE(CG_MODE)) u_ttx_mem (.wclk(clk_mem), .l1_mem, .cg_dis(po.cg_dis),
    .we(po.ttx_we), .waddr(po.ttx_wb[4:0]), .wdata(po.ttx_wd[9+EB:0]), .raddr(io.ttx_rb[4:0]), .rdata(ttx_rd[9+EB:0]));
  i2c_fifo_mem #(.DEPTH(FIFO_DEPTH), .WIDTH(10 + EB), .CG_MODE(CG_MODE)) u_crx_mem (.wclk(clk_rxm), .l1_mem(l1_rxm), .cg_dis(io.cg_dis),
    .we(io.crx_we), .waddr(io.crx_wb[4:0]), .wdata(io.crx_wd[9+EB:0]), .raddr(po.crx_rb[4:0]), .rdata(crx_rd[9+EB:0]));
  i2c_fifo_mem #(.DEPTH(TFIFO_DEPTH), .WIDTH(11 + EB), .CG_MODE(CG_MODE)) u_trx_mem (.wclk(clk_rxm), .l1_mem(l1_rxm), .cg_dis(io.cg_dis),
    .we(io.trx_we), .waddr(io.trx_wb[4:0]), .wdata(io.trx_wd[10+EB:0]), .raddr(po.trx_rb[4:0]), .rdata(trx_rd[10+EB:0]));
  // end-of-frame marks: flops outside the memories, so that a memory can be a library cell
  i2c_fifo_mark #(.DEPTH(FIFO_DEPTH), .CG_MODE(CG_MODE)) u_crx_mark (.wclk(clk_rxm), .wrst_n(rst_i_n), .l1_mem(l1_rxm), .cg_dis(io.cg_dis),
    .we(io.crx_we), .waddr(io.crx_wb[4:0]), .wmark(io.crx_mark), .marks(crx_marks));
  i2c_fifo_mark #(.DEPTH(TFIFO_DEPTH), .CG_MODE(CG_MODE)) u_trx_mark (.wclk(clk_rxm), .wrst_n(rst_i_n), .l1_mem(l1_rxm), .cg_dis(io.cg_dis),
    .we(io.trx_we), .waddr(io.trx_wb[4:0]), .wmark(io.trx_mark), .marks(trx_marks));
  assign ii.cmd_rd = cmd_rd;
  assign ii.ttx_rd = ttx_rd;

  // ==========================================================================
  // Ports
  // ==========================================================================
  logic pad_ok;                                            // 0 in the safe state and in loopback
  logic [1:0] dma_pe;
  assign pi.psel    = PSEL;
  assign pi.penable = PENABLE;
  assign pi.pwrite  = PWRITE;
  assign pi.paddr   = PADDR[11:0];
  assign pi.pwdata  = PWDATA;
  assign pi.pstrb   = PSTRB;
  assign pi.dma_ack      = {dma1_ack_i, dma_ack_i} & ~dma_pe;
  assign pi.dma_end_req  = {dma1_end_req_i, dma_end_req_i} & ~dma_pe;
  assign pi.dma_ack_type = {dma1_ack_type_i, dma_ack_type_i};
  assign {PRDATA, PREADY, PSLVERR} = {po.prdata, po.pready, po.pslverr};
  assign {irq_err_o, irq_tgt_o, irq_ctrl_o, irq_o} = po.irq;
  assign {dma1_req_o, dma_req_o}           = po.dma_req;
  assign {dma1_end_ack_o, dma_end_ack_o}   = po.dma_end_ack;
  assign {dma1_req_type_o, dma_req_type_o} = po.dma_req_type;
  assign status_intr_stat_o = po.intr_stat;
  assign {status_dma1_sel_o, status_dma_sel_o, status_tgt_hold_o, status_tgt_active_o, status_ctrl_hold_o, status_ctrl_wait_o,
          status_ctrl_active_o, status_bus_busy_o} = po.status;
  // the last gate in front of the pads: one cell per output, not to be merged (16)
  (* dont_touch = "true" *) logic [4:0] pad_oe;
  assign pad_oe = {io.scl_oe, io.sda_oe, io.cs_en, io.pp_en, io.alert_oe} & {5{pad_ok}};
  assign {scl_oe_o, sda_oe_o, scl_cs_en_o, ufm_pp_en_o, smbalert_oe_o} = pad_oe;
  assign hs_mode_o = io.hs_mode;
  assign wakeup_o  = io.wakeup;

  // ==========================================================================
  // Functional safety (20)
  // ==========================================================================
  if (!SF) begin : g_no_sf
    assign pad_ok = 1'b1;
    assign dma_pe = 2'b00;
    assign pi.apb_pe = 1'b0;
    assign {pi.fstat, pi.ffi, pi.ce_cnt, pi.sf_stat, pi.sf_test, pi.inj_go} = '0;
    assign {pi.inj_cfg, pi.inj_cfg_ix, pi.inj_ecc, pi.inj_ue, pi.inj_bit, pi.inj_ptr, pi.inj_pay, pi.inj_rail, pi.inj_fsm, pi.inj_bg} = '0;
    assign {ii.safe, ii.flt, ii.flt_info, ii.inj_ecc, ii.inj_ue, ii.inj_bit, ii.inj_ptr, ii.inj_pay, ii.inj_fsm, ii.inj_cfgi} = '0;
    assign {PRDATACHK, PREADYCHK, PSLVERRCHK} = '0;
    assign {sf_fault_p_o, sf_fault_i_o, sf_safe_o, sf_ce_o, sf_irq_o, irq_chk_o, dma_chk_o, dma1_chk_o} = '0;
  end else begin : g_sf
    logic wr_inj, wr_fstat, wr_cecnt, wr_test, wr_stat;
    logic [9:0]  wa;
    logic [31:0] wd, cd;
    logic [3:0]  cidx;
    assign wa       = PADDR[11:2];
    assign wd       = PWDATA & strb_mask(PSTRB);
    assign cidx     = ph.cfg_pay[39:36];
    assign cd       = ph.cfg_pay[31:0] & strb_mask(ph.cfg_pay[35:32]);
    assign wr_fstat = po.apb_wr & (wa == 10'h043);
    assign wr_cecnt = po.apb_wr & (wa == 10'h048);
    assign wr_inj   = po.apb_wr & (wa == 10'h04D);
    assign wr_test  = po.apb_wr & (wa == 10'h04E);
    assign wr_stat  = po.apb_wr & (wa == 10'h04F);

    // ---- APB check, check bits of the outputs ----
    logic       inj_apb;
    logic [7:0] apb_ix;
    i2c_sf_apbchk u_sf_apb (.en(po.apbchk_en), .psel(PSEL), .penable(PENABLE), .pwrite(PWRITE), .paddr(PADDR[11:0]), .pwdata(PWDATA),
      .pstrb(PSTRB), .pprot(PPROT), .pselchk(PSELCHK), .penablechk(PENABLECHK), .pctrlchk(PCTRLCHK), .paddrchk(PADDRCHK),
      .pwdatachk(PWDATACHK), .pstrbchk(PSTRBCHK), .inj(inj_apb), .apb_pe(pi.apb_pe), .info(apb_ix));
    assign PRDATACHK  = odd4(po.prdata);
    assign PREADYCHK  = ~po.pready;
    assign PSLVERRCHK = ~po.pslverr;
    logic [3:0] r_irq_chk;
    logic [1:0] r_dma_chk, inj_dma;
    logic       sf_irq_chk;
    always_ff @(posedge clk_p or negedge rst_p_n)
      if (!rst_p_n)                                         {r_irq_chk, r_dma_chk} <= '1;
      else if ({~po.irq_n, po.dma_par_n} != {r_irq_chk, r_dma_chk}) {r_irq_chk, r_dma_chk} <= {~po.irq_n, po.dma_par_n};
    assign irq_chk_o = {sf_irq_chk, r_irq_chk};
    assign {dma1_chk_o, dma_chk_o} = r_dma_chk;
    assign dma_pe[0] = po.dmachk_en & (DMA_CH >= 1) & (~^{dma_ack_i,  dma_ack_type_i,  dma_end_req_i,  dma_chk_i}  ^ inj_dma[0]);
    assign dma_pe[1] = po.dmachk_en & (DMA_CH >= 2) & (~^{dma1_ack_i, dma1_ack_type_i, dma1_end_req_i, dma1_chk_i} ^ inj_dma[1]);

    // ---- key and slow levels to and from clk_i ----
    logic safe, safe_s, fo_i_s, pend_i_s, busy_i_s, done_i_s, ok_i_s, busy_i, done_i, ok_i, busy_p, done_p, ok_p, pend_i;
    logic [1:0] fault_i;
    if (ASYNC_CLK) begin : g_lv
      logic [5:0] d, q;
      assign d = {safe, fault_i[1], pend_i, busy_i, done_i, ok_i};
      for (genvar n = 0; n < 6; n++) begin : g_b
        i2c_sync2 #(.STAGES(SYNC_STAGES)) u_sync (.clk(clk_p), .rst_n(rst_p_n), .d(d[n]), .q(q[n]));
      end
      assign {safe_s, fo_i_s, pend_i_s, busy_i_s, done_i_s, ok_i_s} = q;
    end else begin : g_lv_dir
      assign {safe_s, fo_i_s, pend_i_s, busy_i_s, done_i_s, ok_i_s} = {safe, fault_i[1], pend_i, 1'b0, 1'b1, 1'b1};
    end

    // ---- fault injection, clk_p ----
    logic       pend_p, sec_p, used_p, ex_p, ex_i_p, r_iwait, r_cb_d;
    logic [4:0] id_p, wid, id_i, cid;
    logic [7:0] arg_p, warg, arg_i, carg;
    // ID and ARG that exist, by owner of the injection point: {clk_i, clk_p}
    function automatic logic [1:0] f_exists(input logic [4:0] id, input logic [7:0] arg, input logic [79:0] pm);
      logic [4:0] bw;                                      // stored width of the selected FIFO
      logic       wr_side, own_p;
      bw    = (arg[1:0] == 2'd0) ? 5'd23 : (arg[1:0] == 2'd3) ? 5'd17 : 5'd16;
      own_p = ~arg[0];                                     // CMD (0) and TTX (2) are written in clk_p
      f_exists = 2'b00;
      case (int'(id))
        F_APB_PE:    f_exists[0] = 1'b1;
        F_CFG_PE:    f_exists[0] = (arg < 8'd80) && pm[arg[6:0]];
        F_CFGI_PE:   f_exists[1] = (arg < 8'd16) && (SMBUS_EN || arg != 8'(X_SMBALERT));
        F_FIFO_UE:   if (arg[7]) begin
                       if (arg[6:3] == 4'd0) begin wr_side = own_p ^ arg[2]; f_exists = {~wr_side, wr_side}; end
                     end else if ({1'b0, arg[6:2]} + 6'd1 < {1'b0, bw}) f_exists = {~own_p, own_p};
        F_FIFO_CE:   if (!arg[7] && arg[6:2] < bw) f_exists = {~own_p, own_p};
        F_CDC_ERR:   if (ASYNC_CLK && arg < 8'd6) f_exists = (arg == 8'd1) ? 2'b10 : 2'b01;
        F_FSM_PE:    if (arg inside {[8'd12:8'd13]}) f_exists[0] = (DMA_CH >= 1);
                     else if (arg inside {[8'd14:8'd15]}) f_exists[0] = (DMA_CH >= 2);
                     else f_exists[1] = (arg == 8'd31) || (arg <= (ASYNC_CLK ? 8'd20 : 8'd19) && (SMBUS_EN || !(arg inside {8'd11, 8'd19})));
        F_BUS_DAT:   f_exists[1] = (arg[7:5] == 3'd0) && (SMBUS_EN || arg[4:3] != 2'd3);
        F_BUS_DRV:   f_exists[1] = (arg < 8'd2);
        F_PAD_SCL, F_PAD_SDA, F_WDG_TO: f_exists[1] = 1'b1;
        F_CLK_LOST:  f_exists[0] = ASYNC_CLK;
        F_CLK_RATIO: f_exists[1] = ASYNC_CLK && (arg < 8'd2);
        F_DMA_PE:    f_exists[0] = (int'(arg) < DMA_CH);
        F_LS_P:      f_exists[0] = LS;
        F_LS_I:      f_exists[1] = LS && ASYNC_CLK;
        F_LS_CMP:    if (LS) begin f_exists[0] = (arg == 8'd0); f_exists[1] = ASYNC_CLK && (arg == 8'd1); end
        F_RST_ERR:   if (ASYNC_CLK) begin f_exists[0] = (arg == 8'd0); f_exists[1] = (arg == 8'd1); end
        default: ;
      endcase
    endfunction
    assign wid  = PSTRB[0] ? PWDATA[4:0]  : po.inj_id;
    assign warg = PSTRB[1] ? PWDATA[15:8] : po.inj_arg;
    assign {ex_i_p, ex_p} = f_exists(wid, warg, par_map);
    i2c_sf_inj u_sf_inj_p (.clk(clk_p), .rst_n(rst_p_n), .go(wr_inj & wd[31]), .exists(ex_p), .key_open(px.key_open), .used(used_p),
      .wid, .warg, .pend(pend_p), .second(sec_p), .id(id_p), .arg(arg_p));
    // GO of an injection in clk_i reads 1 from the write until clk_i has used it
    logic iwait_nxt;
    assign iwait_nxt = (wr_inj & wd[31]) ? (ASYNC_CLK & ex_i_p) : (r_iwait & px.key_open & (po.cfg_busy | r_cb_d));
    always_ff @(posedge clk_p or negedge rst_p_n)
      if (!rst_p_n)                                         {r_iwait, r_cb_d} <= 2'b00;
      else if ({iwait_nxt, po.cfg_busy} != {r_iwait, r_cb_d}) {r_iwait, r_cb_d} <= {iwait_nxt, po.cfg_busy};
    assign pi.inj_go = pend_p | r_iwait | pend_i_s;
    logic f_cmp_p, f_ls_p, f_ls_oe_p, inj_ls_p, inj_lc_p, inj_rst_p;
    logic [7:0] f_cmp_p_ix, f_ls_p_ix;
    always_comb begin
      inj_apb = 1'b0; inj_dma = 2'b00; inj_ls_p = 1'b0; inj_lc_p = 1'b0; inj_rst_p = 1'b0; used_p = 1'b0;
      pi.inj_cfg = 1'b0; pi.inj_cfg_ix = arg_p[6:0]; pi.inj_ecc = 2'b00; pi.inj_ue = (id_p == 5'(F_FIFO_UE)); pi.inj_bit = arg_p[6:2];
      pi.inj_ptr = 4'd0; pi.inj_pay = 1'b0; pi.inj_rail = 4'd0; pi.inj_fsm = 4'd0; pi.inj_bg = 1'b0;
      if (pend_p) case (int'(id_p))
        F_APB_PE:   begin inj_apb = PSEL & (wa != 10'h04D); used_p = inj_apb & po.apbchk_en & PENABLE & po.pready; end
        F_CFG_PE:   begin pi.inj_cfg = 1'b1; used_p = 1'b1; end
        F_FIFO_UE, F_FIFO_CE:
          if (arg_p[7]) begin
            case (arg_p[1:0])
              2'd0:    pi.inj_ptr[0] = 1'b1;
              2'd1:    pi.inj_ptr[2] = 1'b1;
              2'd2:    pi.inj_ptr[1] = 1'b1;
              default: pi.inj_ptr[3] = 1'b1;
            endcase
            used_p = 1'b1;
          end else begin
            pi.inj_ecc = arg_p[1] ? 2'b10 : 2'b01;
            used_p = arg_p[1] ? po.ttx_we : po.cmd_we;
          end
        F_CDC_ERR:  if (arg_p == 8'd0) begin pi.inj_pay = 1'b1; used_p = po.cfg_acc; end
                    else begin pi.inj_rail[2'(arg_p - 8'd2)] = 1'b1; used_p = sec_p; end
        F_FSM_PE:   begin pi.inj_fsm[arg_p[1:0]] = 1'b1; used_p = 1'b1; end
        F_CLK_LOST: begin pi.inj_bg = 1'b1; used_p = po.f_lost; end
        F_DMA_PE:   if (arg_p[0]) begin inj_dma[1] = dma1_ack_i | dma1_end_req_i; used_p = dma_pe[1]; end
                    else          begin inj_dma[0] = dma_ack_i  | dma_end_req_i;  used_p = dma_pe[0]; end
        F_LS_P:     begin inj_ls_p = 1'b1; used_p = 1'b1; end
        F_LS_CMP:   begin inj_lc_p = 1'b1; used_p = 1'b1; end
        F_RST_ERR:  begin inj_rst_p = 1'b1; used_p = 1'b1; end
        default:    used_p = 1'b1;
      endcase
    end

    // ---- fault injection, clk_i ----
    logic sec_i, used_i, go_i, ex_i, r_id_we, inj_ls_i, inj_lc_i, inj_rst_i, inj_safe, inj_wdg, ratio_used;
    logic [4:0] r_wid;
    logic [7:0] r_warg;
    logic [3:0] inj_dat, dat_used;
    logic [1:0] inj_drv, inj_pad, inj_ratio;
    assign r_id_we = io.cfg_ap & (cidx == X_SFINJ);
    assign cid     = ph.cfg_pay[32] ? ph.cfg_pay[4:0]  : r_wid;
    assign carg    = ph.cfg_pay[33] ? ph.cfg_pay[15:8] : r_warg;
    always_ff @(posedge clk_i or negedge rst_i_n)
      if (!rst_i_n)     begin r_wid <= '0; r_warg <= '0; end
      else if (r_id_we) begin r_wid <= cid; r_warg <= carg; end
    logic ex_i_unused;
    assign {ex_i, ex_i_unused} = f_exists(cid, carg, par_map);
    assign go_i = r_id_we & cd[31];
    i2c_sf_inj u_sf_inj_i (.clk(clk_i), .rst_n(rst_i_n), .go(go_i), .exists(ex_i), .key_open(px_s.key_open), .used(used_i),
      .wid(cid), .warg(carg), .pend(pend_i), .second(sec_i), .id(id_i), .arg(arg_i));
    logic f_dat, f_drv, f_scl, f_sda, f_wdg, f_ratio, f_ratio_max, f_rst_p, f_rst_i, f_pair;
    logic [7:0] f_dat_ix, f_drv_ix;
    always_comb begin
      used_i = 1'b0; inj_ls_i = 1'b0; inj_lc_i = 1'b0; inj_rst_i = 1'b0; inj_safe = 1'b0; inj_wdg = 1'b0;
      inj_dat = 4'd0; inj_drv = 2'd0; inj_pad = 2'd0; inj_ratio = 2'd0;
      ii.inj_ecc = 2'b00; ii.inj_ue = (id_i == 5'(F_FIFO_UE)); ii.inj_bit = arg_i[6:2]; ii.inj_ptr = 4'd0; ii.inj_pay = 1'b0;
      ii.inj_fsm = '0; ii.inj_cfgi = '0;
      if (pend_i) case (int'(id_i))
        F_CFGI_PE:  begin ii.inj_cfgi[arg_i[3:0]] = 1'b1; used_i = 1'b1; end
        F_FIFO_UE, F_FIFO_CE:
          if (arg_i[7]) begin
            case (arg_i[1:0])
              2'd0:    ii.inj_ptr[0] = 1'b1;
              2'd1:    ii.inj_ptr[2] = 1'b1;
              2'd2:    ii.inj_ptr[1] = 1'b1;
              default: ii.inj_ptr[3] = 1'b1;
            endcase
            used_i = 1'b1;
          end else begin
            ii.inj_ecc = arg_i[1] ? 2'b10 : 2'b01;
            used_i = arg_i[1] ? io.trx_we : io.crx_we;
          end
        F_CDC_ERR:  begin ii.inj_pay = 1'b1; used_i = io.launch; end
        F_FSM_PE:   if (arg_i == 8'd31) begin inj_safe = 1'b1; used_i = sec_i; end
                    else begin ii.inj_fsm[arg_i[4:0]] = 1'b1; used_i = 1'b1; end
        F_BUS_DAT:  begin inj_dat[arg_i[4:3]] = 1'b1; used_i = dat_used[arg_i[4:3]]; end
        F_BUS_DRV:  begin inj_drv[arg_i[0]] = 1'b1; used_i = f_drv; end
        F_PAD_SCL:  begin inj_pad[0] = 1'b1; used_i = f_scl; end
        F_PAD_SDA:  begin inj_pad[1] = 1'b1; used_i = f_sda; end
        F_WDG_TO:   begin inj_wdg = 1'b1; used_i = f_wdg; end
        F_CLK_RATIO: begin inj_ratio[arg_i[0]] = 1'b1; used_i = ratio_used; end
        F_LS_I:     begin inj_ls_i = 1'b1; used_i = 1'b1; end
        F_LS_CMP:   begin inj_lc_i = 1'b1; used_i = 1'b1; end
        F_RST_ERR:  begin inj_rst_i = 1'b1; used_i = 1'b1; end
        default:    used_i = 1'b1;
      endcase
    end

    // ---- bus checker, clocks and resets ----
    i2c_sf_buschk #(.SMBUS_EN(SMBUS_EN)) u_sf_bus (.clk(clk_i), .rst_n(rst_i_n), .b(io.bc), .bus_en(io.bus_en), .pad_en(io.pad_en), .wdg_en(io.wdg_en),
      .zone_pec(io.zone_pec), .tim_fs(x1.tim_fs), .tim_hs(x1.tim_hs), .wdg_val(x1.sf_wdg), .pad_lim(x1.sf_pad), .inj_dat, .inj_bit(arg_i[2:0]),
      .inj_drv, .inj_pad, .inj_wdg, .inj_dat_used(dat_used), .f_dat, .f_drv, .f_scl, .f_sda, .f_wdg, .f_dat_ix, .f_drv_ix);
    if (ASYNC_CLK) begin : g_clkchk
      i2c_sf_clkchk #(.SYNC_STAGES(SYNC_STAGES)) u_sf_clk (.clk_p, .rst_p_n, .clk_i, .rst_i_n, .win_en(po.clk_en & po.cfg_en), .win(po.win),
        .ck_run(io.clk_en & io.bc.cfg_en), .lim(x1.sf_clklim), .inj_ratio, .inj_ratio_used(ratio_used), .inj_rst_p, .inj_rst_i,
        .f_ratio, .f_ratio_max, .f_rst_p, .f_rst_i);
    end else begin : g_no_clkchk
      assign {ratio_used, f_ratio, f_ratio_max, f_rst_p, f_rst_i} = '0;
    end

    // ---- fault collection ----
    logic [13:0] flt_i, r_flt;
    logic [7:0]  flt_i_ix, r_flt_ix, flt_p_ix;
    logic [25:0] flt_p, flt_p_own, flt_p_ev;
    logic        f_ls_i, f_ls_oe_i, f_cmp_i, pad_en, test_p, test_i;
    logic [7:0]  f_ls_i_ix, f_cmp_i_ix;
    logic        flt_dma;
    assign flt_dma = |dma_pe;
    always_comb begin
      flt_i = '0;
      flt_i[FI_CFGI]    = io.f_cfgi;
      flt_i[FI_FIFO_UE] = io.f_ue;
      flt_i[FI_CDC]     = io.f_cdc;
      flt_i[FI_FSM]     = io.f_fsm | f_pair;
      flt_i[FI_BUS_DAT] = f_dat;
      flt_i[FI_BUS_DRV] = f_drv;
      flt_i[FI_PAD_SCL] = f_scl;
      flt_i[FI_PAD_SDA] = f_sda;
      flt_i[FI_WDG]     = f_wdg;
      flt_i[FI_RATIO]   = f_ratio;
      flt_i[FI_LS]      = f_ls_i;
      flt_i[FI_LSCMP]   = f_cmp_i;
      flt_i[FI_RST]     = f_rst_i;
      flt_i[FI_CE]      = io.f_ce;
    end
    // INFO of the fault with the lowest number
    logic [13:0] flt_i_1;
    assign flt_i_1  = flt_i & (~flt_i + 14'd1);
    assign flt_i_ix = ({8{flt_i_1[FI_CFGI]}}    & io.f_cfgi_ix) | ({8{flt_i_1[FI_FIFO_UE]}} & io.f_ue_ix)
                    | ({8{flt_i_1[FI_CDC]}}     & io.f_cdc_ix)  | ({8{flt_i_1[FI_FSM]}}     & (io.f_fsm ? io.f_fsm_ix : 8'd31))
                    | ({8{flt_i_1[FI_BUS_DAT]}} & f_dat_ix)     | ({8{flt_i_1[FI_BUS_DRV]}} & f_drv_ix)
                    | ({8{flt_i_1[FI_RATIO]}}   & {7'd0, f_ratio_max}) | ({8{flt_i_1[FI_LS]}} & f_ls_i_ix)
                    | ({8{flt_i_1[FI_LSCMP]}}   & f_cmp_i_ix)   | {7'd0, flt_i_1[FI_RST]}   | ({8{flt_i_1[FI_CE]}}  & io.f_ce_ix);
    always_comb begin
      flt_p_own = '0;
      flt_p_own[F_APB_PE]   = pi.apb_pe;
      flt_p_own[F_CFG_PE]   = po.f_cfg;
      flt_p_own[F_FIFO_UE]  = po.f_ue;
      flt_p_own[F_CDC_ERR]  = po.f_cdc;
      flt_p_own[F_FSM_PE]   = po.f_fsm;
      flt_p_own[F_CLK_LOST] = po.f_lost;
      flt_p_own[F_DMA_PE]   = flt_dma;
      flt_p_own[F_LS_P]     = f_ls_p;
      flt_p_own[F_LS_CMP]   = f_cmp_p;
      flt_p_own[F_RST_ERR]  = f_rst_p;
      flt_p_own[F_LOCK_ERR] = po.f_lock;
      flt_p_own[F_FIFO_CE]  = po.f_ce;
      flt_p_ev = '0;
      flt_p_ev[F_CFGI_PE] = po.ev_flt[FI_CFGI];       flt_p_ev[F_FIFO_UE] = po.ev_flt[FI_FIFO_UE];
      flt_p_ev[F_CDC_ERR] = po.ev_flt[FI_CDC];        flt_p_ev[F_FSM_PE]  = po.ev_flt[FI_FSM];
      flt_p_ev[F_BUS_DAT] = po.ev_flt[FI_BUS_DAT];    flt_p_ev[F_BUS_DRV] = po.ev_flt[FI_BUS_DRV];
      flt_p_ev[F_PAD_SCL] = po.ev_flt[FI_PAD_SCL];    flt_p_ev[F_PAD_SDA] = po.ev_flt[FI_PAD_SDA];
      flt_p_ev[F_WDG_TO]  = po.ev_flt[FI_WDG];        flt_p_ev[F_CLK_RATIO] = po.ev_flt[FI_RATIO];
      flt_p_ev[F_LS_I]    = po.ev_flt[FI_LS];         flt_p_ev[F_LS_CMP]  = po.ev_flt[FI_LSCMP];
      flt_p_ev[F_RST_ERR] = po.ev_flt[FI_RST];        flt_p_ev[F_FIFO_CE] = po.ev_flt[FI_CE];
    end
    logic [25:0] flt_p_1, own_1;
    assign flt_p    = flt_p_own | flt_p_ev;
    assign flt_p_1  = flt_p & (~flt_p + 26'd1);
    assign own_1    = flt_p_1 & flt_p_own;
    assign flt_p_ix = ({8{own_1[F_APB_PE]}}  & apb_ix)        | ({8{own_1[F_CFG_PE]}}  & po.f_cfg_ix) | ({8{own_1[F_FIFO_UE]}} & po.f_ue_ix)
                    | ({8{own_1[F_CDC_ERR]}} & po.f_cdc_ix)   | ({8{own_1[F_FSM_PE]}}  & po.f_fsm_ix) | ({8{own_1[F_LS_P]}}    & f_ls_p_ix)
                    | ({8{own_1[F_LS_CMP]}}  & f_cmp_p_ix)    | ({8{own_1[F_FIFO_CE]}} & po.f_ce_ix)
                    | ({8{|(flt_p_1 & ~flt_p_own)}} & po.ev_info);
    i2c_sf_fcu #(.ASYNC(ASYNC_CLK), .SYNC_STAGES(SYNC_STAGES), .LS(LS)) u_sf_fcu (.clk_p, .rst_p_n, .clk_i, .rst_i_n, .fen(x1.sf_fen), .sen(x1.sf_sen),
      .ien(po.ien), .flt_i, .flt_i_ix, .ls_oe(ASYNC_CLK ? f_ls_oe_i : f_ls_oe_p), .clr_safe(io.cfg_ap & (cidx == X_SFSTAT) & cd[0]),
      .clr_fo_i(io.cfg_ap & (cidx == X_SFSTAT) & cd[2]), .cfg_en_i(io.bc.cfg_en), .inj_safe, .f_safe_pair(f_pair), .r_flt, .r_flt_ix,
      .safe, .pad_en, .fault_i, .flt_p, .flt_p_ix, .ce_add({1'b0, po.f_ce} + {1'b0, po.ev_flt[FI_CE]}), .ce_clr(wr_cecnt & wd[16]),
      .ce_thr(po.ce_thr), .w1c(wr_fstat ? wd : 32'd0), .clr_rstf(wr_stat & wd[3]), .safe_s, .fo_i_s, .fstat(pi.fstat), .ffi(pi.ffi),
      .ce_cnt(pi.ce_cnt), .stat(pi.sf_stat), .fault_p(sf_fault_p_o), .ce_o(sf_ce_o), .irq(sf_irq_o), .irq_chk(sf_irq_chk));
    assign ii.safe      = safe;
    assign ii.flt       = r_flt;
    assign ii.flt_info  = r_flt_ix;
    assign sf_fault_i_o = fault_i;
    assign sf_safe_o    = safe;
    assign pad_ok       = pad_en & ~lpbk;
    assign test_p       = wr_test & wd[0];
    assign test_i       = io.cfg_ap & (cidx == X_SFTEST) & cd[0];

    // ==== lockstep (20.9) ====
    if (LS) begin : g_ls
      cp_in_t    pi2;
      ci_in_t    ii2;
      cp_out_t   po2;
      ci_out_t   io2;
      p2i_t      px2, px2_s;
      i2p_t      ix2, ix2_s;
      p2i_hold_t ph2, ph2_i;
      i2p_hold_t ih2, ih2_p;
      cfg_x1_t   x1_2;
      logic [15:0] crx_rd2;
      logic [16:0] trx_rd2;
      logic [31:0] crx_mk2, trx_mk2;
      logic [79:0] par_map2;
      // the second copies leave reset two cycles later as well: status_intr_stat_o goes from its reset value 0 to
      // 0x201 without any input, so two copies that start together would differ for two cycles
      logic [1:0] r_rstd_p, r_rstd_i;
      logic       rst_p2_n, rst_i2_n;
      always_ff @(posedge clk_p or negedge rst_p_n) if (!rst_p_n) r_rstd_p <= 2'b00; else r_rstd_p <= {r_rstd_p[0], 1'b1};
      always_ff @(posedge clk_i or negedge rst_i_n) if (!rst_i_n) r_rstd_i <= 2'b00; else r_rstd_i <= {r_rstd_i[0], 1'b1};
      assign rst_p2_n = r_rstd_p[1];
      assign rst_i2_n = r_rstd_i[1];
      // inputs of the second copies: two cycles late, taken after the synchronizers
      i2c_dly #(.W($bits(cp_in_t))) u_d_pi (.clk(clk_p), .rst_n(rst_p_n), .d(pi), .q(pi2));
      i2c_dly #(.W(97)) u_d_rd (.clk(clk_p), .rst_n(rst_p_n), .d({crx_rd, trx_rd, crx_marks, trx_marks}), .q({crx_rd2, trx_rd2, crx_mk2, trx_mk2}));
      i2c_dly #(.W($bits(ci_in_t)), .RST(CI_IN_RST)) u_d_ii (.clk(clk_i), .rst_n(rst_i_n), .d(ii), .q(ii2));
      if (ASYNC_CLK) begin : g_x
        i2c_dly #(.W($bits(p2i_t)), .RST(P2I_RST)) u_d_px (.clk(clk_i), .rst_n(rst_i_n), .d(px_s), .q(px2_s));
        i2c_dly #(.W($bits(i2p_t)), .RST(I2P_RST)) u_d_ix (.clk(clk_p), .rst_n(rst_p_n), .d(ix_s), .q(ix2_s));
        logic ev_ack2;                                     // used in one cycle only, in which it is stable (14.5)
        i2c_dly #(.W(1)) u_d_ak (.clk(clk_i), .rst_n(rst_i_n), .d(ph.ev_ack), .q(ev_ack2));
        always_comb begin
          ph2_i        = ph;                               // held stable by the handshake
          ph2_i.ev_ack = ev_ack2;
        end
        assign ih2_p = ih;
      end else begin : g_nx
        assign px2_s = px2;
        assign ix2_s = ix2;
        assign ph2_i = ph2;
        assign ih2_p = ih2;
      end
      (* dont_touch = "true" *) i2c_core_p #(.FIFO_DEPTH(FIFO_DEPTH), .TFIFO_DEPTH(TFIFO_DEPTH), .DEVID_RST(DEVID_RST), .VERSION(VERSION),
        .UDID_RST(UDID_RST), .SMBUS_EN(SMBUS_EN), .ARP_EN(ARP_EN), .ASYNC(ASYNC_CLK), .DMA_CH(DMA_CH), .SYNC_STAGES(SYNC_STAGES), .CG_MODE(CG_MODE),
        .SAFETY_LVL(SAFETY_LVL)) u_core_p2 (
        .clk(clk_p), .rst_n(rst_p2_n), .i(pi2), .crx_rd(crx_rd2), .trx_rd(trx_rd2), .crx_marks(crx_mk2), .trx_marks(trx_mk2), .s(ix2_s),
        .sh(ih2_p), .o(po2), .x(px2), .xh(ph2), .x1(x1_2), .par_map(par_map2));
      (* dont_touch = "true" *) i2c_core_i #(.FIFO_DEPTH(FIFO_DEPTH), .TFIFO_DEPTH(TFIFO_DEPTH), .DEVID_RST(DEVID_RST), .SMBUS_EN(SMBUS_EN),
        .ARP_EN(ARP_EN), .ASYNC(ASYNC_CLK), .CG_MODE(CG_MODE), .SAFETY_LVL(SAFETY_LVL)) u_core_i2 (
        .clk(clk_i), .rst_n(rst_i2_n), .i(ii2), .s(px2_s), .sh(ph2_i), .x1_i(x1_2), .o(io2), .x(ix2), .xh(ih2));

      logic [7:0][31:0] vp1, vi1, vp2, vi2, vp1_d, vi1_d, vp1_m;
      i2c_sf_lsvec #(.ASYNC(ASYNC_CLK)) u_v1 (.po, .px, .ph, .io, .ix, .ih, .vp(vp1), .vi(vi1));
      i2c_sf_lsvec #(.ASYNC(ASYNC_CLK)) u_v2 (.po(po2), .px(px2), .ph(ph2), .io(io2), .ix(ix2), .ih(ih2), .vp(vp2), .vi(vi2));
      // the reset value of every compared signal is its value in the second copy during reset
      localparam logic [7:0][31:0] VP_RST = f_vp_rst();
      localparam logic [7:0][31:0] VI_RST = f_vi_rst();
      i2c_dly #(.W(256), .RST(VP_RST), .INV(1'b1), .GATED(1'b1)) u_d_vp (.clk(clk_p), .rst_n(rst_p_n), .d(vp1), .q(vp1_d));
      // static configuration: compared directly, except in the two cycles in which only one copy has a new value
      localparam int XW = ($bits(cfg_x1_t) + 7) / 8;
      logic [7:0]      x1_diff;
      logic [8*XW-1:0] x1_x;
      logic [1:0]      r_wr;
      assign x1_x = (8*XW)'(x1 ^ x1_2);
      for (genvar n = 0; n < 8; n++) begin : g_x1
        assign x1_diff[n] = |x1_x[n*XW +: XW];
      end
      always_ff @(posedge clk_p or negedge rst_p_n)
        if (!rst_p_n) r_wr <= 2'b00; else r_wr <= {r_wr[0], po.apb_wr};
      always_comb begin
        vp1_m = vp1_d;
        vp1_m[7][31:24] = (|r_wr) ? 8'h00 : x1_diff;
      end
      i2c_sf_cmp u_cmp_p (.clk(clk_p), .rst_n(rst_p_n), .a(vp1_m), .b(vp2), .inj(inj_ls_p), .inj_cmp(inj_lc_p), .inj_arg(arg_p), .go(test_p),
        .done_clr(wr_test & wd[9]), .f_ls(f_ls_p), .f_ls_oe(f_ls_oe_p), .f_cmp(f_cmp_p), .f_ls_ix(f_ls_p_ix), .f_cmp_ix(f_cmp_p_ix),
        .busy(busy_p), .done(done_p), .ok(ok_p));
      if (ASYNC_CLK) begin : g_cmp_i
        i2c_dly #(.W(256), .RST(VI_RST), .INV(1'b1), .GATED(1'b1)) u_d_vi (.clk(clk_i), .rst_n(rst_i_n), .d(vi1), .q(vi1_d));
        i2c_sf_cmp u_cmp_i (.clk(clk_i), .rst_n(rst_i_n), .a(vi1_d), .b(vi2), .inj(inj_ls_i), .inj_cmp(inj_lc_i), .inj_arg(arg_i), .go(test_i),
          .done_clr(io.cfg_ap & (cidx == X_SFTEST) & cd[9]), .f_ls(f_ls_i), .f_ls_oe(f_ls_oe_i), .f_cmp(f_cmp_i), .f_ls_ix(f_ls_i_ix),
          .f_cmp_ix(f_cmp_i_ix), .busy(busy_i), .done(done_i), .ok(ok_i));
      end else begin : g_no_cmp_i
        assign vi1_d = '0;
        assign {f_ls_i, f_ls_oe_i, f_cmp_i, f_ls_i_ix, f_cmp_i_ix, busy_i, done_i, ok_i} = '0;
      end
      assign pi.sf_test = {ok_p & ok_i_s, done_p & done_i_s, busy_p | busy_i_s};
    end else begin : g_no_ls
      assign {f_ls_p, f_ls_oe_p, f_cmp_p, f_ls_p_ix, f_cmp_p_ix, busy_p, done_p, ok_p} = '0;
      assign {f_ls_i, f_ls_oe_i, f_cmp_i, f_ls_i_ix, f_cmp_i_ix, busy_i, done_i, ok_i} = '0;
      assign pi.sf_test = 3'b000;
    end
  end
endmodule
