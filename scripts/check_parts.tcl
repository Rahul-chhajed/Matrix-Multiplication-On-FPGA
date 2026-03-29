puts ""
puts "===== ALL Installed Families ====================================="
set families {}
foreach p [get_parts] {
    set f [get_property FAMILY $p]
    if {[lsearch $families $f] == -1} { lappend families $f }
}
foreach f [lsort $families] { puts "  FAMILY: $f" }

puts ""
puts "===== Parts matching xc7z* (Zynq-7000) =========================="
set zynq_parts [get_parts xc7z*]
if {[llength $zynq_parts] == 0} {
    puts "  NONE -- Zynq-7000 is NOT installed."
} else {
    foreach p $zynq_parts { puts "  $p" }
}
puts "=================================================================="
exit
