// IF/ID registers, decode, register file, forwarding and hazard detection.
module id_stage(
    input  wire        clk,
    input  wire        reset,
    input  wire [31:0] wb_result,
    input  wire        pipeline_flush,
    input  wire        has_int,
    input  wire [31:0] ex_forward_result,
    input  wire        fetch_redirect,
    input  wire        ex_allowin,
    input  wire        mem_ready_go,
    input  wire        mem_to_wb_valid,
    input  wire        rf_we,
    input  wire [4:0]  rf_waddr,
    input  wire [31:0] rf_wdata,
    input  wire [31:0] div_result,
    input  wire [31:0] final_result,
    input  wire        id_ex_is_mul,
    input  wire        id_ex_is_div,
    input  wire        id_ex_res_from_mem,
    input  wire        ex_mem_res_from_mem,
    input  wire [31:0] ex_mem_op_result,
    input  wire        id_ex_gr_we,
    input  wire [4:0]  id_ex_dest,
    input  wire        id_ex_valid,
    input  wire        id_ex_is_csr,
    input  wire        id_ex_csr_we,
    input  wire [13:0] id_ex_csr_num,
    input  wire        ex_mem_gr_we,
    input  wire [4:0]  ex_mem_dest,
    input  wire        ex_mem_valid,
    input  wire        ex_mem_is_csr,
    input  wire        ex_mem_csr_we,
    input  wire [13:0] ex_mem_csr_num,
    input  wire [4:0]  mem_wb_dest,
    input  wire        mem_wb_gr_we,
    input  wire        mem_wb_valid,
    input  wire        mem_wb_csr_we,
    input  wire [13:0] mem_wb_csr_num,
    input  wire        if_to_id_valid,
    input  wire        if_to_id_adef,
    input  wire        if_to_id_tlbr,
    input  wire        if_to_id_pif,
    input  wire        if_to_id_ppi,
    input  wire [31:0] if_to_id_pc,
    input  wire [31:0] if_to_id_inst,
    input  wire [31:0] if_to_id_adjacent,
    input  wire        ex_exception,
    output wire        pair_ok,
    output wire        pair_learn,
    output wire [31:0] pair_target,
    input  wire        mem_redirect_pending,
    input  wire        late_redirect,
    output wire        br_defer,
    output wire        late_resolve,
    output wire        late_taken,
    output wire        br_resolve,
    output wire        inst_cond_br,
    output wire        br_taken,
    output wire [31:0] br_target,
    output wire [11:0] alu_op,
    output wire [2:0]  mul_op,
    output wire [3:0]  div_op,
    output wire        res_from_mem,
    output wire        gr_we,
    output wire [4:0]  dest,
    output wire [31:0] rkd_value,
    output wire        is_mul,
    output wire        mul_to_src1,
    output wire        mul_to_src2,
    output wire        mul_to_store,
    output wire        is_div,
    output wire        inst_syscall,
    output wire        inst_ertn,
    output wire        inst_csr,
    output wire [13:0] id_csr_num,
    output wire        id_csr_we,
    output wire [31:0] id_csr_wmask,
    output wire [31:0] id_csr_wvalue,
    output wire        inst_rdcntvh_w,
    output wire        inst_rdcntid,
    output wire        inst_counter,
    output wire        id_exception,
    output wire [5:0]  id_ecode,
    output wire        id_allowin,
    output wire        id_to_ex_valid,
    output wire        stall,
    output wire [31:0] alu_src1,
    output wire [31:0] alu_src2,
    output wire [32:0] mul_src1,
    output wire [32:0] mul_src2,
    output wire [32:0] div_src1,
    output wire [32:0] div_src2,
    output reg [31:0] pc_reg,
    output wire [3:0]  mem_we_loc,
    output wire        mem_signed,
    output wire [3:0]  mem_re_loc,
    output wire        id_refetch,
    output wire        inst_tlbwr,
    output wire        inst_invtlb,
    output wire [4:0]  id_invtlb_op,
    output wire        inst_tlbsrch,
    output wire        inst_tlbfill,
    output wire        inst_tlbrd
);

