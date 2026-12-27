module sram_axi_bridge (
    input wire        aclk,
    input wire        aresetn,

    input wire i_req, d_req, wr_req,
    input wire [2:0] i_type, d_type, wr_type,
    input wire [31:0] i_addr, d_addr, wr_addr,
    input wire [127:0] wr_data,
    input wire [3:0] wr_mask,
    output wire i_rdy, d_rdy, wr_rdy,
    output wire i_valid, d_valid, wr_done,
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

// One outstanding transaction. A write owns the bus through the B handshake,
// so a refill or a later peripheral read cannot overtake buffered write data.
localparam IDLE=3'd0, AR=3'd1, R=3'd2, WRITE=3'd3, B=3'd4;
reg [2:0] state;
reg data_owner;
reg [31:0] addr_q;
reg [2:0] type_q;
reg [127:0] payload;
reg [3:0] mask_q;
reg [1:0] beat;
reg aw_pending, w_pending;

assign wr_rdy = aresetn && state == IDLE;
assign d_rdy = wr_rdy && !wr_req;
assign i_rdy = d_rdy && !d_req;

// Zero-bubble AR issue: drive AR directly from IDLE when no write is requested;
// hold latched AR fields in AR state if arready is low.
wire        idle_rd_fire = (state == IDLE) && aresetn && !wr_req && (d_req || i_req);
wire        use_ar_reg   = (state == AR);
wire        ar_owner     = use_ar_reg ? data_owner : d_req;
wire [31:0] ar_addr_mux  = use_ar_reg ? addr_q : (d_req ? d_addr : i_addr);
wire [2:0]  ar_type_mux  = use_ar_reg ? type_q : (d_req ? d_type : i_type);

assign arid    = {3'b0, ar_owner};
assign araddr  = ar_addr_mux;
assign arlen   = ar_type_mux[2] ? 8'd3 : 8'd0;
assign arsize  = ar_type_mux[2] ? 3'd2 : ar_type_mux;
assign arburst = 2'b01;
assign arlock  = 0;
assign arcache = 0;
assign arprot  = 0;
assign arvalid = use_ar_reg || idle_rd_fire;
assign rready = state == R;
assign i_valid = rready && rvalid && !data_owner;
assign d_valid = rready && rvalid && data_owner;

assign awid = 4'd1;
assign awaddr = addr_q;
assign awlen = type_q[2] ? 8'd3 : 8'd0;
assign awsize = type_q[2] ? 3'd2 : type_q;
assign awburst = 2'b01;
assign awlock = 0;
assign awcache = 0;
assign awprot = 0;
assign awvalid = aw_pending;
assign wid = 4'd1;
assign wvalid = w_pending;
assign wlast = !type_q[2] || beat == 2'd3;
assign wdata = payload[31:0];
// Keep byte enables inactive through reset and outside valid W beats.
assign wstrb = w_pending ? mask_q : 4'b0000;
assign bready = state == B;
assign wr_done = bready && bvalid;

always @(posedge aclk) begin
    if (!aresetn) begin
        state <= IDLE;
        mask_q <= 4'b0;
        beat <= 2'b0;
        addr_q <= 32'b0;
        type_q <= 3'b010;
        data_owner <= 1'b0;
        aw_pending <= 0;
        w_pending <= 0;
    end else begin
        case (state)
            IDLE: if (wr_req) begin
                addr_q <= wr_addr;
                type_q <= wr_type;
                payload <= wr_data;
                mask_q <= wr_mask;
                beat <= 0;
                aw_pending <= 1;
                w_pending <= 1;
                state <= WRITE;
            end else if (d_req || i_req) begin
                data_owner <= d_req;
                addr_q <= d_req ? d_addr : i_addr;
                type_q <= d_req ? d_type : i_type;
                state <= arready ? R : AR;
            end
            AR: if (arready) state <= R;
            R: if (rvalid && rlast) state <= IDLE;
            WRITE: begin
                // Address and data may complete in either order.
                if (awvalid && awready) aw_pending <= 0;
                if (wvalid && wready) begin
                    if (wlast) w_pending <= 0;
                    else begin
                        payload <= {32'b0, payload[127:32]};
                        beat <= beat + 1'b1;
                    end
                end
                if ((!aw_pending || awready) && (!w_pending || (wready && wlast)))
                    state <= B;
            end
            B: if (bvalid) state <= IDLE;
            default: state <= IDLE;
        endcase
    end
end
endmodule
