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
    input  wire [5:0]  id_br_type,
    input  wire        id_br_uncond,
    input  wire [2:0]  id_br_btype,
    input  wire [31:0] id_br_base,
    input  wire [31:0] id_br_offs,
    input  wire        id_pred_taken,
    input  wire [31:0] id_pred_target,
    input  wire [12:0] id_pred_meta,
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
    output reg        id_ex_tlbrd,
    output wire       ex_br_mispred,
    output wire [31:0] ex_br_redirect_pc,
    output wire       bpu_upd_valid,
    output wire [31:0] bpu_upd_pc,
    output wire       bpu_upd_is_br,
    output wire       bpu_upd_is_cond,
    output wire [2:0] bpu_upd_btype,
    output wire       bpu_upd_taken,
    output wire [31:0] bpu_upd_target,
    output wire       bpu_upd_pred_taken,
    output wire [12:0] bpu_upd_meta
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
wire [31:0] div_quotient;
wire [31:0] div_remainder;
reg [11:0] id_ex_alu_op;
reg [31:0] id_ex_alu_src1;
reg [31:0] id_ex_alu_src2;
reg [2:0]  id_ex_mul_op;
reg [32:0] id_ex_mul_src1;
reg [32:0] id_ex_mul_src2;
reg [3:0]  id_ex_div_op;
wire       div_is_signed = id_ex_div_op[0] | id_ex_div_op[1];
wire       div_want_rem  = id_ex_div_op[1] | id_ex_div_op[3];
reg [32:0] id_ex_div_src1;
reg [32:0] id_ex_div_src2;
reg [3:0]  id_ex_mem_we;
reg [31:0] id_ex_rkd_value;
reg        id_ex_is_counter;
reg [31:0] id_ex_counter_value;
reg [5:0]  id_ex_br_type;
reg        id_ex_br_uncond;
reg [2:0]  id_ex_br_btype;
reg [31:0] id_ex_br_base;
reg [31:0] id_ex_br_offs;
reg        id_ex_pred_taken;
reg [31:0] id_ex_pred_target;
reg [12:0] id_ex_pred_meta;
wire        div_start;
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
        id_ex_alu_src1 <= alu_src1;
        id_ex_alu_src2 <= alu_src2;
        id_ex_mem_we <= mem_we_loc;
        id_ex_rkd_value <= rkd_value;
        id_ex_res_from_mem <= res_from_mem;
        id_ex_mem_re_loc <= mem_re_loc;
        id_ex_mem_signed <= mem_signed;
        id_ex_gr_we <= gr_we;
        id_ex_dest <= dest;
        id_ex_pc <= pc_reg;
        id_ex_br_type <= id_br_type;
        id_ex_br_uncond <= id_br_uncond;
        id_ex_br_btype <= id_br_btype;
        id_ex_br_base <= id_br_base;
        id_ex_br_offs <= id_br_offs;
        id_ex_pred_taken <= id_pred_taken;
        id_ex_pred_target <= id_pred_target;
        id_ex_pred_meta <= id_pred_meta;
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
        id_ex_pred_taken <= 1'b0;
    end
    else if (ex_allowin)begin
            id_ex_valid <= id_to_ex_valid;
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
        if (div_start)
            div_sent <=1'b1;

        if (id_ex_valid && id_ex_is_div
            && div_done && !div_result_valid)begin
                div_result_valid <= 1'b1;
                div_result_buf   <= div_want_rem ? div_remainder : div_quotient;
            end
    end
end

wire tlbsrch_wait = id_ex_valid && id_ex_tlbsrch && !id_ex_refetch && !id_ex_exception && tlbsrch_csr_busy;

assign ex_ready_go = id_ex_refetch || (!tlbsrch_wait && !div_wait && (!ex_is_mem || ex_exception || data_addr_fire));
assign ex_allowin = !id_ex_valid || (ex_ready_go && mem_allowin);
//提前取消会被异常冲刷的除法
assign div_start = !reset && id_ex_valid && id_ex_is_div && !div_sent
                   && !ex_exception && !pipeline_flush && !mem_redirect_pending && !id_ex_refetch;

fast_div u_fast_div(
    .clk      (clk),
    .reset    (reset),
    .flush    (pipeline_flush),
    .start    (div_start),
    .is_signed(div_is_signed),
    .dividend (id_ex_div_src1[31:0]),
    .divisor  (id_ex_div_src2[31:0]),
    .done     (div_done),
    .quotient (div_quotient),
    .remainder(div_remainder)
);

assign div_wait = id_ex_valid && id_ex_is_div && !div_done && !div_result_valid;
assign div_result = div_result_valid ? div_result_buf :
                    (div_want_rem ? div_remainder : div_quotient);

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
assign ex_forward_result = id_ex_is_counter ? id_ex_counter_value :
                           id_ex_is_mul     ? mul_result : alu_result;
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

// EX-stage branch resolution and prediction verification
wire ex_br_eq  = (id_ex_alu_src1 == id_ex_rkd_value);
wire ex_br_ltu = (id_ex_alu_src1 <  id_ex_rkd_value);
wire ex_br_lt  = (id_ex_alu_src1[31] ^ id_ex_rkd_value[31]) ? id_ex_alu_src1[31] : ex_br_ltu;
wire ex_cond_taken = (id_ex_br_type[0] &&  ex_br_eq)  ||
                     (id_ex_br_type[1] && !ex_br_eq)  ||
                     (id_ex_br_type[2] &&  ex_br_lt)  ||
                     (id_ex_br_type[3] && !ex_br_lt)  ||
                     (id_ex_br_type[4] &&  ex_br_ltu) ||
                     (id_ex_br_type[5] && !ex_br_ltu);
wire ex_is_cond_br   = |id_ex_br_type;
wire ex_is_br        = ex_is_cond_br || id_ex_br_uncond;
wire ex_actual_taken = id_ex_br_uncond || ex_cond_taken;
wire [31:0] ex_taken_target  = id_ex_br_base + id_ex_br_offs;
wire [31:0] ex_fallthrough   = id_ex_pc + 32'd4;
wire [31:0] ex_actual_target = ex_actual_taken ? ex_taken_target : ex_fallthrough;

wire ex_commit_ok = id_ex_valid && ex_ready_go && mem_allowin
                    && !pipeline_flush && !mem_redirect_pending
                    && !ex_exception && !id_ex_refetch;
wire ex_mispred_dir = (ex_actual_taken != id_ex_pred_taken);
wire ex_mispred_tgt = ex_actual_taken && (ex_actual_target != id_ex_pred_target);

assign ex_br_mispred      = ex_commit_ok && (ex_mispred_dir || ex_mispred_tgt);
assign ex_br_redirect_pc  = ex_actual_target;
assign bpu_upd_valid      = ex_commit_ok && (ex_is_br || id_ex_pred_taken);
assign bpu_upd_pc         = id_ex_pc;
assign bpu_upd_is_br      = ex_is_br;
assign bpu_upd_is_cond    = ex_is_cond_br;
assign bpu_upd_btype      = id_ex_br_btype;
assign bpu_upd_taken      = ex_actual_taken;
assign bpu_upd_target     = ex_taken_target;
assign bpu_upd_pred_taken = id_ex_pred_taken;
assign bpu_upd_meta       = id_ex_pred_meta;
endmodule
