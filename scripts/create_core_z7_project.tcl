# =============================================================
# create_core_z7_project.tcl
# Vivado batch script: create project, add all required files,
# and verify the Cora Z7-10 target part is installed.
#
# Usage:
#   vivado.bat -mode batch -source D:/core_z7/scripts/create_core_z7_project.tcl
# =============================================================

set root      "D:/core_z7"
set proj_dir  "$root/vivado_project"

# Select one part based on your board variant.
# Cora Z7-10:  xc7z010clg400-1
# Cora Z7-07S: xc7z007sclg400-1
set target_part "xc7z010clg400-1"

# ----------------------------------------------------------
# Guard: verify the part is installed before doing anything
# ----------------------------------------------------------
puts ""
puts "===== Cora Z7 Project Creation =========================="
puts "  Target part : $target_part"
puts "  Project dir : $proj_dir"
puts ""

set zynq_parts [get_parts xc7z*]
if {[llength $zynq_parts] == 0} {
    puts "ERROR: Zynq-7000 devices (xc7z*) are NOT installed in this Vivado."
    puts ""
    puts "Fix: Run   D:/core_z7/scripts/install_zynq_dependencies.bat"
    puts "     OR open Xilinx Unified Installer -> Modify Vivado 2025.2"
    puts "           -> tick Zynq-7000 + 7 Series -> Install."
    puts ""
    puts "After installing, re-run this script."
    exit 1
}

# ----------------------------------------------------------
# Create project
# ----------------------------------------------------------
create_project -force core_z7 $proj_dir -part $target_part

# ----------------------------------------------------------
# Add RTL source files
# ----------------------------------------------------------
add_files -fileset sources_1 [list \
    "$root/rtl/top_compare.v" \
    "$root/rtl/matrix_multiplier.v" \
    "$root/rtl/normal_matrix_multiplier.v" \
    "$root/rtl/seven_seg_display.v" \
]

# ----------------------------------------------------------
# Add constraints
# ----------------------------------------------------------
add_files -fileset constrs_1 [list "$root/constraints/constraints.xdc"]

# ----------------------------------------------------------
# Add simulation files (testbench is required; benchmark is optional)
# ----------------------------------------------------------
add_files -fileset sim_1 [list "$root/sim/testbench.v"]

if {[file exists "$root/sim/strassen_benchmark_tb.sv"]} {
    add_files -fileset sim_1 [list "$root/sim/strassen_benchmark_tb.sv"]
    puts "INFO : Added optional strassen_benchmark_tb.sv to sim fileset."
} else {
    puts "INFO : strassen_benchmark_tb.sv not found -- skipping (non-fatal)."
}

# ----------------------------------------------------------
# Set top-level modules
# ----------------------------------------------------------
set_property top top_compare  [get_filesets sources_1]
set_property top testbench    [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# ----------------------------------------------------------
# Apply board files (Cora Z7-10 if available in the board repo)
# ----------------------------------------------------------
if {[llength [get_boards -filter {NAME =~ *cora*z7*10*}]] > 0} {
    set_property BOARD_PART [lindex [get_boards -filter {NAME =~ *cora*z7*10*}] 0] [current_project]
    puts "INFO : Cora Z7-10 board file applied."
} else {
    puts "INFO : Cora Z7-10 board file not found in board repo -- using part-only targeting."
    puts "       (To add board files: Help -> Install Board Files or set BOARD_REPO_PATH)"
}

# ----------------------------------------------------------
# Summary
# ----------------------------------------------------------
puts ""
puts "====================================================="
puts "  Project created : $proj_dir"
puts "  Design top      : top_compare"
puts "  Simulation top  : testbench"
puts "====================================================="
puts ""

exit
