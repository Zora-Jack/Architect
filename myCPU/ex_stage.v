// Dual-issue ID/EX stage: 2 ALUs, shared mul_ip, shared LSU (with uncached
// debug-FIFO drain barrier), shared Branch Resolution, and Slot-0 DIV/TLB/CSR.
module ex_stage(
    input  wire        data_tlb_miss,
    input  wire        data_page_invalid,
    input  wire        data_page_priv,
    input  wire        data_page_clean,
    input  wire        data_uncached,
    input  wire        dbg_fifo_empty,
    input  wire        ex_mem_valid0,
    input  wire        mem_wb_valid0,
    input  wire        clk,
    input  wire        reset,
    input  wire        data_sram_addr_ok,
    input  wire        pipeline_flush,
    input  wire        mem_redirect_pending,
    input  wire        mem_allowin,
    input  wire        tlbsrch_csr_busy,
    // Slot 0 inputs from ID (full capabilities)
    input  wire        id_to_ex_valid0,
    input  wire [31:0] pc_reg0,
    input  wire [5:0]  id_br_type0,
    input  wire        id_br_uncond0,
    input  wire [2:0]  id_br_btype0,
    input  wire [31:0] id_br_base0,
    input  wire [31:0] id_br_offs0,
    input  wire        id_pred_taken0,
    input  wire [31:0] id_pred_target0,
    input  wire [12:0] id_pred_meta0,
    input  wire [11:0] alu_op0,
    input  wire [2:0]  mul_op0,
    input  wire [3:0]  div_op0,
    input  wire        res_from_mem0,
    input  wire        gr_we0,
    input  wire [4:0]  dest0,
    input  wire [31:0] rkd_value0,
    input  wire        is_mul0,
    input  wire        is_div0,
    input  wire        inst_syscall0,
    input  wire        inst_ertn0,
    input  wire        inst_csr0,
    input  wire [13:0] id_csr_num0,
    input  wire        id_csr_we0,
    input  wire [31:0] id_csr_wmask0,
    input  wire [31:0] id_csr_wvalue0,
    input  wire        inst_rdcntvh_w0,
    input  wire        inst_rdcntid0,
    input  wire        inst_counter0,
    input  wire        id_exception0,
    input  wire [5:0]  id_ecode0,
    input  wire [31:0] alu_src1_0,
    input  wire [31:0] alu_src2_0,
    input  wire [32:0] mul_src1_0,
    input  wire [32:0] mul_src2_0,
    input  wire [32:0] div_src1_0,
    input  wire [32:0] div_src2_0,
    input  wire [3:0]  mem_we_loc0,
    input  wire        mem_signed0,
    input  wire [3:0]  mem_re_loc0,
    input  wire        id_refetch0,
    input  wire        inst_tlbwr0,
    input  wire        inst_invtlb0,
    input  wire [4:0]  id_invtlb_op0,
    input  wire        inst_tlbsrch0,
    input  wire        inst_tlbfill0,
    input  wire        inst_tlbrd0,
    // Slot 1 inputs from ID (non-serializing: ALU/MUL/LSU/BR)
    input  wire        id_to_ex_valid1,
    input  wire [31:0] pc_reg1,
    input  wire [5:0]  id_br_type1,
    input  wire        id_br_uncond1,
    input  wire [2:0]  id_br_btype1,
    input  wire [31:0] id_br_base1,
    input  wire [31:0] id_br_offs1,
    input  wire        id_pred_taken1,
    input  wire [31:0] id_pred_target1,
    input  wire [12:0] id_pred_meta1,
    input  wire [11:0] alu_op1,
    input  wire [2:0]  mul_op1,
    input  wire        res_from_mem1,
    input  wire        gr_we1,
    input  wire [4:0]  dest1,
    input  wire [31:0] rkd_value1,
    input  wire        is_mul1,
    input  wire [31:0] alu_src1_1,
    input  wire [31:0] alu_src2_1,
    input  wire [32:0] mul_src1_1,
    input  wire [32:0] mul_src2_1,
    input  wire [3:0]  mem_we_loc1,
    input  wire        mem_signed1,
    input  wire [3:0]  mem_re_loc1,
    // Shared Data SRAM outputs
    output wire        data_sram_req,
    output wire        data_sram_wr,
    output wire [1:0]  data_sram_size,
    output wire [3:0]  data_sram_wstrb,
    output wire [31:0] data_vaddr,
    output wire [31:0] data_sram_wdata,
    output wire        data_addr_fire,
    // Handshake & forwarding outputs
    output wire        ex_allowin,
    output wire        ex_to_mem_valid0,
    output wire        ex_to_mem_valid1,
    output wire        ex_exception0,
    output wire [5:0]  ex_ecode0,
    output wire [31:0] alu_result0,
    output wire [31:0] op_result0,
    output wire [31:0] ex_forward_result0,
    output wire        ex_exception1,
    output wire [5:0]  ex_ecode1,
    output wire [31:0] alu_result1,
    output wire [31:0] op_result1,
    output wire [31:0] ex_forward_result1,
    // Registered Slot 0 outputs
    output reg         id_ex_res_from_mem0,
    output reg         id_ex_gr_we0,
    output reg  [4:0]  id_ex_dest0,
    output reg  [31:0] id_ex_pc0,
    output reg         id_ex_valid0,
    output reg         id_ex_is_csr0,
    output reg         id_ex_csr_we0,
    output reg  [13:0] id_ex_csr_num0,
    output reg  [31:0] id_ex_csr_wmask0,
    output reg  [31:0] id_ex_csr_wvalue0,
    output reg         id_ex_syscall0,
    output reg         id_ex_ertn0,
    output reg         id_ex_exception0,
    output reg  [5:0]  id_ex_ecode0,
    output reg         id_ex_mem_signed0,
    output reg  [3:0]  id_ex_mem_re_loc0,
    output reg         id_ex_refetch0,
    output reg         id_ex_tlbwr0,
    output wire [3:0]  tlb_fill_index,
    output wire        ex_invtlb_valid,
    output wire [4:0]  ex_invtlb_op,
    output wire [9:0]  ex_invtlb_asid,
    output wire [18:0] ex_invtlb_vppn,
    output reg         id_ex_tlbsrch0,
    output reg         id_ex_invtlb0,
    output reg         id_ex_tlbfill0,
    output reg         id_ex_tlbrd0,
    // Registered Slot 1 outputs
    output reg         id_ex_res_from_mem1,
    output reg         id_ex_gr_we1,
    output reg  [4:0]  id_ex_dest1,
    output reg  [31:0] id_ex_pc1,
    output reg         id_ex_valid1,
    output reg         id_ex_mem_signed1,
    output reg  [3:0]  id_ex_mem_re_loc1,
    // Shared Branch Resolution & BPU update outputs
    output wire        ex_br_mispred,
    output wire [31:0] ex_br_redirect_pc,
    output wire        bpu_upd_valid,
    output wire [31:0] bpu_upd_pc,
    output wire        bpu_upd_is_br,
    output wire        bpu_upd_is_cond,
    output wire [2:0]  bpu_upd_btype,
    output wire        bpu_upd_taken,
    output wire [31:0] bpu_upd_target,
    output wire        bpu_upd_pred_taken,
    output wire [12:0] bpu_upd_meta
);

