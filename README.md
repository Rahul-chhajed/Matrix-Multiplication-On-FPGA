# FPGA Matrix Multiplication on Cora Z7

This repository contains an FPGA matrix multiplication accelerator project with normal and Strassen-aware compute paths, simulation infrastructure, and a tested build/program flow in Vivado.

## What Was Implemented

- Signed INT8-oriented compute datapath.
- Saturation from 16-bit accumulation to INT8 output range.
- Dual-MAC phased scheduling for higher parallelism.
- Strassen term integration (M1 to M7).
- Sparse-aware multiply shortcut that benefits ReLU-like sparse data.
- Hardware target-aware programming flow (auto-detect FPGA part before build/program).

## Why This Helps ReLU Workloads

ReLU-heavy tensors contain many zeros. The sparse-aware multiply skip plus Strassen-aware mode selection reduces unnecessary multiplications and can improve cycle efficiency and dynamic power behavior for sparse inference-style workloads.

## Repository Structure

- rtl/
  - Main RTL modules.
- constraints/
  - XDC pin constraints.
- sim/
  - Simulation testbenches and matrix input/output files.
- scripts/
  - Vivado Tcl and helper scripts for project creation and programming.
- docs/
  - Report and architecture documentation.
- vivado_project/
  - Vivado project files.

## Build and Program (Batch)

Use this command from Windows:

  D:/Xilinaxvivado/2025.2/Vivado/bin/vivado.bat -mode batch -source D:/core_z7/scripts/rebuild_and_program.tcl -log D:/core_z7/scripts/rebuild_and_program.log -journal D:/core_z7/scripts/rebuild_and_program.jou

This flow:

1. Enumerates JTAG targets.
2. Selects detected Zynq FPGA device.
3. Aligns project part to detected hardware.
4. Rebuilds bitstream.
5. Programs FPGA.

## Deployment Evidence (From Log)

See scripts/rebuild_and_program.log for evidence like:

- Selected FPGA detected.
- Bitgen completed successfully.
- Programming step executed.
- Success message after programming.

## Vivado GUI Flow

1. Open vivado_project/core_z7.xpr.
2. Run Synthesis, Implementation, Generate Bitstream.
3. Open Hardware Manager.
4. Connect local hw_server.
5. Program Device with vivado_project/core_z7.runs/impl_1/top_compare.bit.

If cs_server auto-connect fails, use Tcl sequence:

  set_param labtools.enable_cs_server false
  open_hw_manager
  connect_hw_server -url TCP:127.0.0.1:3121
  open_hw_target

## UART Monitoring (PuTTY)

We used PuTTY to connect UART for board-side serial monitoring during bring-up.

Typical PuTTY setup:

1. Connection type: Serial.
2. Serial line: COMx (the USB-UART COM port of the board).
3. Speed: 115200 (or your configured UART baud).
4. Data bits: 8, Stop bits: 1, Parity: None, Flow control: None.

Note:

- Current top-level output path is seven-segment style pins (seg/an).
- UART visibility depends on whether UART transmit logic is instantiated in the active design.

## Output Visibility Limitation and Future Scope

- Current design routes visible output to external 7-segment PMOD pins.
- If external 7-segment hardware is not connected, multiplication still runs but cannot be directly visualized on-board.

Planned/possible improvements:

1. External 7-segment module integration on PMOD.
2. LED fallback output mode.
3. UART numeric result output path.
4. ILA-based internal signal capture.

## Simulation

Simulation details are documented in:

- sim/README.md

This includes:

- matrix file format,
- functional testbench usage,
- benchmark testbench usage.

## Documentation

- docs/matrix_multiplier_progress_report.tex

Contains architecture, implementation summary, deployment notes, screenshots, and future scope.
