# =============================================================
# rebuild_and_program.tcl
# Resets synth/impl runs, rebuilds with updated XDC, generates
# bitstream, then programs the Cora Z7 via JTAG.
#
# Usage:
#   vivado.bat -mode batch -source D:/core_z7/scripts/rebuild_and_program.tcl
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

proc map_hw_part_to_full_part {hw_part_short} {
    # Cora Z7 commonly uses either xc7z007s or xc7z010 in CLG400 package.
    switch -- $hw_part_short {
        "xc7z007s" { return "xc7z007sclg400-1" }
        "xc7z010"  { return "xc7z010clg400-1" }
        default     { return "" }
    }
}

puts ""
puts "===== Cora Z7 Rebuild + Program Flow ========================="

# ----------------------------------------------------------
# 0. Enumerate hardware targets/devices and select FPGA
# ----------------------------------------------------------
puts ""
puts "STEP 0/7 : Enumerating hardware targets and selecting FPGA..."

open_hw_manager
connect_hw_server -allow_non_jtag

set targets [get_hw_targets]
if {[llength $targets] == 0} {
    puts ""
    puts "ERROR: No JTAG hardware target found."
    puts "  - Connect the Cora Z7 via the USB-JTAG micro-USB port"
    puts "  - Power it on (PWR LED should be lit)"
    puts "  - Check Device Manager for 'Xilinx USB Cable' driver"
    exit 1
}

puts "INFO : Available hardware targets:"
set chosen_target ""
set chosen_hw_device ""
set chosen_hw_part ""
set target_idx 0

foreach target $targets {
    incr target_idx
    puts "  [$target_idx] $target"

    catch { close_hw_target $target }
    if {[catch { open_hw_target $target } open_err]} {
        puts "      WARN: Could not open target: $open_err"
        continue
    }

    refresh_hw_target
    set devs [get_hw_devices]
    if {[llength $devs] == 0} {
        puts "      No devices found on this target."
        continue
    }

    foreach dev $devs {
        set part_name [get_property PART $dev]
        puts "      Device: $part_name"
        if {$chosen_hw_device eq "" && [string match "xc7z*" $part_name]} {
            set chosen_target $target
            set chosen_hw_device $dev
            set chosen_hw_part $part_name
        }
    }
}

if {$chosen_hw_device eq ""} {
    puts ""
    puts "ERROR: No Zynq (xc7z*) FPGA found on any hardware target."
    exit 1
}

if {[current_hw_target] ne $chosen_target} {
    catch { open_hw_target $chosen_target }
}

puts "INFO : Selected target: $chosen_target"
puts "INFO : Selected FPGA : $chosen_hw_part"

set selected_proj_part [map_hw_part_to_full_part $chosen_hw_part]
if {$selected_proj_part eq ""} {
    puts ""
    puts "ERROR: Unsupported FPGA part '$chosen_hw_part' for this script."
    puts "       Update map_hw_part_to_full_part in this file with the correct full part."
    exit 1
}

puts "INFO : Build target part: $selected_proj_part"

# ----------------------------------------------------------
# 1. Open the project
# ----------------------------------------------------------
if {![file exists $proj_xpr]} {
    puts "ERROR: Project not found at $proj_xpr"
    puts "       Run create_core_z7_project.tcl first."
    exit 1
}
open_project $proj_xpr
puts "INFO : Project opened."

set current_proj_part [get_property PART [current_project]]
if {$current_proj_part ne $selected_proj_part} {
    puts "INFO : Project part '$current_proj_part' does not match selected FPGA."
    puts "INFO : Updating project part to '$selected_proj_part' ..."
    set_property PART $selected_proj_part [current_project]
    update_compile_order -fileset sources_1
}

# ----------------------------------------------------------
# 2. Reset runs to pick up updated constraints/part
# ----------------------------------------------------------
puts ""
puts "STEP 2/7 : Resetting runs (to apply updated constraints/part)..."
reset_run synth_1
reset_run impl_1
puts "INFO : Runs reset."

# ----------------------------------------------------------
# 3. Synthesis
# ----------------------------------------------------------
puts ""
puts "STEP 3/7 : Running Synthesis..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    puts "ERROR: Synthesis failed."
    exit 1
}
puts "INFO : Synthesis complete."

# ----------------------------------------------------------
# 4. Implementation
# ----------------------------------------------------------
puts ""
puts "STEP 4/7 : Running Implementation..."
launch_runs impl_1 -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    puts "ERROR: Implementation failed."
    exit 1
}
puts "INFO : Implementation complete."

# ----------------------------------------------------------
# 5. Bitstream generation
# ----------------------------------------------------------
puts ""
puts "STEP 5/7 : Generating Bitstream..."
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {![file exists $bit_file]} {
    puts "ERROR: Bitstream not found at $bit_file"
    exit 1
}
puts "INFO : Bitstream generated: $bit_file"

# ----------------------------------------------------------
# 6. Reports (timing / power / hardware utilization)
# ----------------------------------------------------------
puts ""
puts "STEP 6/7 : Generating implementation reports..."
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
# 6. Program the board via JTAG
# ----------------------------------------------------------
puts ""
puts "STEP 7/7 : Programming selected FPGA..."

# Re-open selected target to make sure handle is valid after build steps.
catch { close_hw_target $chosen_target }
open_hw_target $chosen_target
refresh_hw_target

set hw_device ""
foreach dev [get_hw_devices] {
    if {[get_property PART $dev] eq $chosen_hw_part} {
        set hw_device $dev
        break
    }
}

if {$hw_device eq ""} {
    puts "ERROR: Selected FPGA '$chosen_hw_part' is no longer present on '$chosen_target'."
    exit 1
}

puts "INFO : Programming FPGA device: [get_property PART $hw_device]"
current_hw_device $hw_device
refresh_hw_device $hw_device
set_property PROGRAM.FILE $bit_file $hw_device
puts "INFO : Programming bitstream..."
program_hw_devices $hw_device
refresh_hw_device $hw_device

puts ""
puts "====================================================="
puts "  SUCCESS : Cora Z7 PROGRAMMED!"
puts "  Bitstream : $bit_file"
puts "  Device    : [get_property PART $hw_device]"
puts "  Timing    : WNS=$wns_value ns, TNS=$tns_value ns"
puts "  Power     : Total On-Chip Power=$total_power W"
puts "  Reports   : $rpt_dir"
puts "====================================================="
puts ""
puts "FINAL RESULT: Build, timing/power/hardware reports, and flash completed successfully on Cora Z7."
puts "  On the board you should see:"
puts "  - 7-seg display cycling through matrix result digits"
puts "  - BTN0 (D20) toggles between accelerator / normal mode"
puts "====================================================="

close_hw_target
disconnect_hw_server
close_hw_manager
exit
