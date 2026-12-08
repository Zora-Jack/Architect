create_project -force loongson ./project -part xc7a200tfbg676-1

# Add conventional sources
add_files -scan_for_includes [glob -nocomplain ../rtl/*.v]

# Add IPs
add_files -quiet [glob -nocomplain ../rtl/xilinx_ip/*.xci ../rtl/xilinx_ip/*/*.xci]

# Add simulation files
add_files -fileset sim_1 ../testbench

# Add cache.v
add_files -quiet -scan_for_includes ../myCPU/cache.v

# Add constraints
add_files -fileset constrs_1 -quiet ./constraints

set_property -name "top" -value "tb_top" -objects  [get_filesets sim_1]
set_property -name "xsim.simulate.log_all_signals" -value "1" -objects [get_filesets sim_1]

set_property top cache_top [get_filesets sources_1]
set locked_ips [get_ips -quiet -filter {IS_LOCKED == 1}]
if {[llength $locked_ips]} { upgrade_ip $locked_ips }
generate_target all [get_ips]
