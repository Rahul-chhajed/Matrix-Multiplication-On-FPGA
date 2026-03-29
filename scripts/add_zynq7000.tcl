# =============================================================
# add_zynq7000.tcl  –  Diagnostic helper
# Source in Vivado Tcl console to verify Zynq-7000 device availability.
#
# Usage (Vivado Tcl Console):
#   source D:/core_z7/scripts/add_zynq7000.tcl
#
# Usage (batch):
#   vivado.bat -mode batch -source D:/core_z7/scripts/add_zynq7000.tcl
# =============================================================

set target_part "xc7z010clg400-1"

puts ""
puts "===== Zynq-7000 Device Availability Check ================"

# In Vivado 2025.x the Zynq-7000 family property value is "zynq" (not "zynq7")
set zynq_parts [get_parts xc7z*]

if {[llength $zynq_parts] == 0} {
    puts "RESULT : NO Zynq-7000 parts found in this Vivado installation."
    puts ""
    puts "ACTION : Open Xilinx Unified Installer -> Modify Vivado 2025.2"
    puts "         Tick: Zynq-7000   and   7 Series"
    puts "         Click Install (~5-15 min download)."
} else {
    puts "Zynq-7000 family is INSTALLED.  Parts found:"
    foreach p $zynq_parts { puts "  $p" }
    puts ""

    # Check the specific Cora Z7-10 part
    set match [lsearch -exact $zynq_parts $target_part]
    if {$match == -1} {
        puts "WARNING : Specific part '$target_part' not found in the list above."
    } else {
        puts "OK : Target part '$target_part' is available -- ready to create project."
    }
}

puts "==========================================================="
puts ""
