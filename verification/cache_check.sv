`timescale 1ns/1ps
module cache_check;
reg clk=0, resetn=0;
always #5 clk=~clk;
wire [31:0] araddr,awaddr,wdata,pc,wb;
wire [7:0] arlen,awlen;
wire [2:0] arsize,awsize;
wire [3:0] arid,wstrb,we;
wire [4:0] dest;
wire arvalid,rready,awvalid,wvalid,wlast,bready;
integer cyc=0, ib=0, db=0, dw=0, ih=0, writes=0, reads=0;
reg [31:0] mem [0:8191];
reg [31:0] ra,wa,rd;
reg [3:0] rid;
reg [2:0] left;
reg reading=0,rv=0,got_a=0,got_w=0,bv=0;
reg [31:0] words[0:3];
reg [3:0] masks[0:3];
integer count=0, delay_b=0, j,k;
wire arready=cyc%3!=0;
wire awready=!got_a && (writes%2==0 ? got_w : cyc%4==1);
wire wready=!got_w && (writes%2==0 || got_a) && cyc%3==1;
mycpu_top dut(.aclk(clk),.aresetn(resetn),
.araddr(araddr),.arlen(arlen),.arsize(arsize),.arid(arid),.arvalid(arvalid),.arready(arready),
.rvalid(rv),.rready(rready),.rdata(rd),.rlast(left==0),.rid(rid),.rresp(2'b0),
.awvalid(awvalid),.awready(awready),.awaddr(awaddr),.awlen(awlen),.awsize(awsize),
.wvalid(wvalid),.wready(wready),.wlast(wlast),.wdata(wdata),.wstrb(wstrb),
.bvalid(bv),.bready(bready),.bid(4'd1),.bresp(2'b0),
.debug_wb_pc(pc),.debug_wb_rf_we(we),.debug_wb_rf_wnum(dest),.debug_wb_rf_wdata(wb));
initial begin
    for(j=0;j<8192;j=j+1) mem[j]=32'h50000000;
    // Enable CC for both paths, then access three physical tags in set 0.
    mem[0]=32'h0282a004; // addi.w r4,zero,0xa8
    mem[1]=32'h04000024; // csrwr r4,CRMD
    mem[2]=32'h14000025; // r5=0x1000
    mem[3]=32'h14000046; // r6=0x2000
    mem[4]=32'h14000067; // r7=0x3000
    mem[5]=32'h02815408; // r8=0x55
    mem[6]=32'h290004a8; // st.b r8,r5,1
    mem[7]=32'h2a0004a9; // ld.bu r9,r5,1
    mem[8]=32'h294008a8; // st.h r8,r5,2
    mem[9]=32'h288000aa; // ld.w r10,r5,0
    mem[10]=32'h288000cb;
    mem[11]=32'h288000ec;
    mem[12]=32'h288000ad; // reload evicted line
    mem[13]=32'h0280a004; // DATF=1, DATM=0
    mem[14]=32'h04000024;
    mem[15]=32'h29000ca8; // uncached byte store
    mem[16]=32'h2a000cae;
    mem[17]=32'h2a4008af;
    mem[18]=32'h02800410;
    mem[1024]=32'h12345678;
    mem[2048]=32'h11111111;
    mem[3072]=32'h22222222;
    #202 resetn=1;
end
integer checks=0;
task check_value(input [31:0] expected);
begin
    if(wb!==expected) $fatal(1,"pc=%h r%0d got %h expected %h",pc,dest,wb,expected);
    checks=checks+1;
end
endtask
always @(posedge clk) if(resetn) begin
    cyc<=cyc+1;
    if(cyc>5000) $fatal(1,"timeout %h",pc);
    if(dut.u_icache.state==2 && dut.u_icache.hit) ih<=ih+1;
    if(arvalid && arready) begin
        if(reading || got_a || got_w || bv) $fatal(1,"read ordering");
        if(arlen!=0) begin
            if(arlen!=3 || arsize!=2 || araddr[3:0]!=0) $fatal(1,"bad AR");
            if(arid==0) ib<=ib+1; else db<=db+1;
        end
        reading<=1; ra<=araddr; left<=arlen; rid<=arid; reads<=reads+1;
    end
    if(reading && !rv && cyc%4!=1) begin rd<=mem[ra[14:2]]; rv<=1; end
    if(rv && rready) begin
        rv<=0; ra<=ra+4; left<=left-1;
        if(left==0) reading<=0;
    end
    if(awvalid && awready) begin
        got_a<=1; wa<=awaddr;
        if(awlen!=0) begin
            if(awlen!=3 || awsize!=2 || awaddr!=32'h1000) $fatal(1,"bad AW");
            dw<=dw+1;
        end
    end
    if(wvalid && wready) begin
        words[count]<=wdata; masks[count]<=wstrb;
        if(wlast!==(count==awlen)) $fatal(1,"bad WLAST");
        count<=count+1;
        if(wlast) got_w<=1;
    end
    if(got_a && got_w && !bv) begin
        delay_b<=delay_b+1;
        if(delay_b==6) begin
            for(j=0;j<count;j=j+1)
                for(k=0;k<4;k=k+1) if(masks[j][k])
                    mem[wa[14:2]+j][8*k+:8]<=words[j][8*k+:8];
            bv<=1;
        end
    end
    if(bv && bready) begin
        bv<=0; got_a<=0; got_w<=0; count<=0; delay_b<=0; writes<=writes+1;
    end
    if(|we) case(dest)
        9: check_value(32'h55);
        10,13: check_value(32'h00555578);
        11: check_value(32'h11111111);
        12: check_value(32'h22222222);
        14: check_value(32'h55);
        15: check_value(32'h5555);
        16: begin
            $display("I bursts=%0d I hits=%0d D bursts=%0d dirty writes=%0d writes=%0d checks=%0d",ib,ih,db,dw,writes,checks);
            if(ib<4 || ih<6 || checks!=7 || mem[1024]!==32'h55555578) $fatal(1,"coverage");
`ifdef DCACHE
            if(db!=4 || dw!=1 || writes!=2) $fatal(1,"D cache");
`else
            if(db!=0 || dw!=0 || writes!=3) $fatal(1,"bypass");
`endif
            $display("DIRECTED PASS"); $finish;
        end
    endcase
end
endmodule
