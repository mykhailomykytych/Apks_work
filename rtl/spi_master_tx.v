// =============================================================================
// Module      : spi_master_tx
// Project     : Lab 3 - SPI master (variant 12: SPI, Verilog)
// Author      : Mykytych Mykhailo, KI-407
// Description : Transmitter part of an SPI master.
//               * generates the serial clock SCLK from the system clock
//                 (SCLK frequency = F_clk / (2 * CLK_DIV));
//               * controls the slave-select line SS_n;
//               * shifts the parallel word tx_data out on MOSI, MSB first;
//               * supports all four SPI modes (CPOL, CPHA);
//               * produces a one-cycle "sample_tick" on every sampling edge of
//                 SCLK, which the receiver (spi_master_rx) uses to latch MISO.
//
// Transmitter FSM:
//   IDLE  --start-->  SETUP --half period--> TRANSFER --2*DATA_WIDTH edges-->
//   HOLD  --half period--> DONE --1 clk--> IDLE
// =============================================================================
`timescale 1ns / 1ps

module spi_master_tx #(
    parameter integer DATA_WIDTH = 8,   // bits per frame
    parameter integer CLK_DIV    = 4    // system clocks per SCLK half period (>= 2)
) (
    // ---- system interface ----------------------------------------------------
    input  wire                  clk,         // system clock
    input  wire                  rst_n,       // asynchronous reset, active low
    input  wire                  start,       // 1-cycle pulse: begin a frame
    input  wire [DATA_WIDTH-1:0] tx_data,     // word to transmit (latched on start)
    input  wire                  cpol,        // clock polarity: idle level of SCLK
    input  wire                  cpha,        // clock phase: 0 - sample on leading edge
    output reg                   busy,        // 1 while a frame is in progress
    output reg                   done,        // 1-cycle pulse at the end of a frame
    output reg                   frame_start, // 1-cycle pulse when SS_n is asserted
    output reg                   sample_tick, // 1-cycle pulse on every sampling edge
    // ---- SPI bus ---------------------------------------------------------------
    output wire                  sclk,        // serial clock
    output reg                   mosi,        // master out, slave in
    output reg                   ss_n         // slave select, active low
);

    // ---- FSM state encoding ---------------------------------------------------
    localparam [2:0] S_IDLE     = 3'd0,  // bus idle, waiting for start
                     S_SETUP    = 3'd1,  // SS_n asserted, first bit on MOSI (CPHA=0)
                     S_TRANSFER = 3'd2,  // SCLK toggling, data shifted
                     S_HOLD     = 3'd3,  // last edge done, keep SS_n low half period
                     S_DONE     = 3'd4;  // SS_n released, report completion

    localparam integer EDGES   = 2 * DATA_WIDTH;          // SCLK edges per frame
    localparam integer DIV_W   = (CLK_DIV  > 1) ? $clog2(CLK_DIV) : 1;
    localparam integer EDGE_W  = $clog2(EDGES + 1);

    // ---- internal registers ---------------------------------------------------
    reg [2:0]            state;        // current FSM state
    reg [DIV_W-1:0]      div_cnt;      // clock divider counter (half period)
    reg [EDGE_W-1:0]     edge_cnt;     // number of SCLK edges generated so far
    reg [DATA_WIDTH-1:0] shift_reg;    // transmit shift register
    reg                  sclk_int;     // SCLK in "CPOL=0" form (idle = 0)
    reg                  cpol_r;       // mode latched for the whole frame
    reg                  cpha_r;

    // half_tick: one SCLK half period has elapsed
    wire half_tick = (div_cnt == CLK_DIV - 1);
    // the edge generated at this tick is a leading edge (even index) or trailing
    wire leading   = (edge_cnt[0] == 1'b0);

    // SCLK output: invert the internal clock for CPOL = 1
    assign sclk = sclk_int ^ cpol_r;

    // ---- clock divider ---------------------------------------------------------
    // Counts system clocks while the FSM is in a timed state.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            div_cnt <= {DIV_W{1'b0}};
        else if (state == S_SETUP || state == S_TRANSFER || state == S_HOLD)
            div_cnt <= half_tick ? {DIV_W{1'b0}} : div_cnt + 1'b1;
        else
            div_cnt <= {DIV_W{1'b0}};
    end

    // ---- main FSM --------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= S_IDLE;
            busy        <= 1'b0;
            done        <= 1'b0;
            frame_start <= 1'b0;
            sample_tick <= 1'b0;
            ss_n        <= 1'b1;
            mosi        <= 1'b0;
            sclk_int    <= 1'b0;
            edge_cnt    <= {EDGE_W{1'b0}};
            shift_reg   <= {DATA_WIDTH{1'b0}};
            cpol_r      <= 1'b0;
            cpha_r      <= 1'b0;
        end else begin
            // default values of the single-cycle pulses
            done        <= 1'b0;
            frame_start <= 1'b0;
            sample_tick <= 1'b0;

            case (state)
                // ---------------------------------------------------------------
                S_IDLE: begin
                    sclk_int <= 1'b0;
                    ss_n     <= 1'b1;
                    // While idle, SCLK follows the requested polarity at once, so
                    // a CPOL change never produces a false SCLK edge together
                    // with the SS_n assertion (bug found by the testbench).
                    cpol_r   <= cpol;
                    cpha_r   <= cpha;
                    if (start) begin
                        shift_reg   <= tx_data;
                        busy        <= 1'b1;
                        ss_n        <= 1'b0;          // select the slave
                        frame_start <= 1'b1;
                        edge_cnt    <= {EDGE_W{1'b0}};
                        // CPHA = 0: the first bit must be valid before the first edge
                        mosi        <= cpha ? 1'b0 : tx_data[DATA_WIDTH-1];
                        state       <= S_SETUP;
                    end
                end
                // ---------------------------------------------------------------
                S_SETUP: begin                         // SS_n -> first SCLK edge delay
                    if (half_tick)
                        state <= S_TRANSFER;
                end
                // ---------------------------------------------------------------
                S_TRANSFER: begin
                    if (half_tick) begin
                        sclk_int <= ~sclk_int;         // generate an SCLK edge
                        edge_cnt <= edge_cnt + 1'b1;

                        // sampling edge: leading for CPHA=0, trailing for CPHA=1
                        if (leading ^ cpha_r)
                            sample_tick <= 1'b1;

                        // shifting edge
                        if (cpha_r) begin
                            if (leading) begin          // CPHA=1: drive on leading edge
                                mosi      <= shift_reg[DATA_WIDTH-1];
                                shift_reg <= {shift_reg[DATA_WIDTH-2:0], 1'b0};
                            end
                        end else begin
                            if (!leading && edge_cnt != EDGES - 1) begin // CPHA=0: trailing
                                mosi      <= shift_reg[DATA_WIDTH-2];
                                shift_reg <= {shift_reg[DATA_WIDTH-2:0], 1'b0};
                            end
                        end

                        if (edge_cnt == EDGES - 1)
                            state <= S_HOLD;
                    end
                end
                // ---------------------------------------------------------------
                S_HOLD: begin                          // last edge -> SS_n release delay
                    if (half_tick) begin
                        ss_n  <= 1'b1;
                        state <= S_DONE;
                    end
                end
                // ---------------------------------------------------------------
                S_DONE: begin
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    mosi  <= 1'b0;
                    state <= S_IDLE;
                end
                // ---------------------------------------------------------------
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
