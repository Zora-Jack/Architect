// Pure combinational LoongArch32R single-instruction decoder (instantiated twice for 2-wide ID).
module inst_decoder(
    input  wire [31:0] inst,
    output wire [4:0]  rf_raddr1,
    output wire [4:0]  rf_raddr2,
    output wire        rf_r1_used,
    output wire        rf_r2_used,
    output wire [4:0]  dest,
    output wire        gr_we,
    output wire [11:0] alu_op,
    output wire        src1_is_pc,
    output wire        src2_is_imm,
    output wire [31:0] imm,
    output wire        can_late_alu,
    output wire [2:0]  mul_op,
    output wire        is_mul,
    output wire [3:0]  div_op,
    output wire        is_div,
    output wire        res_from_mem,
    output wire [3:0]  mem_we_loc,
    output wire        mem_signed,
    output wire [3:0]  mem_re_loc,
    output wire        is_st,
    output wire        is_mem,
    output wire [5:0]  br_type,
    output wire        br_uncond,
    output wire [2:0]  br_btype,
    output wire        br_is_jirl,
    output wire [31:0] br_offs_sel,
    output wire        is_br,
    output wire        inst_syscall,
    output wire        inst_break,
    output wire        inst_ertn,
    output wire        inst_csr,
    output wire [13:0] csr_num,
    output wire        csr_we,
    output wire        inst_csrwr,
    output wire        inst_csrxchg,
    output wire        inst_rdcntvh_w,
    output wire        inst_rdcntid,
    output wire        inst_counter,
    output wire        inst_tlbwr,
    output wire        inst_tlbrd,
    output wire        inst_tlbfill,
    output wire        inst_tlbsrch,
    output wire        inst_invtlb,
    output wire [4:0]  invtlb_op,
    output wire        inst_valid_decode,
    output wire        changes_mmu,
    output wire        is_serializing
);
    wire [5:0]  op_31_26 = inst[31:26];
    wire [3:0]  op_25_22 = inst[25:22];
    wire [1:0]  op_21_20 = inst[21:20];
    wire [4:0]  op_19_15 = inst[19:15];
    wire [4:0]  rd       = inst[ 4: 0];
    wire [4:0]  rj       = inst[ 9: 5];
    wire [4:0]  rk       = inst[14:10];
    wire [11:0] i12      = inst[21:10];
    wire [19:0] i20      = inst[24: 5];
    wire [15:0] i16      = inst[25:10];
    wire [25:0] i26      = {inst[9:0], inst[25:10]};

    wire [63:0] op_31_26_d;
    wire [15:0] op_25_22_d;
    wire [3:0]  op_21_20_d;
    wire [31:0] op_19_15_d;

    decoder_6_64 u_dec0(.in(op_31_26), .out(op_31_26_d));
    decoder_4_16 u_dec1(.in(op_25_22), .out(op_25_22_d));
    decoder_2_4  u_dec2(.in(op_21_20), .out(op_21_20_d));
    decoder_5_32 u_dec3(.in(op_19_15), .out(op_19_15_d));

    wire inst_add_w     = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h00];
    wire inst_sub_w     = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h02];
    wire inst_slt       = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h04];
    wire inst_sltu      = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h05];
    wire inst_nor       = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h08];
    wire inst_and       = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h09];
    wire inst_or        = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h0a];
    wire inst_xor       = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h0b];
    wire inst_slli_w    = op_31_26_d[6'h00] & op_25_22_d[4'h1] & op_21_20_d[2'h0] & op_19_15_d[5'h01];
    wire inst_srli_w    = op_31_26_d[6'h00] & op_25_22_d[4'h1] & op_21_20_d[2'h0] & op_19_15_d[5'h09];
    wire inst_srai_w    = op_31_26_d[6'h00] & op_25_22_d[4'h1] & op_21_20_d[2'h0] & op_19_15_d[5'h11];
    wire inst_addi_w    = op_31_26_d[6'h00] & op_25_22_d[4'ha];
    wire inst_ld_w      = op_31_26_d[6'h0a] & op_25_22_d[4'h2];
    wire inst_st_w      = op_31_26_d[6'h0a] & op_25_22_d[4'h6];
    wire inst_jirl      = op_31_26_d[6'h13];
    wire inst_b         = op_31_26_d[6'h14];
    wire inst_bl        = op_31_26_d[6'h15];
    wire inst_beq       = op_31_26_d[6'h16];
    wire inst_bne       = op_31_26_d[6'h17];
    wire inst_lu12i_w   = op_31_26_d[6'h05] & ~inst[25];
    wire inst_andi      = op_31_26_d[6'h00] & op_25_22_d[4'hd];
    wire inst_ori       = op_31_26_d[6'h00] & op_25_22_d[4'he];
    wire inst_xori      = op_31_26_d[6'h00] & op_25_22_d[4'hf];
    wire inst_slti      = op_31_26_d[6'h00] & op_25_22_d[4'h8];
    wire inst_sltui     = op_31_26_d[6'h00] & op_25_22_d[4'h9];
    wire inst_sll_w     = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h0e];
    wire inst_srl_w     = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h0f];
    wire inst_sra_w     = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h10];
    wire inst_pcaddu12i = op_31_26_d[6'h07] & ~inst[25];
    wire inst_mul_w     = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h18];
    wire inst_mulh_w    = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h19];
    wire inst_mulh_wu   = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h1a];
    wire inst_div_w     = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h2] & op_19_15_d[5'h00];
    wire inst_mod_w     = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h2] & op_19_15_d[5'h01];
    wire inst_div_wu    = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h2] & op_19_15_d[5'h02];
    wire inst_mod_wu    = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h2] & op_19_15_d[5'h03];
    wire inst_blt       = op_31_26_d[6'h18];
    wire inst_bge       = op_31_26_d[6'h19];
    wire inst_bltu      = op_31_26_d[6'h1a];
    wire inst_bgeu      = op_31_26_d[6'h1b];
    wire inst_ld_b      = op_31_26_d[6'h0a] & op_25_22_d[4'h0];
    wire inst_ld_h      = op_31_26_d[6'h0a] & op_25_22_d[4'h1];
    wire inst_ld_bu     = op_31_26_d[6'h0a] & op_25_22_d[4'h8];
    wire inst_ld_hu     = op_31_26_d[6'h0a] & op_25_22_d[4'h9];
    wire inst_st_b      = op_31_26_d[6'h0a] & op_25_22_d[4'h4];
    wire inst_st_h      = op_31_26_d[6'h0a] & op_25_22_d[4'h5];

    assign inst_csr       = (inst[31:24] == 8'h04);
    assign inst_csrwr     = inst_csr && (rj == 5'b1);
    assign inst_csrxchg   = inst_csr && (rj != 5'b0 && rj != 5'b1);
    assign inst_syscall   = (inst[31:15] == 17'h00056);
    assign inst_break     = (inst[31:15] == 17'h00054);
    assign inst_ertn      = (inst == 32'h06483800);
    assign inst_tlbwr     = (inst == 32'h0648_3000);
    assign inst_tlbrd     = (inst == 32'h0648_2C00);
    assign inst_tlbfill   = (inst == 32'h0648_3400);
    assign inst_tlbsrch   = (inst == 32'h0648_2800);
    assign invtlb_op      = inst[4:0];
    assign inst_invtlb    = ((inst & 32'hFFFF_8000) == 32'h0649_8000) && (invtlb_op <= 5'd6);
    assign inst_rdcntid   = (inst[31:10] == 22'h000018) && (rd == 5'b0);
    wire   inst_rdcntvl_w = (inst[31:10] == 22'h000018) && (rj == 5'b0) && (rd != 5'b0);
    assign inst_rdcntvh_w = (inst[31:10] == 22'h000019) && (rj == 5'b0);
    assign inst_counter   = inst_rdcntvl_w || inst_rdcntvh_w;

    assign csr_num = inst_rdcntid ? 14'h0040 : inst[23:10];
    assign csr_we  = inst_csrwr || inst_csrxchg;

    wire inst_cond_br   = inst_beq | inst_bne | inst_blt | inst_bge | inst_bltu | inst_bgeu;
    wire inst_st        = inst_st_b | inst_st_h | inst_st_w;
    wire inst_ld        = inst_ld_b | inst_ld_bu | inst_ld_h | inst_ld_hu | inst_ld_w;
    wire inst_alu_rr    = inst_add_w | inst_sub_w | inst_slt | inst_sltu |
                          inst_nor   | inst_and   | inst_or  | inst_xor  |
                          inst_sll_w | inst_srl_w | inst_sra_w;
    wire inst_alu_ri    = inst_addi_w | inst_slti   | inst_sltui |
                          inst_andi   | inst_ori    | inst_xori  |
                          inst_slli_w | inst_srli_w | inst_srai_w;
    wire inst_upper_imm = inst_lu12i_w | inst_pcaddu12i;

    assign can_late_alu = inst_alu_rr | inst_alu_ri | inst_upper_imm;
    assign is_st        = inst_st;

    assign is_mul     = inst_mul_w | inst_mulh_w | inst_mulh_wu;
    assign mul_op[0]  = inst_mul_w;
    assign mul_op[1]  = inst_mulh_w;
    assign mul_op[2]  = inst_mulh_wu;
    assign is_div     = inst_div_w | inst_div_wu | inst_mod_w | inst_mod_wu;
    assign div_op[0]  = inst_div_w;
    assign div_op[1]  = inst_mod_w;
    assign div_op[2]  = inst_div_wu;
    assign div_op[3]  = inst_mod_wu;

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

    assign inst_valid_decode =
        inst_alu_rr | inst_alu_ri | inst_upper_imm |
        is_mul | is_div |
        inst_ld | inst_st |
        inst_cond_br | inst_jirl | inst_b | inst_bl |
        inst_csr | inst_syscall | inst_ertn | inst_break | inst_counter | inst_rdcntid |
        inst_tlbwr | inst_tlbrd | inst_tlbfill | inst_tlbsrch | inst_invtlb;

    assign changes_mmu = inst_tlbwr || inst_tlbrd || inst_tlbfill || inst_invtlb ||
                         (csr_we && (csr_num == 14'h0000 || csr_num == 14'h0018 ||
                                     csr_num == 14'h0180 || csr_num == 14'h0181));

    assign is_serializing =
        is_div || inst_csr || inst_rdcntid || inst_counter ||
        inst_ertn || inst_syscall || inst_break ||
        inst_tlbwr || inst_tlbrd || inst_tlbfill || inst_tlbsrch || inst_invtlb ||
        !inst_valid_decode;

    wire need_ui12 = inst_andi | inst_ori | inst_xori;
    wire need_si20 = inst_lu12i_w | inst_pcaddu12i;
    wire need_si26 = inst_b | inst_bl;
    wire src2_is_4 = inst_jirl | inst_bl;

    assign imm = src2_is_4 ? 32'h4              :
                 need_si20 ? {i20[19:0], 12'b0} :
                 need_ui12 ? {20'b0, i12[11:0]} :
                             {{20{i12[11]}}, i12[11:0]};

    wire [31:0] br_offs   = need_si26 ? {{4{i26[25]}}, i26[25:0], 2'b0} :
                                        {{14{i16[15]}}, i16[15:0], 2'b0};
    wire [31:0] jirl_offs = {{14{i16[15]}}, i16[15:0], 2'b0};

    wire src_reg_is_rd = inst_cond_br | inst_st | inst_csrwr | inst_csrxchg;
    assign src1_is_pc  = inst_jirl | inst_bl | inst_pcaddu12i;
    assign src2_is_imm = inst_slli_w | inst_srli_w | inst_srai_w |
                         inst_addi_w | inst_ld     | inst_st     |
                         inst_lu12i_w| inst_jirl   | inst_bl     |
                         inst_andi   | inst_ori    | inst_xori   |
                         inst_slti   | inst_sltui  | inst_pcaddu12i;

    assign rf_r1_used = inst_alu_rr | inst_alu_ri |
                        is_mul | is_div |
                        inst_ld | inst_st |
                        inst_cond_br | inst_jirl |
                        inst_csrxchg | (inst_invtlb && (invtlb_op >= 5'd4));
    assign rf_r2_used = inst_alu_rr |
                        is_mul | is_div |
                        inst_cond_br | inst_st |
                        inst_csrwr | inst_csrxchg | (inst_invtlb && (invtlb_op >= 5'd5));

    assign res_from_mem = inst_ld;
    assign is_mem       = inst_ld | inst_st;
    assign mem_we_loc   = inst_st_b ? 4'b0001 :
                          inst_st_h ? 4'b0011 :
                          inst_st_w ? 4'b1111 : 4'b0000;
    assign mem_signed   = inst_ld_b | inst_ld_h | inst_ld_w;
    assign mem_re_loc   = (inst_ld_b | inst_ld_bu) ? 4'b0001 :
                          (inst_ld_h | inst_ld_hu) ? 4'b0011 :
                          inst_ld_w                ? 4'b1111 : 4'b0000;

    assign gr_we = inst_alu_rr | inst_alu_ri | inst_upper_imm |
                   is_mul | is_div |
                   inst_ld | inst_jirl | inst_bl | inst_csr | inst_counter | inst_rdcntid;
    assign dest      = inst_bl ? 5'd1 : inst_rdcntid ? rj : rd;
    assign rf_raddr1 = rj;
    assign rf_raddr2 = src_reg_is_rd ? rd : rk;

    wire inst_br_ret   = inst_jirl && (rd == 5'd0) && (rj == 5'd1) && (i16 == 16'd0);
    wire inst_br_icall = inst_jirl && (rd == 5'd1);
    assign br_type     = {inst_bgeu, inst_bltu, inst_bge, inst_blt, inst_bne, inst_beq};
    assign br_uncond   = inst_b | inst_bl | inst_jirl;
    assign br_btype    = inst_br_ret   ? 3'b011 :
                         inst_br_icall ? 3'b101 :
                         inst_bl       ? 3'b010 :
                         inst_jirl     ? 3'b100 :
                         inst_b        ? 3'b001 : 3'b000;
    assign br_is_jirl  = inst_jirl;
    assign br_offs_sel = inst_jirl ? jirl_offs : br_offs;
    assign is_br       = inst_cond_br | br_uncond;
endmodule

// 7-source youngest-wins operand forwarding & late-E2 tag generator:
// Priority: EX1 > EX0 > MEM1 > MEM0 > WB1 > WB0 > RF.
// op_late_tag: 2'b00=ready, 2'b01=from EX0 Load/Late-ALU (MEM0 next cycle),
//              2'b10=from EX1 Load/Late-ALU (MEM1 next cycle).
module id_fwd_sel(
    input  wire        rused,
    input  wire [4:0]  raddr,
    input  wire [31:0] rf_rdata,
    input  wire        mem_ready_go,
    input  wire        ex1_valid,
    input  wire        ex1_gr_we,
    input  wire [4:0]  ex1_dest,
    input  wire        ex1_not_ready,
    input  wire [31:0] ex1_fwd_data,
    input  wire        ex0_valid,
    input  wire        ex0_gr_we,
    input  wire [4:0]  ex0_dest,
    input  wire        ex0_not_ready,
    input  wire        ex0_is_csr,
    input  wire [31:0] ex0_fwd_data,
    input  wire        mem1_valid,
    input  wire        mem1_gr_we,
    input  wire [4:0]  mem1_dest,
    input  wire        mem1_res_from_mem,
    input  wire [31:0] mem1_fwd_data,
    input  wire        mem0_valid,
    input  wire        mem0_gr_we,
    input  wire [4:0]  mem0_dest,
    input  wire        mem0_res_from_mem,
    input  wire        mem0_is_csr,
    input  wire [31:0] mem0_fwd_data,
    input  wire        wb1_valid,
    input  wire        wb1_gr_we,
    input  wire [4:0]  wb1_dest,
    input  wire [31:0] wb1_fwd_data,
    input  wire        wb0_valid,
    input  wire        wb0_gr_we,
    input  wire [4:0]  wb0_dest,
    input  wire [31:0] wb0_fwd_data,
    output wire        op_wait_hard,
    output wire [1:0]  op_late_tag,
    output wire [31:0] op_val
);
    wire active = rused && (raddr != 5'd0);
    wire m_ex1  = active && ex1_valid  && ex1_gr_we  && (raddr == ex1_dest);
    wire m_ex0  = active && ex0_valid  && ex0_gr_we  && (raddr == ex0_dest);
    wire m_mem1 = active && mem1_valid && mem1_gr_we && (raddr == mem1_dest);
    wire m_mem0 = active && mem0_valid && mem0_gr_we && (raddr == mem0_dest);
    wire m_wb1  = active && wb1_valid  && wb1_gr_we  && (raddr == wb1_dest);
    wire m_wb0  = active && wb0_valid  && wb0_gr_we  && (raddr == wb0_dest);

    wire sel_ex1  = m_ex1;
    wire sel_ex0  = !m_ex1 && m_ex0;
    wire sel_mem1 = !m_ex1 && !m_ex0 && m_mem1;
    wire sel_mem0 = !m_ex1 && !m_ex0 && !m_mem1 && m_mem0;
    wire sel_wb1  = !m_ex1 && !m_ex0 && !m_mem1 && !m_mem0 && m_wb1;
    wire sel_wb0  = !m_ex1 && !m_ex0 && !m_mem1 && !m_mem0 && !m_wb1 && m_wb0;
    wire sel_rf   = !(m_ex1 || m_ex0 || m_mem1 || m_mem0 || m_wb1 || m_wb0);

    assign op_wait_hard =
        (sel_ex0  && ex0_is_csr) ||
        (sel_mem1 && mem1_res_from_mem && !mem_ready_go) ||
        (sel_mem0 && ((mem0_res_from_mem && !mem_ready_go) || mem0_is_csr));

    assign op_late_tag =
        (sel_ex1 && ex1_not_ready) ? 2'b10 :
        (sel_ex0 && ex0_not_ready) ? 2'b01 : 2'b00;

    assign op_val =
        ({32{sel_ex1}}  & ex1_fwd_data)  |
        ({32{sel_ex0}}  & ex0_fwd_data)  |
        ({32{sel_mem1}} & mem1_fwd_data) |
        ({32{sel_mem0}} & mem0_fwd_data) |
        ({32{sel_wb1}}  & wb1_fwd_data)  |
        ({32{sel_wb0}}  & wb0_fwd_data)  |
        ({32{sel_rf}}   & rf_rdata);
endmodule

// 2-wide In-Order Issue/Decode Stage with Unified Late-E2 (ALU/BR/StData)
// and Intra-Pair Slot-0 -> Slot-1 E1->E2 Chaining.
module id_stage(
    input  wire        clk,
    input  wire        reset,
    input  wire        pipeline_flush,
    input  wire        has_int,
    input  wire        ex_allowin,
    input  wire        br_mispred_any,
    input  wire        mem_br_mispred,
    input  wire        mem_ready_go,
    input  wire        id_ex_has_late_br,
    input  wire        ex_mem_has_late_br,
    // Dual write ports from WB into 4R2W regfile
    input  wire        rf_we0,
    input  wire [4:0]  rf_waddr0,
    input  wire [31:0] rf_wdata0,
    input  wire        rf_we1,
    input  wire [4:0]  rf_waddr1,
    input  wire [31:0] rf_wdata1,
    // Forwarding inputs from EX (Slot 0 & Slot 1)
    input  wire        id_ex_valid0,
    input  wire        id_ex_gr_we0,
    input  wire [4:0]  id_ex_dest0,
    input  wire        id_ex_res_from_mem0,
    input  wire        id_ex_late_alu0,
    input  wire        id_ex_is_csr0,
    input  wire        id_ex_csr_we0,
    input  wire [13:0] id_ex_csr_num0,
    input  wire [31:0] ex_forward_result0,
    input  wire        id_ex_valid1,
    input  wire        id_ex_gr_we1,
    input  wire [4:0]  id_ex_dest1,
    input  wire        id_ex_res_from_mem1,
    input  wire        id_ex_late_alu1,
    input  wire [31:0] ex_forward_result1,
    // Forwarding inputs from MEM (Slot 0 & Slot 1)
    input  wire        ex_mem_valid0,
    input  wire        ex_mem_gr_we0,
    input  wire [4:0]  ex_mem_dest0,
    input  wire        ex_mem_res_from_mem0,
    input  wire        ex_mem_is_csr0,
    input  wire        ex_mem_csr_we0,
    input  wire [13:0] ex_mem_csr_num0,
    input  wire [31:0] final_result0,
    input  wire        ex_mem_valid1,
    input  wire        ex_mem_gr_we1,
    input  wire [4:0]  ex_mem_dest1,
    input  wire        ex_mem_res_from_mem1,
    input  wire [31:0] final_result1,
    // Forwarding inputs from WB (Slot 0 & Slot 1)
    input  wire        mem_wb_valid0,
    input  wire        mem_wb_gr_we0,
    input  wire [4:0]  mem_wb_dest0,
    input  wire        mem_wb_csr_we0,
    input  wire [13:0] mem_wb_csr_num0,
    input  wire [31:0] wb_result0,
    input  wire        mem_wb_valid1,
    input  wire        mem_wb_gr_we1,
    input  wire [4:0]  mem_wb_dest1,
    input  wire [31:0] wb_result1,
    // Dual-issue IB head inputs from IF
    input  wire        ib_valid0,
    input  wire [31:0] ib_pc0,
    input  wire [31:0] ib_inst0,
    input  wire        ib_pred0_taken,
    input  wire [31:0] ib_pred0_target,
    input  wire [36:0] ib_pred0_meta,
    input  wire [3:0]  ib_fault0,
    input  wire        ib_valid1,
    input  wire [31:0] ib_pc1,
    input  wire [31:0] ib_inst1,
    input  wire        ib_pred1_taken,
    input  wire [31:0] ib_pred1_target,
    input  wire [36:0] ib_pred1_meta,
    input  wire [3:0]  ib_fault1,
    // Pop count to IF Instruction Buffer (0, 1, or 2)
    output wire [1:0]  id_pop_cnt,
    // Slot 0 outputs to EX (full capabilities + Late-E2 metadata)
    output wire        id_to_ex_valid0,
    output wire [31:0] pc_reg0,
    output wire [5:0]  id_br_type0,
    output wire        id_br_uncond0,
    output wire [2:0]  id_br_btype0,
    output wire        id_br_is_jirl0,
    output wire [31:0] id_br_base0,
    output wire [31:0] id_br_offs0,
    output wire        id_pred_taken0,
    output wire [31:0] id_pred_target0,
    output wire [36:0] id_pred_meta0,
    output wire [11:0] alu_op0,
    output wire        id_src1_is_pc0,
    output wire        id_src2_is_imm0,
    output wire        id_late_alu0,
    output wire        id_late_br0,
    output wire        id_late_st_data0,
    output wire [1:0]  id_rj_tag0,
    output wire [1:0]  id_rkd_tag0,
    output wire [2:0]  mul_op0,
    output wire [3:0]  div_op0,
    output wire        res_from_mem0,
    output wire        gr_we0,
    output wire [4:0]  dest0,
    output wire [31:0] rkd_value0,
    output wire        is_mul0,
    output wire        is_div0,
    output wire        inst_syscall0,
    output wire        inst_ertn0,
    output wire        inst_csr0,
    output wire [13:0] id_csr_num0,
    output wire        id_csr_we0,
    output wire [31:0] id_csr_wmask0,
    output wire [31:0] id_csr_wvalue0,
    output wire        inst_rdcntvh_w0,
    output wire        inst_rdcntid0,
    output wire        inst_counter0,
    output wire        id_exception0,
    output wire [5:0]  id_ecode0,
    output wire [31:0] alu_src1_0,
    output wire [31:0] alu_src2_0,
    output wire [32:0] mul_src1_0,
    output wire [32:0] mul_src2_0,
    output wire [32:0] div_src1_0,
    output wire [32:0] div_src2_0,
    output wire [3:0]  mem_we_loc0,
    output wire        mem_signed0,
    output wire [3:0]  mem_re_loc0,
    output wire        id_refetch0,
    output wire        inst_tlbwr0,
    output wire        inst_invtlb0,
    output wire [4:0]  id_invtlb_op0,
    output wire        inst_tlbsrch0,
    output wire        inst_tlbfill0,
    output wire        inst_tlbrd0,
    // Slot 1 outputs to EX (non-serializing + Late-E2 metadata)
    output wire        id_to_ex_valid1,
    output wire [31:0] pc_reg1,
    output wire [5:0]  id_br_type1,
    output wire        id_br_uncond1,
    output wire [2:0]  id_br_btype1,
    output wire        id_br_is_jirl1,
    output wire [31:0] id_br_base1,
    output wire [31:0] id_br_offs1,
    output wire        id_pred_taken1,
    output wire [31:0] id_pred_target1,
    output wire [36:0] id_pred_meta1,
    output wire [11:0] alu_op1,
    output wire        id_src1_is_pc1,
    output wire        id_src2_is_imm1,
    output wire        id_late_alu1,
    output wire        id_late_br1,
    output wire        id_late_st_data1,
    output wire [1:0]  id_rj_tag1,
    output wire [1:0]  id_rkd_tag1,
    output wire [2:0]  mul_op1,
    output wire        res_from_mem1,
    output wire        gr_we1,
    output wire [4:0]  dest1,
    output wire [31:0] rkd_value1,
    output wire        is_mul1,
    output wire [31:0] alu_src1_1,
    output wire [31:0] alu_src2_1,
    output wire [32:0] mul_src1_1,
    output wire [32:0] mul_src2_1,
    output wire [3:0]  mem_we_loc1,
    output wire        mem_signed1,
    output wire [3:0]  mem_re_loc1
);

function irq_control_csr;
    input [13:0] num;
    begin
        irq_control_csr = (num == 14'h0000) || (num == 14'h0004) ||
                          (num == 14'h0005) || (num == 14'h0041) || (num == 14'h0044);
    end
endfunction

// --- Slot 0 & Slot 1 combinational decoders ---
wire [4:0]  s0_raddr1, s0_raddr2, s1_raddr1, s1_raddr2;
wire        s0_r1_used, s0_r2_used, s1_r1_used, s1_r2_used;
wire [31:0] s0_imm, s1_imm;
wire        s0_can_late_alu, s1_can_late_alu;
wire        s0_is_st, s1_is_st;
wire        s0_is_mem, s1_is_mem;
wire        s0_is_br, s1_is_br;
wire        s0_break, s0_csrwr, s0_csrxchg, s0_valid_decode, s0_changes_mmu, s0_serializing;
wire        s1_syscall, s1_break, s1_valid_decode, s1_serializing;

inst_decoder u_dec_s0 (
    .inst             (ib_inst0       ),
    .rf_raddr1        (s0_raddr1      ),
    .rf_raddr2        (s0_raddr2      ),
    .rf_r1_used       (s0_r1_used     ),
    .rf_r2_used       (s0_r2_used     ),
    .dest             (dest0          ),
    .gr_we            (gr_we0         ),
    .alu_op           (alu_op0        ),
    .src1_is_pc       (id_src1_is_pc0 ),
    .src2_is_imm      (id_src2_is_imm0),
    .imm              (s0_imm         ),
    .can_late_alu     (s0_can_late_alu),
    .mul_op           (mul_op0        ),
    .is_mul           (is_mul0        ),
    .div_op           (div_op0        ),
    .is_div           (is_div0        ),
    .res_from_mem     (res_from_mem0  ),
    .mem_we_loc       (mem_we_loc0    ),
    .mem_signed       (mem_signed0    ),
    .mem_re_loc       (mem_re_loc0    ),
    .is_st            (s0_is_st       ),
    .is_mem           (s0_is_mem      ),
    .br_type          (id_br_type0    ),
    .br_uncond        (id_br_uncond0  ),
    .br_btype         (id_br_btype0   ),
    .br_is_jirl       (id_br_is_jirl0 ),
    .br_offs_sel      (id_br_offs0    ),
    .is_br            (s0_is_br       ),
    .inst_syscall     (inst_syscall0  ),
    .inst_break       (s0_break       ),
    .inst_ertn        (inst_ertn0     ),
    .inst_csr         (inst_csr0      ),
    .csr_num          (id_csr_num0    ),
    .csr_we           (id_csr_we0     ),
    .inst_csrwr       (s0_csrwr       ),
    .inst_csrxchg     (s0_csrxchg     ),
    .inst_rdcntvh_w   (inst_rdcntvh_w0),
    .inst_rdcntid     (inst_rdcntid0  ),
    .inst_counter     (inst_counter0  ),
    .inst_tlbwr       (inst_tlbwr0    ),
    .inst_tlbrd       (inst_tlbrd0    ),
    .inst_tlbfill     (inst_tlbfill0  ),
    .inst_tlbsrch     (inst_tlbsrch0  ),
    .inst_invtlb      (inst_invtlb0   ),
    .invtlb_op        (id_invtlb_op0  ),
    .inst_valid_decode(s0_valid_decode),
    .changes_mmu      (s0_changes_mmu ),
    .is_serializing   (s0_serializing )
);

inst_decoder u_dec_s1 (
    .inst             (ib_inst1       ),
    .rf_raddr1        (s1_raddr1      ),
    .rf_raddr2        (s1_raddr2      ),
    .rf_r1_used       (s1_r1_used     ),
    .rf_r2_used       (s1_r2_used     ),
    .dest             (dest1          ),
    .gr_we            (gr_we1         ),
    .alu_op           (alu_op1        ),
    .src1_is_pc       (id_src1_is_pc1 ),
    .src2_is_imm      (id_src2_is_imm1),
    .imm              (s1_imm         ),
    .can_late_alu     (s1_can_late_alu),
    .mul_op           (mul_op1        ),
    .is_mul           (is_mul1        ),
    .div_op           (               ),
    .is_div           (               ),
    .res_from_mem     (res_from_mem1  ),
    .mem_we_loc       (mem_we_loc1    ),
    .mem_signed       (mem_signed1    ),
    .mem_re_loc       (mem_re_loc1    ),
    .is_st            (s1_is_st       ),
    .is_mem           (s1_is_mem      ),
    .br_type          (id_br_type1    ),
    .br_uncond        (id_br_uncond1  ),
    .br_btype         (id_br_btype1   ),
    .br_is_jirl       (id_br_is_jirl1 ),
    .br_offs_sel      (id_br_offs1    ),
    .is_br            (s1_is_br       ),
    .inst_syscall     (s1_syscall     ),
    .inst_break       (s1_break       ),
    .inst_ertn        (               ),
    .inst_csr         (               ),
    .csr_num          (               ),
    .csr_we           (               ),
    .inst_csrwr       (               ),
    .inst_csrxchg     (               ),
    .inst_rdcntvh_w   (               ),
    .inst_rdcntid     (               ),
    .inst_counter     (               ),
    .inst_tlbwr       (               ),
    .inst_tlbrd       (               ),
    .inst_tlbfill     (               ),
    .inst_tlbsrch     (               ),
    .inst_invtlb      (               ),
    .invtlb_op        (               ),
    .inst_valid_decode(s1_valid_decode),
    .changes_mmu      (               ),
    .is_serializing   (s1_serializing )
);

// --- 4R2W Architectural Register File ---
wire [31:0] rf_rdata1, rf_rdata2, rf_rdata3, rf_rdata4;
regfile u_regfile (
    .clk    (clk      ),
    .raddr1 (s0_raddr1), .rdata1 (rf_rdata1),
    .raddr2 (s0_raddr2), .rdata2 (rf_rdata2),
    .raddr3 (s1_raddr1), .rdata3 (rf_rdata3),
    .raddr4 (s1_raddr2), .rdata4 (rf_rdata4),
    .we0    (rf_we0   ), .waddr0 (rf_waddr0), .wdata0 (rf_wdata0),
    .we1    (rf_we1   ), .waddr1 (rf_waddr1), .wdata1 (rf_wdata1)
);

// --- 7-source youngest-wins forwarding + Late-E2 dependency tags ---
wire        ex0_not_ready = id_ex_res_from_mem0 || id_ex_late_alu0;
wire        ex1_not_ready = id_ex_res_from_mem1 || id_ex_late_alu1;
wire        s0_rj_hard, s0_rkd_hard, s1_rj_hard, s1_rkd_hard;
wire [1:0]  s0_rj_tag, s0_rkd_tag, s1_rj_tag_base, s1_rkd_tag_base;
wire [31:0] rj_value0, rj_value1;

id_fwd_sel u_fwd_s0_rj (
    .rused(s0_r1_used), .raddr(s0_raddr1), .rf_rdata(rf_rdata1), .mem_ready_go(mem_ready_go),
    .ex1_valid(id_ex_valid1), .ex1_gr_we(id_ex_gr_we1), .ex1_dest(id_ex_dest1),
    .ex1_not_ready(ex1_not_ready), .ex1_fwd_data(ex_forward_result1),
    .ex0_valid(id_ex_valid0), .ex0_gr_we(id_ex_gr_we0), .ex0_dest(id_ex_dest0),
    .ex0_not_ready(ex0_not_ready), .ex0_is_csr(id_ex_is_csr0), .ex0_fwd_data(ex_forward_result0),
    .mem1_valid(ex_mem_valid1), .mem1_gr_we(ex_mem_gr_we1), .mem1_dest(ex_mem_dest1),
    .mem1_res_from_mem(ex_mem_res_from_mem1), .mem1_fwd_data(final_result1),
    .mem0_valid(ex_mem_valid0), .mem0_gr_we(ex_mem_gr_we0), .mem0_dest(ex_mem_dest0),
    .mem0_res_from_mem(ex_mem_res_from_mem0), .mem0_is_csr(ex_mem_is_csr0), .mem0_fwd_data(final_result0),
    .wb1_valid(mem_wb_valid1), .wb1_gr_we(mem_wb_gr_we1), .wb1_dest(mem_wb_dest1), .wb1_fwd_data(wb_result1),
    .wb0_valid(mem_wb_valid0), .wb0_gr_we(mem_wb_gr_we0), .wb0_dest(mem_wb_dest0), .wb0_fwd_data(wb_result0),
    .op_wait_hard(s0_rj_hard), .op_late_tag(s0_rj_tag), .op_val(rj_value0)
);

id_fwd_sel u_fwd_s0_rkd (
    .rused(s0_r2_used), .raddr(s0_raddr2), .rf_rdata(rf_rdata2), .mem_ready_go(mem_ready_go),
    .ex1_valid(id_ex_valid1), .ex1_gr_we(id_ex_gr_we1), .ex1_dest(id_ex_dest1),
    .ex1_not_ready(ex1_not_ready), .ex1_fwd_data(ex_forward_result1),
    .ex0_valid(id_ex_valid0), .ex0_gr_we(id_ex_gr_we0), .ex0_dest(id_ex_dest0),
    .ex0_not_ready(ex0_not_ready), .ex0_is_csr(id_ex_is_csr0), .ex0_fwd_data(ex_forward_result0),
    .mem1_valid(ex_mem_valid1), .mem1_gr_we(ex_mem_gr_we1), .mem1_dest(ex_mem_dest1),
    .mem1_res_from_mem(ex_mem_res_from_mem1), .mem1_fwd_data(final_result1),
    .mem0_valid(ex_mem_valid0), .mem0_gr_we(ex_mem_gr_we0), .mem0_dest(ex_mem_dest0),
    .mem0_res_from_mem(ex_mem_res_from_mem0), .mem0_is_csr(ex_mem_is_csr0), .mem0_fwd_data(final_result0),
    .wb1_valid(mem_wb_valid1), .wb1_gr_we(mem_wb_gr_we1), .wb1_dest(mem_wb_dest1), .wb1_fwd_data(wb_result1),
    .wb0_valid(mem_wb_valid0), .wb0_gr_we(mem_wb_gr_we0), .wb0_dest(mem_wb_dest0), .wb0_fwd_data(wb_result0),
    .op_wait_hard(s0_rkd_hard), .op_late_tag(s0_rkd_tag), .op_val(rkd_value0)
);

id_fwd_sel u_fwd_s1_rj (
    .rused(s1_r1_used), .raddr(s1_raddr1), .rf_rdata(rf_rdata3), .mem_ready_go(mem_ready_go),
    .ex1_valid(id_ex_valid1), .ex1_gr_we(id_ex_gr_we1), .ex1_dest(id_ex_dest1),
    .ex1_not_ready(ex1_not_ready), .ex1_fwd_data(ex_forward_result1),
    .ex0_valid(id_ex_valid0), .ex0_gr_we(id_ex_gr_we0), .ex0_dest(id_ex_dest0),
    .ex0_not_ready(ex0_not_ready), .ex0_is_csr(id_ex_is_csr0), .ex0_fwd_data(ex_forward_result0),
    .mem1_valid(ex_mem_valid1), .mem1_gr_we(ex_mem_gr_we1), .mem1_dest(ex_mem_dest1),
    .mem1_res_from_mem(ex_mem_res_from_mem1), .mem1_fwd_data(final_result1),
    .mem0_valid(ex_mem_valid0), .mem0_gr_we(ex_mem_gr_we0), .mem0_dest(ex_mem_dest0),
    .mem0_res_from_mem(ex_mem_res_from_mem0), .mem0_is_csr(ex_mem_is_csr0), .mem0_fwd_data(final_result0),
    .wb1_valid(mem_wb_valid1), .wb1_gr_we(mem_wb_gr_we1), .wb1_dest(mem_wb_dest1), .wb1_fwd_data(wb_result1),
    .wb0_valid(mem_wb_valid0), .wb0_gr_we(mem_wb_gr_we0), .wb0_dest(mem_wb_dest0), .wb0_fwd_data(wb_result0),
    .op_wait_hard(s1_rj_hard), .op_late_tag(s1_rj_tag_base), .op_val(rj_value1)
);

id_fwd_sel u_fwd_s1_rkd (
    .rused(s1_r2_used), .raddr(s1_raddr2), .rf_rdata(rf_rdata4), .mem_ready_go(mem_ready_go),
    .ex1_valid(id_ex_valid1), .ex1_gr_we(id_ex_gr_we1), .ex1_dest(id_ex_dest1),
    .ex1_not_ready(ex1_not_ready), .ex1_fwd_data(ex_forward_result1),
    .ex0_valid(id_ex_valid0), .ex0_gr_we(id_ex_gr_we0), .ex0_dest(id_ex_dest0),
    .ex0_not_ready(ex0_not_ready), .ex0_is_csr(id_ex_is_csr0), .ex0_fwd_data(ex_forward_result0),
    .mem1_valid(ex_mem_valid1), .mem1_gr_we(ex_mem_gr_we1), .mem1_dest(ex_mem_dest1),
    .mem1_res_from_mem(ex_mem_res_from_mem1), .mem1_fwd_data(final_result1),
    .mem0_valid(ex_mem_valid0), .mem0_gr_we(ex_mem_gr_we0), .mem0_dest(ex_mem_dest0),
    .mem0_res_from_mem(ex_mem_res_from_mem0), .mem0_is_csr(ex_mem_is_csr0), .mem0_fwd_data(final_result0),
    .wb1_valid(mem_wb_valid1), .wb1_gr_we(mem_wb_gr_we1), .wb1_dest(mem_wb_dest1), .wb1_fwd_data(wb_result1),
    .wb0_valid(mem_wb_valid0), .wb0_gr_we(mem_wb_gr_we0), .wb0_dest(mem_wb_dest0), .wb0_fwd_data(wb_result0),
    .op_wait_hard(s1_rkd_hard), .op_late_tag(s1_rkd_tag_base), .op_val(rkd_value1)
);

// --- Exceptions, MMU refetch, and IRQ-CSR serialization ---
wire s0_adef = ib_fault0[0];
wire s0_tlbr = ib_fault0[1];
wire s0_pif  = ib_fault0[2];
wire s0_ppi  = ib_fault0[3];

assign id_exception0 = has_int || s0_adef || s0_tlbr || s0_pif || s0_ppi ||
                       inst_syscall0 || s0_break || !s0_valid_decode;
assign id_ecode0 = has_int       ? 6'h00 :
                   s0_adef       ? 6'h08 :
                   s0_tlbr       ? 6'h3f :
                   s0_pif        ? 6'h03 :
                   s0_ppi        ? 6'h07 :
                   inst_syscall0 ? 6'h0b :
                   s0_break      ? 6'h0c :
                                   6'h0d;

wire s1_id_exception = (|ib_fault1) || s1_syscall || s1_break || !s1_valid_decode;

reg refetch_pending;
assign id_refetch0 = ib_valid0 && refetch_pending;

wire irq_csr_wait =
    (id_ex_valid0  && id_ex_csr_we0  && irq_control_csr(id_ex_csr_num0)) ||
    (ex_mem_valid0 && ex_mem_csr_we0 && irq_control_csr(ex_mem_csr_num0)) ||
    (mem_wb_valid0 && mem_wb_csr_we0 && irq_control_csr(mem_wb_csr_num0));

// --- Slot 0 Late-E2 Classification ---
wire s0_is_br_or_pred = s0_is_br || ib_pred0_taken;
wire s0_need_late     = (s0_rj_tag != 2'b00) || (s0_rkd_tag != 2'b00);
wire force_late_br    = id_ex_has_late_br || ex_mem_has_late_br;

assign id_late_alu0     = s0_can_late_alu && s0_need_late && !id_exception0 && !id_refetch0;
wire   s0_late_br_dep   = s0_is_br && s0_need_late && !id_exception0 && !id_refetch0;
assign id_late_br0      = s0_late_br_dep || (s0_is_br_or_pred && force_late_br && !id_exception0 && !id_refetch0);
assign id_late_st_data0 = s0_is_st && (s0_rj_tag == 2'b00) && (s0_rkd_tag != 2'b00) && !id_exception0 && !id_refetch0;

wire s0_late_ok  = !s0_need_late || id_late_alu0 || s0_late_br_dep || id_late_st_data0;
wire s0_ready_go = id_refetch0 || (!s0_rj_hard && !s0_rkd_hard && !irq_csr_wait && s0_late_ok);

assign id_rj_tag0  = s0_rj_tag;
assign id_rkd_tag0 = s0_rkd_tag;

// --- Slot 1 Late-E2 + Intra-Pair Slot-0 -> Slot-1 Chaining ---
wire s1_is_br_or_pred = s1_is_br || ib_pred1_taken;
wire s0_e1_ready_prod = gr_we0 && (dest0 != 5'd0) && !res_from_mem0 && !id_late_alu0 &&
                        !s0_serializing && !id_exception0 && !id_refetch0;
wire s1_rj_from_s0    = s1_r1_used && gr_we0 && (dest0 != 5'd0) && (s1_raddr1 == dest0);
wire s1_rkd_from_s0   = s1_r2_used && gr_we0 && (dest0 != 5'd0) && (s1_raddr2 == dest0);

wire [1:0] s1_rj_eff_tag   = s1_rj_from_s0  ? 2'b11 : s1_rj_tag_base;
wire [1:0] s1_rkd_eff_tag  = s1_rkd_from_s0 ? 2'b11 : s1_rkd_tag_base;
wire       s1_rj_hard_eff  = s1_rj_from_s0  ? !s0_e1_ready_prod : s1_rj_hard;
wire       s1_rkd_hard_eff = s1_rkd_from_s0 ? !s0_e1_ready_prod : s1_rkd_hard;

wire s1_need_late       = (s1_rj_eff_tag != 2'b00) || (s1_rkd_eff_tag != 2'b00);
assign id_late_alu1     = s1_can_late_alu && s1_need_late;
wire   s1_late_br_dep   = s1_is_br && s1_need_late;
assign id_late_br1      = s1_late_br_dep || (s1_is_br_or_pred && (force_late_br || s0_is_mem));
assign id_late_st_data1 = s1_is_st && (s1_rj_eff_tag == 2'b00) && (s1_rkd_eff_tag != 2'b00);

wire s1_late_ok = !s1_rj_hard_eff && !s1_rkd_hard_eff &&
                  (!s1_need_late || id_late_alu1 || s1_late_br_dep || id_late_st_data1);

assign id_rj_tag1  = s1_rj_eff_tag;
assign id_rkd_tag1 = s1_rkd_eff_tag;

wire s1_can_issue =
    ib_valid1 &&
    !refetch_pending &&
    !id_exception0 && !s0_serializing &&
    !s1_id_exception && !s1_serializing &&
    s1_late_ok &&
    !(s0_is_st && s1_is_st) &&
    !(is_mul0 && is_mul1) &&
    !(s0_is_br_or_pred && s1_is_br_or_pred) &&
    !(id_late_br0 && s1_is_mem);

assign id_to_ex_valid0 = ib_valid0 && s0_ready_go && !pipeline_flush && !br_mispred_any;
assign id_to_ex_valid1 = id_to_ex_valid0 && s1_can_issue;

wire s0_fire = id_to_ex_valid0 && ex_allowin;
wire s1_fire = id_to_ex_valid1 && ex_allowin;
assign id_pop_cnt = s1_fire ? 2'd2 : s0_fire ? 2'd1 : 2'd0;

always @(posedge clk) begin
    if (reset || pipeline_flush || mem_br_mispred)
        refetch_pending <= 1'b0;
    else if (s0_fire && !id_refetch0 && !id_exception0 && s0_changes_mmu)
        refetch_pending <= 1'b1;
end

// --- Operand outputs for Slot 0 & Slot 1 ---
assign pc_reg0         = ib_pc0;
assign id_pred_taken0  = ib_pred0_taken;
assign id_pred_target0 = ib_pred0_target;
assign id_pred_meta0   = ib_pred0_meta;
assign id_br_base0     = id_br_is_jirl0 ? rj_value0 : ib_pc0;
assign id_csr_wmask0   = {32{s0_csrwr}} | ({32{s0_csrxchg}} & rj_value0);
assign id_csr_wvalue0  = rkd_value0;
assign alu_src1_0      = id_src1_is_pc0  ? ib_pc0 : rj_value0;
assign alu_src2_0      = id_src2_is_imm0 ? s0_imm : rkd_value0;
assign mul_src1_0      = mul_op0[1] ? {rj_value0[31], rj_value0} : {1'b0, rj_value0};
assign mul_src2_0      = mul_op0[1] ? {rkd_value0[31], rkd_value0} : {1'b0, rkd_value0};
assign div_src1_0      = (div_op0[0] | div_op0[1]) ? {rj_value0[31], rj_value0} : {1'b0, rj_value0};
assign div_src2_0      = (div_op0[0] | div_op0[1]) ? {rkd_value0[31], rkd_value0} : {1'b0, rkd_value0};

assign pc_reg1         = ib_pc1;
assign id_pred_taken1  = ib_pred1_taken;
assign id_pred_target1 = ib_pred1_target;
assign id_pred_meta1   = ib_pred1_meta;
assign id_br_base1     = id_br_is_jirl1 ? rj_value1 : ib_pc1;
assign alu_src1_1      = id_src1_is_pc1  ? ib_pc1 : rj_value1;
assign alu_src2_1      = id_src2_is_imm1 ? s1_imm : rkd_value1;
assign mul_src1_1      = mul_op1[1] ? {rj_value1[31], rj_value1} : {1'b0, rj_value1};
assign mul_src2_1      = mul_op1[1] ? {rkd_value1[31], rkd_value1} : {1'b0, rkd_value1};

endmodule
