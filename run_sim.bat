@echo off
rem Compile and run the SPI master testbench with Icarus Verilog (Windows).
cd /d "%~dp0"
iverilog -g2012 -Wall -o sim\tb.vvp rtl\spi_master_tx.v rtl\spi_master_rx.v rtl\spi_master.v tb\tb_spi_master.v || exit /b 1
vvp -n sim\tb.vvp > sim\sim_result.txt
type sim\sim_result.txt
findstr /C:"TEST PASSED" sim\sim_result.txt >nul || exit /b 1
python sim\plot_waves.py sim\tb_spi_master.vcd docs\waves
echo Open sim\tb_spi_master.vcd in GTKWave or VS Code WaveTrace.
