`timescale 1ns / 1ps

module tb_quizbuzz ();

    logic clk;
    logic host_reset;
    logic host_correct;
    logic host_wrong;
    logic host_start;
    logic host_end_game;

    logic [7:0] vga_r, vga_g, vga_b;
    logic vga_hs, vga_vs, vga_clk_out, vga_sync_n, vga_blank_n;
    logic uart_rx;
    logic buzzer_pwm;
    logic [3:0] btn_raw;

    quizbuzz_top dut (
        .clk          (clk),
        .host_reset   (host_reset),
        .host_correct (host_correct),
        .host_wrong   (host_wrong),
        .host_start   (host_start),
        .host_end_game(host_end_game),
        .host_reveal  (1'b0), // Unused in TB for now
        .vga_r        (vga_r),
        .vga_g        (vga_g),
        .vga_b        (vga_b),
        .vga_hs       (vga_hs),
        .vga_vs       (vga_vs),
        .vga_clk      (vga_clk_out),
        .vga_sync_n   (vga_sync_n),
        .vga_blank_n  (vga_blank_n),
        .uart_rx      (uart_rx),
        .buzzer_pwm   (buzzer_pwm),
        .btn_raw      (btn_raw)
    );

    // 50 MHz clock generation
    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    initial begin
        // Initialize all inputs
        host_reset    = 1; // Assert reset (active-high)
        host_correct  = 0;
        host_wrong    = 0;
        host_start    = 0;
        host_end_game = 0;
        uart_rx       = 1; // UART idle = high
        btn_raw       = 4'b1111; // KEY buttons idle high (active-low)

        #200;
        host_reset = 0; // Release reset

        // Wait for some time
        #1000;

        // Host starts game (rising edge on SW[3])
        host_start = 1;
        #200;
        host_start = 0;

        // Wait a bit — in real usage, questions would be loaded via UART first
        #5000;

        // Simulate Player 1 pressing KEY[0] (active-low: goes from 1 to 0)
        btn_raw[0] = 0;
        #100;
        btn_raw[0] = 1;

        // Wait for buzz to be recognized
        #2000;

        // Host marks correct
        host_correct = 1;
        #200;
        host_correct = 0;

        #5000;
        $finish;
    end

endmodule
