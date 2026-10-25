`timescale 1ns/1ps
module tb_cpu_edges;
reg clk=0; always #5 clk=~clk;
reg resetn=0;
reg [7:0] hw_int=0;
wire [3:0] inst_sram_we,data_sram_we,debug_wb_rf_we;
wire inst_sram_en,data_sram_en;
wire [31:0] inst_sram_addr,inst_sram_wdata,data_sram_addr,data_sram_wdata;
reg [31:0] inst_sram_rdata=0,data_sram_rdata=0;
wire [31:0] debug_wb_pc,debug_wb_rf_wdata;
wire [4:0] debug_wb_rf_wnum;
reg [31:0] rom[0:1023], ram[0:1023], regs_seen[0:31];
`ifdef TEST_LEGACY_WRAPPER
mycpu_top wrapper_dut(.*);
`define CPU_DUT wrapper_dut.u_core
`else
mycpu_core dut(.*);
`define CPU_DUT dut
`endif
string rom_file, case_name;
integer ecode, div_expected, irq_mode, irq_bit, reg10_expected;
integer traps=0, starts=0, cycles=0, i, k, ignored;
reg [31:0] fault_pc,badv_expected,trigger_pc;
bit check_badv,finished=0,seed_counter=0;
always @(posedge clk) begin
    if(inst_sram_en) inst_sram_rdata<=rom[inst_sram_addr[11:2]];
    if(data_sram_en) begin
        data_sram_rdata<=ram[data_sram_addr[11:2]];
        if(data_sram_addr != 32'h2000)
            for(k=0;k<4;k=k+1)
                if(data_sram_we[k]) ram[data_sram_addr[11:2]][8*k+:8]<=data_sram_wdata[8*k+:8];
    end
    if(resetn) begin
        cycles=cycles+1;
        if(cycles>2000) $fatal(1,"CPU timeout %s pc=%h",case_name,debug_wb_pc);
        if(`CPU_DUT.div_start) starts=starts+1;
        if(`CPU_DUT.id_ex_valid && `CPU_DUT.ex_exception && data_sram_en)
            $fatal(1,"CPU faulting memory request %s",case_name);
        if(`CPU_DUT.wb_ex) begin
            traps=traps+1;
            if(ecode<0 || traps!=1 || `CPU_DUT.wb_ecode!=ecode || `CPU_DUT.mem_wb_pc!=fault_pc)
                $fatal(1,"CPU exception %s traps=%0d code=%h pc=%h expected=%h",case_name,traps,`CPU_DUT.wb_ecode,`CPU_DUT.mem_wb_pc,fault_pc);
            if(check_badv && `CPU_DUT.mem_wb_vaddr!==badv_expected)
                $fatal(1,"CPU BADV input %s got=%h expected=%h",case_name,`CPU_DUT.mem_wb_vaddr,badv_expected);
        end
        if(|debug_wb_rf_we && debug_wb_rf_wnum!=0)
            regs_seen[debug_wb_rf_wnum]=debug_wb_rf_wdata;
        if(|data_sram_we) begin
            if(data_sram_addr!=32'h2000)
                $fatal(1,"CPU unexpected store %s addr=%h data=%h",case_name,data_sram_addr,data_sram_wdata);
            if(data_sram_addr==32'h2000) begin
                finished=1;
                if(ecode>=0) begin
                    if(traps!=1 || regs_seen[20][21:16]!=ecode || regs_seen[21]!==fault_pc)
                        $fatal(1,"CPU handler context %s",case_name);
                    if(check_badv && regs_seen[22]!==badv_expected)
                        $fatal(1,"CPU BADV readback %s",case_name);
                    if(data_sram_wdata!==37) $fatal(1,"CPU handler division %s got=%h",case_name,data_sram_wdata);
                    if(regs_seen[24]!==32'habc || regs_seen[4]!==32'h123)
                        $fatal(1,"CPU cancelled CSR/register side effect %s SAVE0=%h r4=%h",case_name,regs_seen[24],regs_seen[4]);
                end
                else if(traps!=0) $fatal(1,"CPU unexpected interrupt %s",case_name);
                if(starts!=div_expected) $fatal(1,"CPU divider issue count %s got=%0d expected=%0d",case_name,starts,div_expected);
                if(reg10_expected>=0 && regs_seen[10]!==reg10_expected)
                    $fatal(1,"CPU older division %s got=%h",case_name,regs_seen[10]);
                if(seed_counter) begin
                    if(regs_seen[7]!==regs_seen[6] || regs_seen[8]!==1 || regs_seen[10]!==1 || regs_seen[9]>=64)
                        $fatal(1,"CPU counter rollover/forwarding %s values=%h,%h,%h,%h,%h",case_name,regs_seen[6],regs_seen[7],regs_seen[8],regs_seen[9],regs_seen[10]);
                end
                $display("CPU PASS: %s cycles=%0d exceptions=%0d div_starts=%0d",case_name,cycles,traps,starts);
                $finish;
            end
        end
    end
end
always @(negedge clk) begin
    if(resetn) begin
        if(irq_mode==1 && `CPU_DUT.div_start) hw_int=1<<irq_bit;
        if(irq_mode==2 && `CPU_DUT.wb_csr_we && `CPU_DUT.mem_wb_pc==trigger_pc) hw_int=1<<irq_bit;
        if(traps>0) hw_int=0;
    end
end
initial begin
    ignored=$value$plusargs("rom=%s",rom_file);
    ignored=$value$plusargs("name=%s",case_name);
    ignored=$value$plusargs("ecode=%d",ecode);
    ignored=$value$plusargs("pc=%h",fault_pc);
    ignored=$value$plusargs("badv=%h",badv_expected);
    ignored=$value$plusargs("check_badv=%d",check_badv);
    ignored=$value$plusargs("div=%d",div_expected);
    ignored=$value$plusargs("irq_mode=%d",irq_mode);
    ignored=$value$plusargs("irq_bit=%d",irq_bit);
    ignored=$value$plusargs("trigger=%h",trigger_pc);
    ignored=$value$plusargs("reg10=%d",reg10_expected);
    ignored=$value$plusargs("seed_counter=%d",seed_counter);
    for(i=0;i<1024;i=i+1) ram[i]='h55667788;
    for(i=0;i<32;i=i+1) regs_seen[i]=0;
    $readmemh(rom_file,rom);
    repeat(6) @(negedge clk);
    resetn=1;
    if(irq_mode==0) hw_int=1<<irq_bit;
    if(seed_counter) begin
        repeat(2) @(negedge clk);
        `CPU_DUT.stable_counter=64'h00000000fffffff0;
    end
end
endmodule
