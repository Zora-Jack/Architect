module cache #(
    parameter SPLIT_PORTS = 1,
    parameter FETCH_PAIR = 0
) (
    input  wire         clk,
    input  wire         resetn,
    input  wire         valid,
    input  wire         uncached,
    input  wire [1:0]   size,
    input  wire         op,
    input  wire [7:0]   index,
    input  wire [19:0]  tag,
    input  wire [3:0]   offset,
    input  wire [3:0]   wstrb,
    input  wire [31:0]  wdata,
    output wire         addr_ok,
    output wire         data_ok,
    output wire [31:0]  rdata,
    output wire [31:0]  adjacent,
    output wire         rd_req,
    output wire [2:0]   rd_type,
    output wire [31:0]  rd_addr,
    input  wire         rd_rdy,
    input  wire         ret_valid,
    input  wire         ret_last,
    input  wire [31:0]  ret_data,
    output wire         wr_req,
    output wire [2:0]   wr_type,
    output wire [31:0]  wr_addr,
    output wire [3:0]   wr_wstrb,
    output wire [127:0] wr_data,
    input  wire         wr_rdy
);
    localparam [2:0] INIT    = 3'd0,
                     IDLE    = 3'd1,
                     LOOKUP  = 3'd2,
                     MISS    = 3'd3,
                     REPLACE = 3'd4,
                     REFILL  = 3'd5;
    localparam [2:0] LINE_TYPE = 3'b100;

    reg [2:0] state;
    reg [7:0] init_index;

    reg        req_uncached;
    reg [1:0]  req_size, req_low;
    reg        req_op;
    reg [7:0]  req_index;
    reg [19:0] req_tag;
    reg [1:0]  req_bank;
    reg [3:0]  req_wstrb;
    reg [31:0] req_wdata;

    // One-entry Write Buffer. The old entry writes while a new hit can replace it.
    reg        wb_valid;
    reg        wb_way;
    reg [7:0]  wb_index;
    reg [1:0]  wb_bank;
    reg [3:0]  wb_wstrb;
    reg [31:0] wb_wdata;

    reg [255:0] dirty0, dirty1, lru;
    reg         miss_way;
    reg [19:0]  victim_tag;
    reg         writeback_pending;
    reg [1:0]   refill_bank;

    wire [20:0] tagv [0:1];
    wire [127:0] way_data [0:1];
    wire hit0 = tagv[0][0] && tagv[0][20:1] == req_tag;
    wire hit1 = tagv[1][0] && tagv[1][20:1] == req_tag;
    wire hit = !req_uncached && (hit0 || hit1);
    wire hit_way = hit1;
    wire [31:0] way0_word = way_data[0][32 * req_bank +: 32];
    wire [31:0] way1_word = way_data[1][32 * req_bank +: 32];

    // The second word must belong to the same verified instruction line.
    // Zero is not a branch encoding, so a refill or SUC forces scalar replay.
    wire [1:0] next_bank = req_bank + 2'd1;
    wire [31:0] next_word = hit_way ? way_data[1][32 * next_bank +: 32] :
                                      way_data[0][32 * next_bank +: 32];
    assign adjacent = (FETCH_PAIR && state == LOOKUP && hit && req_bank != 3)
                    ? next_word : 32'b0;

    wire replace_way = !tagv[0][0] ? 1'b0 :
                       !tagv[1][0] ? 1'b1 : lru[req_index];
    wire victim_in_write_buffer = wb_valid && wb_index == req_index &&
                                  wb_way == replace_way;
    wire victim_dirty = tagv[replace_way][0] &&
                        (victim_in_write_buffer ||
                         (replace_way ? dirty1[req_index] : dirty0[req_index]));

    // Independent read and write ports allow even a busy bank to accept
    // a load. The single-port configuration is retained for the ICache.
    wire write_conflict = !SPLIT_PORTS && !op && wb_valid && wb_bank == offset[3:2];
    wire lookup_slot = resetn && (state == IDLE || state == LOOKUP) && !write_conflict;
    // Paired fetch reads two banks in parallel with issue qualification.
    // No read here starts a bus transaction or changes the request buffer:
    // accept still requires valid and addr_ok, and SUC never hits.
    wire lookup_ram_read = lookup_slot && (FETCH_PAIR || (valid && !uncached));
    assign addr_ok = lookup_slot && (state == IDLE || hit);
    wire accept = valid && addr_ok;
    wire store_hit = resetn && state == LOOKUP && req_op && hit;

    wire init_write = resetn && state == INIT;
    wire victim_read = resetn && state == MISS && writeback_pending && !req_uncached;
    wire refill_beat = resetn && state == REFILL && ret_valid;
    wire refill_done = refill_beat && ret_last;
    wire refill_read_response = refill_beat && !req_op && (req_uncached || refill_bank == req_bank);

    assign data_ok = resetn && ((state == LOOKUP && (hit || req_op)) ||
                               refill_read_response);
    // A hit in the same way and set names the same physical line: no
    // replacement can intervene between these consecutive LOOKUPs.
    wire forward_store = wb_valid && wb_index == req_index &&
                         wb_bank == req_bank && wb_way == hit_way;
    wire [31:0] hit_word = hit_way ? way1_word : way0_word;
    wire [31:0] merged_word;
    genvar lane;
    generate
        for (lane = 0; lane < 4; lane = lane + 1) begin : gen_store_forward
            assign merged_word[8*lane +: 8] = forward_store && wb_wstrb[lane] ?
                wb_wdata[8*lane +: 8] : hit_word[8*lane +: 8];
        end
    endgenerate
    assign rdata = refill_read_response ? ret_data : merged_word;

    // The bridge captures a whole victim at once. A bypass store has no refill.
    wire [31:0] req_addr = {req_tag, req_index, req_bank, req_low};
    assign wr_req = resetn && state == REPLACE && writeback_pending && wr_rdy;
    assign wr_type = req_uncached ? {1'b0, req_size} : LINE_TYPE;
    assign wr_addr = req_uncached ? req_addr : {victim_tag, req_index, 4'b0};
    assign wr_wstrb = req_uncached ? req_wstrb : 4'b1111;
    assign wr_data = req_uncached ? {96'b0, req_wdata} : way_data[miss_way];

    assign rd_req = resetn && state == REPLACE && !writeback_pending;
    assign rd_type = req_uncached ? {1'b0, req_size} : LINE_TYPE;
    assign rd_addr = req_uncached ? req_addr : {req_tag, req_index, 4'b0};

    wire [31:0] refill_word;
    genvar byte_id;
    generate
        for (byte_id = 0; byte_id < 4; byte_id = byte_id + 1) begin : gen_refill_byte
            wire from_store = req_op && refill_bank == req_bank && req_wstrb[byte_id];
            assign refill_word[8 * byte_id +: 8] = from_store ?
                req_wdata[8 * byte_id +: 8] : ret_data[8 * byte_id +: 8];
        end
    endgenerate

    genvar way, bank;
    generate
        for (way = 0; way < 2; way = way + 1) begin : gen_way
            localparam WAY = (way == 1);
            wire tag_write = init_write || (refill_done && !req_uncached && miss_way == WAY);
            wire [7:0] tag_addr = init_write ? init_index :
                                  (tag_write ? req_index : index);
            wire [20:0] tag_input = init_write ? 21'b0 : {req_tag, 1'b1};
            cache_tagv_ram u_tagv (
                .clka(clk), .ena(tag_write || lookup_ram_read), .wea(tag_write),
                .addra(tag_addr), .dina(tag_input), .douta(tagv[way])
            );

            for (bank = 0; bank < 4; bank = bank + 1) begin : gen_bank
                localparam [1:0] BANK = bank;
                wire bank_lookup = lookup_ram_read && !op &&
                    (offset[3:2] == BANK || (FETCH_PAIR && BANK != 0 && offset[3:2] == BANK-1));
                wire bank_replace = victim_read && miss_way == WAY;
                wire bank_refill = refill_beat && !req_uncached && miss_way == WAY && refill_bank == BANK;
                wire bank_store = resetn && wb_valid && wb_way == WAY && wb_bank == BANK;
                wire [7:0] bank_addr = bank_store ? wb_index :
                                       ((bank_refill || bank_replace) ? req_index : index);
                wire [3:0] bank_we = bank_store ? wb_wstrb :
                                     (bank_refill ? 4'b1111 : 4'b0000);
                wire [31:0] bank_input = bank_store ? wb_wdata : refill_word;
                if (SPLIT_PORTS) begin : gen_split
                    cache_rw_bank u_bank (
                        .clk(clk), .read_en(bank_lookup || bank_replace),
                        .read_addr(bank_replace ? req_index : index),
                        .write_addr(bank_store ? wb_index : req_index),
                        .write_mask(bank_we), .write_data(bank_input),
                        .read_data(way_data[way][32 * bank +: 32])
                    );
                end else begin : gen_single
                    cache_data_bank_ram u_bank (
                        .clka(clk), .ena(bank_lookup || bank_replace || bank_refill || bank_store),
                        .wea(bank_we), .addra(bank_addr), .dina(bank_input),
                        .douta(way_data[way][32 * bank +: 32])
                    );
                end
            end
        end
    endgenerate

    always @(posedge clk) begin
        if (accept) begin
            req_uncached <= uncached;
            req_size  <= size;
            req_low   <= offset[1:0];
            req_op    <= op;
            req_index <= index;
            req_tag   <= tag;
            req_bank  <= offset[3:2];
            req_wstrb <= wstrb;
            req_wdata <= wdata;
        end
    end

    always @(posedge clk) begin
        if (!resetn)
            wb_valid <= 1'b0;
        else
            wb_valid <= store_hit;

        if (store_hit) begin
            wb_way   <= hit_way;
            wb_index <= req_index;
            wb_bank  <= req_bank;
            wb_wstrb <= req_wstrb;
            wb_wdata <= req_wdata;
        end
    end

    always @(posedge clk) begin
        if (!resetn) begin
            dirty0 <= 256'b0;
            dirty1 <= 256'b0;
            lru    <= 256'b0;
        end else begin
            if (wb_valid) begin
                if (wb_way)
                    dirty1[wb_index] <= 1'b1;
                else
                    dirty0[wb_index] <= 1'b1;
            end
            if (state == LOOKUP && hit)
                lru[req_index] <= !hit_way;
            if (refill_done && !req_uncached) begin
                if (miss_way)
                    dirty1[req_index] <= req_op;
                else
                    dirty0[req_index] <= req_op;
                lru[req_index] <= !miss_way;
            end
        end
    end

    always @(posedge clk) begin
        if (!resetn) begin
            state             <= INIT;
            init_index        <= 8'b0;
            writeback_pending <= 1'b0;
            refill_bank       <= 2'b0;
        end else begin
            case (state)
                INIT: begin
                    init_index <= init_index + 8'd1;
                    if (init_index == 8'hff)
                        state <= IDLE;
                end

                IDLE: begin
                    if (accept)
                        state <= LOOKUP;
                end

                LOOKUP: begin
                    if (hit) begin
                        state <= accept ? LOOKUP : IDLE;
                    end else begin
                        // Save victim metadata before a speculative tag read
                        // can replace the RAM outputs at this same edge.
                        miss_way          <= replace_way;
                        victim_tag        <= tagv[replace_way][20:1];
                        writeback_pending <= req_uncached ? req_op : victim_dirty;
                        state             <= MISS;
                    end
                end

                MISS: begin
                    state <= REPLACE;
                end

                REPLACE: begin
                    if (wr_req) begin
                        writeback_pending <= 1'b0;
                        if (req_uncached)
                            state <= IDLE;
                    end else if (rd_req && rd_rdy) begin
                        refill_bank <= 2'b0;
                        state       <= REFILL;
                    end
                end

                REFILL: begin
                    if (refill_beat)
                        refill_bank <= refill_bank + 2'd1;
                    if (refill_done)
                        state <= IDLE;
                end

                default: state <= INIT;
            endcase
        end
    end
endmodule

// One synchronous read and one byte-enabled write per cycle. Never read
// a lane that is being overwritten at the same address: return the new
// byte explicitly, independent of the FPGA RAM collision mode. The newer
// store still in the Write Buffer takes priority over this bank output.
module cache_rw_bank(
    input wire clk, read_en,
    input wire [7:0] read_addr, write_addr,
    input wire [3:0] write_mask,
    input wire [31:0] write_data,
    output wire [31:0] read_data
);
    genvar b;
    generate
        for (b = 0; b < 4; b = b + 1) begin : gen_byte
            (* ram_style = "block" *) reg [7:0] mem [0:255];
            reg [7:0] ram_q, bypass_q;
            reg select_bypass;
            wire collision = write_mask[b] && read_addr == write_addr;
            always @(posedge clk) begin
                if (write_mask[b])
                    mem[write_addr] <= write_data[8*b +: 8];
                if (read_en && !collision)
                    ram_q <= mem[read_addr];
                if (read_en) begin
                    select_bypass <= collision;
                    bypass_q <= write_data[8*b +: 8];
                end
            end
            assign read_data[8*b +: 8] = select_bypass ? bypass_q : ram_q;
        end
    endgenerate
endmodule

// Single-port synchronous RAMs inferred from RTL, with one cycle read latency.
module cache_tagv_ram(input wire clka, ena, wea, input wire [7:0] addra,
                      input wire [20:0] dina, output reg [20:0] douta);
    (* ram_style = "block" *) reg [20:0] mem [0:255];
    always @(posedge clka)
        if (ena) begin
            if (wea) mem[addra] <= dina;
            else douta <= mem[addra];
        end
endmodule

module cache_data_bank_ram(input wire clka, ena, input wire [3:0] wea,
                           input wire [7:0] addra, input wire [31:0] dina,
                           output reg [31:0] douta);
    (* ram_style = "block" *) reg [31:0] mem [0:255];
    integer lane;
    always @(posedge clka)
        if (ena) begin
            for (lane = 0; lane < 4; lane = lane + 1)
                if (wea[lane])
                    mem[addra][lane*8 +: 8] <= dina[lane*8 +: 8];
            if (!wea) douta <= mem[addra];
        end
endmodule
