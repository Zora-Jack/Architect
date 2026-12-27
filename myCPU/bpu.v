// 2-way 256-entry BTB + 512-entry 2-bit bimodal BHT for 1-cycle Pre-IF prediction.
module bpu(
    input  wire        clk,
    input  wire        reset,
    // Pre-IF prediction port (combinational)
    input  wire [31:0] pred_pc,
    output wire        pred_taken,
    output wire [31:0] pred_target,
    // EX update port (synchronous)
    input  wire        upd_valid,
    input  wire [31:0] upd_pc,
    input  wire        upd_is_br,
    input  wire        upd_is_cond,
    input  wire        upd_is_uncond,
    input  wire        upd_taken,
    input  wire [31:0] upd_target,
    input  wire        upd_pred_taken
);
    // BTB: 2 ways x 128 sets = 256 entries. Entry = {tag[22:0], uncond, target[31:2]} = 54 bits.
    (* ram_style = "distributed" *) reg [53:0] btb_way0 [0:127];
    (* ram_style = "distributed" *) reg [53:0] btb_way1 [0:127];
    reg [127:0] btb_valid0;
    reg [127:0] btb_valid1;
    reg [127:0] btb_lru;

    // BHT: 512 entries of 2-bit saturating counters (initialized to weakly not-taken 2'b01).
    reg [1:0] bht [0:511];

    wire [6:0]  p_btb_idx = pred_pc[8:2];
    wire [22:0] p_btb_tag = pred_pc[31:9];
    wire [53:0] p_e0      = btb_way0[p_btb_idx];
    wire [53:0] p_e1      = btb_way1[p_btb_idx];
    wire        p_hit0    = btb_valid0[p_btb_idx] && (p_e0[53:31] == p_btb_tag);
    wire        p_hit1    = btb_valid1[p_btb_idx] && (p_e1[53:31] == p_btb_tag);
    wire        p_hit     = p_hit0 || p_hit1;
    wire        p_uncond  = p_hit1 ? p_e1[30]   : p_e0[30];
    wire [29:0] p_tgt_hi  = p_hit1 ? p_e1[29:0] : p_e0[29:0];

    wire [8:0]  p_bht_idx = pred_pc[10:2];
    wire        p_bht_tkn = bht[p_bht_idx][1];

    assign pred_taken  = (pred_pc[1:0] == 2'b00) && p_hit && (p_uncond || p_bht_tkn);
    assign pred_target = {p_tgt_hi, 2'b00};

    // Update-side BTB lookup (prevents duplicate tags across ways).
    wire [6:0]  u_btb_idx = upd_pc[8:2];
    wire [22:0] u_btb_tag = upd_pc[31:9];
    wire        u_hit0    = btb_valid0[u_btb_idx] && (btb_way0[u_btb_idx][53:31] == u_btb_tag);
    wire        u_hit1    = btb_valid1[u_btb_idx] && (btb_way1[u_btb_idx][53:31] == u_btb_tag);
    wire        alloc_way = !btb_valid0[u_btb_idx] ? 1'b0 :
                            !btb_valid1[u_btb_idx] ? 1'b1 : btb_lru[u_btb_idx];
    wire [53:0] u_entry   = {u_btb_tag, upd_is_uncond, upd_target[31:2]};

    wire [8:0]  u_bht_idx = upd_pc[10:2];
    wire [1:0]  u_bht_cur = bht[u_bht_idx];
    wire [1:0]  u_bht_nxt = upd_taken ?
                            ((u_bht_cur == 2'b11) ? 2'b11 : (u_bht_cur + 2'd1)) :
                            ((u_bht_cur == 2'b00) ? 2'b00 : (u_bht_cur - 2'd1));

    integer i;
    always @(posedge clk) begin
        if (reset) begin
            btb_valid0 <= 128'b0;
            btb_valid1 <= 128'b0;
            btb_lru    <= 128'b0;
            for (i = 0; i < 512; i = i + 1)
                bht[i] <= 2'b01;
        end else if (upd_valid) begin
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
                // Invalidate stale BTB hit if instruction at PC is no longer a branch.
                if (u_hit0) btb_valid0[u_btb_idx] <= 1'b0;
                if (u_hit1) btb_valid1[u_btb_idx] <= 1'b0;
            end
        end
    end
endmodule
