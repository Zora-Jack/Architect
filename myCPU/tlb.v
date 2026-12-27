module tlb
#(
    parameter TLBNUM = 16
)
(
    input  wire                       clk,

    // search port 0 (for fetch)
    input  wire [18:0]                s0_vppn,
    input  wire                       s0_va_bit12,
    input  wire [9:0]                 s0_asid,
    output wire                       s0_found,
    output wire [$clog2(TLBNUM)-1:0]  s0_index,
    output wire [19:0]                s0_ppn,
    output wire [5:0]                 s0_ps,
    output wire [1:0]                 s0_plv,
    output wire [1:0]                 s0_mat,
    output wire                       s0_d,
    output wire                       s0_v,

    // search port 1 (for load /store)
    input  wire [18:0]                s1_vppn,
    input  wire                       s1_va_bit12,
    input  wire [9:0]                 s1_asid,
    output wire                       s1_found,
    output wire [$clog2(TLBNUM)-1:0]  s1_index,
    output wire [19:0]                s1_ppn,
    output wire [5:0]                 s1_ps,
    output wire [1:0]                 s1_plv,
    output wire [1:0]                 s1_mat,
    output wire                       s1_d,
    output wire                       s1_v,

    // search port 2 (for secondary dual-issue load/store)
    input  wire [18:0]                s2_vppn,
    input  wire                       s2_va_bit12,
    input  wire [9:0]                 s2_asid,
    output wire                       s2_found,
    output wire [19:0]                s2_ppn,
    output wire [5:0]                 s2_ps,
    output wire [1:0]                 s2_plv,
    output wire [1:0]                 s2_mat,
    output wire                       s2_d,
    output wire                       s2_v,

    // invtlb opcode
    input  wire                       invtlb_valid,
    input  wire [4:0]                 invtlb_op,

    // write port
    input  wire                       we,
    input  wire [$clog2(TLBNUM)-1:0]  w_index,
    input  wire                       w_e,
    input  wire [18:0]                w_vppn,
    input  wire [5:0]                 w_ps,
    input  wire [9:0]                 w_asid,
    input  wire                       w_g,
    input  wire [19:0]                w_ppn0,
    input  wire [1:0]                 w_plv0,
    input  wire [1:0]                 w_mat0,
    input  wire                       w_d0,
    input  wire                       w_v0,
    input  wire [19:0]                w_ppn1,
    input  wire [1:0]                 w_plv1,
    input  wire [1:0]                 w_mat1,
    input  wire                       w_d1,
    input  wire                       w_v1,

    // read port
    input  wire [$clog2(TLBNUM)-1:0]  r_index,
    output wire                       r_e,
    output wire [18:0]                r_vppn,
    output wire [5:0]                 r_ps,
    output wire [9:0]                 r_asid,
    output wire                       r_g,
    output wire [19:0]                r_ppn0,
    output wire [1:0]                 r_plv0,
    output wire [1:0]                 r_mat0,
    output wire                       r_d0,
    output wire                       r_v0,
    output wire [19:0]                r_ppn1,
    output wire [1:0]                 r_plv1,
    output wire [1:0]                 r_mat1,
    output wire                       r_d1,
    output wire                       r_v1
);


reg [TLBNUM-1:0] tlb_e;
reg [TLBNUM-1:0] tlb_ps4MB; //pagesize 1:4MB, 0:4KB

reg [ 18:0] tlb_vppn [TLBNUM-1:0];
reg [ 9:0] tlb_asid [TLBNUM-1:0];
reg   tlb_g [TLBNUM-1:0];

reg [ 19:0] tlb_ppn0 [TLBNUM-1:0];
reg [ 1:0] tlb_plv0 [TLBNUM-1:0];
reg [ 1:0] tlb_mat0 [TLBNUM-1:0];
reg   tlb_d0 [TLBNUM-1:0];
reg   tlb_v0 [TLBNUM-1:0];

reg [ 19:0] tlb_ppn1 [TLBNUM-1:0];
reg [ 1:0] tlb_plv1 [TLBNUM-1:0];
reg [ 1:0] tlb_mat1 [TLBNUM-1:0];
reg   tlb_d1 [TLBNUM-1:0];
reg   tlb_v1 [TLBNUM-1:0];

