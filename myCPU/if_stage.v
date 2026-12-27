// Pre-IF issues addresses; IF tracks the response and holds it across ID stalls.
module if_stage(
    input  wire        fetch_tlb_miss,
    input  wire        fetch_page_invalid,
    input  wire        fetch_page_priv,
    input  wire        clk,
    input  wire        reset,
    input  wire        inst_sram_addr_ok,
    input  wire        inst_sram_data_ok,
    input  wire [31:0] inst_sram_rdata,
    input  wire        inst_uncached,
    input  wire [31:0] id_pc,
    input  wire [31:0] inst_adjacent,
    input  wire [31:0] pair_target,
    input  wire        pair_ok,
    input  wire        pair_learn,
    output wire [31:0] if_to_id_adjacent,
    input  wire        br_defer,
    input  wire        late_resolve,
    input  wire        late_taken,
    output wire        late_redirect,
    input  wire        br_resolve,
    input  wire        br_conditional,
    input  wire        br_taken,
    input  wire [31:0] br_target,
    input  wire        pipeline_flush,
    input  wire [31:0] redirect_pc,
    input  wire        id_allowin,
    input  wire        stall,
    output wire        inst_sram_req,
    output wire        inst_sram_wr,
    output wire [1:0]  inst_sram_size,
    output wire [3:0]  inst_sram_wstrb,
    output wire [31:0] fetch_vaddr,
    output wire [31:0] inst_sram_wdata,
    output wire        fetch_redirect,
    output wire        if_to_id_valid,
    output wire        if_to_id_adef,
    output wire        if_to_id_tlbr,
    output wire        if_to_id_pif,
    output wire        if_to_id_ppi,
    output wire [31:0] if_to_id_pc,
    output wire [31:0] if_to_id_inst
);

reg [31:0] pc;
wire        fetch_ready_go;
wire        fetch_allowin;
wire        fetch_can_issue;
wire        inst_addr_fire;
reg        fetch_discard;
reg [31:0] fetch_pc;
reg [31:0] fetch_buf_inst;
reg [31:0] fetch_buf_pc;
reg        fetch_adef;
reg        fetch_buf_adef;
reg        fetch_tlbr;
reg        fetch_buf_tlbr;
reg        fetch_pif;
reg        fetch_ppi;
reg        fetch_buf_pif;
reg        fetch_buf_ppi;
reg        fetch_pending;
reg        fetch_buf_valid;
wire        fetch_fire;
wire        pre_if_adef;
wire        pre_if_tlbr;
wire        pre_if_pif;
wire        pre_if_ppi;
wire        pre_if_fault;
wire        fetch_fault;

