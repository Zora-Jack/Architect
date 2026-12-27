// 2-wide Pre-IF Branch Prediction Unit:
// - Even/Odd banked 2-way 256-entry BTB (zero extra LUTRAMs for 2 simultaneous reads)
// - Even/Odd banked 512-entry Bimodal + 2048-entry Gshare + 512-entry Tournament Chooser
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
    output wire [12:0] pred0_meta,
    output wire        pred1_taken,
    output wire [31:0] pred1_target,
    output wire [12:0] pred1_meta,
    // EX update port (synchronous)
    input  wire        upd_valid,
    input  wire [31:0] upd_pc,
    input  wire        upd_is_br,
    input  wire        upd_is_cond,
    input  wire [2:0]  upd_btype,
    input  wire        upd_taken,
    input  wire [31:0] upd_target,
    input  wire        upd_pred_taken,
    input  wire [12:0] upd_meta
);
    localparam [2:0] BTYPE_COND   = 3'b000,
                     BTYPE_UNCOND = 3'b001,
                     BTYPE_CALL   = 3'b010,
                     BTYPE_RET    = 3'b011,
                     BTYPE_IND    = 3'b100,
                     BTYPE_ICALL  = 3'b101;

    // Even (pc[2]==0) and Odd (pc[2]==1) 2-way x 64-set BTB banks = 256 entries total.
    // Entry = {tag[22:0], btype[2:0], target[31:2]} = 56 bits.
    (* ram_style = "distributed" *) reg [55:0] btb_e_w0 [0:63];
    (* ram_style = "distributed" *) reg [55:0] btb_e_w1 [0:63];
    (* ram_style = "distributed" *) reg [55:0] btb_o_w0 [0:63];
    (* ram_style = "distributed" *) reg [55:0] btb_o_w1 [0:63];
    reg [63:0] btb_e_v0, btb_e_v1, btb_e_lru;
    reg [63:0] btb_o_v0, btb_o_v1, btb_o_lru;

    // Even/Odd banked 512-entry Bimodal + 512-entry Chooser + 2048-entry Gshare.
    reg [1:0] bim_e [0:255];
    reg [1:0] bim_o [0:255];
    reg [1:0] cho_e [0:255];
    reg [1:0] cho_o [0:255];
    (* ram_style = "distributed" *) reg [1:0] gsh_table [0:2047];
    reg [2047:0] gsh_valid;

    // 11-bit Global Branch History Register (speculative, architectural, and post-slot0 backup).
    reg [10:0] spec_ghr;
    reg [10:0] arch_ghr;
    reg [10:0] saved_ghr_s0;

    // 64-entry GHR-indexed Indirect Jump Target Cache (IJTC).
    (* ram_style = "distributed" *) reg [29:0] ijtc_tgt [0:63];
    reg [63:0] ijtc_valid;

    // 16-entry Return Address Stack (speculative, architectural, and post-slot0 TOS backup).
    reg [29:0] spec_ras [0:15];
    reg [29:0] arch_ras [0:15];
    reg [3:0]  spec_tos;
    reg [3:0]  arch_tos;
    reg [3:0]  saved_tos_s0;

    // Same-line second instruction address (only used when pred_pc0[3:2] != 2'd3).
    wire [31:0] pred_pc1 = {pred_pc0[31:4], pred_pc0[3:2] + 2'd1, 2'b00};
    wire        p0_odd   = pred_pc0[2];

    // Even/Odd bank indices: pred_pc0 and pred_pc1 always reside in opposite banks!
    wire [5:0]  e_btb_idx = p0_odd ? pred_pc1[8:3] : pred_pc0[8:3];
    wire [5:0]  o_btb_idx = p0_odd ? pred_pc0[8:3] : pred_pc1[8:3];
    wire [22:0] e_btb_tag = p0_odd ? pred_pc1[31:9] : pred_pc0[31:9];
    wire [22:0] o_btb_tag = p0_odd ? pred_pc0[31:9] : pred_pc1[31:9];

    wire [55:0] e_w0   = btb_e_w0[e_btb_idx];
    wire [55:0] e_w1   = btb_e_w1[e_btb_idx];
    wire        e_hit0 = btb_e_v0[e_btb_idx] && (e_w0[55:33] == e_btb_tag);
    wire        e_hit1 = btb_e_v1[e_btb_idx] && (e_w1[55:33] == e_btb_tag);
    wire        e_hit  = e_hit0 || e_hit1;
    wire [2:0]  e_btype = e_hit1 ? e_w1[32:30] : e_w0[32:30];
    wire [29:0] e_tgt   = e_hit1 ? e_w1[29:0]  : e_w0[29:0];

    wire [55:0] o_w0   = btb_o_w0[o_btb_idx];
    wire [55:0] o_w1   = btb_o_w1[o_btb_idx];
    wire        o_hit0 = btb_o_v0[o_btb_idx] && (o_w0[55:33] == o_btb_tag);
    wire        o_hit1 = btb_o_v1[o_btb_idx] && (o_w1[55:33] == o_btb_tag);
    wire        o_hit  = o_hit0 || o_hit1;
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

    // Banked bimodal & chooser lookup
    wire [7:0]  e_bim_idx = p0_odd ? pred_pc1[10:3] : pred_pc0[10:3];
    wire [7:0]  o_bim_idx = p0_odd ? pred_pc0[10:3] : pred_pc1[10:3];
    wire        e_bim_tkn = bim_e[e_bim_idx][1];
    wire        o_bim_tkn = bim_o[o_bim_idx][1];
    wire        e_use_gsh = cho_e[e_bim_idx][1];
    wire        o_use_gsh = cho_o[o_bim_idx][1];

    wire        p0_bim_tkn = p0_odd ? o_bim_tkn : e_bim_tkn;
    wire        p0_use_gsh = p0_odd ? o_use_gsh : e_use_gsh;
    wire        p1_bim_tkn = p0_odd ? e_bim_tkn : o_bim_tkn;
    wire        p1_use_gsh = p0_odd ? e_use_gsh : o_use_gsh;

    // Slot 0 Gshare & IJTC
    wire [10:0] p0_gsh_idx = pred_pc0[12:2] ^ spec_ghr;
    wire [1:0]  p0_gsh_cnt = gsh_valid[p0_gsh_idx] ? gsh_table[p0_gsh_idx] : 2'b01;
    wire        p0_gsh_tkn = p0_gsh_cnt[1];
    wire        p0_dir_tkn = p0_use_gsh ? p0_gsh_tkn : p0_bim_tkn;
    wire [5:0]  p0_ijtc_idx = pred_pc0[7:2] ^ spec_ghr[5:0];
    wire [29:0] p0_ind_tgt  = ijtc_valid[p0_ijtc_idx] ? ijtc_tgt[p0_ijtc_idx] : p0_tgt_hi;

    assign pred0_taken  = (pred_pc0[1:0] == 2'b00) && p0_hit && (!p0_is_cond || p0_dir_tkn);
    assign pred0_target = p0_is_ret ? {spec_ras[spec_tos], 2'b00} :
                          p0_is_ind ? {p0_ind_tgt, 2'b00} :
                                      {p0_tgt_hi, 2'b00};
    assign pred0_meta   = {spec_ghr, p0_bim_tkn, p0_gsh_tkn};

    // Slot 1 Gshare & IJTC (only used when pred0_taken==0, so slot 0 shifted 0 if cond branch)
    wire [10:0] ghr_for_p1 = (p0_hit && p0_is_cond) ? {spec_ghr[9:0], 1'b0} : spec_ghr;
    wire [10:0] p1_gsh_idx = pred_pc1[12:2] ^ ghr_for_p1;
    wire [1:0]  p1_gsh_cnt = gsh_valid[p1_gsh_idx] ? gsh_table[p1_gsh_idx] : 2'b01;
    wire        p1_gsh_tkn = p1_gsh_cnt[1];
    wire        p1_dir_tkn = p1_use_gsh ? p1_gsh_tkn : p1_bim_tkn;
    wire [5:0]  p1_ijtc_idx = pred_pc1[7:2] ^ ghr_for_p1[5:0];
    wire [29:0] p1_ind_tgt  = ijtc_valid[p1_ijtc_idx] ? ijtc_tgt[p1_ijtc_idx] : p1_tgt_hi;

    assign pred1_taken  = (pred_pc0[1:0] == 2'b00) && p1_hit && (!p1_is_cond || p1_dir_tkn);
    assign pred1_target = p1_is_ret ? {spec_ras[spec_tos], 2'b00} :
                          p1_is_ind ? {p1_ind_tgt, 2'b00} :
                                      {p1_tgt_hi, 2'b00};
    assign pred1_meta   = {ghr_for_p1, p1_bim_tkn, p1_gsh_tkn};

    // --- EX Update ---
    wire [10:0] u_pred_ghr = upd_meta[12:2];
    wire        u_pred_bim = upd_meta[1];
    wire        u_pred_gsh = upd_meta[0];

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

    wire [7:0]  u_bim_idx  = upd_pc[10:3];
    wire [1:0]  u_bim_cur  = u_odd ? bim_o[u_bim_idx] : bim_e[u_bim_idx];
    wire [1:0]  u_bim_nxt  = upd_taken ?
                             ((u_bim_cur == 2'b11) ? 2'b11 : (u_bim_cur + 2'd1)) :
                             ((u_bim_cur == 2'b00) ? 2'b00 : (u_bim_cur - 2'd1));

    wire [10:0] u_gsh_idx  = upd_pc[12:2] ^ u_pred_ghr;
    wire [1:0]  u_gsh_cur  = gsh_valid[u_gsh_idx] ? gsh_table[u_gsh_idx] : 2'b01;
    wire [1:0]  u_gsh_nxt  = upd_taken ?
                             ((u_gsh_cur == 2'b11) ? 2'b11 : (u_gsh_cur + 2'd1)) :
                             ((u_gsh_cur == 2'b00) ? 2'b00 : (u_gsh_cur - 2'd1));

    wire [1:0]  u_cho_cur  = u_odd ? cho_o[u_bim_idx] : cho_e[u_bim_idx];
    wire        u_cho_upd  = (u_pred_bim != u_pred_gsh);
    wire        u_gsh_win  = (u_pred_gsh == upd_taken);
    wire [1:0]  u_cho_nxt  = u_gsh_win ?
                             ((u_cho_cur == 2'b11) ? 2'b11 : (u_cho_cur + 2'd1)) :
                             ((u_cho_cur == 2'b00) ? 2'b00 : (u_cho_cur - 2'd1));

    wire [5:0]  u_ijtc_idx = upd_pc[7:2] ^ u_pred_ghr[5:0];
    wire        u_is_ind   = (upd_btype == BTYPE_IND) || (upd_btype == BTYPE_ICALL);

    wire [31:0] pred_pc0_p4 = pred_pc0 + 32'd4;
    wire [31:0] pred_pc1_p4 = pred_pc1 + 32'd4;
    wire [31:0] upd_pc_p4   = upd_pc   + 32'd4;
    wire        arch_push   = upd_valid && ((upd_btype == BTYPE_CALL) || (upd_btype == BTYPE_ICALL));
    wire        arch_pop    = upd_valid && (upd_btype == BTYPE_RET);
    wire [3:0]  arch_tos_next = arch_push ? (arch_tos + 4'd1) :
                                arch_pop  ? (arch_tos - 4'd1) : arch_tos;
    wire        recover_flush = pipeline_flush || ex_br_mispred;
    wire [10:0] ghr_after_p0  = (p0_hit && p0_is_cond) ? {spec_ghr[9:0], pred0_taken} : spec_ghr;

    integer i;
    always @(posedge clk) begin
        if (reset) begin
            btb_e_v0     <= 64'b0;
            btb_e_v1     <= 64'b0;
            btb_e_lru    <= 64'b0;
            btb_o_v0     <= 64'b0;
            btb_o_v1     <= 64'b0;
            btb_o_lru    <= 64'b0;
            gsh_valid    <= 2048'b0;
            ijtc_valid   <= 64'b0;
            spec_ghr     <= 11'b0;
            arch_ghr     <= 11'b0;
            saved_ghr_s0 <= 11'b0;
            spec_tos     <= 4'd0;
            arch_tos     <= 4'd0;
            saved_tos_s0 <= 4'd0;
            for (i = 0; i < 256; i = i + 1) begin
                bim_e[i] <= 2'b01;
                bim_o[i] <= 2'b01;
                cho_e[i] <= 2'b01;
                cho_o[i] <= 2'b01;
            end
            for (i = 0; i < 16; i = i + 1) begin
                spec_ras[i] <= 30'b0;
                arch_ras[i] <= 30'b0;
            end
        end else begin
            // Architectural GHR update (EX)
            if (upd_valid && upd_is_cond)
                arch_ghr <= {arch_ghr[9:0], upd_taken};

            // Speculative GHR update / rollback / exact recovery
            if (pipeline_flush) begin
                spec_ghr <= arch_ghr;
            end else if (ex_br_mispred) begin
                spec_ghr <= (upd_valid && upd_is_cond) ? {u_pred_ghr[9:0], upd_taken} : u_pred_ghr;
            end else if (undo_second) begin
                spec_ghr <= saved_ghr_s0;
            end else if (pred_fire) begin
                saved_ghr_s0 <= ghr_after_p0;
                if (pred_fire2)
                    spec_ghr <= (p1_hit && p1_is_cond) ? {ghr_after_p0[9:0], pred1_taken} : ghr_after_p0;
                else
                    spec_ghr <= ghr_after_p0;
            end

            // Architectural RAS update (EX)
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
            end else if (undo_second) begin
                spec_tos <= saved_tos_s0;
            end else if (pred_fire) begin
                saved_tos_s0 <= spec_tos;
                if (pred_fire2) begin
                    // pred_fire2 implies !pred0_taken, so slot 0 cannot be a call or ret.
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

            // Direction tables, IJTC, and banked BTB update (EX)
            if (upd_valid) begin
                if (upd_is_cond) begin
                    if (u_odd) bim_o[u_bim_idx] <= u_bim_nxt;
                    else       bim_e[u_bim_idx] <= u_bim_nxt;
                    gsh_valid[u_gsh_idx] <= 1'b1;
                    gsh_table[u_gsh_idx] <= u_gsh_nxt;
                    if (u_cho_upd) begin
                        if (u_odd) cho_o[u_bim_idx] <= u_cho_nxt;
                        else       cho_e[u_bim_idx] <= u_cho_nxt;
                    end
                end

                if (u_is_ind && (upd_target[1:0] == 2'b00)) begin
                    ijtc_valid[u_ijtc_idx] <= 1'b1;
                    ijtc_tgt[u_ijtc_idx]   <= upd_target[31:2];
                end

                if (upd_is_br && (upd_target[1:0] == 2'b00)) begin
                    if (!u_odd) begin
                        if (u_e_hit0) begin
                            btb_e_w0[u_btb_idx] <= u_entry;
                            btb_e_lru[u_btb_idx] <= 1'b1;
                        end else if (u_e_hit1) begin
                            btb_e_w1[u_btb_idx] <= u_entry;
                            btb_e_lru[u_btb_idx] <= 1'b0;
                        end else if (!u_e_alloc) begin
                            btb_e_v0[u_btb_idx] <= 1'b1;
                            btb_e_w0[u_btb_idx] <= u_entry;
                            btb_e_lru[u_btb_idx] <= 1'b1;
                        end else begin
                            btb_e_v1[u_btb_idx] <= 1'b1;
                            btb_e_w1[u_btb_idx] <= u_entry;
                            btb_e_lru[u_btb_idx] <= 1'b0;
                        end
                    end else begin
                        if (u_o_hit0) begin
                            btb_o_w0[u_btb_idx] <= u_entry;
                            btb_o_lru[u_btb_idx] <= 1'b1;
                        end else if (u_o_hit1) begin
                            btb_o_w1[u_btb_idx] <= u_entry;
                            btb_o_lru[u_btb_idx] <= 1'b0;
                        end else if (!u_o_alloc) begin
                            btb_o_v0[u_btb_idx] <= 1'b1;
                            btb_o_w0[u_btb_idx] <= u_entry;
                            btb_o_lru[u_btb_idx] <= 1'b1;
                        end else begin
                            btb_o_v1[u_btb_idx] <= 1'b1;
                            btb_o_w1[u_btb_idx] <= u_entry;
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
