# =============================================================
# Cora Z7-10  (xc7z010clg400-1)  Pin Constraints
# Based on official Digilent Cora-Z7-10-Master.xdc
# Vivado 2025.2 – XDC format
# =============================================================

# ----- Clock ------------------------------------------------
# Cora Z7-10 primary oscillator: 125 MHz on pin N18
set_property PACKAGE_PIN N18 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -period 8.000 -name sys_clk [get_ports clk]

# ----- Selector switch (BTN0 on Cora Z7-10 = pin D20) ------
# Use push-button BTN0 as the sel input (active-high)
set_property PACKAGE_PIN D20 [get_ports sel]
set_property IOSTANDARD LVCMOS33 [get_ports sel]

# ----- 7-Segment Display – Cathode segments -----------------
# Mapped to Pmod JA header (all valid CLG400 pins)
# JA1=Y18  JA2=Y19  JA3=Y16  JA4=Y17  JA7=U18  JA8=U19  JA9=W18
set_property PACKAGE_PIN Y18 [get_ports {seg[0]}]
set_property PACKAGE_PIN Y19 [get_ports {seg[1]}]
set_property PACKAGE_PIN Y16 [get_ports {seg[2]}]
set_property PACKAGE_PIN Y17 [get_ports {seg[3]}]
set_property PACKAGE_PIN U18 [get_ports {seg[4]}]
set_property PACKAGE_PIN U19 [get_ports {seg[5]}]
set_property PACKAGE_PIN W18 [get_ports {seg[6]}]

# ----- 7-Segment Display – Anode enables --------------------
# Mapped to Pmod JB header (all valid CLG400 pins)
# JB1=W14  JB2=Y14  JB3=T11  JB4=T10
set_property PACKAGE_PIN W14 [get_ports {an[0]}]
set_property PACKAGE_PIN Y14 [get_ports {an[1]}]
set_property PACKAGE_PIN T11 [get_ports {an[2]}]
set_property PACKAGE_PIN T10 [get_ports {an[3]}]

# ----- Apply IOSTANDARD to all bus ports --------------------
set_property IOSTANDARD LVCMOS33 [get_ports {seg[*]}]
set_property IOSTANDARD LVCMOS33 [get_ports {an[*]}]
