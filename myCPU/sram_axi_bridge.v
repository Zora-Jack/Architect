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
localparam [1:0] L_IDLE = 2'b00;
localparam [1:0] L_WAIT = 2'b01;
localparam [1:0] L_RESP = 2'b10;
localparam [1:0] S_IDLE = 2'b00;
localparam [1:0] S_WAIT = 2'b01;
localparam [1:0] S_RESP = 2'b10;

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
reg [1:0] load_state;
reg [1:0] store_state;
reg [31:0] inst_hold_addr;
reg [1:0]  inst_hold_size;
reg [31:0] inst_rdata_reg;
reg [31:0] load_rdata_reg;
reg [3:0]  arid_reg;
reg [31:0] araddr_reg;
reg [31:0] awaddr_reg;
reg [2:0]  arsize_reg;
reg [2:0]  awsize_reg;
reg        arvalid_reg;
reg        awvalid_reg;
reg [31:0] wdata_reg;
reg [3:0]  wstrb_reg;
reg        wvalid_reg;




assign inst_sram_addr_ok = aresetn && ((inst_state==I_IDLE)||(inst_state==I_RESP));

assign inst_sram_data_ok = (inst_state==I_RESP);

assign inst_sram_rdata = inst_rdata_reg;

wire take_inst = inst_sram_req && inst_sram_addr_ok;
wire take_data = data_sram_req && data_sram_addr_ok;
wire take_load = take_data && !data_sram_wr;
wire take_store = take_data && data_sram_wr;
wire write_pending = (store_state==S_WAIT);
wire load_slot_free = (load_state==L_IDLE) || (load_state==L_RESP);
wire data_slot_free = load_slot_free && !write_pending;



assign data_sram_addr_ok = aresetn && data_slot_free && (data_sram_wr || !arvalid_reg);
assign data_sram_data_ok = (load_state==L_RESP) || (store_state==S_RESP);

assign data_sram_rdata = load_rdata_reg;


assign rready = 1'b1;
assign bready = 1'b1;

always @(posedge aclk) begin
    if (!aresetn) begin
        load_state <= L_IDLE;
    end else begin
        case (load_state)
            L_IDLE: begin
                if (take_load)
                    load_state <= L_WAIT;
            end

            L_WAIT: begin
                if (rvalid && rready && rid == 4'd1) begin
                    load_rdata_reg <= rdata;
                    load_state     <= L_RESP;
                end
            end

            L_RESP: begin
                // Deliver the old result and optionally accept the next load.
                load_state <= take_load ? L_WAIT : L_IDLE;
            end

            default: load_state <= L_IDLE;
        endcase
    end
end

// A held address and a new fetch share the same AR grant.
wire issue_inst = !arvalid_reg && !write_pending && !take_data && ((inst_state == I_HOLD) || take_inst);

always @(posedge aclk) begin
    if (!aresetn) begin
        store_state <= S_IDLE;
    end else begin
        case (store_state)
            S_IDLE: begin
                if (take_store)
                    store_state <= S_WAIT;
            end

            S_WAIT: begin
                if (bvalid && bready) begin
                    store_state     <= S_RESP;
                end
            end

            S_RESP: begin
                // Complete this store and optionally accept the next store.
                store_state <= take_store ? S_WAIT : S_IDLE;
            end

            default: store_state <= S_IDLE;
        endcase
    end
end


always @(posedge aclk) begin
    if (!aresetn) begin
        inst_state <= I_IDLE;
    end else begin
        case (inst_state)
            I_IDLE, I_RESP: begin
                if (take_inst) begin
                    if (issue_inst) begin
                        inst_state <= I_WAIT;
                    end else begin
                        inst_hold_addr <= inst_sram_addr;
                        inst_hold_size <= inst_sram_size;
                        inst_state     <= I_HOLD;
                    end
                end else begin
                    inst_state <= I_IDLE;
                end
            end

            I_HOLD: begin
                if (issue_inst)
                    inst_state <= I_WAIT;
            end

            I_WAIT: begin
                if (rvalid && rready && rid == 4'd0) begin
                    inst_rdata_reg <= rdata;
                    inst_state     <= I_RESP;
                end
            end

            default: inst_state <= I_IDLE;
        endcase
    end
end

always @(posedge aclk) begin
    if (!aresetn) begin
        arvalid_reg <= 1'b0;
    end else if (take_load) begin
        arid_reg    <= 4'd1;
        araddr_reg  <= data_sram_addr;
        arsize_reg  <= {1'b0, data_sram_size};
        arvalid_reg <= 1'b1;
    end else if (issue_inst) begin
        arid_reg    <= 4'd0;
        araddr_reg  <= (inst_state == I_HOLD) ? inst_hold_addr : inst_sram_addr;
        arsize_reg  <= {1'b0, (inst_state == I_HOLD) ? inst_hold_size : inst_sram_size};
        arvalid_reg <= 1'b1;
    end else if (arvalid_reg && arready) begin
        arvalid_reg <= 1'b0;
    end
end

always @(posedge aclk) begin
    if (!aresetn) begin
        awvalid_reg <= 1'b0;
        wvalid_reg  <= 1'b0;
    end else if (take_store) begin
        awaddr_reg  <= data_sram_addr;
        awsize_reg  <= {1'b0, data_sram_size};
        awvalid_reg <= 1'b1;

        wdata_reg   <= data_sram_wdata;
        wstrb_reg   <= data_sram_wstrb;
        wvalid_reg  <= 1'b1;
    end else begin
        if (awvalid_reg && awready)
            awvalid_reg <= 1'b0;
        if (wvalid_reg && wready)
            wvalid_reg <= 1'b0;
    end
end

assign arid = arid_reg;
assign araddr = araddr_reg;
assign arsize = arsize_reg;
assign arvalid = arvalid_reg;
assign awaddr = awaddr_reg;
assign awsize = awsize_reg;
assign awvalid = awvalid_reg;
assign wdata = wdata_reg;
assign wstrb = wstrb_reg;
assign wvalid = wvalid_reg;

endmodule