// ADEF 仍生成流水项，但不访问指令 RAM。
assign fetch_fire = inst_addr_fire || (fetch_can_issue && pre_if_fault);
assign pre_if_adef = (fetch_vaddr[1:0] != 2'b0);
assign pre_if_tlbr = !pre_if_adef && fetch_tlb_miss;
assign pre_if_pif = !pre_if_adef && fetch_page_invalid;
assign pre_if_ppi = !pre_if_adef && fetch_page_priv;
assign pre_if_fault = pre_if_adef || pre_if_tlbr || pre_if_pif || pre_if_ppi;
assign fetch_fault = fetch_adef || fetch_tlbr || fetch_pif || fetch_ppi;

assign inst_sram_req = fetch_can_issue && !pre_if_fault;
assign inst_sram_wr = 1'b0;
assign inst_sram_size = 2'b10;
assign inst_sram_wstrb = 4'b0000;
assign fetch_vaddr = pc;
assign inst_sram_wdata = 32'b0;
assign inst_addr_fire  = inst_sram_req && inst_sram_addr_ok;
// Keep the target on a not-taken outcome. The two-bit direction
// counter is tagged with that same PC, so aliases start weakly not taken.
(* ram_style = "distributed" *) reg [55:0] btb [0:511];
reg [511:0] btb_valid;
reg train;
reg [31:0] train_pc, train_target;
reg train_valid, train_pair, train_taken, train_cond;
reg [1:0] train_state, if_state, id_state, late_state;
wire [55:0] lookup = btb[pc[10:2]];
wire btb_hit = btb_valid[pc[10:2]] && lookup[52:32] == pc[31:11]
               && !inst_uncached && !pre_if_fault;
// A predicted not-taken pair still skips the second word. Keep if_pred
// asserted so an absent/invalid second word always replays from PC+4.
wire predict = btb_hit && (lookup[55] || lookup[53]);
wire [31:0] next_target = lookup[55] ? lookup[31:0] : pc + 32'd8;
wire [1:0] updated_state = !train_cond ? 2'b11 :
    train_taken ? (train_state == 2'b11 ? 2'b11 : train_state + 2'b01)
                : (train_state == 2'b00 ? 2'b00 : train_state - 2'b01);

// The IF entry cannot be replaced while its response is buffered.
reg if_pred, id_pred, if_pair;
reg [31:0] buf_adjacent;
wire [31:0] adjacent = if_pair ? inst_adjacent : 32'b0;
assign if_to_id_adjacent = fetch_buf_valid ? buf_adjacent : adjacent;
reg [31:0] if_target, id_target;

// A paired BTB entry names the first PC, and predicts the successor
// of the second instruction (PC+8 for fall-through). Its hit counts as
// a redirect even for fall-through, so failed validation replays PC+4.
reg [31:0] late_key, late_fallthrough, late_target;
reg late_pred, late_bad_target, late_paired, late_learn;
// Choose both candidate successors using decode alone. br_defer, not
// the data mux, waits for the EX address/exception decision.
wire [31:0] fallthrough = id_pc + (pair_ok ? 32'd8 : 32'd4);
wire [31:0] resolved_target = pair_ok ? pair_target : br_target;
wire predicted_taken = pair_ok ? id_target != fallthrough : id_pred;
// pair_learn requires the preceding word in this same cache line, so
// subtracting one word cannot borrow into the line index or tag.
wire [1:0] key_bank = id_pc[3:2] - {1'b0, pair_learn};
wire [31:0] update_key = {id_pc[31:4], key_bank, id_pc[1:0]};
always @(posedge clk) begin
    if (br_defer) begin
        late_key <= update_key;
        late_paired <= pair_ok;
        late_learn <= pair_learn;
        late_state <= pair_learn ? 2'b01 : id_state;
        late_fallthrough <= fallthrough;
        late_target <= resolved_target;
        late_pred <= predicted_taken;
        late_bad_target <= predicted_taken && id_target != resolved_target;
    end
end
assign late_redirect = late_resolve && ((late_pred != late_taken) || late_bad_target);
// Share the update port. An older redirect cancels ID. Otherwise give
// a new ID branch priority over strengthening a correct EX prediction.
wire train_id = br_resolve && (br_conditional || br_taken || id_pred);
wire train_late = late_resolve && (late_redirect || late_learn || !train_id);
always @(posedge clk) begin
    if (reset) begin
        btb_valid <= 512'b0;
        train <= 1'b0;
        if_pred <= 1'b0;
        id_pred <= 1'b0;
    end else begin
        if (fetch_fire) begin
            if_pred <= predict;
            if_pair <= predict && lookup[53];
            if_target <= next_target;
            if_state <= btb_hit ? lookup[55:54] : 2'b01;
        end
        if (id_allowin && if_to_id_valid) begin
            id_pred <= if_pred;
            id_target <= if_target;
            id_state <= if_state;
        end
        train <= train_late || train_id;
        if (train_late) begin
            train_pc <= late_key;
            train_pair <= late_paired || late_learn;
            train_valid <= 1'b1;
            train_cond <= 1'b1;
            train_state <= late_state;
            train_taken <= late_taken;
            train_target <= late_target;
        end else begin
            train_pc <= update_key;
            train_pair <= pair_learn;
            train_valid <= br_conditional || br_taken;
            train_cond <= br_conditional;
            train_state <= pair_learn ? 2'b01 : id_state;
            train_taken <= br_taken;
            train_target <= br_target;
        end
        if (train)
            btb_valid[train_pc[10:2]] <= train_valid;
    end
end
always @(posedge clk)
    if (train && train_valid)
        btb[train_pc[10:2]] <= {updated_state, train_pair, train_pc[31:11], train_target};

// Check even non-branches (stale code or virtual aliases). A wrong
// direction and a wrong indirect target both use the normal discard path.
wire mispredict = br_resolve && ((id_pred != br_taken) ||
                                (id_pred && id_target != br_target));
assign fetch_redirect = pipeline_flush || late_redirect || mispredict;
assign fetch_ready_go = !fetch_discard && (fetch_fault || fetch_buf_valid || inst_sram_data_ok);

assign fetch_allowin  = !fetch_pending || (fetch_ready_go && id_allowin);
assign fetch_can_issue = !reset && !stall && !fetch_redirect
                            && !fetch_discard && fetch_allowin
                            // Never launch a speculative BTB read into MMIO.
                            && !(inst_uncached && ((fetch_pending && if_pred) || br_defer));
always @(posedge clk) begin
    if (reset) begin
        pc            <= 32'h1c000000;
        fetch_pending <= 1'b0;
        fetch_pc      <= 32'b0;
        fetch_adef    <= 1'b0;
        fetch_tlbr    <= 1'b0;
        fetch_pif     <= 1'b0;
        fetch_ppi     <= 1'b0;
        fetch_discard <= 1'b0;
    end
    else begin
        if (pipeline_flush)
            pc <= redirect_pc;
        else if (late_redirect)
            pc <= late_taken ? late_target : late_fallthrough;
        else if (mispredict)
            pc <= br_taken ? br_target : id_pc + 32'd4;
        else if (fetch_fire)
            pc <= predict ? next_target : pc + 32'd4;

        if (fetch_redirect)
            fetch_pending <= 1'b0;
        else if (fetch_allowin)
            fetch_pending <= fetch_fire;

        if (fetch_fire)begin
            fetch_pc <= fetch_vaddr;
            fetch_adef <= pre_if_adef;
            fetch_tlbr <= pre_if_tlbr;
            fetch_pif  <= pre_if_pif;
            fetch_ppi  <= pre_if_ppi;
        end

        if (inst_sram_data_ok)
            fetch_discard <= 1'b0;
        else if(fetch_redirect && fetch_pending && !fetch_fault && !fetch_buf_valid)
            fetch_discard <= 1'b1;

    end
end

always @(posedge clk) begin
    if (reset || fetch_redirect) begin
        fetch_buf_valid <= 1'b0;
    end
    else if (id_allowin) begin
        fetch_buf_valid <= 1'b0;
    end
    else if (fetch_pending
            && fetch_ready_go
            && !fetch_buf_valid) begin
        fetch_buf_valid <= 1'b1;
        fetch_buf_inst  <= fetch_fault ? 32'b0 : inst_sram_rdata;
        buf_adjacent    <= adjacent;
        fetch_buf_pc    <= fetch_pc;
        fetch_buf_adef  <= fetch_adef;
        fetch_buf_tlbr  <= fetch_tlbr;
        fetch_buf_pif   <= fetch_pif;
        fetch_buf_ppi   <= fetch_ppi;
    end
end

assign if_to_id_valid = fetch_pending && fetch_ready_go;
assign if_to_id_pc    = fetch_buf_valid ? fetch_buf_pc   : fetch_pc;
assign if_to_id_inst  = fetch_buf_valid ? fetch_buf_inst : (fetch_fault ? 32'b0 : inst_sram_rdata);
assign if_to_id_adef  = fetch_buf_valid ? fetch_buf_adef : fetch_adef;
assign if_to_id_tlbr  = fetch_buf_valid ? fetch_buf_tlbr : fetch_tlbr;
assign if_to_id_pif   = fetch_buf_valid ? fetch_buf_pif  : fetch_pif;
assign if_to_id_ppi   = fetch_buf_valid ? fetch_buf_ppi  : fetch_ppi;

endmodule
