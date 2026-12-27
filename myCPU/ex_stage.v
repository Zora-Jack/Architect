// ID/EX registers, execution units and the address phase of data accesses.
module ex_stage(
    input  wire        data_tlb_miss,
    input  wire        data_page_invalid,
    input  wire        data_page_priv,
    input  wire        data_page_clean,
    input  wire        clk,
    input  wire        reset,
    input  wire        data_sram_addr_ok,
    input  wire [11:0] alu_op,
    input  wire [2:0]  mul_op,
    input  wire [3:0]  div_op,
    input  wire        res_from_mem,
    input  wire        gr_we,
    input  wire [4:0]  dest,
    input  wire [31:0] rkd_value,
    input  wire        is_mul,
    input  wire        mul_to_src1,
    input  wire        mul_to_src2,
    input  wire        mul_to_store,
    input  wire        is_div,
    input  wire        inst_syscall,
    input  wire        inst_ertn,
    input  wire        inst_csr,
    input  wire [13:0] id_csr_num,
    input  wire        id_csr_we,
    input  wire [31:0] id_csr_wmask,
    input  wire [31:0] id_csr_wvalue,
    input  wire        pipeline_flush,
    input  wire        mem_redirect_pending,
    input  wire        late_redirect,
    input  wire        inst_rdcntvh_w,
    input  wire        inst_rdcntid,
    input  wire        inst_counter,
    input  wire        id_exception,
    input  wire [5:0]  id_ecode,
    input  wire        id_to_ex_valid,
    input  wire        mem_allowin,
    input  wire [31:0] alu_src1,
    input  wire [31:0] alu_src2,
    input  wire [32:0] mul_src1,
    input  wire [32:0] mul_src2,
    input  wire [32:0] div_src1,
    input  wire [32:0] div_src2,
    input  wire [31:0] pc_reg,
    input  wire [3:0]  mem_we_loc,
    input  wire        mem_signed,
    input  wire [3:0]  mem_re_loc,
    input  wire        id_refetch,
    input  wire        inst_tlbwr,
    input  wire        inst_invtlb,
    input  wire [4:0]  id_invtlb_op,
    input  wire        inst_tlbsrch,
    input  wire        tlbsrch_csr_busy,
    input  wire        inst_tlbfill,
    input  wire        inst_tlbrd,
    output wire        data_sram_req,
    output wire        data_sram_wr,
    output wire [1:0]  data_sram_size,
    output wire [3:0]  data_sram_wstrb,
    output wire [31:0] data_vaddr,
    output wire [31:0] data_sram_wdata,
    output wire        data_addr_fire,
    output wire        ex_exception,
    output wire [5:0]  ex_ecode,
    output wire [31:0] ex_forward_result,
    output wire        ex_allowin,
    output wire        ex_to_mem_valid,
    output wire [31:0] alu_result,
    output wire [31:0] div_result,
    output wire [31:0] op_result,
    output reg        id_ex_is_mul,
    output reg        id_ex_is_div,
    output reg        id_ex_res_from_mem,
    output reg        id_ex_gr_we,
    output reg [4:0]  id_ex_dest,
    output reg [31:0] id_ex_pc,
    output reg        id_ex_valid,
    output reg        id_ex_is_csr,
    output reg        id_ex_csr_we,
    output reg [13:0] id_ex_csr_num,
    output reg [31:0] id_ex_csr_wmask,
    output reg [31:0] id_ex_csr_wvalue,
    output reg        id_ex_syscall,
    output reg        id_ex_ertn,
    output reg        id_ex_exception,
    output reg [5:0]  id_ex_ecode,
    output reg        id_ex_mem_signed,
    output reg [3:0]  id_ex_mem_re_loc,
    output reg        id_ex_refetch,
    output reg        id_ex_tlbwr,
    output wire [3:0] tlb_fill_index,
    output wire       ex_invtlb_valid,
    output wire [4:0] ex_invtlb_op,
    output wire [9:0] ex_invtlb_asid,
    output wire [18:0] ex_invtlb_vppn,
    output reg        id_ex_tlbsrch,
    output reg        id_ex_invtlb,
    output reg        id_ex_tlbfill,
    output reg        id_ex_tlbrd
);

