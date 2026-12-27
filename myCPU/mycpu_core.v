// Dual-issue superscalar LoongArch32R pipeline interconnect with Late-E2 execution.
module mycpu_core(
    input  wire        clk,
    input  wire        resetn,
    output wire        inst_uncached,
    output wire        data_uncached,
    output wire        data_uncached1,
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
    input  wire [2:0]  inst_sram_rdata_cnt,
    input  wire [31:0] inst_sram_rdata2,
    input  wire [31:0] inst_sram_rdata3,
    input  wire [31:0] inst_sram_rdata4,
    // data sram interface (Port 0 primary + Port 1 secondary dual-mem)
    output wire        data_sram_req,
    output wire        data_sram_wr,
    output wire [1:0]  data_sram_size,
    output wire [3:0]  data_sram_wstrb,
    output wire [31:0] data_sram_addr,
    output wire [31:0] data_sram_wdata,
    output wire        data_sram_wdata_e2_en,
    output wire [31:0] data_sram_wdata_e2,
    output wire        data_sram_req1,
    output wire        data_sram_wr1,
    output wire [1:0]  data_sram_size1,
    output wire [3:0]  data_sram_wstrb1,
    output wire [31:0] data_sram_addr1,
    output wire [31:0] data_sram_wdata1,
    input  wire        data_sram_addr_ok,
    input  wire        data_sram_data_ok,
    input  wire [31:0] data_sram_rdata,
    input  wire [31:0] data_sram_rdata1,
    // trace debug interface
    output wire [31:0] debug_wb_pc,
    output wire [ 3:0] debug_wb_rf_we,
    output wire [ 4:0] debug_wb_rf_wnum,
    output wire [31:0] debug_wb_rf_wdata
);
reg reset;
always @(posedge clk) reset <= ~resetn;

// BPU <-> IF / EX / MEM signals (EX E1 and MEM E2 branch updates are mutually exclusive)
wire [2:0]  pkt_cnt;
wire [31:0] pkt_next_pc;
wire        pkt_has_bpu_upd;
wire [1:0]  pkt_bpu_pos;
wire        pred0_taken;
wire [31:0] pred0_target;
wire [36:0] pred0_meta;
wire        pred1_taken;
wire [31:0] pred1_target;
wire [36:0] pred1_meta;
wire        pred2_taken;
wire [31:0] pred2_target;
wire [36:0] pred2_meta;
wire        pred3_taken;
wire [31:0] pred3_target;
wire [36:0] pred3_meta;
wire        bpu_pred_fire;
wire        bpu_undo_spec;
wire        ex_br_mispred;
wire [31:0] ex_br_redirect_pc;
wire        ex_bpu_upd_valid;
wire [31:0] ex_bpu_upd_pc;
wire        ex_bpu_upd_is_br;
wire        ex_bpu_upd_is_cond;
wire [2:0]  ex_bpu_upd_btype;
wire        ex_bpu_upd_taken;
wire [31:0] ex_bpu_upd_target;
wire        ex_bpu_upd_pred_taken;
wire [36:0] ex_bpu_upd_meta;

wire        mem_br_mispred;
wire [31:0] mem_br_redirect_pc;
wire        mem_bpu_upd_valid;
wire [31:0] mem_bpu_upd_pc;
wire        mem_bpu_upd_is_br;
wire        mem_bpu_upd_is_cond;
wire [2:0]  mem_bpu_upd_btype;
wire        mem_bpu_upd_taken;
wire [31:0] mem_bpu_upd_target;
wire        mem_bpu_upd_pred_taken;
wire [36:0] mem_bpu_upd_meta;

wire        br_mispred_any     = mem_br_mispred || ex_br_mispred;
wire [31:0] br_redirect_any    = mem_br_mispred    ? mem_br_redirect_pc     : ex_br_redirect_pc;
wire        bpu_upd_valid_any  = mem_bpu_upd_valid || ex_bpu_upd_valid;
wire [31:0] bpu_upd_pc_any     = mem_bpu_upd_valid ? mem_bpu_upd_pc         : ex_bpu_upd_pc;
wire        bpu_upd_is_br_any  = mem_bpu_upd_valid ? mem_bpu_upd_is_br      : ex_bpu_upd_is_br;
wire        bpu_upd_is_cond_any= mem_bpu_upd_valid ? mem_bpu_upd_is_cond    : ex_bpu_upd_is_cond;
wire [2:0]  bpu_upd_btype_any  = mem_bpu_upd_valid ? mem_bpu_upd_btype      : ex_bpu_upd_btype;
wire        bpu_upd_taken_any  = mem_bpu_upd_valid ? mem_bpu_upd_taken      : ex_bpu_upd_taken;
wire [31:0] bpu_upd_target_any = mem_bpu_upd_valid ? mem_bpu_upd_target     : ex_bpu_upd_target;
wire        bpu_upd_ptkn_any   = mem_bpu_upd_valid ? mem_bpu_upd_pred_taken : ex_bpu_upd_pred_taken;
wire [36:0] bpu_upd_meta_any   = mem_bpu_upd_valid ? mem_bpu_upd_meta       : ex_bpu_upd_meta;

// IF IB <-> ID signals
wire        fetch_redirect;
wire [1:0]  id_pop_cnt;
wire        ib_valid0;
wire [31:0] ib_pc0;
wire [31:0] ib_inst0;
wire        ib_pred0_taken;
wire [31:0] ib_pred0_target;
wire [36:0] ib_pred0_meta;
wire [3:0]  ib_fault0;
wire        ib_valid1;
wire [31:0] ib_pc1;
wire [31:0] ib_inst1;
wire        ib_pred1_taken;
wire [31:0] ib_pred1_target;
wire [36:0] ib_pred1_meta;
wire [3:0]  ib_fault1;

// ID -> EX Slot 0 signals
wire        id_to_ex_valid0;
wire [31:0] pc_reg0;
wire [5:0]  id_br_type0;
wire        id_br_uncond0;
wire [2:0]  id_br_btype0;
wire        id_br_is_jirl0;
wire [31:0] id_br_base0;
wire [31:0] id_br_offs0;
wire        id_pred_taken0;
wire [31:0] id_pred_target0;
wire [36:0] id_pred_meta0;
wire [11:0] alu_op0;
wire        id_src1_is_pc0;
wire        id_src2_is_imm0;
wire        id_late_alu0;
wire        id_late_br0;
wire        id_late_st_data0;
wire [1:0]  id_rj_tag0;
wire [1:0]  id_rkd_tag0;
wire [2:0]  mul_op0;
wire [3:0]  div_op0;
wire        res_from_mem0;
wire        gr_we0;
wire [4:0]  dest0;
wire [31:0] rkd_value0;
wire        is_mul0;
wire        is_div0;
wire        inst_syscall0;
wire        inst_ertn0;
wire        inst_csr0;
wire [13:0] id_csr_num0;
wire        id_csr_we0;
wire [31:0] id_csr_wmask0;
wire [31:0] id_csr_wvalue0;
wire        inst_rdcntvh_w0;
wire        inst_rdcntid0;
wire        inst_counter0;
wire        id_exception0;
wire [5:0]  id_ecode0;
wire [31:0] alu_src1_0;
wire [31:0] alu_src2_0;
wire [32:0] mul_src1_0;
wire [32:0] mul_src2_0;
wire [32:0] div_src1_0;
wire [32:0] div_src2_0;
wire [3:0]  mem_we_loc0;
wire        mem_signed0;
wire [3:0]  mem_re_loc0;
wire        id_refetch0;
wire        inst_tlbwr0;
wire        inst_invtlb0;
wire [4:0]  id_invtlb_op0;
wire        inst_tlbsrch0;
wire        inst_tlbfill0;
wire        inst_tlbrd0;

// ID -> EX Slot 1 signals
wire        id_to_ex_valid1;
wire [31:0] pc_reg1;
wire [5:0]  id_br_type1;
wire        id_br_uncond1;
wire [2:0]  id_br_btype1;
wire        id_br_is_jirl1;
wire [31:0] id_br_base1;
wire [31:0] id_br_offs1;
wire        id_pred_taken1;
wire [31:0] id_pred_target1;
wire [36:0] id_pred_meta1;
wire [11:0] alu_op1;
wire        id_src1_is_pc1;
wire        id_src2_is_imm1;
wire        id_late_alu1;
wire        id_late_br1;
wire        id_late_st_data1;
wire [1:0]  id_rj_tag1;
wire [1:0]  id_rkd_tag1;
wire [2:0]  mul_op1;
wire        res_from_mem1;
wire        gr_we1;
wire [4:0]  dest1;
wire [31:0] rkd_value1;
wire        is_mul1;
wire [31:0] alu_src1_1;
wire [31:0] alu_src2_1;
wire [32:0] mul_src1_1;
wire [32:0] mul_src2_1;
wire [3:0]  mem_we_loc1;
wire        mem_signed1;
wire [3:0]  mem_re_loc1;

