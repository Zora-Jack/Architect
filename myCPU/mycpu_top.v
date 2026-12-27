module mycpu_top(
    input  wire        aclk,
    input  wire        aresetn,
    // AR：CPU 发读地址
    output wire [3:0]  arid,
    output wire [31:0] araddr,
    output wire [7:0]  arlen,
    output wire [2:0]  arsize,
    output wire [1:0]  arburst,
    output wire [1:0]  arlock,
    output wire [3:0]  arcache,
    output wire [2:0]  arprot,
    output wire        arvalid,
    input  wire        arready,

    // R：CPU 收读数据
    input  wire [3:0]  rid,
    input  wire [31:0] rdata,
    input  wire [1:0]  rresp,
    input  wire        rlast,
    input  wire        rvalid,
    output wire        rready,

    // AW：CPU 发写地址
    output wire [3:0]  awid,
    output wire [31:0] awaddr,
    output wire [7:0]  awlen,
    output wire [2:0]  awsize,
    output wire [1:0]  awburst,
    output wire [1:0]  awlock,
    output wire [3:0]  awcache,
    output wire [2:0]  awprot,
    output wire        awvalid,
    input  wire        awready,

    // W：CPU 发写数据
    output wire [3:0]  wid,
    output wire [31:0] wdata,
    output wire [3:0]  wstrb,
    output wire        wlast,
    output wire        wvalid,
    input  wire        wready,

    // B：CPU 收写响应
    input  wire [3:0]  bid,
    input  wire [1:0]  bresp,
    input  wire        bvalid,
    output wire        bready,
    //debug interface
    output wire [31:0] debug_wb_pc,
    output wire [3:0]  debug_wb_rf_we,
    output wire [4:0]  debug_wb_rf_wnum,
    output wire [31:0] debug_wb_rf_wdata

);


// inst sram interface
wire        inst_sram_req;
wire        inst_sram_wr;
wire [1:0]  inst_sram_size;
wire [3:0]  inst_sram_wstrb;
wire [31:0] inst_sram_addr;
wire [31:0] inst_sram_wdata;
wire        inst_sram_addr_ok;
wire        inst_sram_data_ok;
wire [31:0] inst_sram_rdata;
wire [2:0]  inst_sram_rdata_cnt;
wire [31:0] inst_sram_rdata2;
wire [31:0] inst_sram_rdata3;
wire [31:0] inst_sram_rdata4;
// data sram interface (Port 0 primary + Port 1 secondary dual-mem)
wire        data_sram_req;
wire        data_sram_wr;
wire [1:0]  data_sram_size;
wire [3:0]  data_sram_wstrb;
wire [31:0] data_sram_addr;
wire [31:0] data_sram_wdata;
wire        data_sram_wdata_e2_en;
wire [31:0] data_sram_wdata_e2;
wire        data_sram_req1;
wire        data_sram_wr1;
wire [1:0]  data_sram_size1;
wire [3:0]  data_sram_wstrb1;
wire [31:0] data_sram_addr1;
wire [31:0] data_sram_wdata1;
wire        data_sram_addr_ok;
wire        data_sram_data_ok;
wire [31:0] data_sram_rdata;
wire [31:0] data_sram_rdata1;



wire inst_uncached, data_uncached, data_uncached1;
mycpu_core u_mycpu_core (
    .inst_uncached(inst_uncached), .data_uncached(data_uncached), .data_uncached1(data_uncached1),
    .clk(aclk),
    .resetn(aresetn),
    .inst_sram_req(inst_sram_req),
    .inst_sram_wr(inst_sram_wr),
    .inst_sram_size(inst_sram_size),
    .inst_sram_wstrb(inst_sram_wstrb),
    .inst_sram_addr(inst_sram_addr),
    .inst_sram_wdata(inst_sram_wdata),
    .inst_sram_addr_ok(inst_sram_addr_ok),
    .inst_sram_data_ok(inst_sram_data_ok),
    .inst_sram_rdata(inst_sram_rdata),
    .inst_sram_rdata_cnt(inst_sram_rdata_cnt),
    .inst_sram_rdata2(inst_sram_rdata2),
    .inst_sram_rdata3(inst_sram_rdata3),
    .inst_sram_rdata4(inst_sram_rdata4),
    .data_sram_req(data_sram_req),
    .data_sram_wr(data_sram_wr),
    .data_sram_size(data_sram_size),
    .data_sram_wstrb(data_sram_wstrb),
    .data_sram_addr(data_sram_addr),
    .data_sram_wdata(data_sram_wdata),
    .data_sram_wdata_e2_en(data_sram_wdata_e2_en),
    .data_sram_wdata_e2(data_sram_wdata_e2),
    .data_sram_req1(data_sram_req1),
    .data_sram_wr1(data_sram_wr1),
    .data_sram_size1(data_sram_size1),
    .data_sram_wstrb1(data_sram_wstrb1),
    .data_sram_addr1(data_sram_addr1),
    .data_sram_wdata1(data_sram_wdata1),
    .data_sram_addr_ok(data_sram_addr_ok),
    .data_sram_data_ok(data_sram_data_ok),
    .data_sram_rdata(data_sram_rdata),
    .data_sram_rdata1(data_sram_rdata1),
    .debug_wb_pc(debug_wb_pc),
    .debug_wb_rf_we(debug_wb_rf_we),
    .debug_wb_rf_wnum(debug_wb_rf_wnum),
    .debug_wb_rf_wdata(debug_wb_rf_wdata)
);