wire        ex_store_allowed;
wire        ex_is_mem;
wire        ex_tlbr;
wire        ex_ale;
reg [4:0]  id_ex_invtlb_op;
reg [63:0] stable_counter;
wire        ex_ready_go;
wire [65:0] mul_product;
wire [31:0] mul_result;
wire [79:0] div_product;
reg [11:0] id_ex_alu_op;
reg [31:0] id_ex_alu_src1;
reg [31:0] id_ex_alu_src2;
reg [2:0]  id_ex_mul_op;
reg [32:0] id_ex_mul_src1;
reg [32:0] id_ex_mul_src2;
reg [3:0]  id_ex_div_op;
reg [32:0] id_ex_div_src1;
reg [32:0] id_ex_div_src2;
reg [3:0]  id_ex_mem_we;
reg [31:0] id_ex_rkd_value;
reg        id_ex_is_counter;
reg [31:0] id_ex_counter_value;
wire        div_start;
wire        div_issue;
wire        div_short;
wire [31:0] short_quotient, short_remainder;
wire        div_done;
wire        div_wait;
reg        div_sent;
reg        div_result_valid;
reg [31:0] div_result_buf;

always @(posedge clk) begin
    if (reset)
        stable_counter <= 64'b0;
    else
        stable_counter <= stable_counter + 64'd1;
end
always @(posedge clk) begin
    if (id_to_ex_valid && ex_allowin)begin
        id_ex_exception <= id_exception;
        id_ex_ecode <= id_ecode;
        id_ex_is_counter <= inst_counter;
        id_ex_counter_value <= inst_rdcntvh_w ? stable_counter[63:32] : stable_counter[31:0];
        id_ex_is_csr <= inst_csr || inst_rdcntid;
        id_ex_csr_we <= id_csr_we;
        id_ex_csr_num <= id_csr_num;
        id_ex_csr_wmask <= id_csr_wmask;
        id_ex_csr_wvalue <= id_csr_wvalue;
        id_ex_syscall <= inst_syscall;
        id_ex_ertn <= inst_ertn;
        id_ex_refetch<= id_refetch;
        id_ex_tlbwr<= inst_tlbwr;
        id_ex_invtlb    <= inst_invtlb;
        id_ex_invtlb_op <= id_invtlb_op;
        id_ex_tlbsrch <= inst_tlbsrch;
        id_ex_tlbfill<= inst_tlbfill;
        id_ex_tlbrd<= inst_tlbrd;
        id_ex_alu_op <= alu_op;
        // Register the selected word directly. Do not put the DSP path
        // through the ID branch comparator or replace a store displacement.
        id_ex_alu_src1 <= mul_to_src1 ? mul_result : alu_src1;
        id_ex_alu_src2 <= mul_to_src2 ? mul_result : alu_src2;
        id_ex_mem_we <= mem_we_loc;
        id_ex_rkd_value <= mul_to_store ? mul_result : rkd_value;
        id_ex_res_from_mem <= res_from_mem;
        id_ex_mem_re_loc <= mem_re_loc;
        id_ex_mem_signed <= mem_signed;
        id_ex_gr_we <= gr_we;
        id_ex_dest <= dest;
        id_ex_pc <= pc_reg;
        id_ex_mul_op <= mul_op;
        id_ex_mul_src1 <= mul_src1;
        id_ex_mul_src2 <= mul_src2;
        id_ex_is_mul <= is_mul;
        id_ex_div_op <= div_op;
        id_ex_div_src1 <= div_src1;
        id_ex_div_src2 <= div_src2;
        id_ex_is_div <= is_div && !id_exception;
    end
    if (reset || pipeline_flush) begin
        id_ex_valid <= 1'b0;
    end
    else if (ex_allowin)begin
        // A resolving EX branch advances; only its younger ID slot dies.
        id_ex_valid <= id_to_ex_valid && !late_redirect;
    end
