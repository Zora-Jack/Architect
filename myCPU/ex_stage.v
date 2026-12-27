// Dual-issue ID/EX stage: 2 E1 ALUs, shared mul_ip, dedicated fast LSU address adder,
// shared LSU (with uncached/counter debug-FIFO drain barrier), decoupled E1 branch
// resolution, Slot-0 DIV/TLB/CSR, and Late-E2 operand resolution & stall capture.
module ex_stage(
    input  wire        data_tlb_miss0,
    input  wire        data_page_invalid0,
    input  wire        data_page_priv0,
    input  wire        data_page_clean0,
    input  wire        data_uncached0,
    input  wire        data_tlb_miss1,
    input  wire        data_page_invalid1,
    input  wire        data_page_priv1,
    input  wire        data_page_clean1,
    input  wire        data_uncached1,
    input  wire        dbg_fifo_empty,
    input  wire        ex_mem_valid0,
    input  wire        mem_wb_valid0,
    input  wire [31:0] mem_final_result0,
    input  wire [31:0] mem_final_result1,
    input  wire        mem_br_mispred,
    input  wire        clk,
    input  wire        reset,
    input  wire        data_sram_addr_ok,
    input  wire        pipeline_flush,
    input  wire        mem_redirect_pending,
    input  wire        mem_allowin,
    input  wire        tlbsrch_csr_busy,
    // Slot 0 inputs from ID (full capabilities + Late-E2 metadata)
    input  wire        id_to_ex_valid0,
    input  wire [31:0] pc_reg0,
    input  wire [5:0]  id_br_type0,
    input  wire        id_br_uncond0,
    input  wire [2:0]  id_br_btype0,
    input  wire        id_br_is_jirl0,
    input  wire [31:0] id_br_base0,
    input  wire [31:0] id_br_offs0,
    input  wire        id_pred_taken0,
    input  wire [31:0] id_pred_target0,
    input  wire [36:0] id_pred_meta0,
    input  wire [11:0] alu_op0,
    input  wire        id_src1_is_pc0,
    input  wire        id_src2_is_imm0,
    input  wire        id_late_alu0,
    input  wire        id_late_br0,
    input  wire        id_late_st_data0,
    input  wire [1:0]  id_rj_tag0,
    input  wire [1:0]  id_rkd_tag0,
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
    // Slot 1 inputs from ID (non-serializing + Late-E2 metadata)
    input  wire        id_to_ex_valid1,
    input  wire [31:0] pc_reg1,
    input  wire [5:0]  id_br_type1,
    input  wire        id_br_uncond1,
    input  wire [2:0]  id_br_btype1,
    input  wire        id_br_is_jirl1,
    input  wire [31:0] id_br_base1,
    input  wire [31:0] id_br_offs1,
    input  wire        id_pred_taken1,
    input  wire [31:0] id_pred_target1,
    input  wire [36:0] id_pred_meta1,
    input  wire [11:0] alu_op1,
    input  wire        id_src1_is_pc1,
    input  wire        id_src2_is_imm1,
    input  wire        id_late_alu1,
    input  wire        id_late_br1,
    input  wire        id_late_st_data1,
    input  wire [1:0]  id_rj_tag1,
    input  wire [1:0]  id_rkd_tag1,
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
    // Dual-port Data SRAM outputs (Port 0 = primary/single mem; Port 1 = secondary dual-mem)
    output wire        data_sram_req,
    output wire        data_sram_wr,
    output wire [1:0]  data_sram_size,
    output wire [3:0]  data_sram_wstrb,
    output wire [31:0] data_vaddr0,
    output wire [31:0] data_vaddr1,
    output wire        data_p0_from_s1,
    output wire [31:0] data_sram_wdata,
    output wire        data_sram_req1,
    output wire        data_sram_wr1,
    output wire [1:0]  data_sram_size1,
    output wire [3:0]  data_sram_wstrb1,
    output wire [31:0] data_sram_wdata1,
    output wire        data_addr_fire,
    output wire        data_dual_fire,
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
    // Late-E2 outputs to MEM
    output wire        id_ex_has_late_br,
    output reg         id_ex_late_alu0,
    output reg         id_ex_late_br0,
    output reg  [11:0] id_ex_alu_op0,
    output wire [31:0] ex_e2_alu_src1_0,
    output wire [31:0] ex_e2_alu_src2_0,
    output wire [31:0] ex_e2_br_src1_0,
    output wire [31:0] ex_e2_br_rkd0,
    output wire [31:0] ex_e2_br_base0,
    output reg  [5:0]  id_ex_br_type0,
    output reg         id_ex_br_uncond0,
    output reg  [2:0]  id_ex_br_btype0,
    output reg  [31:0] id_ex_br_offs0,
    output reg         id_ex_pred_taken0,
    output reg  [31:0] id_ex_pred_target0,
    output reg  [36:0] id_ex_pred_meta0,
    output reg         id_ex_late_alu1,
    output reg         id_ex_late_br1,
    output reg  [11:0] id_ex_alu_op1,
    output wire [31:0] ex_e2_alu_src1_1,
    output wire [31:0] ex_e2_alu_src2_1,
    output wire [31:0] ex_e2_br_src1_1,
    output wire [31:0] ex_e2_br_rkd1,
    output wire [31:0] ex_e2_br_base1,
    output reg  [5:0]  id_ex_br_type1,
    output reg         id_ex_br_uncond1,
    output reg  [2:0]  id_ex_br_btype1,
    output reg  [31:0] id_ex_br_offs1,
    output reg         id_ex_pred_taken1,
    output reg  [31:0] id_ex_pred_target1,
    output reg  [36:0] id_ex_pred_meta1,
    output wire        ex_late_st_data,
    output wire [31:0] ex_st_wdata_e2,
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
    // Shared E1 Branch Resolution & BPU update outputs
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
    output wire [36:0] bpu_upd_meta
);

