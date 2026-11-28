// EX/MEM registers, data response handshake and load result formatting.
module mem_stage(
    input  wire        clk,
    input  wire        reset,
    input  wire        data_sram_data_ok,
    input  wire [31:0] data_sram_rdata,
    input  wire        pipeline_flush,
    input  wire        data_addr_fire,
    input  wire        ex_exception,
    input  wire [5:0]  ex_ecode,
    input  wire        ex_to_mem_valid,
    input  wire        wb_allowin,
    input  wire [31:0] alu_result,
    input  wire [31:0] op_result,
    input  wire        id_ex_res_from_mem,
    input  wire        id_ex_gr_we,
    input  wire [4:0]  id_ex_dest,
    input  wire [31:0] id_ex_pc,
    input  wire        id_ex_is_csr,
    input  wire        id_ex_csr_we,
    input  wire [13:0] id_ex_csr_num,
    input  wire [31:0] id_ex_csr_wmask,
    input  wire [31:0] id_ex_csr_wvalue,
    input  wire        id_ex_syscall,
    input  wire        id_ex_ertn,
    input  wire        id_ex_refetch,
    input  wire        id_ex_tlbwr,
    input  wire        id_ex_tlbsrch,
    input  wire        tlbsrch_found,
    input  wire [3:0]  tlbsrch_index,
    input  wire        id_ex_tlbfill,
    input  wire        id_ex_tlbrd,
    input  wire        id_ex_exception,
    input  wire [5:0]  id_ex_ecode,
    input  wire        id_ex_mem_signed,
    input  wire [3:0]  id_ex_mem_re_loc,
    output wire        mem_redirect_pending,
    output wire        mem_allowin,
    output wire        mem_ready_go,
    output wire        mem_to_wb_valid,
    output wire [31:0] final_result,
    output reg        ex_mem_res_from_mem,
    output reg [31:0] ex_mem_op_result,
    output reg        ex_mem_gr_we,
    output reg [4:0]  ex_mem_dest,
    output reg [31:0] ex_mem_pc,
    output reg        ex_mem_valid,
    output reg        ex_mem_is_csr,
    output reg        ex_mem_csr_we,
    output reg [13:0] ex_mem_csr_num,
    output reg [31:0] ex_mem_csr_wmask,
    output reg [31:0] ex_mem_csr_wvalue,
    output reg        ex_mem_syscall,
    output reg        ex_mem_ertn,
    output reg        ex_mem_refetch,
    output reg        ex_mem_tlbwr,
    output reg        ex_mem_tlbsrch,
    output reg        ex_mem_tlbsrch_found,
    output reg [3:0]  ex_mem_tlbsrch_index,
    output reg        ex_mem_tlbfill,
    output reg        ex_mem_tlbrd,
    output reg        ex_mem_exception,
    output reg [5:0]  ex_mem_ecode,
    output reg [31:0] ex_mem_vaddr
);

reg        ex_mem_signed;
reg [3:0]  ex_mem_mem_re;
reg        ex_mem_mem_req;
wire [7:0]  load_byte;
wire [15:0] load_half;
wire [31:0] load_byte_result;
wire [31:0] load_half_result;

wire ex_fetch_addr_fault = id_ex_exception &&
                           ((id_ex_ecode == 6'h08) ||  // ADEF
                            (id_ex_ecode == 6'h3f) ||  // 取指 TLBR
                            (id_ex_ecode == 6'h03) ||  // PIF
                            (id_ex_ecode == 6'h07));   // 取指 PPI
always @(posedge clk)begin
    if (reset || pipeline_flush) begin
        ex_mem_valid <= 1'b0;
        ex_mem_mem_req <= 1'b0;
    end
    else if (mem_allowin)begin
        ex_mem_valid <= ex_to_mem_valid;
        ex_mem_mem_req <= ex_to_mem_valid && data_addr_fire;
    end
    if (ex_to_mem_valid && mem_allowin)begin
        ex_mem_is_csr <= id_ex_is_csr;
        ex_mem_csr_we <= id_ex_csr_we;
        ex_mem_csr_num <= id_ex_csr_num;
        ex_mem_csr_wmask <= id_ex_csr_wmask;
        ex_mem_csr_wvalue <= id_ex_csr_wvalue;
        ex_mem_syscall <= id_ex_syscall;
        ex_mem_ertn <= id_ex_ertn;
        ex_mem_refetch<= id_ex_refetch;
        ex_mem_tlbwr<= id_ex_tlbwr;
        ex_mem_tlbsrch       <= id_ex_tlbsrch;
        ex_mem_tlbsrch_found <= tlbsrch_found;
        ex_mem_tlbsrch_index <= tlbsrch_index;
        ex_mem_tlbfill<= id_ex_tlbfill;
        ex_mem_tlbrd<= id_ex_tlbrd;
        ex_mem_exception <= ex_exception;
        ex_mem_ecode <= ex_ecode;
        ex_mem_vaddr <= ex_fetch_addr_fault ? id_ex_pc : alu_result;
        ex_mem_op_result <= op_result;
        ex_mem_res_from_mem <= id_ex_res_from_mem;
        ex_mem_gr_we <= id_ex_gr_we;
        ex_mem_dest <= id_ex_dest;
        ex_mem_pc <= id_ex_pc;
        ex_mem_signed <= id_ex_mem_signed;
        ex_mem_mem_re <= id_ex_mem_re_loc;
    end
end

assign mem_allowin = !ex_mem_valid||(mem_ready_go && wb_allowin);
assign load_byte =
    (ex_mem_op_result[1:0] == 2'b00) ? data_sram_rdata[7:0]   :
    (ex_mem_op_result[1:0] == 2'b01) ? data_sram_rdata[15:8]  :
    (ex_mem_op_result[1:0] == 2'b10) ? data_sram_rdata[23:16] :
                                      data_sram_rdata[31:24];

// 自然对齐的半字：偏移为 0 或 2
assign load_half = ex_mem_op_result[1]
                 ? data_sram_rdata[31:16]
                 : data_sram_rdata[15:0];
assign load_byte_result = ex_mem_signed
                        ? {{24{load_byte[7]}}, load_byte}
                        : {24'b0, load_byte};

assign load_half_result = ex_mem_signed
                        ? {{16{load_half[15]}}, load_half}
                        : {16'b0, load_half};

assign final_result =
    ({32{!ex_mem_res_from_mem}}
        & ex_mem_op_result)
  | ({32{ex_mem_res_from_mem && (ex_mem_mem_re == 4'b0001)}}
        & load_byte_result)
  | ({32{ex_mem_res_from_mem && (ex_mem_mem_re == 4'b0011)}}
        & load_half_result)
  | ({32{ex_mem_res_from_mem && (ex_mem_mem_re == 4'b1111)}}
        & data_sram_rdata);
assign mem_ready_go = !ex_mem_mem_req || data_sram_data_ok;
assign mem_to_wb_valid = ex_mem_valid && mem_ready_go && !pipeline_flush;
assign mem_redirect_pending = ex_mem_valid && (ex_mem_ertn || ex_mem_exception || ex_mem_refetch);

endmodule