wire [31:0] Inst;
wire        src1_is_pc;
wire        src2_is_imm;
wire        dst_is_r1;
wire        src_reg_is_rd;
wire [31:0] rj_value;
wire [31:0] imm;
wire [31:0] br_offs;
wire [31:0] jirl_offs;
wire [31:0] br_rj_value;
wire [31:0] br_rkd_value;
wire [5:0]  op_31_26;
wire [3:0]  op_25_22;
wire [1:0]  op_21_20;
wire [4:0]  op_19_15;
wire [4:0]  rd;
wire [4:0]  rj;
wire [4:0]  rk;
wire [11:0] i12;
wire [19:0] i20;
wire [15:0] i16;
wire [25:0] i26;
wire [63:0] op_31_26_d;
wire [15:0] op_25_22_d;
wire [3:0]  op_21_20_d;
wire [31:0] op_19_15_d;
wire        inst_add_w;
wire        inst_sub_w;
wire        inst_slt;
wire        inst_sltu;
wire        inst_nor;
wire        inst_and;
wire        inst_or;
wire        inst_xor;
wire        inst_slli_w;
wire        inst_srli_w;
wire        inst_srai_w;
wire        inst_addi_w;
wire        inst_ld_w;
wire        inst_st_w;
wire        inst_jirl;
wire        inst_b;
wire        inst_bl;
wire        inst_beq;
wire        inst_bne;
wire        inst_lu12i_w;
wire        inst_andi;
wire        inst_ori;
wire        inst_xori;
wire        inst_slti;
wire        inst_sltui;
wire        inst_sll_w;
wire        inst_srl_w;
wire        inst_sra_w;
wire        inst_pcaddu12i;
wire        inst_mul_w;
wire        inst_mulh_w;
wire        inst_mulh_wu;
wire        inst_div_w;
wire        inst_mod_w;
wire        inst_div_wu;
wire        inst_mod_wu;
wire        inst_blt;
wire        inst_bge;
wire        inst_bltu;
wire        inst_bgeu;
wire        inst_ld_b;
wire        inst_ld_h;
wire        inst_ld_bu;
wire        inst_ld_hu;
wire        inst_st_b;
wire        inst_st_h;
wire        inst_st;
wire        inst_ld;
wire        inst_alu_rr;
wire        inst_alu_ri;
wire        inst_upper_imm;
wire        inst_valid_decode;
wire        br_load_wait;
wire        inst_csrrd;
wire        inst_csrwr;
wire        inst_csrxchg;
wire        csr_result_wait;
wire        mem_load_wait;
wire        inst_break;
wire        inst_rdcntvl_w;
reg        id_adef;
reg        id_tlbr;
reg        id_pif;
reg        id_ppi;
reg         refetch_pending;
wire        id_changes_mmu;
wire        id_fire;
wire        irq_csr_wait;
wire        id_ready_go;
wire        need_ui5;
wire        need_ui12;
wire        need_si12;
wire        need_si20;
wire        need_si26;
wire        src2_is_4;
wire [4:0]  rf_raddr1;
wire [31:0] rf_rdata1;
wire [4:0]  rf_raddr2;
wire [31:0] rf_rdata2;
wire        rf_r1_used;
wire        rf_r2_used;
wire        stall_ex;
wire        stall_mem;
wire        stall_wb;
wire        forward_ex_rj;
wire        forward_ex_rkd;
wire        forward_mem_rj;
wire        forward_mem_rkd;
wire        forward_wb_rj;
wire        forward_wb_rkd;
wire        rj_sel_ex_div;
wire        rj_sel_ex_alu;
wire        rj_sel_mem;
wire        rj_sel_wb;
wire        rj_sel_rf;
wire        rkd_sel_ex_div;
wire        rkd_sel_ex_alu;
wire        rkd_sel_mem;
wire        rkd_sel_wb;
wire        rkd_sel_rf;
reg [31:0] if_id_inst, side;
reg        if_id_valid;
wire        rj_eq_rd;
wire        rj_l_rd;
wire        rj_ge_rd;
wire        rj_lu_rd;
wire        rj_geu_rd;

// 控制中断状态的 CSR 提交后，下一条指令才采样中断请求。
function irq_control_csr;
    input [13:0] num;
    begin
        irq_control_csr = num == 14'h0000 || num == 14'h0004 ||
                          num == 14'h0005 || num == 14'h0041 || num == 14'h0044;
    end
endfunction

assign Inst            = if_id_inst;
always @(posedge clk) begin
    if (reset || fetch_redirect) begin
        if_id_valid <= 1'b0;
        id_adef <= 1'b0;
        id_tlbr <= 1'b0;
        id_pif  <= 1'b0;
        id_ppi  <= 1'b0;
    end
    else if (id_allowin) begin
        if_id_valid <= if_to_id_valid;
        if (if_to_id_valid) begin
            pc_reg     <= if_to_id_pc;
            if_id_inst <= if_to_id_inst;
            side       <= if_to_id_adjacent;
            id_adef    <= if_to_id_adef;
            id_tlbr    <= if_to_id_tlbr;
            id_pif     <= if_to_id_pif;
            id_ppi     <= if_to_id_ppi;
        end
        else begin
            id_adef <= 1'b0;
            id_tlbr <= 1'b0;
            id_pif  <= 1'b0;
            id_ppi  <= 1'b0;
        end
    end
