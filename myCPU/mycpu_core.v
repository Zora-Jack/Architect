// Pipeline interconnect. Each receiving stage owns its input registers.
module mycpu_core(
    input  wire        clk,
    input  wire        resetn,
    // inst sram interface
    output wire        inst_sram_req,
    output wire        inst_sram_wr,
    output wire [1:0]  inst_sram_size,
    output wire [3:0]  inst_sram_wstrb,
    output wire [31:0] inst_sram_addr,
    output wire [31:0] inst_sram_wdata,
    input  wire        inst_sram_addr_ok,
    input  wire        inst_sram_data_ok,
    input  wire [31:0] inst_sram_rdata,
    // data sram interface
    output wire        data_sram_req,
    output wire        data_sram_wr,
    output wire [1:0]  data_sram_size,
    output wire [3:0]  data_sram_wstrb,
    output wire [31:0] data_sram_addr,
    output wire [31:0] data_sram_wdata,
    input  wire        data_sram_addr_ok,
    input  wire        data_sram_data_ok,
    input  wire [31:0] data_sram_rdata,
    // trace debug interface
    output wire [31:0] debug_wb_pc,
    output wire [ 3:0] debug_wb_rf_we,
    output wire [ 4:0] debug_wb_rf_wnum,
    output wire [31:0] debug_wb_rf_wdata
);
reg         reset;
always @(posedge clk) reset <= ~resetn;

// Named connections carry handshakes, operands, forwarding data and redirects.
wire        br_taken;
wire [31:0] br_target;
wire [11:0] alu_op;
wire [2:0]  mul_op;
wire [3:0]  div_op;
wire        res_from_mem;
wire        gr_we;
wire [4:0]  dest;
wire [31:0] rkd_value;
wire        is_mul;
wire        is_div;
wire        inst_syscall;
wire        inst_ertn;
wire        inst_csr;
wire [13:0] id_csr_num;
wire        id_csr_we;
wire [31:0] id_csr_wmask;
wire [31:0] id_csr_wvalue;
wire [31:0] wb_result;
wire        pipeline_flush;
wire [31:0] redirect_pc;
wire        mem_redirect_pending;
wire        data_addr_fire;
wire        inst_rdcntvh_w;
wire        inst_rdcntid;
wire        inst_counter;
wire        has_int;
wire        id_exception;
wire [5:0]  id_ecode;
wire        ex_exception;
wire [5:0]  ex_ecode;
wire [31:0] ex_forward_result;
wire        fetch_redirect;
wire        id_allowin;
wire        id_to_ex_valid;
wire        ex_allowin;
wire        ex_to_mem_valid;
wire        mem_allowin;
wire        mem_ready_go;
wire        mem_to_wb_valid;
wire        wb_allowin;
wire        rf_we;
wire [4:0]  rf_waddr;
wire [31:0] rf_wdata;
wire        stall;
wire [31:0] alu_src1;
wire [31:0] alu_src2;
wire [31:0] alu_result;
wire [32:0] mul_src1;
wire [32:0] mul_src2;
wire [32:0] div_src1;
wire [32:0] div_src2;
wire [31:0] div_result;
wire [31:0] op_result;
wire [31:0] final_result;
wire [31:0] pc_reg;
wire        id_ex_is_mul;
wire        id_ex_is_div;
wire        id_ex_res_from_mem;
wire        ex_mem_res_from_mem;
wire [31:0] ex_mem_op_result;
wire        id_ex_gr_we;
wire [4:0]  id_ex_dest;
wire [31:0] id_ex_pc;
wire        id_ex_valid;
wire        id_ex_is_csr;
wire        id_ex_csr_we;
wire [13:0] id_ex_csr_num;
wire [31:0] id_ex_csr_wmask;
wire [31:0] id_ex_csr_wvalue;
wire        id_ex_syscall;
wire        id_ex_ertn;
wire        id_ex_exception;
wire [5:0]  id_ex_ecode;
wire [3:0]  mem_we_loc;
wire        mem_signed;
wire [3:0]  mem_re_loc;
wire        id_ex_mem_signed;
wire [3:0]  id_ex_mem_re_loc;
wire        ex_mem_gr_we;
wire [4:0]  ex_mem_dest;
wire [31:0] ex_mem_pc;
wire        ex_mem_valid;
wire        ex_mem_is_csr;
wire        ex_mem_csr_we;
wire [13:0] ex_mem_csr_num;
wire [31:0] ex_mem_csr_wmask;
wire [31:0] ex_mem_csr_wvalue;
wire        ex_mem_syscall;
wire        ex_mem_ertn;
wire        ex_mem_exception;
wire [5:0]  ex_mem_ecode;
wire [31:0] ex_mem_vaddr;
wire [4:0]  mem_wb_dest;
wire        mem_wb_gr_we;
wire        mem_wb_valid;
wire        mem_wb_csr_we;
wire [13:0] mem_wb_csr_num;
wire        if_to_id_valid;
wire        if_to_id_adef;
wire [31:0] if_to_id_pc;
wire [31:0] if_to_id_inst;