// EX -> MEM / ID signals
wire        ex_allowin;
wire        ex_to_mem_valid0;
wire        ex_to_mem_valid1;
wire        ex_exception0;
wire [5:0]  ex_ecode0;
wire [31:0] alu_result0;
wire [31:0] op_result0;
wire [31:0] ex_forward_result0;
wire        ex_exception1;
wire [5:0]  ex_ecode1;
wire [31:0] alu_result1;
wire [31:0] op_result1;
wire [31:0] ex_forward_result1;
wire        id_ex_has_late_br;
wire        id_ex_late_alu0;
wire        id_ex_late_br0;
wire [11:0] id_ex_alu_op0;
wire [31:0] ex_e2_alu_src1_0;
wire [31:0] ex_e2_alu_src2_0;
wire [31:0] ex_e2_br_src1_0;
wire [31:0] ex_e2_br_rkd0;
wire [31:0] ex_e2_br_base0;
wire [5:0]  id_ex_br_type0;
wire        id_ex_br_uncond0;
wire [2:0]  id_ex_br_btype0;
wire [31:0] id_ex_br_offs0;
wire        id_ex_pred_taken0;
wire [31:0] id_ex_pred_target0;
wire [36:0] id_ex_pred_meta0;
wire        id_ex_late_alu1;
wire        id_ex_late_br1;
wire [11:0] id_ex_alu_op1;
wire [31:0] ex_e2_alu_src1_1;
wire [31:0] ex_e2_alu_src2_1;
wire [31:0] ex_e2_br_src1_1;
wire [31:0] ex_e2_br_rkd1;
wire [31:0] ex_e2_br_base1;
wire [5:0]  id_ex_br_type1;
wire        id_ex_br_uncond1;
wire [2:0]  id_ex_br_btype1;
wire [31:0] id_ex_br_offs1;
wire        id_ex_pred_taken1;
wire [31:0] id_ex_pred_target1;
wire [36:0] id_ex_pred_meta1;
wire        ex_late_st_data;
wire [31:0] ex_st_wdata_e2;

wire        id_ex_res_from_mem0;
wire        id_ex_gr_we0;
wire [4:0]  id_ex_dest0;
wire [31:0] id_ex_pc0;
wire        id_ex_valid0;
wire        id_ex_is_csr0;
wire        id_ex_csr_we0;
wire [13:0] id_ex_csr_num0;
wire [31:0] id_ex_csr_wmask0;
wire [31:0] id_ex_csr_wvalue0;
wire        id_ex_syscall0;
wire        id_ex_ertn0;
wire        id_ex_exception0;
wire [5:0]  id_ex_ecode0;
wire        id_ex_mem_signed0;
wire [3:0]  id_ex_mem_re_loc0;
wire        id_ex_refetch0;
wire        id_ex_tlbwr0;
wire [3:0]  tlb_fill_index;
wire        ex_invtlb_valid;
wire [4:0]  ex_invtlb_op;
wire [9:0]  ex_invtlb_asid;
wire [18:0] ex_invtlb_vppn;
wire        id_ex_tlbsrch0;
wire        id_ex_invtlb0;
wire        id_ex_tlbfill0;
wire        id_ex_tlbrd0;
wire        id_ex_res_from_mem1;
wire        id_ex_gr_we1;
wire [4:0]  id_ex_dest1;
wire [31:0] id_ex_pc1;
wire        id_ex_valid1;
wire        id_ex_mem_signed1;
wire [3:0]  id_ex_mem_re_loc1;
wire        data_addr_fire;
wire        data_dual_fire;
wire        data_p0_from_s1;

// MEM -> WB / ID signals
wire        ex_mem_has_late_br;
wire        mem_redirect_pending;
wire        mem_allowin;
wire        mem_ready_go;
wire        mem_to_wb_valid0;
wire        mem_to_wb_valid1;
wire [31:0] final_result0;
wire [31:0] final_result1;
wire        ex_mem_res_from_mem0;
wire [31:0] ex_mem_op_result0;
wire        ex_mem_gr_we0;
wire [4:0]  ex_mem_dest0;
wire [31:0] ex_mem_pc0;
wire        ex_mem_valid0;
wire        ex_mem_is_csr0;
wire        ex_mem_csr_we0;
wire [13:0] ex_mem_csr_num0;
wire [31:0] ex_mem_csr_wmask0;
wire [31:0] ex_mem_csr_wvalue0;
wire        ex_mem_syscall0;
wire        ex_mem_ertn0;
wire        ex_mem_refetch0;
wire        ex_mem_tlbwr0;
wire        ex_mem_tlbsrch0;
wire        ex_mem_tlbsrch_found0;
wire [3:0]  ex_mem_tlbsrch_index0;
wire        ex_mem_tlbfill0;
wire        ex_mem_tlbrd0;
wire        ex_mem_exception0;
wire [5:0]  ex_mem_ecode0;
wire [31:0] ex_mem_vaddr0;
wire        ex_mem_res_from_mem1;
wire [31:0] ex_mem_op_result1;
wire        ex_mem_gr_we1;
wire [4:0]  ex_mem_dest1;
wire [31:0] ex_mem_pc1;
wire        ex_mem_valid1;
wire        ex_mem_exception1;
wire [5:0]  ex_mem_ecode1;
wire [31:0] ex_mem_vaddr1;

// WB -> ID / CSR / TLB signals
wire        dbg_fifo_empty;
wire [31:0] wb_result0;
wire [31:0] wb_result1;
wire        pipeline_flush;
wire [31:0] redirect_pc;
wire        wb_allowin;
wire        rf_we0;
wire [4:0]  rf_waddr0;
wire [31:0] rf_wdata0;
wire        rf_we1;
wire [4:0]  rf_waddr1;
wire [31:0] rf_wdata1;
wire [4:0]  mem_wb_dest0;
wire        mem_wb_gr_we0;
wire        mem_wb_valid0;
wire        mem_wb_csr_we0;
wire [13:0] mem_wb_csr_num0;
wire [4:0]  mem_wb_dest1;
wire        mem_wb_gr_we1;
wire        mem_wb_valid1;
wire [31:0] wb_pc;
wire [31:0] wb_vaddr;
wire [31:0] mem_wb_csr_wmask0;
wire [31:0] mem_wb_csr_wvalue0;
wire        wb_csr_we;
wire        wb_ex;
wire        ertn_flush;
wire [5:0]  wb_ecode;
wire        tlb_we;
wire        tlb_fill_we;
wire [3:0]  tlb_write_index;
wire        tlbsrch_we;
wire        mem_wb_tlbsrch_found0;
wire [3:0]  mem_wb_tlbsrch_index0;
wire        tlbrd_we;

// CSR & TLB interconnect
wire        has_int;
wire [31:0] csr_rvalue;
wire [31:0] ex_entry;
wire [31:0] ertn_entry;
wire        tlbrd_e;
wire [5:0]  tlbrd_ps;
wire [9:0]  tlbrd_asid;
wire [18:0] tlbrd_vppn;
wire [31:0] tlbrd_elo0;
wire [31:0] tlbrd_elo1;
wire        tlbrd_g;
wire [19:0] tlbrd_ppn0;
wire [1:0]  tlbrd_mat0;
wire [1:0]  tlbrd_plv0;
wire        tlbrd_d0;
wire        tlbrd_v0;
wire [19:0] tlbrd_ppn1;
wire [1:0]  tlbrd_mat1;
wire [1:0]  tlbrd_plv1;
wire        tlbrd_d1;
wire        tlbrd_v1;
wire [3:0]  tlb_index;
wire        tlb_entry_e;
wire [5:0]  tlb_ps;
wire [18:0] tlb_vppn;
wire [9:0]  tlb_asid;
wire [31:0] tlb_elo0;
wire [31:0] tlb_elo1;
wire        tlbsrch_csr_busy;
wire        tlbsrch_found;
wire [3:0]  tlbsrch_index;

// MMU / Address Translation (Fetch = s0, Data Slot 0 / TLB ops = s1, Data Slot 1 = s2)
wire [31:0] fetch_vaddr;
wire [31:0] data_vaddr0;
wire [31:0] data_vaddr1;
wire [1:0]  crmd_datf, crmd_datm, s0_mat, s1_mat, s2_mat;
wire        crmd_da, crmd_pg;
wire [1:0]  current_plv;
wire [31:0] dmw0, dmw1;
wire        s0_found, s0_v, s1_v, s1_d, s2_found, s2_v, s2_d;
wire [1:0]  s0_plv, s1_plv, s2_plv;
wire [19:0] s0_ppn, s1_ppn, s2_ppn;
wire [5:0]  s0_ps, s1_ps, s2_ps;

