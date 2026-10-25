`timescale 1ns/1ps
module tb_csr;
reg clk=0;
always #5 clk=~clk;
reg reset=1, wb_ex=0, ertn_flush=0, csr_we=0;
reg [31:0] wb_pc=0, wb_vaddr=0, csr_wmask=0, csr_wvalue=0;
reg [5:0] wb_ecode=0;
reg [8:0] wb_esubcode=0;
reg [7:0] hw_int=0;
reg [13:0] csr_num=0;
wire [31:0] csr_rvalue, ex_entry, ertn_entry;
wire has_int;
wire [1:0] current_plv;
integer checks=0, i, j;
reg [31:0] expected, value, mask, held;
reg [13:0] addr;
csr dut(.*);
task tick;
    begin @(posedge clk); #1; @(negedge clk); end
endtask
task check(input bit ok, input string label_text);
    begin
        checks=checks+1;
        if (!ok) $fatal(1,"CSR FAIL: %s read=%h at %0t",label_text,csr_rvalue,$time);
    end
endtask
task wr(input [13:0] n, input [31:0] v, input [31:0] m);
    begin csr_num=n; csr_wvalue=v; csr_wmask=m; csr_we=1; tick(); csr_we=0; #1; end
endtask
task rdcheck(input [13:0] n, input [31:0] v, input string label_text);
    begin csr_num=n; #1; check(csr_rvalue===v,label_text); end
endtask
initial begin
    tick(); tick(); reset=0;
    rdcheck(0,8,"reset CRMD");
    rdcheck(4,0,"reset ECFG");
    csr_num=5; #1; check(csr_rvalue[12:0]===13'b0,"reset ESTAT pending bits");
    rdcheck('h40,0,"reset TID");
    rdcheck('h41,0,"reset TCFG");
    rdcheck('h42,'hffffffff,"reset TVAL");
    rdcheck('h44,0,"TICLR reads zero");
    wr(4,'hffffffff,'hffffffff);
    rdcheck(4,'h1bff,"ECFG reserved bits");
    wr(0,4,4);
    for(i=0;i<8;i=i+1) begin
        wr(4,1<<(i+2),'hffffffff);
        hw_int=1<<i; tick();
        csr_num=5; #1; check(csr_rvalue[9:2]==hw_int,"each hardware line records");
        check(has_int,"each hardware line enabled");
        wr(4,0,'hffffffff); check(!has_int,"ECFG masks response");
        csr_num=5; #1; check(csr_rvalue[9:2]==hw_int,"mask preserves pending");
        wr(5,'hffffffff,'hffffffff);
        csr_num=5; #1; check(csr_rvalue[9:2]==hw_int,"ESTAT hardware read only");
        hw_int=0; tick();
        check(csr_rvalue[9:2]==0,"hardware interrupt deasserts");
    end
    wr(5,0,'hffffffff);
    for(i=0;i<2;i=i+1) begin
        wr(4,1<<i,'hffffffff); wr(5,1<<i,3);
        check(has_int,"software interrupt enabled");
        wr(0,0,4); check(!has_int,"CRMD.IE masks response");
        wr(0,4,4); check(has_int,"pending survives IE mask");
        wr(5,0,3); check(!has_int,"software interrupt cleared");
    end
    wr(0,7,7); wr(1,0,'hffffffff);
    wb_ex=1; wb_ecode='h08; wb_esubcode=0;
    wb_pc='h1c001003; wb_vaddr='h1c001003;
    csr_we=1; csr_num=0; csr_wmask='hffffffff; csr_wvalue=7;
    tick(); wb_ex=0; csr_we=0;
    rdcheck(0,8,"exception overrides CRMD write");
    rdcheck(1,7,"PRMD saves PLV and IE");
    rdcheck(6,'h1c001003,"ERA faulting PC");
    rdcheck(7,'h1c001003,"BADV ADEF");
    rdcheck(5,'h00080000,"ESTAT ADEF Ecode");
    ertn_flush=1; tick(); ertn_flush=0;
    rdcheck(0,15,"ertn restores PLV and IE");
    wb_ex=1; wb_ecode=9; wb_vaddr='h12340001; tick(); wb_ex=0;
    rdcheck(7,'h12340001,"BADV ALE effective address");
    wb_ex=1; wb_ecode='h0c; wb_vaddr=0; tick(); wb_ex=0;
    rdcheck(7,'h12340001,"non-address exception preserves BADV");
    wr('hc,'hffffffff,'hffffffff);
    rdcheck('hc,'hffffffc0,"EENTRY alignment");

    // 独立软件模型验证全字和掩码写入。
    for(j=0;j<8;j=j+1) begin
        case(j)
            0:addr='h30; 1:addr='h31; 2:addr='h32; 3:addr='h33;
            4:addr='h40; 5:addr=6; 6:addr='hc; 7:addr=1;
        endcase
        expected=0; wr(addr,0,'hffffffff);
        for(i=0;i<100;i=i+1) begin
            value=$random; mask=$random;
            expected=(expected & ~mask)|(value & mask);
            if(addr=='hc) expected=expected & 'hffffffc0;
            if(addr==1) expected=expected & 7;
            wr(addr,value,mask); rdcheck(addr,expected,"random masked CSR write");
        end
    end
    wr(0,4,7); wr(4,'h800,'hffffffff); wr(5,0,3);
    wr('h44,1,1);
    wr('h41,9,'hffffffff); // 单次，初值 8。
    rdcheck('h42,8,"TCFG loads initial value");
    repeat(8) tick();
    rdcheck('h42,0,"TVAL decrements to zero");
    tick(); check(has_int,"single-shot timer interrupt");
    rdcheck('h42,'hffffffff,"single-shot stops");
    repeat(5) tick(); rdcheck('h42,'hffffffff,"single-shot stays stopped");
    wr('h44,1,0); check(has_int,"masked TICLR write has no effect");
    wr('h44,0,1); check(has_int,"writing zero does not clear");
    wr('h44,1,1); check(!has_int,"write-one clears timer");
    wr('h41,7,'hffffffff); // 周期，初值 4。
    repeat(5) tick(); check(has_int,"periodic timer first expiry");
    rdcheck('h42,4,"periodic reload");
    wr('h44,1,1); check(!has_int,"periodic interrupt clear");
    repeat(4) tick(); check(has_int,"periodic timer next expiry");
    wr('h41,0,1); wr('h44,1,1);
    csr_num='h42; #1; held=csr_rvalue;
    repeat(8) tick(); rdcheck('h42,held,"disabled timer freezes");
    check(!has_int,"disabled timer does not retrigger");
    // 到期与清除同拍，置位优先。
    wr('h41,5,'hffffffff); repeat(4) tick();
    wr('h44,1,1); check(has_int,"expiry takes priority over clear");
    wr('h44,1,1); check(!has_int,"clear after expiry");
    wr('h41,'h13,'hffffffff);
    wr('h41,0,2); rdcheck('h41,'h11,"TCFG partial-mask update");
    rdcheck('h42,16,"enabled partial write reloads");
    wr('h41,0,'hffffffff); wr('h44,1,1);
    csr_num='h42; #1; held=csr_rvalue;
    wr('h42,0,'hffffffff); rdcheck('h42,held,"TVAL read only");
    $display("CSR PASS: %0d checks",checks); $finish;
end
initial begin #1000000; $fatal(1,"CSR timeout"); end
endmodule