end

// Equality branches can consume the preceding load in EX. Keep all
// ordering comparisons and indirect jumps on the original ID interlock.
wire eq_branch = inst_beq || inst_bne;
// A product may go directly to the next EX input registers. Keep the
// original interlock for ID comparisons, CSR, TLB and multiply/divide.
wire mul_consumer = inst_alu_rr || inst_alu_ri || inst_ld || inst_st;
wire wait_ex_result = stall_ex && ((id_ex_is_mul && !mul_consumer) ||
                                  (id_ex_res_from_mem && !eq_branch));
assign mul_to_src1  = id_ex_is_mul && forward_ex_rj && mul_consumer;
assign mul_to_src2  = id_ex_is_mul && forward_ex_rkd && inst_alu_rr;
assign mul_to_store = id_ex_is_mul && forward_ex_rkd && inst_st;
assign id_ready_go = id_refetch || (!wait_ex_result && !mem_load_wait &&
                     !(br_load_wait && !eq_branch) && !csr_result_wait && !irq_csr_wait);
assign id_to_ex_valid = if_id_valid && id_ready_go && !pipeline_flush;

assign id_allowin = (id_ready_go && ex_allowin) || !if_id_valid;
assign op_31_26  = Inst[31:26];
assign op_25_22  = Inst[25:22];
assign op_21_20  = Inst[21:20];
assign op_19_15  = Inst[19:15];
assign id_csr_num   = inst_rdcntid ? 14'h0040 : Inst[23:10];
assign id_csr_we = inst_csrwr || inst_csrxchg;
assign id_csr_wmask = {32{inst_csrwr}}|({32{inst_csrxchg}} & rj_value);
assign id_csr_wvalue = rkd_value;

assign rd   = Inst[ 4: 0];
assign rj   = Inst[ 9: 5];
assign rk   = Inst[14:10];

assign i12  = Inst[21:10];
assign i20  = Inst[24: 5];
assign i16  = Inst[25:10];
assign i26  = {Inst[ 9: 0], Inst[25:10]};

decoder_6_64 u_dec0(.in(op_31_26 ), .out(op_31_26_d ));
decoder_4_16 u_dec1(.in(op_25_22 ), .out(op_25_22_d ));
decoder_2_4  u_dec2(.in(op_21_20 ), .out(op_21_20_d ));
decoder_5_32 u_dec3(.in(op_19_15 ), .out(op_19_15_d ));

