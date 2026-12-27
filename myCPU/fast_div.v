// Early-exit CLZ-aligned Radix-4 32-bit signed/unsigned divider.
// Latency: 1 cycle for |a|<|b| or b==0; 2..17 cycles otherwise ((clz(b)-clz(a))/2 + 2).
module fast_div(
    input  wire        clk,
    input  wire        reset,
    input  wire        flush,
    input  wire        start,
    input  wire        is_signed,
    input  wire [31:0] dividend,
    input  wire [31:0] divisor,
    output wire        done,
    output wire [31:0] quotient,
    output wire [31:0] remainder
);
    localparam [1:0] S_IDLE = 2'd0,
                     S_RUN  = 2'd1,
                     S_DONE = 2'd2;

    reg [1:0]  state;
    reg [33:0] rem;
    reg [31:0] a_shift;
    reg [33:0] b1, b2, b3;
    reg [31:0] q_reg, r_reg;
    reg [3:0]  cnt;
    reg        sign_q, sign_r;

    function [5:0] clz32;
        input [31:0] x;
        reg [15:0] v16;
        reg [7:0]  v8;
        reg [3:0]  v4;
        reg [1:0]  v2;
        reg [4:0]  n;
        begin
            if (x == 32'd0) begin
                clz32 = 6'd32;
            end else begin
                n = 5'd0;
                if (x[31:16] == 16'd0) begin n[4] = 1'b1; v16 = x[15:0];  end
                else                   begin n[4] = 1'b0; v16 = x[31:16]; end
                if (v16[15:8] == 8'd0) begin n[3] = 1'b1; v8  = v16[7:0]; end
                else                   begin n[3] = 1'b0; v8  = v16[15:8]; end
                if (v8[7:4] == 4'd0)   begin n[2] = 1'b1; v4  = v8[3:0];  end
                else                   begin n[2] = 1'b0; v4  = v8[7:4];  end
                if (v4[3:2] == 2'd0)   begin n[1] = 1'b1; v2  = v4[1:0];  end
                else                   begin n[1] = 1'b0; v2  = v4[3:2];  end
                n[0] = ~v2[1];
                clz32 = {1'b0, n};
            end
        end
    endfunction

    wire        neg_a = is_signed && dividend[31];
    wire        neg_b = is_signed && divisor[31];
    wire [31:0] abs_a = neg_a ? (~dividend + 32'd1) : dividend;
    wire [31:0] abs_b = neg_b ? (~divisor  + 32'd1) : divisor;

    wire [5:0]  clz_a = clz32(abs_a);
    wire [5:0]  clz_b = clz32(abs_b);
    wire [4:0]  diff  = clz_b[4:0] - clz_a[4:0];
    wire [3:0]  k_init = diff[4:1];
    wire [5:0]  sh_right = {1'b0, k_init, 1'b0};
    wire [5:0]  sh_left  = 6'd32 - sh_right;

    wire        div_by_zero = (divisor == 32'd0);
    wire        a_lt_b      = (abs_a < abs_b);

    wire [34:0] sub1 = {1'b0, rem} - {1'b0, b1};
    wire [34:0] sub2 = {1'b0, rem} - {1'b0, b2};
    wire [34:0] sub3 = {1'b0, rem} - {1'b0, b3};

    wire [1:0]  q_dig    = !sub3[34] ? 2'd3 :
                           !sub2[34] ? 2'd2 :
                           !sub1[34] ? 2'd1 : 2'd0;
    wire [31:0] rem_post = !sub3[34] ? sub3[31:0] :
                           !sub2[34] ? sub2[31:0] :
                           !sub1[34] ? sub1[31:0] : rem[31:0];
    wire [31:0] q_next   = {q_reg[29:0], q_dig};

    assign done      = (state == S_DONE);
    assign quotient  = q_reg;
    assign remainder = r_reg;

    always @(posedge clk) begin
        if (reset || flush) begin
            state <= S_IDLE;
        end else begin
            case (state)
                S_IDLE: begin
                    if (start) begin
                        if (div_by_zero) begin
                            q_reg <= 32'hffff_ffff;
                            r_reg <= dividend;
                            state <= S_DONE;
                        end else if (a_lt_b) begin
                            q_reg <= 32'd0;
                            r_reg <= dividend;
                            state <= S_DONE;
                        end else begin
                            rem     <= {2'b0, abs_a >> sh_right};
                            a_shift <= (k_init == 4'd0) ? 32'd0 : (abs_a << sh_left);
                            b1      <= {2'b0, abs_b};
                            b2      <= {1'b0, abs_b, 1'b0};
                            b3      <= {2'b0, abs_b} + {1'b0, abs_b, 1'b0};
                            q_reg   <= 32'd0;
                            sign_q  <= neg_a ^ neg_b;
                            sign_r  <= neg_a;
                            cnt     <= k_init;
                            state   <= S_RUN;
                        end
                    end
                end

                S_RUN: begin
                    if (cnt == 4'd0) begin
                        q_reg <= sign_q ? (~q_next   + 32'd1) : q_next;
                        r_reg <= sign_r ? (~rem_post + 32'd1) : rem_post;
                        state <= S_DONE;
                    end else begin
                        q_reg   <= q_next;
                        rem     <= {rem_post, a_shift[31:30]};
                        a_shift <= {a_shift[29:0], 2'b00};
                        cnt     <= cnt - 4'd1;
                    end
                end

                S_DONE: begin
                    state <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
