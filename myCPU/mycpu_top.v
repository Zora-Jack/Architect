module mycpu_top(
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




wire        br_taken;
wire [31:0] br_target;
wire [31:0] Inst;
reg  [31:0] pc;

wire [11:0] alu_op;
wire [2:0]  mul_op;
wire [3:0]  div_op;
wire        src1_is_pc;
wire        src2_is_imm;
wire        res_from_mem;
wire        dst_is_r1;
wire        gr_we;
wire        src_reg_is_rd;
wire [4: 0] dest;
wire [31:0] rj_value;
wire [31:0] rkd_value;
wire [31:0] imm;
wire [31:0] br_offs;
wire [31:0] jirl_offs;
wire [31:0] br_rj_value;
wire [31:0] br_rkd_value;


wire [ 5:0] op_31_26;
wire [ 3:0] op_25_22;
wire [ 1:0] op_21_20;
wire [ 4:0] op_19_15;
wire [ 4:0] rd;
wire [ 4:0] rj;
wire [ 4:0] rk;
wire [11:0] i12;
wire [19:0] i20;
wire [15:0] i16;
wire [25:0] i26;

wire [63:0] op_31_26_d;
wire [15:0] op_25_22_d;
wire [ 3:0] op_21_20_d;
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
wire        is_mul;
wire        inst_div_w;
wire        inst_mod_w;
wire        inst_div_wu;
wire        inst_mod_wu;
wire        is_div;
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
wire        inst_cond_br;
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
wire        inst_syscall;
wire        inst_ertn;
wire        inst_csr;
wire [13:0] id_csr_num;
wire        id_csr_we;
wire [31:0] id_csr_wmask;
wire [31:0] id_csr_wvalue;
wire [31:0] csr_rvalue;
wire        wb_csr_we;
wire        wb_ex;
wire        ertn_flush;
wire [31:0] wb_result;
wire        csr_result_wait;
wire [31:0] ex_entry;
wire [31:0] ertn_entry;
wire        pipeline_flush;
wire [31:0] redirect_pc;
wire        mem_redirect_pending;
wire        ex_store_allowed;
wire        ex_is_mem;
wire        mem_load_wait;
wire        data_addr_fire;
wire        inst_break;
wire        inst_rdcntvl_w;
wire        inst_rdcntvh_w;
wire        inst_rdcntid;
wire        inst_counter;
wire        has_int;
wire [1:0]  current_plv;
reg         id_adef;
wire        id_exception;
wire [5:0]  id_ecode;
wire        irq_csr_wait;
wire        ex_ale;
wire        ex_exception;
wire [5:0]  ex_ecode;
wire [5:0]  wb_ecode;
wire [31:0] ex_forward_result;
reg [63:0]  stable_counter;

always @(posedge clk) begin
    if (reset)
        stable_counter <= 64'b0;
    else
        stable_counter <= stable_counter + 64'd1;
end

// 控制中断状态的 CSR 提交后，下一条指令才采样中断请求。
function irq_control_csr;
    input [13:0] num;
    begin
        irq_control_csr = num == 14'h0000 || num == 14'h0004 ||
                          num == 14'h0005 || num == 14'h0041 || num == 14'h0044;
    end
endfunction

wire        fetch_ready_go;
wire        fetch_allowin;
wire        fetch_redirect;
wire        fetch_can_issue;
wire        inst_addr_fire;

reg         fetch_discard;
wire        id_allowin;
wire        id_ready_go;

wire        id_to_ex_valid;
wire        ex_allowin;
wire        ex_ready_go;

wire        ex_to_mem_valid;
wire        mem_allowin;
wire        mem_ready_go;

wire        mem_to_wb_valid;
wire        wb_allowin;

wire        need_ui5;
wire        need_ui12;
wire        need_si12;
wire        need_si20;
wire        need_si26;
wire        src2_is_4;

wire [ 4:0] rf_raddr1;
wire [31:0] rf_rdata1;
wire [ 4:0] rf_raddr2;
wire [31:0] rf_rdata2;
wire        rf_we   ;
wire [ 4:0] rf_waddr;
wire [31:0] rf_wdata;
wire rf_r1_used;
wire rf_r2_used;
wire stall_ex;
wire stall_mem;
wire stall_wb;
wire stall;

wire forward_ex_rj;
wire forward_ex_rkd;
wire forward_mem_rj;
wire forward_mem_rkd;
wire forward_wb_rj;
wire forward_wb_rkd;
wire rj_sel_ex_div;
wire rj_sel_ex_alu;
wire rj_sel_mem;
wire rj_sel_wb;
wire rj_sel_rf;
wire rkd_sel_ex_div;
wire rkd_sel_ex_alu;
wire rkd_sel_mem;
wire rkd_sel_wb;
wire rkd_sel_rf;
reg [31:0] mem_wb_final_result;

wire [31:0] alu_src1   ;
wire [31:0] alu_src2   ;
wire [31:0] alu_result ;

wire [32:0] mul_src1   ;
wire [32:0] mul_src2   ;
wire [65:0] mul_product;
wire [31:0] mul_result ;

wire [32:0] div_src1   ;
wire [32:0] div_src2   ;
wire [79:0] div_product;
wire [31:0] div_result ;

wire [31:0] op_result  ;


/* answer
 * bug：final_result未定义
 */
wire [31:0] final_result;


reg [31:0] pc_reg;
reg [31:0] fetch_pc;
reg [31:0] fetch_buf_inst;
reg [31:0] fetch_buf_pc;
reg fetch_adef;
reg fetch_buf_adef;
reg [31:0] if_id_inst;
reg fetch_pending;
reg fetch_buf_valid;
reg if_id_valid;
reg id_ex_is_mul;
reg id_ex_is_div;

wire fetch_fire;
wire pre_if_adef;

// ADEF 仍生成流水项，但不访问指令 RAM。
assign fetch_fire = inst_addr_fire || (fetch_can_issue && pre_if_adef);
assign pre_if_adef = (inst_sram_addr[1:0] != 2'b0);
assign inst_sram_req = fetch_can_issue && !pre_if_adef;
assign inst_sram_wr = 1'b0;
assign inst_sram_size = 2'b10;
assign inst_sram_wstrb = 4'b0000;
assign inst_sram_addr  = br_taken ? br_target:pc;
assign inst_sram_wdata = 32'b0;
assign inst_addr_fire  = inst_sram_req && inst_sram_addr_ok;
assign Inst            = if_id_inst;


assign fetch_redirect = pipeline_flush || br_taken;
assign fetch_ready_go = !fetch_discard && (fetch_adef || fetch_buf_valid || inst_sram_data_ok);

assign fetch_allowin  = !fetch_pending || (fetch_ready_go && id_allowin);
assign fetch_can_issue = !reset && !stall && !pipeline_flush 
                            && !fetch_discard && fetch_allowin;
always @(posedge clk) begin
    if (reset) begin
        pc            <= 32'h1c000000;
        fetch_pending <= 1'b0;
        fetch_pc      <= 32'b0;
        fetch_adef    <= 1'b0;
        fetch_discard <= 1'b0;
    end
    else begin
        if (pipeline_flush)
            pc <= redirect_pc;
        else if (fetch_fire)
            pc <= inst_sram_addr + 32'd4;
        else if (br_taken)
            pc <= br_target;

        if (pipeline_flush)
            fetch_pending <= 1'b0;
        else if (br_taken)
            fetch_pending <= fetch_fire;
        else if (fetch_allowin)
            fetch_pending <= fetch_fire;
        
        if (fetch_fire)begin
            fetch_pc <= inst_sram_addr;
            fetch_adef <= pre_if_adef;
        end

        if (inst_sram_data_ok)
            fetch_discard <= 1'b0;
        else if(fetch_redirect && fetch_pending && !fetch_adef && !fetch_buf_valid)
            fetch_discard <= 1'b1;

    end
end

always @(posedge clk) begin
    if (reset || fetch_redirect) begin
        fetch_buf_valid <= 1'b0;
    end
    else if (id_allowin) begin
        fetch_buf_valid <= 1'b0;
    end
    else if (fetch_pending
            && fetch_ready_go
            && !fetch_buf_valid) begin
        fetch_buf_valid <= 1'b1;
        fetch_buf_inst  <= fetch_adef ? 32'b0 : inst_sram_rdata;
        fetch_buf_pc    <= fetch_pc;
        fetch_buf_adef  <= fetch_adef;
    end
end

always @(posedge clk) begin
    if (reset || fetch_redirect) begin
        if_id_valid <= 1'b0;
        id_adef <= 1'b0;
    end
    else if (id_allowin) begin
        if_id_valid <= fetch_pending && fetch_ready_go;

        if (fetch_pending && fetch_ready_go) begin
            if (fetch_buf_valid)begin
                if_id_inst <= fetch_buf_inst;
                pc_reg     <= fetch_buf_pc;
                id_adef    <= fetch_buf_adef;
            end
            else begin
                if_id_inst <= fetch_adef ? 32'b0 : inst_sram_rdata;
                pc_reg     <= fetch_pc;
                id_adef    <= fetch_adef;
            end
        end
        else begin
            id_adef        <= 1'b0;
        end
        
    end
end


reg id_ex_res_from_mem;
reg ex_mem_res_from_mem;
reg [31:0] ex_mem_op_result;
assign id_ready_go = !(stall_ex && (id_ex_res_from_mem||id_ex_is_mul))
                     && !mem_load_wait && !br_load_wait && !csr_result_wait && !irq_csr_wait;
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
assign inst_break = Inst[31:15] == 17'h00054;
// rdcntid 与 rdcntvl.w 共用操作码，目的寄存器位于 rj。
assign inst_rdcntid = Inst[31:10] == 22'h000018 && rd == 5'b0;
assign inst_rdcntvl_w = Inst[31:10] == 22'h000018 && rj == 5'b0 && rd != 5'b0;
assign inst_rdcntvh_w = Inst[31:10] == 22'h000019 && rj == 5'b0;
assign inst_counter = inst_rdcntvl_w || inst_rdcntvh_w;

assign id_exception = has_int || id_adef || inst_syscall || inst_break || !inst_valid_decode;
assign id_ecode = has_int ? 6'h00 :
                  id_adef ? 6'h08 :
                  inst_syscall ? 6'h0b :
                  inst_break ? 6'h0c : 6'h0d;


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
    inst_csr | inst_syscall | inst_ertn | inst_break | inst_counter | inst_rdcntid;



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
    inst_csrxchg;

assign rf_r2_used =
    inst_alu_rr |
    is_mul | is_div |
    inst_cond_br | inst_st|
    inst_csrwr | inst_csrxchg;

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


wire rj_eq_rd;
wire rj_l_rd;
wire rj_ge_rd;
wire rj_lu_rd;
wire rj_geu_rd;
assign rj_eq_rd = (br_rj_value == br_rkd_value);
assign rj_lu_rd = (br_rj_value < br_rkd_value);
// Signed ordering differs from unsigned ordering only when signs differ.
assign rj_l_rd = (br_rj_value[31] ^ br_rkd_value[31])
              ? br_rj_value[31]
              : rj_lu_rd;
assign rj_ge_rd  = ~rj_l_rd;
assign rj_geu_rd = ~rj_lu_rd;
assign br_taken = (   inst_beq  &&  rj_eq_rd
                   || inst_bne  && !rj_eq_rd
                   || inst_blt  &&  rj_l_rd
                   || inst_bge  &&  rj_ge_rd
                   || inst_bltu &&  rj_lu_rd
                   || inst_bgeu &&  rj_geu_rd
                   || inst_jirl
                   || inst_bl
                   || inst_b
) && id_to_ex_valid && ex_allowin && !id_exception;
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
reg id_ex_gr_we;
reg [4:0] id_ex_dest;
reg [31:0] id_ex_pc;
reg id_ex_valid;

reg        id_ex_is_csr;
reg        id_ex_csr_we;
reg [13:0] id_ex_csr_num;
reg [31:0] id_ex_csr_wmask;
reg [31:0] id_ex_csr_wvalue;
reg        id_ex_syscall;
reg        id_ex_ertn;
reg        id_ex_exception;
reg [5:0]  id_ex_ecode;
reg        id_ex_is_counter;
reg [31:0] id_ex_counter_value;

wire div_start;
wire div_done;
wire div_wait;
reg div_sent;
reg div_result_valid;
reg [31:0] div_result_buf;
wire [3:0] mem_we_loc;
wire mem_signed;
wire [3:0] mem_re_loc;
assign mem_we_loc = inst_st_b?4'b0001:
                inst_st_h?4'b0011:
                inst_st_w?4'b1111:4'b0;
assign mem_signed = inst_ld_b | inst_ld_h | inst_ld_w;
assign mem_re_loc = (inst_ld_b|inst_ld_bu)?4'b0001:
                    (inst_ld_h|inst_ld_hu)?4'b0011:
                    inst_ld_w?4'b1111:4'b0000;

reg id_ex_mem_signed;
reg [3:0] id_ex_mem_re_loc;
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
                div_result_buf   <= (id_ex_div_op[1] | id_ex_div_op[3]) ?
                    div_product[31:0] : div_product[71:40];
            end        
    end
end
/* answer
 * bug：alu_src1连接错误
 */

assign ex_ready_go = !div_wait && (!ex_is_mem || ex_exception || data_addr_fire);
assign ex_allowin = !id_ex_valid || (ex_ready_go && mem_allowin);
//提前取消会被异常冲刷的除法
assign div_start = !reset && id_ex_valid && id_ex_is_div && !div_sent
                   && !ex_exception && !pipeline_flush && !mem_redirect_pending;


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
//id与ex的阻塞
assign stall_ex =
    if_id_valid && id_ex_valid && id_ex_gr_we &&
    (id_ex_dest != 5'd0) &&
    ((rf_r1_used && (rf_raddr1 == id_ex_dest)) ||
     (rf_r2_used && (rf_raddr2 == id_ex_dest)));

assign forward_ex_rj = stall_ex && (rf_r1_used && (rf_raddr1 == id_ex_dest));
assign forward_ex_rkd = stall_ex && (rf_r2_used && (rf_raddr2 == id_ex_dest));
assign ex_forward_result = id_ex_is_counter ? id_ex_counter_value : alu_result;
assign op_result = id_ex_is_counter ? id_ex_counter_value :
                    id_ex_is_mul ? mul_result:
                    id_ex_is_div ? div_result:alu_result;

// 字访问检查低两位，半字访问检查最低位；字节访问始终对齐。
assign ex_ale = (id_ex_res_from_mem || (|id_ex_mem_we)) &&
                (((id_ex_mem_re_loc == 4'b1111 || id_ex_mem_we == 4'b1111)
                  && (|alu_result[1:0])) ||
                 ((id_ex_mem_re_loc == 4'b0011 || id_ex_mem_we == 4'b0011)
                  && alu_result[0]));
assign ex_exception = id_ex_exception || ex_ale;
assign ex_ecode = id_ex_exception ? id_ex_ecode : 6'h09;

assign ex_is_mem = id_ex_res_from_mem || (|id_ex_mem_we);

assign ex_to_mem_valid = id_ex_valid && ex_ready_go && !pipeline_flush;
reg ex_mem_signed;
reg [3:0]  ex_mem_mem_re;
reg ex_mem_gr_we;
reg [4:0] ex_mem_dest;
reg [31:0] ex_mem_pc;
reg ex_mem_valid;
reg        ex_mem_is_csr;
reg        ex_mem_csr_we;
reg [13:0] ex_mem_csr_num;
reg [31:0] ex_mem_csr_wmask;
reg [31:0] ex_mem_csr_wvalue;
reg        ex_mem_syscall;
reg        ex_mem_ertn;
reg        ex_mem_exception;
reg [5:0]  ex_mem_ecode;
reg [31:0] ex_mem_vaddr;
reg        ex_mem_mem_req;
always @(posedge clk)begin
    if (reset || pipeline_flush) begin
        ex_mem_valid <= 1'b0;
        ex_mem_mem_req <= 1'b0;
    end
    else if (mem_allowin)begin
        ex_mem_valid <= ex_to_mem_valid;
        ex_mem_mem_req <= ex_to_mem_valid && data_addr_fire;
    end
    if (ex_to_mem_valid && mem_allowin)begin
        ex_mem_is_csr <= id_ex_is_csr;
        ex_mem_csr_we <= id_ex_csr_we;
        ex_mem_csr_num <= id_ex_csr_num;
        ex_mem_csr_wmask <= id_ex_csr_wmask;
        ex_mem_csr_wvalue <= id_ex_csr_wvalue;
        ex_mem_syscall <= id_ex_syscall;
        ex_mem_ertn <= id_ex_ertn;
        ex_mem_exception <= ex_exception;
        ex_mem_ecode <= ex_ecode;
        ex_mem_vaddr <= id_ex_ecode == 6'h08 && id_ex_exception ? id_ex_pc : alu_result;
        ex_mem_op_result <= op_result;
        ex_mem_res_from_mem <= id_ex_res_from_mem;
        ex_mem_gr_we <= id_ex_gr_we;
        ex_mem_dest <= id_ex_dest;
        ex_mem_pc <= id_ex_pc;
        ex_mem_signed <= id_ex_mem_signed;
        ex_mem_mem_re <= id_ex_mem_re_loc;
    end
end

assign mem_allowin = !ex_mem_valid||(mem_ready_go && wb_allowin);
assign ex_store_allowed = !reset && id_ex_valid && !ex_exception
                           && !id_ex_ertn && !mem_redirect_pending && !pipeline_flush;
wire [7:0]  load_byte;
wire [15:0] load_half;
wire [31:0] load_byte_result;
wire [31:0] load_half_result;

assign load_byte =
    (ex_mem_op_result[1:0] == 2'b00) ? data_sram_rdata[7:0]   :
    (ex_mem_op_result[1:0] == 2'b01) ? data_sram_rdata[15:8]  :
    (ex_mem_op_result[1:0] == 2'b10) ? data_sram_rdata[23:16] :
                                      data_sram_rdata[31:24];

// 自然对齐的半字：偏移为 0 或 2
assign load_half = ex_mem_op_result[1]
                 ? data_sram_rdata[31:16]
                 : data_sram_rdata[15:0];

assign data_sram_req   = ex_is_mem && ex_store_allowed && mem_allowin;
assign data_addr_fire  = data_sram_req && data_sram_addr_ok;
assign data_sram_wr    = |id_ex_mem_we;
assign data_sram_size  = ((id_ex_mem_re_loc==4'b0001)||
                            (id_ex_mem_we  ==4'b0001))?2'b00:
                         ((id_ex_mem_re_loc==4'b0011)||
                            (id_ex_mem_we  ==4'b0011))?2'b01:2'b10;
assign data_sram_wstrb = ex_store_allowed ? (id_ex_mem_we<<alu_result[1:0]):4'b0000;
assign data_sram_addr  = alu_result;
// Replicate store data; byte write enables select the addressed lanes.
assign data_sram_wdata = (id_ex_mem_we == 4'b0001) ? {4{id_ex_rkd_value[7:0]}} :
                         (id_ex_mem_we == 4'b0011) ? {2{id_ex_rkd_value[15:0]}} :
                                                   id_ex_rkd_value;


assign load_byte_result = ex_mem_signed
                        ? {{24{load_byte[7]}}, load_byte}
                        : {24'b0, load_byte};

assign load_half_result = ex_mem_signed
                        ? {{16{load_half[15]}}, load_half}
                        : {16'b0, load_half};

assign final_result =
    ({32{!ex_mem_res_from_mem}}
        & ex_mem_op_result)
  | ({32{ex_mem_res_from_mem && (ex_mem_mem_re == 4'b0001)}}
        & load_byte_result)
  | ({32{ex_mem_res_from_mem && (ex_mem_mem_re == 4'b0011)}}
        & load_half_result)
  | ({32{ex_mem_res_from_mem && (ex_mem_mem_re == 4'b1111)}}
        & data_sram_rdata);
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
assign mem_ready_go = !ex_mem_mem_req || data_sram_data_ok;
assign mem_to_wb_valid = ex_mem_valid && mem_ready_go && !pipeline_flush;
assign mem_redirect_pending = ex_mem_valid && (ex_mem_ertn || ex_mem_exception);

reg [4:0] mem_wb_dest;
reg mem_wb_gr_we;
reg [31:0] mem_wb_pc;
reg mem_wb_valid;
reg        mem_wb_is_csr;
reg        mem_wb_csr_we;
reg [13:0] mem_wb_csr_num;
reg [31:0] mem_wb_csr_wmask;
reg [31:0] mem_wb_csr_wvalue;
reg        mem_wb_syscall;
reg        mem_wb_ertn;
reg        mem_wb_exception;
reg [5:0]  mem_wb_ecode;
reg [31:0] mem_wb_vaddr;
always @(posedge clk)begin
    if (reset || pipeline_flush) begin
        mem_wb_valid <= 1'b0;
    end
    else if (wb_allowin)begin
        mem_wb_valid <= mem_to_wb_valid;
    end
    if (mem_to_wb_valid && wb_allowin)begin
        mem_wb_is_csr <= ex_mem_is_csr;
        mem_wb_csr_we <= ex_mem_csr_we;
        mem_wb_csr_num <= ex_mem_csr_num;
        mem_wb_csr_wmask <= ex_mem_csr_wmask;
        mem_wb_csr_wvalue <= ex_mem_csr_wvalue;
        mem_wb_syscall <= ex_mem_syscall;
        mem_wb_ertn <= ex_mem_ertn;
        mem_wb_exception <= ex_mem_exception;
        mem_wb_ecode <= ex_mem_ecode;
        mem_wb_vaddr <= ex_mem_vaddr;
        mem_wb_gr_we <= ex_mem_gr_we;
        mem_wb_final_result <= final_result;
        mem_wb_dest <= ex_mem_dest;
        mem_wb_pc <= ex_mem_pc;
    end
end

assign wb_allowin = 1'b1;
assign rf_we    = !reset && mem_wb_gr_we && mem_wb_valid && !wb_ex;
assign rf_waddr = mem_wb_dest;
assign rf_wdata = wb_result;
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
// debug info generate
/* answer
 * bug：debug_wb_rf_we拼写错误
 */
assign wb_csr_we = !reset && mem_wb_valid && mem_wb_is_csr && mem_wb_csr_we && !wb_ex;
assign wb_ex     = !reset && mem_wb_valid && mem_wb_exception;
assign wb_ecode  = mem_wb_ecode;
assign ertn_flush= !reset && mem_wb_valid && mem_wb_ertn && !wb_ex;
assign pipeline_flush = wb_ex || ertn_flush;
assign redirect_pc = wb_ex ? ex_entry:ertn_entry;

csr u_csr(
    .clk(clk),
    .reset(reset),
    .csr_num(mem_wb_csr_num),
    .csr_wmask(mem_wb_csr_wmask),
    .csr_wvalue(mem_wb_csr_wvalue),
    .csr_rvalue(csr_rvalue),
    .csr_we(wb_csr_we),
    .wb_ecode(wb_ecode),
    .wb_esubcode(9'b0),
    .wb_pc(mem_wb_pc),
    .wb_vaddr(mem_wb_vaddr),
    .hw_int(8'b0),
    .has_int(has_int),
    .current_plv(current_plv),
    .wb_ex(wb_ex),
    .ex_entry(ex_entry),
    .ertn_entry(ertn_entry),
    .ertn_flush(ertn_flush)
);

assign wb_result = mem_wb_is_csr ? csr_rvalue : mem_wb_final_result;
assign csr_result_wait = (stall_ex && id_ex_is_csr) | (stall_mem && ex_mem_is_csr);
assign irq_csr_wait =
    (id_ex_valid && id_ex_csr_we && irq_control_csr(id_ex_csr_num)) ||
    (ex_mem_valid && ex_mem_csr_we && irq_control_csr(ex_mem_csr_num)) ||
    (mem_wb_valid && mem_wb_csr_we && irq_control_csr(mem_wb_csr_num));
assign debug_wb_pc       = mem_wb_pc;
assign debug_wb_rf_we    = {4{rf_we}};
assign debug_wb_rf_wnum  = mem_wb_dest;
assign debug_wb_rf_wdata = wb_result;

endmodule