reg [63:0] stable_counter;

// Slot 0 internal ID/EX registers
reg [4:0]  id_ex_invtlb_op0;
reg [11:0] id_ex_alu_op0;
reg [31:0] id_ex_alu_src1_0;
reg [31:0] id_ex_alu_src2_0;
reg        id_ex_is_mul0;
reg [2:0]  id_ex_mul_op0;
reg [32:0] id_ex_mul_src1_0;
reg [32:0] id_ex_mul_src2_0;
reg        id_ex_is_div0;
reg [3:0]  id_ex_div_op0;
reg [32:0] id_ex_div_src1_0;
reg [32:0] id_ex_div_src2_0;
reg [3:0]  id_ex_mem_we0;
reg [31:0] id_ex_rkd_value0;
reg        id_ex_is_counter0;
reg        id_ex_rdcntvh_w0;
reg [5:0]  id_ex_br_type0;
reg        id_ex_br_uncond0;
reg [2:0]  id_ex_br_btype0;
reg [31:0] id_ex_br_base0;
reg [31:0] id_ex_br_offs0;
reg        id_ex_pred_taken0;
reg [31:0] id_ex_pred_target0;
reg [12:0] id_ex_pred_meta0;

// Slot 1 internal ID/EX registers
reg [11:0] id_ex_alu_op1;
reg [31:0] id_ex_alu_src1_1;
reg [31:0] id_ex_alu_src2_1;
reg        id_ex_is_mul1;
reg [2:0]  id_ex_mul_op1;
reg [32:0] id_ex_mul_src1_1;
reg [32:0] id_ex_mul_src2_1;
reg [3:0]  id_ex_mem_we1;
reg [31:0] id_ex_rkd_value1;
reg [5:0]  id_ex_br_type1;
reg        id_ex_br_uncond1;
reg [2:0]  id_ex_br_btype1;
reg [31:0] id_ex_br_base1;
reg [31:0] id_ex_br_offs1;
reg        id_ex_pred_taken1;
reg [31:0] id_ex_pred_target1;
reg [12:0] id_ex_pred_meta1;