if_stage u_if_stage (
    .clk(clk),
    .reset(reset),
    .inst_sram_addr_ok(inst_sram_addr_ok),
    .inst_sram_data_ok(inst_sram_data_ok),
    .inst_sram_rdata(inst_sram_rdata),
    .br_taken(br_taken),
    .br_target(br_target),
    .pipeline_flush(pipeline_flush),
    .redirect_pc(redirect_pc),
    .id_allowin(id_allowin),
    .stall(stall),
    .inst_sram_req(inst_sram_req),
    .inst_sram_wr(inst_sram_wr),
    .inst_sram_size(inst_sram_size),
    .inst_sram_wstrb(inst_sram_wstrb),
    .inst_sram_addr(inst_sram_addr),
    .inst_sram_wdata(inst_sram_wdata),
    .fetch_redirect(fetch_redirect),
    .if_to_id_valid(if_to_id_valid),
    .if_to_id_adef(if_to_id_adef),
    .if_to_id_pc(if_to_id_pc),
    .if_to_id_inst(if_to_id_inst)
);

id_stage u_id_stage (
    .clk(clk),
    .reset(reset),
    .wb_result(wb_result),
    .pipeline_flush(pipeline_flush),
    .has_int(has_int),
    .ex_forward_result(ex_forward_result),
    .fetch_redirect(fetch_redirect),
    .ex_allowin(ex_allowin),
    .mem_ready_go(mem_ready_go),
    .mem_to_wb_valid(mem_to_wb_valid),
    .rf_we(rf_we),
    .rf_waddr(rf_waddr),
    .rf_wdata(rf_wdata),
    .div_result(div_result),
    .final_result(final_result),
    .id_ex_is_mul(id_ex_is_mul),
    .id_ex_is_div(id_ex_is_div),
    .id_ex_res_from_mem(id_ex_res_from_mem),
    .ex_mem_res_from_mem(ex_mem_res_from_mem),
    .ex_mem_op_result(ex_mem_op_result),
    .id_ex_gr_we(id_ex_gr_we),
    .id_ex_dest(id_ex_dest),
    .id_ex_valid(id_ex_valid),
    .id_ex_is_csr(id_ex_is_csr),
    .id_ex_csr_we(id_ex_csr_we),
    .id_ex_csr_num(id_ex_csr_num),
    .ex_mem_gr_we(ex_mem_gr_we),
    .ex_mem_dest(ex_mem_dest),
    .ex_mem_valid(ex_mem_valid),
    .ex_mem_is_csr(ex_mem_is_csr),
    .ex_mem_csr_we(ex_mem_csr_we),
    .ex_mem_csr_num(ex_mem_csr_num),
    .mem_wb_dest(mem_wb_dest),
    .mem_wb_gr_we(mem_wb_gr_we),
    .mem_wb_valid(mem_wb_valid),
    .mem_wb_csr_we(mem_wb_csr_we),
    .mem_wb_csr_num(mem_wb_csr_num),
    .if_to_id_valid(if_to_id_valid),
    .if_to_id_adef(if_to_id_adef),
    .if_to_id_pc(if_to_id_pc),
    .if_to_id_inst(if_to_id_inst),
    .br_taken(br_taken),
    .br_target(br_target),
    .alu_op(alu_op),
    .mul_op(mul_op),
    .div_op(div_op),
    .res_from_mem(res_from_mem),
    .gr_we(gr_we),
    .dest(dest),
    .rkd_value(rkd_value),
    .is_mul(is_mul),
    .is_div(is_div),
    .inst_syscall(inst_syscall),
    .inst_ertn(inst_ertn),
    .inst_csr(inst_csr),
    .id_csr_num(id_csr_num),
    .id_csr_we(id_csr_we),
    .id_csr_wmask(id_csr_wmask),
    .id_csr_wvalue(id_csr_wvalue),
    .inst_rdcntvh_w(inst_rdcntvh_w),
    .inst_rdcntid(inst_rdcntid),
    .inst_counter(inst_counter),
    .id_exception(id_exception),
    .id_ecode(id_ecode),
    .id_allowin(id_allowin),
    .id_to_ex_valid(id_to_ex_valid),
    .stall(stall),
    .alu_src1(alu_src1),
    .alu_src2(alu_src2),
    .mul_src1(mul_src1),
    .mul_src2(mul_src2),
    .div_src1(div_src1),
    .div_src2(div_src2),
    .pc_reg(pc_reg),
    .mem_we_loc(mem_we_loc),
    .mem_signed(mem_signed),
    .mem_re_loc(mem_re_loc)
);

