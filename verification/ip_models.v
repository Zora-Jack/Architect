// 仅用于独立边界回归；官方验收仿真使用真实 Xilinx IP。
module mul_ip(input signed [32:0] A,B, output signed [65:0] P);
assign P=A*B;
endmodule
module div_ip(input aclk,aresetn,s_axis_dividend_tvalid,s_axis_divisor_tvalid,
              input [39:0] s_axis_dividend_tdata,s_axis_divisor_tdata,
              output m_axis_dout_tvalid, output [79:0] m_axis_dout_tdata);
reg [36:0] valid_pipe;
reg [79:0] result_pipe[0:36];
reg signed [32:0] a,b,q,r;
integer i;
always @(posedge aclk) begin
    if(!aresetn) valid_pipe<=0;
    else begin
        valid_pipe<={valid_pipe[35:0],s_axis_dividend_tvalid && s_axis_divisor_tvalid};
        a=$signed(s_axis_dividend_tdata[32:0]);
        b=$signed(s_axis_divisor_tdata[32:0]);
        q=a/b; r=a%b;
        result_pipe[0]<={7'b0,q,7'b0,r};
        for(i=1;i<37;i=i+1) result_pipe[i]<=result_pipe[i-1];
    end
end
assign m_axis_dout_tvalid=valid_pipe[36];
assign m_axis_dout_tdata=result_pipe[36];
endmodule
