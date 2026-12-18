# Runs every testbench of the Audio Codec Synthesizer in behavioral simulation.
# There is no top level yet, so this script creates its own simulation project in build/ (ignored by Git).
# From the repository root:
#   vivado -mode batch -source scripts/sim.tcl

set repo_dir [file normalize [file join [file dirname [info script]] ..]]
set proj_dir [file join $repo_dir build sim]

create_project Audio_Codec_Synthesizer_sim $proj_dir -part xc7z020clg400-1 -force
set_property target_language Verilog [current_project]

add_files -norecurse [glob [file join $repo_dir rtl *.v]]
add_files -fileset sim_1 -norecurse [glob [file join $repo_dir sim *.v]]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

set testbenches {i2c_master_tb}

foreach tb $testbenches {
  puts "=== Running $tb ==="
  set_property top $tb [get_filesets sim_1]
  set_property top_lib xil_defaultlib [get_filesets sim_1]
  launch_simulation -simset sim_1 -mode behavioral
  run all
  close_sim
}

close_project
