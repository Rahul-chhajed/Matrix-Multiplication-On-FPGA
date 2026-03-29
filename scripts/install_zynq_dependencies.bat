@echo off
setlocal

set XSETUP=D:\Xilinaxvivado\.xinstall\2025.2\xsetup.exe
set CONFIG=D:\core_z7\scripts\zynq_only_install_config.txt

echo ============================================================
echo  Cora Z7 -- Zynq-7000 Dependency Installer
echo  Vivado 2025.2  ^|  Batch Modify Mode
echo ============================================================

if not exist "%XSETUP%" (
  echo.
  echo ERROR: xsetup.exe not found at:
  echo   %XSETUP%
  echo.
  echo Make sure Vivado 2025.2 is installed at D:\Xilinaxvivado\2025.2
  exit /b 1
)

if not exist "%CONFIG%" (
  echo.
  echo ERROR: Install config not found at:
  echo   %CONFIG%
  exit /b 1
)

echo.
echo [1/1] Running Xilinx Unified Installer in batch Modify mode...
echo       Adding: Zynq-7000 + 7 Series device families
echo.

"%XSETUP%" -b Modify -a XilinxEULA,3rdPartyEULA --location D:\Xilinaxvivado\2025.2 --config "%CONFIG%"
set ERR=%errorlevel%

if %ERR% neq 0 (
  echo.
  echo ============================================================
  echo  Batch install returned exit code %ERR%
  echo  Falling back to GUI mode is recommended:
  echo.
  echo  1. Run: D:\Xilinaxvivado\.xinstall\2025.2\xsetup.exe
  echo  2. Select "Modify" on Vivado ML Standard 2025.2
  echo  3. Under Devices, tick: Zynq-7000    AND    7 Series
  echo  4. Click Next / Install (~5-15 min download)
  echo  5. After install, verify:
  echo       D:\Xilinaxvivado\2025.2\data\parts\installed_devices.txt
  echo     should contain "zynq7000" and "zynq7l" sections.
  echo ============================================================
  exit /b %ERR%
)

echo.
echo ============================================================
echo  Success! Zynq-7000 and 7 Series device support installed.
echo  You can now run:
echo    vivado.bat -mode batch -source D:/core_z7/scripts/create_core_z7_project.tcl
echo ============================================================
endlocal
exit /b 0
