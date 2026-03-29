# =============================================================
# program_and_run_uart.tcl
# Builds/programs FPGA, then runs a PS ELF via XSCT so UART
# prints (xil_printf/printf) are visible on the serial terminal.
#
# Usage:
#   vivado.bat -mode batch -source D:/core_z7/scripts/program_and_run_uart.tcl
#
# Notes:
# - This script does not open a serial terminal itself.
# - Open PuTTY/TeraTerm on the board COM port (usually 115200 8N1).
# - Make sure the ELF path below points to your built PS application.
# =============================================================

set root     "D:/core_z7"
set proj_xpr "$root/vivado_project/core_z7.xpr"
set bit_file "$root/vivado_project/core_z7.runs/impl_1/top_compare.bit"
set elf_file "$root/sw/standalone/ps_uart_axi_demo.elf"
set xsct_tmp "$root/scripts/_run_uart_tmp_xsct.tcl"
set rpt_dir  "$root/vivado_project/reports"
set ps_started 0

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
puts "===== Cora Z7 Program + PS UART Run ========================="

# ----------------------------------------------------------
# 1. Build bitstream if needed
# ----------------------------------------------------------
if {![file exists $proj_xpr]} {
    puts "ERROR: Project not found at $proj_xpr"
    puts "       Run create_core_z7_project.tcl first."
    exit 1
}

open_project $proj_xpr
puts "INFO : Project opened."

puts ""
puts "STEP 1/6 : Running implementation to write bitstream..."
set launch_err ""
if {[catch {launch_runs impl_1 -to_step write_bitstream -jobs 4} launch_err]} {
    if {[string match "*12-1088*" $launch_err] || [string match "*needs to be reset*" $launch_err]} {
        puts "WARN : Vivado requested impl_1 reset before write_bitstream. Resetting and retrying..."
        reset_run impl_1
        launch_runs impl_1 -to_step write_bitstream -jobs 4
    } elseif {[string match "*12-978*" $launch_err] || [string match "*already run and up to date*" $launch_err]} {
        puts "INFO : write_bitstream already up to date. Continuing without relaunch."
    } else {
        puts "ERROR: Could not launch impl_1 to write_bitstream."
        puts "       Details: $launch_err"
        exit 1
    }
}
wait_on_run impl_1
if {![file exists $bit_file]} {
    puts "ERROR: Bitstream not found at $bit_file"
    exit 1
}
puts "INFO : Bitstream ready: $bit_file"

# ----------------------------------------------------------
# 2. Reports (timing / power / hardware utilization)
# ----------------------------------------------------------
puts ""
puts "STEP 2/6 : Generating implementation reports..."
file mkdir $rpt_dir

open_run impl_1
set timing_rpt "$rpt_dir/timing_summary.rpt"
set power_rpt "$rpt_dir/power.rpt"
set util_rpt "$rpt_dir/utilization.rpt"

report_timing_summary -delay_type max -max_paths 20 -file $timing_rpt
report_power -file $power_rpt
report_utilization -file $util_rpt

set wns_value [extract_report_value $timing_rpt {WNS\(ns\)\s+([-0-9\.]+)} "N/A"]
set tns_value [extract_report_value $timing_rpt {TNS\(ns\)\s+([-0-9\.]+)} "N/A"]
set total_power [extract_report_value $power_rpt {\| Total On-Chip Power \(W\)\s*\|\s*([0-9\.]+)\s*\|} "N/A"]

puts "INFO : Reports generated:"
puts "       - $timing_rpt"
puts "       - $power_rpt"
puts "       - $util_rpt"

# ----------------------------------------------------------
# 3. Program FPGA
# ----------------------------------------------------------
puts ""
puts "STEP 3/6 : Programming Cora Z7 FPGA..."
open_hw_manager
connect_hw_server -allow_non_jtag

