`timescale 1ns / 1ps

module quizbuzz_top (
    input  logic clk,

    // Host Switches (Active-High Slide Switches on DE1-SoC)
    input  logic host_reset,     // SW[0] — System reset (active-high)
    input  logic host_correct,   // SW[1] — Mark answer correct / true
    input  logic host_wrong,     // SW[2] — Mark answer wrong  / false
    input  logic host_start,     // SW[3] — Start game
    input  logic host_end_game,  // SW[4] — Force game over
    input  logic host_reveal,    // SW[5] — Reveal answer

    // VGA DAC Interface (ADV7123)
    output logic [7:0] vga_r,
    output logic [7:0] vga_g,
    output logic [7:0] vga_b,
    output logic vga_hs,
    output logic vga_vs,
    output logic vga_clk,
    output logic vga_sync_n,
    output logic vga_blank_n,

    // UART RX (GPIO)
    input  logic uart_rx,

    // Buzzer PWM (GPIO)
    output logic buzzer_pwm,

    // Player Buttons — KEY[0]..KEY[3] (Active-Low)
    input  logic [3:0] btn_raw
);

    // =========================================================
    // 2-FF Synchronizers for all asynchronous switch inputs
    // Prevents metastability from corrupting FSM state
    // =========================================================
    logic sw_reset_s1, sw_reset_s2;
    logic sw_correct_s1, sw_correct_s2;
    logic sw_wrong_s1, sw_wrong_s2;
    logic sw_start_s1, sw_start_s2;
    logic sw_end_game_s1, sw_end_game_s2;
    logic sw_reveal_s1, sw_reveal_s2;

    always_ff @(posedge clk) begin
        sw_reset_s1   <= host_reset;
        sw_reset_s2   <= sw_reset_s1;
        sw_correct_s1 <= host_correct;
        sw_correct_s2 <= sw_correct_s1;
        sw_wrong_s1   <= host_wrong;
        sw_wrong_s2   <= sw_wrong_s1;
        sw_start_s1   <= host_start;
        sw_start_s2   <= sw_start_s1;
        sw_end_game_s1 <= host_end_game;
        sw_end_game_s2 <= sw_end_game_s1;
        sw_reveal_s1  <= host_reveal;
        sw_reveal_s2  <= sw_reveal_s1;
    end

    // =========================================================
    // Synchronized reset with proper deassertion
    // Assert immediately (async), deassert synchronously
    // =========================================================
    logic rst_n_sync1, rst_n_sync2;
    logic rst_n;

    always_ff @(posedge clk or posedge sw_reset_s2) begin
        if (sw_reset_s2) begin
            rst_n_sync1 <= 1'b0;
            rst_n_sync2 <= 1'b0;
        end else begin
            rst_n_sync1 <= 1'b1;
            rst_n_sync2 <= rst_n_sync1;
        end
    end
    assign rst_n = rst_n_sync2;

    // Debounce SW[3] (host_start) to prevent bouncing from skipping GAME_OVER
    logic [19:0] sw_start_cnt;
    logic sw_start_stable;
    logic sw_start_prev;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sw_start_cnt <= 0;
            sw_start_stable <= 0;
            sw_start_prev <= 0;
        end else begin
            sw_start_prev <= sw_start_s2;
            if (sw_start_s2 != sw_start_prev) begin
                sw_start_cnt <= 0;
            end else if (sw_start_cnt < 20'd1_000_000) begin
                sw_start_cnt <= sw_start_cnt + 1;
            end else begin
                sw_start_stable <= sw_start_s2;
            end
        end
    end

    // Synchronized host signals (safe to use in all modules)
    logic host_correct_sync, host_wrong_sync, host_start_sync, host_end_game_sync, host_reveal_sync;
    assign host_correct_sync = sw_correct_s2;
    assign host_wrong_sync   = sw_wrong_s2;
    assign host_start_sync   = sw_start_stable;
    assign host_end_game_sync = sw_end_game_s2;
    assign host_reveal_sync  = sw_reveal_s2;

    // -----------------------------------------------------
    // Interconnect Signals
    // -----------------------------------------------------

    // btn_interface -> game_fsm
    logic [3:0] btn_pressed;
    logic [1:0] winner_id;
    logic       buzz_valid;

    // game_fsm -> btn_interface
    logic [3:0] lockout_mask;
    logic       quiz_active;

    // font_uart -> game_fsm
    logic questions_ready;
    logic q_loaded;
    logic no_more_q;

    // game_fsm -> font_uart
    logic load_next_q;

    // game_fsm -> sound_top
    logic sound_correct;
    logic sound_wrong;
    logic sound_timeout;
    logic sound_gameover;

    // game_fsm -> vga_ctrl
    logic [2:0]  state_out;
    logic signed [15:0] p0_score, p1_score, p2_score, p3_score;
    logic [4:0]  time_left;
    logic [1:0]  current_player_latched;
    logic        answer_correct_flag;

    // font_uart <-> vga_ctrl
    logic [6:0] char_code;
    logic [2:0] char_row;
    logic [7:0] font_row_data;
    logic [7:0] vga_q_addr;
    logic [7:0] vga_q_data;

    // -----------------------------------------------------
    // 1. Button Interface
    // -----------------------------------------------------
    btn_interface u_btn_intf (
        .clk          (clk),
        .rst_n        (rst_n),
        .btn_raw      (btn_raw),
        .lockout_mask (lockout_mask),
        .quiz_active  (quiz_active),
        .btn_pressed  (btn_pressed),
        .winner_id    (winner_id),
        .buzz_valid   (buzz_valid)
    );

    // -----------------------------------------------------
    // 2. Game FSM (uses SYNCHRONIZED switch signals)
    // -----------------------------------------------------
    game_fsm u_game_fsm (
        .clk             (clk),
        .rst_n           (rst_n),

        .winner_id       (winner_id),
        .buzz_valid      (buzz_valid),
        .lockout_mask    (lockout_mask),
        .quiz_active     (quiz_active),

        .host_start      (host_start_sync),
        .host_end_game   (host_end_game_sync),
        .host_correct    (host_correct_sync),
        .host_wrong      (host_wrong_sync),

        .questions_ready (questions_ready),
        .load_next_q     (load_next_q),
        .q_loaded        (q_loaded),
        .no_more_q       (no_more_q),

        .state_out       (state_out),
        .p0_score        (p0_score),
        .p1_score        (p1_score),
        .p2_score        (p2_score),
        .p3_score        (p3_score),
        .time_left       (time_left),
        .current_player_out (current_player_latched),
        .answer_correct_flag (answer_correct_flag),

        .sound_correct   (sound_correct),
        .sound_wrong     (sound_wrong),
        .sound_timeout   (sound_timeout),
        .sound_gameover  (sound_gameover)
    );

    // -----------------------------------------------------
    // 3. Font ROM & UART Question Loader
    // -----------------------------------------------------
    font_uart u_font_uart (
        .clk             (clk),
        .rst_n           (rst_n),

        .uart_rx         (uart_rx),
        .questions_ready (questions_ready),

        .load_next_q     (load_next_q),
        .q_loaded        (q_loaded),
        .no_more_q       (no_more_q),

        .char_code       (char_code),
        .char_row        (char_row),
        .font_row_data   (font_row_data),

        .vga_q_addr      (vga_q_addr),
        .vga_q_data      (vga_q_data)
    );

    // -----------------------------------------------------
    // 4. VGA Controller
    // -----------------------------------------------------
    vga_ctrl u_vga_ctrl (
        .clk_50          (clk),
        .rst_n           (rst_n),

        .vga_r           (vga_r),
        .vga_g           (vga_g),
        .vga_b           (vga_b),
        .vga_hs          (vga_hs),
        .vga_vs          (vga_vs),
        .vga_clk         (vga_clk),
        .vga_sync_n      (vga_sync_n),
        .vga_blank_n     (vga_blank_n),

        .state_in        (state_out),
        .p0_score        (p0_score),
        .p1_score        (p1_score),
        .p2_score        (p2_score),
        .p3_score        (p3_score),
        .time_left       (time_left),
        .lockout_mask    (lockout_mask),
        .current_player  (current_player_latched),
        .answer_correct_flag (answer_correct_flag),
        .reveal_answer   (host_reveal_sync),

        .char_code       (char_code),
        .char_row        (char_row),
        .font_row_data   (font_row_data),
        .vga_q_addr      (vga_q_addr),
        .vga_q_data      (vga_q_data)
    );

    // -----------------------------------------------------
    // 5. Sound Synthesizer
    // -----------------------------------------------------
    sound_top u_sound_top (
        .clk             (clk),
        .rst_n           (rst_n),

        .sound_correct   (sound_correct),
        .sound_wrong     (sound_wrong),
        .sound_timeout   (sound_timeout),
        .sound_gameover  (sound_gameover),
        .sound_btn_press (|btn_pressed),

        .buzzer_pwm      (buzzer_pwm)
    );

endmodule