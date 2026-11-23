// =============================================================================
// Module      : spi_master_rx
// Project     : Lab 3 - SPI master (variant 12: SPI, Verilog)
// Author      : Mykytych Mykhailo, KI-407
// Description : Receiver part of an SPI master.
//               The receiver does not generate SCLK itself; it is driven by the
//               transmitter (spi_master_tx), which issues:
//                 * frame_start - clears the bit counter at the start of a frame;
//                 * sample_tick - one pulse on every sampling edge of SCLK.
//               On each sample_tick the MISO line is shifted into rx_shift
//               (MSB first). After DATA_WIDTH bits the word is copied to
//               rx_data and rx_valid is pulsed for one clock.
//
// Receiver logic:
//   WAIT  --frame_start--> RECEIVE (count bits on sample_tick)
//   RECEIVE --DATA_WIDTH bits--> output word, rx_valid = 1 --> WAIT
// =============================================================================
`timescale 1ns / 1ps

module spi_master_rx #(
    parameter integer DATA_WIDTH = 8
) (
    input  wire                  clk,          // system clock
    input  wire                  rst_n,        // asynchronous reset, active low
    input  wire                  frame_start,  // from TX: new frame, clear counter
    input  wire                  sample_tick,  // from TX: sample MISO now
    input  wire                  miso,         // master in, slave out
    output reg  [DATA_WIDTH-1:0] rx_data,      // last received word
    output reg                   rx_valid      // 1-cycle pulse: rx_data updated
);

    localparam integer CNT_W = $clog2(DATA_WIDTH + 1);

    reg [DATA_WIDTH-1:0] rx_shift;   // receive shift register
    reg [CNT_W-1:0]      bit_cnt;    // number of bits received in this frame

    // Two-stage synchronizer is not needed: MISO is launched by the slave on the
    // opposite SCLK edge, so it is stable half an SCLK period before sampling.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_shift <= {DATA_WIDTH{1'b0}};
            rx_data  <= {DATA_WIDTH{1'b0}};
            bit_cnt  <= {CNT_W{1'b0}};
            rx_valid <= 1'b0;
        end else begin
            rx_valid <= 1'b0;

            if (frame_start) begin
                bit_cnt <= {CNT_W{1'b0}};
            end else if (sample_tick) begin
                rx_shift <= {rx_shift[DATA_WIDTH-2:0], miso};   // MSB first
                if (bit_cnt == DATA_WIDTH - 1) begin
                    rx_data  <= {rx_shift[DATA_WIDTH-2:0], miso};
                    rx_valid <= 1'b1;
                    bit_cnt  <= {CNT_W{1'b0}};
                end else begin
                    bit_cnt <= bit_cnt + 1'b1;
                end
            end
        end
    end

endmodule
