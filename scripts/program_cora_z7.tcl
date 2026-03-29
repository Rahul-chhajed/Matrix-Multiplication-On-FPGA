# =============================================================
# program_cora_z7.tcl
# Runs synthesis, implementation, bitstream generation, detects
# the Cora Z7 board via JTAG, and programs it.
#
# Usage:
#   vivado.bat -mode batch -source D:/core_z7/scripts/program_cora_z7.tcl
# =============================================================

set root     "D:/core_z7"
set proj_xpr "$root/vivado_project/core_z7.xpr"
set bit_file "$root/vivado_project/core_z7.runs/impl_1/top_compare.bit"
set rpt_dir  "$root/vivado_project/reports"

proc extract_report_value {file_path regex_pattern default_value} {
    set value $default_value
    if {![file exists $file_path]} {
        return $value
    }

    set fh [open $file_path r]
    while {[gets $fh line] >= 0} {
        if {[regexp $regex_pattern $line -> matched]} {
            set value $matched
            break
        }
    }
    close $fh
    return $value
}

puts ""
puts "===== Cora Z7 Full Build + Program Flow ======================"

# ----------------------------------------------------------
# 0. Open the project
# ----------------------------------------------------------
if {![file exists $proj_xpr]} {
    puts "ERROR: Project not found at $proj_xpr"
    puts "       Run create_core_z7_project.tcl first."
    exit 1
}

open_project $proj_xpr
puts "INFO : Project opened."

# ----------------------------------------------------------
# 1. Synthesis
# ----------------------------------------------------------
puts ""
puts "STEP 1/4 : Running Synthesis..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    puts "ERROR: Synthesis failed. Check Messages panel."
    exit 1
}
puts "INFO : Synthesis complete."

# ----------------------------------------------------------
# 2. Implementation
# ----------------------------------------------------------
puts ""
puts "STEP 2/4 : Running Implementation..."
launch_runs impl_1 -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    puts "ERROR: Implementation failed. Check Messages panel."
    exit 1
}
puts "INFO : Implementation complete."

# ----------------------------------------------------------
# 3. Bitstream generation
# ----------------------------------------------------------
puts ""
puts "STEP 3/4 : Generating Bitstream..."
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {![file exists $bit_file]} {
    puts "ERROR: Bitstream not found at $bit_file"
    exit 1
}
puts "INFO : Bitstream generated: $bit_file"

# ----------------------------------------------------------
# 4. Reports (timing / power / hardware utilization)
# ----------------------------------------------------------
puts ""
puts "STEP 4/5 : Generating implementation reports..."
file mkdir $rpt_dir

open_run impl_1

set timing_rpt "$rpt_dir/timing_summary.rpt"
set power_rpt "$rpt_dir/power.rpt"
set util_rpt "$rpt_dir/utilization.rpt"

report_timing_summary -delay_type max -max_paths 20 -file $timing_rpt
report_power -file $power_rpt
report_utilization -file $util_rpt

puts "INFO : Reports generated:"
puts "       - $timing_rpt"
puts "       - $power_rpt"
puts "       - $util_rpt"

set wns_value [extract_report_value $timing_rpt {WNS\(ns\)\s+([-0-9\.]+)} "N/A"]
set tns_value [extract_report_value $timing_rpt {TNS\(ns\)\s+([-0-9\.]+)} "N/A"]
set total_power [extract_report_value $power_rpt {\| Total On-Chip Power \(W\)\s*\|\s*([0-9\.]+)\s*\|} "N/A"]

# ----------------------------------------------------------
# 5. Open Hardware Manager and program board
# ----------------------------------------------------------
puts ""
puts "STEP 5/5 : Opening Hardware Manager and scanning for Cora Z7..."
open_hw_manager
connect_hw_server -allow_non_jtag

# Auto-detect and open the first available hardware target
set targets [get_hw_targets]
if {[llength $targets] == 0} {
    puts ""
    puts "ERROR: No JTAG hardware target found."
    puts "       - Make sure the Cora Z7 is connected via USB-JTAG (micro-USB port)"
    puts "       - Make sure the board is powered on (PWR LED is lit)"
    puts "       - Try a different USB cable or port"
    puts "       - On Windows, check Device Manager for 'Xilinx USB Cable' driver"
    exit 1
}

open_hw_target [lindex $targets 0]
puts "INFO : Connected to target: [lindex $targets 0]"

# Find the Zynq device on the JTAG chain
set hw_device ""
foreach dev [get_hw_devices] {
    if {[string match "xc7z*" [get_property PART $dev]]} {
        set hw_device $dev
        break
    }
}

if {$hw_device eq ""} {
    puts "ERROR: No xc7z* device found on JTAG chain."
    puts "       Devices on chain:"
    foreach dev [get_hw_devices] { puts "         [get_property PART $dev]" }
    exit 1
}

puts "INFO : Found FPGA device: [get_property PART $hw_device]"

# Program the bitstream
current_hw_device $hw_device
set_property PROGRAM.FILE $bit_file $hw_device
puts "INFO : Programming $bit_file ..."
program_hw_devices $hw_device
refresh_hw_device $hw_device

puts ""
puts "====================================================="
puts "  SUCCESS : Cora Z7 programmed!"
puts "  Bitstream : $bit_file"
puts "  Device    : [get_property PART $hw_device]"
puts "  Timing    : WNS=$wns_value ns, TNS=$tns_value ns"
puts "  Power     : Total On-Chip Power=$total_power W"
puts "  Reports   : $rpt_dir"
puts "====================================================="
puts ""
puts "FINAL RESULT: Build, timing/power/hardware reports, and flash completed successfully on Cora Z7."

close_hw_target
disconnect_hw_server
close_hw_manager
exit
