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
    output wire        has_int,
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

wire [31:0] csr_rvalue;
wire        wb_csr_we;
wire        wb_ex;
wire        ertn_flush;
wire [31:0] ex_entry;
wire [31:0] ertn_entry;
wire [1:0]  current_plv;
wire [5:0]  wb_ecode;
reg [31:0] mem_wb_final_result;
reg [31:0] mem_wb_pc;
reg        mem_wb_is_csr;
reg [31:0] mem_wb_csr_wmask;
reg [31:0] mem_wb_csr_wvalue;
reg        mem_wb_syscall;
reg        mem_wb_ertn;
reg        mem_wb_exception;
reg [5:0]  mem_wb_ecode;
reg [31:0] mem_wb_vaddr;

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
assign rf_we    = !reset && mem_wb_gr_we && mem_wb_valid && !wb_ex;
assign rf_waddr = mem_wb_dest;
assign rf_wdata = wb_result;
assign wb_csr_we = !reset && mem_wb_valid && mem_wb_is_csr && mem_wb_csr_we && !wb_ex;
assign wb_ex     = !reset && mem_wb_valid && mem_wb_exception;
assign wb_ecode  = mem_wb_ecode;
assign ertn_flush= !reset && mem_wb_valid && mem_wb_ertn && !wb_ex;
assign pipeline_flush = wb_ex || ertn_flush;
assign redirect_pc = wb_ex ? ex_entry:ertn_entry;

csr u_csr(
    .clk(clk),
    .reset(reset),
    .csr_num(mem_wb_csr_num),
    .csr_wmask(mem_wb_csr_wmask),
    .csr_wvalue(mem_wb_csr_wvalue),
    .csr_rvalue(csr_rvalue),
    .csr_we(wb_csr_we),
    .wb_ecode(wb_ecode),
    .wb_esubcode(9'b0),
    .wb_pc(mem_wb_pc),
    .wb_vaddr(mem_wb_vaddr),
    .hw_int(8'b0),
    .has_int(has_int),
    .current_plv(current_plv),
    .wb_ex(wb_ex),
    .ex_entry(ex_entry),
    .ertn_entry(ertn_entry),
    .ertn_flush(ertn_flush)
);

assign wb_result = mem_wb_is_csr ? csr_rvalue : mem_wb_final_result;
assign debug_wb_pc       = mem_wb_pc;
assign debug_wb_rf_we    = {4{rf_we}};
assign debug_wb_rf_wnum  = mem_wb_dest;
assign debug_wb_rf_wdata = wb_result;

endmodule