// Divider state (Slot 0 only)
wire div_is_signed = id_ex_div_op0[0] | id_ex_div_op0[1];
wire div_want_rem  = id_ex_div_op0[1] | id_ex_div_op0[3];
wire div_start;
wire div_done;
wire div_wait;
wire [31:0] div_quotient;
wire [31:0] div_remainder;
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
    if (id_to_ex_valid0 && ex_allowin) begin
        id_ex_exception0     <= id_exception0;
        id_ex_ecode0         <= id_ecode0;
        id_ex_is_counter0    <= inst_counter0;
        id_ex_rdcntvh_w0     <= inst_rdcntvh_w0;
        id_ex_is_csr0        <= inst_csr0 || inst_rdcntid0;
        id_ex_csr_we0        <= id_csr_we0;
        id_ex_csr_num0       <= id_csr_num0;
        id_ex_csr_wmask0     <= id_csr_wmask0;
        id_ex_csr_wvalue0    <= id_csr_wvalue0;
        id_ex_syscall0       <= inst_syscall0;
        id_ex_ertn0          <= inst_ertn0;
        id_ex_refetch0       <= id_refetch0;
        id_ex_tlbwr0         <= inst_tlbwr0;
        id_ex_invtlb0        <= inst_invtlb0;
        id_ex_invtlb_op0     <= id_invtlb_op0;
        id_ex_tlbsrch0       <= inst_tlbsrch0;
        id_ex_tlbfill0       <= inst_tlbfill0;
        id_ex_tlbrd0         <= inst_tlbrd0;
        id_ex_alu_op0        <= alu_op0;
        id_ex_alu_src1_0     <= alu_src1_0;
        id_ex_alu_src2_0     <= alu_src2_0;
        id_ex_mem_we0        <= mem_we_loc0;
        id_ex_rkd_value0     <= rkd_value0;
        id_ex_res_from_mem0  <= res_from_mem0;
        id_ex_mem_re_loc0    <= mem_re_loc0;
        id_ex_mem_signed0    <= mem_signed0;
        id_ex_gr_we0         <= gr_we0;
        id_ex_dest0          <= dest0;
        id_ex_pc0            <= pc_reg0;
        id_ex_br_type0       <= id_br_type0;
        id_ex_br_uncond0     <= id_br_uncond0;
        id_ex_br_btype0      <= id_br_btype0;
        id_ex_br_base0       <= id_br_base0;
        id_ex_br_offs0       <= id_br_offs0;
        id_ex_pred_taken0    <= id_pred_taken0;
        id_ex_pred_target0   <= id_pred_target0;
        id_ex_pred_meta0     <= id_pred_meta0;
        id_ex_mul_op0        <= mul_op0;
        id_ex_mul_src1_0     <= mul_src1_0;
        id_ex_mul_src2_0     <= mul_src2_0;
        id_ex_is_mul0        <= is_mul0;
        id_ex_div_op0        <= div_op0;
        id_ex_div_src1_0     <= div_src1_0;
        id_ex_div_src2_0     <= div_src2_0;
        id_ex_is_div0        <= is_div0 && !id_exception0;
    end

    if (id_to_ex_valid1 && ex_allowin) begin
        id_ex_alu_op1       <= alu_op1;
        id_ex_alu_src1_1    <= alu_src1_1;
        id_ex_alu_src2_1    <= alu_src2_1;
        id_ex_mem_we1       <= mem_we_loc1;
        id_ex_rkd_value1    <= rkd_value1;
        id_ex_res_from_mem1 <= res_from_mem1;
        id_ex_mem_re_loc1   <= mem_re_loc1;
        id_ex_mem_signed1   <= mem_signed1;
        id_ex_gr_we1        <= gr_we1;
        id_ex_dest1         <= dest1;
        id_ex_pc1           <= pc_reg1;
        id_ex_br_type1      <= id_br_type1;
        id_ex_br_uncond1    <= id_br_uncond1;
        id_ex_br_btype1     <= id_br_btype1;
        id_ex_br_base1      <= id_br_base1;
        id_ex_br_offs1      <= id_br_offs1;
        id_ex_pred_taken1   <= id_pred_taken1;
        id_ex_pred_target1  <= id_pred_target1;
        id_ex_pred_meta1    <= id_pred_meta1;
        id_ex_mul_op1       <= mul_op1;
        id_ex_mul_src1_1    <= mul_src1_1;
        id_ex_mul_src2_1    <= mul_src2_1;
        id_ex_is_mul1       <= is_mul1;
    end

    if (reset || pipeline_flush) begin
        id_ex_valid0      <= 1'b0;
        id_ex_valid1      <= 1'b0;
        id_ex_pred_taken0 <= 1'b0;
        id_ex_pred_taken1 <= 1'b0;
    end else if (ex_allowin) begin
        id_ex_valid0 <= id_to_ex_valid0;
        id_ex_valid1 <= id_to_ex_valid1;
        if (!id_to_ex_valid0) id_ex_pred_taken0 <= 1'b0;
        if (!id_to_ex_valid1) id_ex_pred_taken1 <= 1'b0;
    end
