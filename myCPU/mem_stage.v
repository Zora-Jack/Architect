// Dual-issue EX/MEM registers, shared data response handshake and load formatting.
module mem_stage(
    input  wire        clk,
    input  wire        reset,
    input  wire        data_sram_data_ok,
    input  wire [31:0] data_sram_rdata,
    input  wire        pipeline_flush,
    input  wire        data_addr_fire,
    input  wire        wb_allowin,
    // Slot 0 inputs from EX (full capabilities)
    input  wire        ex_to_mem_valid0,
    input  wire        ex_exception0,
    input  wire [5:0]  ex_ecode0,
    input  wire [31:0] alu_result0,
    input  wire [31:0] op_result0,
    input  wire        id_ex_res_from_mem0,
    input  wire        id_ex_gr_we0,
    input  wire [4:0]  id_ex_dest0,
    input  wire [31:0] id_ex_pc0,
    input  wire        id_ex_is_csr0,
    input  wire        id_ex_csr_we0,
    input  wire [13:0] id_ex_csr_num0,
    input  wire [31:0] id_ex_csr_wmask0,
    input  wire [31:0] id_ex_csr_wvalue0,
    input  wire        id_ex_syscall0,
    input  wire        id_ex_ertn0,
    input  wire        id_ex_refetch0,
    input  wire        id_ex_tlbwr0,
    input  wire        id_ex_tlbsrch0,
    input  wire        tlbsrch_found,
    input  wire [3:0]  tlbsrch_index,
    input  wire        id_ex_tlbfill0,
    input  wire        id_ex_tlbrd0,
    input  wire        id_ex_exception0,
    input  wire [5:0]  id_ex_ecode0,
    input  wire        id_ex_mem_signed0,
    input  wire [3:0]  id_ex_mem_re_loc0,
    // Slot 1 inputs from EX (non-serializing: ALU/MUL/BR/LSU)
    input  wire        ex_to_mem_valid1,
    input  wire        ex_exception1,
    input  wire [5:0]  ex_ecode1,
    input  wire [31:0] alu_result1,
    input  wire [31:0] op_result1,
    input  wire        id_ex_res_from_mem1,
    input  wire        id_ex_gr_we1,
    input  wire [4:0]  id_ex_dest1,
    input  wire [31:0] id_ex_pc1,
    input  wire        id_ex_mem_signed1,
    input  wire [3:0]  id_ex_mem_re_loc1,
    // Handshake & forwarding outputs
    output wire        mem_redirect_pending,
    output wire        mem_allowin,
    output wire        mem_ready_go,
    output wire        mem_to_wb_valid0,
    output wire        mem_to_wb_valid1,
    output wire [31:0] final_result0,
    output wire [31:0] final_result1,
    // Slot 0 registered outputs
    output reg         ex_mem_res_from_mem0,
    output reg  [31:0] ex_mem_op_result0,
    output reg         ex_mem_gr_we0,
    output reg  [4:0]  ex_mem_dest0,
    output reg  [31:0] ex_mem_pc0,
    output reg         ex_mem_valid0,
    output reg         ex_mem_is_csr0,
    output reg         ex_mem_csr_we0,
    output reg  [13:0] ex_mem_csr_num0,
    output reg  [31:0] ex_mem_csr_wmask0,
    output reg  [31:0] ex_mem_csr_wvalue0,
    output reg         ex_mem_syscall0,
    output reg         ex_mem_ertn0,
    output reg         ex_mem_refetch0,
    output reg         ex_mem_tlbwr0,
    output reg         ex_mem_tlbsrch0,
    output reg         ex_mem_tlbsrch_found0,
    output reg  [3:0]  ex_mem_tlbsrch_index0,
    output reg         ex_mem_tlbfill0,
    output reg         ex_mem_tlbrd0,
    output reg         ex_mem_exception0,
    output reg  [5:0]  ex_mem_ecode0,
    output reg  [31:0] ex_mem_vaddr0,
    // Slot 1 registered outputs
    output reg         ex_mem_res_from_mem1,
    output reg  [31:0] ex_mem_op_result1,
    output reg         ex_mem_gr_we1,
    output reg  [4:0]  ex_mem_dest1,
    output reg  [31:0] ex_mem_pc1,
    output reg         ex_mem_valid1,
    output reg         ex_mem_exception1,
    output reg  [5:0]  ex_mem_ecode1,
    output reg  [31:0] ex_mem_vaddr1
);

reg        ex_mem_signed0;
reg [3:0]  ex_mem_mem_re0;
reg        ex_mem_signed1;
reg [3:0]  ex_mem_mem_re1;
reg        ex_mem_mem_req;
reg        mem_data_arrived;
reg [31:0] mem_rdata_buf;