wire direct_addr_mode = crmd_da && !crmd_pg;
wire mapped_addr_mode = !crmd_da && crmd_pg;
wire dmw0_plv_ok      = (current_plv == 2'd0 && dmw0[0]) || (current_plv == 2'd3 && dmw0[3]);
wire dmw1_plv_ok      = (current_plv == 2'd0 && dmw1[0]) || (current_plv == 2'd3 && dmw1[3]);
wire fetch_dmw0_hit   = (fetch_vaddr[31:29] == dmw0[31:29]) && dmw0_plv_ok;
wire fetch_dmw1_hit   = (fetch_vaddr[31:29] == dmw1[31:29]) && dmw1_plv_ok;
wire data0_dmw0_hit   = (data_vaddr0[31:29] == dmw0[31:29]) && dmw0_plv_ok;
wire data0_dmw1_hit   = (data_vaddr0[31:29] == dmw1[31:29]) && dmw1_plv_ok;
wire data1_dmw0_hit   = (data_vaddr1[31:29] == dmw0[31:29]) && dmw0_plv_ok;
wire data1_dmw1_hit   = (data_vaddr1[31:29] == dmw1[31:29]) && dmw1_plv_ok;
wire fetch_dmw_hit    = fetch_dmw0_hit || fetch_dmw1_hit;
wire data0_dmw_hit    = data0_dmw0_hit || data0_dmw1_hit;
wire data1_dmw_hit    = data1_dmw0_hit || data1_dmw1_hit;
wire fetch_uses_tlb   = mapped_addr_mode && !fetch_dmw_hit;
wire data0_uses_tlb   = mapped_addr_mode && !data0_dmw_hit;
wire data1_uses_tlb   = mapped_addr_mode && !data1_dmw_hit;

wire fetch_tlb_miss     = fetch_uses_tlb && !s0_found;
wire data_tlb_miss0     = data0_uses_tlb && !tlbsrch_found;
wire data_tlb_miss1     = data1_uses_tlb && !s2_found;
wire fetch_page_invalid = fetch_uses_tlb && s0_found && !s0_v;
wire fetch_page_priv    = fetch_uses_tlb && s0_found && s0_v && (current_plv > s0_plv);
wire data_page_invalid0 = data0_uses_tlb && tlbsrch_found && !s1_v;
wire data_page_priv0    = data0_uses_tlb && tlbsrch_found && s1_v && (current_plv > s1_plv);
wire data_page_clean0   = data0_uses_tlb && tlbsrch_found && s1_v && (current_plv <= s1_plv) && !s1_d;
wire data_page_invalid1 = data1_uses_tlb && s2_found && !s2_v;
wire data_page_priv1    = data1_uses_tlb && s2_found && s2_v && (current_plv > s2_plv);
wire data_page_clean1   = data1_uses_tlb && s2_found && s2_v && (current_plv <= s2_plv) && !s2_d;

wire [1:0] fetch_mat = direct_addr_mode ? crmd_datf :
                       fetch_dmw0_hit   ? dmw0[5:4] :
                       fetch_dmw1_hit   ? dmw1[5:4] : s0_mat;
wire [1:0] data_mat0 = direct_addr_mode ? crmd_datm :
                       data0_dmw0_hit   ? dmw0[5:4] :
                       data0_dmw1_hit   ? dmw1[5:4] : s1_mat;
wire [1:0] data_mat1 = direct_addr_mode ? crmd_datm :
                       data1_dmw0_hit   ? dmw0[5:4] :
                       data1_dmw1_hit   ? dmw1[5:4] : s2_mat;
