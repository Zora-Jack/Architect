// 2-way 256-entry BTB + 2048-entry Gshare / 512-entry Bimodal tournament BHT
// + 16-entry speculative RAS + 64-entry GHR-indexed Indirect Jump Target Cache (IJTC).
module bpu(
    input  wire        clk,
    input  wire        reset,
    // Pre-IF prediction port (combinational)
    input  wire [31:0] pred_pc,
    input  wire        pred_fire,
    input  wire        pipeline_flush,
    input  wire        ex_br_mispred,
    output wire        pred_taken,
    output wire [31:0] pred_target,
    output wire [12:0] pred_meta,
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

    // BTB: 2 ways x 128 sets = 256 entries. Entry = {tag[22:0], btype[2:0], target[31:2]} = 56 bits.
    (* ram_style = "distributed" *) reg [55:0] btb_way0 [0:127];
    (* ram_style = "distributed" *) reg [55:0] btb_way1 [0:127];
    reg [127:0] btb_valid0;
    reg [127:0] btb_valid1;
    reg [127:0] btb_lru;

    // Tournament conditional direction predictor:
    //   512-entry 2-bit Bimodal + 2048-entry 2-bit Gshare + 512-entry 2-bit Chooser.
    reg [1:0] bim_table [0:511];
    reg [1:0] cho_table [0:511];
    (* ram_style = "distributed" *) reg [1:0] gsh_table [0:2047];
    reg [2047:0] gsh_valid;

    // 11-bit Global Branch History Register (speculative + architectural).
    reg [10:0] spec_ghr;
    reg [10:0] arch_ghr;

    // 64-entry GHR-indexed Indirect Jump Target Cache (IJTC).
    (* ram_style = "distributed" *) reg [29:0] ijtc_tgt [0:63];
    reg [63:0] ijtc_valid;

    // 16-entry Return Address Stack: speculative (Pre-IF) + architectural (EX).
    reg [29:0] spec_ras [0:15];
    reg [29:0] arch_ras [0:15];
    reg [3:0]  spec_tos;
    reg [3:0]  arch_tos;

    // --- Pre-IF Prediction ---
    wire [6:0]  p_btb_idx = pred_pc[8:2];
    wire [22:0] p_btb_tag = pred_pc[31:9];
    wire [55:0] p_e0      = btb_way0[p_btb_idx];
    wire [55:0] p_e1      = btb_way1[p_btb_idx];
    wire        p_hit0    = btb_valid0[p_btb_idx] && (p_e0[55:33] == p_btb_tag);
    wire        p_hit1    = btb_valid1[p_btb_idx] && (p_e1[55:33] == p_btb_tag);
    wire        p_hit     = p_hit0 || p_hit1;
    wire [2:0]  p_btype   = p_hit1 ? p_e1[32:30] : p_e0[32:30];
    wire [29:0] p_tgt_hi  = p_hit1 ? p_e1[29:0]  : p_e0[29:0];
    wire        p_is_cond = (p_btype == BTYPE_COND);
    wire        p_is_call = (p_btype == BTYPE_CALL) || (p_btype == BTYPE_ICALL);
    wire        p_is_ret  = (p_btype == BTYPE_RET);
    wire        p_is_ind  = (p_btype == BTYPE_IND)  || (p_btype == BTYPE_ICALL);

    wire [8:0]  p_bim_idx = pred_pc[10:2];
    wire        p_bim_tkn = bim_table[p_bim_idx][1];
    wire [10:0] p_gsh_idx = pred_pc[12:2] ^ spec_ghr;
    wire [1:0]  p_gsh_cnt = gsh_valid[p_gsh_idx] ? gsh_table[p_gsh_idx] : 2'b01;
    wire        p_gsh_tkn = p_gsh_cnt[1];
    wire        p_use_gsh = cho_table[p_bim_idx][1];
    wire        p_dir_tkn = p_use_gsh ? p_gsh_tkn : p_bim_tkn;

    wire [5:0]  p_ijtc_idx = pred_pc[7:2] ^ spec_ghr[5:0];
    wire [29:0] p_ind_tgt  = ijtc_valid[p_ijtc_idx] ? ijtc_tgt[p_ijtc_idx] : p_tgt_hi;

    assign pred_taken  = (pred_pc[1:0] == 2'b00) && p_hit && (!p_is_cond || p_dir_tkn);
    assign pred_target = p_is_ret ? {spec_ras[spec_tos], 2'b00} :
                         p_is_ind ? {p_ind_tgt, 2'b00} :
                                    {p_tgt_hi, 2'b00};
    assign pred_meta   = {spec_ghr, p_bim_tkn, p_gsh_tkn};

    // --- EX Update ---
    wire [10:0] u_pred_ghr = upd_meta[12:2];
    wire        u_pred_bim = upd_meta[1];
    wire        u_pred_gsh = upd_meta[0];

    wire [6:0]  u_btb_idx = upd_pc[8:2];
    wire [22:0] u_btb_tag = upd_pc[31:9];
    wire        u_hit0    = btb_valid0[u_btb_idx] && (btb_way0[u_btb_idx][55:33] == u_btb_tag);
    wire        u_hit1    = btb_valid1[u_btb_idx] && (btb_way1[u_btb_idx][55:33] == u_btb_tag);
    wire        alloc_way = !btb_valid0[u_btb_idx] ? 1'b0 :
                            !btb_valid1[u_btb_idx] ? 1'b1 : btb_lru[u_btb_idx];
    wire [55:0] u_entry   = {u_btb_tag, upd_btype, upd_target[31:2]};

    wire [8:0]  u_bim_idx = upd_pc[10:2];
    wire [1:0]  u_bim_cur = bim_table[u_bim_idx];
    wire [1:0]  u_bim_nxt = upd_taken ?
                            ((u_bim_cur == 2'b11) ? 2'b11 : (u_bim_cur + 2'd1)) :
                            ((u_bim_cur == 2'b00) ? 2'b00 : (u_bim_cur - 2'd1));

    wire [10:0] u_gsh_idx = upd_pc[12:2] ^ u_pred_ghr;
    wire [1:0]  u_gsh_cur = gsh_valid[u_gsh_idx] ? gsh_table[u_gsh_idx] : 2'b01;
    wire [1:0]  u_gsh_nxt = upd_taken ?
                            ((u_gsh_cur == 2'b11) ? 2'b11 : (u_gsh_cur + 2'd1)) :
                            ((u_gsh_cur == 2'b00) ? 2'b00 : (u_gsh_cur - 2'd1));

    wire [1:0]  u_cho_cur = cho_table[u_bim_idx];
    wire        u_cho_upd = (u_pred_bim != u_pred_gsh);
    wire        u_gsh_win = (u_pred_gsh == upd_taken);
    wire [1:0]  u_cho_nxt = u_gsh_win ?
                            ((u_cho_cur == 2'b11) ? 2'b11 : (u_cho_cur + 2'd1)) :
                            ((u_cho_cur == 2'b00) ? 2'b00 : (u_cho_cur - 2'd1));

    wire [5:0]  u_ijtc_idx = upd_pc[7:2] ^ u_pred_ghr[5:0];
    wire        u_is_ind   = (upd_btype == BTYPE_IND) || (upd_btype == BTYPE_ICALL);

    wire [31:0] pred_pc_plus4 = pred_pc + 32'd4;
    wire [31:0] upd_pc_plus4  = upd_pc  + 32'd4;
    wire        arch_push     = upd_valid && ((upd_btype == BTYPE_CALL) || (upd_btype == BTYPE_ICALL));
    wire        arch_pop      = upd_valid && (upd_btype == BTYPE_RET);
    wire [3:0]  arch_tos_next = arch_push ? (arch_tos + 4'd1) :
                                arch_pop  ? (arch_tos - 4'd1) : arch_tos;
    wire        recover_flush = pipeline_flush || ex_br_mispred;

    integer i;
    always @(posedge clk) begin
        if (reset) begin
            btb_valid0 <= 128'b0;
            btb_valid1 <= 128'b0;
            btb_lru    <= 128'b0;
            gsh_valid  <= 2048'b0;
            ijtc_valid <= 64'b0;
            spec_ghr   <= 11'b0;
            arch_ghr   <= 11'b0;
            spec_tos   <= 4'd0;
            arch_tos   <= 4'd0;
            for (i = 0; i < 512; i = i + 1) begin
                bim_table[i] <= 2'b01;
                cho_table[i] <= 2'b01;
            end
            for (i = 0; i < 16; i = i + 1) begin
                spec_ras[i] <= 30'b0;
                arch_ras[i] <= 30'b0;
            end
        end else begin
            // Architectural GHR update (EX)
            if (upd_valid && upd_is_cond)
                arch_ghr <= {arch_ghr[9:0], upd_taken};

            // Speculative GHR update (Pre-IF) or exact recovery
            if (pipeline_flush)
                spec_ghr <= arch_ghr;
            else if (ex_br_mispred)
                spec_ghr <= (upd_valid && upd_is_cond) ? {u_pred_ghr[9:0], upd_taken} : u_pred_ghr;
            else if (pred_fire && p_hit && p_is_cond)
                spec_ghr <= {spec_ghr[9:0], pred_taken};

            // Architectural RAS update (EX)
            if (arch_push) begin
                arch_ras[arch_tos_next] <= upd_pc_plus4[31:2];
                arch_tos <= arch_tos_next;
            end else if (arch_pop) begin
                arch_tos <= arch_tos_next;
            end

            // Speculative RAS update (Pre-IF) or exact recovery
            if (recover_flush) begin
                spec_tos <= arch_tos_next;
                for (i = 0; i < 16; i = i + 1)
                    spec_ras[i] <= (arch_push && (i[3:0] == arch_tos_next))
                                   ? upd_pc_plus4[31:2] : arch_ras[i];
            end else if (pred_fire && p_hit) begin
                if (p_is_call) begin
                    spec_ras[spec_tos + 4'd1] <= pred_pc_plus4[31:2];
                    spec_tos <= spec_tos + 4'd1;
                end else if (p_is_ret) begin
                    spec_tos <= spec_tos - 4'd1;
                end
            end

            // Direction tables, IJTC, and BTB update (EX)
            if (upd_valid) begin
                if (upd_is_cond) begin
                    bim_table[u_bim_idx] <= u_bim_nxt;
                    gsh_valid[u_gsh_idx] <= 1'b1;
                    gsh_table[u_gsh_idx] <= u_gsh_nxt;
                    if (u_cho_upd)
                        cho_table[u_bim_idx] <= u_cho_nxt;
                end

                if (u_is_ind && (upd_target[1:0] == 2'b00)) begin
                    ijtc_valid[u_ijtc_idx] <= 1'b1;
                    ijtc_tgt[u_ijtc_idx]   <= upd_target[31:2];
                end

                // Allocate/update BTB for all branches (including not-taken cond branches so GHR tracks them).
                if (upd_is_br && (upd_target[1:0] == 2'b00)) begin
                    if (u_hit0) begin
                        btb_way0[u_btb_idx] <= u_entry;
                        btb_lru[u_btb_idx]  <= 1'b1;
                    end else if (u_hit1) begin
                        btb_way1[u_btb_idx] <= u_entry;
                        btb_lru[u_btb_idx]  <= 1'b0;
                    end else if (!alloc_way) begin
                        btb_valid0[u_btb_idx] <= 1'b1;
                        btb_way0[u_btb_idx]   <= u_entry;
                        btb_lru[u_btb_idx]    <= 1'b1;
                    end else begin
                        btb_valid1[u_btb_idx] <= 1'b1;
                        btb_way1[u_btb_idx]   <= u_entry;
                        btb_lru[u_btb_idx]    <= 1'b0;
                    end
                end else if (!upd_is_br && upd_pred_taken) begin
                    if (u_hit0) btb_valid0[u_btb_idx] <= 1'b0;
                    if (u_hit1) btb_valid1[u_btb_idx] <= 1'b0;
                end
            end
        end
    end
endmodule
