// 2-wide Pre-IF / IF stage with 8-entry decoupled Instruction Buffer (IB).
// Exposes the top 2 IB entries directly to 2-wide ID (acting as the IF/ID register
// with zero extra mispredict latency and zero partial-pair starvation).
module if_stage(
    input  wire        fetch_tlb_miss,
    input  wire        fetch_page_invalid,
    input  wire        fetch_page_priv,
    input  wire        inst_uncached,
    input  wire        clk,
    input  wire        reset,
    input  wire        inst_sram_addr_ok,
    input  wire        inst_sram_data_ok,
    input  wire [31:0] inst_sram_rdata,
    input  wire        inst_sram_rdata2_valid,
    input  wire [31:0] inst_sram_rdata2,
    input  wire        pred0_taken,
    input  wire [31:0] pred0_target,
    input  wire [36:0] pred0_meta,
    input  wire        pred1_taken,
    input  wire [31:0] pred1_target,
    input  wire [36:0] pred1_meta,
    input  wire        ex_br_mispred,
    input  wire [31:0] ex_br_redirect_pc,
    input  wire        pipeline_flush,
    input  wire [31:0] redirect_pc,
    input  wire [1:0]  id_pop_cnt,
    output wire        inst_sram_req,
    output wire        inst_sram_wr,
    output wire [1:0]  inst_sram_size,
    output wire [3:0]  inst_sram_wstrb,
    output wire [31:0] fetch_vaddr,
    output wire [31:0] inst_sram_wdata,
    output wire        fetch_redirect,
    // Dual-issue IB head outputs (Slot 0 = oldest, Slot 1 = next)
    output wire        ib_valid0,
    output wire [31:0] ib_pc0,
    output wire [31:0] ib_inst0,
    output wire        ib_pred0_taken,
    output wire [31:0] ib_pred0_target,
    output wire [36:0] ib_pred0_meta,
    output wire [3:0]  ib_fault0,
    output wire        ib_valid1,
    output wire [31:0] ib_pc1,
    output wire [31:0] ib_inst1,
    output wire        ib_pred1_taken,
    output wire [31:0] ib_pred1_target,
    output wire [36:0] ib_pred1_meta,
    output wire [3:0]  ib_fault1,
    output wire        bpu_pred_fire,
    output wire        bpu_pred_fire2,
    output wire        bpu_undo_second
);

reg [31:0] pc;
reg        fetch_pending;
reg        fetch_discard;
reg        fetch_has_second;
reg [31:0] fetch_pc;
reg [31:0] fetch_pc_p4;
reg        fetch_pred0_taken;
reg [31:0] fetch_pred0_target;
reg [36:0] fetch_pred0_meta;
reg        fetch_pred1_taken;
reg [31:0] fetch_pred1_target;
reg [36:0] fetch_pred1_meta;
reg        fetch_adef;
reg        fetch_tlbr;
reg        fetch_pif;
reg        fetch_ppi;

// 8-entry circular Instruction Buffer
reg [31:0] ib_pc          [0:7];
reg [31:0] ib_inst        [0:7];
reg        ib_pred_taken  [0:7];
reg [31:0] ib_pred_target [0:7];
reg [36:0] ib_pred_meta   [0:7];
reg [3:0]  ib_fault       [0:7]; // {ppi, pif, tlbr, adef}
reg [2:0]  ib_head;
reg [2:0]  ib_tail;
reg [3:0]  ib_count;