wire data_uncached0_loc = (data_mat0 != 2'b01);
wire data_uncached1_loc = (data_mat1 != 2'b01);

assign inst_uncached  = (fetch_mat != 2'b01);
assign data_uncached  = data_p0_from_s1 ? data_uncached1_loc : data_uncached0_loc;
assign data_uncached1 = data_uncached1_loc;

wire [31:0] fetch_dmw_paddr = {fetch_dmw0_hit ? dmw0[27:25] : dmw1[27:25], fetch_vaddr[28:0]};
wire [31:0] data0_dmw_paddr = {data0_dmw0_hit ? dmw0[27:25] : dmw1[27:25], data_vaddr0[28:0]};
wire [31:0] data1_dmw_paddr = {data1_dmw0_hit ? dmw0[27:25] : dmw1[27:25], data_vaddr1[28:0]};
wire [31:0] fetch_tlb_paddr = (s0_ps == 6'd21) ? {s0_ppn[19:9], fetch_vaddr[20:0]} :
                                                 {s0_ppn, fetch_vaddr[11:0]};
wire [31:0] data0_tlb_paddr = (s1_ps == 6'd21) ? {s1_ppn[19:9], data_vaddr0[20:0]} :
                                                 {s1_ppn, data_vaddr0[11:0]};
wire [31:0] data1_tlb_paddr = (s2_ps == 6'd21) ? {s2_ppn[19:9], data_vaddr1[20:0]} :
                                                 {s2_ppn, data_vaddr1[11:0]};

wire [31:0] data_paddr0 = direct_addr_mode ? data_vaddr0 :
                          data0_dmw_hit    ? data0_dmw_paddr : data0_tlb_paddr;
wire [31:0] data_paddr1 = direct_addr_mode ? data_vaddr1 :
                          data1_dmw_hit    ? data1_dmw_paddr : data1_tlb_paddr;

assign inst_sram_addr  = direct_addr_mode ? fetch_vaddr :
                         fetch_dmw_hit    ? fetch_dmw_paddr : fetch_tlb_paddr;
assign data_sram_addr  = data_p0_from_s1  ? data_paddr1     : data_paddr0;
assign data_sram_addr1 = data_paddr1;

// --- Stage Instances ---
bpu u_bpu (
    .clk           (clk                ),
    .reset         (reset              ),
    .pred_pc0      (fetch_vaddr        ),
    .pred_fire     (bpu_pred_fire      ),
    .pred_uncached (inst_uncached      ),
    .undo_spec     (bpu_undo_spec      ),
    .pipeline_flush(pipeline_flush     ),
    .ex_br_mispred (br_mispred_any     ),
    .pkt_cnt       (pkt_cnt            ),
    .pkt_next_pc   (pkt_next_pc        ),
    .pkt_has_bpu_upd(pkt_has_bpu_upd   ),
    .pkt_bpu_pos   (pkt_bpu_pos        ),
    .pred0_taken   (pred0_taken        ),
    .pred0_target  (pred0_target       ),
    .pred0_meta    (pred0_meta         ),
    .pred1_taken   (pred1_taken        ),
    .pred1_target  (pred1_target       ),
    .pred1_meta    (pred1_meta         ),
    .pred2_taken   (pred2_taken        ),
    .pred2_target  (pred2_target       ),
    .pred2_meta    (pred2_meta         ),
    .pred3_taken   (pred3_taken        ),
    .pred3_target  (pred3_target       ),
    .pred3_meta    (pred3_meta         ),
    .upd_valid     (bpu_upd_valid_any  ),
    .upd_pc        (bpu_upd_pc_any     ),
    .upd_is_br     (bpu_upd_is_br_any  ),
    .upd_is_cond   (bpu_upd_is_cond_any),
    .upd_btype     (bpu_upd_btype_any  ),
    .upd_taken     (bpu_upd_taken_any  ),
    .upd_target    (bpu_upd_target_any ),
    .upd_pred_taken(bpu_upd_ptkn_any   ),
    .upd_meta      (bpu_upd_meta_any   )
);

if_stage u_if_stage (
    .fetch_tlb_miss        (fetch_tlb_miss        ),
    .fetch_page_invalid    (fetch_page_invalid    ),
    .fetch_page_priv       (fetch_page_priv       ),
    .inst_uncached         (inst_uncached         ),
    .clk                   (clk                   ),
    .reset                 (reset                 ),
    .inst_sram_addr_ok     (inst_sram_addr_ok     ),
    .inst_sram_data_ok     (inst_sram_data_ok     ),
    .inst_sram_rdata       (inst_sram_rdata       ),
    .inst_sram_rdata_cnt   (inst_sram_rdata_cnt   ),
    .inst_sram_rdata2      (inst_sram_rdata2      ),
    .inst_sram_rdata3      (inst_sram_rdata3      ),
    .inst_sram_rdata4      (inst_sram_rdata4      ),
    .pkt_cnt               (pkt_cnt               ),
    .pkt_next_pc           (pkt_next_pc           ),
    .pkt_has_bpu_upd       (pkt_has_bpu_upd       ),
    .pkt_bpu_pos           (pkt_bpu_pos           ),
    .pred0_taken           (pred0_taken           ),
    .pred0_target          (pred0_target          ),
    .pred0_meta            (pred0_meta            ),
    .pred1_taken           (pred1_taken           ),
    .pred1_target          (pred1_target          ),
    .pred1_meta            (pred1_meta            ),
    .pred2_taken           (pred2_taken           ),
    .pred2_target          (pred2_target          ),
    .pred2_meta            (pred2_meta            ),
    .pred3_taken           (pred3_taken           ),
    .pred3_target          (pred3_target          ),
    .pred3_meta            (pred3_meta            ),
    .ex_br_mispred         (br_mispred_any        ),
    .ex_br_redirect_pc     (br_redirect_any       ),
    .pipeline_flush        (pipeline_flush        ),
    .redirect_pc           (redirect_pc           ),
    .id_pop_cnt            (id_pop_cnt            ),
    .inst_sram_req         (inst_sram_req         ),
    .inst_sram_wr          (inst_sram_wr          ),
    .inst_sram_size        (inst_sram_size        ),
    .inst_sram_wstrb       (inst_sram_wstrb       ),
    .fetch_vaddr           (fetch_vaddr           ),
    .inst_sram_wdata       (inst_sram_wdata       ),
    .fetch_redirect        (fetch_redirect        ),
    .ib_valid0             (ib_valid0             ),
    .ib_pc0                (ib_pc0                ),
    .ib_inst0              (ib_inst0              ),
    .ib_pred0_taken        (ib_pred0_taken        ),
    .ib_pred0_target       (ib_pred0_target       ),
    .ib_pred0_meta         (ib_pred0_meta         ),
    .ib_fault0             (ib_fault0             ),
    .ib_valid1             (ib_valid1             ),
    .ib_pc1                (ib_pc1                ),
    .ib_inst1              (ib_inst1              ),
    .ib_pred1_taken        (ib_pred1_taken        ),
    .ib_pred1_target       (ib_pred1_target       ),
    .ib_pred1_meta         (ib_pred1_meta         ),
    .ib_fault1             (ib_fault1             ),
    .bpu_pred_fire         (bpu_pred_fire         ),
    .bpu_undo_spec         (bpu_undo_spec         )
);

id_stage u_id_stage (
    .clk                (clk                ),
    .reset              (reset              ),
    .pipeline_flush     (pipeline_flush     ),
    .has_int            (has_int            ),
    .ex_allowin         (ex_allowin         ),
    .br_mispred_any     (br_mispred_any     ),
    .mem_br_mispred     (mem_br_mispred     ),
    .mem_ready_go       (mem_ready_go       ),
    .id_ex_has_late_br  (id_ex_has_late_br  ),
    .ex_mem_has_late_br (ex_mem_has_late_br ),
    .rf_we0             (rf_we0             ),
    .rf_waddr0          (rf_waddr0          ),
    .rf_wdata0          (rf_wdata0          ),
    .rf_we1             (rf_we1             ),
    .rf_waddr1          (rf_waddr1          ),
    .rf_wdata1          (rf_wdata1          ),
    .id_ex_valid0       (id_ex_valid0       ),
    .id_ex_gr_we0       (id_ex_gr_we0       ),
    .id_ex_dest0        (id_ex_dest0        ),
    .id_ex_res_from_mem0(id_ex_res_from_mem0),
    .id_ex_late_alu0    (id_ex_late_alu0    ),
    .id_ex_is_csr0      (id_ex_is_csr0      ),
    .id_ex_csr_we0      (id_ex_csr_we0      ),
    .id_ex_csr_num0     (id_ex_csr_num0     ),
    .ex_forward_result0 (ex_forward_result0 ),
    .id_ex_valid1       (id_ex_valid1       ),
    .id_ex_gr_we1       (id_ex_gr_we1       ),
    .id_ex_dest1        (id_ex_dest1        ),
    .id_ex_res_from_mem1(id_ex_res_from_mem1),
    .id_ex_late_alu1    (id_ex_late_alu1    ),
    .ex_forward_result1 (ex_forward_result1 ),
    .ex_mem_valid0      (ex_mem_valid0      ),
    .ex_mem_gr_we0      (ex_mem_gr_we0      ),
    .ex_mem_dest0       (ex_mem_dest0       ),
    .ex_mem_res_from_mem0(ex_mem_res_from_mem0),
    .ex_mem_is_csr0     (ex_mem_is_csr0     ),
    .ex_mem_csr_we0     (ex_mem_csr_we0     ),
    .ex_mem_csr_num0    (ex_mem_csr_num0    ),
    .final_result0      (final_result0      ),
    .ex_mem_valid1      (ex_mem_valid1      ),
    .ex_mem_gr_we1      (ex_mem_gr_we1      ),
    .ex_mem_dest1       (ex_mem_dest1       ),
    .ex_mem_res_from_mem1(ex_mem_res_from_mem1),
    .final_result1      (final_result1      ),
    .mem_wb_valid0      (mem_wb_valid0      ),
    .mem_wb_gr_we0      (mem_wb_gr_we0      ),
    .mem_wb_dest0       (mem_wb_dest0       ),
    .mem_wb_csr_we0     (mem_wb_csr_we0     ),
    .mem_wb_csr_num0    (mem_wb_csr_num0    ),
    .wb_result0         (wb_result0         ),
    .mem_wb_valid1      (mem_wb_valid1      ),
    .mem_wb_gr_we1      (mem_wb_gr_we1      ),
    .mem_wb_dest1       (mem_wb_dest1       ),
    .wb_result1         (wb_result1         ),
    .ib_valid0          (ib_valid0          ),
    .ib_pc0             (ib_pc0             ),
    .ib_inst0           (ib_inst0           ),
    .ib_pred0_taken     (ib_pred0_taken     ),
    .ib_pred0_target    (ib_pred0_target    ),
    .ib_pred0_meta      (ib_pred0_meta      ),
    .ib_fault0          (ib_fault0          ),
    .ib_valid1          (ib_valid1          ),
    .ib_pc1             (ib_pc1             ),
    .ib_inst1           (ib_inst1           ),
    .ib_pred1_taken     (ib_pred1_taken     ),
    .ib_pred1_target    (ib_pred1_target    ),
    .ib_pred1_meta      (ib_pred1_meta      ),
    .ib_fault1          (ib_fault1          ),
    .id_pop_cnt         (id_pop_cnt         ),
    .id_to_ex_valid0    (id_to_ex_valid0    ),
    .pc_reg0            (pc_reg0            ),
    .id_br_type0        (id_br_type0        ),
    .id_br_uncond0      (id_br_uncond0      ),
    .id_br_btype0       (id_br_btype0       ),
    .id_br_is_jirl0     (id_br_is_jirl0     ),
    .id_br_base0        (id_br_base0        ),
    .id_br_offs0        (id_br_offs0        ),
    .id_pred_taken0     (id_pred_taken0     ),
    .id_pred_target0    (id_pred_target0    ),
    .id_pred_meta0      (id_pred_meta0      ),
    .alu_op0            (alu_op0            ),
    .id_src1_is_pc0     (id_src1_is_pc0     ),
    .id_src2_is_imm0    (id_src2_is_imm0    ),
    .id_late_alu0       (id_late_alu0       ),
    .id_late_br0        (id_late_br0        ),
    .id_late_st_data0   (id_late_st_data0   ),
    .id_rj_tag0         (id_rj_tag0         ),
    .id_rkd_tag0        (id_rkd_tag0        ),
    .mul_op0            (mul_op0            ),
    .div_op0            (div_op0            ),
    .res_from_mem0      (res_from_mem0      ),
    .gr_we0             (gr_we0             ),
    .dest0              (dest0              ),
    .rkd_value0         (rkd_value0         ),
    .is_mul0            (is_mul0            ),
    .is_div0            (is_div0            ),
    .inst_syscall0      (inst_syscall0      ),
    .inst_ertn0         (inst_ertn0         ),
    .inst_csr0          (inst_csr0          ),
    .id_csr_num0        (id_csr_num0        ),
    .id_csr_we0         (id_csr_we0         ),
    .id_csr_wmask0      (id_csr_wmask0      ),
    .id_csr_wvalue0     (id_csr_wvalue0     ),
    .inst_rdcntvh_w0    (inst_rdcntvh_w0    ),
    .inst_rdcntid0      (inst_rdcntid0      ),
    .inst_counter0      (inst_counter0      ),
    .id_exception0      (id_exception0      ),
    .id_ecode0          (id_ecode0          ),
    .alu_src1_0         (alu_src1_0         ),
    .alu_src2_0         (alu_src2_0         ),
    .mul_src1_0         (mul_src1_0         ),
    .mul_src2_0         (mul_src2_0         ),
    .div_src1_0         (div_src1_0         ),
    .div_src2_0         (div_src2_0         ),
    .mem_we_loc0        (mem_we_loc0        ),
    .mem_signed0        (mem_signed0        ),
    .mem_re_loc0        (mem_re_loc0        ),
    .id_refetch0        (id_refetch0        ),
    .inst_tlbwr0        (inst_tlbwr0        ),
    .inst_invtlb0       (inst_invtlb0       ),
    .id_invtlb_op0      (id_invtlb_op0      ),
    .inst_tlbsrch0      (inst_tlbsrch0      ),
    .inst_tlbfill0      (inst_tlbfill0      ),
    .inst_tlbrd0        (inst_tlbrd0        ),
    .id_to_ex_valid1    (id_to_ex_valid1    ),
    .pc_reg1            (pc_reg1            ),
    .id_br_type1        (id_br_type1        ),
    .id_br_uncond1      (id_br_uncond1      ),
    .id_br_btype1       (id_br_btype1       ),
    .id_br_is_jirl1     (id_br_is_jirl1     ),
    .id_br_base1        (id_br_base1        ),
    .id_br_offs1        (id_br_offs1        ),
    .id_pred_taken1     (id_pred_taken1     ),
    .id_pred_target1    (id_pred_target1    ),
    .id_pred_meta1      (id_pred_meta1      ),
    .alu_op1            (alu_op1            ),
    .id_src1_is_pc1     (id_src1_is_pc1     ),
    .id_src2_is_imm1    (id_src2_is_imm1    ),
    .id_late_alu1       (id_late_alu1       ),
    .id_late_br1        (id_late_br1        ),
    .id_late_st_data1   (id_late_st_data1   ),
    .id_rj_tag1         (id_rj_tag1         ),
    .id_rkd_tag1        (id_rkd_tag1        ),
    .mul_op1            (mul_op1            ),
    .res_from_mem1      (res_from_mem1      ),
    .gr_we1             (gr_we1             ),
    .dest1              (dest1              ),
    .rkd_value1         (rkd_value1         ),
    .is_mul1            (is_mul1            ),
    .alu_src1_1         (alu_src1_1         ),
    .alu_src2_1         (alu_src2_1         ),
    .mul_src1_1         (mul_src1_1         ),
    .mul_src2_1         (mul_src2_1         ),
    .mem_we_loc1        (mem_we_loc1        ),
    .mem_signed1        (mem_signed1        ),
    .mem_re_loc1        (mem_re_loc1        )
);

ex_stage u_ex_stage (
    .data_tlb_miss0      (data_tlb_miss0      ),
    .data_page_invalid0  (data_page_invalid0  ),
    .data_page_priv0     (data_page_priv0     ),
    .data_page_clean0    (data_page_clean0    ),
    .data_uncached0      (data_uncached0_loc  ),
    .data_tlb_miss1      (data_tlb_miss1      ),
    .data_page_invalid1  (data_page_invalid1  ),
    .data_page_priv1     (data_page_priv1     ),
    .data_page_clean1    (data_page_clean1    ),
    .data_uncached1      (data_uncached1_loc  ),
    .dbg_fifo_empty      (dbg_fifo_empty      ),
    .ex_mem_valid0       (ex_mem_valid0       ),
    .mem_wb_valid0       (mem_wb_valid0       ),
    .mem_final_result0   (final_result0       ),
    .mem_final_result1   (final_result1       ),
    .mem_br_mispred      (mem_br_mispred      ),
    .clk                 (clk                 ),
    .reset               (reset               ),
    .data_sram_addr_ok   (data_sram_addr_ok   ),
    .pipeline_flush      (pipeline_flush      ),
    .mem_redirect_pending(mem_redirect_pending),
    .mem_allowin         (mem_allowin         ),
    .tlbsrch_csr_busy    (tlbsrch_csr_busy    ),
    .id_to_ex_valid0     (id_to_ex_valid0     ),
    .pc_reg0             (pc_reg0             ),
    .id_br_type0         (id_br_type0         ),
    .id_br_uncond0       (id_br_uncond0       ),
    .id_br_btype0        (id_br_btype0        ),
    .id_br_is_jirl0      (id_br_is_jirl0      ),
    .id_br_base0         (id_br_base0         ),
    .id_br_offs0         (id_br_offs0         ),
    .id_pred_taken0      (id_pred_taken0      ),
    .id_pred_target0     (id_pred_target0     ),
    .id_pred_meta0       (id_pred_meta0       ),
    .alu_op0             (alu_op0             ),
    .id_src1_is_pc0      (id_src1_is_pc0      ),
    .id_src2_is_imm0     (id_src2_is_imm0     ),
    .id_late_alu0        (id_late_alu0        ),
    .id_late_br0         (id_late_br0         ),
    .id_late_st_data0    (id_late_st_data0    ),
    .id_rj_tag0          (id_rj_tag0          ),
    .id_rkd_tag0         (id_rkd_tag0         ),
    .mul_op0             (mul_op0             ),
    .div_op0             (div_op0             ),
    .res_from_mem0       (res_from_mem0       ),
    .gr_we0              (gr_we0              ),
    .dest0               (dest0               ),
    .rkd_value0          (rkd_value0          ),
    .is_mul0             (is_mul0             ),
    .is_div0             (is_div0             ),
    .inst_syscall0       (inst_syscall0       ),
    .inst_ertn0          (inst_ertn0          ),
    .inst_csr0           (inst_csr0           ),
    .id_csr_num0         (id_csr_num0         ),
    .id_csr_we0          (id_csr_we0          ),
    .id_csr_wmask0       (id_csr_wmask0       ),
    .id_csr_wvalue0      (id_csr_wvalue0      ),
    .inst_rdcntvh_w0     (inst_rdcntvh_w0     ),
    .inst_rdcntid0       (inst_rdcntid0       ),
    .inst_counter0       (inst_counter0       ),
    .id_exception0       (id_exception0       ),
    .id_ecode0           (id_ecode0           ),
    .alu_src1_0          (alu_src1_0          ),
    .alu_src2_0          (alu_src2_0          ),
    .mul_src1_0          (mul_src1_0          ),
    .mul_src2_0          (mul_src2_0          ),
    .div_src1_0          (div_src1_0          ),
    .div_src2_0          (div_src2_0          ),
    .mem_we_loc0         (mem_we_loc0         ),
    .mem_signed0         (mem_signed0         ),
    .mem_re_loc0         (mem_re_loc0         ),
    .id_refetch0         (id_refetch0         ),
    .inst_tlbwr0         (inst_tlbwr0         ),
    .inst_invtlb0        (inst_invtlb0        ),
    .id_invtlb_op0       (id_invtlb_op0       ),
    .inst_tlbsrch0       (inst_tlbsrch0       ),
    .inst_tlbfill0       (inst_tlbfill0       ),
    .inst_tlbrd0         (inst_tlbrd0         ),
    .id_to_ex_valid1     (id_to_ex_valid1     ),
    .pc_reg1             (pc_reg1             ),
    .id_br_type1         (id_br_type1         ),
    .id_br_uncond1       (id_br_uncond1       ),
    .id_br_btype1        (id_br_btype1        ),
    .id_br_is_jirl1      (id_br_is_jirl1      ),
    .id_br_base1         (id_br_base1         ),
    .id_br_offs1         (id_br_offs1         ),
    .id_pred_taken1      (id_pred_taken1      ),
    .id_pred_target1     (id_pred_target1     ),
    .id_pred_meta1       (id_pred_meta1       ),
    .alu_op1             (alu_op1             ),
    .id_src1_is_pc1      (id_src1_is_pc1      ),
    .id_src2_is_imm1     (id_src2_is_imm1     ),
    .id_late_alu1        (id_late_alu1        ),
    .id_late_br1         (id_late_br1         ),
    .id_late_st_data1    (id_late_st_data1    ),
    .id_rj_tag1          (id_rj_tag1          ),
    .id_rkd_tag1         (id_rkd_tag1         ),
    .mul_op1             (mul_op1             ),
    .res_from_mem1       (res_from_mem1       ),
    .gr_we1              (gr_we1              ),
    .dest1               (dest1               ),
    .rkd_value1          (rkd_value1          ),
    .is_mul1             (is_mul1             ),
    .alu_src1_1          (alu_src1_1          ),
    .alu_src2_1          (alu_src2_1          ),
    .mul_src1_1          (mul_src1_1          ),
    .mul_src2_1          (mul_src2_1          ),
    .mem_we_loc1         (mem_we_loc1         ),
    .mem_signed1         (mem_signed1         ),
    .mem_re_loc1         (mem_re_loc1         ),
    .data_sram_req       (data_sram_req       ),
    .data_sram_wr        (data_sram_wr        ),
    .data_sram_size      (data_sram_size      ),
    .data_sram_wstrb     (data_sram_wstrb     ),
    .data_vaddr0         (data_vaddr0         ),
    .data_vaddr1         (data_vaddr1         ),
    .data_p0_from_s1     (data_p0_from_s1     ),
    .data_sram_wdata     (data_sram_wdata     ),
    .data_sram_req1      (data_sram_req1      ),
    .data_sram_wr1       (data_sram_wr1       ),
    .data_sram_size1     (data_sram_size1     ),
    .data_sram_wstrb1    (data_sram_wstrb1    ),
    .data_sram_wdata1    (data_sram_wdata1    ),
    .data_addr_fire      (data_addr_fire      ),
    .data_dual_fire      (data_dual_fire      ),
    .ex_allowin          (ex_allowin          ),
    .ex_to_mem_valid0    (ex_to_mem_valid0    ),
    .ex_to_mem_valid1    (ex_to_mem_valid1    ),
    .ex_exception0       (ex_exception0       ),
    .ex_ecode0           (ex_ecode0           ),
    .alu_result0         (alu_result0         ),
    .op_result0          (op_result0          ),
    .ex_forward_result0  (ex_forward_result0  ),
    .ex_exception1       (ex_exception1       ),
    .ex_ecode1           (ex_ecode1           ),
    .alu_result1         (alu_result1         ),
    .op_result1          (op_result1          ),
    .ex_forward_result1  (ex_forward_result1  ),
    .id_ex_has_late_br   (id_ex_has_late_br   ),
    .id_ex_late_alu0     (id_ex_late_alu0     ),
    .id_ex_late_br0      (id_ex_late_br0      ),
    .id_ex_alu_op0       (id_ex_alu_op0       ),
    .ex_e2_alu_src1_0    (ex_e2_alu_src1_0    ),
    .ex_e2_alu_src2_0    (ex_e2_alu_src2_0    ),
    .ex_e2_br_src1_0     (ex_e2_br_src1_0     ),
    .ex_e2_br_rkd0       (ex_e2_br_rkd0       ),
    .ex_e2_br_base0      (ex_e2_br_base0      ),
    .id_ex_br_type0      (id_ex_br_type0      ),
    .id_ex_br_uncond0    (id_ex_br_uncond0    ),
    .id_ex_br_btype0     (id_ex_br_btype0     ),
    .id_ex_br_offs0      (id_ex_br_offs0      ),
    .id_ex_pred_taken0   (id_ex_pred_taken0   ),
    .id_ex_pred_target0  (id_ex_pred_target0  ),
    .id_ex_pred_meta0    (id_ex_pred_meta0    ),
    .id_ex_late_alu1     (id_ex_late_alu1     ),
    .id_ex_late_br1      (id_ex_late_br1      ),
    .id_ex_alu_op1       (id_ex_alu_op1       ),
    .ex_e2_alu_src1_1    (ex_e2_alu_src1_1    ),
    .ex_e2_alu_src2_1    (ex_e2_alu_src2_1    ),
    .ex_e2_br_src1_1     (ex_e2_br_src1_1     ),
    .ex_e2_br_rkd1       (ex_e2_br_rkd1       ),
    .ex_e2_br_base1      (ex_e2_br_base1      ),
    .id_ex_br_type1      (id_ex_br_type1      ),
    .id_ex_br_uncond1    (id_ex_br_uncond1    ),
    .id_ex_br_btype1     (id_ex_br_btype1     ),
    .id_ex_br_offs1      (id_ex_br_offs1      ),
    .id_ex_pred_taken1   (id_ex_pred_taken1   ),
    .id_ex_pred_target1  (id_ex_pred_target1  ),
    .id_ex_pred_meta1    (id_ex_pred_meta1    ),
    .ex_late_st_data     (ex_late_st_data     ),
    .ex_st_wdata_e2      (ex_st_wdata_e2      ),
    .id_ex_res_from_mem0 (id_ex_res_from_mem0 ),
    .id_ex_gr_we0        (id_ex_gr_we0        ),
    .id_ex_dest0         (id_ex_dest0         ),
    .id_ex_pc0           (id_ex_pc0           ),
    .id_ex_valid0        (id_ex_valid0        ),
    .id_ex_is_csr0       (id_ex_is_csr0       ),
    .id_ex_csr_we0       (id_ex_csr_we0       ),
    .id_ex_csr_num0      (id_ex_csr_num0      ),
    .id_ex_csr_wmask0    (id_ex_csr_wmask0    ),
    .id_ex_csr_wvalue0   (id_ex_csr_wvalue0   ),
    .id_ex_syscall0      (id_ex_syscall0      ),
    .id_ex_ertn0         (id_ex_ertn0         ),
    .id_ex_exception0    (id_ex_exception0    ),
    .id_ex_ecode0        (id_ex_ecode0        ),
    .id_ex_mem_signed0   (id_ex_mem_signed0   ),
    .id_ex_mem_re_loc0   (id_ex_mem_re_loc0   ),
    .id_ex_refetch0      (id_ex_refetch0      ),
    .id_ex_tlbwr0        (id_ex_tlbwr0        ),
    .tlb_fill_index      (tlb_fill_index      ),
    .ex_invtlb_valid     (ex_invtlb_valid     ),
    .ex_invtlb_op        (ex_invtlb_op        ),
    .ex_invtlb_asid      (ex_invtlb_asid      ),
    .ex_invtlb_vppn      (ex_invtlb_vppn      ),
    .id_ex_tlbsrch0      (id_ex_tlbsrch0      ),
    .id_ex_invtlb0       (id_ex_invtlb0       ),
    .id_ex_tlbfill0      (id_ex_tlbfill0      ),
    .id_ex_tlbrd0        (id_ex_tlbrd0        ),
    .id_ex_res_from_mem1 (id_ex_res_from_mem1 ),
    .id_ex_gr_we1        (id_ex_gr_we1        ),
    .id_ex_dest1         (id_ex_dest1         ),
    .id_ex_pc1           (id_ex_pc1           ),
    .id_ex_valid1        (id_ex_valid1        ),
    .id_ex_mem_signed1   (id_ex_mem_signed1   ),
    .id_ex_mem_re_loc1   (id_ex_mem_re_loc1   ),
    .ex_br_mispred       (ex_br_mispred       ),
    .ex_br_redirect_pc   (ex_br_redirect_pc   ),
    .bpu_upd_valid       (ex_bpu_upd_valid    ),
    .bpu_upd_pc          (ex_bpu_upd_pc       ),
    .bpu_upd_is_br       (ex_bpu_upd_is_br    ),
    .bpu_upd_is_cond     (ex_bpu_upd_is_cond  ),
    .bpu_upd_btype       (ex_bpu_upd_btype    ),
    .bpu_upd_taken       (ex_bpu_upd_taken    ),
    .bpu_upd_target      (ex_bpu_upd_target   ),
    .bpu_upd_pred_taken  (ex_bpu_upd_pred_taken),
    .bpu_upd_meta        (ex_bpu_upd_meta     )
);

mem_stage u_mem_stage (
    .clk                  (clk                  ),
    .reset                (reset                ),
    .data_sram_data_ok    (data_sram_data_ok    ),
    .data_sram_rdata      (data_sram_rdata      ),
    .data_sram_rdata1     (data_sram_rdata1     ),
    .pipeline_flush       (pipeline_flush       ),
    .data_addr_fire       (data_addr_fire       ),
    .data_dual_fire       (data_dual_fire       ),
    .wb_allowin           (wb_allowin           ),
    .ex_to_mem_valid0     (ex_to_mem_valid0     ),
    .ex_exception0        (ex_exception0        ),
    .ex_ecode0            (ex_ecode0            ),
    .alu_result0          (alu_result0          ),
    .op_result0           (op_result0           ),
    .id_ex_res_from_mem0  (id_ex_res_from_mem0  ),
    .id_ex_gr_we0         (id_ex_gr_we0         ),
    .id_ex_dest0          (id_ex_dest0          ),
    .id_ex_pc0            (id_ex_pc0            ),
    .id_ex_is_csr0        (id_ex_is_csr0        ),
    .id_ex_csr_we0        (id_ex_csr_we0        ),
    .id_ex_csr_num0       (id_ex_csr_num0       ),
    .id_ex_csr_wmask0     (id_ex_csr_wmask0     ),
    .id_ex_csr_wvalue0    (id_ex_csr_wvalue0    ),
    .id_ex_syscall0       (id_ex_syscall0       ),
    .id_ex_ertn0          (id_ex_ertn0          ),
    .id_ex_refetch0       (id_ex_refetch0       ),
    .id_ex_tlbwr0         (id_ex_tlbwr0         ),
    .id_ex_tlbsrch0       (id_ex_tlbsrch0       ),
    .tlbsrch_found        (tlbsrch_found        ),
    .tlbsrch_index        (tlbsrch_index        ),
    .id_ex_tlbfill0       (id_ex_tlbfill0       ),
    .id_ex_tlbrd0         (id_ex_tlbrd0         ),
    .id_ex_exception0     (id_ex_exception0     ),
    .id_ex_ecode0         (id_ex_ecode0         ),
    .id_ex_mem_signed0    (id_ex_mem_signed0    ),
    .id_ex_mem_re_loc0    (id_ex_mem_re_loc0    ),
    .id_ex_late_alu0      (id_ex_late_alu0      ),
    .id_ex_late_br0       (id_ex_late_br0       ),
    .id_ex_alu_op0        (id_ex_alu_op0        ),
    .ex_e2_alu_src1_0     (ex_e2_alu_src1_0     ),
    .ex_e2_alu_src2_0     (ex_e2_alu_src2_0     ),
    .ex_e2_br_src1_0      (ex_e2_br_src1_0      ),
    .ex_e2_br_rkd0        (ex_e2_br_rkd0        ),
    .ex_e2_br_base0       (ex_e2_br_base0       ),
    .id_ex_br_type0       (id_ex_br_type0       ),
    .id_ex_br_uncond0     (id_ex_br_uncond0     ),
    .id_ex_br_btype0      (id_ex_br_btype0      ),
    .id_ex_br_offs0       (id_ex_br_offs0       ),
    .id_ex_pred_taken0    (id_ex_pred_taken0    ),
    .id_ex_pred_target0   (id_ex_pred_target0   ),
    .id_ex_pred_meta0     (id_ex_pred_meta0     ),
    .ex_to_mem_valid1     (ex_to_mem_valid1     ),
    .ex_exception1        (ex_exception1        ),
    .ex_ecode1            (ex_ecode1            ),
    .alu_result1          (alu_result1          ),
    .op_result1           (op_result1           ),
    .id_ex_res_from_mem1  (id_ex_res_from_mem1  ),
    .id_ex_gr_we1         (id_ex_gr_we1         ),
    .id_ex_dest1          (id_ex_dest1          ),
    .id_ex_pc1            (id_ex_pc1            ),
    .id_ex_mem_signed1    (id_ex_mem_signed1    ),
    .id_ex_mem_re_loc1    (id_ex_mem_re_loc1    ),
    .id_ex_late_alu1      (id_ex_late_alu1      ),
    .id_ex_late_br1       (id_ex_late_br1       ),
    .id_ex_alu_op1        (id_ex_alu_op1        ),
    .ex_e2_alu_src1_1     (ex_e2_alu_src1_1     ),
    .ex_e2_alu_src2_1     (ex_e2_alu_src2_1     ),
    .ex_e2_br_src1_1      (ex_e2_br_src1_1      ),
    .ex_e2_br_rkd1        (ex_e2_br_rkd1        ),
    .ex_e2_br_base1       (ex_e2_br_base1       ),
    .id_ex_br_type1       (id_ex_br_type1       ),
    .id_ex_br_uncond1     (id_ex_br_uncond1     ),
    .id_ex_br_btype1      (id_ex_br_btype1      ),
    .id_ex_br_offs1       (id_ex_br_offs1       ),
    .id_ex_pred_taken1    (id_ex_pred_taken1    ),
    .id_ex_pred_target1   (id_ex_pred_target1   ),
    .id_ex_pred_meta1     (id_ex_pred_meta1     ),
    .ex_late_st_data      (ex_late_st_data      ),
    .ex_st_wdata_e2       (ex_st_wdata_e2       ),
    .data_sram_wdata_e2_en(data_sram_wdata_e2_en),
    .data_sram_wdata_e2   (data_sram_wdata_e2   ),
    .ex_mem_has_late_br   (ex_mem_has_late_br   ),
    .mem_br_mispred       (mem_br_mispred       ),
    .mem_br_redirect_pc   (mem_br_redirect_pc   ),
    .mem_bpu_upd_valid    (mem_bpu_upd_valid    ),
    .mem_bpu_upd_pc       (mem_bpu_upd_pc       ),
    .mem_bpu_upd_is_br    (mem_bpu_upd_is_br    ),
    .mem_bpu_upd_is_cond  (mem_bpu_upd_is_cond  ),
    .mem_bpu_upd_btype    (mem_bpu_upd_btype    ),
    .mem_bpu_upd_taken    (mem_bpu_upd_taken    ),
    .mem_bpu_upd_target   (mem_bpu_upd_target   ),
    .mem_bpu_upd_pred_taken(mem_bpu_upd_pred_taken),
    .mem_bpu_upd_meta     (mem_bpu_upd_meta     ),
    .mem_redirect_pending (mem_redirect_pending ),
    .mem_allowin          (mem_allowin          ),
    .mem_ready_go         (mem_ready_go         ),
    .mem_to_wb_valid0     (mem_to_wb_valid0     ),
    .mem_to_wb_valid1     (mem_to_wb_valid1     ),
    .final_result0        (final_result0        ),
    .final_result1        (final_result1        ),
    .ex_mem_res_from_mem0 (ex_mem_res_from_mem0 ),
    .ex_mem_op_result0    (ex_mem_op_result0    ),
    .ex_mem_gr_we0        (ex_mem_gr_we0        ),
    .ex_mem_dest0         (ex_mem_dest0         ),
    .ex_mem_pc0           (ex_mem_pc0           ),
    .ex_mem_valid0        (ex_mem_valid0        ),
    .ex_mem_is_csr0       (ex_mem_is_csr0       ),
    .ex_mem_csr_we0       (ex_mem_csr_we0       ),
    .ex_mem_csr_num0      (ex_mem_csr_num0      ),
    .ex_mem_csr_wmask0    (ex_mem_csr_wmask0    ),
    .ex_mem_csr_wvalue0   (ex_mem_csr_wvalue0   ),
    .ex_mem_syscall0      (ex_mem_syscall0      ),
    .ex_mem_ertn0         (ex_mem_ertn0         ),
    .ex_mem_refetch0      (ex_mem_refetch0      ),
    .ex_mem_tlbwr0        (ex_mem_tlbwr0        ),
    .ex_mem_tlbsrch0      (ex_mem_tlbsrch0      ),
    .ex_mem_tlbsrch_found0(ex_mem_tlbsrch_found0),
    .ex_mem_tlbsrch_index0(ex_mem_tlbsrch_index0),
    .ex_mem_tlbfill0      (ex_mem_tlbfill0      ),
    .ex_mem_tlbrd0        (ex_mem_tlbrd0        ),
    .ex_mem_exception0    (ex_mem_exception0    ),
    .ex_mem_ecode0        (ex_mem_ecode0        ),
    .ex_mem_vaddr0        (ex_mem_vaddr0        ),
    .ex_mem_res_from_mem1 (ex_mem_res_from_mem1 ),
    .ex_mem_op_result1    (ex_mem_op_result1    ),
    .ex_mem_gr_we1        (ex_mem_gr_we1        ),
    .ex_mem_dest1         (ex_mem_dest1         ),
    .ex_mem_pc1           (ex_mem_pc1           ),
    .ex_mem_valid1        (ex_mem_valid1        ),
    .ex_mem_exception1    (ex_mem_exception1    ),
    .ex_mem_ecode1        (ex_mem_ecode1        ),
    .ex_mem_vaddr1        (ex_mem_vaddr1        )
);

wb_stage u_wb_stage (
    .clk                  (clk                  ),
    .reset                (reset                ),
    .mem_to_wb_valid0     (mem_to_wb_valid0     ),
    .final_result0        (final_result0        ),
    .ex_mem_gr_we0        (ex_mem_gr_we0        ),
    .ex_mem_dest0         (ex_mem_dest0         ),
    .ex_mem_pc0           (ex_mem_pc0           ),
    .ex_mem_is_csr0       (ex_mem_is_csr0       ),
    .ex_mem_csr_we0       (ex_mem_csr_we0       ),
    .ex_mem_csr_num0      (ex_mem_csr_num0      ),
    .ex_mem_csr_wmask0    (ex_mem_csr_wmask0    ),
    .ex_mem_csr_wvalue0   (ex_mem_csr_wvalue0   ),
    .ex_mem_syscall0      (ex_mem_syscall0      ),
    .ex_mem_ertn0         (ex_mem_ertn0         ),
    .ex_mem_refetch0      (ex_mem_refetch0      ),
    .ex_mem_tlbwr0        (ex_mem_tlbwr0        ),
    .ex_mem_tlbsrch0      (ex_mem_tlbsrch0      ),
    .ex_mem_tlbsrch_found0(ex_mem_tlbsrch_found0),
    .ex_mem_tlbsrch_index0(ex_mem_tlbsrch_index0),
    .ex_mem_tlbfill0      (ex_mem_tlbfill0      ),
    .ex_mem_tlbrd0        (ex_mem_tlbrd0        ),
    .ex_mem_exception0    (ex_mem_exception0    ),
    .ex_mem_ecode0        (ex_mem_ecode0        ),
    .ex_mem_vaddr0        (ex_mem_vaddr0        ),
    .mem_to_wb_valid1     (mem_to_wb_valid1     ),
    .final_result1        (final_result1        ),
    .ex_mem_gr_we1        (ex_mem_gr_we1        ),
    .ex_mem_dest1         (ex_mem_dest1         ),
    .ex_mem_pc1           (ex_mem_pc1           ),
    .ex_mem_exception1    (ex_mem_exception1    ),
    .ex_mem_ecode1        (ex_mem_ecode1        ),
    .ex_mem_vaddr1        (ex_mem_vaddr1        ),
    .debug_wb_pc          (debug_wb_pc          ),
    .debug_wb_rf_we       (debug_wb_rf_we       ),
    .debug_wb_rf_wnum     (debug_wb_rf_wnum     ),
    .debug_wb_rf_wdata    (debug_wb_rf_wdata    ),
    .dbg_fifo_empty       (dbg_fifo_empty       ),
    .wb_result0           (wb_result0           ),
    .wb_result1           (wb_result1           ),
    .pipeline_flush       (pipeline_flush       ),
    .redirect_pc          (redirect_pc          ),
    .csr_rvalue           (csr_rvalue           ),
    .ex_entry             (ex_entry             ),
    .ertn_entry           (ertn_entry           ),
    .tlb_we               (tlb_we               ),
    .tlb_fill_we          (tlb_fill_we          ),
    .tlbsrch_we           (tlbsrch_we           ),
    .mem_wb_tlbsrch_found0(mem_wb_tlbsrch_found0),
    .mem_wb_tlbsrch_index0(mem_wb_tlbsrch_index0),
    .tlbrd_we             (tlbrd_we             ),
    .wb_csr_we            (wb_csr_we            ),
    .wb_ex                (wb_ex                ),
    .ertn_flush           (ertn_flush           ),
    .wb_ecode             (wb_ecode             ),
    .wb_pc                (wb_pc                ),
    .wb_vaddr             (wb_vaddr             ),
    .mem_wb_csr_wmask0    (mem_wb_csr_wmask0    ),
    .mem_wb_csr_wvalue0   (mem_wb_csr_wvalue0   ),
    .wb_allowin           (wb_allowin           ),
    .rf_we0               (rf_we0               ),
    .rf_waddr0            (rf_waddr0            ),
    .rf_wdata0            (rf_wdata0            ),
    .rf_we1               (rf_we1               ),
    .rf_waddr1            (rf_waddr1            ),
    .rf_wdata1            (rf_wdata1            ),
    .mem_wb_dest0         (mem_wb_dest0         ),
    .mem_wb_gr_we0        (mem_wb_gr_we0        ),
    .mem_wb_valid0        (mem_wb_valid0        ),
    .mem_wb_csr_we0       (mem_wb_csr_we0       ),
    .mem_wb_csr_num0      (mem_wb_csr_num0      ),
    .mem_wb_dest1         (mem_wb_dest1         ),
    .mem_wb_gr_we1        (mem_wb_gr_we1        ),
    .mem_wb_valid1        (mem_wb_valid1        )
);

// TLBSRCH CSR hazard detection (Slot 0 only)
wire mem_writes_search_csr = ex_mem_csr_we0 && ((ex_mem_csr_num0 == 14'h0011) || (ex_mem_csr_num0 == 14'h0018));
wire wb_writes_search_csr  = wb_csr_we      && ((mem_wb_csr_num0 == 14'h0011) || (mem_wb_csr_num0 == 14'h0018));
assign tlbsrch_csr_busy = (ex_mem_valid0 && !ex_mem_refetch0 && !ex_mem_exception0 &&
                           (mem_writes_search_csr || ex_mem_tlbrd0)) ||
                          wb_writes_search_csr || tlbrd_we;

csr u_csr (
    .tlbsrch_we   (tlbsrch_we           ),
    .tlbsrch_found(mem_wb_tlbsrch_found0),
    .tlbsrch_index(mem_wb_tlbsrch_index0),
    .clk          (clk                  ),
    .reset        (reset                ),
    .csr_num      (mem_wb_csr_num0      ),
    .csr_wmask    (mem_wb_csr_wmask0    ),
    .csr_wvalue   (mem_wb_csr_wvalue0   ),
    .csr_rvalue   (csr_rvalue           ),
    .csr_we       (wb_csr_we            ),
    .tlbrd_we     (tlbrd_we             ),
    .tlbrd_e      (tlbrd_e              ),
    .tlbrd_ps     (tlbrd_ps             ),
    .tlbrd_asid   (tlbrd_asid           ),
    .tlbrd_vppn   (tlbrd_vppn           ),
    .tlbrd_elo0   (tlbrd_elo0           ),
    .tlbrd_elo1   (tlbrd_elo1           ),
    .wb_ecode     (wb_ecode             ),
    .wb_esubcode  (9'b0                 ),
    .wb_pc        (wb_pc                ),
    .wb_vaddr     (wb_vaddr             ),
    .hw_int       (8'b0                 ),
    .has_int      (has_int              ),
    .current_plv  (current_plv          ),
    .crmd_datf    (crmd_datf            ),
    .crmd_datm    (crmd_datm            ),
    .crmd_da      (crmd_da              ),
    .crmd_pg      (crmd_pg              ),
    .dmw0         (dmw0                 ),
    .dmw1         (dmw1                 ),
    .tlb_index    (tlb_index            ),
    .tlb_entry_e  (tlb_entry_e          ),
    .tlb_ps       (tlb_ps               ),
    .tlb_vppn     (tlb_vppn             ),
    .tlb_asid     (tlb_asid             ),
    .tlb_elo0     (tlb_elo0             ),
    .tlb_elo1     (tlb_elo1             ),
    .wb_ex        (wb_ex                ),
    .ex_entry     (ex_entry             ),
    .ertn_entry   (ertn_entry           ),
    .ertn_flush   (ertn_flush           )
);

assign tlbrd_elo0 = {4'b0, tlbrd_ppn0, 1'b0, tlbrd_g, tlbrd_mat0, tlbrd_plv0, tlbrd_d0, tlbrd_v0};
assign tlbrd_elo1 = {4'b0, tlbrd_ppn1, 1'b0, tlbrd_g, tlbrd_mat1, tlbrd_plv1, tlbrd_d1, tlbrd_v1};

wire [18:0] s1_vppn    = id_ex_invtlb0 ? ex_invtlb_vppn :
                         id_ex_tlbsrch0 ? tlb_vppn : data_vaddr0[31:13];
wire        s1_va_bit12 = (id_ex_invtlb0 || id_ex_tlbsrch0) ? 1'b0 : data_vaddr0[12];
wire [9:0]  s1_asid    = id_ex_invtlb0 ? ex_invtlb_asid : tlb_asid;
assign tlb_write_index = tlb_fill_we ? tlb_fill_index : tlb_index;

tlb u_tlb (
    .clk          (clk               ),
    .s0_vppn      (fetch_vaddr[31:13]),
    .s0_va_bit12  (fetch_vaddr[12]   ),
    .s0_asid      (tlb_asid          ),
    .s0_mat       (s0_mat            ),
    .s1_mat       (s1_mat            ),
    .s0_found     (s0_found          ),
    .s0_ppn       (s0_ppn            ),
    .s0_ps        (s0_ps             ),
    .s0_v         (s0_v              ),
    .s0_plv       (s0_plv            ),
    .s1_vppn      (s1_vppn           ),
    .s1_va_bit12  (s1_va_bit12       ),
    .s1_asid      (s1_asid           ),
    .s1_found     (tlbsrch_found     ),
    .s1_index     (tlbsrch_index     ),
    .s1_v         (s1_v              ),
    .s1_plv       (s1_plv            ),
    .s1_d         (s1_d              ),
    .s1_ppn       (s1_ppn            ),
    .s1_ps        (s1_ps             ),
    .s2_vppn      (data_vaddr1[31:13]),
    .s2_va_bit12  (data_vaddr1[12]   ),
    .s2_asid      (tlb_asid          ),
    .s2_found     (s2_found          ),
    .s2_ppn       (s2_ppn            ),
    .s2_ps        (s2_ps             ),
    .s2_plv       (s2_plv            ),
    .s2_mat       (s2_mat            ),
    .s2_d         (s2_d              ),
    .s2_v         (s2_v              ),
    .invtlb_valid (ex_invtlb_valid   ),
    .invtlb_op    (ex_invtlb_op      ),
    .we           (tlb_we            ),
    .w_index      (tlb_write_index   ),
    .w_e          (tlb_entry_e       ),
    .w_vppn       (tlb_vppn          ),
    .w_ps         (tlb_ps            ),
    .w_asid       (tlb_asid          ),
    .w_g          (tlb_elo0[6] & tlb_elo1[6]),
    .w_ppn0       (tlb_elo0[27:8]    ),
    .w_plv0       (tlb_elo0[3:2]     ),
    .w_mat0       (tlb_elo0[5:4]     ),
    .w_d0         (tlb_elo0[1]       ),
    .w_v0         (tlb_elo0[0]       ),
    .w_ppn1       (tlb_elo1[27:8]    ),
    .w_plv1       (tlb_elo1[3:2]     ),
    .w_mat1       (tlb_elo1[5:4]     ),
    .w_d1         (tlb_elo1[1]       ),
    .w_v1         (tlb_elo1[0]       ),
    .r_index      (tlb_index         ),
    .r_e          (tlbrd_e           ),
    .r_ps         (tlbrd_ps          ),
    .r_asid       (tlbrd_asid        ),
    .r_vppn       (tlbrd_vppn        ),
    .r_g          (tlbrd_g           ),
    .r_ppn0       (tlbrd_ppn0        ),
    .r_mat0       (tlbrd_mat0        ),
    .r_plv0       (tlbrd_plv0        ),
    .r_d0         (tlbrd_d0          ),
    .r_v0         (tlbrd_v0          ),
    .r_ppn1       (tlbrd_ppn1        ),
    .r_mat1       (tlbrd_mat1        ),
    .r_plv1       (tlbrd_plv1        ),
    .r_d1         (tlbrd_d1          ),
    .r_v1         (tlbrd_v1          )
);

endmodule
