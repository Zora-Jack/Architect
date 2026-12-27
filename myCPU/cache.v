module cache #(
    parameter DUAL_FETCH = 0,
    parameter DUAL_MEM   = 0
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
    input  wire         wdata_e2_en,
    input  wire [31:0]  wdata_e2,
    // Secondary simultaneous memory port (used when DUAL_MEM != 0; at most 1 store per pair)
    input  wire         p1_valid,
    input  wire         p1_uncached,
    input  wire [1:0]   p1_size,
    input  wire         p1_op,
    input  wire [7:0]   p1_index,
    input  wire [19:0]  p1_tag,
    input  wire [3:0]   p1_offset,
    input  wire [3:0]   p1_wstrb,
    input  wire [31:0]  p1_wdata,
    output wire         addr_ok,
    output wire         data_ok,
    output wire [31:0]  rdata,
    output wire [31:0]  p1_rdata,
    output wire [2:0]   rdata_cnt,
    output wire [31:0]  rdata2,
    output wire [31:0]  rdata3,
    output wire [31:0]  rdata4,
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
                     REFILL  = 3'd5,
                     P1_READ = 3'd6;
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

    // Port 1 latched request & rare-miss sequential replay state (DUAL_MEM != 0)
    reg        p1_req_valid;
    reg        p1_req_uncached;
    reg [1:0]  p1_req_size, p1_req_low;
    reg        p1_req_op;
    reg [7:0]  p1_req_index;
    reg [19:0] p1_req_tag;
    reg [1:0]  p1_req_bank;
    reg [3:0]  p1_req_wstrb;
    reg [31:0] p1_req_wdata;
    reg        p1_replay;
    reg [31:0] p0_saved_rdata;

    wire p1_active    = (DUAL_MEM != 0) && p1_req_valid;
    wire p1_replay_en = (DUAL_MEM != 0) && p1_replay;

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
    reg         refill_resp_sent;
    reg [3:0]   fill_valid;
    reg [31:0]  fill_buf [0:3];

    // One-entry post-refill Victim Writeback Buffer: lets refill read precede dirty eviction writeback.
    reg         vbuf_valid;
    reg [31:0]  vbuf_addr;
    reg [127:0] vbuf_data;

    // Snapshot of a Write-Buffer entry writing BRAM on the same edge as a new lookup read.
    reg         fwd_old_valid;
    reg         p1_fwd_old_valid;
    reg         fwd_old_way;
    reg [3:0]   fwd_old_wstrb;
    reg [31:0]  fwd_old_wdata;

    wire [20:0]  tagv        [0:1];
    wire [127:0] way_data    [0:1];
    wire [20:0]  p1_tagv     [0:1];
    wire [127:0] p1_way_data [0:1];

    wire hit0 = tagv[0][0] && tagv[0][20:1] == req_tag;
    wire hit1 = tagv[1][0] && tagv[1][20:1] == req_tag;
    wire hit = !req_uncached && (hit0 || hit1);
    wire hit_way = hit1;

    wire p1_hit0 = p1_tagv[0][0] && p1_tagv[0][20:1] == p1_req_tag;
    wire p1_hit1 = p1_tagv[1][0] && p1_tagv[1][20:1] == p1_req_tag;
    wire p1_hit  = (DUAL_MEM != 0) && !p1_req_uncached && (p1_hit0 || p1_hit1);
    wire p1_hit_way = p1_hit1;
    wire both_hit   = hit && (!p1_active || p1_hit);

    wire [31:0] way0_word  = way_data[0][32 * req_bank +: 32];
    wire [31:0] way1_word  = way_data[1][32 * req_bank +: 32];
    wire [1:0]  req_bank_p1 = req_bank + 2'd1;
    wire [1:0]  req_bank_p2 = req_bank + 2'd2;
    wire [1:0]  req_bank_p3 = req_bank + 2'd3;
    wire [31:0] way0_word2 = way_data[0][32 * req_bank_p1 +: 32];
    wire [31:0] way1_word2 = way_data[1][32 * req_bank_p1 +: 32];
    wire [31:0] way0_word3 = way_data[0][32 * req_bank_p2 +: 32];
    wire [31:0] way1_word3 = way_data[1][32 * req_bank_p2 +: 32];
    wire [31:0] way0_word4 = way_data[0][32 * req_bank_p3 +: 32];
    wire [31:0] way1_word4 = way_data[1][32 * req_bank_p3 +: 32];

    wire [31:0] p1_way0_word = p1_way_data[0][32 * p1_req_bank +: 32];
    wire [31:0] p1_way1_word = p1_way_data[1][32 * p1_req_bank +: 32];

    // Per-way byte-level store-to-load forwarding in parallel with tag compare:
    // Priority: current Write Buffer (younger) > snapshotted previous Write Buffer > BRAM.
    wire wb_match_set    = wb_valid && wb_index == req_index && wb_bank == req_bank;
    wire p1_wb_match_set = (DUAL_MEM != 0) && wb_valid && wb_index == p1_req_index && wb_bank == p1_req_bank;
    wire [31:0] way0_fwd_word;
    wire [31:0] way1_fwd_word;
    wire [31:0] p1_way0_fwd_word;
    wire [31:0] p1_way1_fwd_word;
    genvar fwd_b;
    generate
        for (fwd_b = 0; fwd_b < 4; fwd_b = fwd_b + 1) begin : gen_fwd_byte
            wire w0_wb  = wb_match_set && !wb_way && wb_wstrb[fwd_b];
            wire w0_old = fwd_old_valid && !fwd_old_way && fwd_old_wstrb[fwd_b];
            assign way0_fwd_word[8 * fwd_b +: 8] = w0_wb  ? wb_wdata[8 * fwd_b +: 8] :
                                                   w0_old ? fwd_old_wdata[8 * fwd_b +: 8] :
                                                            way0_word[8 * fwd_b +: 8];

            wire w1_wb  = wb_match_set && wb_way && wb_wstrb[fwd_b];
            wire w1_old = fwd_old_valid && fwd_old_way && fwd_old_wstrb[fwd_b];
            assign way1_fwd_word[8 * fwd_b +: 8] = w1_wb  ? wb_wdata[8 * fwd_b +: 8] :
                                                   w1_old ? fwd_old_wdata[8 * fwd_b +: 8] :
                                                            way1_word[8 * fwd_b +: 8];

            wire p1_w0_wb  = p1_wb_match_set && !wb_way && wb_wstrb[fwd_b];
            wire p1_w0_old = p1_fwd_old_valid && !fwd_old_way && fwd_old_wstrb[fwd_b];
            assign p1_way0_fwd_word[8 * fwd_b +: 8] = p1_w0_wb  ? wb_wdata[8 * fwd_b +: 8] :
                                                      p1_w0_old ? fwd_old_wdata[8 * fwd_b +: 8] :
                                                                  p1_way0_word[8 * fwd_b +: 8];

            wire p1_w1_wb  = p1_wb_match_set && wb_way && wb_wstrb[fwd_b];
            wire p1_w1_old = p1_fwd_old_valid && fwd_old_way && fwd_old_wstrb[fwd_b];
            assign p1_way1_fwd_word[8 * fwd_b +: 8] = p1_w1_wb  ? wb_wdata[8 * fwd_b +: 8] :
                                                      p1_w1_old ? fwd_old_wdata[8 * fwd_b +: 8] :
                                                                  p1_way1_word[8 * fwd_b +: 8];
        end
    endgenerate

    // Same-cycle Port-0 Store -> Port-1 Load byte forwarding (ST+LD same word in LOOKUP)
    wire [31:0] p1_hit_word        = p1_hit_way ? p1_way1_fwd_word : p1_way0_fwd_word;
    wire        p0_to_p1_same_word = p1_active && req_op && !p1_req_op &&
                                     (req_tag == p1_req_tag) &&
                                     (req_index == p1_req_index) &&
                                     (req_bank == p1_req_bank);
    wire [31:0] p0_lookup_wdata    = wdata_e2_en ? wdata_e2 : req_wdata;
    wire [31:0] p1_lookup_rdata;
    genvar p1_b;
    generate
        for (p1_b = 0; p1_b < 4; p1_b = p1_b + 1) begin : gen_p0_to_p1_fwd
            assign p1_lookup_rdata[8 * p1_b +: 8] =
                (p0_to_p1_same_word && req_wstrb[p1_b]) ? p0_lookup_wdata[8 * p1_b +: 8] :
                                                          p1_hit_word[8 * p1_b +: 8];
        end
    endgenerate

    wire replace_way = !tagv[0][0] ? 1'b0 :
                       !tagv[1][0] ? 1'b1 : lru[req_index];
    wire victim_in_write_buffer = wb_valid && wb_index == req_index &&
                                  wb_way == replace_way;
    wire victim_dirty = tagv[replace_way][0] &&
                        (victim_in_write_buffer ||
                         (replace_way ? dirty1[req_index] : dirty0[req_index]));

    // Simple Dual-Port / Mirrored data banks + store-to-load forwarding eliminate hit-write bank stalls.
    // On u_icache (DUAL_FETCH != 0, read-only during IDLE/LOOKUP), speculatively enable BRAM read
    // from registered lookup_slot so fetch_redirect/inst_sram_req never feed BRAM ENARDEN pins.
    wire lookup_slot        = resetn && (state == IDLE || state == LOOKUP);
    wire lookup_ram_read    = (DUAL_FETCH != 0) ? lookup_slot : (valid && lookup_slot && !uncached);
    wire p1_lookup_ram_read = (DUAL_MEM != 0) && p1_valid && valid && lookup_slot && !p1_uncached;
    wire p1_read_en         = (DUAL_MEM != 0) && resetn && (state == P1_READ) && !req_uncached;
    wire lookup_addr_ok     = lookup_slot && (state == IDLE || both_hit);
    wire store_hit0         = resetn && (state == LOOKUP) && hit && req_op;
    wire store_hit1         = (DUAL_MEM != 0) && resetn && (state == LOOKUP) && both_hit && p1_active && p1_req_op;

    wire init_write = resetn && state == INIT;
    wire victim_read = resetn && state == MISS && writeback_pending && !req_uncached;
    wire refill_beat = resetn && state == REFILL && ret_valid;
    wire refill_done = refill_beat && ret_last;
    wire refill_read_response = refill_beat && !req_op && !refill_resp_sent &&
                                (req_uncached || refill_bank == req_bank);
    wire refill_buf_response  = resetn && state == REFILL && !req_uncached && !req_op &&
                                !refill_resp_sent && fill_valid[req_bank];
    wire refill_data_fire     = refill_read_response || refill_buf_response;

    // Hit-under-refill streaming on ICache (DUAL_MEM == 0). Disabled on dual-port DCache so
    // data_sram_addr_ok depends solely on registered state and tag-hit (breaks EX->TLB->addr_ok path).
    wire refill_same_line = !op && !uncached && (tag == req_tag) && (index == req_index);
    wire refill_stream_ok = (DUAL_MEM == 0) && resetn && (state == REFILL) && !req_uncached && !req_op &&
                            !refill_done && (refill_resp_sent || refill_data_fire) &&
                            ((DUAL_FETCH == 0) || (refill_bank <= 2'd1)) &&
                            refill_same_line;
    assign addr_ok = lookup_addr_ok || refill_stream_ok;
    wire accept        = valid && lookup_addr_ok;
    wire p1_accept     = (DUAL_MEM != 0) && p1_valid && accept;
    wire stream_accept = valid && refill_stream_ok;

    wire [2:0] refill_cnt = 3'd1;
    wire [2:0] lookup_cnt = (DUAL_FETCH != 0) ? (3'd4 - {1'b0, req_bank}) : 3'd1;

    wire lookup_data_ok = (state == LOOKUP) && (both_hit || (!p1_active && req_op));
    assign data_ok   = resetn && (lookup_data_ok || (refill_data_fire && !p1_active));
    assign rdata_cnt = !data_ok ? 3'd0 :
                       (state == LOOKUP && hit) ? lookup_cnt : refill_cnt;

    wire [31:0] p0_cur_rdata = refill_read_response ? ret_data :
                               refill_buf_response  ? fill_buf[req_bank] :
                                                      (hit_way ? way1_fwd_word : way0_fwd_word);
    assign rdata    = p1_replay_en ? p0_saved_rdata : p0_cur_rdata;
    assign p1_rdata = p1_replay_en ? p0_cur_rdata   : p1_lookup_rdata;
    assign rdata2   = hit_way ? way1_word2 : way0_word2;
    assign rdata3   = hit_way ? way1_word3 : way0_word3;
    assign rdata4   = hit_way ? way1_word4 : way0_word4;

    // The bridge captures a whole victim at once. A bypass store has no refill.
    // Cached dirty victims are buffered in vbuf and drained after the refill completes.
    wire [31:0] req_addr = {req_tag, req_index, req_bank, req_low};
    wire        vbuf_wr_req   = resetn && vbuf_valid && wr_rdy;
    wire        unc_wr_req    = resetn && (state == REPLACE) && req_uncached &&
                                writeback_pending && !vbuf_valid && wr_rdy;
    assign wr_req   = vbuf_wr_req || unc_wr_req;
    assign wr_type  = vbuf_wr_req ? LINE_TYPE : {1'b0, req_size};
    assign wr_addr  = vbuf_wr_req ? vbuf_addr : req_addr;
    assign wr_wstrb = vbuf_wr_req ? 4'b1111   : req_wstrb;
    assign wr_data  = vbuf_wr_req ? vbuf_data : {96'b0, req_wdata};

    // Issue refill read immediately on REPLACE (even on the same cycle dirty victim enters vbuf),
    // waiting only if a prior vbuf entry has not yet been handed off to the bridge.
    assign rd_req = resetn && (state == REPLACE) && !vbuf_valid &&
                    !(req_uncached && writeback_pending);
    assign rd_type = req_uncached ? {1'b0, req_size} : LINE_TYPE;
    assign rd_addr = req_uncached ? req_addr : {req_tag, req_index, 4'b0};

    // Promotion of secondary Port 1 op into primary Port 0 FSM after a rare miss/uncached op.
    wire promote_p1_lookup = (DUAL_MEM != 0) && (state == LOOKUP)  && hit && p1_active && !p1_hit;
    wire promote_p1_refill = (DUAL_MEM != 0) && (state == REFILL)  && refill_done && p1_active;
    wire promote_p1_unc_wr = (DUAL_MEM != 0) && (state == REPLACE) && req_uncached &&
                             writeback_pending && unc_wr_req && p1_active;
    wire promote_p1        = promote_p1_lookup || promote_p1_refill || promote_p1_unc_wr;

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
                                  (tag_write ? req_index :
                                   p1_read_en ? req_index : index);
            wire [20:0] tag_input = init_write ? 21'b0 : {req_tag, 1'b1};
            if (DUAL_MEM != 0) begin : gen_dp_tagv
                cache_tagv_ram_dp u_tagv (
                    .clka(clk), .ena(tag_write || lookup_ram_read || p1_read_en), .wea(tag_write),
                    .addra(tag_addr), .dina(tag_input), .douta(tagv[way]),
                    .enb(p1_lookup_ram_read), .addrb(p1_index), .doutb(p1_tagv[way])
                );
            end else begin : gen_sp_tagv
                cache_tagv_ram u_tagv (
                    .clka(clk), .ena(tag_write || lookup_ram_read), .wea(tag_write),
                    .addra(tag_addr), .dina(tag_input), .douta(tagv[way])
                );
                assign p1_tagv[way] = 21'b0;
            end

            for (bank = 0; bank < 4; bank = bank + 1) begin : gen_bank
                localparam [1:0] BANK = bank;
                wire bank_lookup  = (lookup_ram_read && !op && ((DUAL_FETCH != 0) || (offset[3:2] == BANK))) ||
                                    (p1_read_en && !req_op && (req_bank == BANK));
                wire bank_replace = victim_read && miss_way == WAY;
                wire bank_refill  = refill_beat && !req_uncached && miss_way == WAY && refill_bank == BANK;
                wire bank_store   = resetn && wb_valid && wb_way == WAY && wb_bank == BANK;
                wire [7:0] bank_waddr = bank_store ? wb_index : req_index;
                wire [3:0] bank_we    = bank_store ? wb_wstrb :
                                        (bank_refill ? 4'b1111 : 4'b0000);
                wire [31:0] bank_input = bank_store ? wb_wdata : refill_word;
                wire [7:0] bank_raddr  = (bank_replace || p1_read_en) ? req_index : index;
                cache_data_bank_ram u_bank (
                    .clk(clk),
                    .ena(bank_refill || bank_store),
                    .wea(bank_we), .addra(bank_waddr), .dina(bank_input),
                    .enb(bank_lookup || bank_replace),
                    .addrb(bank_raddr),
                    .doutb(way_data[way][32 * bank +: 32])
                );

                if (DUAL_MEM != 0) begin : gen_p1_bank
                    wire p1_bank_lookup = p1_lookup_ram_read && !p1_op && (p1_offset[3:2] == BANK);
                    cache_data_bank_ram u_bank_p1 (
                        .clk(clk),
                        .ena(bank_refill || bank_store),
                        .wea(bank_we), .addra(bank_waddr), .dina(bank_input),
                        .enb(p1_bank_lookup),
                        .addrb(p1_index),
                        .doutb(p1_way_data[way][32 * bank +: 32])
                    );
                end else begin : gen_no_p1_bank
                    assign p1_way_data[way][32 * bank +: 32] = 32'b0;
                end
            end
        end
    endgenerate

    always @(posedge clk) begin
        if (!resetn) begin
            p1_req_valid   <= 1'b0;
            p1_replay      <= 1'b0;
            p0_saved_rdata <= 32'b0;
        end else begin
            if (accept) begin
                req_uncached <= uncached;
                req_size     <= size;
                req_low      <= offset[1:0];
                req_op       <= op;
                req_index    <= index;
                req_tag      <= tag;
                req_bank     <= offset[3:2];
                req_wstrb    <= wstrb;
                req_wdata    <= wdata;

                p1_req_valid <= p1_accept;
                if (p1_accept) begin
                    p1_req_uncached <= p1_uncached;
                    p1_req_size     <= p1_size;
                    p1_req_low      <= p1_offset[1:0];
                    p1_req_op       <= p1_op;
                    p1_req_index    <= p1_index;
                    p1_req_tag      <= p1_tag;
                    p1_req_bank     <= p1_offset[3:2];
                    p1_req_wstrb    <= p1_wstrb;
                    p1_req_wdata    <= p1_wdata;
                end
            end else if (promote_p1) begin
                req_uncached <= p1_req_uncached;
                req_size     <= p1_req_size;
                req_low      <= p1_req_low;
                req_op       <= p1_req_op;
                req_index    <= p1_req_index;
                req_tag      <= p1_req_tag;
                req_bank     <= p1_req_bank;
                req_wstrb    <= p1_req_wstrb;
                req_wdata    <= (promote_p1_lookup && p1_req_op && wdata_e2_en) ? wdata_e2 : p1_req_wdata;
                p1_req_valid <= 1'b0;
            end else if (stream_accept) begin
                req_size <= size;
                req_low  <= offset[1:0];
                req_bank <= offset[3:2];
            end else if (state == LOOKUP && !hit) begin
                // Capture late store data from E2 (MEM) for cached store misses & uncached stores.
                if (req_op && wdata_e2_en)
                    req_wdata <= wdata_e2;
                if (p1_active && p1_req_op && wdata_e2_en)
                    p1_req_wdata <= wdata_e2;
            end

            if (promote_p1)
                p1_replay <= 1'b1;
            else if (data_ok || accept)
                p1_replay <= 1'b0;

            if (promote_p1_lookup && !req_op)
                p0_saved_rdata <= p0_cur_rdata;
            else if (state == REFILL && p1_active && refill_read_response)
                p0_saved_rdata <= ret_data;
        end
    end

    always @(posedge clk) begin
        if (!resetn) begin
            fwd_old_valid    <= 1'b0;
            p1_fwd_old_valid <= 1'b0;
        end else if (accept) begin
            fwd_old_valid    <= !op && !uncached && wb_valid &&
                                wb_index == index && wb_bank == offset[3:2];
            p1_fwd_old_valid <= p1_accept && !p1_op && !p1_uncached && wb_valid &&
                                wb_index == p1_index && wb_bank == p1_offset[3:2];
            fwd_old_way      <= wb_way;
            fwd_old_wstrb    <= wb_wstrb;
            fwd_old_wdata    <= wb_wdata;
        end else if (p1_read_en) begin
            fwd_old_valid    <= !req_op && wb_valid &&
                                wb_index == req_index && wb_bank == req_bank;
            p1_fwd_old_valid <= 1'b0;
            fwd_old_way      <= wb_way;
            fwd_old_wstrb    <= wb_wstrb;
            fwd_old_wdata    <= wb_wdata;
        end else begin
            fwd_old_valid    <= 1'b0;
            p1_fwd_old_valid <= 1'b0;
        end
    end

    always @(posedge clk) begin
        if (!resetn)
            wb_valid <= 1'b0;
        else
            wb_valid <= store_hit0 || store_hit1;

        if (store_hit0) begin
            wb_way   <= hit_way;
            wb_index <= req_index;
            wb_bank  <= req_bank;
            wb_wstrb <= req_wstrb;
            wb_wdata <= wdata_e2_en ? wdata_e2 : req_wdata;
        end else if (store_hit1) begin
            wb_way   <= p1_hit_way;
            wb_index <= p1_req_index;
            wb_bank  <= p1_req_bank;
            wb_wstrb <= p1_req_wstrb;
            wb_wdata <= wdata_e2_en ? wdata_e2 : p1_req_wdata;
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
            if (state == LOOKUP && hit) begin
                if (p1_active && p1_hit) begin
                    if (req_index == p1_req_index) begin
                        lru[req_index] <= !p1_hit_way;
                    end else begin
                        lru[req_index]    <= !hit_way;
                        lru[p1_req_index] <= !p1_hit_way;
                    end
                end else begin
                    lru[req_index] <= !hit_way;
                end
            end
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
            refill_resp_sent  <= 1'b0;
            fill_valid        <= 4'b0;
            vbuf_valid        <= 1'b0;
            vbuf_addr         <= 32'b0;
            vbuf_data         <= 128'b0;
        end else begin
            if (vbuf_wr_req)
                vbuf_valid <= 1'b0;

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
                    if (both_hit) begin
                        state <= accept ? LOOKUP : IDLE;
                    end else if (promote_p1_lookup) begin
                        state <= P1_READ;
                    end else begin
                        // Save victim metadata before a speculative tag read
                        // can replace the RAM outputs at this same edge.
                        miss_way          <= replace_way;
                        victim_tag        <= tagv[replace_way][20:1];
                        writeback_pending <= req_uncached ? req_op : victim_dirty;
                        // Skip MISS state when no BRAM victim read is needed.
                        state             <= (!req_uncached && victim_dirty) ? MISS : REPLACE;
                    end
                end

                MISS: begin
                    // Wait if a prior victim writeback is still waiting to hand off to the bridge.
                    if (!vbuf_valid)
                        state <= REPLACE;
                end

                REPLACE: begin
                    if (req_uncached && writeback_pending) begin
                        if (unc_wr_req) begin
                            writeback_pending <= 1'b0;
                            state             <= p1_active ? P1_READ : IDLE;
                        end
                    end else begin
                        if (!req_uncached && writeback_pending) begin
                            vbuf_valid        <= 1'b1;
                            vbuf_addr         <= {victim_tag, req_index, 4'b0};
                            vbuf_data         <= way_data[miss_way];
                            writeback_pending <= 1'b0;
                        end
                        if (rd_req && rd_rdy) begin
                            refill_bank      <= 2'b0;
                            refill_resp_sent <= req_op;
                            fill_valid       <= 4'b0;
                            state            <= REFILL;
                        end
                    end
                end

                REFILL: begin
                    if (refill_beat) begin
                        refill_bank <= refill_bank + 2'd1;
                        if (!req_uncached) begin
                            fill_valid[refill_bank] <= 1'b1;
                            fill_buf[refill_bank]   <= refill_word;
                        end
                    end
                    if (stream_accept)
                        refill_resp_sent <= 1'b0;
                    else if (refill_data_fire)
                        refill_resp_sent <= 1'b1;
                    if (refill_done)
                        state <= p1_active ? P1_READ : IDLE;
                end

                P1_READ: begin
                    state <= LOOKUP;
                end

                default: state <= INIT;
            endcase
        end
    end
endmodule

// Single-port synchronous RAM inferred from RTL, with one cycle read latency.
module cache_tagv_ram(input wire clka, ena, wea, input wire [7:0] addra,
                      input wire [20:0] dina, output reg [20:0] douta);
    (* ram_style = "block" *) reg [20:0] mem [0:255];
    always @(posedge clka)
        if (ena) begin
            if (wea) mem[addra] <= dina;
            else douta <= mem[addra];
        end
endmodule

// True Dual-Port synchronous TagV RAM (1RW Port A + 1R Port B) in a single BRAM18K.
module cache_tagv_ram_dp(input wire clka, ena, wea, input wire [7:0] addra,
                         input wire [20:0] dina, output reg [20:0] douta,
                         input wire enb, input wire [7:0] addrb,
                         output reg [20:0] doutb);
    (* ram_style = "block" *) reg [20:0] mem [0:255];
    always @(posedge clka)
        if (ena) begin
            if (wea) mem[addra] <= dina;
            else douta <= mem[addra];
        end
    always @(posedge clka)
        if (enb)
            doutb <= mem[addrb];
endmodule

// Simple Dual-Port synchronous data bank RAM (1W + 1R), one cycle read latency.
module cache_data_bank_ram(input wire clk, ena, input wire [3:0] wea,
                           input wire [7:0] addra, input wire [31:0] dina,
                           input wire enb, input wire [7:0] addrb,
                           output reg [31:0] doutb);
    (* ram_style = "block" *) reg [31:0] mem [0:255];
    integer lane;
    always @(posedge clk)
        if (ena) begin
            for (lane = 0; lane < 4; lane = lane + 1)
                if (wea[lane])
                    mem[addra][lane*8 +: 8] <= dina[lane*8 +: 8];
        end
    always @(posedge clk)
        if (enb)
            doutb <= mem[addrb];
endmodule
