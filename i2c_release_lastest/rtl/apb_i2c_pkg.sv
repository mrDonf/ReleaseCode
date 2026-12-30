//------------------------------------------------------------------------------
// apb_i2c_pkg : types, encodings and functions shared by the blocks of apb_i2c
//------------------------------------------------------------------------------
package apb_i2c_pkg;

  // ---- timing set (TIM_* or HS_TIM_*) ----
  typedef struct packed {
    logic [15:0] scl_low, scl_high, thd_sta, tsu_sta, tsu_sto, thd_dat, tsu_dat;
  } i2c_timing_t;

  // ---- CMD entry {QUICK, BLK, CNT, PEC, NAKOK, NACK, READ, STOP, START, DATA} ----
  localparam int CM_START = 8, CM_STOP = 9, CM_READ = 10, CM_NACK = 11, CM_NAKOK = 12,
                 CM_PEC = 13, CM_CNT = 14, CM_BLK = 15, CM_QUICK = 16;

  // ---- CSTAT bits ----
  localparam int CS_NACK_ADDR = 0, CS_NACK_DATA = 1, CS_ARB_LOST = 2, CS_USER_ABORT = 3,
                 CS_CMD_ERR = 4, CS_SCL_TOUT = 5, CS_BUS_ERR = 6, CS_PEC_ERR = 7,
                 CS_BLK_ERR = 8, CS_TEXT_TOUT = 9, CS_CEXT_TOUT = 10, CS_QUICK_ERR = 11,
                 CS_BC_FAIL = 12, CS_BUS_TOUT = 13;

  // ---- INTR_STAT bits ----
  localparam int IR_CMD_THR = 0, IR_CRX_THR = 1, IR_CMPL = 2, IR_NACK = 3, IR_ARB_LOST = 4,
                 IR_CMD_ERR = 5, IR_CMD_STALL = 6, IR_BUSCLR = 7, IR_TRX_THR = 8, IR_TTX_THR = 9,
                 IR_TX_REQ = 10, IR_TADDR = 11, IR_TSTOP = 12, IR_TTX_DONE = 13, IR_GC_SWRST = 14,
                 IR_HS_DET = 15, IR_TRX_OVF = 16, IR_TTX_UNF = 17, IR_SCL_TOUT = 18,
                 IR_BUS_ERR = 19, IR_FIFO_ERR = 20, IR_DMA_DONE = 21, IR_TACK_REQ = 22,
                 IR_TARB_LOST = 23, IR_PEC_ERR = 24, IR_CLK_LOST = 25, IR_ARA_DONE = 26,
                 IR_ARP = 27, IR_TEXT_TOUT = 28, IR_CEXT_TOUT = 29, IR_SDA_TOUT = 30, IR_QUICK = 31;

  // ---- TRX tags ----
  localparam logic [1:0] TAG_DATA = 2'b00, TAG_START = 2'b01, TAG_STOP = 2'b10, TAG_RSTART = 2'b11;

  // ---- DMA request / acknowledge types ----
  localparam logic [1:0] RQ_SINGLE = 2'b00, RQ_LSINGLE = 2'b01, RQ_BLOCK = 2'b10, RQ_LBLOCK = 2'b11;
  localparam logic [1:0] AK_DENY = 2'b01, AK_LAST = 2'b10;

  // ---- index of the X2 registers in i2c_cfg_sync ----
  localparam logic [3:0] X_CTRL = 4'd0, X_TADDR = 4'd1, X_TCFG = 4'd2, X_HSCFG = 4'd3, X_FILTER = 4'd4,
                         X_TIMEOUT = 4'd5, X_DEVID = 4'd6, X_TACK = 4'd7, X_SMBALERT = 4'd8,
                         X_WAKECTRL = 4'd9, X_WAKESTAT = 4'd10, X_CLKGATE = 4'd11, X_SFCTRL = 4'd12,
                         X_SFINJ = 4'd13, X_SFSTAT = 4'd14, X_SFTEST = 4'd15;

  // ---- FSM encodings ----
  typedef enum logic [3:0] { C_IDLE = 4'd0, C_WAITBUS = 4'd1, C_STA = 4'd2, C_LOW = 4'd3, C_HIGH = 4'd4,
                             C_SR_H = 4'd5, C_SR_B = 4'd6, C_P_H = 4'd7, C_P_W = 4'd8, C_RST = 4'd9 } ctrl_state_t;
  typedef enum logic [2:0] { K_ADDR = 3'd0, K_WR = 3'd1, K_RD = 3'd2, K_MC = 3'd3, K_SB = 3'd4, K_BC = 3'd5 } ctrl_kind_t;
  typedef enum logic [1:0] { N_WAIT = 2'd0, N_BIT = 2'd1, N_SR = 2'd2, N_STOP = 2'd3 } ctrl_action_t;
  typedef enum logic [1:0] { SQ_SGL = 2'd0, SQ_BLK = 2'd1, SQ_DATA = 2'd2, SQ_PEC = 2'd3 } xseq_t;

  typedef enum logic [3:0] { T_IDLE = 4'd0, T_ADDR = 4'd1, T_RX = 4'd2, T_RXACK = 4'd3, T_TX = 4'd4,
                             T_TXACK = 4'd5, T_HOLD = 4'd6, T_WAIT = 4'd7, T_ACKW = 4'd8 } tgt_state_t;
  typedef enum logic [2:0] { M_RX = 3'd0, M_TX = 3'd1, M_DEVA = 3'd2, M_DEVW = 3'd3, M_DEVT = 3'd4,
                             M_A10 = 3'd5, M_SPTX = 3'd6, M_SPRX = 3'd7 } tgt_mode_t;

  typedef enum logic [3:0] { A_IDLE = 4'd0, A_CMD = 4'd1, A_CNT = 4'd2, A_CMP = 4'd3, A_ADR = 4'd4,
                             A_PEC = 4'd5, A_EXEC = 4'd6, A_SEL = 4'd7, A_TX = 4'd8 } arp_state_t;

  typedef enum logic [1:0] { D_IDLE = 2'b00, D_REQ = 2'b01, D_ACK = 2'b10 } dma_state_t;

  // ---- bits of the clk_i fault vector (20.11) ----
  localparam int FI_CFGI = 0, FI_FIFO_UE = 1, FI_CDC = 2, FI_FSM = 3, FI_BUS_DAT = 4, FI_BUS_DRV = 5,
                 FI_PAD_SCL = 6, FI_PAD_SDA = 7, FI_WDG = 8, FI_RATIO = 9, FI_LS = 10, FI_LSCMP = 11,
                 FI_RST = 12, FI_CE = 13;
  // ---- bits of SF_FSTAT ----
  localparam int F_APB_PE = 0, F_CFG_PE = 1, F_CFGI_PE = 2, F_FIFO_UE = 3, F_CDC_ERR = 4, F_FSM_PE = 5,
                 F_BUS_DAT = 6, F_BUS_DRV = 7, F_PAD_SCL = 8, F_PAD_SDA = 9, F_WDG_TO = 10,
                 F_CLK_LOST = 11, F_CLK_RATIO = 12, F_DMA_PE = 13, F_LS_P = 14, F_LS_I = 15,
                 F_LS_CMP = 16, F_RST_ERR = 17, F_LOCK_ERR = 18, F_FIFO_CE = 24, F_CE_THR = 25;

  // ---- event payload, clk_i -> clk_p (14.3) ----
  typedef struct packed {
    logic [31:0] hw_ev;          // event bits of INTR_STAT; the bits created in clk_p are 0
    logic [13:0] cstat_set;
    logic [4:0]  arp_ev;         // {REJ, ASSIGN, UDID, RST, PREP}
    logic [3:0]  clr;            // {alert_req, smbrst, busclr, abort}
    logic        cmd_dma_clr;
    logic [13:0] flt;            // faults of clk_i, FI_*
    logic [7:0]  flt_info;       // INFO of the fault with the lowest number
  } evt_acc_t;
  typedef struct packed {
    logic [13:0] tstat;          // bit 10 (DEVID_ACTIVE) is taken from the level synchronizer instead
    logic [23:0] cxfer;
    logic [15:0] txfer;
    logic [16:0] pec_stat;
    logic [8:0]  arp_state;      // {AR, AV, ADDR0}
  } evt_lat_t;
  typedef struct packed { evt_acc_t acc; evt_lat_t lat; } evt_pay_t;

  // ---- level status, clk_i -> clk_p (14.7) ----
  typedef struct packed {
    logic alert_req;             // SMB_ALERT.REQ as it is in clk_i
    logic ctrl_wait, cmd_locked, alert_line;
    logic [4:0] wake;
    logic tack_hold, devid_act;
    logic sda_oe, scl_oe, sda_f, scl_f;
    logic smbrst_act, busclr_act, hs_act, tgt_hold, tgt_rw, tgt_act, ctrl_hold, ctrl_act, bus_busy;
  } lvl_t;
  localparam lvl_t LVL_RST = '{sda_f: 1'b1, scl_f: 1'b1, default: '0};

  // ---- static configuration, X1 (used by clk_i only while EN = 1) ----
  typedef struct packed {
    i2c_timing_t tim_fs, tim_hs;
    logic [15:0] tbuf, idle_val;
    logic [15:0] taddr2;
    logic [30:0] tmask;
    logic [9:0]  ta10;  logic ta10_en;
    logic        smbus, text_en, cext_en, ara_en, ara_pec, zone_pec, alert_oe;
    logic [7:0]  blk_max;
    logic [15:0] tlow_text, tlow_cext;
    logic        tout_stop, bc_early, bc_rst, cmd_lock, sda_tout_en;
    logic [1:0]  bft;
    logic [15:0] rstlow;
    logic [1:0]  arp_mode;  logic arp_pta, arp_def_en;  logic [6:0] arp_def_addr;
    logic [127:0] udid;
    logic        ufm_en;
    logic [17:0] sf_fen, sf_sen;
    logic [15:0] sf_wdg;
    logic [15:0] sf_pad;
    logic [31:0] sf_clklim;
  } cfg_x1_t;

  // ---- functions ----
  function automatic logic [15:0] min1(input logic [15:0] x);
    return (x == 16'd0) ? 16'd1 : x;
  endfunction
  function automatic logic [23:0] min1w(input logic [23:0] x);
    return (x == 24'd0) ? 24'd1 : x;
  endfunction
  function automatic logic [7:0] crc8_bit(input logic [7:0] c, input logic b);
    return {c[6:0], 1'b0} ^ ((c[7] ^ b) ? 8'h07 : 8'h00);
  endfunction
  function automatic logic [7:0] crc8_byte(input logic [7:0] c, input logic [7:0] d);
    logic [7:0] x;
    x = c;
    for (int i = 7; i >= 0; i--) x = crc8_bit(x, d[i]);
    return x;
  endfunction
  // two sets of faults, a before b: the INFO that stays is the one of the lowest number (20.5)
  function automatic logic [21:0] flt_merge(input logic [13:0] fa, input logic [7:0] ia, input logic [13:0] fb, input logic [7:0] ib);
    logic b_lower;
    b_lower = |(fb & ~fa & (fa - 14'd1));                 // a fault of b below the lowest one of a
    return {fa | fb, b_lower ? ib : ia};
  endfunction
  function automatic logic [5:0] b2g(input logic [5:0] b);
    return b ^ (b >> 1);
  endfunction
  function automatic logic [5:0] g2b(input logic [5:0] g);
    logic [5:0] b;
    b[5] = g[5];
    for (int i = 4; i >= 0; i--) b[i] = b[i+1] ^ g[i];
    return b;
  endfunction

  // ==========================================================================
  // Interfaces between the two clock parts (chapter 14) and the safety blocks
  // ==========================================================================
  // ---- single-bit crossings, clk_i -> clk_p: one synchronizer per bit ----
  typedef struct packed {
    logic cfg_ack_t, cfg_ack_n, ev_req_t, ev_req_n, srst_ack, srst_ack_n, bg_ack_t, bg_ack_n;
    lvl_t lvl;
    logic [5:0] cmd_rg, ttx_rg, crx_wg, trx_wg;          // Gray pointers
  } i2p_t;
  localparam i2p_t I2P_RST = '{cfg_ack_n: 1'b1, ev_req_n: 1'b1, srst_ack_n: 1'b1, bg_ack_n: 1'b1, lvl: LVL_RST, default: '0};
  // additional synchronizer stage of the event request (14.3)
  localparam i2p_t I2P_EXTRA = '{ev_req_t: 1'b1, ev_req_n: 1'b1, lvl: '0, default: '0};

  // ---- single-bit crossings, clk_p -> clk_i ----
  typedef struct packed {
    logic cfg_req_t, cfg_req_n, ev_ack_t, ev_ack_n, srst_req, srst_req_n, bg_req_t, bg_req_n;
    logic key_open;
    logic [2:0] ovrd;                                     // BUSMON[10:8]
    logic [5:0] cmd_wg, ttx_wg, crx_rg, trx_rg;
  } p2i_t;
  localparam p2i_t P2I_RST = '{cfg_req_n: 1'b1, ev_ack_n: 1'b1, srst_req_n: 1'b1, bg_req_n: 1'b1, ovrd: 3'b110, default: '0};

  // ---- data held stable, clk_i -> clk_p. The last three fields are used only when ASYNC_CLK = 0 ----
  typedef struct packed {
    evt_pay_t    ev;
    logic [19:0] ev_par;
    logic [7:0]  tack_data;
    logic [5:0]  crx_wbin_nxt, trx_wbin_nxt;
  } i2p_hold_t;

  // ---- data held stable, clk_p -> clk_i. The last fields are used only when ASYNC_CLK = 0 ----
  typedef struct packed {
    logic [39:0] cfg_pay;                                 // {idx, strb, wdata}
    logic [4:0]  cfg_par;
    logic [5:0]  ttx_snap;  logic ttx_snap_p;
    logic        ev_ack;                                  // events taken so far (toggle), read at the start of a soft reset
    logic        cfg_now, swrst;
    logic [5:0]  cmd_wbin_nxt, ttx_wbin_nxt;
    logic [15:0][31:0] x2;                                // the only copy of the X2 registers
    logic [15:0][3:0]  x2_p;
  } p2i_hold_t;

  // ---- other inputs of the clk_p part ----
  typedef struct packed {
    logic        psel, penable, pwrite;
    logic [11:0] paddr;
    logic [31:0] pwdata;
    logic [3:0]  pstrb;
    logic        apb_pe;
    logic [1:0]      dma_ack, dma_end_req;
    logic [1:0][1:0] dma_ack_type;
    // read data of the safety blocks
    logic [25:0] fstat;
    logic [13:0] ffi;                                     // {INFO, VALID, ID}
    logic [7:0]  ce_cnt;
    logic [3:0]  sf_stat;
    logic [2:0]  sf_test;                                 // {OK, DONE, BUSY}
    logic        inj_go;
    // fault injection
    logic        inj_cfg;   logic [6:0] inj_cfg_ix;
    logic [1:0]  inj_ecc;                                 // [0] CMD, [1] TTX
    logic        inj_ue;    logic [4:0] inj_bit;
    logic [3:0]  inj_ptr;                                 // {TRX read, CRX read, TTX write, CMD write}
    logic        inj_pay;
    logic [3:0]  inj_rail;                                // {bg, srst, ev, cfg}
    logic [3:0]  inj_fsm;                                 // parity groups 15..12
    logic        inj_bg;
  } cp_in_t;

  // ---- outputs of the clk_p part, except the crossings ----
  typedef struct packed {
    logic [31:0] prdata;
    logic        pready, pslverr;
    logic [3:0]  irq;                                     // {err, tgt, ctrl, any}
    logic [3:0]  irq_n;                                   // next values, for the check flops
    logic [31:0] intr_stat;
    logic [9:0]  status;
    logic [1:0]      dma_req, dma_end_ack;
    logic [1:0][1:0] dma_req_type;
    logic [1:0]      dma_par_n;                           // next odd parity of {req, type, end_ack}
    logic        apb_wr;                                  // accepted write, completing cycle
    logic        cg_dis;
    // memory ports
    logic        cmd_we, ttx_we;
    logic [5:0]  cmd_wb, ttx_wb, crx_rb, trx_rb;
    logic [22:0] cmd_wd;                                  // {check bits, data}
    logic [15:0] ttx_wd;
    // configuration used by the safety blocks of clk_p
    logic        cfg_en, clk_en, apbchk_en, dmachk_en, lpbk;
    logic [15:0] win;
    logic [25:0] ien;
    logic [7:0]  ce_thr;
    // faults
    logic        cfg_busy, cfg_acc, ev_take;
    logic [4:0]  inj_id;    logic [7:0] inj_arg;          // SF_INJ as stored
    logic [13:0] ev_flt;    logic [7:0] ev_info;
    logic        f_cfg;     logic [7:0] f_cfg_ix;
    logic        f_ue;      logic [7:0] f_ue_ix;
    logic        f_ce;      logic [7:0] f_ce_ix;
    logic        f_cdc;     logic [7:0] f_cdc_ix;
    logic        f_fsm;     logic [7:0] f_fsm_ix;
    logic        f_lock, f_lost;
  } cp_out_t;

  // ---- other inputs of the clk_i part ----
  typedef struct packed {
    logic        scl_s, sda_s, alert_s;                   // after the synchronizers
    logic [22:0] cmd_rd;                                  // {check bits, data}
    logic [15:0] ttx_rd;
    logic        safe;
    logic [13:0] flt;       logic [7:0] flt_info;         // r_flt_i of i2c_sf_fcu
    // fault injection
    logic [1:0]  inj_ecc;                                 // [0] CRX, [1] TRX
    logic        inj_ue;    logic [4:0] inj_bit;
    logic [3:0]  inj_ptr;                                 // {TRX write, CRX write, TTX read, CMD read}
    logic        inj_pay;
    logic [20:0] inj_fsm;
    logic [15:0] inj_cfgi;
  } ci_in_t;
  localparam ci_in_t CI_IN_RST = '{scl_s: 1'b1, sda_s: 1'b1, alert_s: 1'b1, default: '0};

  // ---- signals observed by the bus checker (20.7) ----
  typedef struct packed {
    logic        scl_f, sda_f, core_en, cfg_en, ovrd_en, idle_end, bus_busy, scl_tout, tgt_scl_tout, hs_active, ufm, smbus_on;
    logic [3:0]  bit_cnt;
    logic        owner, busclr, st_idle, ctrl_scl_oe, busclr_req, smbrst_req;
    logic        cmd_pop;   logic [16:0] cmd_rdata;
    logic        f_pec, begin_addr, begin_ms;
    logic [7:0]  pec_byte;
    logic        ttx_pop;   logic [7:0] tx_val;
    logic        tgt_ff, tarb, tg_tout, tgt_active;
    logic        crx_push;  logic [7:0] crx_byte;
    logic        trx_chk;   logic [7:0] trx_byte;
    logic        r_scl_oe, r_sda_oe;
  } bchk_t;

  // ---- outputs of the clk_i part, except the crossings ----
  typedef struct packed {
    logic        scl_oe, sda_oe, cs_en, hs_mode, pp_en, alert_oe, wakeup;   // flops, before the gates to the pads
    logic        crx_we, trx_we, trx_mark;
    logic [5:0]  crx_wb, trx_wb, cmd_rb, ttx_rb;
    logic [15:0] crx_wd;
    logic [16:0] trx_wd;
    logic        crx_mark;
    logic        cg_dis;
    logic        cfg_ap;                                  // configuration write applied, payload correct
    logic        launch;
    logic        lpbk, bus_en, pad_en, wdg_en, clk_en;
    logic        zone_pec;
    bchk_t       bc;
    // faults
    logic        f_cfgi;    logic [7:0] f_cfgi_ix;
    logic        f_ue;      logic [7:0] f_ue_ix;
    logic        f_ce;      logic [7:0] f_ce_ix;
    logic        f_cdc;     logic [7:0] f_cdc_ix;
    logic        f_fsm;     logic [7:0] f_fsm_ix;
  } ci_out_t;

  // ---- parity functions (20.1) ----
  function automatic logic [3:0] odd4(input logic [31:0] d);
    return {~^d[31:24], ~^d[23:16], ~^d[15:8], ~^d[7:0]};
  endfunction
  function automatic logic [19:0] ev_parity(input evt_pay_t e);
    logic [159:0] v;
    v = 160'(e);
    for (int i = 0; i < 20; i++) ev_parity[i] = ~^v[8*i +: 8];
  endfunction
  // ---- number of the lowest bit that is 1, 0 if there is none: isolate the bit, then one OR plane ----
  function automatic logic [7:0] low_idx(input logic [79:0] v);
    logic [79:0] f;
    f = v & (~v + 80'd1);
    low_idx = 8'd0;
    for (int i = 0; i < 80; i++) low_idx |= {8{f[i]}} & 8'(i);
  endfunction
  function automatic logic [31:0] strb_mask(input logic [3:0] s);
    return {{8{s[3]}}, {8{s[2]}}, {8{s[1]}}, {8{s[0]}}};
  endfunction

endpackage