reg [63:0] stable_counter;

// Slot 0 internal ID/EX registers
reg [4:0]  id_ex_invtlb_op0;
reg [31:0] id_ex_alu_src1_0;
reg [31:0] id_ex_alu_src2_0;
reg        id_ex_src1_is_pc0;
reg        id_ex_src2_is_imm0;
reg        id_ex_br_is_jirl0;
reg        id_ex_late_st_data0;
reg [1:0]  id_ex_rj_tag0;
reg [1:0]  id_ex_rkd_tag0;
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
reg [31:0] id_ex_br_base0;

// Slot 1 internal ID/EX registers
reg [31:0] id_ex_alu_src1_1;
reg [31:0] id_ex_alu_src2_1;
reg        id_ex_src1_is_pc1;
reg        id_ex_src2_is_imm1;
reg        id_ex_br_is_jirl1;
reg        id_ex_late_st_data1;
reg [1:0]  id_ex_rj_tag1;
reg [1:0]  id_ex_rkd_tag1;
reg        id_ex_is_mul1;
reg [2:0]  id_ex_mul_op1;
reg [32:0] id_ex_mul_src1_1;
reg [32:0] id_ex_mul_src2_1;
reg [3:0]  id_ex_mem_we1;
reg [31:0] id_ex_rkd_value1;
reg [31:0] id_ex_br_base1;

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
reg        ex_bpu_updated;

wire ex_flush = pipeline_flush || mem_br_mispred;
assign id_ex_has_late_br = (id_ex_valid0 && id_ex_late_br0) || (id_ex_valid1 && id_ex_late_br1);

// --- Dual E1 ALUs ---
wire [31:0] alu0_raw, alu1_raw;
alu u_alu0 (
    .alu_op     (id_ex_alu_op0   ),
    .alu_src1   (id_ex_alu_src1_0),
    .alu_src2   (id_ex_alu_src2_0),
    .alu_result (alu0_raw        )
);

