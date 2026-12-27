// 4-wide Pre-IF / IF stage with 16-entry decoupled Instruction Buffer (IB).
// Fetches up to 4 same-line instructions per cycle and exposes IB[head] & IB[head+1]
// directly to 2-wide ID with zero BRAM-to-ID combinational path.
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
    input  wire [2:0]  inst_sram_rdata_cnt,
    input  wire [31:0] inst_sram_rdata2,
    input  wire [31:0] inst_sram_rdata3,
    input  wire [31:0] inst_sram_rdata4,
    input  wire [2:0]  pkt_cnt,
    input  wire [31:0] pkt_next_pc,
    input  wire        pkt_has_bpu_upd,
    input  wire [1:0]  pkt_bpu_pos,
    input  wire        pred0_taken,
    input  wire [31:0] pred0_target,
    input  wire [36:0] pred0_meta,
    input  wire        pred1_taken,
    input  wire [31:0] pred1_target,
    input  wire [36:0] pred1_meta,
    input  wire        pred2_taken,
    input  wire [31:0] pred2_target,
    input  wire [36:0] pred2_meta,
    input  wire        pred3_taken,
    input  wire [31:0] pred3_target,
    input  wire [36:0] pred3_meta,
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
    output wire        bpu_undo_spec
);

reg [31:0] pc;
reg        fetch_pending;
reg        fetch_discard;
reg [2:0]  fetch_cnt;
reg        fetch_has_bpu_upd;
reg [1:0]  fetch_bpu_pos;
reg [31:0] fetch_pc;
reg        fetch_pred_taken  [0:3];
reg [31:0] fetch_pred_target [0:3];
reg [36:0] fetch_pred_meta   [0:3];
reg        fetch_adef;
reg        fetch_tlbr;
reg        fetch_pif;
reg        fetch_ppi;

// 16-entry circular Instruction Buffer
reg [31:0] ib_pc          [0:15];
reg [31:0] ib_inst        [0:15];
reg        ib_pred_taken  [0:15];
reg [31:0] ib_pred_target [0:15];
reg [36:0] ib_pred_meta   [0:15];
reg [3:0]  ib_fault       [0:15]; // {ppi, pif, tlbr, adef}
reg [3:0]  ib_head;
reg [3:0]  ib_tail;
reg [4:0]  ib_count;