//查找
wire [TLBNUM-1:0] match0 ;
wire [TLBNUM-1:0] match1 ;
wire [TLBNUM-1:0] match2 ;
wire [TLBNUM-1:0] invt_match;


genvar i;
generate
    for (i = 0; i < TLBNUM; i = i + 1) begin : gen_tlb_match0
        assign match0[i] =
            tlb_e[i]
            && (tlb_g[i] || (s0_asid == tlb_asid[i]))
            && (s0_vppn[18:9] == tlb_vppn[i][18:9])
            && (tlb_ps4MB[i] || (s0_vppn[8:0] == tlb_vppn[i][8:0]));
    end
endgenerate

assign s0_found = |match0;

// 16 槽独热编码：每一位汇总槽号对应位为 1 的命中项。
assign s0_index[0] = match0[1] | match0[3] | match0[5] | match0[7]
                   | match0[9] | match0[11] | match0[13] | match0[15];
assign s0_index[1] = match0[2] | match0[3] | match0[6] | match0[7]
                   | match0[10] | match0[11] | match0[14] | match0[15];
assign s0_index[2] = match0[4] | match0[5] | match0[6] | match0[7]
                   | match0[12] | match0[13] | match0[14] | match0[15];
assign s0_index[3] = match0[8] | match0[9] | match0[10] | match0[11]
                   | match0[12] | match0[13] | match0[14] | match0[15];

