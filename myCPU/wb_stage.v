// Dual-issue MEM/WB registers, precise in-order architectural commit,
// CSR/TLB redirects, and 32-entry in-order Debug Trace Commit FIFO.
module wb_stage(
    input  wire        clk,
    input  wire        reset,
    // Slot 0 inputs from MEM
    input  wire        mem_to_wb_valid0,
    input  wire [31:0] final_result0,
    input  wire        ex_mem_gr_we0,
    input  wire [4:0]  ex_mem_dest0,
    input  wire [31:0] ex_mem_pc0,
    input  wire        ex_mem_is_csr0,
    input  wire        ex_mem_csr_we0,
    input  wire [13:0] ex_mem_csr_num0,
    input  wire [31:0] ex_mem_csr_wmask0,
    input  wire [31:0] ex_mem_csr_wvalue0,
    input  wire        ex_mem_syscall0,
    input  wire        ex_mem_ertn0,
    input  wire        ex_mem_refetch0,
    input  wire        ex_mem_tlbwr0,
    input  wire        ex_mem_tlbsrch0,
    input  wire        ex_mem_tlbsrch_found0,
    input  wire [3:0]  ex_mem_tlbsrch_index0,
    input  wire        ex_mem_tlbfill0,
    input  wire        ex_mem_tlbrd0,
    input  wire        ex_mem_exception0,
    input  wire [5:0]  ex_mem_ecode0,
    input  wire [31:0] ex_mem_vaddr0,
    // Slot 1 inputs from MEM
    input  wire        mem_to_wb_valid1,
    input  wire [31:0] final_result1,
    input  wire        ex_mem_gr_we1,
    input  wire [4:0]  ex_mem_dest1,
    input  wire [31:0] ex_mem_pc1,
    input  wire        ex_mem_exception1,
    input  wire [5:0]  ex_mem_ecode1,
    input  wire [31:0] ex_mem_vaddr1,
    // Single-port trace debug interface (serialized via in-order Commit FIFO)
    output wire [31:0] debug_wb_pc,
    output wire [3:0]  debug_wb_rf_we,
    output wire [4:0]  debug_wb_rf_wnum,
    output wire [31:0] debug_wb_rf_wdata,
    output wire        dbg_fifo_empty,
    // Forwarding & redirect outputs
    output wire [31:0] wb_result0,
    output wire [31:0] wb_result1,
    output wire        pipeline_flush,
    output wire [31:0] redirect_pc,
    input  wire [31:0] csr_rvalue,
    input  wire [31:0] ex_entry,
    input  wire [31:0] ertn_entry,
    output wire        tlb_we,
    output wire        tlb_fill_we,
    output wire        tlbsrch_we,
    output reg         mem_wb_tlbsrch_found0,
    output reg  [3:0]  mem_wb_tlbsrch_index0,
    output wire        tlbrd_we,
    output wire        wb_csr_we,
    output wire        wb_ex,
    output wire        ertn_flush,
    output wire [5:0]  wb_ecode,
    output wire [31:0] wb_pc,
    output wire [31:0] wb_vaddr,
    output reg  [31:0] mem_wb_csr_wmask0,
    output reg  [31:0] mem_wb_csr_wvalue0,
    output wire        wb_allowin,
    // Dual write ports to 4R2W regfile
    output wire        rf_we0,
    output wire [4:0]  rf_waddr0,
    output wire [31:0] rf_wdata0,
    output wire        rf_we1,
    output wire [4:0]  rf_waddr1,
    output wire [31:0] rf_wdata1,
    // Forwarding state to ID
    output reg  [4:0]  mem_wb_dest0,
    output reg         mem_wb_gr_we0,
    output reg         mem_wb_valid0,
    output reg         mem_wb_csr_we0,
    output reg  [13:0] mem_wb_csr_num0,
    output reg  [4:0]  mem_wb_dest1,
    output reg         mem_wb_gr_we1,
    output reg         mem_wb_valid1
);

reg [31:0] mem_wb_pc0;
reg [31:0] mem_wb_vaddr0;
reg [31:0] mem_wb_final_result0;
reg        mem_wb_is_csr0;
reg        mem_wb_syscall0;
reg        mem_wb_ertn0;
reg        mem_wb_refetch0;
reg        mem_wb_tlbwr0;
reg        mem_wb_tlbsrch0;
reg        mem_wb_tlbfill0;
reg        mem_wb_tlbrd0;
reg        mem_wb_exception0;
reg [5:0]  mem_wb_ecode0;