wire pre_if_adef  = (fetch_vaddr[1:0] != 2'b0);
wire pre_if_tlbr  = !pre_if_adef && fetch_tlb_miss;
wire pre_if_pif   = !pre_if_adef && fetch_page_invalid;
wire pre_if_ppi   = !pre_if_adef && fetch_page_priv;
wire pre_if_fault = pre_if_adef || pre_if_tlbr || pre_if_pif || pre_if_ppi;
wire fetch_fault  = fetch_adef || fetch_tlbr || fetch_pif || fetch_ppi;

assign fetch_redirect = pipeline_flush || ex_br_mispred;

wire       fetch_done         = fetch_pending && !fetch_discard && (fetch_fault || inst_sram_data_ok);
wire [2:0] eff_rdata_cnt      = fetch_fault ? 3'd1 : inst_sram_rdata_cnt;
wire       fetch_partial_miss = fetch_done && !fetch_fault && (eff_rdata_cnt < fetch_cnt);
wire [2:0] push_cnt_raw       = !fetch_done ? 3'd0 :
                                (eff_rdata_cnt < fetch_cnt) ? eff_rdata_cnt : fetch_cnt;
wire [2:0] push_cnt           = fetch_redirect ? 3'd0 : push_cnt_raw;

// Overflow-free registered 16-entry IB backpressure (0 combinational feedback from ID/EX/MEM):
// - If fetch_pending (and fetch_done), <=4 land this cycle + <=4 next cycle => ib_count <= 8.
// - If !fetch_pending, 0 land this cycle + <=4 next cycle => ib_count <= 12.
wire fetch_ib_ok     = fetch_pending ? (ib_count <= 5'd8) : (ib_count <= 5'd12);
wire fetch_allowin   = (!fetch_pending || fetch_done) && fetch_ib_ok;
wire fetch_can_issue = !reset && !fetch_redirect && !fetch_discard &&
                       !fetch_partial_miss && fetch_allowin;

assign inst_sram_req   = fetch_can_issue && !pre_if_fault;
assign inst_sram_wr    = 1'b0;
assign inst_sram_size  = 2'b10;
assign inst_sram_wstrb = 4'b0000;
assign fetch_vaddr     = pc;
assign inst_sram_wdata = 32'b0;

wire inst_addr_fire = inst_sram_req && inst_sram_addr_ok;
wire fetch_fire     = inst_addr_fire || (fetch_can_issue && pre_if_fault);

wire [31:0] next_pc = pre_if_fault ? (pc + 32'd4) : pkt_next_pc;

assign bpu_pred_fire = fetch_fire && !pre_if_fault;
assign bpu_undo_spec = fetch_partial_miss && !fetch_redirect && fetch_has_bpu_upd &&
                       ({1'b0, fetch_bpu_pos} >= eff_rdata_cnt);

// Dual-issue IB head read ports (pure flip-flop outputs)
wire [3:0] head_p1 = ib_head + 4'd1;
wire [3:0] tail_p1 = ib_tail + 4'd1;
wire [3:0] tail_p2 = ib_tail + 4'd2;
wire [3:0] tail_p3 = ib_tail + 4'd3;

assign ib_valid0       = (ib_count >= 5'd1);
assign ib_pc0          = ib_pc[ib_head];
assign ib_inst0        = ib_inst[ib_head];
assign ib_pred0_taken  = ib_pred_taken[ib_head];
assign ib_pred0_target = ib_pred_target[ib_head];
assign ib_pred0_meta   = ib_pred_meta[ib_head];
assign ib_fault0       = ib_fault[ib_head];

assign ib_valid1       = (ib_count >= 5'd2);
assign ib_pc1          = ib_pc[head_p1];
assign ib_inst1        = ib_inst[head_p1];
assign ib_pred1_taken  = ib_pred_taken[head_p1];
assign ib_pred1_target = ib_pred_target[head_p1];
assign ib_pred1_meta   = ib_pred_meta[head_p1];
assign ib_fault1       = ib_fault[head_p1];

always @(posedge clk) begin
    if (reset) begin
        pc                   <= 32'h1c000000;
        fetch_pending        <= 1'b0;
        fetch_discard        <= 1'b0;
        fetch_cnt            <= 3'd1;
        fetch_has_bpu_upd    <= 1'b0;
        fetch_bpu_pos        <= 2'd0;
        fetch_pc             <= 32'b0;
        fetch_pred_taken[0]  <= 1'b0; fetch_pred_taken[1]  <= 1'b0;
        fetch_pred_taken[2]  <= 1'b0; fetch_pred_taken[3]  <= 1'b0;
        fetch_pred_target[0] <= 32'b0; fetch_pred_target[1] <= 32'b0;
        fetch_pred_target[2] <= 32'b0; fetch_pred_target[3] <= 32'b0;
        fetch_pred_meta[0]   <= 37'b0; fetch_pred_meta[1]   <= 37'b0;
        fetch_pred_meta[2]   <= 37'b0; fetch_pred_meta[3]   <= 37'b0;
        fetch_adef           <= 1'b0;
        fetch_tlbr           <= 1'b0;
        fetch_pif            <= 1'b0;
        fetch_ppi            <= 1'b0;
        ib_head              <= 4'd0;
        ib_tail              <= 4'd0;
        ib_count             <= 5'd0;
    end else begin
        // PC update
        if (pipeline_flush)
            pc <= redirect_pc;
        else if (ex_br_mispred)
            pc <= ex_br_redirect_pc;
        else if (fetch_partial_miss)
            pc <= fetch_pc + {27'b0, eff_rdata_cnt, 2'b00};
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
            fetch_pc             <= fetch_vaddr;
            fetch_cnt            <= pre_if_fault ? 3'd1 : pkt_cnt;
            fetch_has_bpu_upd    <= !pre_if_fault && pkt_has_bpu_upd;
            fetch_bpu_pos        <= pkt_bpu_pos;
            fetch_pred_taken[0]  <= !pre_if_fault && pred0_taken;
            fetch_pred_target[0] <= pred0_target;
            fetch_pred_meta[0]   <= pred0_meta;
            fetch_pred_taken[1]  <= !pre_if_fault && pred1_taken;
            fetch_pred_target[1] <= pred1_target;
            fetch_pred_meta[1]   <= pred1_meta;
            fetch_pred_taken[2]  <= !pre_if_fault && pred2_taken;
            fetch_pred_target[2] <= pred2_target;
            fetch_pred_meta[2]   <= pred2_meta;
            fetch_pred_taken[3]  <= !pre_if_fault && pred3_taken;
            fetch_pred_target[3] <= pred3_target;
            fetch_pred_meta[3]   <= pred3_meta;
            fetch_adef           <= pre_if_adef;
            fetch_tlbr           <= pre_if_tlbr;
            fetch_pif            <= pre_if_pif;
            fetch_ppi            <= pre_if_ppi;
        end

        // Discard tracking for an interrupted in-flight ICache request
        if (inst_sram_data_ok)
            fetch_discard <= 1'b0;
        else if (fetch_redirect && fetch_pending && !fetch_fault)
            fetch_discard <= 1'b1;

        // 16-entry Instruction Buffer FIFO update (up to 4 pushes, up to 2 pops).
        // Keep fetch_redirect off the 2226-FF payload array CEs (only reset pointers/count).
        if (push_cnt_raw >= 3'd1) begin
            ib_pc[ib_tail]          <= fetch_pc;
            ib_inst[ib_tail]        <= fetch_fault ? 32'b0 : inst_sram_rdata;
            ib_pred_taken[ib_tail]  <= fetch_pred_taken[0];
            ib_pred_target[ib_tail] <= fetch_pred_target[0];
            ib_pred_meta[ib_tail]   <= fetch_pred_meta[0];
            ib_fault[ib_tail]       <= {fetch_ppi, fetch_pif, fetch_tlbr, fetch_adef};
        end
        if (push_cnt_raw >= 3'd2) begin
            ib_pc[tail_p1]          <= fetch_pc + 32'd4;
            ib_inst[tail_p1]        <= inst_sram_rdata2;
            ib_pred_taken[tail_p1]  <= fetch_pred_taken[1];
            ib_pred_target[tail_p1] <= fetch_pred_target[1];
            ib_pred_meta[tail_p1]   <= fetch_pred_meta[1];
            ib_fault[tail_p1]       <= 4'b0;
        end
        if (push_cnt_raw >= 3'd3) begin
            ib_pc[tail_p2]          <= fetch_pc + 32'd8;
            ib_inst[tail_p2]        <= inst_sram_rdata3;
            ib_pred_taken[tail_p2]  <= fetch_pred_taken[2];
            ib_pred_target[tail_p2] <= fetch_pred_target[2];
            ib_pred_meta[tail_p2]   <= fetch_pred_meta[2];
            ib_fault[tail_p2]       <= 4'b0;
        end
        if (push_cnt_raw >= 3'd4) begin
            ib_pc[tail_p3]          <= fetch_pc + 32'd12;
            ib_inst[tail_p3]        <= inst_sram_rdata4;
            ib_pred_taken[tail_p3]  <= fetch_pred_taken[3];
            ib_pred_target[tail_p3] <= fetch_pred_target[3];
            ib_pred_meta[tail_p3]   <= fetch_pred_meta[3];
            ib_fault[tail_p3]       <= 4'b0;
        end

        if (fetch_redirect) begin
            ib_head  <= 4'd0;
            ib_tail  <= 4'd0;
            ib_count <= 5'd0;
        end else begin
            ib_head  <= ib_head  + {2'b0, id_pop_cnt};
            ib_tail  <= ib_tail  + {1'b0, push_cnt};
            ib_count <= ib_count + {2'b0, push_cnt} - {3'b0, id_pop_cnt};
        end
    end
end

endmodule
