// =============================================================================
// Module      : spi_master (top level)
// Project     : Lab 3 - SPI master (variant 12: SPI, Verilog)
// Author      : Mykytych Mykhailo, KI-407
// Description : Full-duplex SPI master = transmitter (spi_master_tx) +
//               receiver (spi_master_rx). One call of "start" transmits tx_data
//               on MOSI and simultaneously receives a word from MISO.
//
//   clk/rst_n ---+------------------+
//                |                  |
//   start ------>|  spi_master_tx   |---- sclk, mosi, ss_n ---> SPI slave
//   tx_data ---->|                  |
//   cpol,cpha -->|                  |-- frame_start, sample_tick --+
//                +------------------+                              |
//                +------------------+                              |
//   rx_data <----|  spi_master_rx   |<-----------------------------+
//   rx_valid <---|                  |<---- miso <--------------- SPI slave
//                +------------------+
// =============================================================================
`timescale 1ns / 1ps

module spi_master #(
    parameter integer DATA_WIDTH = 8,   // bits per frame
    parameter integer CLK_DIV    = 4    // SCLK = F_clk / (2 * CLK_DIV)
) (
    input  wire                  clk,
    input  wire                  rst_n,
    // user interface
    input  wire                  start,     // begin transfer (1-cycle pulse)
    input  wire [DATA_WIDTH-1:0] tx_data,   // data to send
    input  wire                  cpol,      // SPI mode: clock polarity
    input  wire                  cpha,      // SPI mode: clock phase
    output wire [DATA_WIDTH-1:0] rx_data,   // received data
    output wire                  rx_valid,  // rx_data valid pulse
    output wire                  busy,      // transfer in progress
    output wire                  done,      // transfer finished pulse
    // SPI bus
    output wire                  sclk,
    output wire                  mosi,
    input  wire                  miso,
    output wire                  ss_n
);

    wire frame_start;   // TX -> RX: frame begins
    wire sample_tick;   // TX -> RX: sampling edge of SCLK

    spi_master_tx #(
        .DATA_WIDTH (DATA_WIDTH),
        .CLK_DIV    (CLK_DIV)
    ) u_tx (
        .clk         (clk),
        .rst_n       (rst_n),
        .start       (start),
        .tx_data     (tx_data),
        .cpol        (cpol),
        .cpha        (cpha),
        .busy        (busy),
        .done        (done),
        .frame_start (frame_start),
        .sample_tick (sample_tick),
        .sclk        (sclk),
        .mosi        (mosi),
        .ss_n        (ss_n)
    );

    spi_master_rx #(
        .DATA_WIDTH (DATA_WIDTH)
    ) u_rx (
        .clk         (clk),
        .rst_n       (rst_n),
        .frame_start (frame_start),
        .sample_tick (sample_tick),
        .miso        (miso),
        .rx_data     (rx_data),
        .rx_valid    (rx_valid)
    );

endmodule