end

always @(posedge clk) begin
    if (reset || pipeline_flush)begin
        div_sent         <= 1'b0;
        div_result_valid <= 1'b0;
        div_result_buf   <= 32'b0;
    end
    else if (ex_allowin)begin
        div_sent         <= 1'b0;
        div_result_valid <= 1'b0;
    end

    else begin
        if (div_issue)
            div_sent <= 1'b1;

        // Both paths use the same holding register under MEM backpressure.
        if (div_issue && div_short) begin
            div_result_valid <= 1'b1;
            div_result_buf <= (id_ex_div_op[1] | id_ex_div_op[3]) ?
                              short_remainder : short_quotient;
        end
        else if (id_ex_valid && id_ex_is_div
            && div_done && !div_result_valid)begin
                div_result_valid <= 1'b1;
                div_result_buf   <= (id_ex_div_op[1] | id_ex_div_op[3]) ?
                    div_product[31:0] : div_product[71:40];
            end
    end
end

wire tlbsrch_wait = id_ex_valid && id_ex_tlbsrch && !id_ex_refetch && !id_ex_exception && tlbsrch_csr_busy;

assign ex_ready_go = id_ex_refetch || (!tlbsrch_wait && !div_wait && (!ex_is_mem || ex_exception || data_addr_fire));
assign ex_allowin = !id_ex_valid || (ex_ready_go && mem_allowin);
//提前取消会被异常冲刷的除法
assign div_issue = !reset && id_ex_valid && id_ex_is_div && !div_sent
                   && !ex_exception && !pipeline_flush && !mem_redirect_pending && !id_ex_refetch;

// Register the early result instead of extending the EX -> ID bypass.
div_shortcut u_div_shortcut(
    .x(id_ex_div_src1), .y(id_ex_div_src2),
    .valid(div_short), .quotient(short_quotient), .remainder(short_remainder)
);
assign div_start = div_issue && !div_short;

