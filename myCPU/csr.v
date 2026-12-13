module csr(
    input  wire        clk,
    input  wire        reset,
    input  wire        wb_ex,
    input  wire [31:0] wb_pc,
    input  wire [5:0]  wb_ecode,
    input  wire [8:0]  wb_esubcode,
    input  wire [31:0] wb_vaddr,
    input  wire [7:0]  hw_int,
    input  wire        ertn_flush,
    input  wire        tlbsrch_we,
    input  wire        tlbsrch_found,
    input  wire [3:0]  tlbsrch_index,
    input  wire        tlbrd_we,
    input  wire        tlbrd_e,
    input  wire [5:0]  tlbrd_ps,
    input  wire [9:0]  tlbrd_asid,
    input  wire [18:0] tlbrd_vppn,
    input  wire [31:0] tlbrd_elo0,
    input  wire [31:0] tlbrd_elo1,
    input  wire        csr_we,
    input  wire [13:0] csr_num,
    input  wire [31:0] csr_wmask,
    input  wire [31:0] csr_wvalue,
    output wire [31:0] csr_rvalue,
    output wire [31:0] ex_entry,
    output wire [31:0] ertn_entry,
    output wire        has_int,
    output wire [1:0]  current_plv,
    output wire [1:0]  crmd_datf,
    output wire [1:0]  crmd_datm,
    output wire        crmd_da,
    output wire        crmd_pg,
    output wire [31:0] dmw0,
    output wire [31:0] dmw1,
    output wire [3:0]  tlb_index,
    output wire        tlb_entry_e,
    output wire [5:0]  tlb_ps,
    output wire [18:0] tlb_vppn,
    output wire [9:0]  tlb_asid,
    output wire [31:0] tlb_elo0,
    output wire [31:0] tlb_elo1
);

localparam CSR_CRMD = 14'h0000;
localparam CSR_PRMD = 14'h0001;
localparam CSR_ERA  = 14'h0006;
localparam CSR_EENTRY = 14'h000c;
localparam CSR_SAVE0  = 14'h0030;
localparam CSR_SAVE1  = 14'h0031;
localparam CSR_SAVE2  = 14'h0032;
localparam CSR_SAVE3  = 14'h0033;
localparam CSR_ESTAT  = 14'h0005;
localparam CSR_ECFG   = 14'h0004;
localparam CSR_BADV   = 14'h0007;
localparam CSR_TID    = 14'h0040;
localparam CSR_TCFG   = 14'h0041;
localparam CSR_TVAL   = 14'h0042;
localparam CSR_TICLR  = 14'h0044;
localparam CSR_TLBIDX = 14'h0010;
localparam CSR_TLBEHI = 14'h0011;
localparam CSR_TLBEO0 = 14'h0012;
localparam CSR_TLBEO1 = 14'h0013;
localparam CSR_ASID   = 14'h0018;
localparam CSR_TLBRENTRY = 14'h0088;
localparam CSR_DMW0 = 14'h0180;
localparam CSR_DMW1 = 14'h0181;
localparam [5:0] ECODE_TLBR = 6'h3f;  // TLBR：TLB 重填异常，查找时没有匹配表项
localparam [31:0] DMW_VALID_MASK = 32'hEE00_0039;

reg [1:0]   csr_crmd_plv;
reg         csr_crmd_ie;
reg         csr_crmd_da;
reg         csr_crmd_pg;
reg [1:0]   csr_crmd_datf, csr_crmd_datm;
wire [31:0] csr_crmd_rvalue;
reg [1:0]   csr_prmd_pplv;
reg         csr_prmd_pie;
wire [31:0] csr_prmd_rvalue;
reg [31:0]  csr_era_pc;
reg [25:0]  csr_eentry_va;
wire [31:0] csr_eentry_rvalue;
reg [31:0]  csr_save0;
reg [31:0]  csr_save1;
reg [31:0]  csr_save2;
reg [31:0]  csr_save3;
reg [1:0]   csr_estat_is10;
reg [5:0]   csr_estat_ecode;
reg [8:0]   csr_estat_esubcode;
wire [31:0] csr_estat_rvalue;
reg [12:0] csr_ecfg_lie;
reg [31:0] csr_badv;
reg [31:0] csr_tid;
reg [31:0] csr_tcfg;
reg [31:0] timer_cnt;
reg [7:0]  csr_estat_hwi;
reg        csr_estat_ti;
reg        csr_tlbidx_ne;
reg [5:0]  csr_tlbidx_ps;
reg [3:0]  csr_tlbidx_index;
reg [18:0] csr_tlbehi_vppn;
reg [31:0] csr_tlbeo0;
reg [31:0] csr_tlbeo1;
reg [9:0]  csr_asid_asid;
reg [25:0] csr_tlbrentry_pa;
reg [31:0] csr_dmw0;
reg [31:0] csr_dmw1;
wire wb_tlbr;