end

always @(posedge clk) begin
    if (reset || pipeline_flush) begin
        div_sent         <= 1'b0;
        div_result_valid <= 1'b0;
        div_result_buf   <= 32'b0;
    end else if (ex_allowin) begin
        div_sent         <= 1'b0;
        div_result_valid <= 1'b0;
    end else begin
        if (div_start)
            div_sent <= 1'b1;
        if (id_ex_valid0 && id_ex_is_div0 && div_done && !div_result_valid) begin
            div_result_valid <= 1'b1;
            div_result_buf   <= div_want_rem ? div_remainder : div_quotient;
        end
    end
end

// --- Dual ALUs ---
alu u_alu0 (
    .alu_op     (id_ex_alu_op0   ),
    .alu_src1   (id_ex_alu_src1_0),
    .alu_src2   (id_ex_alu_src2_0),
    .alu_result (alu_result0     )
);

alu u_alu1 (
    .alu_op     (id_ex_alu_op1   ),
    .alu_src1   (id_ex_alu_src1_1),
    .alu_src2   (id_ex_alu_src2_1),
    .alu_result (alu_result1     )
);

// --- Shared Multiplier (at most one slot is a multiply) ---
wire        mul_from_s1 = id_ex_valid1 && id_ex_is_mul1;
wire [32:0] mul_a       = mul_from_s1 ? id_ex_mul_src1_1 : id_ex_mul_src1_0;
wire [32:0] mul_b       = mul_from_s1 ? id_ex_mul_src2_1 : id_ex_mul_src2_0;
wire        mul_sel_lo  = mul_from_s1 ? id_ex_mul_op1[0] : id_ex_mul_op0[0];
wire [65:0] mul_product;

