# Діаграма станів (FSM) SPI master

## Передавач `spi_master_tx`

```mermaid
stateDiagram-v2
    [*] --> IDLE : rst_n = 0
    IDLE --> IDLE : start = 0 / SS_n=1, SCLK=CPOL
    IDLE --> SETUP : start = 1 / latch tx_data, SS_n=0,\nMOSI=MSB (CPHA=0), frame_start
    SETUP --> TRANSFER : half_tick (затримка SS_n → перший фронт)
    TRANSFER --> TRANSFER : half_tick / SCLK toggle, edge_cnt++,\nshift MOSI, sample_tick
    TRANSFER --> HOLD : half_tick && edge_cnt = 2·N−1
    HOLD --> DONE : half_tick / SS_n = 1
    DONE --> IDLE : busy = 0, done = 1
```

| Стан | Код | Дії | Вихід із стану |
|---|---|---|---|
| IDLE | 0 | `SS_n=1`, `SCLK=CPOL`, режим CPOL/CPHA відстежує входи | `start=1` |
| SETUP | 1 | `SS_n=0`, при CPHA=0 на MOSI вже старший біт | минув півперіод SCLK |
| TRANSFER | 2 | кожні `CLK_DIV` тактів — фронт SCLK; парний фронт — leading, непарний — trailing | згенеровано `2·DATA_WIDTH` фронтів |
| HOLD | 3 | утримання `SS_n=0` після останнього фронту | минув півперіод SCLK |
| DONE | 4 | `busy=0`, імпульс `done` | наступний такт |

Фронти в режимах SPI:

| Режим | CPOL | CPHA | Рівень SCLK у спокої | Вибірка (sample) | Зсув (shift) |
|---|---|---|---|---|---|
| 0 | 0 | 0 | 0 | наростаючий (leading) | спадний (trailing) |
| 1 | 0 | 1 | 0 | спадний (trailing) | наростаючий (leading) |
| 2 | 1 | 0 | 1 | спадний (leading) | наростаючий (trailing) |
| 3 | 1 | 1 | 1 | наростаючий (trailing) | спадний (leading) |

## Приймач `spi_master_rx`

```mermaid
stateDiagram-v2
    [*] --> WAIT
    WAIT --> RECEIVE : frame_start / bit_cnt = 0
    RECEIVE --> RECEIVE : sample_tick / rx_shift = {rx_shift, MISO}, bit_cnt++
    RECEIVE --> WAIT : sample_tick && bit_cnt = N−1 /\nrx_data = word, rx_valid = 1
```

Приймач не генерує SCLK: на кожному фронті вибірки передавач видає
імпульс `sample_tick`, і приймач зсуває лінію MISO у регістр (старшим бітом
уперед). Після `DATA_WIDTH` бітів слово переписується в `rx_data`, а
`rx_valid` на один такт дорівнює 1. MISO стабільний на момент вибірки, бо slave
змінює його на протилежному фронті SCLK, тобто за пів періоду SCLK до вибірки.
