// 2-wide Pre-IF Branch Prediction Unit:
// - Even/Odd banked 2-way 256-entry BTB (zero extra LUTRAMs for 2 simultaneous reads)
// - Even/Odd banked 512-entry Bimodal base + 3-Table TAGE (512 entries each, GHR=8/16/32)
// - Even/Odd banked 32-entry Per-PC Loop Predictor (speculative/architectural iter counts)
// - 16-entry speculative/architectural RAS + 64-entry GHR-indexed IJTC
// - Supports 2nd-word rollback (undo_second) when a 2-word fetch misses in ICache.
module bpu(
    input  wire        clk,
    input  wire        reset,
    // Pre-IF 2-wide prediction port (pred_pc0 and same-line pred_pc1 = pred_pc0 + 4)
    input  wire [31:0] pred_pc0,
    input  wire        pred_fire,
    input  wire        pred_fire2,
    input  wire        undo_second,
    input  wire        pipeline_flush,
    input  wire        ex_br_mispred,
    output wire        pred0_taken,
    output wire [31:0] pred0_target,
    output wire [36:0] pred0_meta,
    output wire        pred1_taken,
    output wire [31:0] pred1_target,
    output wire [36:0] pred1_meta,
    // EX/MEM in-order update port (synchronous)
    input  wire        upd_valid,
    input  wire [31:0] upd_pc,
    input  wire        upd_is_br,
    input  wire        upd_is_cond,
    input  wire [2:0]  upd_btype,
    input  wire        upd_taken,
    input  wire [31:0] upd_target,
    input  wire        upd_pred_taken,
    input  wire [36:0] upd_meta
);
    localparam [2:0] BTYPE_COND   = 3'b000,
                     BTYPE_UNCOND = 3'b001,
                     BTYPE_CALL   = 3'b010,
                     BTYPE_RET    = 3'b011,
                     BTYPE_IND    = 3'b100,
                     BTYPE_ICALL  = 3'b101;

    // --- TAGE folded-history index & tag hash functions ---
    function [7:0] hash_idx1;
        input [31:0] pc; input [31:0] g;
        hash_idx1 = pc[10:3] ^ g[7:0];
    endfunction
    function [7:0] hash_tag1;
        input [31:0] pc; input [31:0] g;
        hash_tag1 = pc[18:11] ^ g[7:0] ^ {g[6:0], g[7]};
    endfunction
    function [7:0] hash_idx2;
        input [31:0] pc; input [31:0] g;
        hash_idx2 = pc[10:3] ^ g[7:0] ^ g[15:8];
    endfunction
    function [7:0] hash_tag2;
        input [31:0] pc; input [31:0] g;
        hash_tag2 = pc[18:11] ^ g[7:0] ^ {g[14:8], g[15]};
    endfunction
    function [7:0] hash_idx3;
        input [31:0] pc; input [31:0] g;
        hash_idx3 = pc[10:3] ^ g[7:0] ^ g[15:8] ^ g[23:16] ^ g[31:24];
    endfunction
    function [7:0] hash_tag3;
        input [31:0] pc; input [31:0] g;
        hash_tag3 = pc[18:11] ^ g[7:0] ^ g[23:16] ^ {g[14:8], g[15]} ^ {g[30:24], g[31]};
    endfunction
    function [2:0] sat3_upd;
        input [2:0] c; input tkn;
        sat3_upd = tkn ? ((c == 3'b111) ? 3'b111 : (c + 3'd1)) :
                         ((c == 3'b000) ? 3'b000 : (c - 3'd1));
    endfunction

    // --- Even/Odd banked 2-way x 64-set BTB (256 entries total) ---
    // Entry = {tag[22:0], btype[2:0], target[31:2]} = 56 bits.
    (* ram_style = "distributed" *) reg [55:0] btb_e_w0 [0:63];
    (* ram_style = "distributed" *) reg [55:0] btb_e_w1 [0:63];
    (* ram_style = "distributed" *) reg [55:0] btb_o_w0 [0:63];
    (* ram_style = "distributed" *) reg [55:0] btb_o_w1 [0:63];
    reg [63:0] btb_e_v0, btb_e_v1, btb_e_lru;
    reg [63:0] btb_o_v0, btb_o_v1, btb_o_lru;

    // --- Base Bimodal (Even/Odd banked, 512 entries) ---
    reg [1:0] bim_e [0:255];
    reg [1:0] bim_o [0:255];

    // --- 3-Table Even/Odd Banked TAGE (T1:8b, T2:16b, T3:32b; 512 entries each) ---
    // RAM payload = {tag[7:0], ctr[2:0]} = 11 bits; valid & u stored in resettable FF vectors.
    (* ram_style = "distributed" *) reg [10:0] t1_e [0:255];
    (* ram_style = "distributed" *) reg [10:0] t1_o [0:255];
    (* ram_style = "distributed" *) reg [10:0] t2_e [0:255];
    (* ram_style = "distributed" *) reg [10:0] t2_o [0:255];
    (* ram_style = "distributed" *) reg [10:0] t3_e [0:255];
    (* ram_style = "distributed" *) reg [10:0] t3_o [0:255];
    reg [255:0] t1_e_v, t1_o_v, t2_e_v, t2_o_v, t3_e_v, t3_o_v;
    reg [255:0] t1_e_u, t1_o_u, t2_e_u, t2_o_u, t3_e_u, t3_o_u;

    // --- 32-bit Global Branch History Register ---
    reg [31:0] spec_ghr;
    reg [31:0] arch_ghr;
    reg [31:0] saved_ghr_s0;

    // --- 32-entry Even/Odd Banked Per-PC Loop Predictor (16 Even + 16 Odd) ---
    reg [15:0] lp_e_v, lp_o_v;
    reg [15:0] lp_e_dir, lp_o_dir;
    reg [9:0]  lp_e_tag   [0:15];
    reg [9:0]  lp_o_tag   [0:15];
    reg [7:0]  lp_e_past  [0:15];
    reg [7:0]  lp_o_past  [0:15];
    reg [1:0]  lp_e_conf  [0:15];
    reg [1:0]  lp_o_conf  [0:15];
    reg [7:0]  lp_e_siter [0:15];
    reg [7:0]  lp_o_siter [0:15];
    reg [7:0]  lp_e_aiter [0:15];
    reg [7:0]  lp_o_aiter [0:15];

    reg        undo_lp_v;
    reg        undo_lp_odd;
    reg [3:0]  undo_lp_idx;
    reg [7:0]  undo_lp_siter;

    // --- 64-entry GHR-indexed Indirect Jump Target Cache (IJTC) ---
    (* ram_style = "distributed" *) reg [29:0] ijtc_tgt [0:63];
    reg [63:0] ijtc_valid;

    // --- 16-entry Speculative/Architectural Return Address Stack (RAS) ---
    reg [29:0] spec_ras [0:15];
    reg [29:0] arch_ras [0:15];
    reg [3:0]  spec_tos;
    reg [3:0]  arch_tos;
    reg [3:0]  saved_tos_s0;

    // --- Pre-IF Dual Lookup (pred_pc0 and same-line pred_pc1 = pred_pc0 + 4) ---
    wire [31:0] pred_pc1 = {pred_pc0[31:4], pred_pc0[3:2] + 2'd1, 2'b00};
    wire        p0_odd   = pred_pc0[2];

    // Even/Odd BTB lookup
    wire [5:0]  e_btb_idx = p0_odd ? pred_pc1[8:3] : pred_pc0[8:3];
    wire [5:0]  o_btb_idx = p0_odd ? pred_pc0[8:3] : pred_pc1[8:3];
    wire [22:0] e_btb_tag = p0_odd ? pred_pc1[31:9] : pred_pc0[31:9];
    wire [22:0] o_btb_tag = p0_odd ? pred_pc0[31:9] : pred_pc1[31:9];

    wire [55:0] e_w0    = btb_e_w0[e_btb_idx];
    wire [55:0] e_w1    = btb_e_w1[e_btb_idx];
    wire        e_hit0  = btb_e_v0[e_btb_idx] && (e_w0[55:33] == e_btb_tag);
    wire        e_hit1  = btb_e_v1[e_btb_idx] && (e_w1[55:33] == e_btb_tag);
    wire        e_hit   = e_hit0 || e_hit1;
    wire [2:0]  e_btype = e_hit1 ? e_w1[32:30] : e_w0[32:30];
    wire [29:0] e_tgt   = e_hit1 ? e_w1[29:0]  : e_w0[29:0];

    wire [55:0] o_w0    = btb_o_w0[o_btb_idx];
    wire [55:0] o_w1    = btb_o_w1[o_btb_idx];
    wire        o_hit0  = btb_o_v0[o_btb_idx] && (o_w0[55:33] == o_btb_tag);
    wire        o_hit1  = btb_o_v1[o_btb_idx] && (o_w1[55:33] == o_btb_tag);
    wire        o_hit   = o_hit0 || o_hit1;
    wire [2:0]  o_btype = o_hit1 ? o_w1[32:30] : o_w0[32:30];
    wire [29:0] o_tgt   = o_hit1 ? o_w1[29:0]  : o_w0[29:0];

    wire        p0_hit     = p0_odd ? o_hit   : e_hit;
    wire [2:0]  p0_btype   = p0_odd ? o_btype : e_btype;
    wire [29:0] p0_tgt_hi  = p0_odd ? o_tgt   : e_tgt;
    wire        p0_is_cond = (p0_btype == BTYPE_COND);
    wire        p0_is_call = (p0_btype == BTYPE_CALL) || (p0_btype == BTYPE_ICALL);
    wire        p0_is_ret  = (p0_btype == BTYPE_RET);
    wire        p0_is_ind  = (p0_btype == BTYPE_IND)  || (p0_btype == BTYPE_ICALL);

    wire        p1_hit     = p0_odd ? e_hit   : o_hit;
    wire [2:0]  p1_btype   = p0_odd ? e_btype : o_btype;
    wire [29:0] p1_tgt_hi  = p0_odd ? e_tgt   : o_tgt;
    wire        p1_is_cond = (p1_btype == BTYPE_COND);
    wire        p1_is_call = (p1_btype == BTYPE_CALL) || (p1_btype == BTYPE_ICALL);
    wire        p1_is_ret  = (p1_btype == BTYPE_RET);
    wire        p1_is_ind  = (p1_btype == BTYPE_IND)  || (p1_btype == BTYPE_ICALL);

    // Slot 1 uses GHR assuming Slot 0 fell through (pred1_* is only used when !pred0_taken)
    wire [31:0] ghr_for_p1 = (p0_hit && p0_is_cond) ? {spec_ghr[30:0], 1'b0} : spec_ghr;

    // Route Even/Odd bank PCs & GHRs so both slots look up opposite banks simultaneously
    wire [31:0] e_pc  = p0_odd ? pred_pc1   : pred_pc0;
    wire [31:0] o_pc  = p0_odd ? pred_pc0   : pred_pc1;
    wire [31:0] e_ghr = p0_odd ? ghr_for_p1 : spec_ghr;
    wire [31:0] o_ghr = p0_odd ? spec_ghr   : ghr_for_p1;

    // Base Bimodal lookup
    wire        e_bim_tkn = bim_e[e_pc[10:3]][1];
    wire        o_bim_tkn = bim_o[o_pc[10:3]][1];

    // Even-bank TAGE lookup
    wire [7:0]  e_idx1 = hash_idx1(e_pc, e_ghr);
    wire [7:0]  e_tag1 = hash_tag1(e_pc, e_ghr);
    wire [10:0] e_r1   = t1_e[e_idx1];
    wire        e_h1   = t1_e_v[e_idx1] && (e_r1[10:3] == e_tag1);
    wire        e_p1   = e_r1[2];

    wire [7:0]  e_idx2 = hash_idx2(e_pc, e_ghr);
    wire [7:0]  e_tag2 = hash_tag2(e_pc, e_ghr);
    wire [10:0] e_r2   = t2_e[e_idx2];
    wire        e_h2   = t2_e_v[e_idx2] && (e_r2[10:3] == e_tag2);
    wire        e_p2   = e_r2[2];

    wire [7:0]  e_idx3 = hash_idx3(e_pc, e_ghr);
    wire [7:0]  e_tag3 = hash_tag3(e_pc, e_ghr);
    wire [10:0] e_r3   = t3_e[e_idx3];
    wire        e_h3   = t3_e_v[e_idx3] && (e_r3[10:3] == e_tag3);
    wire        e_p3   = e_r3[2];

    wire [1:0]  e_prov = e_h3 ? 2'd3 : e_h2 ? 2'd2 : e_h1 ? 2'd1 : 2'd0;
    wire        e_tage_pred = e_h3 ? e_p3 : e_h2 ? e_p2 : e_h1 ? e_p1 : e_bim_tkn;
    wire        e_alt_pred  = e_h3 ? (e_h2 ? e_p2 : e_h1 ? e_p1 : e_bim_tkn) :
                              e_h2 ? (e_h1 ? e_p1 : e_bim_tkn) : e_bim_tkn;

    // Odd-bank TAGE lookup
    wire [7:0]  o_idx1 = hash_idx1(o_pc, o_ghr);
    wire [7:0]  o_tag1 = hash_tag1(o_pc, o_ghr);
    wire [10:0] o_r1   = t1_o[o_idx1];
    wire        o_h1   = t1_o_v[o_idx1] && (o_r1[10:3] == o_tag1);
    wire        o_p1   = o_r1[2];

    wire [7:0]  o_idx2 = hash_idx2(o_pc, o_ghr);
    wire [7:0]  o_tag2 = hash_tag2(o_pc, o_ghr);
    wire [10:0] o_r2   = t2_o[o_idx2];
    wire        o_h2   = t2_o_v[o_idx2] && (o_r2[10:3] == o_tag2);
    wire        o_p2   = o_r2[2];

    wire [7:0]  o_idx3 = hash_idx3(o_pc, o_ghr);
    wire [7:0]  o_tag3 = hash_tag3(o_pc, o_ghr);
    wire [10:0] o_r3   = t3_o[o_idx3];
    wire        o_h3   = t3_o_v[o_idx3] && (o_r3[10:3] == o_tag3);
    wire        o_p3   = o_r3[2];

    wire [1:0]  o_prov = o_h3 ? 2'd3 : o_h2 ? 2'd2 : o_h1 ? 2'd1 : 2'd0;
    wire        o_tage_pred = o_h3 ? o_p3 : o_h2 ? o_p2 : o_h1 ? o_p1 : o_bim_tkn;
    wire        o_alt_pred  = o_h3 ? (o_h2 ? o_p2 : o_h1 ? o_p1 : o_bim_tkn) :
                              o_h2 ? (o_h1 ? o_p1 : o_bim_tkn) : o_bim_tkn;

    // Even/Odd Loop Predictor lookup
    wire [3:0]  e_lp_idx   = e_pc[6:3];
    wire [9:0]  e_lp_tag   = e_pc[16:7];
    wire        e_lp_hit   = lp_e_v[e_lp_idx] && (lp_e_tag[e_lp_idx] == e_lp_tag);
    wire        e_lp_use   = e_lp_hit && (lp_e_conf[e_lp_idx] >= 2'd2) && (lp_e_past[e_lp_idx] >= 8'd2);
    wire        e_lp_dir   = lp_e_dir[e_lp_idx];
    wire [7:0]  e_lp_siter = lp_e_siter[e_lp_idx];
    wire        e_lp_exit  = (e_lp_siter == lp_e_past[e_lp_idx]);
    wire        e_lp_pred  = e_lp_exit ? !e_lp_dir : e_lp_dir;

    wire [3:0]  o_lp_idx   = o_pc[6:3];
    wire [9:0]  o_lp_tag   = o_pc[16:7];
    wire        o_lp_hit   = lp_o_v[o_lp_idx] && (lp_o_tag[o_lp_idx] == o_lp_tag);
    wire        o_lp_use   = o_lp_hit && (lp_o_conf[o_lp_idx] >= 2'd2) && (lp_o_past[o_lp_idx] >= 8'd2);
    wire        o_lp_dir   = lp_o_dir[o_lp_idx];
    wire [7:0]  o_lp_siter = lp_o_siter[o_lp_idx];
    wire        o_lp_exit  = (o_lp_siter == lp_o_past[o_lp_idx]);
    wire        o_lp_pred  = o_lp_exit ? !o_lp_dir : o_lp_dir;

    // Final Slot 0 & Slot 1 Direction, Target, and Metadata
    wire [1:0]  p0_prov      = p0_odd ? o_prov      : e_prov;
    wire        p0_tage_pred = p0_odd ? o_tage_pred : e_tage_pred;
    wire        p0_alt_pred  = p0_odd ? o_alt_pred  : e_alt_pred;
    wire        p0_lp_use    = p0_odd ? o_lp_use    : e_lp_use;
    wire        p0_lp_pred   = p0_odd ? o_lp_pred   : e_lp_pred;
    wire        p0_dir_tkn   = p0_lp_use ? p0_lp_pred : p0_tage_pred;
    wire [5:0]  p0_ijtc_idx  = pred_pc0[7:2] ^ spec_ghr[5:0];
    wire [29:0] p0_ind_tgt   = ijtc_valid[p0_ijtc_idx] ? ijtc_tgt[p0_ijtc_idx] : p0_tgt_hi;

    assign pred0_taken  = (pred_pc0[1:0] == 2'b00) && p0_hit && (!p0_is_cond || p0_dir_tkn);
    assign pred0_target = p0_is_ret ? {spec_ras[spec_tos], 2'b00} :
                          p0_is_ind ? {p0_ind_tgt, 2'b00} :
                                      {p0_tgt_hi, 2'b00};
    assign pred0_meta   = {spec_ghr, p0_prov, p0_tage_pred, p0_alt_pred, p0_lp_use};

    wire [1:0]  p1_prov      = p0_odd ? e_prov      : o_prov;
    wire        p1_tage_pred = p0_odd ? e_tage_pred : o_tage_pred;
    wire        p1_alt_pred  = p0_odd ? e_alt_pred  : o_alt_pred;
    wire        p1_lp_use    = p0_odd ? e_lp_use    : o_lp_use;
    wire        p1_lp_pred   = p0_odd ? e_lp_pred   : o_lp_pred;
    wire        p1_dir_tkn   = p1_lp_use ? p1_lp_pred : p1_tage_pred;
    wire [5:0]  p1_ijtc_idx  = pred_pc1[7:2] ^ ghr_for_p1[5:0];
    wire [29:0] p1_ind_tgt   = ijtc_valid[p1_ijtc_idx] ? ijtc_tgt[p1_ijtc_idx] : p1_tgt_hi;

    assign pred1_taken  = (pred_pc0[1:0] == 2'b00) && p1_hit && (!p1_is_cond || p1_dir_tkn);
    assign pred1_target = p1_is_ret ? {spec_ras[spec_tos], 2'b00} :
                          p1_is_ind ? {p1_ind_tgt, 2'b00} :
                                      {p1_tgt_hi, 2'b00};
    assign pred1_meta   = {ghr_for_p1, p1_prov, p1_tage_pred, p1_alt_pred, p1_lp_use};

    // --- EX/MEM Update Decoding ---
    wire [31:0] u_pred_ghr  = upd_meta[36:5];
    wire [1:0]  u_prov      = upd_meta[4:3];
    wire        u_prov_pred = upd_meta[2];
    wire        u_alt_pred  = upd_meta[1];
    wire        u_lp_used   = upd_meta[0];

    wire        u_odd      = upd_pc[2];
    wire [5:0]  u_btb_idx  = upd_pc[8:3];
    wire [22:0] u_btb_tag  = upd_pc[31:9];
    wire        u_e_hit0   = btb_e_v0[u_btb_idx] && (btb_e_w0[u_btb_idx][55:33] == u_btb_tag);
    wire        u_e_hit1   = btb_e_v1[u_btb_idx] && (btb_e_w1[u_btb_idx][55:33] == u_btb_tag);
    wire        u_e_alloc  = !btb_e_v0[u_btb_idx] ? 1'b0 :
                             !btb_e_v1[u_btb_idx] ? 1'b1 : btb_e_lru[u_btb_idx];
    wire        u_o_hit0   = btb_o_v0[u_btb_idx] && (btb_o_w0[u_btb_idx][55:33] == u_btb_tag);
    wire        u_o_hit1   = btb_o_v1[u_btb_idx] && (btb_o_w1[u_btb_idx][55:33] == u_btb_tag);
    wire        u_o_alloc  = !btb_o_v0[u_btb_idx] ? 1'b0 :
                             !btb_o_v1[u_btb_idx] ? 1'b1 : btb_o_lru[u_btb_idx];
    wire [55:0] u_entry    = {u_btb_tag, upd_btype, upd_target[31:2]};

    // Bimodal update
    wire [7:0]  u_bim_idx  = upd_pc[10:3];
    wire [1:0]  u_bim_cur  = u_odd ? bim_o[u_bim_idx] : bim_e[u_bim_idx];
    wire [1:0]  u_bim_nxt  = upd_taken ?
                             ((u_bim_cur == 2'b11) ? 2'b11 : (u_bim_cur + 2'd1)) :
                             ((u_bim_cur == 2'b00) ? 2'b00 : (u_bim_cur - 2'd1));

    // TAGE update lookups
    wire [7:0]  u_idx1 = hash_idx1(upd_pc, u_pred_ghr);
    wire [7:0]  u_tag1 = hash_tag1(upd_pc, u_pred_ghr);
    wire [10:0] u_r1   = u_odd ? t1_o[u_idx1] : t1_e[u_idx1];
    wire        u_v1   = u_odd ? t1_o_v[u_idx1] : t1_e_v[u_idx1];
    wire        u_u1   = u_odd ? t1_o_u[u_idx1] : t1_e_u[u_idx1];
    wire        u_h1   = u_v1 && (u_r1[10:3] == u_tag1);

    wire [7:0]  u_idx2 = hash_idx2(upd_pc, u_pred_ghr);
    wire [7:0]  u_tag2 = hash_tag2(upd_pc, u_pred_ghr);
    wire [10:0] u_r2   = u_odd ? t2_o[u_idx2] : t2_e[u_idx2];
    wire        u_v2   = u_odd ? t2_o_v[u_idx2] : t2_e_v[u_idx2];
    wire        u_u2   = u_odd ? t2_o_u[u_idx2] : t2_e_u[u_idx2];
    wire        u_h2   = u_v2 && (u_r2[10:3] == u_tag2);

    wire [7:0]  u_idx3 = hash_idx3(upd_pc, u_pred_ghr);
    wire [7:0]  u_tag3 = hash_tag3(upd_pc, u_pred_ghr);
    wire [10:0] u_r3   = u_odd ? t3_o[u_idx3] : t3_e[u_idx3];
    wire        u_v3   = u_odd ? t3_o_v[u_idx3] : t3_e_v[u_idx3];
    wire        u_u3   = u_odd ? t3_o_u[u_idx3] : t3_e_u[u_idx3];
    wire        u_h3   = u_v3 && (u_r3[10:3] == u_tag3);

    wire        u_tage_mispred = (u_prov_pred != upd_taken);
    wire        u_need_alloc   = u_tage_mispred && !u_lp_used && (u_prov < 2'd3);
    wire        u_elig1        = (u_prov < 2'd1) && (!u_v1 || !u_u1);
    wire        u_elig2        = (u_prov < 2'd2) && (!u_v2 || !u_u2);
    wire        u_elig3        = (u_prov < 2'd3) && (!u_v3 || !u_u3);
    wire        u_alloc1       = u_need_alloc && u_elig1;
    wire        u_alloc2       = u_need_alloc && !u_elig1 && u_elig2;
    wire        u_alloc3       = u_need_alloc && !u_elig1 && !u_elig2 && u_elig3;
    wire        u_age_longer   = u_need_alloc && !u_elig1 && !u_elig2 && !u_elig3;
    wire [2:0]  u_alloc_ctr    = upd_taken ? 3'b100 : 3'b011;

    // Loop predictor architectural update computation
    wire [3:0]  u_lp_idx   = upd_pc[6:3];
    wire [9:0]  u_lp_tag   = upd_pc[16:7];
    wire        u_lp_v     = u_odd ? lp_o_v[u_lp_idx]     : lp_e_v[u_lp_idx];
    wire        u_lp_dir   = u_odd ? lp_o_dir[u_lp_idx]   : lp_e_dir[u_lp_idx];
    wire [9:0]  u_lp_etag  = u_odd ? lp_o_tag[u_lp_idx]   : lp_e_tag[u_lp_idx];
    wire [7:0]  u_lp_past  = u_odd ? lp_o_past[u_lp_idx]  : lp_e_past[u_lp_idx];
    wire [1:0]  u_lp_conf  = u_odd ? lp_o_conf[u_lp_idx]  : lp_e_conf[u_lp_idx];
    wire [7:0]  u_lp_aiter = u_odd ? lp_o_aiter[u_lp_idx] : lp_e_aiter[u_lp_idx];
    wire        u_lp_hit   = u_lp_v && (u_lp_etag == u_lp_tag);
    wire        u_lp_alloc = !u_lp_hit && (!u_lp_v || (u_lp_conf == 2'd0));

    wire [7:0]  u_lp_aiter_inc  = (u_lp_aiter == 8'hff) ? 8'hff : (u_lp_aiter + 8'd1);
    wire        u_lp_same_dir   = (upd_taken == u_lp_dir);
    wire [7:0]  u_lp_aiter_next =
        u_lp_hit   ? (u_lp_same_dir ? u_lp_aiter_inc : 8'd0) :
        u_lp_alloc ? 8'd1 : u_lp_aiter;

    // IJTC & RAS helpers
    wire [5:0]  u_ijtc_idx = upd_pc[7:2] ^ u_pred_ghr[5:0];
    wire        u_is_ind   = (upd_btype == BTYPE_IND) || (upd_btype == BTYPE_ICALL);

    wire [31:0] pred_pc0_p4   = pred_pc0 + 32'd4;
    wire [31:0] pred_pc1_p4   = pred_pc1 + 32'd4;
    wire [31:0] upd_pc_p4     = upd_pc   + 32'd4;
    wire        arch_push     = upd_valid && ((upd_btype == BTYPE_CALL) || (upd_btype == BTYPE_ICALL));
    wire        arch_pop      = upd_valid && (upd_btype == BTYPE_RET);
    wire [3:0]  arch_tos_next = arch_push ? (arch_tos + 4'd1) :
                                arch_pop  ? (arch_tos - 4'd1) : arch_tos;
    wire        recover_flush = pipeline_flush || ex_br_mispred;
    wire [31:0] ghr_after_p0  = (p0_hit && p0_is_cond) ? {spec_ghr[30:0], pred0_taken} : spec_ghr;

    // Pre-IF speculative loop counter next values (per bank)
    wire        p0_lp_upd_e = pred_fire && !p0_odd && p0_hit && p0_is_cond && e_lp_hit;
    wire        p0_lp_upd_o = pred_fire &&  p0_odd && p0_hit && p0_is_cond && o_lp_hit;
    wire        p1_lp_upd_e = pred_fire2 &&  p0_odd && p1_hit && p1_is_cond && e_lp_hit;
    wire        p1_lp_upd_o = pred_fire2 && !p0_odd && p1_hit && p1_is_cond && o_lp_hit;
    wire        e_lp_tkn    = p0_odd ? pred1_taken : pred0_taken;
    wire        o_lp_tkn    = p0_odd ? pred0_taken : pred1_taken;
    wire [7:0]  e_siter_nxt = (e_lp_tkn == e_lp_dir) ?
                              ((e_lp_siter == 8'hff) ? 8'hff : (e_lp_siter + 8'd1)) : 8'd0;
    wire [7:0]  o_siter_nxt = (o_lp_tkn == o_lp_dir) ?
                              ((o_lp_siter == 8'hff) ? 8'hff : (o_lp_siter + 8'd1)) : 8'd0;

    integer i;
    always @(posedge clk) begin
        if (reset) begin
            btb_e_v0     <= 64'b0;
            btb_e_v1     <= 64'b0;
            btb_e_lru    <= 64'b0;
            btb_o_v0     <= 64'b0;
            btb_o_v1     <= 64'b0;
            btb_o_lru    <= 64'b0;
            t1_e_v       <= 256'b0;
            t1_o_v       <= 256'b0;
            t2_e_v       <= 256'b0;
            t2_o_v       <= 256'b0;
            t3_e_v       <= 256'b0;
            t3_o_v       <= 256'b0;
            t1_e_u       <= 256'b0;
            t1_o_u       <= 256'b0;
            t2_e_u       <= 256'b0;
            t2_o_u       <= 256'b0;
            t3_e_u       <= 256'b0;
            t3_o_u       <= 256'b0;
            lp_e_v       <= 16'b0;
            lp_o_v       <= 16'b0;
            lp_e_dir     <= 16'b0;
            lp_o_dir     <= 16'b0;
            undo_lp_v    <= 1'b0;
            undo_lp_odd  <= 1'b0;
            undo_lp_idx  <= 4'd0;
            undo_lp_siter<= 8'd0;
            ijtc_valid   <= 64'b0;
            spec_ghr     <= 32'b0;
            arch_ghr     <= 32'b0;
            saved_ghr_s0 <= 32'b0;
            spec_tos     <= 4'd0;
            arch_tos     <= 4'd0;
            saved_tos_s0 <= 4'd0;
            for (i = 0; i < 256; i = i + 1) begin
                bim_e[i] <= 2'b01;
                bim_o[i] <= 2'b01;
            end
            for (i = 0; i < 16; i = i + 1) begin
                spec_ras[i]   <= 30'b0;
                arch_ras[i]   <= 30'b0;
                lp_e_tag[i]   <= 10'b0;
                lp_o_tag[i]   <= 10'b0;
                lp_e_past[i]  <= 8'b0;
                lp_o_past[i]  <= 8'b0;
                lp_e_conf[i]  <= 2'b0;
                lp_o_conf[i]  <= 2'b0;
                lp_e_siter[i] <= 8'b0;
                lp_o_siter[i] <= 8'b0;
                lp_e_aiter[i] <= 8'b0;
                lp_o_aiter[i] <= 8'b0;
            end
        end else begin
            // --- Architectural GHR update ---
            if (upd_valid && upd_is_cond)
                arch_ghr <= {arch_ghr[30:0], upd_taken};

            // --- Speculative GHR update / rollback / exact recovery ---
            if (pipeline_flush) begin
                spec_ghr <= arch_ghr;
            end else if (ex_br_mispred) begin
                spec_ghr <= (upd_valid && upd_is_cond) ? {u_pred_ghr[30:0], upd_taken} : u_pred_ghr;
            end else if (undo_second) begin
                spec_ghr <= saved_ghr_s0;
            end else if (pred_fire) begin
                saved_ghr_s0 <= ghr_after_p0;
                if (pred_fire2)
                    spec_ghr <= (p1_hit && p1_is_cond) ? {ghr_after_p0[30:0], pred1_taken} : ghr_after_p0;
                else
                    spec_ghr <= ghr_after_p0;
            end

            // --- Architectural RAS update ---
            if (arch_push) begin
                arch_ras[arch_tos_next] <= upd_pc_p4[31:2];
                arch_tos <= arch_tos_next;
            end else if (arch_pop) begin
                arch_tos <= arch_tos_next;
            end

            // --- Speculative RAS update / rollback / exact recovery ---
            if (recover_flush) begin
                spec_tos <= arch_tos_next;
                for (i = 0; i < 16; i = i + 1)
                    spec_ras[i] <= (arch_push && (i[3:0] == arch_tos_next))
                                   ? upd_pc_p4[31:2] : arch_ras[i];
            end else if (undo_second) begin
                spec_tos <= saved_tos_s0;
            end else if (pred_fire) begin
                saved_tos_s0 <= spec_tos;
                if (pred_fire2) begin
                    if (p1_hit && p1_is_call) begin
                        spec_ras[spec_tos + 4'd1] <= pred_pc1_p4[31:2];
                        spec_tos <= spec_tos + 4'd1;
                    end else if (p1_hit && p1_is_ret) begin
                        spec_tos <= spec_tos - 4'd1;
                    end
                end else if (p0_hit) begin
                    if (p0_is_call) begin
                        spec_ras[spec_tos + 4'd1] <= pred_pc0_p4[31:2];
                        spec_tos <= spec_tos + 4'd1;
                    end else if (p0_is_ret) begin
                        spec_tos <= spec_tos - 4'd1;
                    end
                end
            end

            // --- Loop Predictor Speculative Update / Rollback / Exact Recovery ---
            if (recover_flush) begin
                undo_lp_v <= 1'b0;
                for (i = 0; i < 16; i = i + 1) begin
                    lp_e_siter[i] <= (upd_valid && upd_is_cond && !u_odd && (i[3:0] == u_lp_idx))
                                     ? u_lp_aiter_next : lp_e_aiter[i];
                    lp_o_siter[i] <= (upd_valid && upd_is_cond &&  u_odd && (i[3:0] == u_lp_idx))
                                     ? u_lp_aiter_next : lp_o_aiter[i];
                end
            end else if (undo_second) begin
                undo_lp_v <= 1'b0;
                if (undo_lp_v) begin
                    if (undo_lp_odd) lp_o_siter[undo_lp_idx] <= undo_lp_siter;
                    else             lp_e_siter[undo_lp_idx] <= undo_lp_siter;
                end
            end else if (pred_fire) begin
                if (p0_lp_upd_e || p1_lp_upd_e)
                    lp_e_siter[e_lp_idx] <= e_siter_nxt;
                if (p0_lp_upd_o || p1_lp_upd_o)
                    lp_o_siter[o_lp_idx] <= o_siter_nxt;

                if (p1_lp_upd_e) begin
                    undo_lp_v     <= 1'b1;
                    undo_lp_odd   <= 1'b0;
                    undo_lp_idx   <= e_lp_idx;
                    undo_lp_siter <= e_lp_siter;
                end else if (p1_lp_upd_o) begin
                    undo_lp_v     <= 1'b1;
                    undo_lp_odd   <= 1'b1;
                    undo_lp_idx   <= o_lp_idx;
                    undo_lp_siter <= o_lp_siter;
                end else begin
                    undo_lp_v <= 1'b0;
                end
            end

            // --- Architectural Direction (Bimodal, 3-Table TAGE, Loop), IJTC & BTB Updates ---
            if (upd_valid) begin
                if (upd_is_cond) begin
                    // 1. Base Bimodal update (when provider was base)
                    if (u_prov == 2'd0) begin
                        if (u_odd) bim_o[u_bim_idx] <= u_bim_nxt;
                        else       bim_e[u_bim_idx] <= u_bim_nxt;
                    end

                    // 2. TAGE provider counter & usefulness update
                    if (u_prov == 2'd1 && u_h1) begin
                        if (u_odd) begin
                            t1_o[u_idx1] <= {u_tag1, sat3_upd(u_r1[2:0], upd_taken)};
                            if (u_prov_pred != u_alt_pred) t1_o_u[u_idx1] <= !u_tage_mispred;
                        end else begin
                            t1_e[u_idx1] <= {u_tag1, sat3_upd(u_r1[2:0], upd_taken)};
                            if (u_prov_pred != u_alt_pred) t1_e_u[u_idx1] <= !u_tage_mispred;
                        end
                    end else if (u_prov == 2'd2 && u_h2) begin
                        if (u_odd) begin
                            t2_o[u_idx2] <= {u_tag2, sat3_upd(u_r2[2:0], upd_taken)};
                            if (u_prov_pred != u_alt_pred) t2_o_u[u_idx2] <= !u_tage_mispred;
                        end else begin
                            t2_e[u_idx2] <= {u_tag2, sat3_upd(u_r2[2:0], upd_taken)};
                            if (u_prov_pred != u_alt_pred) t2_e_u[u_idx2] <= !u_tage_mispred;
                        end
                    end else if (u_prov == 2'd3 && u_h3) begin
                        if (u_odd) begin
                            t3_o[u_idx3] <= {u_tag3, sat3_upd(u_r3[2:0], upd_taken)};
                            if (u_prov_pred != u_alt_pred) t3_o_u[u_idx3] <= !u_tage_mispred;
                        end else begin
                            t3_e[u_idx3] <= {u_tag3, sat3_upd(u_r3[2:0], upd_taken)};
                            if (u_prov_pred != u_alt_pred) t3_e_u[u_idx3] <= !u_tage_mispred;
                        end
                    end

                    // 3. TAGE allocation / aging on mispredict
                    if (u_alloc1) begin
                        if (u_odd) begin
                            t1_o_v[u_idx1] <= 1'b1;
                            t1_o_u[u_idx1] <= 1'b0;
                            t1_o[u_idx1]   <= {u_tag1, u_alloc_ctr};
                        end else begin
                            t1_e_v[u_idx1] <= 1'b1;
                            t1_e_u[u_idx1] <= 1'b0;
                            t1_e[u_idx1]   <= {u_tag1, u_alloc_ctr};
                        end
                    end else if (u_alloc2) begin
                        if (u_odd) begin
                            t2_o_v[u_idx2] <= 1'b1;
                            t2_o_u[u_idx2] <= 1'b0;
                            t2_o[u_idx2]   <= {u_tag2, u_alloc_ctr};
                        end else begin
                            t2_e_v[u_idx2] <= 1'b1;
                            t2_e_u[u_idx2] <= 1'b0;
                            t2_e[u_idx2]   <= {u_tag2, u_alloc_ctr};
                        end
                    end else if (u_alloc3) begin
                        if (u_odd) begin
                            t3_o_v[u_idx3] <= 1'b1;
                            t3_o_u[u_idx3] <= 1'b0;
                            t3_o[u_idx3]   <= {u_tag3, u_alloc_ctr};
                        end else begin
                            t3_e_v[u_idx3] <= 1'b1;
                            t3_e_u[u_idx3] <= 1'b0;
                            t3_e[u_idx3]   <= {u_tag3, u_alloc_ctr};
                        end
                    end else if (u_age_longer) begin
                        if (u_odd) begin
                            if (u_prov < 2'd1) t1_o_u[u_idx1] <= 1'b0;
                            if (u_prov < 2'd2) t2_o_u[u_idx2] <= 1'b0;
                            if (u_prov < 2'd3) t3_o_u[u_idx3] <= 1'b0;
                        end else begin
                            if (u_prov < 2'd1) t1_e_u[u_idx1] <= 1'b0;
                            if (u_prov < 2'd2) t2_e_u[u_idx2] <= 1'b0;
                            if (u_prov < 2'd3) t3_e_u[u_idx3] <= 1'b0;
                        end
                    end

                    // 4. Loop Predictor architectural training
                    if (u_lp_hit) begin
                        if (u_odd) begin
                            lp_o_aiter[u_lp_idx] <= u_lp_aiter_next;
                            if (u_lp_same_dir) begin
                                if (u_lp_past != 8'd0 && u_lp_aiter == u_lp_past) begin
                                    lp_o_conf[u_lp_idx] <= 2'd0;
                                    lp_o_past[u_lp_idx] <= 8'd0;
                                end
                            end else begin
                                if (u_lp_aiter >= 8'd2) begin
                                    if (u_lp_aiter == u_lp_past)
                                        lp_o_conf[u_lp_idx] <= (u_lp_conf == 2'd3) ? 2'd3 : (u_lp_conf + 2'd1);
                                    else begin
                                        lp_o_past[u_lp_idx] <= u_lp_aiter;
                                        lp_o_conf[u_lp_idx] <= 2'd1;
                                    end
                                end else begin
                                    lp_o_dir[u_lp_idx]  <= !u_lp_dir;
                                    lp_o_conf[u_lp_idx] <= 2'd0;
                                    lp_o_past[u_lp_idx] <= 8'd0;
                                end
                            end
                        end else begin
                            lp_e_aiter[u_lp_idx] <= u_lp_aiter_next;
                            if (u_lp_same_dir) begin
                                if (u_lp_past != 8'd0 && u_lp_aiter == u_lp_past) begin
                                    lp_e_conf[u_lp_idx] <= 2'd0;
                                    lp_e_past[u_lp_idx] <= 8'd0;
                                end
                            end else begin
                                if (u_lp_aiter >= 8'd2) begin
                                    if (u_lp_aiter == u_lp_past)
                                        lp_e_conf[u_lp_idx] <= (u_lp_conf == 2'd3) ? 2'd3 : (u_lp_conf + 2'd1);
                                    else begin
                                        lp_e_past[u_lp_idx] <= u_lp_aiter;
                                        lp_e_conf[u_lp_idx] <= 2'd1;
                                    end
                                end else begin
                                    lp_e_dir[u_lp_idx]  <= !u_lp_dir;
                                    lp_e_conf[u_lp_idx] <= 2'd0;
                                    lp_e_past[u_lp_idx] <= 8'd0;
                                end
                            end
                        end
                    end else if (u_lp_alloc) begin
                        if (u_odd) begin
                            lp_o_v[u_lp_idx]     <= 1'b1;
                            lp_o_dir[u_lp_idx]   <= upd_taken;
                            lp_o_tag[u_lp_idx]   <= u_lp_tag;
                            lp_o_past[u_lp_idx]  <= 8'd0;
                            lp_o_conf[u_lp_idx]  <= 2'd0;
                            lp_o_aiter[u_lp_idx] <= 8'd1;
                        end else begin
                            lp_e_v[u_lp_idx]     <= 1'b1;
                            lp_e_dir[u_lp_idx]   <= upd_taken;
                            lp_e_tag[u_lp_idx]   <= u_lp_tag;
                            lp_e_past[u_lp_idx]  <= 8'd0;
                            lp_e_conf[u_lp_idx]  <= 2'd0;
                            lp_e_aiter[u_lp_idx] <= 8'd1;
                        end
                    end
                end

                // 5. IJTC update
                if (u_is_ind && (upd_target[1:0] == 2'b00)) begin
                    ijtc_valid[u_ijtc_idx] <= 1'b1;
                    ijtc_tgt[u_ijtc_idx]   <= upd_target[31:2];
                end

                // 6. Banked BTB update
                if (upd_is_br && (upd_target[1:0] == 2'b00)) begin
                    if (!u_odd) begin
                        if (u_e_hit0) begin
                            btb_e_w0[u_btb_idx]  <= u_entry;
                            btb_e_lru[u_btb_idx] <= 1'b1;
                        end else if (u_e_hit1) begin
                            btb_e_w1[u_btb_idx]  <= u_entry;
                            btb_e_lru[u_btb_idx] <= 1'b0;
                        end else if (!u_e_alloc) begin
                            btb_e_v0[u_btb_idx]  <= 1'b1;
                            btb_e_w0[u_btb_idx]  <= u_entry;
                            btb_e_lru[u_btb_idx] <= 1'b1;
                        end else begin
                            btb_e_v1[u_btb_idx]  <= 1'b1;
                            btb_e_w1[u_btb_idx]  <= u_entry;
                            btb_e_lru[u_btb_idx] <= 1'b0;
                        end
                    end else begin
                        if (u_o_hit0) begin
                            btb_o_w0[u_btb_idx]  <= u_entry;
                            btb_o_lru[u_btb_idx] <= 1'b1;
                        end else if (u_o_hit1) begin
                            btb_o_w1[u_btb_idx]  <= u_entry;
                            btb_o_lru[u_btb_idx] <= 1'b0;
                        end else if (!u_o_alloc) begin
                            btb_o_v0[u_btb_idx]  <= 1'b1;
                            btb_o_w0[u_btb_idx]  <= u_entry;
                            btb_o_lru[u_btb_idx] <= 1'b1;
                        end else begin
                            btb_o_v1[u_btb_idx]  <= 1'b1;
                            btb_o_w1[u_btb_idx]  <= u_entry;
                            btb_o_lru[u_btb_idx] <= 1'b0;
                        end
                    end
                end else if (!upd_is_br && upd_pred_taken) begin
                    if (!u_odd) begin
                        if (u_e_hit0) btb_e_v0[u_btb_idx] <= 1'b0;
                        if (u_e_hit1) btb_e_v1[u_btb_idx] <= 1'b0;
                    end else begin
                        if (u_o_hit0) btb_o_v0[u_btb_idx] <= 1'b0;
                        if (u_o_hit1) btb_o_v1[u_btb_idx] <= 1'b0;
                    end
                end
            end
        end
    end
endmodule