div_ip u_div_ip(
    .aclk(clk),
    .aresetn(~(reset || pipeline_flush)),
    .s_axis_dividend_tvalid(div_start),
    .s_axis_divisor_tvalid(div_start),
    .s_axis_dividend_tdata({7'b0,id_ex_div_src1}),
    .s_axis_divisor_tdata({7'b0,id_ex_div_src2}),
    .m_axis_dout_tvalid(div_done),
    .m_axis_dout_tdata(div_product)
);

assign div_wait = id_ex_valid && id_ex_is_div && !div_done && !div_result_valid;
assign div_result = div_result_valid?div_result_buf:
                    (id_ex_div_op[1] | id_ex_div_op[3]) ?
                    div_product[31:0] : div_product[71:40];

mul_ip u_mul_ip(
    .A(id_ex_mul_src1),
    .B(id_ex_mul_src2),
    .P(mul_product)
);
assign mul_result = id_ex_mul_op[0]?mul_product[31:0]:mul_product[63:32];

alu u_alu(
    .alu_op     (id_ex_alu_op    ),
    .alu_src1   (id_ex_alu_src1  ),
    .alu_src2   (id_ex_alu_src2  ),
    .alu_result (alu_result)
    );
assign ex_forward_result = id_ex_is_counter ? id_ex_counter_value : alu_result;
assign op_result = id_ex_is_counter ? id_ex_counter_value :
                    id_ex_is_mul ? mul_result:
                    id_ex_is_div ? div_result:alu_result;
assign tlb_fill_index = stable_counter[3:0];

wire ex_check_page = id_ex_valid && ex_is_mem && !id_ex_refetch && !id_ex_exception && !ex_ale;
wire ex_is_store = |id_ex_mem_we;
assign ex_tlbr = ex_check_page && data_tlb_miss;
wire ex_pil = ex_check_page && id_ex_res_from_mem && data_page_invalid;
wire ex_pis = ex_check_page && ex_is_store        && data_page_invalid;
wire ex_ppi = ex_check_page && data_page_priv;
wire ex_pme = ex_check_page && ex_is_store        && data_page_clean;

// 字访问检查低两位，半字访问检查最低位；字节访问始终对齐。
assign ex_ale = (id_ex_res_from_mem || (|id_ex_mem_we)) &&
                (((id_ex_mem_re_loc == 4'b1111 || id_ex_mem_we == 4'b1111)
                  && (|alu_result[1:0])) ||
                 ((id_ex_mem_re_loc == 4'b0011 || id_ex_mem_we == 4'b0011)
                  && alu_result[0]));
assign ex_exception = id_ex_exception || ex_ale || ex_tlbr ||
                      ex_pil || ex_pis || ex_ppi || ex_pme;
assign ex_ecode = id_ex_exception ? id_ex_ecode :
                  ex_ale  ? 6'h09 :  // ALE：访存地址未按访问宽度对齐
                  ex_tlbr ? 6'h3f :  // TLBR
                  ex_pil  ? 6'h01 :  // PIL
                  ex_pis  ? 6'h02 :  // PIS
                  ex_ppi  ? 6'h07 :  // PPI
                  ex_pme  ? 6'h04 :  // PME
                            6'h00;   // ex_exception=0 时的默认值

assign ex_is_mem = id_ex_res_from_mem || (|id_ex_mem_we);

assign ex_to_mem_valid = id_ex_valid && ex_ready_go && !pipeline_flush;
assign ex_store_allowed = !reset && id_ex_valid && !ex_exception
                           && !id_ex_ertn && !mem_redirect_pending && !pipeline_flush && !id_ex_refetch;
assign data_sram_req   = ex_is_mem && ex_store_allowed && mem_allowin;
assign data_addr_fire  = data_sram_req && data_sram_addr_ok;
assign data_sram_wr    = |id_ex_mem_we;
assign data_sram_size  = ((id_ex_mem_re_loc==4'b0001)||
                            (id_ex_mem_we  ==4'b0001))?2'b00:
                         ((id_ex_mem_re_loc==4'b0011)||
                            (id_ex_mem_we  ==4'b0011))?2'b01:2'b10;
assign data_sram_wstrb = ex_store_allowed ? (id_ex_mem_we<<alu_result[1:0]):4'b0000;
assign data_vaddr = alu_result;
// Replicate store data; byte write enables select the addressed lanes.
assign data_sram_wdata = (id_ex_mem_we == 4'b0001) ? {4{id_ex_rkd_value[7:0]}} :
                         (id_ex_mem_we == 4'b0011) ? {2{id_ex_rkd_value[15:0]}} :
                                                   id_ex_rkd_value;

assign ex_invtlb_asid = id_ex_alu_src1[9:0];
assign ex_invtlb_vppn = id_ex_rkd_value[31:13];
assign ex_invtlb_op = id_ex_invtlb_op;
assign ex_invtlb_valid = id_ex_invtlb && ex_to_mem_valid && mem_allowin && !reset && !ex_exception && !id_ex_refetch && !mem_redirect_pending;
endmodule

// 33-bit sign/zero extension in ID lets DIV and DIVU share this test.
// If |x| < 2|y| the magnitude of the quotient has at most one bit.
// A zero divisor never qualifies; leave it to the original divider.
module div_shortcut(
    input wire [32:0] x, y,
    output wire valid,
    output wire [31:0] quotient, remainder
);
wire [31:0] ax = x[32] ? -x[31:0] : x[31:0];
wire [31:0] ay = y[32] ? -y[31:0] : y[31:0];
wire negative = x[32] ^ y[32];
// Share the magnitude subtraction between quotient selection and remainder.
wire [32:0] diff = {1'b0, ax} - {1'b0, ay};
wire zero_q = diff[32];
assign valid = {1'b0, ax} < {ay, 1'b0};
assign quotient = zero_q ? 32'd0 : (negative ? 32'hffffffff : 32'd1);
// Restore the dividend's sign after subtracting the divisor once.
assign remainder = zero_q ? x[31:0] :
                   x[32] ? -diff[31:0] : diff[31:0];
endmodule
