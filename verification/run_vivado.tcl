# 用法：vivado -mode batch -source verification/run_vivado.tcl -tclargs sim|bit|all|prepare
set verify_dir [file dirname [file normalize [info script]]]
set root [file normalize [file join $verify_dir ..]]
set run_dir [file join $root soc_verify/soc_bram/run_vivado]
set mode [lindex $argv 0]
if {$mode eq ""} {set mode sim}
if {$mode ni {sim bit all prepare}} {error "Expected sim, bit, all, or prepare"}
cd $run_dir
if {[file exists project/loongson.xpr]} {
    open_project project/loongson.xpr
} else {
    source create_project.tcl
}
# 同步已有工程中的 CPU 源文件列表，包含新增的核心模块。
add_files -quiet -scan_for_includes [glob -nocomplain [file join $root myCPU *.v]]
set_property top soc_lite_top [get_filesets sources_1]
set_property top tb_top [get_filesets sim_1]
set_property xsim.simulate.log_all_signals false [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
foreach ip [get_ips] {
    if {[get_property IS_LOCKED $ip]} {upgrade_ip $ip}
}
set_property CONFIG.Coe_File [file join $root func/obj/inst_ram.coe] [get_ips inst_ram]
generate_target all [get_ips]
update_compile_order -fileset sources_1
if {$mode in {sim all}} {
    launch_simulation
    close_sim
}
if {$mode in {bit all}} {
    reset_runs synth_1
    launch_runs synth_1 -jobs 4
    wait_on_run synth_1
    if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "Synthesis failed"}
    launch_runs impl_1 -to_step write_bitstream -jobs 4
    wait_on_run impl_1
    if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Implementation failed"}
    open_run impl_1
    report_timing_summary -file [file join $verify_dir timing_summary.rpt]
    report_drc -file [file join $verify_dir drc.rpt]
    report_utilization -file [file join $verify_dir utilization.rpt]
}
close_project
