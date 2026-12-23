@echo off
rem Usage: run_fi.bat hdl [experiments]    or    run_fi.bat hls [experiments]
rem Run from this folder in a cmd window where vivado, xvlog, xelab and xsim are on PATH.
setlocal
set D=%1
set N=%2
if "%N%"=="" set N=2000
if "%XILINX_VIVADO%"=="" set XILINX_VIVADO=C:\AMDDesignTools\2026.1\Vivado

call vivado -mode batch -nojournal -nolog -source make_netlist.tcl -tclargs %D% || exit /b 1
python prepare.py %D% || exit /b 1

cd %D%
for %%f in (integrals.txt golden_integrals.txt golden_centroid.txt) do copy /y ..\..\vectors\%%f . >nul
call xvlog ..\fi_cells.v netlist_fi.v ..\tb_fi.v "%XILINX_VIVADO%\data\verilog\src\glbl.v" || exit /b 1
call xelab -L unisims_ver -generic_top "N_EXP=%N%" tb_fi glbl -s fi_sim -timescale 1ns/1ps || exit /b 1
call xsim fi_sim -R
cd ..
endlocal