alu u_alu1 (
    .alu_op     (id_ex_alu_op1   ),
    .alu_src1   (id_ex_alu_src1_1),
    .alu_src2   (id_ex_alu_src2_1),
    .alu_result (alu1_raw        )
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
                   !ex_exception0 && !ex_flush && !mem_redirect_pending && !id_ex_refetch0;

fast_div u_fast_div (
    .clk      (clk                   ),
    .reset    (reset                 ),
    .flush    (ex_flush              ),
    .start    (div_start             ),
    .is_signed(div_is_signed         ),
    .dividend (id_ex_div_src1_0[31:0]),
    .divisor  (id_ex_div_src2_0[31:0]),
    .done     (div_done              ),
    .quotient (div_quotient          ),
    .remainder(div_remainder         )
);

assign div_wait = id_ex_valid0 && id_ex_is_div0 && !div_done && !div_result_valid;
wire [31:0] div_result = div_result_valid ? div_result_buf :
                         (div_want_rem ? div_remainder : div_quotient);

// --- Dual LSU with independent fast address adders (cuts ALU barrel shifter out of TLB path!) ---
wire        s0_is_mem        = id_ex_res_from_mem0 || (|id_ex_mem_we0);
wire        s1_is_mem        = id_ex_valid1 && (id_ex_res_from_mem1 || (|id_ex_mem_we1));
wire        p0_from_s1       = !s0_is_mem && s1_is_mem;
assign      data_p0_from_s1  = p0_from_s1;

wire [31:0] lsu_vaddr0       = id_ex_alu_src1_0 + id_ex_alu_src2_0;
wire [31:0] lsu_vaddr1       = id_ex_alu_src1_1 + id_ex_alu_src2_1;
assign      data_vaddr0      = lsu_vaddr0;
assign      data_vaddr1      = lsu_vaddr1;

assign alu_result0 = s0_is_mem ? lsu_vaddr0 : alu0_raw;
assign alu_result1 = s1_is_mem ? lsu_vaddr1 : alu1_raw;

wire [31:0] ex_counter_value = id_ex_rdcntvh_w0 ? stable_counter[63:32] : stable_counter[31:0];
assign op_result0 = id_ex_is_counter0 ? ex_counter_value :
                    id_ex_is_mul0     ? mul_result :
                    id_ex_is_div0     ? div_result : alu_result0;
assign ex_forward_result0 = op_result0;

assign op_result1 = id_ex_is_mul1 ? mul_result : alu_result1;
assign ex_forward_result1 = op_result1;

assign tlb_fill_index = stable_counter[3:0];

// --- Late-E2 operand resolution (captured at EX->MEM edge or into ID/EX if EX holds while MEM drains) ---
wire [31:0] eff_rj0  = (id_ex_rj_tag0  == 2'b01) ? mem_final_result0 :
                       (id_ex_rj_tag0  == 2'b10) ? mem_final_result1 : id_ex_alu_src1_0;
wire [31:0] eff_rkd0 = (id_ex_rkd_tag0 == 2'b01) ? mem_final_result0 :
                       (id_ex_rkd_tag0 == 2'b10) ? mem_final_result1 : id_ex_rkd_value0;

wire [31:0] eff_rj1  = (id_ex_rj_tag1  == 2'b01) ? mem_final_result0 :
                       (id_ex_rj_tag1  == 2'b10) ? mem_final_result1 :
                       (id_ex_rj_tag1  == 2'b11) ? op_result0        : id_ex_alu_src1_1;
wire [31:0] eff_rkd1 = (id_ex_rkd_tag1 == 2'b01) ? mem_final_result0 :
                       (id_ex_rkd_tag1 == 2'b10) ? mem_final_result1 :
                       (id_ex_rkd_tag1 == 2'b11) ? op_result0        : id_ex_rkd_value1;

assign ex_e2_alu_src1_0 = id_ex_src1_is_pc0  ? id_ex_alu_src1_0 : eff_rj0;
assign ex_e2_alu_src2_0 = id_ex_src2_is_imm0 ? id_ex_alu_src2_0 : eff_rkd0;
assign ex_e2_br_src1_0  = eff_rj0;
assign ex_e2_br_rkd0    = eff_rkd0;
assign ex_e2_br_base0   = (id_ex_br_is_jirl0 && (id_ex_rj_tag0 != 2'b00)) ? eff_rj0 : id_ex_br_base0;

assign ex_e2_alu_src1_1 = id_ex_src1_is_pc1  ? id_ex_alu_src1_1 : eff_rj1;
assign ex_e2_alu_src2_1 = id_ex_src2_is_imm1 ? id_ex_alu_src2_1 : eff_rkd1;
assign ex_e2_br_src1_1  = eff_rj1;
assign ex_e2_br_rkd1    = eff_rkd1;
assign ex_e2_br_base1   = (id_ex_br_is_jirl1 && (id_ex_rj_tag1 != 2'b00)) ? eff_rj1 : id_ex_br_base1;

// --- Shared E1 Branch Resolution (purely registered br_from_s1, computed in parallel with LSU!) ---
wire s0_e1_br   = id_ex_valid0 && !id_ex_late_br0 && ((|id_ex_br_type0) || id_ex_br_uncond0 || id_ex_pred_taken0);
wire s1_e1_br   = id_ex_valid1 && !id_ex_late_br1 && ((|id_ex_br_type1) || id_ex_br_uncond1 || id_ex_pred_taken1);
wire br_from_s1 = s1_e1_br;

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
wire [36:0] br_pred_meta   = br_from_s1 ? id_ex_pred_meta1   : id_ex_pred_meta0;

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
wire ex_mispred_dir  = (ex_actual_taken != br_pred_tkn);
wire ex_mispred_tgt  = ex_actual_taken && (ex_taken_target != br_pred_tgt);
wire ex_mispred_raw  = ex_mispred_dir || ex_mispred_tgt;

// Gate speculative Slot-1 memory operations if older Slot-0 E1 branch mispredicts.
// Guard with !s0_is_mem so synthesis never threads branch mispred into dual_mem_eff/data_sram_req1.
wire s0_br_mispred_gate = s0_e1_br && !s0_is_mem && !id_ex_exception0 && !id_ex_refetch0 && ex_mispred_raw;
wire s1_mem_killed      = s1_is_mem && s0_br_mispred_gate;

// --- Dual LSU exception & request generation ---
wire s0_is_store = |id_ex_mem_we0;
wire s1_is_store = |id_ex_mem_we1;

wire s0_ex_ale = s0_is_mem &&
                 (((id_ex_mem_re_loc0 == 4'b1111 || id_ex_mem_we0 == 4'b1111) && (|lsu_vaddr0[1:0])) ||
                  ((id_ex_mem_re_loc0 == 4'b0011 || id_ex_mem_we0 == 4'b0011) && lsu_vaddr0[0]));
wire s0_check_page = id_ex_valid0 && s0_is_mem && !id_ex_refetch0 && !id_ex_exception0 && !s0_ex_ale;
wire s0_ex_tlbr    = s0_check_page && data_tlb_miss0;
wire s0_ex_pil     = s0_check_page && id_ex_res_from_mem0 && data_page_invalid0;
wire s0_ex_pis     = s0_check_page && s0_is_store         && data_page_invalid0;
wire s0_ex_ppi     = s0_check_page && data_page_priv0;
wire s0_ex_pme     = s0_check_page && s0_is_store         && data_page_clean0;
wire s0_lsu_exc    = s0_ex_ale || s0_ex_tlbr || s0_ex_pil || s0_ex_pis || s0_ex_ppi || s0_ex_pme;
wire [5:0] s0_lsu_ecode = s0_ex_ale  ? 6'h09 :
                          s0_ex_tlbr ? 6'h3f :
                          s0_ex_pil  ? 6'h01 :
                          s0_ex_pis  ? 6'h02 :
                          s0_ex_ppi  ? 6'h07 :
                          s0_ex_pme  ? 6'h04 : 6'h00;

wire s1_ex_ale = s1_is_mem &&
                 (((id_ex_mem_re_loc1 == 4'b1111 || id_ex_mem_we1 == 4'b1111) && (|lsu_vaddr1[1:0])) ||
                  ((id_ex_mem_re_loc1 == 4'b0011 || id_ex_mem_we1 == 4'b0011) && lsu_vaddr1[0]));
wire s1_check_page = id_ex_valid0 && s1_is_mem && !s0_br_mispred_gate && !id_ex_refetch0 && !id_ex_exception0 && !s1_ex_ale;
wire s1_ex_tlbr    = s1_check_page && data_tlb_miss1;
wire s1_ex_pil     = s1_check_page && id_ex_res_from_mem1 && data_page_invalid1;
wire s1_ex_pis     = s1_check_page && s1_is_store         && data_page_invalid1;
wire s1_ex_ppi     = s1_check_page && data_page_priv1;
wire s1_ex_pme     = s1_check_page && s1_is_store         && data_page_clean1;
wire s1_lsu_exc    = s1_ex_ale || s1_ex_tlbr || s1_ex_pil || s1_ex_pis || s1_ex_ppi || s1_ex_pme;
wire [5:0] s1_lsu_ecode = s1_ex_ale  ? 6'h09 :
                          s1_ex_tlbr ? 6'h3f :
                          s1_ex_pil  ? 6'h01 :
                          s1_ex_pis  ? 6'h02 :
                          s1_ex_ppi  ? 6'h07 :
                          s1_ex_pme  ? 6'h04 : 6'h00;

assign ex_exception0 = id_ex_exception0 || s0_lsu_exc;
assign ex_ecode0     = id_ex_exception0 ? id_ex_ecode0 : s0_lsu_ecode;

assign ex_exception1 = s1_is_mem && !s0_br_mispred_gate && !ex_exception0 && !id_ex_refetch0 && s1_lsu_exc;
assign ex_ecode1     = s1_lsu_ecode;

wire s0_mem_eff   = id_ex_valid0 && s0_is_mem && !ex_exception0 && !id_ex_refetch0 && !id_ex_ertn0;
wire s1_mem_eff   = id_ex_valid0 && s1_is_mem && !s1_mem_killed && !ex_exception0 && !ex_exception1 &&
                    !id_ex_refetch0 && !id_ex_ertn0;
wire any_mem_eff  = s0_mem_eff || s1_mem_eff;
wire dual_mem_eff = s0_mem_eff && s1_mem_eff;

// Drain MEM, WB, and Debug Trace Commit FIFO before any uncached MMIO access or
// stable-counter read so confreg/trace side effects and rdcntv timing stay strictly ordered.
wire ex_uncached_wait = ((s0_mem_eff && data_uncached0) || (s1_mem_eff && data_uncached1)) &&
                        (!dbg_fifo_empty || ex_mem_valid0 || mem_wb_valid0);

wire ex_counter_wait  = id_ex_valid0 && id_ex_is_counter0 &&
                        !id_ex_exception0 && !id_ex_refetch0 &&
                        (!dbg_fifo_empty || ex_mem_valid0 || mem_wb_valid0);

wire tlbsrch_wait = id_ex_valid0 && id_ex_tlbsrch0 && !id_ex_refetch0 && !id_ex_exception0 && tlbsrch_csr_busy;

wire ex_ready_go = id_ex_refetch0 ||
                   (!tlbsrch_wait && !div_wait && !ex_counter_wait &&
                    (!any_mem_eff || data_addr_fire));
assign ex_allowin = !id_ex_valid0 || (ex_ready_go && mem_allowin);

wire ex_mem_allowed = !reset && !mem_redirect_pending && !ex_flush && !ex_uncached_wait;

wire [1:0]  s0_mem_size  = ((id_ex_mem_re_loc0 == 4'b0001) || (id_ex_mem_we0 == 4'b0001)) ? 2'b00 :
                           ((id_ex_mem_re_loc0 == 4'b0011) || (id_ex_mem_we0 == 4'b0011)) ? 2'b01 : 2'b10;
wire [1:0]  s1_mem_size  = ((id_ex_mem_re_loc1 == 4'b0001) || (id_ex_mem_we1 == 4'b0001)) ? 2'b00 :
                           ((id_ex_mem_re_loc1 == 4'b0011) || (id_ex_mem_we1 == 4'b0011)) ? 2'b01 : 2'b10;
wire [3:0]  s0_mem_wstrb = id_ex_mem_we0 << lsu_vaddr0[1:0];
wire [3:0]  s1_mem_wstrb = id_ex_mem_we1 << lsu_vaddr1[1:0];
wire [31:0] s0_mem_wdata = (id_ex_mem_we0 == 4'b0001) ? {4{id_ex_rkd_value0[7:0]}}  :
                           (id_ex_mem_we0 == 4'b0011) ? {2{id_ex_rkd_value0[15:0]}} :
                                                        id_ex_rkd_value0;
wire [31:0] s1_mem_wdata = (id_ex_mem_we1 == 4'b0001) ? {4{id_ex_rkd_value1[7:0]}}  :
                           (id_ex_mem_we1 == 4'b0011) ? {2{id_ex_rkd_value1[15:0]}} :
                                                        id_ex_rkd_value1;

assign data_sram_req    = any_mem_eff && ex_mem_allowed && mem_allowin;
assign data_sram_req1   = dual_mem_eff && ex_mem_allowed && mem_allowin;
assign data_addr_fire   = data_sram_req && data_sram_addr_ok;
assign data_dual_fire   = data_sram_req1 && data_sram_addr_ok;
assign data_sram_wr     = p0_from_s1 ? s1_is_store  : s0_is_store;
assign data_sram_size   = p0_from_s1 ? s1_mem_size  : s0_mem_size;
assign data_sram_wstrb  = (any_mem_eff && ex_mem_allowed) ? (p0_from_s1 ? s1_mem_wstrb : s0_mem_wstrb) : 4'b0000;
assign data_sram_wdata  = p0_from_s1 ? s1_mem_wdata : s0_mem_wdata;

assign data_sram_wr1    = s1_is_store;
assign data_sram_size1  = s1_mem_size;
assign data_sram_wstrb1 = (dual_mem_eff && ex_mem_allowed) ? s1_mem_wstrb : 4'b0000;
assign data_sram_wdata1 = s1_mem_wdata;

// At most one slot in a dual-issue pair can be a store, so late store data is unique.
wire        st_from_s1 = s1_is_mem && s1_is_store;
wire [3:0]  st_we_sel  = st_from_s1 ? id_ex_mem_we1 : id_ex_mem_we0;
wire [31:0] st_rkd_e2  = st_from_s1 ? eff_rkd1      : eff_rkd0;
assign ex_late_st_data = (s0_mem_eff && id_ex_late_st_data0) || (s1_mem_eff && id_ex_late_st_data1);
assign ex_st_wdata_e2  = (st_we_sel == 4'b0001) ? {4{st_rkd_e2[7:0]}}  :
                         (st_we_sel == 4'b0011) ? {2{st_rkd_e2[15:0]}} :
                                                  st_rkd_e2;

assign ex_invtlb_asid  = id_ex_alu_src1_0[9:0];
assign ex_invtlb_vppn  = id_ex_rkd_value0[31:13];
assign ex_invtlb_op    = id_ex_invtlb_op0;
assign ex_invtlb_valid = id_ex_invtlb0 && ex_to_mem_valid0 && mem_allowin && !reset &&
                         !ex_exception0 && !id_ex_refetch0 && !mem_redirect_pending;

// Decouple E1 branch redirect & BPU update from LSU/TLB/DCache timing: whenever s0_e1_br || s1_e1_br,
// s0_is_mem is guaranteed 0 (id_late_br1 forces s1 branches behind s0 memory ops to E2),
// and if s0_e1_br mispredicts it kills any speculative s1 memory op so ex_ready_go holds.
// When s0_e1_br predicts correctly while paired s1 memory stalls, ex_bpu_updated prevents double updates.
wire ex_br_mispred_ok = id_ex_valid0 && (s0_e1_br || s1_e1_br) && mem_allowin &&
                        !ex_flush && !mem_redirect_pending &&
                        !id_ex_exception0 && !id_ex_refetch0 &&
                        !tlbsrch_wait && !div_wait && !ex_counter_wait;

wire bpu_upd_fire         = ex_br_mispred_ok && !ex_bpu_updated;
assign ex_br_mispred      = ex_br_mispred_ok && ex_mispred_raw;
assign ex_br_redirect_pc  = ex_actual_target;
assign bpu_upd_valid      = bpu_upd_fire && (ex_is_br || br_pred_tkn);
assign bpu_upd_pc         = br_pc_sel;
assign bpu_upd_is_br      = ex_is_br;
assign bpu_upd_is_cond    = ex_is_cond_br;
assign bpu_upd_btype      = br_btype_sel;
assign bpu_upd_taken      = ex_actual_taken;
assign bpu_upd_target     = ex_taken_target;
assign bpu_upd_pred_taken = br_pred_tkn;
assign bpu_upd_meta       = br_pred_meta;

// Squash Slot 1 whenever older Slot 0 takes an exception, refetch, or mispredicts an E1 branch.
wire s0_br_mispred = !br_from_s1 && ex_br_mispred;
assign ex_to_mem_valid0 = id_ex_valid0 && ex_ready_go && !ex_flush;
assign ex_to_mem_valid1 = id_ex_valid1 && ex_ready_go && !ex_flush &&
                          !ex_exception0 && !id_ex_refetch0 && !s0_br_mispred;

always @(posedge clk) begin
    if (reset)
        stable_counter <= 64'b0;
    else
        stable_counter <= stable_counter + 64'd1;
end

// --- ID/EX pipeline registers + MEM-drain late operand capture ---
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
        id_ex_src1_is_pc0    <= id_src1_is_pc0;
        id_ex_src2_is_imm0   <= id_src2_is_imm0;
        id_ex_br_is_jirl0    <= id_br_is_jirl0;
        id_ex_late_alu0      <= id_late_alu0;
        id_ex_late_br0       <= id_late_br0;
        id_ex_late_st_data0  <= id_late_st_data0;
        id_ex_rj_tag0        <= id_rj_tag0;
        id_ex_rkd_tag0       <= id_rkd_tag0;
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
    end else if (!ex_allowin && id_ex_valid0 && mem_allowin && !ex_flush) begin
        // MEM is advancing while EX holds (e.g., uncached wait / stall): capture MEM0/MEM1 late operands!
        if (id_ex_rj_tag0 == 2'b01 || id_ex_rj_tag0 == 2'b10) begin
            if (!id_ex_src1_is_pc0) id_ex_alu_src1_0 <= eff_rj0;
            if (id_ex_br_is_jirl0)  id_ex_br_base0   <= eff_rj0;
            id_ex_rj_tag0 <= 2'b00;
        end
        if (id_ex_rkd_tag0 == 2'b01 || id_ex_rkd_tag0 == 2'b10) begin
            id_ex_rkd_value0 <= eff_rkd0;
            if (!id_ex_src2_is_imm0) id_ex_alu_src2_0 <= eff_rkd0;
            id_ex_rkd_tag0 <= 2'b00;
        end
    end

    if (id_to_ex_valid1 && ex_allowin) begin
        id_ex_alu_op1       <= alu_op1;
        id_ex_alu_src1_1    <= alu_src1_1;
        id_ex_alu_src2_1    <= alu_src2_1;
        id_ex_src1_is_pc1   <= id_src1_is_pc1;
        id_ex_src2_is_imm1  <= id_src2_is_imm1;
        id_ex_br_is_jirl1   <= id_br_is_jirl1;
        id_ex_late_alu1     <= id_late_alu1;
        id_ex_late_br1      <= id_late_br1;
        id_ex_late_st_data1 <= id_late_st_data1;
        id_ex_rj_tag1       <= id_rj_tag1;
        id_ex_rkd_tag1      <= id_rkd_tag1;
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
    end else if (!ex_allowin && id_ex_valid1 && mem_allowin && !ex_flush) begin
        if (id_ex_rj_tag1 == 2'b01 || id_ex_rj_tag1 == 2'b10) begin
            if (!id_ex_src1_is_pc1) id_ex_alu_src1_1 <= eff_rj1;
            if (id_ex_br_is_jirl1)  id_ex_br_base1   <= eff_rj1;
            id_ex_rj_tag1 <= 2'b00;
        end
        if (id_ex_rkd_tag1 == 2'b01 || id_ex_rkd_tag1 == 2'b10) begin
            id_ex_rkd_value1 <= eff_rkd1;
            if (!id_ex_src2_is_imm1) id_ex_alu_src2_1 <= eff_rkd1;
            id_ex_rkd_tag1 <= 2'b00;
        end
    end

    if (reset || ex_flush) begin
        id_ex_valid0      <= 1'b0;
        id_ex_valid1      <= 1'b0;
        id_ex_pred_taken0 <= 1'b0;
        id_ex_pred_taken1 <= 1'b0;
        id_ex_late_alu0   <= 1'b0;
        id_ex_late_alu1   <= 1'b0;
        id_ex_late_br0    <= 1'b0;
        id_ex_late_br1    <= 1'b0;
    end else if (ex_allowin) begin
        id_ex_valid0 <= id_to_ex_valid0;
        id_ex_valid1 <= id_to_ex_valid1;
        if (!id_to_ex_valid0) begin
            id_ex_pred_taken0 <= 1'b0;
            id_ex_late_alu0   <= 1'b0;
            id_ex_late_br0    <= 1'b0;
        end
        if (!id_to_ex_valid1) begin
            id_ex_pred_taken1 <= 1'b0;
            id_ex_late_alu1   <= 1'b0;
            id_ex_late_br1    <= 1'b0;
        end
    end
end

always @(posedge clk) begin
    if (reset || ex_flush) begin
        div_sent         <= 1'b0;
        div_result_valid <= 1'b0;
        div_result_buf   <= 32'b0;
        ex_bpu_updated   <= 1'b0;
    end else if (ex_allowin) begin
        div_sent         <= 1'b0;
        div_result_valid <= 1'b0;
        ex_bpu_updated   <= 1'b0;
    end else begin
        if (div_start)
            div_sent <= 1'b1;
        if (bpu_upd_fire)
            ex_bpu_updated <= 1'b1;
        if (id_ex_valid0 && id_ex_is_div0 && div_done && !div_result_valid) begin
            div_result_valid <= 1'b1;
            div_result_buf   <= div_want_rem ? div_remainder : div_quotient;
        end
    end
end

endmodule
