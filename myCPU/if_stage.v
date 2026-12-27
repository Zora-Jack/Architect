// Pre-IF issues addresses; IF tracks the response and holds it across ID stalls.
module if_stage(
    input  wire        fetch_tlb_miss,
    input  wire        fetch_page_invalid,
    input  wire        fetch_page_priv,
    input  wire        clk,
    input  wire        reset,
    input  wire        inst_sram_addr_ok,
    input  wire        inst_sram_data_ok,
    input  wire [31:0] inst_sram_rdata,
    input  wire        pred_taken,
    input  wire [31:0] pred_target,
    input  wire [12:0] pred_meta,
    input  wire        ex_br_mispred,
    input  wire [31:0] ex_br_redirect_pc,
    input  wire        pipeline_flush,
    input  wire [31:0] redirect_pc,
    input  wire        id_allowin,
    input  wire        stall,
    output wire        inst_sram_req,
    output wire        inst_sram_wr,
    output wire [1:0]  inst_sram_size,
    output wire [3:0]  inst_sram_wstrb,
    output wire [31:0] fetch_vaddr,
    output wire [31:0] inst_sram_wdata,
    output wire        fetch_redirect,
    output wire        if_to_id_valid,
    output wire        if_to_id_adef,
    output wire        if_to_id_tlbr,
    output wire        if_to_id_pif,
    output wire        if_to_id_ppi,
    output wire [31:0] if_to_id_pc,
    output wire [31:0] if_to_id_inst,
    output wire        if_to_id_pred_taken,
    output wire [31:0] if_to_id_pred_target,
    output wire [12:0] if_to_id_pred_meta,
    output wire        bpu_pred_fire
);

reg [31:0] pc;
wire        fetch_ready_go;
wire        fetch_allowin;
wire        fetch_can_issue;
wire        inst_addr_fire;
reg        fetch_discard;
reg [31:0] fetch_pc;
reg        fetch_pred_taken;
reg [31:0] fetch_pred_target;
reg [12:0] fetch_pred_meta;
reg [31:0] fetch_buf_inst;
reg [31:0] fetch_buf_pc;
reg        fetch_buf_pred_taken;
reg [31:0] fetch_buf_pred_target;
reg [12:0] fetch_buf_pred_meta;
reg        fetch_adef;
reg        fetch_buf_adef;
reg        fetch_tlbr;
reg        fetch_buf_tlbr;
reg        fetch_pif;
reg        fetch_ppi;
reg        fetch_buf_pif;
reg        fetch_buf_ppi;
reg        fetch_pending;
reg        fetch_buf_valid;
wire        fetch_fire;
wire        pre_if_adef;
wire        pre_if_tlbr;
wire        pre_if_pif;
wire        pre_if_ppi;
wire        pre_if_fault;
wire        fetch_fault;

// ADEF 仍生成流水项，但不访问指令 RAM。
assign fetch_fire = inst_addr_fire || (fetch_can_issue && pre_if_fault);
assign pre_if_adef = (fetch_vaddr[1:0] != 2'b0);
assign pre_if_tlbr = !pre_if_adef && fetch_tlb_miss;
assign pre_if_pif = !pre_if_adef && fetch_page_invalid;
assign pre_if_ppi = !pre_if_adef && fetch_page_priv;
assign pre_if_fault = pre_if_adef || pre_if_tlbr || pre_if_pif || pre_if_ppi;
assign fetch_fault = fetch_adef || fetch_tlbr || fetch_pif || fetch_ppi;

assign inst_sram_req = fetch_can_issue && !pre_if_fault;
assign inst_sram_wr = 1'b0;
assign inst_sram_size = 2'b10;
assign inst_sram_wstrb = 4'b0000;
assign fetch_vaddr = pc;
assign inst_sram_wdata = 32'b0;
assign inst_addr_fire  = inst_sram_req && inst_sram_addr_ok;
assign bpu_pred_fire   = fetch_fire && !pre_if_fault;
assign fetch_redirect = pipeline_flush || ex_br_mispred;
assign fetch_ready_go = !fetch_discard && (fetch_fault || fetch_buf_valid || inst_sram_data_ok);

assign fetch_allowin  = !fetch_pending || (fetch_ready_go && id_allowin);
assign fetch_can_issue = !reset && !stall && !fetch_redirect
                            && !fetch_discard && fetch_allowin;
always @(posedge clk) begin
    if (reset) begin
        pc                <= 32'h1c000000;
        fetch_pending     <= 1'b0;
        fetch_pc          <= 32'b0;
        fetch_pred_taken  <= 1'b0;
        fetch_pred_target <= 32'b0;
        fetch_adef        <= 1'b0;
        fetch_tlbr        <= 1'b0;
        fetch_pif         <= 1'b0;
        fetch_ppi         <= 1'b0;
        fetch_discard     <= 1'b0;
    end
    else begin
        if (pipeline_flush)
            pc <= redirect_pc;
        else if (ex_br_mispred)
            pc <= ex_br_redirect_pc;
        else if (fetch_fire)
            pc <= (!pre_if_fault && pred_taken) ? pred_target : (pc + 32'd4);

        if (fetch_redirect)
            fetch_pending <= 1'b0;
        else if (fetch_allowin)
            fetch_pending <= fetch_fire;

        if (fetch_fire) begin
            fetch_pc          <= fetch_vaddr;
            fetch_pred_taken  <= !pre_if_fault && pred_taken;
            fetch_pred_target <= pred_target;
            fetch_pred_meta   <= pred_meta;
            fetch_adef        <= pre_if_adef;
            fetch_tlbr        <= pre_if_tlbr;
            fetch_pif         <= pre_if_pif;
            fetch_ppi         <= pre_if_ppi;
        end

        if (inst_sram_data_ok)
            fetch_discard <= 1'b0;
        else if(fetch_redirect && fetch_pending && !fetch_fault && !fetch_buf_valid)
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
        fetch_buf_valid       <= 1'b1;
        fetch_buf_inst        <= fetch_fault ? 32'b0 : inst_sram_rdata;
        fetch_buf_pc          <= fetch_pc;
        fetch_buf_pred_taken  <= fetch_pred_taken;
        fetch_buf_pred_target <= fetch_pred_target;
        fetch_buf_pred_meta   <= fetch_pred_meta;
        fetch_buf_adef        <= fetch_adef;
        fetch_buf_tlbr        <= fetch_tlbr;
        fetch_buf_pif         <= fetch_pif;
        fetch_buf_ppi         <= fetch_ppi;
    end
end

assign if_to_id_valid       = fetch_pending && fetch_ready_go;
assign if_to_id_pc          = fetch_buf_valid ? fetch_buf_pc          : fetch_pc;
assign if_to_id_inst        = fetch_buf_valid ? fetch_buf_inst        : (fetch_fault ? 32'b0 : inst_sram_rdata);
assign if_to_id_pred_taken  = fetch_buf_valid ? fetch_buf_pred_taken  : fetch_pred_taken;
assign if_to_id_pred_target = fetch_buf_valid ? fetch_buf_pred_target : fetch_pred_target;
assign if_to_id_pred_meta   = fetch_buf_valid ? fetch_buf_pred_meta   : fetch_pred_meta;
assign if_to_id_adef  = fetch_buf_valid ? fetch_buf_adef : fetch_adef;
assign if_to_id_tlbr  = fetch_buf_valid ? fetch_buf_tlbr : fetch_tlbr;
assign if_to_id_pif   = fetch_buf_valid ? fetch_buf_pif  : fetch_pif;
assign if_to_id_ppi   = fetch_buf_valid ? fetch_buf_ppi  : fetch_ppi;

endmodule
