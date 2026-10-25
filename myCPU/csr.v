module csr(
    input  wire        clk,
    input  wire        reset,
    input  wire        wb_ex,
    input  wire [31:0] wb_pc,
    input  wire [5:0]  wb_ecode,
    input  wire [8:0]  wb_esubcode,
    input  wire [31:0] wb_vaddr,
    input  wire        ertn_flush,
    input  wire        csr_we,
    input  wire [13:0] csr_num,
    input  wire [31:0] csr_wmask,
    input  wire [31:0] csr_wvalue,
    output wire [31:0] csr_rvalue,
    output wire [31:0] ex_entry,
    output wire [31:0] ertn_entry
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
localparam CSR_BADV   = 14'h0007;

reg [1:0]   csr_crmd_plv;
reg         csr_crmd_ie;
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
reg [31:0] csr_badv;

always @(posedge clk) begin
    if (wb_ex && (wb_ecode == 6'h08 || wb_ecode == 6'h09))
        csr_badv <= wb_vaddr;
end


always @(posedge clk) begin
    if (reset)begin
        csr_crmd_plv <= 2'b0;
        csr_crmd_ie  <= 1'b0;
    end
    else if (wb_ex)begin
        csr_crmd_plv <= 2'b0;
        csr_crmd_ie  <= 1'b0;
    end
    else if (ertn_flush)begin
        csr_crmd_plv <= csr_prmd_pplv;
        csr_crmd_ie  <= csr_prmd_pie;
    end
    else if(csr_we && csr_num==CSR_CRMD)begin
        csr_crmd_plv <= (csr_wmask[1:0] & csr_wvalue[1:0])|(~csr_wmask[1:0] & csr_crmd_plv);
        csr_crmd_ie  <= (csr_wmask[2] & csr_wvalue[2])|(~csr_wmask[2] & csr_crmd_ie);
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

always @(posedge clk) begin
    if (wb_ex)begin
        csr_estat_ecode <= wb_ecode;
        csr_estat_esubcode <= wb_esubcode;
    end    
end

assign csr_prmd_rvalue = {29'b0,csr_prmd_pie,csr_prmd_pplv};
assign csr_crmd_rvalue = {28'b0,1'b1,csr_crmd_ie,csr_crmd_plv};
assign csr_eentry_rvalue = {csr_eentry_va,6'b0};

assign csr_rvalue = {32{(csr_num==CSR_CRMD)}} & (csr_crmd_rvalue) |
                    {32{(csr_num==CSR_PRMD)}} & (csr_prmd_rvalue) |
                    {32{(csr_num==CSR_ERA)}} & (csr_era_pc) |
                    {32{(csr_num==CSR_EENTRY)}} & (csr_eentry_rvalue) |
                    {32{(csr_num==CSR_SAVE0)}} & (csr_save0) |
                    {32{(csr_num==CSR_SAVE1)}} & (csr_save1) |
                    {32{(csr_num==CSR_SAVE2)}} & (csr_save2) |
                    {32{(csr_num==CSR_SAVE3)}} & (csr_save3) |
                    {32{(csr_num==CSR_ESTAT)}} & (csr_estat_rvalue) |
                    {32{(csr_num==CSR_BADV)}} & (csr_badv);

assign ex_entry = csr_eentry_rvalue;
assign ertn_entry = csr_era_pc;

assign csr_estat_rvalue = {1'b0,csr_estat_esubcode,csr_estat_ecode,3'b0,11'b0,csr_estat_is10};

endmodule