mul_ip u_mul_ip (
    .A(mul_a      ),
    .B(mul_b      ),
    .P(mul_product)
);
wire [31:0] mul_result = mul_sel_lo ? mul_product[31:0] : mul_product[63:32];

// --- Slot 0 Radix-4 Early-Exit Divider ---
assign div_start = !reset && id_ex_valid0 && id_ex_is_div0 && !div_sent &&
                   !ex_exception0 && !pipeline_flush && !mem_redirect_pending && !id_ex_refetch0;

fast_div u_fast_div (
    .clk      (clk                  ),
    .reset    (reset                ),
    .flush    (pipeline_flush       ),
    .start    (div_start            ),
    .is_signed(div_is_signed        ),
    .dividend (id_ex_div_src1_0[31:0]),
    .divisor  (id_ex_div_src2_0[31:0]),
    .done     (div_done             ),
    .quotient (div_quotient         ),
    .remainder(div_remainder        )
);

assign div_wait = id_ex_valid0 && id_ex_is_div0 && !div_done && !div_result_valid;
wire [31:0] div_result = div_result_valid ? div_result_buf :
                         (div_want_rem ? div_remainder : div_quotient);

wire [31:0] ex_counter_value = id_ex_rdcntvh_w0 ? stable_counter[63:32] : stable_counter[31:0];
assign op_result0 = id_ex_is_counter0 ? ex_counter_value :
                    id_ex_is_mul0     ? mul_result :
                    id_ex_is_div0     ? div_result : alu_result0;
assign ex_forward_result0 = op_result0;

assign op_result1 = id_ex_is_mul1 ? mul_result : alu_result1;
assign ex_forward_result1 = op_result1;

assign tlb_fill_index = stable_counter[3:0];

// --- Shared LSU (at most one slot is a memory access) ---
wire        s0_is_mem        = id_ex_res_from_mem0 || (|id_ex_mem_we0);
wire        s1_is_mem        = id_ex_valid1 && (id_ex_res_from_mem1 || (|id_ex_mem_we1));
wire        ex_is_mem        = s0_is_mem || s1_is_mem;
wire        lsu_from_s1      = s1_is_mem;

wire [31:0] lsu_vaddr        = lsu_from_s1 ? alu_result1         : alu_result0;
wire        lsu_res_from_mem = lsu_from_s1 ? id_ex_res_from_mem1 : id_ex_res_from_mem0;
wire [3:0]  lsu_mem_we       = lsu_from_s1 ? id_ex_mem_we1       : id_ex_mem_we0;
wire [3:0]  lsu_mem_re       = lsu_from_s1 ? id_ex_mem_re_loc1   : id_ex_mem_re_loc0;
wire [31:0] lsu_rkd_value    = lsu_from_s1 ? id_ex_rkd_value1    : id_ex_rkd_value0;
wire        lsu_is_store     = |lsu_mem_we;

wire lsu_ex_ale = ex_is_mem &&
                  (((lsu_mem_re == 4'b1111 || lsu_mem_we == 4'b1111) && (|lsu_vaddr[1:0])) ||
                   ((lsu_mem_re == 4'b0011 || lsu_mem_we == 4'b0011) && lsu_vaddr[0]));

wire lsu_check_page = id_ex_valid0 && ex_is_mem && !id_ex_refetch0 && !id_ex_exception0 && !lsu_ex_ale;
wire lsu_ex_tlbr    = lsu_check_page && data_tlb_miss;
wire lsu_ex_pil     = lsu_check_page && lsu_res_from_mem && data_page_invalid;
wire lsu_ex_pis     = lsu_check_page && lsu_is_store     && data_page_invalid;
wire lsu_ex_ppi     = lsu_check_page && data_page_priv;
wire lsu_ex_pme     = lsu_check_page && lsu_is_store     && data_page_clean;
wire lsu_ex_exc     = lsu_ex_ale || lsu_ex_tlbr || lsu_ex_pil || lsu_ex_pis || lsu_ex_ppi || lsu_ex_pme;
wire [5:0] lsu_ecode = lsu_ex_ale  ? 6'h09 :
                       lsu_ex_tlbr ? 6'h3f :
                       lsu_ex_pil  ? 6'h01 :
                       lsu_ex_pis  ? 6'h02 :
                       lsu_ex_ppi  ? 6'h07 :
                       lsu_ex_pme  ? 6'h04 : 6'h00;

