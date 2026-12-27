// Pipeline interconnect. Each receiving stage owns its input registers.
module mycpu_core(
    input  wire        clk,
    input  wire        resetn,
    output wire        inst_uncached,
    output wire        data_uncached,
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
wire        pred_taken;
wire [31:0] pred_target;
wire [12:0] pred_meta;
wire        bpu_pred_fire;
wire        if_to_id_pred_taken;
wire [31:0] if_to_id_pred_target;
wire [12:0] if_to_id_pred_meta;
wire [5:0]  id_br_type;
wire        id_br_uncond;
wire [2:0]  id_br_btype;
wire [31:0] id_br_base;
wire [31:0] id_br_offs;
wire        id_pred_taken;
wire [31:0] id_pred_target;
wire [12:0] id_pred_meta;
wire        ex_br_mispred;
wire [31:0] ex_br_redirect_pc;
wire        bpu_upd_valid;
wire [31:0] bpu_upd_pc;
wire        bpu_upd_is_br;
wire        bpu_upd_is_cond;
wire [2:0]  bpu_upd_btype;
wire        bpu_upd_taken;
wire [31:0] bpu_upd_target;
wire        bpu_upd_pred_taken;
wire [12:0] bpu_upd_meta;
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
wire        id_refetch;
wire        inst_tlbwr;
wire        inst_invtlb;
wire [4:0]  id_invtlb_op;
wire        ex_invtlb_valid;
wire [4:0]  ex_invtlb_op;
wire [9:0]  ex_invtlb_asid;
wire [18:0] ex_invtlb_vppn;
wire        inst_tlbsrch;
wire        inst_tlbfill;
wire        inst_tlbrd;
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
wire [31:0] csr_rvalue;
wire [31:0] ex_entry;
wire [31:0] ertn_entry;
wire        wb_csr_we;
wire        wb_ex;
wire        tlb_we;
wire        tlb_fill_we;
wire [3:0]  tlb_fill_index;
wire [3:0]  tlb_write_index;
wire        tlbsrch_we;
wire        mem_wb_tlbsrch_found;
wire [3:0]  mem_wb_tlbsrch_index;
wire        tlbrd_we;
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
wire        ertn_flush;
wire [5:0]  wb_ecode;
wire [31:0] mem_wb_pc;
wire [31:0] mem_wb_vaddr;
wire [31:0] mem_wb_csr_wmask;
wire [31:0] mem_wb_csr_wvalue;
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
wire        id_ex_refetch;
wire        id_ex_tlbwr;
wire        id_ex_tlbsrch;
wire        id_ex_invtlb;
wire        id_ex_tlbfill;
wire        id_ex_tlbrd;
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
wire        ex_mem_refetch;
wire        ex_mem_tlbwr;
wire        ex_mem_tlbsrch;
wire        ex_mem_tlbsrch_found;
wire [3:0]  ex_mem_tlbsrch_index;
wire        ex_mem_tlbfill;
wire        ex_mem_tlbrd;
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
wire        if_to_id_tlbr;
wire        if_to_id_pif;
wire        if_to_id_ppi;
wire [31:0] if_to_id_pc;
wire [31:0] if_to_id_inst;
wire [31:0] fetch_vaddr;
wire [31:0] data_vaddr;
wire [1:0]  crmd_datf, crmd_datm, s0_mat, s1_mat;
wire        crmd_da;
wire        crmd_pg;
wire [1:0]  current_plv;
wire [31:0] dmw0;
wire [31:0] dmw1;
wire        s0_found;
wire        s0_v;
wire [1:0]  s0_plv;
wire        s1_v;
wire [1:0]  s1_plv;
wire        s1_d;
wire [19:0] s0_ppn;
wire [5:0]  s0_ps;
wire [19:0] s1_ppn;
wire [5:0]  s1_ps;
wire        dmw0_plv_ok;
wire        dmw1_plv_ok;
wire        fetch_dmw0_hit;
wire        fetch_dmw1_hit;
wire        data_dmw0_hit;
wire        data_dmw1_hit;
wire [31:0] fetch_dmw_paddr;
wire [31:0] data_dmw_paddr;
wire [31:0] fetch_tlb_paddr;
wire [31:0] data_tlb_paddr;
wire [18:0] s1_vppn;
wire        s1_va_bit12;
wire [9:0]  s1_asid;
wire        direct_addr_mode;
wire        mapped_addr_mode;
wire        fetch_tlb_miss;
wire        data_tlb_miss;
wire        fetch_uses_tlb;
wire        data_uses_tlb;
wire        fetch_page_invalid;
wire        fetch_page_priv;
wire        fetch_dmw_hit;
wire        data_dmw_hit;

assign direct_addr_mode = crmd_da && !crmd_pg;
assign mapped_addr_mode = !crmd_da && crmd_pg;
assign fetch_dmw_hit = fetch_dmw0_hit || fetch_dmw1_hit;
assign data_dmw_hit = data_dmw0_hit || data_dmw1_hit;
//是否使用tlb
assign fetch_uses_tlb = mapped_addr_mode && !fetch_dmw_hit;
assign data_uses_tlb = mapped_addr_mode && !data_dmw_hit;
//是否有tlb miss
assign fetch_tlb_miss = fetch_uses_tlb && !s0_found;
assign data_tlb_miss = data_uses_tlb && !tlbsrch_found;
//对应页是否存在
assign fetch_page_invalid = fetch_uses_tlb && s0_found && !s0_v;
//权限是否正确
assign fetch_page_priv = fetch_uses_tlb && s0_found && s0_v && (current_plv > s0_plv);


wire data_page_invalid = data_uses_tlb && tlbsrch_found && !s1_v;
wire data_page_priv    = data_uses_tlb && tlbsrch_found && s1_v &&
                         (current_plv > s1_plv);
wire data_page_clean   = data_uses_tlb && tlbsrch_found && s1_v &&
                         (current_plv <= s1_plv) && !s1_d;


// Select attributes from the same translation that supplied the physical tag.
wire [1:0] fetch_mat = direct_addr_mode ? crmd_datf :
                       fetch_dmw0_hit ? dmw0[5:4] :
                       fetch_dmw1_hit ? dmw1[5:4] : s0_mat;
wire [1:0] data_mat  = direct_addr_mode ? crmd_datm :
                       data_dmw0_hit ? dmw0[5:4] :
                       data_dmw1_hit ? dmw1[5:4] : s1_mat;
assign inst_uncached = fetch_mat != 2'b01;
assign data_uncached = data_mat != 2'b01;

assign inst_sram_addr = direct_addr_mode ? fetch_vaddr :
                        fetch_dmw_hit ? fetch_dmw_paddr: fetch_tlb_paddr;
assign data_sram_addr = direct_addr_mode ? data_vaddr :
                        data_dmw_hit ? data_dmw_paddr : data_tlb_paddr;

bpu u_bpu (
    .clk           (clk               ),
    .reset         (reset             ),
    .pred_pc       (fetch_vaddr       ),
    .pred_fire     (bpu_pred_fire     ),
    .pipeline_flush(pipeline_flush    ),
    .ex_br_mispred (ex_br_mispred     ),
    .pred_taken    (pred_taken        ),
    .pred_target   (pred_target       ),
    .pred_meta     (pred_meta         ),
    .upd_valid     (bpu_upd_valid     ),
    .upd_pc        (bpu_upd_pc        ),
    .upd_is_br     (bpu_upd_is_br     ),
    .upd_is_cond   (bpu_upd_is_cond   ),
    .upd_btype     (bpu_upd_btype     ),
    .upd_taken     (bpu_upd_taken     ),
    .upd_target    (bpu_upd_target    ),
    .upd_pred_taken(bpu_upd_pred_taken),
    .upd_meta      (bpu_upd_meta      )
);

if_stage u_if_stage (
    .fetch_tlb_miss(fetch_tlb_miss),
    .fetch_page_invalid(fetch_page_invalid),
    .fetch_page_priv(fetch_page_priv),
    .if_to_id_pif(if_to_id_pif),
    .if_to_id_ppi(if_to_id_ppi),
    .if_to_id_tlbr(if_to_id_tlbr),
    .clk(clk),
    .reset(reset),
    .inst_sram_addr_ok(inst_sram_addr_ok),
    .inst_sram_data_ok(inst_sram_data_ok),
    .inst_sram_rdata(inst_sram_rdata),
    .pred_taken(pred_taken),
    .pred_target(pred_target),
    .pred_meta(pred_meta),
    .ex_br_mispred(ex_br_mispred),
    .ex_br_redirect_pc(ex_br_redirect_pc),
    .pipeline_flush(pipeline_flush),
    .redirect_pc(redirect_pc),
    .id_allowin(id_allowin),
    .stall(stall),
    .inst_sram_req(inst_sram_req),
    .inst_sram_wr(inst_sram_wr),
    .inst_sram_size(inst_sram_size),
    .inst_sram_wstrb(inst_sram_wstrb),
    .fetch_vaddr(fetch_vaddr),
    .inst_sram_wdata(inst_sram_wdata),
    .fetch_redirect(fetch_redirect),
    .if_to_id_valid(if_to_id_valid),
    .if_to_id_adef(if_to_id_adef),
    .if_to_id_pc(if_to_id_pc),
    .if_to_id_inst(if_to_id_inst),
    .if_to_id_pred_taken(if_to_id_pred_taken),
    .if_to_id_pred_target(if_to_id_pred_target),
    .if_to_id_pred_meta(if_to_id_pred_meta),
    .bpu_pred_fire(bpu_pred_fire)
);

id_stage u_id_stage (
    .if_to_id_pif(if_to_id_pif),
    .if_to_id_ppi(if_to_id_ppi),
    .if_to_id_tlbr(if_to_id_tlbr),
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
    .if_to_id_pred_taken(if_to_id_pred_taken),
    .if_to_id_pred_target(if_to_id_pred_target),
    .if_to_id_pred_meta(if_to_id_pred_meta),
    .ex_br_mispred(ex_br_mispred),
    .id_br_type(id_br_type),
    .id_br_uncond(id_br_uncond),
    .id_br_btype(id_br_btype),
    .id_br_base(id_br_base),
    .id_br_offs(id_br_offs),
    .id_pred_taken(id_pred_taken),
    .id_pred_target(id_pred_target),
    .id_pred_meta(id_pred_meta),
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
    .mem_re_loc(mem_re_loc),
    .id_refetch(id_refetch),
    .inst_tlbwr(inst_tlbwr),
    .inst_invtlb(inst_invtlb),
    .id_invtlb_op(id_invtlb_op),
    .inst_tlbsrch(inst_tlbsrch),
    .inst_tlbfill(inst_tlbfill),
    .inst_tlbrd(inst_tlbrd)
);

ex_stage u_ex_stage (
    .data_tlb_miss(data_tlb_miss),
    .data_page_invalid(data_page_invalid),
    .data_page_priv(data_page_priv),
    .data_page_clean(data_page_clean),
    .ex_invtlb_valid(ex_invtlb_valid),
    .id_ex_invtlb(id_ex_invtlb),
    .ex_invtlb_op(ex_invtlb_op),
    .ex_invtlb_asid(ex_invtlb_asid),
    .ex_invtlb_vppn(ex_invtlb_vppn),
    .tlbsrch_csr_busy(tlbsrch_csr_busy),
    .tlb_fill_index(tlb_fill_index),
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
    .id_refetch(id_refetch),
    .inst_tlbwr(inst_tlbwr),
    .inst_invtlb(inst_invtlb),
    .id_invtlb_op(id_invtlb_op),
    .inst_tlbsrch(inst_tlbsrch),
    .inst_tlbfill(inst_tlbfill),
    .inst_tlbrd(inst_tlbrd),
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
    .id_br_type(id_br_type),
    .id_br_uncond(id_br_uncond),
    .id_br_btype(id_br_btype),
    .id_br_base(id_br_base),
    .id_br_offs(id_br_offs),
    .id_pred_taken(id_pred_taken),
    .id_pred_target(id_pred_target),
    .id_pred_meta(id_pred_meta),
    .mem_we_loc(mem_we_loc),
    .mem_signed(mem_signed),
    .mem_re_loc(mem_re_loc),
    .data_sram_req(data_sram_req),
    .data_sram_wr(data_sram_wr),
    .data_sram_size(data_sram_size),
    .data_sram_wstrb(data_sram_wstrb),
    .data_vaddr(data_vaddr),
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
    .id_ex_refetch(id_ex_refetch),
    .id_ex_tlbwr(id_ex_tlbwr),
    .id_ex_tlbsrch(id_ex_tlbsrch),
    .id_ex_tlbfill(id_ex_tlbfill),
    .id_ex_tlbrd(id_ex_tlbrd),
    .id_ex_exception(id_ex_exception),
    .id_ex_ecode(id_ex_ecode),
    .id_ex_mem_signed(id_ex_mem_signed),
    .id_ex_mem_re_loc(id_ex_mem_re_loc),
    .ex_br_mispred(ex_br_mispred),
    .ex_br_redirect_pc(ex_br_redirect_pc),
    .bpu_upd_valid(bpu_upd_valid),
    .bpu_upd_pc(bpu_upd_pc),
    .bpu_upd_is_br(bpu_upd_is_br),
    .bpu_upd_is_cond(bpu_upd_is_cond),
    .bpu_upd_btype(bpu_upd_btype),
    .bpu_upd_taken(bpu_upd_taken),
    .bpu_upd_target(bpu_upd_target),
    .bpu_upd_pred_taken(bpu_upd_pred_taken),
    .bpu_upd_meta(bpu_upd_meta)
);

mem_stage u_mem_stage (
    .tlbsrch_found(tlbsrch_found),
    .tlbsrch_index(tlbsrch_index),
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
    .id_ex_refetch(id_ex_refetch),
    .id_ex_tlbwr(id_ex_tlbwr),
    .id_ex_tlbsrch(id_ex_tlbsrch),
    .id_ex_tlbfill(id_ex_tlbfill),
    .id_ex_tlbrd(id_ex_tlbrd),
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
    .ex_mem_refetch(ex_mem_refetch),
    .ex_mem_tlbwr(ex_mem_tlbwr),
    .ex_mem_tlbsrch(ex_mem_tlbsrch),
    .ex_mem_tlbsrch_found(ex_mem_tlbsrch_found),
    .ex_mem_tlbsrch_index(ex_mem_tlbsrch_index),
    .ex_mem_tlbfill(ex_mem_tlbfill),
    .ex_mem_tlbrd(ex_mem_tlbrd),
    .ex_mem_exception(ex_mem_exception),
    .ex_mem_ecode(ex_mem_ecode),
    .ex_mem_vaddr(ex_mem_vaddr)
);

wb_stage u_wb_stage (
    .ex_mem_tlbsrch(ex_mem_tlbsrch),
    .ex_mem_tlbsrch_found(ex_mem_tlbsrch_found),
    .ex_mem_tlbsrch_index(ex_mem_tlbsrch_index),
    .tlbsrch_we(tlbsrch_we),
    .mem_wb_tlbsrch_found(mem_wb_tlbsrch_found),
    .mem_wb_tlbsrch_index(mem_wb_tlbsrch_index),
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
    .ex_mem_refetch(ex_mem_refetch),
    .ex_mem_tlbwr(ex_mem_tlbwr),
    .ex_mem_tlbfill(ex_mem_tlbfill),
    .ex_mem_tlbrd(ex_mem_tlbrd),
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
    .csr_rvalue(csr_rvalue),
    .ex_entry(ex_entry),
    .ertn_entry(ertn_entry),
    .tlb_we(tlb_we),
    .tlb_fill_we(tlb_fill_we),
    .tlbrd_we(tlbrd_we),
    .wb_csr_we(wb_csr_we),
    .wb_ex(wb_ex),
    .ertn_flush(ertn_flush),
    .wb_ecode(wb_ecode),
    .mem_wb_pc(mem_wb_pc),
    .mem_wb_vaddr(mem_wb_vaddr),
    .mem_wb_csr_wmask(mem_wb_csr_wmask),
    .mem_wb_csr_wvalue(mem_wb_csr_wvalue),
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
//mem阶段有写tlbehi或者asid
wire mem_writes_search_csr = ex_mem_csr_we && ((ex_mem_csr_num==14'h0011)||(ex_mem_csr_num==14'h0018));
//wb阶段有写tlbehi或asid
wire wb_writes_search_csr = wb_csr_we && ((mem_wb_csr_num==14'h0011)||(mem_wb_csr_num==14'h0018));
//考虑tlbrd对这两个字段的影响
assign tlbsrch_csr_busy = (ex_mem_valid && !ex_mem_refetch && !ex_mem_exception &&
                        (mem_writes_search_csr || ex_mem_tlbrd))||wb_writes_search_csr || tlbrd_we;

csr u_csr(
    .tlbsrch_we(tlbsrch_we),
    .tlbsrch_found(mem_wb_tlbsrch_found),
    .tlbsrch_index(mem_wb_tlbsrch_index),
    .clk(clk),
    .reset(reset),
    .csr_num(mem_wb_csr_num),
    .csr_wmask(mem_wb_csr_wmask),
    .csr_wvalue(mem_wb_csr_wvalue),
    .csr_rvalue(csr_rvalue),
    .csr_we(wb_csr_we),
    .tlbrd_we(tlbrd_we),
    .tlbrd_e(tlbrd_e),
    .tlbrd_ps(tlbrd_ps),
    .tlbrd_asid(tlbrd_asid),
    .tlbrd_vppn(tlbrd_vppn),
    .tlbrd_elo0(tlbrd_elo0),
    .tlbrd_elo1(tlbrd_elo1),
    .wb_ecode(wb_ecode),
    .wb_esubcode(9'b0),
    .wb_pc(mem_wb_pc),
    .wb_vaddr(mem_wb_vaddr),
    .hw_int(8'b0),
    .has_int(has_int),
    .current_plv(current_plv),
    .crmd_datf(crmd_datf), .crmd_datm(crmd_datm),
    .crmd_da(crmd_da),
    .crmd_pg(crmd_pg),
    .dmw0(dmw0),
    .dmw1(dmw1),
    .tlb_index(tlb_index),
    .tlb_entry_e(tlb_entry_e),
    .tlb_ps(tlb_ps),
    .tlb_vppn(tlb_vppn),
    .tlb_asid(tlb_asid),
    .tlb_elo0(tlb_elo0),
    .tlb_elo1(tlb_elo1),
    .wb_ex(wb_ex),
    .ex_entry(ex_entry),
    .ertn_entry(ertn_entry),
    .ertn_flush(ertn_flush)
);

assign tlbrd_elo0 = {4'b0, tlbrd_ppn0, 1'b0, tlbrd_g, tlbrd_mat0, tlbrd_plv0, tlbrd_d0, tlbrd_v0};
assign tlbrd_elo1 = {4'b0, tlbrd_ppn1, 1'b0, tlbrd_g, tlbrd_mat1, tlbrd_plv1, tlbrd_d1, tlbrd_v1};
assign s1_vppn = id_ex_invtlb ? ex_invtlb_vppn:
                id_ex_tlbsrch ? tlb_vppn : data_vaddr[31:13];
assign s1_va_bit12 = (id_ex_invtlb || id_ex_tlbsrch) ? 1'b0 : data_vaddr[12];
assign s1_asid = id_ex_invtlb ? ex_invtlb_asid : tlb_asid;

assign tlb_write_index = tlb_fill_we ? tlb_fill_index : tlb_index;
// Indexed read/write ports. Search and invalidation are idle.
tlb u_tlb (
    .clk(clk),
    .s0_vppn(fetch_vaddr[31:13]), .s0_va_bit12(fetch_vaddr[12]), .s0_asid(tlb_asid),
    .s0_mat(s0_mat), .s1_mat(s1_mat),
    .s0_found(s0_found), .s0_ppn(s0_ppn), .s0_ps(s0_ps),
    .s0_v(s0_v), .s0_plv(s0_plv),
    .s1_vppn(s1_vppn), .s1_va_bit12(s1_va_bit12), .s1_asid(s1_asid),
    .s1_found(tlbsrch_found), .s1_index(tlbsrch_index),
    .s1_v(s1_v), .s1_plv(s1_plv), .s1_d(s1_d),
    .s1_ppn(s1_ppn), .s1_ps(s1_ps),
    .invtlb_valid(ex_invtlb_valid), .invtlb_op(ex_invtlb_op),
    .we(tlb_we),
    .w_index(tlb_write_index),
    .w_e(tlb_entry_e),
    .w_vppn(tlb_vppn),
    .w_ps(tlb_ps),
    .w_asid(tlb_asid),
    .w_g(tlb_elo0[6] & tlb_elo1[6]),
    .w_ppn0(tlb_elo0[27:8]), .w_plv0(tlb_elo0[3:2]), .w_mat0(tlb_elo0[5:4]),
    .w_d0(tlb_elo0[1]), .w_v0(tlb_elo0[0]),
    .w_ppn1(tlb_elo1[27:8]), .w_plv1(tlb_elo1[3:2]), .w_mat1(tlb_elo1[5:4]),
    .w_d1(tlb_elo1[1]), .w_v1(tlb_elo1[0]),
    .r_index(tlb_index),
    .r_e(tlbrd_e),
    .r_ps(tlbrd_ps),
    .r_asid(tlbrd_asid),
    .r_vppn(tlbrd_vppn),
    .r_g(tlbrd_g),
    .r_ppn0(tlbrd_ppn0),
    .r_mat0(tlbrd_mat0),
    .r_plv0(tlbrd_plv0),
    .r_d0(tlbrd_d0),
    .r_v0(tlbrd_v0),
    .r_ppn1(tlbrd_ppn1),
    .r_mat1(tlbrd_mat1),
    .r_plv1(tlbrd_plv1),
    .r_d1(tlbrd_d1),
    .r_v1(tlbrd_v1)
);

assign dmw0_plv_ok = (current_plv==2'd0 && dmw0[0]) || (current_plv==2'd3 && dmw0[3]);
assign dmw1_plv_ok = (current_plv==2'd0 && dmw1[0]) || (current_plv==2'd3 && dmw1[3]);
assign fetch_dmw0_hit = (fetch_vaddr[31:29]==dmw0[31:29]) && dmw0_plv_ok;
assign fetch_dmw1_hit = (fetch_vaddr[31:29]==dmw1[31:29]) && dmw1_plv_ok;
assign data_dmw0_hit = (data_vaddr[31:29]==dmw0[31:29]) && dmw0_plv_ok;
assign data_dmw1_hit = (data_vaddr[31:29]==dmw1[31:29]) && dmw1_plv_ok;

assign fetch_dmw_paddr = {fetch_dmw0_hit ? dmw0[27:25]:dmw1[27:25],fetch_vaddr[28:0]};
assign data_dmw_paddr = {data_dmw0_hit ? dmw0[27:25]:dmw1[27:25],data_vaddr[28:0]};

assign fetch_tlb_paddr = (s0_ps==6'd21)?{s0_ppn[19:9],fetch_vaddr[20:0]}:
                                        {s0_ppn,fetch_vaddr[11:0]};
assign data_tlb_paddr = (s1_ps==6'd21)?{s1_ppn[19:9],data_vaddr[20:0]}:
                                        {s1_ppn,data_vaddr[11:0]};

endmodule
