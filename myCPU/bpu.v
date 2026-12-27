// 4-Banked Pre-IF Branch Prediction Unit (banks indexed by pc[3:2] = 0..3):
// - Provides up to 4 simultaneous same-line predictions in 1 cycle with zero extra LUTRAMs
// - 4 x (2-way x 32-set) BTB = 256 entries
// - 4 x 128-entry Bimodal base + 3-Table TAGE (4 x 128 = 512 entries each, GHR=8/16/32)
// - 4 x 8-entry Per-PC Loop Predictor = 32 entries (speculative/architectural iter counts)
// - 16-entry speculative/architectural RAS + 64-entry GHR-indexed IJTC
// - Packet rule: at most 1 conditional branch or 1 taken branch per fetch packet so all
//   words share the exact same packet-entry spec_ghr with zero serial lookup delay.
module bpu(
    input  wire        clk,
    input  wire        reset,
    // Pre-IF 4-wide same-line prediction port (starting at pred_pc0)
    input  wire [31:0] pred_pc0,
    input  wire        pred_fire,
    input  wire        pred_uncached,
    input  wire        undo_spec,
    input  wire        pipeline_flush,
    input  wire        ex_br_mispred,
    // Fetch packet plan (1..4 instructions, next_pc, and per-word metadata)
    output wire [2:0]  pkt_cnt,
    output wire [31:0] pkt_next_pc,
    output wire        pkt_has_bpu_upd,
    output wire [1:0]  pkt_bpu_pos,
    output wire        pred0_taken,
    output wire [31:0] pred0_target,
    output wire [36:0] pred0_meta,
    output wire        pred1_taken,
    output wire [31:0] pred1_target,
    output wire [36:0] pred1_meta,
    output wire        pred2_taken,
    output wire [31:0] pred2_target,
    output wire [36:0] pred2_meta,
    output wire        pred3_taken,
    output wire [31:0] pred3_target,
    output wire [36:0] pred3_meta,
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

    // Folded-history TAGE hash functions (7-bit index per 128-entry bank, 8-bit tag)
    function [6:0] hash_idx1;
        input [31:0] pc; input [31:0] g;
        hash_idx1 = pc[10:4] ^ g[6:0] ^ {6'b0, g[7]};
    endfunction
    function [7:0] hash_tag1;
        input [31:0] pc; input [31:0] g;
        hash_tag1 = pc[18:11] ^ g[7:0] ^ {g[6:0], g[7]};
    endfunction
    function [6:0] hash_idx2;
        input [31:0] pc; input [31:0] g;
        hash_idx2 = pc[10:4] ^ g[6:0] ^ g[13:7] ^ {5'b0, g[15:14]};
    endfunction
    function [7:0] hash_tag2;
        input [31:0] pc; input [31:0] g;
        hash_tag2 = pc[18:11] ^ g[7:0] ^ {g[14:8], g[15]};
    endfunction
    function [6:0] hash_idx3;
        input [31:0] pc; input [31:0] g;
        hash_idx3 = pc[10:4] ^ g[6:0] ^ g[13:7] ^ g[20:14] ^ g[27:21] ^ {3'b0, g[31:28]};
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

    // --- 32-bit Global Branch History Register ---
    reg [31:0] spec_ghr;
    reg [31:0] arch_ghr;
    reg [31:0] saved_ghr;

    // --- 64-entry GHR-indexed Indirect Jump Target Cache (IJTC) ---
    (* ram_style = "distributed" *) reg [29:0] ijtc_tgt [0:63];
    reg [63:0] ijtc_valid;

    // --- 16-entry Speculative/Architectural Return Address Stack (RAS) ---
    reg [29:0] spec_ras [0:15];
    reg [29:0] arch_ras [0:15];
    reg [3:0]  spec_tos;
    reg [3:0]  arch_tos;
    reg [3:0]  saved_tos;

    // --- Rollback snapshot for Loop Predictor on partial miss ---
    reg        undo_lp_v;
    reg [1:0]  undo_lp_bank;
    reg [2:0]  undo_lp_idx;
    reg [7:0]  undo_lp_siter;

    // --- 1-Cycle Registered Update Pipeline for Heavy Predictor Tables (BTB/Bimodal/TAGE/IJTC) ---
    // Keeps arch_ghr / arch_ras / loop recovery 0-cycle while cutting EX/MEM/DCache -> TAGE paths.
    reg        r_upd_valid;
    reg [31:0] r_upd_pc;
    reg        r_upd_is_br;
    reg        r_upd_is_cond;
    reg [2:0]  r_upd_btype;
    reg        r_upd_taken;
    reg [31:0] r_upd_target;
    reg        r_upd_pred_taken;
    reg [36:0] r_upd_meta;

    // --- 0-Cycle EX/MEM Update Decode (for GHR/RAS/Loop exact recovery) ---
    wire [31:0] u_pred_ghr  = upd_meta[36:5];
    wire [1:0]  u_bank      = upd_pc[3:2];
    wire [2:0]  u_lp_idx    = upd_pc[6:4];
    wire [9:0]  u_lp_tag    = upd_pc[16:7];
    wire        recover_flush = pipeline_flush || ex_br_mispred;

    // --- 1-Cycle Pipelined Update Decode (for BTB/Bimodal/TAGE/IJTC table writes) ---
    wire [31:0] ru_pred_ghr  = r_upd_meta[36:5];
    wire [1:0]  ru_prov      = r_upd_meta[4:3];
    wire        ru_prov_pred = r_upd_meta[2];
    wire        ru_alt_pred  = r_upd_meta[1];
    wire        ru_lp_used   = r_upd_meta[0];

    wire [1:0]  ru_bank      = r_upd_pc[3:2];
    wire [4:0]  ru_btb_idx   = r_upd_pc[8:4];
    wire [22:0] ru_btb_tag   = r_upd_pc[31:9];
    wire [55:0] ru_entry     = {ru_btb_tag, r_upd_btype, r_upd_target[31:2]};
    wire [6:0]  ru_bim_idx   = r_upd_pc[10:4];
    wire [6:0]  ru_idx1      = hash_idx1(r_upd_pc, ru_pred_ghr);
    wire [7:0]  ru_tag1      = hash_tag1(r_upd_pc, ru_pred_ghr);
    wire [6:0]  ru_idx2      = hash_idx2(r_upd_pc, ru_pred_ghr);
    wire [7:0]  ru_tag2      = hash_tag2(r_upd_pc, ru_pred_ghr);
    wire [6:0]  ru_idx3      = hash_idx3(r_upd_pc, ru_pred_ghr);
    wire [7:0]  ru_tag3      = hash_tag3(r_upd_pc, ru_pred_ghr);
    wire        ru_tage_mp   = (ru_prov_pred != r_upd_taken);
    wire        ru_need_alloc = ru_tage_mp && !ru_lp_used && (ru_prov < 2'd3);
    wire [2:0]  ru_alloc_ctr = r_upd_taken ? 3'b100 : 3'b011;
    wire [5:0]  ru_ijtc_idx  = r_upd_pc[7:2] ^ ru_pred_ghr[5:0];
    wire        ru_is_ind    = (r_upd_btype == BTYPE_IND) || (r_upd_btype == BTYPE_ICALL);

    // --- 4 Parallel Same-Line Predictor Banks (Bank k handles pc[3:2] == k) ---
    wire [3:0]  bk_hit;
    wire [2:0]  bk_btype    [0:3];
    wire [29:0] bk_tgt_hi   [0:3];
    wire [3:0]  bk_is_cond;
    wire [3:0]  bk_is_call;
    wire [3:0]  bk_is_ret;
    wire [3:0]  bk_is_ind;
    wire [1:0]  bk_prov     [0:3];
    wire [3:0]  bk_tage_pred;
    wire [3:0]  bk_alt_pred;
    wire [3:0]  bk_lp_hit;
    wire [3:0]  bk_lp_use;
    wire [3:0]  bk_lp_dir;
    wire [7:0]  bk_lp_siter [0:3];
    wire [3:0]  bk_dir_tkn;
    wire [3:0]  bk_taken;
    wire [31:0] bk_target   [0:3];
    wire [36:0] bk_meta     [0:3];

    // Packet-selected single speculative branch update signals (resolved below after bank lookup)
    wire        pkt_cond_upd;
    wire [1:0]  pkt_cond_bank;
    wire        pkt_cond_tkn;

    wire [31:0] line_base_pc = {pred_pc0[31:4], 4'b0000};
    wire [4:0]  p_btb_idx    = pred_pc0[8:4];
    wire [22:0] p_btb_tag    = pred_pc0[31:9];
    wire [6:0]  p_bim_idx    = pred_pc0[10:4];
    wire [6:0]  p_idx1       = hash_idx1(line_base_pc, spec_ghr);
    wire [7:0]  p_tag1       = hash_tag1(line_base_pc, spec_ghr);
    wire [6:0]  p_idx2       = hash_idx2(line_base_pc, spec_ghr);
    wire [7:0]  p_tag2       = hash_tag2(line_base_pc, spec_ghr);
    wire [6:0]  p_idx3       = hash_idx3(line_base_pc, spec_ghr);
    wire [7:0]  p_tag3       = hash_tag3(line_base_pc, spec_ghr);
    wire [2:0]  p_lp_idx     = pred_pc0[6:4];
    wire [9:0]  p_lp_tag     = pred_pc0[16:7];

    genvar b;
    generate
        for (b = 0; b < 4; b = b + 1) begin : gen_bank
            localparam [1:0] BK = b;

            // BTB: 2-way x 32 sets (56 bits)
            (* ram_style = "distributed" *) reg [55:0] btb_w0 [0:31];
            (* ram_style = "distributed" *) reg [55:0] btb_w1 [0:31];
            reg [31:0] btb_v0, btb_v1, btb_lru;

            // Base Bimodal: 128 entries
            reg [1:0] bim [0:127];

            // 3-Table TAGE: 128 entries each ({tag[7:0], ctr[2:0]} = 11 bits)
            (* ram_style = "distributed" *) reg [10:0] t1 [0:127];
            (* ram_style = "distributed" *) reg [10:0] t2 [0:127];
            (* ram_style = "distributed" *) reg [10:0] t3 [0:127];
            reg [127:0] t1_v, t2_v, t3_v;
            reg [127:0] t1_u, t2_u, t3_u;

            // Loop Predictor: 8 entries
            reg [7:0] lp_v, lp_dir;
            reg [9:0] lp_tag   [0:7];
            reg [7:0] lp_past  [0:7];
            reg [1:0] lp_conf  [0:7];
            reg [7:0] lp_siter [0:7];
            reg [7:0] lp_aiter [0:7];

            // --- Parallel Pre-IF Lookup for Bank BK ---
            wire [55:0] bw0   = btb_w0[p_btb_idx];
            wire [55:0] bw1   = btb_w1[p_btb_idx];
            wire        bhit0 = btb_v0[p_btb_idx] && (bw0[55:33] == p_btb_tag);
            wire        bhit1 = btb_v1[p_btb_idx] && (bw1[55:33] == p_btb_tag);
            assign bk_hit[b]     = bhit0 || bhit1;
            assign bk_btype[b]   = bhit1 ? bw1[32:30] : bw0[32:30];
            assign bk_tgt_hi[b]  = bhit1 ? bw1[29:0]  : bw0[29:0];
            assign bk_is_cond[b] = (bk_btype[b] == BTYPE_COND);
            assign bk_is_call[b] = (bk_btype[b] == BTYPE_CALL) || (bk_btype[b] == BTYPE_ICALL);
            assign bk_is_ret[b]  = (bk_btype[b] == BTYPE_RET);
            assign bk_is_ind[b]  = (bk_btype[b] == BTYPE_IND)  || (bk_btype[b] == BTYPE_ICALL);

            wire        p_bim  = bim[p_bim_idx][1];
            wire [10:0] pr1    = t1[p_idx1];
            wire        ph1    = t1_v[p_idx1] && (pr1[10:3] == p_tag1);
            wire        pp1    = pr1[2];
            wire [10:0] pr2    = t2[p_idx2];
            wire        ph2    = t2_v[p_idx2] && (pr2[10:3] == p_tag2);
            wire        pp2    = pr2[2];
            wire [10:0] pr3    = t3[p_idx3];
            wire        ph3    = t3_v[p_idx3] && (pr3[10:3] == p_tag3);
            wire        pp3    = pr3[2];

            assign bk_prov[b]      = ph3 ? 2'd3 : ph2 ? 2'd2 : ph1 ? 2'd1 : 2'd0;
            assign bk_tage_pred[b] = ph3 ? pp3  : ph2 ? pp2  : ph1 ? pp1  : p_bim;
            assign bk_alt_pred[b]  = ph3 ? (ph2 ? pp2 : ph1 ? pp1 : p_bim) :
                                     ph2 ? (ph1 ? pp1 : p_bim) : p_bim;

            assign bk_lp_hit[b]   = lp_v[p_lp_idx] && (lp_tag[p_lp_idx] == p_lp_tag);
            assign bk_lp_use[b]   = bk_lp_hit[b] && (lp_conf[p_lp_idx] >= 2'd2) && (lp_past[p_lp_idx] >= 8'd2);
            assign bk_lp_dir[b]   = lp_dir[p_lp_idx];
            assign bk_lp_siter[b] = lp_siter[p_lp_idx];
            wire   lp_exit        = (lp_siter[p_lp_idx] == lp_past[p_lp_idx]);
            wire   lp_pred        = lp_exit ? !lp_dir[p_lp_idx] : lp_dir[p_lp_idx];

            assign bk_dir_tkn[b]  = bk_lp_use[b] ? lp_pred : bk_tage_pred[b];
            assign bk_taken[b]    = (pred_pc0[1:0] == 2'b00) && bk_hit[b] && (!bk_is_cond[b] || bk_dir_tkn[b]);

            wire [5:0]  ij_idx    = {pred_pc0[7:4], BK} ^ spec_ghr[5:0];
            wire [29:0] ind_tgt   = ijtc_valid[ij_idx] ? ijtc_tgt[ij_idx] : bk_tgt_hi[b];
            assign bk_target[b]   = bk_is_ret[b] ? {spec_ras[spec_tos], 2'b00} :
                                    bk_is_ind[b] ? {ind_tgt, 2'b00} :
                                                   {bk_tgt_hi[b], 2'b00};
            assign bk_meta[b]     = {spec_ghr, bk_prov[b], bk_tage_pred[b], bk_alt_pred[b], bk_lp_use[b]};

            // --- Bank-local Update Decode (0-cycle Loop; 1-cycle pipelined BTB/Bimodal/TAGE) ---
            wire        u_this    = upd_valid && (u_bank == BK);
            wire        ru_this   = r_upd_valid && (ru_bank == BK);
            wire        u_bhit0   = btb_v0[ru_btb_idx] && (btb_w0[ru_btb_idx][55:33] == ru_btb_tag);
            wire        u_bhit1   = btb_v1[ru_btb_idx] && (btb_w1[ru_btb_idx][55:33] == ru_btb_tag);
            wire        u_balloc  = !btb_v0[ru_btb_idx] ? 1'b0 :
                                    !btb_v1[ru_btb_idx] ? 1'b1 : btb_lru[ru_btb_idx];

            wire [1:0]  ub_cur    = bim[ru_bim_idx];
            wire [1:0]  ub_nxt    = r_upd_taken ? ((ub_cur == 2'b11) ? 2'b11 : (ub_cur + 2'd1)) :
                                                  ((ub_cur == 2'b00) ? 2'b00 : (ub_cur - 2'd1));

            wire [10:0] ur1       = t1[ru_idx1];
            wire        uh1       = t1_v[ru_idx1] && (ur1[10:3] == ru_tag1);
            wire [10:0] ur2       = t2[ru_idx2];
            wire        uh2       = t2_v[ru_idx2] && (ur2[10:3] == ru_tag2);
            wire [10:0] ur3       = t3[ru_idx3];
            wire        uh3       = t3_v[ru_idx3] && (ur3[10:3] == ru_tag3);

            wire        ue1       = (ru_prov < 2'd1) && (!t1_v[ru_idx1] || !t1_u[ru_idx1]);
            wire        ue2       = (ru_prov < 2'd2) && (!t2_v[ru_idx2] || !t2_u[ru_idx2]);
            wire        ue3       = (ru_prov < 2'd3) && (!t3_v[ru_idx3] || !t3_u[ru_idx3]);

            wire        ul_hit    = lp_v[u_lp_idx] && (lp_tag[u_lp_idx] == u_lp_tag);
            wire        ul_alloc  = !ul_hit && (!lp_v[u_lp_idx] || (lp_conf[u_lp_idx] == 2'd0));
            wire        ul_same   = (upd_taken == lp_dir[u_lp_idx]);
            wire [7:0]  ul_inc    = (lp_aiter[u_lp_idx] == 8'hff) ? 8'hff : (lp_aiter[u_lp_idx] + 8'd1);
            wire [7:0]  ul_anext  = ul_hit ? (ul_same ? ul_inc : 8'd0) :
                                    ul_alloc ? 8'd1 : lp_aiter[u_lp_idx];

            wire [7:0]  p_siter_nxt = (pkt_cond_tkn == lp_dir[p_lp_idx]) ?
                                      ((lp_siter[p_lp_idx] == 8'hff) ? 8'hff : (lp_siter[p_lp_idx] + 8'd1)) :
                                      8'd0;

            integer k;
            always @(posedge clk) begin
                if (reset) begin
                    btb_v0  <= 32'b0;
                    btb_v1  <= 32'b0;
                    btb_lru <= 32'b0;
                    t1_v    <= 128'b0;
                    t2_v    <= 128'b0;
                    t3_v    <= 128'b0;
                    t1_u    <= 128'b0;
                    t2_u    <= 128'b0;
                    t3_u    <= 128'b0;
                    lp_v    <= 8'b0;
                    lp_dir  <= 8'b0;
                    for (k = 0; k < 128; k = k + 1)
                        bim[k] <= 2'b01;
                    for (k = 0; k < 8; k = k + 1) begin
                        lp_tag[k]   <= 10'b0;
                        lp_past[k]  <= 8'b0;
                        lp_conf[k]  <= 2'b0;
                        lp_siter[k] <= 8'b0;
                        lp_aiter[k] <= 8'b0;
                    end
                end else begin
                    // Loop Predictor speculative iter tracking / recovery
                    if (recover_flush) begin
                        for (k = 0; k < 8; k = k + 1)
                            lp_siter[k] <= (u_this && upd_is_cond && (k[2:0] == u_lp_idx))
                                           ? ul_anext : lp_aiter[k];
                    end else if (undo_spec) begin
                        if (undo_lp_v && (undo_lp_bank == BK))
                            lp_siter[undo_lp_idx] <= undo_lp_siter;
                    end else if (pred_fire && pkt_cond_upd && (pkt_cond_bank == BK) && bk_lp_hit[b]) begin
                        lp_siter[p_lp_idx] <= p_siter_nxt;
                    end

                    // Architectural Loop Predictor training (0-cycle to stay exact with lp_siter recovery)
                    if (u_this && upd_is_cond) begin
                        if (ul_hit) begin
                            lp_aiter[u_lp_idx] <= ul_anext;
                            if (ul_same) begin
                                if (lp_past[u_lp_idx] != 8'd0 && lp_aiter[u_lp_idx] == lp_past[u_lp_idx]) begin
                                    lp_conf[u_lp_idx] <= 2'd0;
                                    lp_past[u_lp_idx] <= 8'd0;
                                end
                            end else begin
                                if (lp_aiter[u_lp_idx] >= 8'd2) begin
                                    if (lp_aiter[u_lp_idx] == lp_past[u_lp_idx])
                                        lp_conf[u_lp_idx] <= (lp_conf[u_lp_idx] == 2'd3) ? 2'd3 : (lp_conf[u_lp_idx] + 2'd1);
                                    else begin
                                        lp_past[u_lp_idx] <= lp_aiter[u_lp_idx];
                                        lp_conf[u_lp_idx] <= 2'd1;
                                    end
                                end else begin
                                    lp_dir[u_lp_idx]  <= !lp_dir[u_lp_idx];
                                    lp_conf[u_lp_idx] <= 2'd0;
                                    lp_past[u_lp_idx] <= 8'd0;
                                end
                            end
                        end else if (ul_alloc) begin
                            lp_v[u_lp_idx]     <= 1'b1;
                            lp_dir[u_lp_idx]   <= upd_taken;
                            lp_tag[u_lp_idx]   <= u_lp_tag;
                            lp_past[u_lp_idx]  <= 8'd0;
                            lp_conf[u_lp_idx]  <= 2'd0;
                            lp_aiter[u_lp_idx] <= 8'd1;
                        end
                    end

                    // Pipelined bank updates (Bimodal, TAGE, BTB) from 1-cycle registered r_upd_*
                    if (ru_this) begin
                        if (r_upd_is_cond) begin
                            if (ru_prov == 2'd0)
                                bim[ru_bim_idx] <= ub_nxt;

                            if (ru_prov == 2'd1 && uh1) begin
                                t1[ru_idx1] <= {ru_tag1, sat3_upd(ur1[2:0], r_upd_taken)};
                                if (ru_prov_pred != ru_alt_pred) t1_u[ru_idx1] <= !ru_tage_mp;
                            end else if (ru_prov == 2'd2 && uh2) begin
                                t2[ru_idx2] <= {ru_tag2, sat3_upd(ur2[2:0], r_upd_taken)};
                                if (ru_prov_pred != ru_alt_pred) t2_u[ru_idx2] <= !ru_tage_mp;
                            end else if (ru_prov == 2'd3 && uh3) begin
                                t3[ru_idx3] <= {ru_tag3, sat3_upd(ur3[2:0], r_upd_taken)};
                                if (ru_prov_pred != ru_alt_pred) t3_u[ru_idx3] <= !ru_tage_mp;
                            end

                            if (ru_need_alloc) begin
                                if (ue1) begin
                                    t1_v[ru_idx1] <= 1'b1;
                                    t1_u[ru_idx1] <= 1'b0;
                                    t1[ru_idx1]   <= {ru_tag1, ru_alloc_ctr};
                                end else if (ue2) begin
                                    t2_v[ru_idx2] <= 1'b1;
                                    t2_u[ru_idx2] <= 1'b0;
                                    t2[ru_idx2]   <= {ru_tag2, ru_alloc_ctr};
                                end else if (ue3) begin
                                    t3_v[ru_idx3] <= 1'b1;
                                    t3_u[ru_idx3] <= 1'b0;
                                    t3[ru_idx3]   <= {ru_tag3, ru_alloc_ctr};
                                end else begin
                                    if (ru_prov < 2'd1) t1_u[ru_idx1] <= 1'b0;
                                    if (ru_prov < 2'd2) t2_u[ru_idx2] <= 1'b0;
                                    if (ru_prov < 2'd3) t3_u[ru_idx3] <= 1'b0;
                                end
                            end
                        end

                        if (r_upd_is_br && (r_upd_target[1:0] == 2'b00)) begin
                            if (u_bhit0) begin
                                btb_w0[ru_btb_idx]  <= ru_entry;
                                btb_lru[ru_btb_idx] <= 1'b1;
                            end else if (u_bhit1) begin
                                btb_w1[ru_btb_idx]  <= ru_entry;
                                btb_lru[ru_btb_idx] <= 1'b0;
                            end else if (!u_balloc) begin
                                btb_v0[ru_btb_idx]  <= 1'b1;
                                btb_w0[ru_btb_idx]  <= ru_entry;
                                btb_lru[ru_btb_idx] <= 1'b1;
                            end else begin
                                btb_v1[ru_btb_idx]  <= 1'b1;
                                btb_w1[ru_btb_idx]  <= ru_entry;
                                btb_lru[ru_btb_idx] <= 1'b0;
                            end
                        end else if (!r_upd_is_br && r_upd_pred_taken) begin
                            if (u_bhit0) btb_v0[ru_btb_idx] <= 1'b0;
                            if (u_bhit1) btb_v1[ru_btb_idx] <= 1'b0;
                        end
                    end
                end
            end
        end
    endgenerate

    // --- Rotate Bank Outputs to Fetch-Order Positions 0..3 (starting at bank0 = pred_pc0[3:2]) ---
    wire [1:0] b0 = pred_pc0[3:2];
    wire [1:0] b1 = b0 + 2'd1;
    wire [1:0] b2 = b0 + 2'd2;
    wire [1:0] b3 = b0 + 2'd3;

    wire [2:0] max_line_cnt = pred_uncached ? 3'd1 : (3'd4 - {1'b0, b0});

    wire w0_tkn  = bk_taken[b0];
    wire w1_tkn  = bk_taken[b1];
    wire w2_tkn  = bk_taken[b2];
    wire w3_tkn  = bk_taken[b3];

    wire w0_cond = bk_hit[b0] && bk_is_cond[b0];
    wire w1_cond = bk_hit[b1] && bk_is_cond[b1];
    wire w2_cond = bk_hit[b2] && bk_is_cond[b2];
    wire w3_cond = bk_hit[b3] && bk_is_cond[b3];
    wire w1_spec = w1_cond || (w1_tkn && (bk_is_call[b1] || bk_is_ret[b1]));
    wire w2_spec = w2_cond || (w2_tkn && (bk_is_call[b2] || bk_is_ret[b2]));
    wire w3_spec = w3_cond || (w3_tkn && (bk_is_call[b3] || bk_is_ret[b3]));

    // Packet stops AFTER the first taken branch OR BEFORE a 2nd spec-mutating branch
    // (<= 1 cond branch or call/ret per packet for exact single-cycle GHR/RAS/Loop rollback).
    wire stop_after_0 = (max_line_cnt == 3'd1) || w0_tkn || (w0_cond && w1_spec);
    wire seen_c_01    = w0_cond || w1_cond;
    wire stop_after_1 = (max_line_cnt == 3'd2) || w1_tkn || (seen_c_01 && w2_spec);
    wire seen_c_012   = seen_c_01 || w2_cond;
    wire stop_after_2 = (max_line_cnt == 3'd3) || w2_tkn || (seen_c_012 && w3_spec);

    assign pkt_cnt = stop_after_0 ? 3'd1 :
                     stop_after_1 ? 3'd2 :
                     stop_after_2 ? 3'd3 : 3'd4;

    wire taken_at_0 = w0_tkn;
    wire taken_at_1 = !stop_after_0 && w1_tkn;
    wire taken_at_2 = !stop_after_0 && !stop_after_1 && w2_tkn;
    wire taken_at_3 = !stop_after_0 && !stop_after_1 && !stop_after_2 && w3_tkn;

    wire [31:0] seq_next_pc = pred_pc0 + {27'b0, pkt_cnt, 2'b00};
    assign pkt_next_pc = taken_at_0 ? bk_target[b0] :
                         taken_at_1 ? bk_target[b1] :
                         taken_at_2 ? bk_target[b2] :
                         taken_at_3 ? bk_target[b3] : seq_next_pc;

    assign pred0_taken  = w0_tkn;
    assign pred0_target = bk_target[b0];
    assign pred0_meta   = bk_meta[b0];
    assign pred1_taken  = w1_tkn;
    assign pred1_target = bk_target[b1];
    assign pred1_meta   = bk_meta[b1];
    assign pred2_taken  = w2_tkn;
    assign pred2_target = bk_target[b2];
    assign pred2_meta   = bk_meta[b2];
    assign pred3_taken  = w3_tkn;
    assign pred3_target = bk_target[b3];
    assign pred3_meta   = bk_meta[b3];

    // Identify the at-most-1 branch in this fetch packet that mutates speculative GHR / RAS / Loop
    wire cond_at_0 = w0_cond;
    wire cond_at_1 = !stop_after_0 && w1_cond;
    wire cond_at_2 = !stop_after_0 && !stop_after_1 && w2_cond;
    wire cond_at_3 = !stop_after_0 && !stop_after_1 && !stop_after_2 && w3_cond;

    assign pkt_cond_upd  = cond_at_0 || cond_at_1 || cond_at_2 || cond_at_3;
    assign pkt_cond_bank = cond_at_0 ? b0 : cond_at_1 ? b1 : cond_at_2 ? b2 : b3;
    assign pkt_cond_tkn  = cond_at_0 ? w0_tkn : cond_at_1 ? w1_tkn : cond_at_2 ? w2_tkn : w3_tkn;
    wire [1:0] pkt_cond_pos = cond_at_0 ? 2'd0 : cond_at_1 ? 2'd1 : cond_at_2 ? 2'd2 : 2'd3;

    wire [1:0] pkt_tkn_bank = taken_at_0 ? b0 : taken_at_1 ? b1 : taken_at_2 ? b2 : b3;
    wire [1:0] pkt_tkn_pos  = taken_at_0 ? 2'd0 : taken_at_1 ? 2'd1 : taken_at_2 ? 2'd2 : 2'd3;
    wire       pkt_any_tkn  = taken_at_0 || taken_at_1 || taken_at_2 || taken_at_3;
    wire       pkt_ras_call = pkt_any_tkn && bk_is_call[pkt_tkn_bank];
    wire       pkt_ras_ret  = pkt_any_tkn && bk_is_ret[pkt_tkn_bank];
    wire [31:0] pkt_call_ret_pc = pred_pc0 + {27'b0, {1'b0, pkt_tkn_pos} + 3'd1, 2'b00};

    // Note: if a packet has a cond branch (NT) AND a later call/ret, both mutate spec state;
    // recording the EARLIER position (cond_pos if cond else tkn_pos) ensures undo_spec fires
    // if either was dropped by a partial miss. Wait: if cond was kept (pos < rdata_cnt) and call
    // was dropped, stop packet before call/ret after cond too so at most 1 spec-mutating branch exists!
    // Even simpler: stop_after already guarantees taken call/ret is at the END; if we only need
    // exact rollback, notice if cond_at_0 (NT) and call_at_2 -> call_at_2 is dropped on rdata_cnt==1
    // (where cond_at_0 IS kept!). To keep 100% exact rollback, stop before any call/ret after a cond branch!
    assign pkt_has_bpu_upd = pkt_cond_upd || pkt_ras_call || pkt_ras_ret;
    assign pkt_bpu_pos     = pkt_cond_upd ? pkt_cond_pos : pkt_tkn_pos;

    wire [31:0] upd_pc_p4     = upd_pc + 32'd4;
    wire        arch_push     = upd_valid && ((upd_btype == BTYPE_CALL) || (upd_btype == BTYPE_ICALL));
    wire        arch_pop      = upd_valid && (upd_btype == BTYPE_RET);
    wire [3:0]  arch_tos_next = arch_push ? (arch_tos + 4'd1) :
                                arch_pop  ? (arch_tos - 4'd1) : arch_tos;

    integer i;
    always @(posedge clk) begin
        if (reset) begin
            r_upd_valid      <= 1'b0;
            r_upd_pc         <= 32'b0;
            r_upd_is_br      <= 1'b0;
            r_upd_is_cond    <= 1'b0;
            r_upd_btype      <= 3'b0;
            r_upd_taken      <= 1'b0;
            r_upd_target     <= 32'b0;
            r_upd_pred_taken <= 1'b0;
            r_upd_meta       <= 37'b0;
            ijtc_valid       <= 64'b0;
            spec_ghr      <= 32'b0;
            arch_ghr      <= 32'b0;
            saved_ghr     <= 32'b0;
            spec_tos      <= 4'd0;
            arch_tos      <= 4'd0;
            saved_tos     <= 4'd0;
            undo_lp_v     <= 1'b0;
            undo_lp_bank  <= 2'd0;
            undo_lp_idx   <= 3'd0;
            undo_lp_siter <= 8'd0;
            for (i = 0; i < 16; i = i + 1) begin
                spec_ras[i] <= 30'b0;
                arch_ras[i] <= 30'b0;
            end
        end else begin
            // Architectural GHR update
            if (upd_valid && upd_is_cond)
                arch_ghr <= {arch_ghr[30:0], upd_taken};

            // Speculative GHR update / rollback / exact recovery
            if (pipeline_flush) begin
                spec_ghr <= arch_ghr;
            end else if (ex_br_mispred) begin
                spec_ghr <= (upd_valid && upd_is_cond) ? {u_pred_ghr[30:0], upd_taken} : u_pred_ghr;
            end else if (undo_spec) begin
                spec_ghr <= saved_ghr;
            end else if (pred_fire) begin
                saved_ghr <= spec_ghr;
                if (pkt_cond_upd)
                    spec_ghr <= {spec_ghr[30:0], pkt_cond_tkn};
            end

            // Loop rollback snapshot
            if (recover_flush || undo_spec) begin
                undo_lp_v <= 1'b0;
            end else if (pred_fire) begin
                if (pkt_cond_upd && bk_lp_hit[pkt_cond_bank]) begin
                    undo_lp_v     <= 1'b1;
                    undo_lp_bank  <= pkt_cond_bank;
                    undo_lp_idx   <= p_lp_idx;
                    undo_lp_siter <= bk_lp_siter[pkt_cond_bank];
                end else begin
                    undo_lp_v <= 1'b0;
                end
            end

            // Architectural RAS update
            if (arch_push) begin
                arch_ras[arch_tos_next] <= upd_pc_p4[31:2];
                arch_tos <= arch_tos_next;
            end else if (arch_pop) begin
                arch_tos <= arch_tos_next;
            end

            // Speculative RAS update / rollback / exact recovery
            if (recover_flush) begin
                spec_tos <= arch_tos_next;
                for (i = 0; i < 16; i = i + 1)
                    spec_ras[i] <= (arch_push && (i[3:0] == arch_tos_next))
                                   ? upd_pc_p4[31:2] : arch_ras[i];
            end else if (undo_spec) begin
                spec_tos <= saved_tos;
            end else if (pred_fire) begin
                saved_tos <= spec_tos;
                if (pkt_ras_call) begin
                    spec_ras[spec_tos + 4'd1] <= pkt_call_ret_pc[31:2];
                    spec_tos <= spec_tos + 4'd1;
                end else if (pkt_ras_ret) begin
                    spec_tos <= spec_tos - 4'd1;
                end
            end

            // Pipeline BPU table update inputs by 1 cycle
            r_upd_valid <= upd_valid;
            if (upd_valid) begin
                r_upd_pc         <= upd_pc;
                r_upd_is_br      <= upd_is_br;
                r_upd_is_cond    <= upd_is_cond;
                r_upd_btype      <= upd_btype;
                r_upd_taken      <= upd_taken;
                r_upd_target     <= upd_target;
                r_upd_pred_taken <= upd_pred_taken;
                r_upd_meta       <= upd_meta;
            end

            // IJTC pipelined architectural update
            if (r_upd_valid && ru_is_ind && (r_upd_target[1:0] == 2'b00)) begin
                ijtc_valid[ru_ijtc_idx] <= 1'b1;
                ijtc_tgt[ru_ijtc_idx]   <= r_upd_target[31:2];
            end
        end
    end
endmodule
