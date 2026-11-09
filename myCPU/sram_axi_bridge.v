module sram_axi_bridge (
    input wire        aclk,
    input wire        aresetn,

    // inst sram interface
    input wire        inst_sram_req,
    input wire        inst_sram_wr,
    input wire [1:0]  inst_sram_size,
    input wire [3:0]  inst_sram_wstrb,
    input wire [31:0] inst_sram_addr,
    input wire [31:0] inst_sram_wdata,
    output  wire        inst_sram_addr_ok,
    output  wire        inst_sram_data_ok,
    output  wire [31:0] inst_sram_rdata,
    // data sram interface
    input wire        data_sram_req,
    input wire        data_sram_wr,
    input wire [1:0]  data_sram_size,
    input wire [3:0]  data_sram_wstrb,
    input wire [31:0] data_sram_addr,
    input wire [31:0] data_sram_wdata,
    output  wire        data_sram_addr_ok,
    output  wire        data_sram_data_ok,
    output  wire [31:0] data_sram_rdata,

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
    output wire        bready
);
localparam [1:0] I_IDLE = 2'b00;
localparam [1:0] I_HOLD = 2'b01;
localparam [1:0] I_WAIT = 2'b10;
localparam [1:0] I_RESP = 2'b11;

// Fixed AXI attributes for single-beat accesses (Table 8.4).
assign arlen   = 8'd0;
assign arburst = 2'b01;
assign arlock  = 2'd0;
assign arcache = 4'd0;
assign arprot  = 3'd0;

assign awid    = 4'd1;
assign awlen   = 8'd0;
assign awburst = 2'b01;
assign awlock  = 2'd0;
assign awcache = 4'd0;
assign awprot  = 3'd0;

assign wid     = 4'd1;
assign wlast   = 1'b1;

reg [1:0] inst_state;
reg [31:0] inst_hold_addr;
reg [31:0] inst_rdata_reg;
reg [3:0]  arid_reg;
reg [31:0] araddr_reg;
reg [2:0]  arsize_reg;
reg        arvalid_reg;




assign inst_sram_addr_ok = aresetn && ((inst_state==I_IDLE)||(inst_state==I_RESP));

assign inst_sram_data_ok = (inst_state==I_RESP);

assign inst_sram_rdata = inst_rdata_reg;

wire take_inst = inst_sram_req && inst_sram_addr_ok;

assign rready = 1'b1;

always @(posedge aclk) begin
    if (!aresetn)begin
        inst_state <= I_IDLE;
        arvalid_reg <= 1'b0;
    end
    else begin
        if (take_inst)begin
            arid_reg <= 4'b0000;
            araddr_reg <= inst_sram_addr;
            arsize_reg <= {1'b0,inst_sram_size};
            arvalid_reg <= 1'b1;
        end
        else if(arvalid_reg && arready)begin
            arvalid_reg <= 1'b0;
        end
        if (take_inst)begin
            inst_state <= I_WAIT;
        end
        else if(inst_state==I_WAIT && rvalid && rready && rid == 4'b0)begin
            inst_rdata_reg <= rdata;
            inst_state <= I_RESP;
        end
        else if (inst_state == I_RESP)begin
            inst_state <= I_IDLE;
        end
    end
    
end

assign arid = arid_reg;
assign araddr = araddr_reg;
assign arsize = arsize_reg;
assign arvalid = arvalid_reg;


endmodule