assign wb_tlbr = wb_ex && (wb_ecode == ECODE_TLBR);
wire wb_page_fault = wb_ex &&
                     ((wb_ecode == 6'h01) ||  // PIL：读数据时页无效（V=0）
                      (wb_ecode == 6'h02) ||  // PIS：写数据时页无效（V=0）
                      (wb_ecode == 6'h03) ||  // PIF：取指时页无效（V=0）
                      (wb_ecode == 6'h04) ||  // PME：页修改异常，向 D=0 的有效页写数据
                      (wb_ecode == 6'h07));   // PPI：页特权等级不合规，当前 PLV 大于页 PLV

wire [12:0] csr_estat_is = {1'b0, csr_estat_ti, 1'b0,
                           csr_estat_hwi, csr_estat_is10};
wire [31:0] tcfg_next = (csr_wmask & csr_wvalue) |
                        (~csr_wmask & csr_tcfg);
wire [31:0] csr_tlbidx_rvalue = {csr_tlbidx_ne,1'b0,csr_tlbidx_ps,20'b0,csr_tlbidx_index};
wire [31:0] csr_tlbehi_rvalue = {csr_tlbehi_vppn,13'b0};
wire [31:0] csr_tlbeo0_rvalue = csr_tlbeo0;
wire [31:0] csr_tlbeo1_rvalue = csr_tlbeo1;
wire [31:0] csr_asid_rvalue   = {8'b0,8'd10,6'b0,csr_asid_asid};
wire [31:0] csr_tlbrentry_rvalue = {csr_tlbrentry_pa,6'b0};

// 屏蔽位只控制中断响应，ESTAT 始终记录各中断源。
always @(posedge clk) begin
    if (reset) begin
        csr_ecfg_lie <= 13'b0;
        csr_estat_hwi <= 8'b0;
        csr_tid <= 32'b0;
        csr_tcfg <= 32'b0;
        timer_cnt <= 32'hffffffff;
        csr_estat_ti <= 1'b0;
    end
    else begin
        csr_estat_hwi <= hw_int;
        if (csr_we && csr_num == CSR_ECFG)
            csr_ecfg_lie <= ((csr_wmask[12:0] & csr_wvalue[12:0]) |
                            (~csr_wmask[12:0] & csr_ecfg_lie)) & 13'h1bff;
        if (csr_we && csr_num == CSR_TID)
            csr_tid <= (csr_wmask & csr_wvalue) | (~csr_wmask & csr_tid);
        if (csr_we && csr_num == CSR_TCFG)
            csr_tcfg <= tcfg_next;

        // 配置写入优先；单次到期后停在全 1，周期模式重新装载。
        if (csr_we && csr_num == CSR_TCFG && tcfg_next[0])
            timer_cnt <= {tcfg_next[31:2], 2'b0};
        else if (csr_tcfg[0] && timer_cnt != 32'hffffffff) begin
            if (timer_cnt == 0 && csr_tcfg[1])
                timer_cnt <= {csr_tcfg[31:2], 2'b0};
            else
                timer_cnt <= timer_cnt - 32'd1;
        end

        // 到期置位优先于同拍清除，关定时器不会清除已挂起中断。
        if (csr_tcfg[0] && timer_cnt == 0)
            csr_estat_ti <= 1'b1;
        else if (csr_we && csr_num == CSR_TICLR && csr_wmask[0] && csr_wvalue[0])
            csr_estat_ti <= 1'b0;
    end
end

always @(posedge clk) begin
    if ((wb_ex && (wb_ecode == 6'h08 || wb_ecode == 6'h09)) || wb_tlbr || wb_page_fault)  // 0x08: ADEF, 0x09: ALE
        csr_badv <= wb_vaddr;
end

assign has_int = csr_crmd_ie && (|(csr_ecfg_lie & csr_estat_is));
assign current_plv = csr_crmd_plv;
assign crmd_datf = csr_crmd_datf;
assign crmd_datm = csr_crmd_datm;
assign crmd_da = csr_crmd_da;
assign crmd_pg = csr_crmd_pg;
assign dmw0 = csr_dmw0;
assign dmw1 = csr_dmw1;
assign tlb_index   = csr_tlbidx_index;
assign tlb_entry_e = (csr_estat_ecode == 6'h3f) | ~csr_tlbidx_ne;  // TLBR
assign tlb_ps      = csr_tlbidx_ps;
assign tlb_vppn    = csr_tlbehi_vppn;
assign tlb_asid    = csr_asid_asid;
assign tlb_elo0    = csr_tlbeo0;
assign tlb_elo1    = csr_tlbeo1;

always @(posedge clk) begin
    if (reset)begin
        csr_crmd_plv <= 2'b0;
        csr_crmd_ie  <= 1'b0;
        csr_crmd_da  <= 1'b1;
        csr_crmd_pg  <= 1'b0;
        csr_crmd_datf <= 2'b00;
        csr_crmd_datm <= 2'b00;
    end
    else if (wb_ex)begin
        csr_crmd_plv <= 2'b0;
        csr_crmd_ie  <= 1'b0;
        if (wb_tlbr)begin
            csr_crmd_da <= 1'b1;
            csr_crmd_pg <= 1'b0;
        end
    end
    else if (ertn_flush)begin
        csr_crmd_plv <= csr_prmd_pplv;
        csr_crmd_ie  <= csr_prmd_pie;
        if (csr_estat_ecode==ECODE_TLBR)begin
            csr_crmd_da <= 1'b0;
            csr_crmd_pg <= 1'b1;
        end
    end
    else if(csr_we && csr_num==CSR_CRMD)begin
        csr_crmd_plv <= (csr_wmask[1:0] & csr_wvalue[1:0])|(~csr_wmask[1:0] & csr_crmd_plv);
        csr_crmd_ie  <= (csr_wmask[2] & csr_wvalue[2])|(~csr_wmask[2] & csr_crmd_ie);
        csr_crmd_da <= (csr_wmask[3] & csr_wvalue[3])|(~csr_wmask[3] & csr_crmd_da);
        csr_crmd_pg <= (csr_wmask[4] & csr_wvalue[4])|(~csr_wmask[4] & csr_crmd_pg);
        csr_crmd_datf <= (csr_wmask[6:5] & csr_wvalue[6:5]) |
                         (~csr_wmask[6:5] & csr_crmd_datf);
        csr_crmd_datm <= (csr_wmask[8:7] & csr_wvalue[8:7]) |
                         (~csr_wmask[8:7] & csr_crmd_datm);

    end
end

always @(posedge clk) begin
    if (wb_ex)begin
        csr_prmd_pplv <= csr_crmd_plv; 
        csr_prmd_pie  <= csr_crmd_ie;
    end
    else if (csr_we && csr_num==CSR_PRMD)begin
        csr_prmd_pplv <= (csr_wmask[1:0] & csr_wvalue[1:0])|(~csr_wmask[1:0] & csr_prmd_pplv);
        csr_prmd_pie  <= (csr_wmask[2] & csr_wvalue[2])|(~csr_wmask[2] & csr_prmd_pie);
    end
end

always @(posedge clk) begin
    if (wb_ex)begin
        csr_era_pc <= wb_pc;
    end
    else if (csr_we && csr_num==CSR_ERA)begin
        csr_era_pc <= (csr_wmask & csr_wvalue)|(~csr_wmask & csr_era_pc);
    end
    
end

always @(posedge clk) begin
    if (csr_we && csr_num==CSR_EENTRY)begin
        csr_eentry_va <= (csr_wmask[31:6] & csr_wvalue[31:6])|(~csr_wmask[31:6] & csr_eentry_va);
    end
    if (csr_we && csr_num==CSR_SAVE0)begin
        csr_save0 <= (csr_wmask & csr_wvalue)|(~csr_wmask & csr_save0);
    end
    if (csr_we && csr_num==CSR_SAVE1)begin
        csr_save1 <= (csr_wmask & csr_wvalue)|(~csr_wmask & csr_save1);
    end
    if (csr_we && csr_num==CSR_SAVE2)begin
        csr_save2 <= (csr_wmask & csr_wvalue)|(~csr_wmask & csr_save2);
    end
    if (csr_we && csr_num==CSR_SAVE3)begin
        csr_save3 <= (csr_wmask & csr_wvalue)|(~csr_wmask & csr_save3);
    end
end

always @(posedge clk) begin
    if (reset) begin
        csr_estat_is10 <= 2'b0;
    end
    else if (csr_we && csr_num==CSR_ESTAT)begin
        csr_estat_is10 <= (csr_wmask[1:0] & csr_wvalue[1:0])|(~csr_wmask[1:0] & csr_estat_is10);
    end
    
end

always @(posedge clk)begin
    if (reset)begin
        csr_tlbidx_ps <= 6'b0;
        csr_tlbidx_ne    <= 1'b0;
        csr_tlbidx_index <= 4'b0;
    end
    else if (tlbsrch_we)begin
        csr_tlbidx_ne <= ~tlbsrch_found;
        if (tlbsrch_found)
            csr_tlbidx_index <= tlbsrch_index;
    end
    else if (tlbrd_we) begin
        csr_tlbidx_ne <= ~tlbrd_e;
        csr_tlbidx_ps <= tlbrd_e ? tlbrd_ps : 6'b0;
    end
    else if (csr_we && csr_num==CSR_TLBIDX)begin
        csr_tlbidx_ps <= (csr_wmask[29:24] & csr_wvalue[29:24]) | (~csr_wmask[29:24] & csr_tlbidx_ps);
        csr_tlbidx_ne <= (csr_wmask[31] & csr_wvalue[31]) | (~csr_wmask[31] & csr_tlbidx_ne);
        csr_tlbidx_index <=(csr_wmask[3:0] & csr_wvalue[3:0]) | (~csr_wmask[3:0] & csr_tlbidx_index);
    end
end

always @(posedge clk)begin
    if (reset)begin
        csr_tlbehi_vppn <= 19'b0;
    end
    else if(wb_tlbr || wb_page_fault)begin
        csr_tlbehi_vppn <= wb_vaddr[31:13];
    end
    else if (tlbrd_we) begin
        csr_tlbehi_vppn <= tlbrd_e ? tlbrd_vppn : 19'b0;
    end
    else if (csr_we && csr_num==CSR_TLBEHI)begin
        csr_tlbehi_vppn <= (csr_wmask[31:13] & csr_wvalue[31:13] | (~csr_wmask[31:13] & csr_tlbehi_vppn));
    end
end

always @(posedge clk)begin
    if (reset)begin
        csr_tlbeo0 <= 32'b0;
    end
    else if (tlbrd_we) begin
        csr_tlbeo0 <= tlbrd_e ? tlbrd_elo0 : 32'b0;
    end
    else if (csr_we && csr_num==CSR_TLBEO0)begin
        csr_tlbeo0 <= ((csr_wmask & csr_wvalue) | (~csr_wmask & csr_tlbeo0)) & 32'hFFFF_FF7F;
    end
end

always @(posedge clk)begin
    if (reset)begin
        csr_tlbeo1 <= 32'b0;
    end
    else if (tlbrd_we) begin
        csr_tlbeo1 <= tlbrd_e ? tlbrd_elo1 : 32'b0;
    end
    else if (csr_we && csr_num==CSR_TLBEO1)begin
        csr_tlbeo1 <= (csr_wmask & csr_wvalue | (~csr_wmask & csr_tlbeo1)) & 32'hFFFF_FF7F;
    end
end

always @(posedge clk)begin
    if (reset)begin
        csr_asid_asid <= 10'b0;
    end
    else if (tlbrd_we) begin
        csr_asid_asid <= tlbrd_e ? tlbrd_asid : 10'b0;
    end
    else if (csr_we && csr_num==CSR_ASID)begin
        csr_asid_asid <= (csr_wmask[9:0] & csr_wvalue[9:0] | (~csr_wmask[9:0] & csr_asid_asid));
    end
end

always @(posedge clk)begin
    if (reset)begin
        csr_tlbrentry_pa <= 26'b0;
    end
    else if (csr_we && csr_num==CSR_TLBRENTRY)begin
        csr_tlbrentry_pa <= (csr_wmask[31:6] & csr_wvalue[31:6] | (~csr_wmask[31:6] & csr_tlbrentry_pa));
    end
end

always @(posedge clk)begin
    if (reset)begin
        csr_dmw0 <= 32'b0;
        csr_dmw1 <= 32'b0;
    end
    else if (csr_we && csr_num==CSR_DMW0)begin
        csr_dmw0 <= ((csr_wmask & csr_wvalue) | (~csr_wmask & csr_dmw0)) & DMW_VALID_MASK;
    end
    else if (csr_we && csr_num==CSR_DMW1)begin
        csr_dmw1 <= ((csr_wmask & csr_wvalue) | (~csr_wmask & csr_dmw1)) & DMW_VALID_MASK;
    end
end


always @(posedge clk) begin
    if (reset) begin
        csr_estat_ecode <= 6'b0;
        csr_estat_esubcode <= 9'b0;
    end
    else if (wb_ex)begin
        csr_estat_ecode <= wb_ecode;
        csr_estat_esubcode <= wb_esubcode;
    end    
end

assign csr_prmd_rvalue = {29'b0,csr_prmd_pie,csr_prmd_pplv};
assign csr_crmd_rvalue = {23'b0, csr_crmd_datm, csr_crmd_datf, csr_crmd_pg,
                          csr_crmd_da, csr_crmd_ie, csr_crmd_plv};
assign csr_eentry_rvalue = {csr_eentry_va,6'b0};

assign csr_rvalue = {32{(csr_num==CSR_CRMD)}} & (csr_crmd_rvalue) |
                    {32{(csr_num==CSR_PRMD)}} & (csr_prmd_rvalue) |
                    {32{(csr_num==CSR_ERA)}} & (csr_era_pc)       |
                    {32{(csr_num==CSR_EENTRY)}} & (csr_eentry_rvalue)|
                    {32{(csr_num==CSR_SAVE0)}} & (csr_save0)      |
                    {32{(csr_num==CSR_SAVE1)}} & (csr_save1)      |
                    {32{(csr_num==CSR_SAVE2)}} & (csr_save2)      |
                    {32{(csr_num==CSR_SAVE3)}} & (csr_save3)      |
                    {32{(csr_num==CSR_ESTAT)}} & (csr_estat_rvalue)|
                    {32{(csr_num==CSR_ECFG)}} & {19'b0,csr_ecfg_lie}|
                    {32{(csr_num==CSR_BADV)}} & csr_badv|
                    {32{(csr_num==CSR_TID)}} & csr_tid|
                    {32{(csr_num==CSR_TCFG)}} & csr_tcfg|
                    {32{(csr_num==CSR_TVAL)}} & timer_cnt|
                    {32{(csr_num==CSR_TLBIDX)}} & csr_tlbidx_rvalue|
                    {32{(csr_num==CSR_TLBEHI)}} & csr_tlbehi_rvalue|
                    {32{(csr_num==CSR_TLBEO0)}} & csr_tlbeo0_rvalue|
                    {32{(csr_num==CSR_TLBEO1)}} & csr_tlbeo1_rvalue|
                    {32{(csr_num==CSR_ASID)}} & csr_asid_rvalue|
                    {32{(csr_num==CSR_TLBRENTRY)}} & csr_tlbrentry_rvalue|
                    {32{(csr_num==CSR_DMW0)}} & csr_dmw0|
                    {32{(csr_num==CSR_DMW1)}} & csr_dmw1;

assign ex_entry = wb_tlbr ? csr_tlbrentry_rvalue : csr_eentry_rvalue;
assign ertn_entry = csr_era_pc;

assign csr_estat_rvalue = {1'b0,csr_estat_esubcode,csr_estat_ecode,3'b0,csr_estat_is};

endmodule