reg [31:0] mem_wb_pc1;
reg [31:0] mem_wb_vaddr1;
reg [31:0] mem_wb_final_result1;
reg        mem_wb_exception1;
reg [5:0]  mem_wb_ecode1;

// 32-entry in-order Debug Trace Commit FIFO (69 bits: {pc[31:0], wnum[4:0], wdata[31:0]})
reg [68:0] dbg_fifo [0:31];
reg [4:0]  dbg_head;
reg [4:0]  dbg_tail;
reg [5:0]  dbg_count;
reg [31:0] dbg_last_pc;

// Backpressure before FIFO can fill (<= 28 guarantees at most 30/32 even after a 2-write commit).
assign wb_allowin     = (dbg_count <= 6'd28);
assign dbg_fifo_empty = (dbg_count == 6'd0);

wire wb_refetch = !reset && mem_wb_valid0 && mem_wb_refetch0;
wire wb_exec0   = !reset && mem_wb_valid0 && !mem_wb_refetch0;
wire wb_ex0     = wb_exec0 && mem_wb_exception0;
wire wb_exec1   = !reset && mem_wb_valid1 && !wb_refetch && !wb_ex0 && !(wb_exec0 && mem_wb_ertn0);
wire wb_ex1     = wb_exec1 && mem_wb_exception1;

always @(posedge clk) begin
    if (reset || pipeline_flush) begin
        mem_wb_valid0 <= 1'b0;
        mem_wb_valid1 <= 1'b0;
    end else if (wb_allowin) begin
        mem_wb_valid0 <= mem_to_wb_valid0;
        mem_wb_valid1 <= mem_to_wb_valid1;
    end else begin
        // Current WB bundle committed on this clock edge; clear valids so it never double-commits.
        mem_wb_valid0 <= 1'b0;
        mem_wb_valid1 <= 1'b0;
    end

    if (mem_to_wb_valid0 && wb_allowin) begin
        mem_wb_is_csr0        <= ex_mem_is_csr0;
        mem_wb_csr_we0        <= ex_mem_csr_we0;
        mem_wb_csr_num0       <= ex_mem_csr_num0;
        mem_wb_csr_wmask0     <= ex_mem_csr_wmask0;
        mem_wb_csr_wvalue0    <= ex_mem_csr_wvalue0;
        mem_wb_syscall0       <= ex_mem_syscall0;
        mem_wb_ertn0          <= ex_mem_ertn0;
        mem_wb_refetch0       <= ex_mem_refetch0;
        mem_wb_tlbwr0         <= ex_mem_tlbwr0;
        mem_wb_tlbsrch0       <= ex_mem_tlbsrch0;
        mem_wb_tlbsrch_found0 <= ex_mem_tlbsrch_found0;
        mem_wb_tlbsrch_index0 <= ex_mem_tlbsrch_index0;
        mem_wb_tlbfill0       <= ex_mem_tlbfill0;
        mem_wb_tlbrd0         <= ex_mem_tlbrd0;
        mem_wb_exception0     <= ex_mem_exception0;
        mem_wb_ecode0         <= ex_mem_ecode0;
        mem_wb_vaddr0         <= ex_mem_vaddr0;
        mem_wb_gr_we0         <= ex_mem_gr_we0;
        mem_wb_final_result0  <= final_result0;
        mem_wb_dest0          <= ex_mem_dest0;
        mem_wb_pc0            <= ex_mem_pc0;
    end

    if (mem_to_wb_valid1 && wb_allowin) begin
        mem_wb_exception1     <= ex_mem_exception1;
        mem_wb_ecode1         <= ex_mem_ecode1;
        mem_wb_vaddr1         <= ex_mem_vaddr1;
        mem_wb_gr_we1         <= ex_mem_gr_we1;
        mem_wb_final_result1  <= final_result1;
        mem_wb_dest1          <= ex_mem_dest1;
        mem_wb_pc1            <= ex_mem_pc1;
    end
end

assign wb_result0 = mem_wb_is_csr0 ? csr_rvalue : mem_wb_final_result0;
assign wb_result1 = mem_wb_final_result1;

assign rf_we0    = wb_exec0 && mem_wb_gr_we0 && !wb_ex0;
assign rf_waddr0 = mem_wb_dest0;
assign rf_wdata0 = wb_result0;

assign rf_we1    = wb_exec1 && mem_wb_gr_we1 && !wb_ex1;
assign rf_waddr1 = mem_wb_dest1;
assign rf_wdata1 = wb_result1;

assign wb_csr_we      = wb_exec0 && mem_wb_is_csr0 && mem_wb_csr_we0 && !wb_ex0;
assign wb_ex          = wb_ex0 || wb_ex1;
assign wb_ecode       = wb_ex0 ? mem_wb_ecode0 : mem_wb_ecode1;
assign wb_pc          = wb_ex0 ? mem_wb_pc0    : mem_wb_pc1;
assign wb_vaddr       = wb_ex0 ? mem_wb_vaddr0 : mem_wb_vaddr1;
assign ertn_flush     = wb_exec0 && mem_wb_ertn0 && !wb_ex0;
assign pipeline_flush = wb_refetch || wb_ex || ertn_flush;
assign redirect_pc    = wb_refetch ? mem_wb_pc0 :
                        wb_ex      ? ex_entry   : ertn_entry;

assign tlb_we      = (wb_exec0 && mem_wb_tlbwr0 && !wb_ex0) || tlb_fill_we;
assign tlbrd_we    = wb_exec0 && mem_wb_tlbrd0 && !wb_ex0;
assign tlb_fill_we = wb_exec0 && mem_wb_tlbfill0 && !wb_ex0;
assign tlbsrch_we  = wb_exec0 && mem_wb_tlbsrch0 && !wb_ex0;

// In-order Debug Trace Commit FIFO with empty-FIFO zero-latency bypass.
// Note: NEVER flush on pipeline_flush — entries already committed architecturally!
wire        dbg_push0 = rf_we0 && (mem_wb_dest0 != 5'd0);
wire        dbg_push1 = rf_we1 && (mem_wb_dest1 != 5'd0);
wire [68:0] dbg_rec0  = {mem_wb_pc0, mem_wb_dest0, wb_result0};
wire [68:0] dbg_rec1  = {mem_wb_pc1, mem_wb_dest1, wb_result1};
wire [68:0] dbg_front = dbg_fifo[dbg_head];

wire dbg_pop = !dbg_fifo_empty;
wire [1:0] dbg_enq_cnt =
    !dbg_fifo_empty ? ({1'b0, dbg_push0} + {1'b0, dbg_push1}) :
    (dbg_push0 && dbg_push1) ? 2'd1 : 2'd0;

wire [4:0] dbg_tail_p1 = dbg_tail + 5'd1;

always @(posedge clk) begin
    if (reset) begin
        dbg_head    <= 5'd0;
        dbg_tail    <= 5'd0;
        dbg_count   <= 6'd0;
        dbg_last_pc <= 32'b0;
    end else begin
        if (wb_exec1 && !wb_ex1)
            dbg_last_pc <= mem_wb_pc1;
        else if (wb_exec0 && !wb_ex0)
            dbg_last_pc <= mem_wb_pc0;

        if (!dbg_fifo_empty) begin
            if (dbg_push0)
                dbg_fifo[dbg_tail] <= dbg_rec0;
            if (dbg_push1)
                dbg_fifo[dbg_push0 ? dbg_tail_p1 : dbg_tail] <= dbg_rec1;
        end else if (dbg_push0 && dbg_push1) begin
            // Slot 0 bypasses straight to debug_wb_*; enqueue Slot 1 for next cycle.
            dbg_fifo[dbg_tail] <= dbg_rec1;
        end

        dbg_head  <= dbg_head  + {4'b0, dbg_pop};
        dbg_tail  <= dbg_tail  + {3'b0, dbg_enq_cnt};
        dbg_count <= dbg_count + {4'b0, dbg_enq_cnt} - {5'b0, dbg_pop};
    end
end

assign debug_wb_rf_we =
    !dbg_fifo_empty           ? 4'b1111 :
    (dbg_push0 || dbg_push1)  ? 4'b1111 : 4'b0000;

assign debug_wb_pc =
    !dbg_fifo_empty ? dbg_front[68:37] :
    dbg_push0       ? mem_wb_pc0 :
    dbg_push1       ? mem_wb_pc1 :
    mem_wb_valid0   ? mem_wb_pc0 : dbg_last_pc;

assign debug_wb_rf_wnum =
    !dbg_fifo_empty ? dbg_front[36:32] :
    dbg_push0       ? mem_wb_dest0 :
    dbg_push1       ? mem_wb_dest1 : 5'd0;

assign debug_wb_rf_wdata =
    !dbg_fifo_empty ? dbg_front[31:0] :
    dbg_push0       ? wb_result0 :
    dbg_push1       ? wb_result1 : 32'b0;

endmodule
