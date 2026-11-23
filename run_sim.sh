#!/usr/bin/env bash
# Compile and run the SPI master testbench with Icarus Verilog, then render waveforms.
set -euo pipefail
cd "$(dirname "$0")"
iverilog -g2012 -Wall -o sim/tb.vvp rtl/spi_master_tx.v rtl/spi_master_rx.v rtl/spi_master.v tb/tb_spi_master.v
vvp -n sim/tb.vvp | tee sim/sim_result.txt
grep -q "TEST PASSED" sim/sim_result.txt
if python3 -c "import matplotlib" 2>/dev/null; then
  python3 sim/plot_waves.py sim/tb_spi_master.vcd docs/waves
fi
echo "Open sim/tb_spi_master.vcd in GTKWave (or VS Code extension WaveTrace) to inspect all signals."
