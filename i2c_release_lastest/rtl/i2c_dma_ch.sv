//------------------------------------------------------------------------------
// i2c_dma_ch : one DMA channel (9): request handshake, end handshake, and the bits EN, DONE,
//              DENY, END of its CSRs. SEL, PFC, END_EN and BLK are held by i2c_regs.
//------------------------------------------------------------------------------
module i2c_dma_ch
  import apb_i2c_pkg::*;
#(parameter int FIFO_DEPTH = 16, parameter int TFIFO_DEPTH = 16, parameter bit SF = 1'b0,
  parameter int CG_MODE = 1) (
  input  logic        clk, rst_n, swrst, srst_busy,        // clk: cg_dma
  input  logic        l1_dma, cg_dis,                      // enable of the group (CG_MODE = 0), CLKGATE.CG_DIS
  // CSR
  input  logic        wr_ctrl, wr_stat,                    // write of DMAn_CTRL with PSTRB[0]; write of DMAn_STAT
  input  logic [31:0] wdata,                               // masked by PSTRB
  input  logic        cfg_pfc, cfg_end_en,
  input  logic [1:0]  sel,
  input  logic [5:0]  cfg_blk,
  input  logic        other_on,                            // the other channel is enabled or busy
  input  logic [1:0]  other_sel,
  input  logic        cmd_dma_clr,                         // the controller has aborted a transfer
  // FIFO state
  input  logic [5:0]  cmd_lvl, crx_lvl, ttx_lvl, trx_lvl, crx_mpos, trx_mpos,
  input  logic        tgt_hold,
  // DMAC
  output logic        req, end_ack,
  output logic [1:0]  req_type,
  output logic        par_n,
  input  logic        ack, end_req,
  input  logic [1:0]  ack_type,
  // status
  output logic        en, busy, idle, st_done, st_deny, st_end, done,
  input  logic [1:0]  sp_inj,
  output logic [1:0]  sp_err,
  output logic        csr_pe, stat_pe
);
  dma_state_t r_state, state_nxt;
  logic [1:0] r_req_type, req_type_nxt;
  logic [5:0] r_deny_avail, deny_avail_nxt;
  logic       r_end_ack, r_en, en_nxt, r_done, done_nxt, r_deny, deny_nxt, r_end, end_nxt;

  // ---- FIFO multiplexer (3): one AND-OR level, quiet while the channel is off ----
  logic [5:0] depth, avail, lpos, blk;
  logic [3:0] s_fifo;                                      // one-hot: CMD, CRX, TTX, TRX
  logic       pfc, blk_en;
  assign s_fifo = {3'd0, r_en | busy} << sel;
  assign depth  = sel[1] ? 6'(TFIFO_DEPTH) : 6'(FIFO_DEPTH);
  assign pfc    = cfg_pfc & sel[0];
  assign avail  = ({6{s_fifo[0]}} & (6'(FIFO_DEPTH) - cmd_lvl))  | ({6{s_fifo[1]}} & crx_lvl)
                | ({6{s_fifo[2]}} & (6'(TFIFO_DEPTH) - ttx_lvl)) | ({6{s_fifo[3]}} & trx_lvl);
  assign lpos   = ({6{s_fifo[1] & pfc}} & crx_mpos) | ({6{s_fifo[3] & pfc}} & trx_mpos);
  assign blk    = (cfg_blk > depth) ? depth : cfg_blk;
  assign blk_en = (blk != 6'd0);

  // ---- type of the request (9.4): {block, last} ----
  logic       want, marked, at_blk, is_last, is_blk, some, all_but1;
  logic [1:0] want_type;
  assign marked   = (lpos != 6'd0);                        // the end of a message is in the FIFO
  assign at_blk   = blk_en & (lpos == blk);
  assign some     = (avail != 6'd0);
  assign all_but1 = (avail == 6'(TFIFO_DEPTH - 1));
  assign is_last  = marked & ((lpos == 6'd1) | at_blk);
  assign is_blk   = blk_en & (marked ? ((lpos >= blk) & (lpos != 6'd1)) : (avail >= blk));
  assign want_type = {is_blk, is_last};
  // peripheral flow control with blocks: the rest of an unfinished message is fetched only when the target waits for it
  assign want     = marked | is_blk | (some & (~(pfc & blk_en) | (sel[1] & (tgt_hold | all_but1))));

  // ---- handshakes ----
  logic st_idle, st_req, blocked, issue, ack_seen, ack_done, deny, end_ev, clr;
  assign st_idle  = (r_state == D_IDLE);
  assign st_req   = (r_state == D_REQ);
  assign clr      = wr_ctrl & wdata[3];
  assign blocked  = (avail == r_deny_avail);
  assign issue    = st_idle & ~ack & r_en & want & ~blocked & ~srst_busy;
  assign ack_seen = st_req & ack;
  assign deny     = ack_seen & (ack_type == AK_DENY);
  assign ack_done = ack_seen & ~deny & (r_req_type[0] | (ack_type == AK_LAST));
  assign end_ev   = end_req & ~r_end_ack;
  assign done     = ack_done | (end_ev & cfg_end_en & r_en);
  always_comb
    unique case (r_state)
      D_IDLE:  state_nxt = ack ? D_ACK : issue ? D_REQ : D_IDLE;
      D_REQ:   state_nxt = (ack | clr) ? D_ACK : D_REQ;
      D_ACK:   state_nxt = ack ? D_ACK : D_IDLE;
      default: state_nxt = D_IDLE;
    endcase
  assign req_type_nxt = issue ? want_type : r_req_type;

  // ---- CSR bits ----
  logic [1:0] sel_nxt;
  logic       en_off, en_on;
  assign sel_nxt  = (~r_en & ~busy) ? wdata[5:4] : sel;
  assign en_off   = swrst | done | (cmd_dma_clr & (sel == 2'd0)) | (wr_ctrl & ~wdata[0]);
  assign en_on    = wr_ctrl & ~(other_on & (sel_nxt == other_sel));
  assign en_nxt   = ~en_off & (en_on | r_en);
  assign done_nxt = ~swrst & (done   | (r_done & ~(wr_stat & wdata[8])));
  assign deny_nxt = ~swrst & (deny   | (r_deny & ~(wr_stat & wdata[16])));
  assign end_nxt  = ~swrst & (end_ev | (r_end  & ~(wr_stat & wdata[24])));

  // ---- units ----
  logic st_en, av_en, fl_en, ck_st, ck_av, ck_fl;
  assign st_en = ({state_nxt, req_type_nxt} != {r_state, r_req_type});
  assign deny_avail_nxt = avail & {6{deny}};
  assign av_en = ack_seen | (st_idle & (~r_en | ~blocked) & (r_deny_avail != 6'd0));
  assign fl_en = ({en_nxt, done_nxt, deny_nxt, end_nxt, end_req} != {r_en, r_done, r_deny, r_end, r_end_ack});
  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(3)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i({st_en, av_en, fl_en}), .clk_o({ck_st, ck_av, ck_fl}));

  always_ff @(posedge ck_st or negedge rst_n)
    if (!rst_n)       {r_state, r_req_type} <= {D_IDLE, RQ_SINGLE};
    else if (l1_dma)
      if (st_en)      {r_state, r_req_type} <= {state_nxt, req_type_nxt};

  always_ff @(posedge ck_av or negedge rst_n)
    if (!rst_n)       r_deny_avail <= '0;
    else if (l1_dma)
      if (av_en)      r_deny_avail <= deny_avail_nxt;

  always_ff @(posedge ck_fl or negedge rst_n)
    if (!rst_n)       {r_en, r_done, r_deny, r_end, r_end_ack} <= '0;
    else if (l1_dma)
      if (fl_en)      {r_en, r_done, r_deny, r_end, r_end_ack} <= {en_nxt, done_nxt, deny_nxt, end_nxt, end_req};

`ifdef CG_CHECK
  a_cg_p: assert property (@(posedge clk) disable iff (!rst_n) (st_en | av_en | fl_en) |-> l1_dma);
`endif

  assign req      = r_state[0];
  assign req_type = r_req_type;
  assign end_ack  = r_end_ack;
  assign par_n    = ~^{state_nxt[0], req_type_nxt, end_req};
  assign en       = r_en;
  assign busy     = ~st_idle;
  assign idle     = st_idle & ~end_req & ~r_end_ack;
  assign {st_done, st_deny, st_end} = {r_done, r_deny, r_end};

  if (SF) begin : g_sp
    logic [3:0] r_sp;                                      // {status, enable: odd; end + deny, state: even}
    logic       sp_en, ck_sp;
    assign sp_en = st_en | av_en | fl_en;
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_sp (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(sp_en), .clk_o(ck_sp));
    always_ff @(posedge ck_sp or negedge rst_n)
      if (!rst_n)     r_sp <= 4'b1100;
      else if (l1_dma)
        if (sp_en)    r_sp <= {~^{done_nxt, deny_nxt, end_nxt}, ~en_nxt, ^{end_req, av_en ? deny_avail_nxt : r_deny_avail}, ^{state_nxt, req_type_nxt}};
    assign sp_err  = {^{r_end_ack, r_deny_avail}, ^{r_state, r_req_type}} ^ r_sp[1:0] ^ sp_inj;
    assign csr_pe  = ~^{r_en, r_sp[2]};
    assign stat_pe = ~^{r_done, r_deny, r_end, r_sp[3]};
  end else begin : g_nsp
    assign {sp_err, csr_pe, stat_pe} = 4'b0000;
  end
endmodule
