@echo off
rem Usage, from this folder:   .\run_fi.bat hdl 2000     then     .\run_fi.bat hls 2000
rem Runs the campaigns for one version: flip-flops, LUT configuration bits and, for hls, RAM contents
rem (4 times as many runs, because most RAM bits do nothing).
rem vivado, xvlog, xelab, xsim and python must be on PATH.
setlocal
set D=%1
set N=%2
if "%D%"=="" (echo Usage: run_fi.bat hdl^|hls [runs] & exit /b 1)
if "%N%"=="" set N=2000
set /a NR=4*%N%
if "%XILINX_VIVADO%"=="" set XILINX_VIVADO=C:\AMDDesignTools\2026.1\Vivado

call vivado -mode batch -nojournal -nolog -source make_netlist.tcl -tclargs %D% || exit /b 1
python prepare.py %D% || exit /b 1
cd %D%
for %%F in (samples events peds golden bounds thr) do copy /y ..\..\vectors\%%F.txt . >nul
call xvlog ..\fi_cells.v netlist_fi.v ..\tb_fi.v "%XILINX_VIVADO%\data\verilog\src\glbl.v" || exit /b 1
call xelab -L unisims_ver -generic_top "KIND=0" -generic_top "N_EXP=%N%" tb_fi glbl -s fi_ff -timescale 1ns/1ps || exit /b 1
call xelab -L unisims_ver -generic_top "KIND=1" -generic_top "N_EXP=%N%" tb_fi glbl -s fi_cfg -timescale 1ns/1ps || exit /b 1
if "%D%"=="hls" (
    call xvlog -work ramlib -f ram_files.f ..\tb_fi.v || exit /b 1
    call xelab -generic_top "KIND=2" -generic_top "N_EXP=%NR%" ramlib.tb_fi -L ramlib -s fi_ram -timescale 1ns/1ps || exit /b 1
    call xsim fi_ram -R
)
call xsim fi_ff -R
call xsim fi_cfg -R
cd ..
endlocal
