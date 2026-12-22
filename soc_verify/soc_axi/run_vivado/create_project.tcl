if {[file exists ./project/loongson.xpr]} {
    error "Open project/loongson.xpr or start from a fresh checkout."
}
create_project loongson ./project -part xc7a200tfbg676-1

# Add conventional sources
add_files -scan_for_includes [glob -nocomplain ../rtl/*.v]
add_files -scan_for_includes [glob -nocomplain ../rtl/*/*.v]

# Add IPs
add_files -quiet [glob -nocomplain ../rtl/xilinx_ip/*/*.xci]

# Add simulation files
add_files -fileset sim_1 ../testbench
set_property include_dirs [list [file normalize ../testbench/perf]] [get_filesets sim_1]

# Add myCPU
add_files -scan_for_includes [glob ../../../myCPU/*.v]
add_files [glob ../../../myCPU/*/*.xci]
set_property top soc_lite_top [get_filesets sources_1]

# Add constraints
add_files -fileset constrs_1 -quiet ./constraints

set_property -name "top" -value "tb_top" -objects  [get_filesets sim_1]
set_property -name "xsim.simulate.log_all_signals" -value "0" -objects [get_filesets sim_1]

foreach ip [get_ips] {
    if {[get_property IS_LOCKED $ip]} {upgrade_ip $ip}
}
generate_target all [get_ips]
update_compile_order -fileset sources_1