wire pre_if_adef  = (fetch_vaddr[1:0] != 2'b0);
wire pre_if_tlbr  = !pre_if_adef && fetch_tlb_miss;
wire pre_if_pif   = !pre_if_adef && fetch_page_invalid;
wire pre_if_ppi   = !pre_if_adef && fetch_page_priv;
wire pre_if_fault = pre_if_adef || pre_if_tlbr || pre_if_pif || pre_if_ppi;
wire fetch_fault  = fetch_adef || fetch_tlbr || fetch_pif || fetch_ppi;

assign fetch_redirect = pipeline_flush || ex_br_mispred;

wire fetch_done        = fetch_pending && !fetch_discard && (fetch_fault || inst_sram_data_ok);
wire fetch_push2       = fetch_done && !fetch_fault && fetch_has_second && inst_sram_rdata2_valid;
wire fetch_second_miss = fetch_done && !fetch_fault && fetch_has_second && !inst_sram_rdata2_valid;

// Overflow-free registered IB backpressure (zero combinational path from backend ID/EX/MEM):
// - If fetch_pending (and fetch_done), up to 2 words land this cycle + 2 next cycle => ib_count <= 4.
// - If !fetch_pending, 0 words land this cycle + up to 2 next cycle => ib_count <= 6.
wire fetch_ib_ok     = fetch_pending ? (ib_count <= 4'd4) : (ib_count <= 4'd6);
wire fetch_allowin   = (!fetch_pending || fetch_done) && fetch_ib_ok;
wire fetch_can_issue = !reset && !fetch_redirect && !fetch_discard &&
                       !fetch_second_miss && fetch_allowin;

assign inst_sram_req   = fetch_can_issue && !pre_if_fault;
assign inst_sram_wr    = 1'b0;
assign inst_sram_size  = 2'b10;
assign inst_sram_wstrb = 4'b0000;
assign fetch_vaddr     = pc;
assign inst_sram_wdata = 32'b0;

wire inst_addr_fire = inst_sram_req && inst_sram_addr_ok;
wire fetch_fire     = inst_addr_fire || (fetch_can_issue && pre_if_fault);

// 2-wide fetch within same 16B cache line for cached, non-faulting fetches when slot 0 falls through.
wire can_fetch2    = !pre_if_fault && !inst_uncached && (pc[3:2] != 2'd3) && !pred0_taken;
wire [31:0] pc_p4  = pc + 32'd4;
wire [31:0] pc_p8  = pc + 32'd8;
wire [31:0] next_pc = (!pre_if_fault && pred0_taken) ? pred0_target :
                      (can_fetch2 && pred1_taken)    ? pred1_target :
                      can_fetch2                     ? pc_p8 : pc_p4;

assign bpu_pred_fire   = fetch_fire && !pre_if_fault;
assign bpu_pred_fire2  = bpu_pred_fire && can_fetch2;
assign bpu_undo_second = fetch_second_miss && !fetch_redirect;

// Dual-issue IB head read ports (pure flip-flop outputs)
wire [2:0] head_p1 = ib_head + 3'd1;
wire [2:0] tail_p1 = ib_tail + 3'd1;

assign ib_valid0       = (ib_count >= 4'd1);
assign ib_pc0          = ib_pc[ib_head];
assign ib_inst0        = ib_inst[ib_head];
assign ib_pred0_taken  = ib_pred_taken[ib_head];
assign ib_pred0_target = ib_pred_target[ib_head];
assign ib_pred0_meta   = ib_pred_meta[ib_head];
assign ib_fault0       = ib_fault[ib_head];

assign ib_valid1       = (ib_count >= 4'd2);
assign ib_pc1          = ib_pc[head_p1];
assign ib_inst1        = ib_inst[head_p1];
assign ib_pred1_taken  = ib_pred_taken[head_p1];
assign ib_pred1_target = ib_pred_target[head_p1];
assign ib_pred1_meta   = ib_pred_meta[head_p1];
assign ib_fault1       = ib_fault[head_p1];

wire [1:0] ib_push_cnt = (!fetch_done || fetch_redirect) ? 2'd0 :
                         fetch_push2                     ? 2'd2 : 2'd1;

always @(posedge clk) begin
    if (reset) begin
        pc                 <= 32'h1c000000;
        fetch_pending      <= 1'b0;
        fetch_discard      <= 1'b0;
        fetch_has_second   <= 1'b0;
        fetch_pc           <= 32'b0;
        fetch_pc_p4        <= 32'b0;
        fetch_pred0_taken  <= 1'b0;
        fetch_pred0_target <= 32'b0;
        fetch_pred0_meta   <= 37'b0;
        fetch_pred1_taken  <= 1'b0;
        fetch_pred1_target <= 32'b0;
        fetch_pred1_meta   <= 37'b0;
        fetch_adef         <= 1'b0;
        fetch_tlbr         <= 1'b0;
        fetch_pif          <= 1'b0;
        fetch_ppi          <= 1'b0;
        ib_head            <= 3'd0;
        ib_tail            <= 3'd0;
        ib_count           <= 4'd0;
    end else begin
        // PC update
        if (pipeline_flush)
            pc <= redirect_pc;
        else if (ex_br_mispred)
            pc <= ex_br_redirect_pc;
        else if (fetch_second_miss)
            pc <= fetch_pc_p4;
        else if (fetch_fire)
            pc <= next_pc;

        // Pending fetch state
        if (fetch_redirect)
            fetch_pending <= 1'b0;
        else if (fetch_fire)
            fetch_pending <= 1'b1;
        else if (fetch_done)
            fetch_pending <= 1'b0;

        if (fetch_fire) begin
            fetch_pc           <= fetch_vaddr;
            fetch_pc_p4        <= pc_p4;
            fetch_has_second   <= can_fetch2;
            fetch_pred0_taken  <= !pre_if_fault && pred0_taken;
            fetch_pred0_target <= pred0_target;
            fetch_pred0_meta   <= pred0_meta;
            fetch_pred1_taken  <= can_fetch2 && pred1_taken;
            fetch_pred1_target <= pred1_target;
            fetch_pred1_meta   <= pred1_meta;
            fetch_adef         <= pre_if_adef;
            fetch_tlbr         <= pre_if_tlbr;
            fetch_pif          <= pre_if_pif;
            fetch_ppi          <= pre_if_ppi;
        end

        // Discard tracking for an interrupted in-flight ICache request
        if (inst_sram_data_ok)
            fetch_discard <= 1'b0;
        else if (fetch_redirect && fetch_pending && !fetch_fault)
            fetch_discard <= 1'b1;

        // Instruction Buffer FIFO update
        if (fetch_redirect) begin
            ib_head  <= 3'd0;
            ib_tail  <= 3'd0;
            ib_count <= 4'd0;
        end else begin
            if (fetch_done) begin
                ib_pc[ib_tail]          <= fetch_pc;
                ib_inst[ib_tail]        <= fetch_fault ? 32'b0 : inst_sram_rdata;
                ib_pred_taken[ib_tail]  <= fetch_pred0_taken;
                ib_pred_target[ib_tail] <= fetch_pred0_target;
                ib_pred_meta[ib_tail]   <= fetch_pred0_meta;
                ib_fault[ib_tail]       <= {fetch_ppi, fetch_pif, fetch_tlbr, fetch_adef};
                if (fetch_push2) begin
                    ib_pc[tail_p1]          <= fetch_pc_p4;
                    ib_inst[tail_p1]        <= inst_sram_rdata2;
                    ib_pred_taken[tail_p1]  <= fetch_pred1_taken;
                    ib_pred_target[tail_p1] <= fetch_pred1_target;
                    ib_pred_meta[tail_p1]   <= fetch_pred1_meta;
                    ib_fault[tail_p1]       <= 4'b0;
                end
            end

            ib_head  <= ib_head  + {1'b0, id_pop_cnt};
            ib_tail  <= ib_tail  + {1'b0, ib_push_cnt};
            ib_count <= ib_count + {2'b0, ib_push_cnt} - {2'b0, id_pop_cnt};
        end
    end
end

endmodule
