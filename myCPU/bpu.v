// 2-way 256-entry BTB + 512-entry 2-bit bimodal BHT + 16-entry speculative RAS.
module bpu(
    input  wire        clk,
    input  wire        reset,
    // Pre-IF prediction port (combinational)
    input  wire [31:0] pred_pc,
    input  wire        pred_fire,
    input  wire        recover_flush,
    output wire        pred_taken,
    output wire [31:0] pred_target,
    // EX update port (synchronous)
    input  wire        upd_valid,
    input  wire [31:0] upd_pc,
    input  wire        upd_is_br,
    input  wire        upd_is_cond,
    input  wire [1:0]  upd_btype,
    input  wire        upd_taken,
    input  wire [31:0] upd_target,
    input  wire        upd_pred_taken
);
    localparam [1:0] BTYPE_COND   = 2'b00,
                     BTYPE_UNCOND = 2'b01,
                     BTYPE_CALL   = 2'b10,
                     BTYPE_RET    = 2'b11;

    // BTB: 2 ways x 128 sets = 256 entries. Entry = {tag[22:0], btype[1:0], target[31:2]} = 55 bits.
    (* ram_style = "distributed" *) reg [54:0] btb_way0 [0:127];
    (* ram_style = "distributed" *) reg [54:0] btb_way1 [0:127];
    reg [127:0] btb_valid0;
    reg [127:0] btb_valid1;
    reg [127:0] btb_lru;

    // BHT: 512 entries of 2-bit saturating counters (initialized to weakly not-taken 2'b01).
    reg [1:0] bht [0:511];

    // 16-entry Return Address Stack: speculative (Pre-IF) + architectural (EX) for exact recovery.
    reg [29:0] spec_ras [0:15];
    reg [29:0] arch_ras [0:15];
    reg [3:0]  spec_tos;
    reg [3:0]  arch_tos;

    wire [6:0]  p_btb_idx = pred_pc[8:2];
    wire [22:0] p_btb_tag = pred_pc[31:9];
    wire [54:0] p_e0      = btb_way0[p_btb_idx];
    wire [54:0] p_e1      = btb_way1[p_btb_idx];
    wire        p_hit0    = btb_valid0[p_btb_idx] && (p_e0[54:32] == p_btb_tag);
    wire        p_hit1    = btb_valid1[p_btb_idx] && (p_e1[54:32] == p_btb_tag);
    wire        p_hit     = p_hit0 || p_hit1;
    wire [1:0]  p_btype   = p_hit1 ? p_e1[31:30] : p_e0[31:30];
    wire [29:0] p_tgt_hi  = p_hit1 ? p_e1[29:0]  : p_e0[29:0];
    wire        p_is_cond = (p_btype == BTYPE_COND);
    wire        p_is_call = (p_btype == BTYPE_CALL);
    wire        p_is_ret  = (p_btype == BTYPE_RET);

    wire [8:0]  p_bht_idx = pred_pc[10:2];
    wire        p_bht_tkn = bht[p_bht_idx][1];

    assign pred_taken  = (pred_pc[1:0] == 2'b00) && p_hit && (!p_is_cond || p_bht_tkn);
    assign pred_target = p_is_ret ? {spec_ras[spec_tos], 2'b00} : {p_tgt_hi, 2'b00};

    // Update-side BTB lookup (prevents duplicate tags across ways).
    wire [6:0]  u_btb_idx = upd_pc[8:2];
    wire [22:0] u_btb_tag = upd_pc[31:9];
    wire        u_hit0    = btb_valid0[u_btb_idx] && (btb_way0[u_btb_idx][54:32] == u_btb_tag);
    wire        u_hit1    = btb_valid1[u_btb_idx] && (btb_way1[u_btb_idx][54:32] == u_btb_tag);
    wire        alloc_way = !btb_valid0[u_btb_idx] ? 1'b0 :
                            !btb_valid1[u_btb_idx] ? 1'b1 : btb_lru[u_btb_idx];
    wire [54:0] u_entry   = {u_btb_tag, upd_btype, upd_target[31:2]};

    wire [8:0]  u_bht_idx = upd_pc[10:2];
    wire [1:0]  u_bht_cur = bht[u_bht_idx];
    wire [1:0]  u_bht_nxt = upd_taken ?
                            ((u_bht_cur == 2'b11) ? 2'b11 : (u_bht_cur + 2'd1)) :
                            ((u_bht_cur == 2'b00) ? 2'b00 : (u_bht_cur - 2'd1));

    wire [31:0] pred_pc_plus4 = pred_pc + 32'd4;
    wire [31:0] upd_pc_plus4  = upd_pc  + 32'd4;
    wire        arch_push     = upd_valid && (upd_btype == BTYPE_CALL);
    wire        arch_pop      = upd_valid && (upd_btype == BTYPE_RET);
    wire [3:0]  arch_tos_next = arch_push ? (arch_tos + 4'd1) :
                                arch_pop  ? (arch_tos - 4'd1) : arch_tos;

    integer i;
    always @(posedge clk) begin
        if (reset) begin
            btb_valid0 <= 128'b0;
            btb_valid1 <= 128'b0;
            btb_lru    <= 128'b0;
            spec_tos   <= 4'd0;
            arch_tos   <= 4'd0;
            for (i = 0; i < 512; i = i + 1)
                bht[i] <= 2'b01;
            for (i = 0; i < 16; i = i + 1) begin
                spec_ras[i] <= 30'b0;
                arch_ras[i] <= 30'b0;
            end
        end else begin
            // Architectural RAS update (EX)
            if (arch_push) begin
                arch_ras[arch_tos_next] <= upd_pc_plus4[31:2];
                arch_tos <= arch_tos_next;
            end else if (arch_pop) begin
                arch_tos <= arch_tos_next;
            end

            // Speculative RAS update (Pre-IF) or exact recovery on mispredict/flush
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

            // BHT and BTB update (EX)
            if (upd_valid) begin
                if (upd_is_cond)
                    bht[u_bht_idx] <= u_bht_nxt;

                if (upd_is_br && upd_taken && (upd_target[1:0] == 2'b00)) begin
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
