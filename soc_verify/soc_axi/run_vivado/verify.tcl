# Run from soc_verify/soc_axi/run_vivado in a fresh checkout.
source create_project.tcl
foreach ip {mul_ip div_ip} {create_ip_run [get_ips $ip]}
set runs [get_runs {mul_ip_synth_1 div_ip_synth_1}]
launch_runs $runs -jobs 2
foreach r $runs {
    wait_on_run $r
    if {[get_property PROGRESS $r] ne "100%"} {error "IP synthesis failed: $r"}
}

proc check_simulation {simset marker} {
    launch_simulation -simset $simset
    run all
    close_sim
    set fd [open "project/loongson.sim/$simset/behav/xsim/simulate.log" r]
    set log [read $fd]
    close $fd
    if {[string first $marker $log] < 0} {error "$simset missing $marker"}
}

create_fileset -simset cache_sim
add_files -fileset cache_sim ../../../verification/cache_check.sv
set_property top cache_check [get_filesets cache_sim]
check_simulation cache_sim {DIRECTED PASS}
check_simulation sim_1 {----PASS!!!}
close_project
