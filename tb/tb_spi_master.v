// =============================================================================
// Testbench   : tb_spi_master
// Project     : Lab 3 - SPI master (variant 12: SPI, Verilog)
// Author      : Mykytych Mykhailo, KI-407
// Description : Functional verification of spi_master.
//               * generates CLK (50 MHz) and RESET;
//               * feeds test words to the transmitter (MOSI path);
//               * contains a behavioural SPI slave that captures MOSI and
//                 drives MISO with its own words (checks the receiver);
//               * runs every word in all four SPI modes (CPOL/CPHA = 00..11);
//               * self-checking: compares data on both sides and prints
//                 PASS/FAIL, finishes with a summary;
//               * dumps all signals to sim/tb_spi_master.vcd.
// =============================================================================
`timescale 1ns / 1ps

module tb_spi_master;

    // ---- parameters ------------------------------------------------------------
    localparam integer DATA_WIDTH = 8;
    localparam integer CLK_DIV    = 4;          // SCLK = 50 MHz / 8 = 6.25 MHz
    localparam real    CLK_PERIOD = 20.0;       // 50 MHz system clock
    localparam integer N_WORDS    = 6;

    // ---- DUT signals ----------------------------------------------------------
    reg                   clk   = 1'b0;
    reg                   rst_n = 1'b0;
    reg                   start = 1'b0;
    reg  [DATA_WIDTH-1:0] tx_data = 8'h00;
    reg                   cpol = 1'b0;
    reg                   cpha = 1'b0;
    wire [DATA_WIDTH-1:0] rx_data;
    wire                  rx_valid;
    wire                  busy;
    wire                  done;
    wire                  sclk;
    wire                  mosi;
    wire                  miso;
    wire                  ss_n;

    // ---- test vectors ------------------------------------------------------------
    reg [DATA_WIDTH-1:0] master_words [0:N_WORDS-1];  // master -> slave (MOSI)
    reg [DATA_WIDTH-1:0] slave_words  [0:N_WORDS-1];  // slave -> master (MISO)

    integer errors = 0;
    integer checks = 0;

    // ---- clock generator ---------------------------------------------------------
    always #(CLK_PERIOD / 2.0) clk = ~clk;

    // ---- device under test ---------------------------------------------------------
    spi_master #(
        .DATA_WIDTH (DATA_WIDTH),
        .CLK_DIV    (CLK_DIV)
    ) dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .tx_data  (tx_data),
        .cpol     (cpol),
        .cpha     (cpha),
        .rx_data  (rx_data),
        .rx_valid (rx_valid),
        .busy     (busy),
        .done     (done),
        .sclk     (sclk),
        .mosi     (mosi),
        .miso     (miso),
        .ss_n     (ss_n)
    );

    // =========================================================================
    // Behavioural SPI slave (imitates an external device)
    //   sampling edge  : rising when CPOL == CPHA, falling otherwise
    //   shifting edge  : the opposite one
    //   CPHA = 0       : first bit is driven as soon as SS_n goes low
    // =========================================================================
    reg [DATA_WIDTH-1:0] slave_tx_shift;   // data the slave sends
    reg [DATA_WIDTH-1:0] slave_rx_shift;   // data the slave receives
    reg [DATA_WIDTH-1:0] slave_tx_word;    // word loaded for the next frame
    reg                  slave_miso = 1'b0;
    integer              slave_bits;

    // MISO is high-impedance when the slave is not selected
    assign miso = ss_n ? 1'bz : slave_miso;

    wire sample_on_rise = (cpol == cpha);

    task slave_sample;
        begin
            slave_rx_shift = {slave_rx_shift[DATA_WIDTH-2:0], mosi};
            slave_bits     = slave_bits + 1;
        end
    endtask

    task slave_shift;
        begin
            if (cpha) begin                     // CPHA=1: drive on leading edge
                slave_miso     = slave_tx_shift[DATA_WIDTH-1];
                slave_tx_shift = {slave_tx_shift[DATA_WIDTH-2:0], 1'b0};
            end else begin                      // CPHA=0: drive next bit
                slave_tx_shift = {slave_tx_shift[DATA_WIDTH-2:0], 1'b0};
                slave_miso     = slave_tx_shift[DATA_WIDTH-1];
            end
        end
    endtask

    always @(negedge ss_n) begin                // frame start
        slave_tx_shift = slave_tx_word;
        slave_rx_shift = {DATA_WIDTH{1'b0}};
        slave_bits     = 0;
        slave_miso     = cpha ? 1'b0 : slave_tx_word[DATA_WIDTH-1];
    end

    always @(posedge sclk) if (!ss_n) begin
        if (sample_on_rise) slave_sample; else slave_shift;
    end

    always @(negedge sclk) if (!ss_n) begin
        if (sample_on_rise) slave_shift; else slave_sample;
    end

    // =========================================================================
    // Stimulus
    // =========================================================================
    task spi_transfer(input [DATA_WIDTH-1:0] m_word, input [DATA_WIDTH-1:0] s_word);
        begin
            slave_tx_word = s_word;
            @(posedge clk);
            tx_data <= m_word;
            start   <= 1'b1;
            @(posedge clk);
            start   <= 1'b0;
            @(posedge rx_valid);                // receiver finished
            @(posedge done);                    // transmitter finished
            @(posedge clk);

            // check the transmitter (what the slave received on MOSI)
            checks = checks + 1;
            if (slave_rx_shift !== m_word || slave_bits != DATA_WIDTH) begin
                errors = errors + 1;
                $display("[%0t] FAIL mode %0d%0d TX: sent 0x%02h, slave got 0x%02h (%0d bits)",
                         $time, cpol, cpha, m_word, slave_rx_shift, slave_bits);
            end else
                $display("[%0t] PASS mode %0d%0d TX: master -> slave 0x%02h",
                         $time, cpol, cpha, m_word);

            // check the receiver (what the master received on MISO)
            checks = checks + 1;
            if (rx_data !== s_word) begin
                errors = errors + 1;
                $display("[%0t] FAIL mode %0d%0d RX: slave sent 0x%02h, master got 0x%02h",
                         $time, cpol, cpha, s_word, rx_data);
            end else
                $display("[%0t] PASS mode %0d%0d RX: slave -> master 0x%02h",
                         $time, cpol, cpha, rx_data);

            repeat (4) @(posedge clk);          // inter-frame gap
        end
    endtask

    integer mode, i;

    initial begin
        $dumpfile("sim/tb_spi_master.vcd");
        $dumpvars(0, tb_spi_master);

        master_words[0] = 8'hA5; slave_words[0] = 8'h5A;
        master_words[1] = 8'h3C; slave_words[1] = 8'hC3;
        master_words[2] = 8'hFF; slave_words[2] = 8'h00;
        master_words[3] = 8'h00; slave_words[3] = 8'hFF;
        master_words[4] = 8'h81; slave_words[4] = 8'h7E;
        master_words[5] = 8'h4B; slave_words[5] = 8'hD2;   // 'K', arbitrary

        // reset sequence
        rst_n = 1'b0;
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        // idle checks after reset
        checks = checks + 1;
        if (ss_n !== 1'b1 || busy !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL: bus not idle after reset");
        end

        for (mode = 0; mode < 4; mode = mode + 1) begin
            cpol = mode[1];
            cpha = mode[0];
            repeat (4) @(posedge clk);
            // SCLK must idle at CPOL before the first frame of this mode
            checks = checks + 1;
            if (sclk !== cpol) begin
                errors = errors + 1;
                $display("FAIL: SCLK idle level %b before frame, expected CPOL=%b", sclk, cpol);
            end
            $display("---- SPI mode %0d (CPOL=%0d, CPHA=%0d) ----", mode, cpol, cpha);
            for (i = 0; i < N_WORDS; i = i + 1)
                spi_transfer(master_words[i], slave_words[i]);
            // after the frames of this mode the idle SCLK level must equal CPOL
            checks = checks + 1;
            if (sclk !== cpol) begin
                errors = errors + 1;
                $display("FAIL: SCLK idle level %b, expected CPOL=%b", sclk, cpol);
            end
        end

        $display("==================================================");
        if (errors == 0)
            $display("TEST PASSED: %0d checks, 0 errors", checks);
        else
            $display("TEST FAILED: %0d checks, %0d errors", checks, errors);
        $display("==================================================");
        $finish;
    end

    // watchdog: stop if the design hangs
    initial begin
        #2_000_000;
        $display("TEST FAILED: timeout");
        $finish;
    end

endmodule