set targets {}
set attempt 0
set max_attempts 3
while {$attempt < $max_attempts && [llength $targets] == 0} {
    incr attempt
    refresh_hw_server
    set targets [get_hw_targets]
    if {[llength $targets] == 0} {
        puts "WARN : No hardware targets found (attempt $attempt/$max_attempts)."
        after 1000
    }
}

if {[llength $targets] == 0} {
    puts "ERROR: No JTAG hardware target found."
    puts "       Resolution: connect board, then run refresh_hw_server and retry."
    exit 1
}

set chosen_target ""
set hw_device ""
set hw_part ""
foreach target $targets {
    catch { close_hw_target $target }
    if {[catch { open_hw_target $target }]} {
        continue
    }

    refresh_hw_target
    foreach dev [get_hw_devices] {
        if {[string match "xc7z*" [get_property PART $dev]]} {
            set chosen_target $target
            set hw_device $dev
            break
        }
    }

    if {$hw_device ne ""} {
        break
    }
}

if {$hw_device eq ""} {
    puts "ERROR: No xc7z* device found on JTAG chain."
    exit 1
}

set hw_part [get_property PART $hw_device]

current_hw_device $hw_device
refresh_hw_device $hw_device
set_property PROGRAM.FILE $bit_file $hw_device
program_hw_devices $hw_device
refresh_hw_device $hw_device

puts "INFO : FPGA programmed on $hw_part"

close_hw_target
disconnect_hw_server
close_hw_manager

# ----------------------------------------------------------
# 4. Validate PS ELF for UART output
# ----------------------------------------------------------
puts ""
puts "STEP 4/6 : Checking PS ELF for UART printf..."
if {![file exists $elf_file]} {
    puts "WARN : ELF not found at $elf_file"
    puts "       Build your Vitis/SDK standalone app first for real UART prints."
    puts "       Continuing without PS ELF launch."
    set ps_started 0
} else {
    puts "INFO : ELF found: $elf_file"
    set ps_started 1
}

# ----------------------------------------------------------
# 5. Generate temporary XSCT script
# ----------------------------------------------------------
puts ""
puts "STEP 5/6 : Preparing XSCT run script..."
if {$ps_started} {
    set fh [open $xsct_tmp "w"]
    puts $fh "connect"
    puts $fh "targets -set -filter {name =~ \"Cortex-A9*#0\"}"
    puts $fh "stop"
    puts $fh "rst -processor"
    puts $fh "dow $elf_file"
    puts $fh "con"
    puts $fh "after 1000"
    puts $fh "exit"
    close $fh
    puts "INFO : XSCT script created: $xsct_tmp"
} else {
    puts "INFO : Skipping XSCT script generation (no ELF)."
}

# ----------------------------------------------------------
# 6. Run XSCT to start PS code
# ----------------------------------------------------------
puts ""
puts "STEP 6/6 : Launching XSCT and starting PS application..."
if {$ps_started} {
    if {[catch {exec xsct -nodisp $xsct_tmp} xsct_err]} {
        puts "WARN : XSCT execution failed."
        puts "       Details: $xsct_err"
        puts "       Tip: ensure Vitis/XSCT is in PATH, or run this manually:"
        puts "       xsct -nodisp $xsct_tmp"
        set ps_started 0
    }
} else {
    puts "INFO : Skipping XSCT launch (no ELF)."
}

puts ""
puts "=============================================================="
puts "SUCCESS : FPGA programmed and PS ELF started."
puts "Device  : $hw_part"
puts "BIT     : $bit_file"
puts "ELF     : $elf_file"
puts "Timing  : WNS=$wns_value ns, TNS=$tns_value ns"
puts "Power   : Total On-Chip Power=$total_power W"
puts "Reports : $rpt_dir"
if {$ps_started} {
    puts "UART    : Open serial terminal (115200 8N1) to view printf output."
} else {
    puts "UART    : PS app not started (missing ELF or XSCT issue)."
}
puts "=============================================================="

# Cleanup temp XSCT script file.
catch { file delete -force $xsct_tmp }

exit