wire i_req, d_req, wr_req, i_rdy, d_rdy, wr_rdy;
wire i_valid, d_valid, wr_done;
wire [2:0] i_type, d_type, wr_type;
wire [31:0] i_addr, d_addr, wr_addr;
wire [127:0] wr_data;
wire [3:0] wr_mask;

cache #(.DUAL_FETCH(1), .DUAL_MEM(0)) u_icache (
    .clk(aclk), .resetn(aresetn),
    .valid(inst_sram_req), .op(inst_sram_wr),
    .uncached(inst_uncached), .size(inst_sram_size),
    .index(inst_sram_addr[11:4]), .tag(inst_sram_addr[31:12]),
    .offset(inst_sram_addr[3:0]),
    .wstrb(inst_sram_wstrb), .wdata(inst_sram_wdata),
    .wdata_e2_en(1'b0), .wdata_e2(32'b0),
    .p1_valid(1'b0), .p1_uncached(1'b0), .p1_size(2'b0), .p1_op(1'b0),
    .p1_index(8'b0), .p1_tag(20'b0), .p1_offset(4'b0), .p1_wstrb(4'b0), .p1_wdata(32'b0),
    .addr_ok(inst_sram_addr_ok), .data_ok(inst_sram_data_ok), .rdata(inst_sram_rdata), .p1_rdata(),
    .rdata_cnt(inst_sram_rdata_cnt), .rdata2(inst_sram_rdata2), .rdata3(inst_sram_rdata3), .rdata4(inst_sram_rdata4),
    .rd_req(i_req), .rd_type(i_type), .rd_addr(i_addr), .rd_rdy(i_rdy),
    .ret_valid(i_valid), .ret_last(rlast), .ret_data(rdata),
    .wr_req(), .wr_type(), .wr_addr(), .wr_wstrb(), .wr_data(), .wr_rdy(1'b1)
);

cache #(.DUAL_FETCH(0), .DUAL_MEM(1)) u_dcache (
    .clk(aclk), .resetn(aresetn),
    .valid(data_sram_req), .op(data_sram_wr),
    .uncached(data_uncached), .size(data_sram_size),
    .index(data_sram_addr[11:4]), .tag(data_sram_addr[31:12]),
    .offset(data_sram_addr[3:0]),
    .wstrb(data_sram_wstrb), .wdata(data_sram_wdata),
    .wdata_e2_en(data_sram_wdata_e2_en), .wdata_e2(data_sram_wdata_e2),
    .p1_valid(data_sram_req1), .p1_uncached(data_uncached1), .p1_size(data_sram_size1), .p1_op(data_sram_wr1),
    .p1_index(data_sram_addr1[11:4]), .p1_tag(data_sram_addr1[31:12]), .p1_offset(data_sram_addr1[3:0]),
    .p1_wstrb(data_sram_wstrb1), .p1_wdata(data_sram_wdata1),
    .addr_ok(data_sram_addr_ok), .data_ok(data_sram_data_ok), .rdata(data_sram_rdata), .p1_rdata(data_sram_rdata1),
    .rdata_cnt(), .rdata2(), .rdata3(), .rdata4(),
    .rd_req(d_req), .rd_type(d_type), .rd_addr(d_addr), .rd_rdy(d_rdy),
    .ret_valid(d_valid), .ret_last(rlast), .ret_data(rdata),
    .wr_req(wr_req), .wr_type(wr_type), .wr_addr(wr_addr),
    .wr_wstrb(wr_mask), .wr_data(wr_data), .wr_rdy(wr_rdy)
);

sram_axi_bridge u_bridge(
    .aclk(aclk), .aresetn(aresetn),
    .i_req(i_req), .i_type(i_type), .i_addr(i_addr), .i_rdy(i_rdy), .i_valid(i_valid),
    .d_req(d_req), .d_type(d_type), .d_addr(d_addr), .d_rdy(d_rdy), .d_valid(d_valid),
    .wr_req(wr_req), .wr_type(wr_type), .wr_addr(wr_addr), .wr_rdy(wr_rdy),
    .wr_mask(wr_mask), .wr_data(wr_data), .wr_done(wr_done),
    .arid(arid),
    .araddr(araddr),
    .arlen(arlen),
    .arsize(arsize),
    .arburst(arburst),
    .arlock(arlock),
    .arcache(arcache),
    .arprot(arprot),
    .arvalid(arvalid),
    .arready(arready),

    .rid(rid),
    .rdata(rdata),
    .rresp(rresp),
    .rlast(rlast),
    .rvalid(rvalid),
    .rready(rready),

    .awid(awid),
    .awaddr(awaddr),
    .awlen(awlen),
    .awsize(awsize),
    .awburst(awburst),
    .awlock(awlock),
    .awcache(awcache),
    .awprot(awprot),
    .awvalid(awvalid),
    .awready(awready),

    .wid(wid),
    .wdata(wdata),
    .wstrb(wstrb),
    .wlast(wlast),
    .wvalid(wvalid),
    .wready(wready),

    .bid(bid),
    .bresp(bresp),
    .bvalid(bvalid),
    .bready(bready)
);


endmodule
