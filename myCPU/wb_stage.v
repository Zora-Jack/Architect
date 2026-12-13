// MEM/WB registers, architectural commit, CSR redirects and writeback trace.
module wb_stage(
    input  wire        clk,
    input  wire        reset,
    input  wire        mem_to_wb_valid,
    input  wire [31:0] final_result,
    input  wire        ex_mem_gr_we,
    input  wire [4:0]  ex_mem_dest,
    input  wire [31:0] ex_mem_pc,
    input  wire        ex_mem_is_csr,
    input  wire        ex_mem_csr_we,
    input  wire [13:0] ex_mem_csr_num,
    input  wire [31:0] ex_mem_csr_wmask,
    input  wire [31:0] ex_mem_csr_wvalue,
    input  wire        ex_mem_syscall,
    input  wire        ex_mem_ertn,
    input  wire        ex_mem_refetch,
    input  wire        ex_mem_tlbwr,
    input  wire        ex_mem_tlbsrch,
    input  wire        ex_mem_tlbsrch_found,
    input  wire [3:0]  ex_mem_tlbsrch_index,
    input  wire        ex_mem_tlbfill,
    input  wire        ex_mem_tlbrd,
    input  wire        ex_mem_exception,
    input  wire [5:0]  ex_mem_ecode,
    input  wire [31:0] ex_mem_vaddr,
    output wire [31:0] debug_wb_pc,
    output wire [3:0]  debug_wb_rf_we,
    output wire [4:0]  debug_wb_rf_wnum,
    output wire [31:0] debug_wb_rf_wdata,
    output wire [31:0] wb_result,
    output wire        pipeline_flush,
    output wire [31:0] redirect_pc,
    input  wire [31:0] csr_rvalue,
    input  wire [31:0] ex_entry,
    input  wire [31:0] ertn_entry,
    output wire        tlb_we,
    output wire        tlb_fill_we,
    output wire        tlbsrch_we,
    output reg         mem_wb_tlbsrch_found,
    output reg  [3:0]  mem_wb_tlbsrch_index,
    output wire        tlbrd_we,
    output wire        wb_csr_we,
    output wire        wb_ex,
    output wire        ertn_flush,
    output wire [5:0]  wb_ecode,
    output reg  [31:0] mem_wb_pc,
    output reg  [31:0] mem_wb_vaddr,
    output reg  [31:0] mem_wb_csr_wmask,
    output reg  [31:0] mem_wb_csr_wvalue,
    output wire        wb_allowin,
    output wire        rf_we,
    output wire [4:0]  rf_waddr,
    output wire [31:0] rf_wdata,
    output reg [4:0]  mem_wb_dest,
    output reg        mem_wb_gr_we,
    output reg        mem_wb_valid,
    output reg        mem_wb_csr_we,
    output reg [13:0] mem_wb_csr_num
);

wire wb_refetch;
wire wb_exec;
reg [31:0] mem_wb_final_result;
reg        mem_wb_is_csr;
reg        mem_wb_syscall;
reg        mem_wb_ertn;
reg        mem_wb_refetch;
reg        mem_wb_tlbwr;
reg        mem_wb_tlbsrch;
reg        mem_wb_tlbfill;
reg        mem_wb_tlbrd;
reg        mem_wb_exception;
reg [5:0]  mem_wb_ecode;

assign wb_refetch = !reset && mem_wb_valid && mem_wb_refetch;
assign wb_exec    = !reset && mem_wb_valid && !mem_wb_refetch;

always @(posedge clk)begin
    if (reset || pipeline_flush) begin
        mem_wb_valid <= 1'b0;
    end
    else if (wb_allowin)begin
        mem_wb_valid <= mem_to_wb_valid;
    end
    if (mem_to_wb_valid && wb_allowin)begin
        mem_wb_is_csr <= ex_mem_is_csr;
        mem_wb_csr_we <= ex_mem_csr_we;
        mem_wb_csr_num <= ex_mem_csr_num;
        mem_wb_csr_wmask <= ex_mem_csr_wmask;
        mem_wb_csr_wvalue <= ex_mem_csr_wvalue;
        mem_wb_syscall <= ex_mem_syscall;
        mem_wb_ertn <= ex_mem_ertn;
        mem_wb_refetch<= ex_mem_refetch;
        mem_wb_tlbwr<= ex_mem_tlbwr;
        mem_wb_tlbsrch       <= ex_mem_tlbsrch;
        mem_wb_tlbsrch_found <= ex_mem_tlbsrch_found;
        mem_wb_tlbsrch_index <= ex_mem_tlbsrch_index;
        mem_wb_tlbfill<= ex_mem_tlbfill;
        mem_wb_tlbrd<= ex_mem_tlbrd;
        mem_wb_exception <= ex_mem_exception;
        mem_wb_ecode <= ex_mem_ecode;
        mem_wb_vaddr <= ex_mem_vaddr;
        mem_wb_gr_we <= ex_mem_gr_we;
        mem_wb_final_result <= final_result;
        mem_wb_dest <= ex_mem_dest;
        mem_wb_pc <= ex_mem_pc;
    end
end

assign wb_allowin = 1'b1;
assign rf_we    = wb_exec && mem_wb_gr_we && !wb_ex;
assign rf_waddr = mem_wb_dest;
assign rf_wdata = wb_result;
assign wb_csr_we = wb_exec && mem_wb_is_csr && mem_wb_csr_we && !wb_ex;
assign wb_ex     = wb_exec && mem_wb_exception;
assign wb_ecode  = mem_wb_ecode;
assign ertn_flush= wb_exec && mem_wb_ertn && !wb_ex;
assign pipeline_flush = wb_refetch || wb_ex || ertn_flush;
assign redirect_pc = wb_refetch ? mem_wb_pc:
                        wb_ex ? ex_entry:ertn_entry;
assign tlb_we = (wb_exec && mem_wb_tlbwr && !wb_ex) || tlb_fill_we;
assign tlbrd_we = wb_exec && mem_wb_tlbrd && !wb_ex;
assign tlb_fill_we = wb_exec && mem_wb_tlbfill && !wb_ex;
assign tlbsrch_we = wb_exec && mem_wb_tlbsrch && !wb_ex;


assign wb_result = mem_wb_is_csr ? csr_rvalue : mem_wb_final_result;
assign debug_wb_pc       = mem_wb_pc;
assign debug_wb_rf_we    = {4{rf_we}};
assign debug_wb_rf_wnum  = mem_wb_dest;
assign debug_wb_rf_wdata = wb_result;

endmodule