wire ex_fetch_addr_fault0 = id_ex_exception0 &&
                            ((id_ex_ecode0 == 6'h08) ||  // ADEF
                             (id_ex_ecode0 == 6'h3f) ||  // TLBR
                             (id_ex_ecode0 == 6'h03) ||  // PIF
                             (id_ex_ecode0 == 6'h07));   // PPI

always @(posedge clk) begin
    if (reset || pipeline_flush) begin
        ex_mem_valid0    <= 1'b0;
        ex_mem_valid1    <= 1'b0;
        ex_mem_mem_req   <= 1'b0;
        mem_data_arrived <= 1'b0;
        mem_rdata_buf    <= 32'b0;
    end else if (mem_allowin) begin
        ex_mem_valid0    <= ex_to_mem_valid0;
        ex_mem_valid1    <= ex_to_mem_valid1;
        ex_mem_mem_req   <= ex_to_mem_valid0 && data_addr_fire;
        mem_data_arrived <= 1'b0;
    end else if (ex_mem_mem_req && data_sram_data_ok && !mem_data_arrived) begin
        mem_data_arrived <= 1'b1;
        mem_rdata_buf    <= data_sram_rdata;
    end

    if (ex_to_mem_valid0 && mem_allowin) begin
        ex_mem_is_csr0        <= id_ex_is_csr0;
        ex_mem_csr_we0        <= id_ex_csr_we0;
        ex_mem_csr_num0       <= id_ex_csr_num0;
        ex_mem_csr_wmask0     <= id_ex_csr_wmask0;
        ex_mem_csr_wvalue0    <= id_ex_csr_wvalue0;
        ex_mem_syscall0       <= id_ex_syscall0;
        ex_mem_ertn0          <= id_ex_ertn0;
        ex_mem_refetch0       <= id_ex_refetch0;
        ex_mem_tlbwr0         <= id_ex_tlbwr0;
        ex_mem_tlbsrch0       <= id_ex_tlbsrch0;
        ex_mem_tlbsrch_found0 <= tlbsrch_found;
        ex_mem_tlbsrch_index0 <= tlbsrch_index;
        ex_mem_tlbfill0       <= id_ex_tlbfill0;
        ex_mem_tlbrd0         <= id_ex_tlbrd0;
        ex_mem_exception0     <= ex_exception0;
        ex_mem_ecode0         <= ex_ecode0;
        ex_mem_vaddr0         <= ex_fetch_addr_fault0 ? id_ex_pc0 : alu_result0;
        ex_mem_op_result0     <= op_result0;
        ex_mem_res_from_mem0  <= id_ex_res_from_mem0;
        ex_mem_gr_we0         <= id_ex_gr_we0;
        ex_mem_dest0          <= id_ex_dest0;
        ex_mem_pc0            <= id_ex_pc0;
        ex_mem_signed0        <= id_ex_mem_signed0;
        ex_mem_mem_re0        <= id_ex_mem_re_loc0;
    end

    if (ex_to_mem_valid1 && mem_allowin) begin
        ex_mem_exception1    <= ex_exception1;
        ex_mem_ecode1        <= ex_ecode1;
        ex_mem_vaddr1        <= alu_result1;
        ex_mem_op_result1    <= op_result1;
        ex_mem_res_from_mem1 <= id_ex_res_from_mem1;
        ex_mem_gr_we1        <= id_ex_gr_we1;
        ex_mem_dest1         <= id_ex_dest1;
        ex_mem_pc1           <= id_ex_pc1;
        ex_mem_signed1       <= id_ex_mem_signed1;
        ex_mem_mem_re1       <= id_ex_mem_re_loc1;
    end
end

assign mem_ready_go    = !ex_mem_mem_req || mem_data_arrived || data_sram_data_ok;
assign mem_allowin     = !ex_mem_valid0 || (mem_ready_go && wb_allowin);
assign mem_to_wb_valid0 = ex_mem_valid0 && mem_ready_go && !pipeline_flush;
assign mem_to_wb_valid1 = ex_mem_valid1 && mem_ready_go && !pipeline_flush;
assign mem_redirect_pending =
    (ex_mem_valid0 && (ex_mem_ertn0 || ex_mem_exception0 || ex_mem_refetch0)) ||
    (ex_mem_valid1 && ex_mem_exception1);

// Shared load byte/half/word extraction (at most one slot can be a load).
wire [31:0] mem_rdata_eff = mem_data_arrived ? mem_rdata_buf : data_sram_rdata;
wire        load_from_s1  = ex_mem_valid1 && ex_mem_res_from_mem1;
wire [1:0]  load_addr_low = load_from_s1 ? ex_mem_op_result1[1:0] : ex_mem_op_result0[1:0];
wire        load_signed   = load_from_s1 ? ex_mem_signed1         : ex_mem_signed0;
wire [3:0]  load_re       = load_from_s1 ? ex_mem_mem_re1         : ex_mem_mem_re0;

wire [7:0] load_byte =
    (load_addr_low == 2'b00) ? mem_rdata_eff[7:0]   :
    (load_addr_low == 2'b01) ? mem_rdata_eff[15:8]  :
    (load_addr_low == 2'b10) ? mem_rdata_eff[23:16] :
                               mem_rdata_eff[31:24];
wire [15:0] load_half = load_addr_low[1] ? mem_rdata_eff[31:16] : mem_rdata_eff[15:0];
wire [31:0] load_byte_result = load_signed ? {{24{load_byte[7]}}, load_byte} : {24'b0, load_byte};
wire [31:0] load_half_result = load_signed ? {{16{load_half[15]}}, load_half} : {16'b0, load_half};

wire [31:0] load_formatted =
    (load_re == 4'b0001) ? load_byte_result :
    (load_re == 4'b0011) ? load_half_result :
                           mem_rdata_eff;

assign final_result0 = ex_mem_res_from_mem0 ? load_formatted : ex_mem_op_result0;
assign final_result1 = ex_mem_res_from_mem1 ? load_formatted : ex_mem_op_result1;

endmodule
