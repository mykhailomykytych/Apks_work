# Лабораторна робота №3 — SPI master на Verilog

| | |
|---|---|
| **Студент** | Микитич Михайло Васильович |
| **Група** | КІ-407 |
| **Варіант** | 12 — протокол **SPI**, мова **Verilog** |

## Структура
| Шлях | Призначення |
|---|---|
| `rtl/spi_master_tx.v` | Передавач: дільник частоти, генерація SCLK і SS_n, FSM, зсув MOSI, 4 режими CPOL/CPHA |
| `rtl/spi_master_rx.v` | Приймач: вибірка MISO за `sample_tick`, збирання слова, `rx_valid` |
| `rtl/spi_master.v` | Верхній модуль (Tx + Rx), повнодуплексний SPI master |
| `tb/tb_spi_master.v` | Самоперевірний тестбенч: CLK 50 МГц, RESET, поведінкова модель SPI slave, 6 слів × 4 режими |
| `sim/plot_waves.py` | Побудова PNG-осцилограм із VCD |
| `docs/fsm.md` | Діаграми станів передавача та приймача |
| `docs/waves/` | Осцилограми симуляції |

## Параметри
- `DATA_WIDTH = 8` — біт у кадрі (MSB first);
- `CLK_DIV = 4` — `F_SCLK = F_clk / (2·CLK_DIV)` = 50 МГц / 8 = **6.25 МГц**;
- режим SPI задається входами `cpol`, `cpha` (режими 0–3).

## Запуск симуляції
Потрібно: [Icarus Verilog](https://bleyer.org/icarus/) (Windows: встановлювач містить і GTKWave), Python 3 з `matplotlib` (необов'язково, лише для PNG).

```bash
./run_sim.sh        # Linux/macOS
run_sim.bat         # Windows
```
Очікуваний результат: `TEST PASSED: 57 checks, 0 errors`.
Часові діаграми: відкрити `sim/tb_spi_master.vcd` у GTKWave або у VS Code
(розширення **WaveTrace** / **Verilog-HDL/SystemVerilog**).