ex_stage u_ex_stage (
    .clk(clk),
    .reset(reset),
    .data_sram_addr_ok(data_sram_addr_ok),
    .alu_op(alu_op),
    .mul_op(mul_op),
    .div_op(div_op),
    .res_from_mem(res_from_mem),
    .gr_we(gr_we),
    .dest(dest),
    .rkd_value(rkd_value),
    .is_mul(is_mul),
    .is_div(is_div),
    .inst_syscall(inst_syscall),
    .inst_ertn(inst_ertn),
    .inst_csr(inst_csr),
    .id_csr_num(id_csr_num),
    .id_csr_we(id_csr_we),
    .id_csr_wmask(id_csr_wmask),
    .id_csr_wvalue(id_csr_wvalue),
    .pipeline_flush(pipeline_flush),
    .mem_redirect_pending(mem_redirect_pending),
    .inst_rdcntvh_w(inst_rdcntvh_w),
    .inst_rdcntid(inst_rdcntid),
    .inst_counter(inst_counter),
    .id_exception(id_exception),
    .id_ecode(id_ecode),
    .id_to_ex_valid(id_to_ex_valid),
    .mem_allowin(mem_allowin),
    .alu_src1(alu_src1),
    .alu_src2(alu_src2),
    .mul_src1(mul_src1),
    .mul_src2(mul_src2),
    .div_src1(div_src1),
    .div_src2(div_src2),
    .pc_reg(pc_reg),
    .mem_we_loc(mem_we_loc),
    .mem_signed(mem_signed),
    .mem_re_loc(mem_re_loc),
    .data_sram_req(data_sram_req),
    .data_sram_wr(data_sram_wr),
    .data_sram_size(data_sram_size),
    .data_sram_wstrb(data_sram_wstrb),
    .data_sram_addr(data_sram_addr),
    .data_sram_wdata(data_sram_wdata),
    .data_addr_fire(data_addr_fire),
    .ex_exception(ex_exception),
    .ex_ecode(ex_ecode),
    .ex_forward_result(ex_forward_result),
    .ex_allowin(ex_allowin),
    .ex_to_mem_valid(ex_to_mem_valid),
    .alu_result(alu_result),
    .div_result(div_result),
    .op_result(op_result),
    .id_ex_is_mul(id_ex_is_mul),
    .id_ex_is_div(id_ex_is_div),
    .id_ex_res_from_mem(id_ex_res_from_mem),
    .id_ex_gr_we(id_ex_gr_we),
    .id_ex_dest(id_ex_dest),
    .id_ex_pc(id_ex_pc),
    .id_ex_valid(id_ex_valid),
    .id_ex_is_csr(id_ex_is_csr),
    .id_ex_csr_we(id_ex_csr_we),
    .id_ex_csr_num(id_ex_csr_num),
    .id_ex_csr_wmask(id_ex_csr_wmask),
    .id_ex_csr_wvalue(id_ex_csr_wvalue),
    .id_ex_syscall(id_ex_syscall),
    .id_ex_ertn(id_ex_ertn),
    .id_ex_exception(id_ex_exception),
    .id_ex_ecode(id_ex_ecode),
    .id_ex_mem_signed(id_ex_mem_signed),
    .id_ex_mem_re_loc(id_ex_mem_re_loc)
);

