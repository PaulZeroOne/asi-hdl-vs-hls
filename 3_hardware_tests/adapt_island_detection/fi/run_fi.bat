@echo off
rem Usage, from this folder:   .\run_fi.bat hdl 2000     then     .\run_fi.bat hls 2000
rem Runs both campaigns for one version: flip-flop flips, then LUT configuration flips.
rem vivado, xvlog, xelab, xsim and python must be on PATH.
setlocal
set D=%1
set N=%2
if "%D%"=="" (echo Usage: run_fi.bat hdl^|hls [runs] & exit /b 1)
if "%N%"=="" set N=2000
if "%XILINX_VIVADO%"=="" set XILINX_VIVADO=C:\AMDDesignTools\2026.1\Vivado

call vivado -mode batch -nojournal -nolog -source make_netlist.tcl -tclargs %D% || exit /b 1
python prepare.py %D% || exit /b 1
cd %D%
copy /y ..\..\vectors\beats.txt . >nul
copy /y ..\..\vectors\centroids.txt . >nul
call xvlog ..\fi_cells.v netlist_fi.v ..\tb_fi.v "%XILINX_VIVADO%\data\verilog\src\glbl.v" || exit /b 1
call xelab -L unisims_ver -generic_top "KIND=0" -generic_top "N_EXP=%N%" tb_fi glbl -s fi_ff -timescale 1ns/1ps || exit /b 1
call xelab -L unisims_ver -generic_top "KIND=1" -generic_top "N_EXP=%N%" tb_fi glbl -s fi_cfg -timescale 1ns/1ps || exit /b 1
call xsim fi_ff -R
call xsim fi_cfg -R
cd ..
endlocal