genvar j;
generate
    for (j = 0; j < TLBNUM; j = j + 1) begin : gen_tlb_match1
        wire cond1=(tlb_g[j]==0);
        wire cond2=(tlb_g[j]==1);
        wire cond3=(tlb_asid[j]==s1_asid);
        wire cond4=(tlb_vppn[j][18:9]==s1_vppn[18:9]&&
                    (tlb_ps4MB[j]||(tlb_vppn[j][8:0]==s1_vppn[8:0])));
        assign match1[j] =
            tlb_e[j]
            && (cond2 || cond3) && cond4;
        assign invt_match[j] =
               (invtlb_op == 5'd0) || (invtlb_op == 5'd1)
            || ((invtlb_op == 5'd2) && cond2)
            || ((invtlb_op == 5'd3) && cond1)
            || ((invtlb_op == 5'd4) && cond1 && cond3)
            || ((invtlb_op == 5'd5) && cond1 && cond3 && cond4)
            || ((invtlb_op == 5'd6) && (cond2 || cond3) && cond4);
    end
endgenerate

assign s1_found = |match1;

assign s1_index[0] = match1[1] | match1[3] | match1[5] | match1[7]
                   | match1[9] | match1[11] | match1[13] | match1[15];
assign s1_index[1] = match1[2] | match1[3] | match1[6] | match1[7]
                   | match1[10] | match1[11] | match1[14] | match1[15];
assign s1_index[2] = match1[4] | match1[5] | match1[6] | match1[7]
                   | match1[12] | match1[13] | match1[14] | match1[15];
assign s1_index[3] = match1[8] | match1[9] | match1[10] | match1[11]
                   | match1[12] | match1[13] | match1[14] | match1[15];

wire s0_large = tlb_ps4MB[s0_index];
assign s0_ps  = s0_large ? 6'd21 : 6'd12;
wire s0_is_1  = s0_large ? s0_vppn[8] : s0_va_bit12;
assign s0_ppn = s0_is_1  ? tlb_ppn1[s0_index] : tlb_ppn0[s0_index];
assign s0_plv = s0_is_1  ? tlb_plv1[s0_index] : tlb_plv0[s0_index];
assign s0_mat = s0_is_1  ? tlb_mat1[s0_index] : tlb_mat0[s0_index];
assign s0_d   = s0_is_1  ? tlb_d1[s0_index]   : tlb_d0[s0_index];
assign s0_v   = s0_is_1  ? tlb_v1[s0_index]   : tlb_v0[s0_index];

wire s1_large = tlb_ps4MB[s1_index];
assign s1_ps  = s1_large ? 6'd21 : 6'd12;
wire s1_is_1  = s1_large ? s1_vppn[8] : s1_va_bit12;
assign s1_ppn = s1_is_1  ? tlb_ppn1[s1_index] : tlb_ppn0[s1_index];
assign s1_plv = s1_is_1  ? tlb_plv1[s1_index] : tlb_plv0[s1_index];
assign s1_mat = s1_is_1  ? tlb_mat1[s1_index] : tlb_mat0[s1_index];
assign s1_d   = s1_is_1  ? tlb_d1[s1_index]   : tlb_d0[s1_index];
assign s1_v   = s1_is_1  ? tlb_v1[s1_index]   : tlb_v0[s1_index];

genvar k;
generate
    for (k = 0; k < TLBNUM; k = k + 1) begin : gen_tlb_match2
        assign match2[k] =
            tlb_e[k]
            && (tlb_g[k] || (s2_asid == tlb_asid[k]))
            && (s2_vppn[18:9] == tlb_vppn[k][18:9])
            && (tlb_ps4MB[k] || (s2_vppn[8:0] == tlb_vppn[k][8:0]));
    end
endgenerate

assign s2_found = |match2;

wire [$clog2(TLBNUM)-1:0] s2_index;
assign s2_index[0] = match2[1] | match2[3] | match2[5] | match2[7]
                   | match2[9] | match2[11] | match2[13] | match2[15];
assign s2_index[1] = match2[2] | match2[3] | match2[6] | match2[7]
                   | match2[10] | match2[11] | match2[14] | match2[15];
assign s2_index[2] = match2[4] | match2[5] | match2[6] | match2[7]
                   | match2[12] | match2[13] | match2[14] | match2[15];
assign s2_index[3] = match2[8] | match2[9] | match2[10] | match2[11]
                   | match2[12] | match2[13] | match2[14] | match2[15];

wire s2_large = tlb_ps4MB[s2_index];
assign s2_ps  = s2_large ? 6'd21 : 6'd12;
wire s2_is_1  = s2_large ? s2_vppn[8] : s2_va_bit12;
assign s2_ppn = s2_is_1  ? tlb_ppn1[s2_index] : tlb_ppn0[s2_index];
assign s2_plv = s2_is_1  ? tlb_plv1[s2_index] : tlb_plv0[s2_index];
assign s2_mat = s2_is_1  ? tlb_mat1[s2_index] : tlb_mat0[s2_index];
assign s2_d   = s2_is_1  ? tlb_d1[s2_index]   : tlb_d0[s2_index];
assign s2_v   = s2_is_1  ? tlb_v1[s2_index]   : tlb_v0[s2_index];

// 写口：在时钟上升沿，将整条表项写入 w_index 指定的槽
always @(posedge clk) begin
    if (we) begin
        tlb_e[w_index]    <= w_e;
        tlb_ps4MB[w_index]<= (w_ps==6'd21);
        tlb_vppn[w_index] <= w_vppn;
        tlb_asid[w_index] <= w_asid;
        tlb_g[w_index]    <= w_g;


        tlb_ppn0[w_index] <= w_ppn0;
        tlb_plv0[w_index] <= w_plv0;
        tlb_mat0[w_index] <= w_mat0;
        tlb_d0[w_index]   <= w_d0;
        tlb_v0[w_index]   <= w_v0;

        tlb_ppn1[w_index] <= w_ppn1;
        tlb_plv1[w_index] <= w_plv1;
        tlb_mat1[w_index] <= w_mat1;
        tlb_d1[w_index]   <= w_d1;
        tlb_v1[w_index]   <= w_v1;
    end
    else if (invtlb_valid)begin
        tlb_e             <= tlb_e & ~invt_match;
    end
end

// 读口：组合读出 r_index 指定槽的整条表项
assign r_e    = tlb_e[r_index];
assign r_vppn = tlb_vppn[r_index];
assign r_ps   = tlb_ps4MB[r_index] ? 6'd21 : 6'd12;
assign r_asid = tlb_asid[r_index];
assign r_g    = tlb_g[r_index];

assign r_ppn0 = tlb_ppn0[r_index];
assign r_plv0 = tlb_plv0[r_index];
assign r_mat0 = tlb_mat0[r_index];
assign r_d0   = tlb_d0[r_index];
assign r_v0   = tlb_v0[r_index];

assign r_ppn1 = tlb_ppn1[r_index];
assign r_plv1 = tlb_plv1[r_index];
assign r_mat1 = tlb_mat1[r_index];
assign r_d1   = tlb_d1[r_index];
assign r_v1   = tlb_v1[r_index];

endmodule