assign ex_exception0 = id_ex_exception0 || (!lsu_from_s1 && lsu_ex_exc);
assign ex_ecode0     = id_ex_exception0 ? id_ex_ecode0 : lsu_ecode;

assign ex_exception1 = lsu_from_s1 && lsu_ex_exc;
assign ex_ecode1     = lsu_ecode;

// Drain MEM, WB, and Debug Trace Commit FIFO before any uncached MMIO access or
// stable-counter read so confreg/trace side effects and rdcntv timing stay strictly ordered.
wire ex_uncached_wait = id_ex_valid0 && ex_is_mem && data_uncached &&
                        !ex_exception0 && !ex_exception1 &&
                        !id_ex_refetch0 && !id_ex_ertn0 &&
                        (!dbg_fifo_empty || ex_mem_valid0 || mem_wb_valid0);

wire ex_counter_wait  = id_ex_valid0 && id_ex_is_counter0 &&
                        !id_ex_exception0 && !id_ex_refetch0 &&
                        (!dbg_fifo_empty || ex_mem_valid0 || mem_wb_valid0);

wire tlbsrch_wait = id_ex_valid0 && id_ex_tlbsrch0 && !id_ex_refetch0 && !id_ex_exception0 && tlbsrch_csr_busy;

wire ex_ready_go = id_ex_refetch0 ||
                   (!tlbsrch_wait && !div_wait && !ex_counter_wait &&
                    (!ex_is_mem || ex_exception0 || ex_exception1 || data_addr_fire));
assign ex_allowin = !id_ex_valid0 || (ex_ready_go && mem_allowin);

wire ex_mem_allowed = !reset && id_ex_valid0 && !ex_exception0 && !ex_exception1 &&
                      !id_ex_ertn0 && !mem_redirect_pending && !pipeline_flush &&
                      !id_ex_refetch0 && !ex_uncached_wait;

assign data_sram_req   = ex_is_mem && ex_mem_allowed && mem_allowin;
assign data_addr_fire  = data_sram_req && data_sram_addr_ok;
assign data_sram_wr    = lsu_is_store;
assign data_sram_size  = ((lsu_mem_re == 4'b0001) || (lsu_mem_we == 4'b0001)) ? 2'b00 :
                         ((lsu_mem_re == 4'b0011) || (lsu_mem_we == 4'b0011)) ? 2'b01 : 2'b10;
