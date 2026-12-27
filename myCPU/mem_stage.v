// Dual-issue EX/MEM (E2) stage: data response handshake, shared load formatting,
// Dual Late-E2 ALUs, Shared Late-E2 Branch Resolution, and Late-Store-Data drive.
module mem_stage(
    input  wire        clk,
    input  wire        reset,
    input  wire        data_sram_data_ok,
    input  wire [31:0] data_sram_rdata,
    input  wire [31:0] data_sram_rdata1,
    input  wire        pipeline_flush,
    input  wire        data_addr_fire,
    input  wire        data_dual_fire,
    input  wire        wb_allowin,
    // Slot 0 inputs from EX (full capabilities + Late-E2)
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
    input  wire        id_ex_late_alu0,
    input  wire        id_ex_late_br0,
    input  wire [11:0] id_ex_alu_op0,
    input  wire [31:0] ex_e2_alu_src1_0,
    input  wire [31:0] ex_e2_alu_src2_0,
    input  wire [31:0] ex_e2_br_src1_0,
    input  wire [31:0] ex_e2_br_rkd0,
    input  wire [31:0] ex_e2_br_base0,
    input  wire [5:0]  id_ex_br_type0,
    input  wire        id_ex_br_uncond0,
    input  wire [2:0]  id_ex_br_btype0,
    input  wire [31:0] id_ex_br_offs0,
    input  wire        id_ex_pred_taken0,
    input  wire [31:0] id_ex_pred_target0,
    input  wire [36:0] id_ex_pred_meta0,
    // Slot 1 inputs from EX (non-serializing + Late-E2)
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
    input  wire        id_ex_late_alu1,
    input  wire        id_ex_late_br1,
    input  wire [11:0] id_ex_alu_op1,
    input  wire [31:0] ex_e2_alu_src1_1,
    input  wire [31:0] ex_e2_alu_src2_1,
    input  wire [31:0] ex_e2_br_src1_1,
    input  wire [31:0] ex_e2_br_rkd1,
    input  wire [31:0] ex_e2_br_base1,
    input  wire [5:0]  id_ex_br_type1,
    input  wire        id_ex_br_uncond1,
    input  wire [2:0]  id_ex_br_btype1,
    input  wire [31:0] id_ex_br_offs1,
    input  wire        id_ex_pred_taken1,
    input  wire [31:0] id_ex_pred_target1,
    input  wire [36:0] id_ex_pred_meta1,
    // Late store data inputs from EX & outputs to DCache LOOKUP
    input  wire        ex_late_st_data,
    input  wire [31:0] ex_st_wdata_e2,
    output wire        data_sram_wdata_e2_en,
    output wire [31:0] data_sram_wdata_e2,
    // Late-E2 branch resolution & BPU update outputs
    output wire        ex_mem_has_late_br,
    output wire        mem_br_mispred,
    output wire [31:0] mem_br_redirect_pc,
    output wire        mem_bpu_upd_valid,
    output wire [31:0] mem_bpu_upd_pc,
    output wire        mem_bpu_upd_is_br,
    output wire        mem_bpu_upd_is_cond,
    output wire [2:0]  mem_bpu_upd_btype,
    output wire        mem_bpu_upd_taken,
    output wire [31:0] mem_bpu_upd_target,
    output wire        mem_bpu_upd_pred_taken,
    output wire [36:0] mem_bpu_upd_meta,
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
reg        ex_mem_dual_mem;
reg        mem_data_arrived;
reg [31:0] mem_rdata_buf;
reg [31:0] mem_rdata1_buf;

// Late-E2 ALU, Branch, and Store-Data registers (pure FFs for fast 50 MHz E2 execution!)
reg        ex_mem_late_alu0;
reg [11:0] ex_mem_alu_op0;
reg [31:0] ex_mem_alu_src1_0;
reg [31:0] ex_mem_alu_src2_0;
reg        ex_mem_late_br0;
reg [31:0] ex_mem_br_src1_0;
reg [31:0] ex_mem_br_rkd0;
reg [5:0]  ex_mem_br_type0;
reg        ex_mem_br_uncond0;
reg [2:0]  ex_mem_br_btype0;
reg [31:0] ex_mem_br_base0;
reg [31:0] ex_mem_br_offs0;
reg        ex_mem_pred_taken0;
reg [31:0] ex_mem_pred_target0;
reg [36:0] ex_mem_pred_meta0;

reg        ex_mem_late_alu1;
reg [11:0] ex_mem_alu_op1;
reg [31:0] ex_mem_alu_src1_1;
reg [31:0] ex_mem_alu_src2_1;
reg        ex_mem_late_br1;
reg [31:0] ex_mem_br_src1_1;
reg [31:0] ex_mem_br_rkd1;
reg [5:0]  ex_mem_br_type1;
reg        ex_mem_br_uncond1;
reg [2:0]  ex_mem_br_btype1;
reg [31:0] ex_mem_br_base1;
reg [31:0] ex_mem_br_offs1;
reg        ex_mem_pred_taken1;
reg [31:0] ex_mem_pred_target1;
reg [36:0] ex_mem_pred_meta1;

reg        ex_mem_late_st_data;
reg [31:0] ex_mem_st_wdata;

wire ex_fetch_addr_fault0 = id_ex_exception0 &&
                            ((id_ex_ecode0 == 6'h08) ||  // ADEF
                             (id_ex_ecode0 == 6'h3f) ||  // TLBR
                             (id_ex_ecode0 == 6'h03) ||  // PIF
                             (id_ex_ecode0 == 6'h07));   // PPI

always @(posedge clk) begin
    if (reset || pipeline_flush) begin
        ex_mem_valid0       <= 1'b0;
        ex_mem_valid1       <= 1'b0;
        ex_mem_mem_req      <= 1'b0;
        ex_mem_dual_mem     <= 1'b0;
        mem_data_arrived    <= 1'b0;
        mem_rdata_buf       <= 32'b0;
        mem_rdata1_buf      <= 32'b0;
        ex_mem_late_alu0    <= 1'b0;
        ex_mem_late_alu1    <= 1'b0;
        ex_mem_late_br0     <= 1'b0;
        ex_mem_late_br1     <= 1'b0;
        ex_mem_late_st_data <= 1'b0;
        ex_mem_st_wdata     <= 32'b0;
    end else if (mem_allowin) begin
        ex_mem_valid0       <= ex_to_mem_valid0;
        ex_mem_valid1       <= ex_to_mem_valid1;
        ex_mem_mem_req      <= ex_to_mem_valid0 && data_addr_fire;
        ex_mem_dual_mem     <= ex_to_mem_valid0 && data_dual_fire;
        mem_data_arrived    <= 1'b0;
        ex_mem_late_st_data <= ex_to_mem_valid0 && data_addr_fire && ex_late_st_data;
        if (ex_to_mem_valid0 && data_addr_fire && ex_late_st_data)
            ex_mem_st_wdata <= ex_st_wdata_e2;
        if (!ex_to_mem_valid0) begin
            ex_mem_late_alu0 <= 1'b0;
            ex_mem_late_br0  <= 1'b0;
        end
        if (!ex_to_mem_valid1) begin
            ex_mem_late_alu1 <= 1'b0;
            ex_mem_late_br1  <= 1'b0;
        end
    end else if (ex_mem_mem_req && data_sram_data_ok && !mem_data_arrived) begin
        mem_data_arrived    <= 1'b1;
        mem_rdata_buf       <= data_sram_rdata;
        mem_rdata1_buf      <= data_sram_rdata1;
        ex_mem_late_st_data <= 1'b0;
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
        ex_mem_late_alu0      <= id_ex_late_alu0;
        ex_mem_alu_op0        <= id_ex_alu_op0;
        ex_mem_alu_src1_0     <= ex_e2_alu_src1_0;
        ex_mem_alu_src2_0     <= ex_e2_alu_src2_0;
        ex_mem_late_br0       <= id_ex_late_br0;
        ex_mem_br_src1_0      <= ex_e2_br_src1_0;
        ex_mem_br_rkd0        <= ex_e2_br_rkd0;
        ex_mem_br_type0       <= id_ex_br_type0;
        ex_mem_br_uncond0     <= id_ex_br_uncond0;
        ex_mem_br_btype0      <= id_ex_br_btype0;
        ex_mem_br_base0       <= ex_e2_br_base0;
        ex_mem_br_offs0       <= id_ex_br_offs0;
        ex_mem_pred_taken0    <= id_ex_pred_taken0;
        ex_mem_pred_target0   <= id_ex_pred_target0;
        ex_mem_pred_meta0     <= id_ex_pred_meta0;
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
        ex_mem_late_alu1     <= id_ex_late_alu1;
        ex_mem_alu_op1       <= id_ex_alu_op1;
        ex_mem_alu_src1_1    <= ex_e2_alu_src1_1;
        ex_mem_alu_src2_1    <= ex_e2_alu_src2_1;
        ex_mem_late_br1      <= id_ex_late_br1;
        ex_mem_br_src1_1     <= ex_e2_br_src1_1;
        ex_mem_br_rkd1       <= ex_e2_br_rkd1;
        ex_mem_br_type1      <= id_ex_br_type1;
        ex_mem_br_uncond1    <= id_ex_br_uncond1;
        ex_mem_br_btype1     <= id_ex_br_btype1;
        ex_mem_br_base1      <= ex_e2_br_base1;
        ex_mem_br_offs1      <= id_ex_br_offs1;
        ex_mem_pred_taken1   <= id_ex_pred_taken1;
        ex_mem_pred_target1  <= id_ex_pred_target1;
        ex_mem_pred_meta1    <= id_ex_pred_meta1;
    end
end

// --- Late Store Data output to DCache LOOKUP (pure FF outputs) ---
assign data_sram_wdata_e2_en = ex_mem_valid0 && ex_mem_late_st_data;
assign data_sram_wdata_e2    = ex_mem_st_wdata;

// --- Dual E2 ALUs (pure FF inputs -> fast 50 MHz timing) ---
wire [31:0] e2_alu_res0, e2_alu_res1;
alu u_e2_alu0 (
    .alu_op     (ex_mem_alu_op0   ),
    .alu_src1   (ex_mem_alu_src1_0),
    .alu_src2   (ex_mem_alu_src2_0),
    .alu_result (e2_alu_res0      )
);

alu u_e2_alu1 (
    .alu_op     (ex_mem_alu_op1   ),
    .alu_src1   (ex_mem_alu_src1_1),
    .alu_src2   (ex_mem_alu_src2_1),
    .alu_result (e2_alu_res1      )
);

// --- Shared E2 Branch Resolution (pure FF inputs) ---
wire s0_e2_br           = ex_mem_valid0 && ex_mem_late_br0;
wire s1_e2_br           = ex_mem_valid1 && ex_mem_late_br1;
assign ex_mem_has_late_br = s0_e2_br || s1_e2_br;
wire mem_br_from_s1     = s1_e2_br;

wire [31:0] e2_br_src1  = mem_br_from_s1 ? ex_mem_br_src1_1    : ex_mem_br_src1_0;
wire [31:0] e2_br_rkd   = mem_br_from_s1 ? ex_mem_br_rkd1      : ex_mem_br_rkd0;
wire [5:0]  e2_br_type  = mem_br_from_s1 ? ex_mem_br_type1     : ex_mem_br_type0;
wire        e2_br_uncond = mem_br_from_s1 ? ex_mem_br_uncond1  : ex_mem_br_uncond0;
wire [2:0]  e2_br_btype = mem_br_from_s1 ? ex_mem_br_btype1    : ex_mem_br_btype0;
wire [31:0] e2_br_base  = mem_br_from_s1 ? ex_mem_br_base1     : ex_mem_br_base0;
wire [31:0] e2_br_offs  = mem_br_from_s1 ? ex_mem_br_offs1     : ex_mem_br_offs0;
wire [31:0] e2_br_pc    = mem_br_from_s1 ? ex_mem_pc1          : ex_mem_pc0;
wire        e2_pred_tkn = mem_br_from_s1 ? ex_mem_pred_taken1  : ex_mem_pred_taken0;
wire [31:0] e2_pred_tgt = mem_br_from_s1 ? ex_mem_pred_target1 : ex_mem_pred_target0;
wire [36:0] e2_pred_meta = mem_br_from_s1 ? ex_mem_pred_meta1  : ex_mem_pred_meta0;

wire e2_br_eq  = (e2_br_src1 == e2_br_rkd);
wire e2_br_ltu = (e2_br_src1 <  e2_br_rkd);
wire e2_br_lt  = (e2_br_src1[31] ^ e2_br_rkd[31]) ? e2_br_src1[31] : e2_br_ltu;
wire e2_cond_taken = (e2_br_type[0] &&  e2_br_eq)  ||
                     (e2_br_type[1] && !e2_br_eq)  ||
                     (e2_br_type[2] &&  e2_br_lt)  ||
                     (e2_br_type[3] && !e2_br_lt)  ||
                     (e2_br_type[4] &&  e2_br_ltu) ||
                     (e2_br_type[5] && !e2_br_ltu);
wire e2_is_cond_br   = |e2_br_type;
wire e2_is_br        = e2_is_cond_br || e2_br_uncond;
wire e2_actual_taken = e2_br_uncond || e2_cond_taken;
wire [31:0] e2_taken_target  = e2_br_base + e2_br_offs;
wire [31:0] e2_fallthrough   = e2_br_pc + 32'd4;
wire [31:0] e2_actual_target = e2_actual_taken ? e2_taken_target : e2_fallthrough;
wire e2_mispred_raw  = (e2_actual_taken != e2_pred_tkn) ||
                       (e2_actual_taken && (e2_actual_target != e2_pred_tgt));

assign mem_ready_go = !ex_mem_mem_req || mem_data_arrived || data_sram_data_ok;
assign mem_allowin  = !ex_mem_valid0 || (mem_ready_go && wb_allowin);

wire mem_br_commit_ok = ex_mem_has_late_br && mem_ready_go && wb_allowin &&
                        !pipeline_flush && !ex_mem_exception0 && !ex_mem_refetch0;

assign mem_br_mispred         = mem_br_commit_ok && e2_mispred_raw;
assign mem_br_redirect_pc     = e2_actual_target;
assign mem_bpu_upd_valid      = mem_br_commit_ok && (e2_is_br || e2_pred_tkn);
assign mem_bpu_upd_pc         = e2_br_pc;
assign mem_bpu_upd_is_br      = e2_is_br;
assign mem_bpu_upd_is_cond    = e2_is_cond_br;
assign mem_bpu_upd_btype      = e2_br_btype;
assign mem_bpu_upd_taken      = e2_actual_taken;
assign mem_bpu_upd_target     = e2_taken_target;
assign mem_bpu_upd_pred_taken = e2_pred_tkn;
assign mem_bpu_upd_meta       = e2_pred_meta;

// Squash Slot 1 in MEM if older Slot 0 was a late branch that mispredicted.
wire mem_s0_br_mispred = !mem_br_from_s1 && mem_br_mispred;

assign mem_to_wb_valid0 = ex_mem_valid0 && mem_ready_go && !pipeline_flush;
assign mem_to_wb_valid1 = ex_mem_valid1 && mem_ready_go && !pipeline_flush && !mem_s0_br_mispred;
assign mem_redirect_pending =
    (ex_mem_valid0 && (ex_mem_ertn0 || ex_mem_exception0 || ex_mem_refetch0)) ||
    (ex_mem_valid1 && ex_mem_exception1) ||
    (ex_mem_has_late_br && !ex_mem_exception0 && !ex_mem_refetch0 && e2_mispred_raw);

// --- Dual load byte/half/word extraction (supports simultaneous LD+LD, LD+ST, ST+LD) ---
wire [31:0] mem_rdata0_eff   = mem_data_arrived ? mem_rdata_buf  : data_sram_rdata;
wire [31:0] mem_rdata1_eff   = mem_data_arrived ? mem_rdata1_buf : data_sram_rdata1;
wire [31:0] mem_s1_raw_rdata = ex_mem_dual_mem  ? mem_rdata1_eff : mem_rdata0_eff;

wire [1:0]  load_addr_low0 = ex_mem_op_result0[1:0];
wire [7:0]  load_byte0 =
    (load_addr_low0 == 2'b00) ? mem_rdata0_eff[7:0]   :
    (load_addr_low0 == 2'b01) ? mem_rdata0_eff[15:8]  :
    (load_addr_low0 == 2'b10) ? mem_rdata0_eff[23:16] :
                                mem_rdata0_eff[31:24];
wire [15:0] load_half0 = load_addr_low0[1] ? mem_rdata0_eff[31:16] : mem_rdata0_eff[15:0];
wire [31:0] load_byte_res0 = ex_mem_signed0 ? {{24{load_byte0[7]}}, load_byte0} : {24'b0, load_byte0};
wire [31:0] load_half_res0 = ex_mem_signed0 ? {{16{load_half0[15]}}, load_half0} : {16'b0, load_half0};
wire [31:0] load_formatted0 =
    (ex_mem_mem_re0 == 4'b0001) ? load_byte_res0 :
    (ex_mem_mem_re0 == 4'b0011) ? load_half_res0 :
                                  mem_rdata0_eff;

wire [1:0]  load_addr_low1 = ex_mem_op_result1[1:0];
wire [7:0]  load_byte1 =
    (load_addr_low1 == 2'b00) ? mem_s1_raw_rdata[7:0]   :
    (load_addr_low1 == 2'b01) ? mem_s1_raw_rdata[15:8]  :
    (load_addr_low1 == 2'b10) ? mem_s1_raw_rdata[23:16] :
                                mem_s1_raw_rdata[31:24];
wire [15:0] load_half1 = load_addr_low1[1] ? mem_s1_raw_rdata[31:16] : mem_s1_raw_rdata[15:0];
wire [31:0] load_byte_res1 = ex_mem_signed1 ? {{24{load_byte1[7]}}, load_byte1} : {24'b0, load_byte1};
wire [31:0] load_half_res1 = ex_mem_signed1 ? {{16{load_half1[15]}}, load_half1} : {16'b0, load_half1};
wire [31:0] load_formatted1 =
    (ex_mem_mem_re1 == 4'b0001) ? load_byte_res1 :
    (ex_mem_mem_re1 == 4'b0011) ? load_half_res1 :
                                  mem_s1_raw_rdata;

assign final_result0 = ex_mem_late_alu0    ? e2_alu_res0    :
                       ex_mem_res_from_mem0 ? load_formatted0 : ex_mem_op_result0;
assign final_result1 = ex_mem_late_alu1    ? e2_alu_res1    :
                       ex_mem_res_from_mem1 ? load_formatted1 : ex_mem_op_result1;

endmodule
