@echo off
rem Usage, from this folder:   .\run_fi.bat hdl 10000     then     .\run_fi.bat hls 10000
rem Runs three campaigns for one version: flip-flops, DSP registers and LUT configuration bits.
rem vivado, xvlog, xelab, xsim and python must be on PATH.
setlocal
set D=%1
set N=%2
if "%D%"=="" (echo Usage: run_fi.bat hdl^|hls [runs] & exit /b 1)
if "%N%"=="" set N=10000
if "%XILINX_VIVADO%"=="" set XILINX_VIVADO=C:\AMDDesignTools\2026.1\Vivado

call vivado -mode batch -nojournal -nolog -source make_netlist.tcl -tclargs %D% || exit /b 1
python prepare.py %D% || exit /b 1
cd %D%
for %%F in (stream sizes golden) do copy /y ..\..\vectors\%%F.txt . >nul
call xvlog ..\fi_cells.v dsp_model.v netlist_fi.v ..\tb_fi.v "%XILINX_VIVADO%\data\verilog\src\glbl.v" || exit /b 1
call xelab -L unisims_ver -generic_top "KIND=0" -generic_top "N_EXP=%N%" tb_fi glbl -s fi_ff -timescale 1ns/1ps || exit /b 1
call xelab -L unisims_ver -generic_top "KIND=2" -generic_top "N_EXP=%N%" tb_fi glbl -s fi_dsp -timescale 1ns/1ps || exit /b 1
call xelab -L unisims_ver -generic_top "KIND=1" -generic_top "N_EXP=%N%" tb_fi glbl -s fi_cfg -timescale 1ns/1ps || exit /b 1
call xsim fi_ff -R
call xsim fi_dsp -R
call xsim fi_cfg -R
cd ..
endlocal