mem_stage u_mem_stage (
    .clk(clk),
    .reset(reset),
    .data_sram_data_ok(data_sram_data_ok),
    .data_sram_rdata(data_sram_rdata),
    .pipeline_flush(pipeline_flush),
    .data_addr_fire(data_addr_fire),
    .ex_exception(ex_exception),
    .ex_ecode(ex_ecode),
    .ex_to_mem_valid(ex_to_mem_valid),
    .wb_allowin(wb_allowin),
    .alu_result(alu_result),
    .op_result(op_result),
    .id_ex_res_from_mem(id_ex_res_from_mem),
    .id_ex_gr_we(id_ex_gr_we),
    .id_ex_dest(id_ex_dest),
    .id_ex_pc(id_ex_pc),
    .id_ex_is_csr(id_ex_is_csr),
    .id_ex_csr_we(id_ex_csr_we),
    .id_ex_csr_num(id_ex_csr_num),
    .id_ex_csr_wmask(id_ex_csr_wmask),
    .id_ex_csr_wvalue(id_ex_csr_wvalue),
    .id_ex_syscall(id_ex_syscall),
    .id_ex_ertn(id_ex_ertn),
    .id_ex_exception(id_ex_exception),
    .id_ex_ecode(id_ex_ecode),
    .id_ex_mem_signed(id_ex_mem_signed),
    .id_ex_mem_re_loc(id_ex_mem_re_loc),
    .mem_redirect_pending(mem_redirect_pending),
    .mem_allowin(mem_allowin),
    .mem_ready_go(mem_ready_go),
    .mem_to_wb_valid(mem_to_wb_valid),
    .final_result(final_result),
    .ex_mem_res_from_mem(ex_mem_res_from_mem),
    .ex_mem_op_result(ex_mem_op_result),
    .ex_mem_gr_we(ex_mem_gr_we),
    .ex_mem_dest(ex_mem_dest),
    .ex_mem_pc(ex_mem_pc),
    .ex_mem_valid(ex_mem_valid),
    .ex_mem_is_csr(ex_mem_is_csr),
    .ex_mem_csr_we(ex_mem_csr_we),
    .ex_mem_csr_num(ex_mem_csr_num),
    .ex_mem_csr_wmask(ex_mem_csr_wmask),
    .ex_mem_csr_wvalue(ex_mem_csr_wvalue),
    .ex_mem_syscall(ex_mem_syscall),
    .ex_mem_ertn(ex_mem_ertn),
    .ex_mem_exception(ex_mem_exception),
    .ex_mem_ecode(ex_mem_ecode),
    .ex_mem_vaddr(ex_mem_vaddr)
);

wb_stage u_wb_stage (
    .clk(clk),
    .reset(reset),
    .mem_to_wb_valid(mem_to_wb_valid),
    .final_result(final_result),
    .ex_mem_gr_we(ex_mem_gr_we),
    .ex_mem_dest(ex_mem_dest),
    .ex_mem_pc(ex_mem_pc),
    .ex_mem_is_csr(ex_mem_is_csr),
    .ex_mem_csr_we(ex_mem_csr_we),
    .ex_mem_csr_num(ex_mem_csr_num),
    .ex_mem_csr_wmask(ex_mem_csr_wmask),
    .ex_mem_csr_wvalue(ex_mem_csr_wvalue),
    .ex_mem_syscall(ex_mem_syscall),
    .ex_mem_ertn(ex_mem_ertn),
    .ex_mem_exception(ex_mem_exception),
    .ex_mem_ecode(ex_mem_ecode),
    .ex_mem_vaddr(ex_mem_vaddr),
    .debug_wb_pc(debug_wb_pc),
    .debug_wb_rf_we(debug_wb_rf_we),
    .debug_wb_rf_wnum(debug_wb_rf_wnum),
    .debug_wb_rf_wdata(debug_wb_rf_wdata),
    .wb_result(wb_result),
    .pipeline_flush(pipeline_flush),
    .redirect_pc(redirect_pc),
    .has_int(has_int),
    .wb_allowin(wb_allowin),
    .rf_we(rf_we),
    .rf_waddr(rf_waddr),
    .rf_wdata(rf_wdata),
    .mem_wb_dest(mem_wb_dest),
    .mem_wb_gr_we(mem_wb_gr_we),
    .mem_wb_valid(mem_wb_valid),
    .mem_wb_csr_we(mem_wb_csr_we),
    .mem_wb_csr_num(mem_wb_csr_num)
);

endmodule