assign inst_add_w  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h00];
assign inst_sub_w  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h02];
assign inst_slt    = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h04];
assign inst_sltu   = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h05];
assign inst_nor    = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h08];
assign inst_and    = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h09];
assign inst_or     = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h0a];
assign inst_xor    = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h0b];
assign inst_slli_w = op_31_26_d[6'h00] & op_25_22_d[4'h1] & op_21_20_d[2'h0] & op_19_15_d[5'h01];
assign inst_srli_w = op_31_26_d[6'h00] & op_25_22_d[4'h1] & op_21_20_d[2'h0] & op_19_15_d[5'h09];
assign inst_srai_w = op_31_26_d[6'h00] & op_25_22_d[4'h1] & op_21_20_d[2'h0] & op_19_15_d[5'h11];
assign inst_addi_w = op_31_26_d[6'h00] & op_25_22_d[4'ha];
assign inst_ld_w   = op_31_26_d[6'h0a] & op_25_22_d[4'h2];
assign inst_st_w   = op_31_26_d[6'h0a] & op_25_22_d[4'h6];
assign inst_jirl   = op_31_26_d[6'h13];
assign inst_b      = op_31_26_d[6'h14];
assign inst_bl     = op_31_26_d[6'h15];
assign inst_beq    = op_31_26_d[6'h16];
assign inst_bne    = op_31_26_d[6'h17];
assign inst_lu12i_w= op_31_26_d[6'h05] & ~Inst[25];
assign inst_andi   = op_31_26_d[6'h00] & op_25_22_d[4'hd];
assign inst_ori    = op_31_26_d[6'h00] & op_25_22_d[4'he];
assign inst_xori   = op_31_26_d[6'h00] & op_25_22_d[4'hf];
assign inst_slti   = op_31_26_d[6'h00] & op_25_22_d[4'h8];
assign inst_sltui  = op_31_26_d[6'h00] & op_25_22_d[4'h9];
assign inst_sll_w  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h0e];
assign inst_srl_w  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h0f];
assign inst_sra_w  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h10];
assign inst_pcaddu12i = op_31_26_d[6'h07] & ~Inst[25];
assign inst_mul_w  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h18];
assign inst_mulh_w = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h19];
assign inst_mulh_wu = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h1a];
assign inst_div_w  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h2] & op_19_15_d[5'h00];
assign inst_mod_w  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h2] & op_19_15_d[5'h01];
assign inst_div_wu  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h2] & op_19_15_d[5'h02];
assign inst_mod_wu  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h2] & op_19_15_d[5'h03];
assign inst_blt    = op_31_26_d[6'h18];
assign inst_bge    = op_31_26_d[6'h19];
assign inst_bltu   = op_31_26_d[6'h1a];
assign inst_bgeu   = op_31_26_d[6'h1b];
assign inst_ld_b   = op_31_26_d[6'h0a] & op_25_22_d[4'h0];
assign inst_ld_h   = op_31_26_d[6'h0a] & op_25_22_d[4'h1];
assign inst_ld_bu  = op_31_26_d[6'h0a] & op_25_22_d[4'h8];
assign inst_ld_hu  = op_31_26_d[6'h0a] & op_25_22_d[4'h9];
assign inst_st_b   = op_31_26_d[6'h0a] & op_25_22_d[4'h4];
assign inst_st_h   = op_31_26_d[6'h0a] & op_25_22_d[4'h5];
assign inst_csr    = (Inst[31:24]==8'h04);
assign inst_csrrd  = inst_csr && (rj==5'b0);
assign inst_csrwr  = inst_csr && (rj==5'b1);
assign inst_csrxchg = inst_csr && (rj!=5'b0 && rj!=5'b1);
assign inst_syscall = Inst[31:15]==17'h00056;
assign inst_ertn   = Inst==32'h06483800;
assign inst_tlbwr  = Inst==32'h0648_3000;
assign inst_tlbrd  = Inst==32'h0648_2C00;
assign inst_break = Inst[31:15] == 17'h00054;
assign inst_tlbfill = Inst==32'h0648_3400;
assign inst_tlbsrch = Inst==32'h0648_2800;
assign id_invtlb_op = Inst[4:0];
assign inst_invtlb = ((Inst & 32'hFFFF_8000)==32'h0649_8000) && (id_invtlb_op <= 5'd6);
// rdcntid 与 rdcntvl.w 共用操作码，目的寄存器位于 rj。
assign inst_rdcntid = Inst[31:10] == 22'h000018 && rd == 5'b0;
assign inst_rdcntvl_w = Inst[31:10] == 22'h000018 && rj == 5'b0 && rd != 5'b0;
assign inst_rdcntvh_w = Inst[31:10] == 22'h000019 && rj == 5'b0;
assign inst_counter = inst_rdcntvl_w || inst_rdcntvh_w;

assign id_exception = has_int || id_adef || id_tlbr || id_pif || id_ppi ||
                      inst_syscall || inst_break || !inst_valid_decode;
assign id_ecode = has_int ? 6'h00 :       // INT：中断
                  id_adef ? 6'h08 :       // ADEF：取指地址错，本实验中为 PC 未按字对齐
                  id_tlbr ? 6'h3f :       // TLBR
                  id_pif  ? 6'h03 :       // PIF
                  id_ppi  ? 6'h07 :       // PPI
                  inst_syscall ? 6'h0b :  // SYS：系统调用
                  inst_break ? 6'h0c :    // BRK：断点异常
                               6'h0d;     // INE：指令不存在

assign alu_op[ 0] = inst_add_w | inst_addi_w | inst_ld | inst_st
                    | inst_jirl | inst_bl | inst_pcaddu12i;
assign alu_op[ 1] = inst_sub_w;
assign alu_op[ 2] = inst_slt | inst_slti;
assign alu_op[ 3] = inst_sltu | inst_sltui;
assign alu_op[ 4] = inst_and | inst_andi;
assign alu_op[ 5] = inst_nor;
assign alu_op[ 6] = inst_or | inst_ori;
assign alu_op[ 7] = inst_xor | inst_xori;
assign alu_op[ 8] = inst_slli_w | inst_sll_w;
assign alu_op[ 9] = inst_srli_w | inst_srl_w;
assign alu_op[10] = inst_srai_w | inst_sra_w;
assign alu_op[11] = inst_lu12i_w;
assign is_mul     = inst_mul_w | inst_mulh_w | inst_mulh_wu;
assign mul_op[ 0] = inst_mul_w;
assign mul_op[ 1] = inst_mulh_w;
assign mul_op[ 2] = inst_mulh_wu;
assign is_div     = inst_div_w | inst_div_wu | inst_mod_w | inst_mod_wu;
assign div_op[ 0] = inst_div_w;
assign div_op[ 1] = inst_mod_w;
assign div_op[ 2] = inst_div_wu;
assign div_op[ 3] = inst_mod_wu;
assign inst_cond_br = inst_beq | inst_bne | inst_blt | inst_bge | inst_bltu | inst_bgeu;
assign inst_st    = inst_st_b | inst_st_h | inst_st_w;
assign inst_ld    = inst_ld_b | inst_ld_bu | inst_ld_h | inst_ld_hu | inst_ld_w;
assign inst_alu_rr =
    inst_add_w | inst_sub_w | inst_slt | inst_sltu |
    inst_nor   | inst_and   | inst_or  | inst_xor  |
    inst_sll_w | inst_srl_w | inst_sra_w;

assign inst_alu_ri =
    inst_addi_w | inst_slti   | inst_sltui |
    inst_andi   | inst_ori    | inst_xori  |
    inst_slli_w | inst_srli_w | inst_srai_w;

assign inst_upper_imm = inst_lu12i_w | inst_pcaddu12i;

assign inst_valid_decode =
    inst_alu_rr | inst_alu_ri | inst_upper_imm |
    is_mul | is_div |
    inst_ld | inst_st |
    inst_cond_br | inst_jirl | inst_b | inst_bl|
    inst_csr | inst_syscall | inst_ertn | inst_break | inst_counter | inst_rdcntid|
    inst_tlbwr | inst_tlbrd | inst_tlbfill | inst_tlbsrch | inst_invtlb;

assign id_changes_mmu = inst_tlbwr || inst_tlbrd || inst_tlbfill || inst_invtlb || (id_csr_we
    && (
        id_csr_num == 14'h0000 ||  // CRMD
        id_csr_num == 14'h0018 ||  // ASID
        id_csr_num == 14'h0180 ||  // DMW0
        id_csr_num == 14'h0181     // DMW1
    ));
assign id_fire = id_to_ex_valid && ex_allowin;
assign id_refetch = if_id_valid && refetch_pending;

always @(posedge clk)begin
    if (reset || pipeline_flush || late_redirect)begin
        refetch_pending <= 1'b0;
    end
    else if (id_fire && !id_refetch && !id_exception && id_changes_mmu)begin
        refetch_pending <= 1'b1;
    end
end

assign need_ui5   =  inst_slli_w | inst_srli_w | inst_srai_w;
assign need_ui12  =  inst_andi | inst_ori | inst_xori ;
assign need_si12  =  inst_addi_w | inst_ld | inst_st | inst_slti | inst_sltui;
assign need_si20  =  inst_lu12i_w | inst_pcaddu12i;
assign need_si26  =  inst_b | inst_bl;
assign src2_is_4  =  inst_jirl | inst_bl;

assign imm = src2_is_4 ? 32'h4                      :
             need_si20 ? {i20[19:0], 12'b0}         :
             need_ui12 ? {20'b0, i12[11:0]}         :
/*need_ui5 || need_si12*/{{20{i12[11]}}, i12[11:0]} ;

assign br_offs = need_si26 ? {{ 4{i26[25]}}, i26[25:0], 2'b0} :
                             {{14{i16[15]}}, i16[15:0], 2'b0} ;

assign jirl_offs = {{14{i16[15]}}, i16[15:0], 2'b0};

assign src_reg_is_rd = inst_cond_br | inst_st | inst_csrwr | inst_csrxchg;

assign src1_is_pc    = inst_jirl | inst_bl | inst_pcaddu12i;

assign src2_is_imm   = inst_slli_w |
                       inst_srli_w |
                       inst_srai_w |
                       inst_addi_w |
                       inst_ld     |
                       inst_st     |
                       inst_lu12i_w|
                       inst_jirl   |
                       inst_bl     |
                       inst_andi   |
                       inst_ori    |
                       inst_xori   |
                       inst_slti   |
                       inst_sltui  |
                       inst_pcaddu12i;

//检测使用的寄存器个数
assign rf_r1_used =
    inst_alu_rr | inst_alu_ri |
    is_mul | is_div |
    inst_ld | inst_st |
    inst_cond_br | inst_jirl |
    inst_csrxchg | (inst_invtlb && (id_invtlb_op >= 5'd4));

assign rf_r2_used =
    inst_alu_rr |
    is_mul | is_div |
    inst_cond_br | inst_st|
    inst_csrwr | inst_csrxchg | (inst_invtlb && (id_invtlb_op >=5'd5));

assign res_from_mem  = inst_ld;
assign dst_is_r1     = inst_bl;
/* answer
 * bug：inst_bl需要写回通用寄存器堆
 */
assign gr_we = inst_alu_rr | inst_alu_ri | inst_upper_imm |
                is_mul | is_div |
                inst_ld | inst_jirl | inst_bl | inst_csr | inst_counter | inst_rdcntid;
assign dest          = dst_is_r1 ? 5'd1 : inst_rdcntid ? rj : rd;

assign rf_raddr1 = rj;
assign rf_raddr2 = src_reg_is_rd ? rd :rk;
regfile u_regfile(
    .clk    (clk      ),
    .raddr1 (rf_raddr1),
    .rdata1 (rf_rdata1),
    .raddr2 (rf_raddr2),
    .rdata2 (rf_rdata2),
    .we     (rf_we    ),
    .waddr  (rf_waddr ),
    .wdata  (rf_wdata )
    );

// Resolve forwarding priority before selecting the data.
assign br_load_wait =
    (inst_cond_br || inst_jirl) && ex_mem_res_from_mem &&
    ((forward_mem_rj  && !forward_ex_rj) ||
     (forward_mem_rkd && !forward_ex_rkd));
assign rj_sel_ex_div =
    forward_ex_rj && id_ex_is_div;
assign rj_sel_ex_alu =
    forward_ex_rj && !id_ex_is_div && !id_ex_is_mul;
assign rj_sel_mem =
    !rj_sel_ex_div && !rj_sel_ex_alu &&
    forward_mem_rj;
assign rj_sel_wb =
    !rj_sel_ex_div && !rj_sel_ex_alu &&
    !forward_mem_rj && forward_wb_rj;
assign rj_sel_rf =
    !rj_sel_ex_div && !rj_sel_ex_alu &&
    !forward_mem_rj && !forward_wb_rj;

assign rj_value =
    ({32{rj_sel_ex_div}} & div_result)
  | ({32{rj_sel_ex_alu}} & ex_forward_result)
  | ({32{rj_sel_mem}}    & final_result)
  | ({32{rj_sel_wb}}     & wb_result)
  | ({32{rj_sel_rf}}     & rf_rdata1);

// Resolve forwarding priority before selecting the data.
assign rkd_sel_ex_div =
    forward_ex_rkd && id_ex_is_div;
assign rkd_sel_ex_alu =
    forward_ex_rkd && !id_ex_is_div && !id_ex_is_mul;
assign rkd_sel_mem =
    !rkd_sel_ex_div && !rkd_sel_ex_alu &&
    forward_mem_rkd;
assign rkd_sel_wb =
    !rkd_sel_ex_div && !rkd_sel_ex_alu &&
    !forward_mem_rkd && forward_wb_rkd;
assign rkd_sel_rf =
    !rkd_sel_ex_div && !rkd_sel_ex_alu &&
    !forward_mem_rkd && !forward_wb_rkd;

assign rkd_value =
    ({32{rkd_sel_ex_div}} & div_result)
  | ({32{rkd_sel_ex_alu}} & ex_forward_result)
  | ({32{rkd_sel_mem}}    & final_result)
  | ({32{rkd_sel_wb}}     & wb_result)
  | ({32{rkd_sel_rf}}     & rf_rdata2);

assign br_rj_value =
    ({32{rj_sel_ex_div}} & div_result)
  | ({32{rj_sel_ex_alu}} & ex_forward_result)
  | ({32{rj_sel_mem && !ex_mem_res_from_mem}}
        & ex_mem_op_result)
  | ({32{rj_sel_wb}} & wb_result)
  | ({32{rj_sel_rf}} & rf_rdata1);

assign br_rkd_value =
    ({32{rkd_sel_ex_div}} & div_result)
  | ({32{rkd_sel_ex_alu}} & ex_forward_result)
  | ({32{rkd_sel_mem && !ex_mem_res_from_mem}}
        & ex_mem_op_result)
  | ({32{rkd_sel_wb}} & wb_result)
  | ({32{rkd_sel_rf}} & rf_rdata2);

assign rj_eq_rd = (br_rj_value == br_rkd_value);
assign rj_lu_rd = (br_rj_value < br_rkd_value);
// Signed ordering differs from unsigned ordering only when signs differ.
assign rj_l_rd = (br_rj_value[31] ^ br_rkd_value[31])
              ? br_rj_value[31]
              : rj_lu_rd;
assign rj_ge_rd  = ~rj_l_rd;
assign rj_geu_rd = ~rj_lu_rd;
wire defer_eq = eq_branch && ((stall_ex && id_ex_res_from_mem) || br_load_wait);
wire resolve_slot = id_fire && !id_exception && !id_refetch;
// Only a side-effect-free BEQ/BNE can share the older instruction's
// EX slot. The ICache supplies its actual encoding, never the predictor.
// A mismatch, RAW or busy CSR path leaves the older instruction scalar:
// its normal non-branch resolution then redirects to PC+4.
wire simple_slot = inst_alu_rr || inst_alu_ri || inst_upper_imm || inst_ld || inst_st;
wire [4:0] side_j = side[9:5];
wire [4:0] side_k = side[4:0];
wire side_raw = gr_we && dest != 0 && (dest == side_j || dest == side_k);
assign pair_ok = simple_slot && side[31:27] == 5'b01011 && !side_raw &&
               !(id_ex_valid && id_ex_is_csr) && !(ex_mem_valid && ex_mem_is_csr) &&
               // An empty EX can admit ID while a MEM load is still pending.
               (id_ex_valid || !ex_mem_valid || !ex_mem_res_from_mem);
wire pair_issue = resolve_slot && pair_ok;
assign pair_target = pc_reg + 32'd4 + {{14{side[25]}}, side[25:10], 2'b0};
assign br_resolve = resolve_slot && !defer_eq && !pair_ok;
assign br_defer = resolve_slot && (defer_eq || pair_ok);

// Learn only sequential, same-line pairs observed on the scalar path.
// The issue check above is authoritative even after remaps or code changes.
reg prev_simple;
reg [31:0] prev_next;
reg [4:0] prev_dest;
always @(posedge clk) begin
    if (reset || pipeline_flush || late_redirect)
        prev_simple <= 1'b0;
    else if (id_fire) begin
        prev_simple <= simple_slot && !id_exception && !id_refetch &&
                       !pair_ok && pc_reg[3:2] != 3;
        prev_next <= pc_reg + 32'd4;
        prev_dest <= gr_we ? dest : 5'b0;
    end
end
assign pair_learn = eq_branch && prev_simple && prev_next == pc_reg &&
                    (prev_dest == 0 || (prev_dest != rj && prev_dest != rd));

// Replicated read ports have the same single write port. The immediately
// older producer will be in MEM when the side slot compares, so forward
// its final result there, including a completed load or multiply.
wire [31:0] side_rf_j, side_rf_k;
regfile side_rf(
    .clk(clk), .raddr1(side_j), .rdata1(side_rf_j),
    .raddr2(side_k), .rdata2(side_rf_k),
    .we(rf_we), .waddr(rf_waddr), .wdata(rf_wdata)
);
wire ex_writes = id_ex_valid && id_ex_gr_we && id_ex_dest != 0;
wire mem_writes = ex_mem_valid && ex_mem_gr_we && ex_mem_dest != 0;
wire bypass_j = ex_writes && side_j == id_ex_dest;
wire bypass_k = ex_writes && side_k == id_ex_dest;
wire [31:0] side_left = mem_writes && side_j == ex_mem_dest ? final_result :
                       rf_we && rf_waddr != 0 && side_j == rf_waddr ? rf_wdata : side_rf_j;
wire [31:0] side_right = mem_writes && side_k == ex_mem_dest ? final_result :
                        rf_we && rf_waddr != 0 && side_k == rf_waddr ? rf_wdata : side_rf_k;

// Shadow the EX slot. For a load currently in MEM, normal forwarding
// already supplies its value. For an adjacent load, save the other source
// and use the completed MEM value next cycle (or after a miss).
wire use_load_j = id_ex_res_from_mem && forward_ex_rj;
wire use_load_k = id_ex_res_from_mem && forward_ex_rkd;
reg late_valid, late_bne, late_use_mem, late_same;
reg [31:0] late_left, late_right;
always @(posedge clk) begin
    if (reset || pipeline_flush || late_redirect)
        late_valid <= 1'b0;
    else if (ex_allowin)
        late_valid <= br_defer;

    if (pair_issue) begin
        late_use_mem <= bypass_j || bypass_k;
        late_same <= bypass_j && bypass_k;
        late_left <= side_left;
        late_right <= bypass_k ? side_left : side_right;
        late_bne <= side[26];
    end else if (br_defer) begin
        late_use_mem <= use_load_j || use_load_k;
        late_same <= use_load_j && use_load_k;
        late_left <= rj_value;
        late_right <= use_load_k ? rj_value : rkd_value;
        late_bne <= inst_bne;
    end else if (late_use_mem && mem_to_wb_valid) begin
        // A critical word may release MEM before the paired load/store
        // can enter the cache. Save the pulse until EX can advance.
        late_left <= final_result;
        late_use_mem <= 1'b0;
    end
end
assign late_resolve = late_valid && ex_allowin && !pipeline_flush &&
                      !mem_redirect_pending && !ex_exception;
assign late_taken = late_bne ^ (late_same ||
                    ((late_use_mem ? final_result : late_left) == late_right));
assign br_taken = (inst_beq && rj_eq_rd
                   || inst_bne  && !rj_eq_rd
                   || inst_blt  &&  rj_l_rd
                   || inst_bge  &&  rj_ge_rd
                   || inst_bltu &&  rj_lu_rd
                   || inst_bgeu &&  rj_geu_rd
                   || inst_jirl
                   || inst_bl
                   || inst_b
) && br_resolve;
assign br_target = (inst_cond_br | inst_bl | inst_b)
                 ? (pc_reg + br_offs)
                 : (br_rj_value + jirl_offs);

assign alu_src1 = src1_is_pc  ? pc_reg[31:0] : rj_value;
assign alu_src2 = src2_is_imm ? imm : rkd_value;
assign mul_src1 = mul_op[1]?{rj_value[31],rj_value}:
                    {1'b0,rj_value};
assign mul_src2 = mul_op[1]?{rkd_value[31],rkd_value}:
                    {1'b0,rkd_value};
assign div_src1 = (div_op[0] | div_op[1])?{rj_value[31],rj_value}:
                    {1'b0,rj_value};
assign div_src2 = (div_op[0] | div_op[1])?{rkd_value[31],rkd_value}:
                    {1'b0,rkd_value};
assign mem_we_loc = inst_st_b?4'b0001:
                inst_st_h?4'b0011:
                inst_st_w?4'b1111:4'b0;
assign mem_signed = inst_ld_b | inst_ld_h | inst_ld_w;
assign mem_re_loc = (inst_ld_b|inst_ld_bu)?4'b0001:
                    (inst_ld_h|inst_ld_hu)?4'b0011:
                    inst_ld_w?4'b1111:4'b0000;
//id与ex的阻塞
assign stall_ex =
    if_id_valid && id_ex_valid && id_ex_gr_we &&
    (id_ex_dest != 5'd0) &&
    ((rf_r1_used && (rf_raddr1 == id_ex_dest)) ||
     (rf_r2_used && (rf_raddr2 == id_ex_dest)));

assign forward_ex_rj = stall_ex && (rf_r1_used && (rf_raddr1 == id_ex_dest));
assign forward_ex_rkd = stall_ex && (rf_r2_used && (rf_raddr2 == id_ex_dest));
//id与mem的阻塞
assign stall_mem =
    if_id_valid && ex_mem_valid && ex_mem_gr_we &&
    (ex_mem_dest != 5'd0) &&
    ((rf_r1_used && (rf_raddr1 == ex_mem_dest)) ||
     (rf_r2_used && (rf_raddr2 == ex_mem_dest)));

//ID 使用了 MEM 中尚未完成的 load 的结果，而且该源寄存器没有被更近的 EX 指令重新写入
assign mem_load_wait = stall_mem && ex_mem_res_from_mem && !mem_ready_go
                        &&((rf_r1_used && (rf_raddr1==ex_mem_dest) && !forward_ex_rj)||
                            (rf_r2_used && (rf_raddr2==ex_mem_dest) && !forward_ex_rkd));

assign forward_mem_rj = stall_mem && mem_to_wb_valid && (rf_r1_used && (rf_raddr1 == ex_mem_dest));
assign forward_mem_rkd = stall_mem && mem_to_wb_valid && (rf_r2_used && (rf_raddr2 == ex_mem_dest));
//id与wb的阻塞
assign stall_wb =
    if_id_valid && mem_wb_valid && mem_wb_gr_we &&
    (mem_wb_dest != 5'd0) &&
    ((rf_r1_used && (rf_raddr1 == mem_wb_dest)) ||
     (rf_r2_used && (rf_raddr2 == mem_wb_dest)));

assign forward_wb_rj = stall_wb && (rf_r1_used && (rf_raddr1 == mem_wb_dest));
assign forward_wb_rkd = stall_wb && (rf_r2_used && (rf_raddr2 == mem_wb_dest));

//总RAWstall
assign stall = !id_ready_go || !ex_allowin;
assign csr_result_wait = (stall_ex && id_ex_is_csr) | (stall_mem && ex_mem_is_csr);
assign irq_csr_wait =
    (id_ex_valid && id_ex_csr_we && irq_control_csr(id_ex_csr_num)) ||
    (ex_mem_valid && ex_mem_csr_we && irq_control_csr(ex_mem_csr_num)) ||
    (mem_wb_valid && mem_wb_csr_we && irq_control_csr(mem_wb_csr_num));

endmodule
