`timescale 1ns / 1ps

module btn_interface ( 
    input  logic        clk, 
    input  logic        rst_n, 
    input  logic [3:0]  btn_raw,       // Physical buttons (Active High assumed here)
    input  logic [3:0]  lockout_mask,  // 1 = Player is locked out for this question
    input  logic        quiz_active,   // 1 = Question is active, buzzing allowed
    output logic [3:0]  btn_pressed,   // Clean single-pulse (1 clock cycle)
    output logic [1:0]  winner_id,     // 0-3 who buzzed first
    output logic        buzz_valid     // 1 if a valid buzz occurred this cycle
);

    // 1. Synchronizer
    logic [3:0] sync_1, sync_2;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_1 <= 4'b0;
            sync_2 <= 4'b0;
        end else begin
            sync_1 <= ~btn_raw; // Invert here: Active Low (button pressed connects to GND) -> Active High internal
            sync_2 <= sync_1;
        end
    end

    // 2. Debouncer (20ms)
    // 50 MHz * 20ms = 1,000,000 cycles. Needs a 20-bit counter.
    logic [3:0] btn_stable;
    logic [19:0] debounce_counter [3:0];
    logic [3:0] btn_prev;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < 4; i++) begin
                debounce_counter[i] <= 0;
                btn_stable[i] <= 0;
                btn_prev[i] <= 0;
            end
        end else begin
            for (int i = 0; i < 4; i++) begin
                btn_prev[i] <= sync_2[i];
                if (sync_2[i] != btn_prev[i]) begin
                    debounce_counter[i] <= 0; // reset counter on change
                end else if (debounce_counter[i] < 20'd1_000_000) begin
                    debounce_counter[i] <= debounce_counter[i] + 1;
                end else begin
                    btn_stable[i] <= sync_2[i]; // stable for 20ms
                end
            end
        end
    end

    // 3. Edge Detector (Single Pulse)
    logic [3:0] btn_stable_reg;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            btn_stable_reg <= 4'b0;
        end else begin
            btn_stable_reg <= btn_stable;
        end
    end
    
    assign btn_pressed = btn_stable & ~btn_stable_reg;

    // 4. Priority Encoder & Lockout logic
    always_comb begin
        winner_id = 2'b00;
        buzz_valid = 1'b0;

        if (quiz_active) begin
            // Check player 0
            if (btn_pressed[0] && !lockout_mask[0]) begin
                winner_id = 2'd0;
                buzz_valid = 1'b1;
            end
            // Check player 1
            else if (btn_pressed[1] && !lockout_mask[1]) begin
                winner_id = 2'd1;
                buzz_valid = 1'b1;
            end
            // Check player 2
            else if (btn_pressed[2] && !lockout_mask[2]) begin
                winner_id = 2'd2;
                buzz_valid = 1'b1;
            end
            // Check player 3
            else if (btn_pressed[3] && !lockout_mask[3]) begin
                winner_id = 2'd3;
                buzz_valid = 1'b1;
            end
        end
    end

endmodule