assign data_sram_wstrb = ex_mem_allowed ? (lsu_mem_we << lsu_vaddr[1:0]) : 4'b0000;
assign data_vaddr      = lsu_vaddr;
assign data_sram_wdata = (lsu_mem_we == 4'b0001) ? {4{lsu_rkd_value[7:0]}}  :
                         (lsu_mem_we == 4'b0011) ? {2{lsu_rkd_value[15:0]}} :
                                                   lsu_rkd_value;

assign ex_invtlb_asid  = id_ex_alu_src1_0[9:0];
assign ex_invtlb_vppn  = id_ex_rkd_value0[31:13];
assign ex_invtlb_op    = id_ex_invtlb_op0;
assign ex_invtlb_valid = id_ex_invtlb0 && ex_to_mem_valid0 && mem_allowin && !reset &&
                         !ex_exception0 && !id_ex_refetch0 && !mem_redirect_pending;

// --- Shared Branch Resolution & Prediction Verification (at most one slot is control-flow) ---
wire s1_is_br_or_pred = id_ex_valid1 && ((|id_ex_br_type1) || id_ex_br_uncond1 || id_ex_pred_taken1);
wire br_from_s1       = s1_is_br_or_pred && !ex_exception0 && !id_ex_refetch0;

wire [31:0] br_src1        = br_from_s1 ? id_ex_alu_src1_1   : id_ex_alu_src1_0;
wire [31:0] br_rkd         = br_from_s1 ? id_ex_rkd_value1   : id_ex_rkd_value0;
wire [5:0]  br_type_sel    = br_from_s1 ? id_ex_br_type1     : id_ex_br_type0;
wire        br_uncond_sel  = br_from_s1 ? id_ex_br_uncond1   : id_ex_br_uncond0;
wire [2:0]  br_btype_sel   = br_from_s1 ? id_ex_br_btype1    : id_ex_br_btype0;
wire [31:0] br_base_sel    = br_from_s1 ? id_ex_br_base1     : id_ex_br_base0;
wire [31:0] br_offs_sel    = br_from_s1 ? id_ex_br_offs1     : id_ex_br_offs0;
wire [31:0] br_pc_sel      = br_from_s1 ? id_ex_pc1          : id_ex_pc0;
wire        br_pred_tkn    = br_from_s1 ? id_ex_pred_taken1  : id_ex_pred_taken0;
wire [31:0] br_pred_tgt    = br_from_s1 ? id_ex_pred_target1 : id_ex_pred_target0;
wire [12:0] br_pred_meta   = br_from_s1 ? id_ex_pred_meta1   : id_ex_pred_meta0;

wire ex_br_eq  = (br_src1 == br_rkd);
wire ex_br_ltu = (br_src1 <  br_rkd);
wire ex_br_lt  = (br_src1[31] ^ br_rkd[31]) ? br_src1[31] : ex_br_ltu;
wire ex_cond_taken = (br_type_sel[0] &&  ex_br_eq)  ||
                     (br_type_sel[1] && !ex_br_eq)  ||
                     (br_type_sel[2] &&  ex_br_lt)  ||
                     (br_type_sel[3] && !ex_br_lt)  ||
                     (br_type_sel[4] &&  ex_br_ltu) ||
                     (br_type_sel[5] && !ex_br_ltu);
wire ex_is_cond_br   = |br_type_sel;
wire ex_is_br        = ex_is_cond_br || br_uncond_sel;
wire ex_actual_taken = br_uncond_sel || ex_cond_taken;
wire [31:0] ex_taken_target  = br_base_sel + br_offs_sel;
wire [31:0] ex_fallthrough   = br_pc_sel + 32'd4;
wire [31:0] ex_actual_target = ex_actual_taken ? ex_taken_target : ex_fallthrough;

wire br_commit_ok = id_ex_valid0 && ex_ready_go && mem_allowin &&
                    !pipeline_flush && !mem_redirect_pending &&
                    !ex_exception0 && !id_ex_refetch0;
wire ex_mispred_dir = (ex_actual_taken != br_pred_tkn);
wire ex_mispred_tgt = ex_actual_taken && (ex_actual_target != br_pred_tgt);

assign ex_br_mispred      = br_commit_ok && (ex_mispred_dir || ex_mispred_tgt);
assign ex_br_redirect_pc  = ex_actual_target;
assign bpu_upd_valid      = br_commit_ok && (ex_is_br || br_pred_tkn);
assign bpu_upd_pc         = br_pc_sel;
assign bpu_upd_is_br      = ex_is_br;
assign bpu_upd_is_cond    = ex_is_cond_br;
assign bpu_upd_btype      = br_btype_sel;
assign bpu_upd_taken      = ex_actual_taken;
assign bpu_upd_target     = ex_taken_target;
assign bpu_upd_pred_taken = br_pred_tkn;
assign bpu_upd_meta       = br_pred_meta;

// Squash Slot 1 whenever older Slot 0 takes an exception, refetch, or mispredicts a branch.
wire s0_br_mispred = !br_from_s1 && ex_br_mispred;
assign ex_to_mem_valid0 = id_ex_valid0 && ex_ready_go && !pipeline_flush;
assign ex_to_mem_valid1 = id_ex_valid1 && ex_ready_go && !pipeline_flush &&
                          !ex_exception0 && !id_ex_refetch0 && !s0_br_mispred;

endmodule
