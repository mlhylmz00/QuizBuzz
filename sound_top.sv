`timescale 1ns / 1ps

module sound_top (
    input  logic clk,
    input  logic rst_n,
    
    // Triggers from game_fsm (1 clk pulse)
    input  logic sound_correct,
    input  logic sound_wrong,
    input  logic sound_timeout,
    input  logic sound_gameover,
    
    // PWM output to passive buzzer
    output logic buzzer_pwm,
    
    // Trigger for button press
    input  logic sound_btn_press
);

    // Note Half-Periods (50MHz / (Freq * 2))
    // Adjusted 2 octaves up for much higher volume (resonance ~2-4kHz)
    localparam [19:0] P_C4 = 23888;
    localparam [19:0] P_D4 = 21283;
    localparam [19:0] P_E4 = 18960;
    localparam [19:0] P_G4 = 15944;
    localparam [19:0] P_A4 = 14204;
    localparam [19:0] P_C5 = 11944;
    localparam [19:0] P_E5 = 9480;
    localparam [19:0] P_G5 = 7972;
    localparam [19:0] P_C6 = 5972;
    
    // Original lower frequencies for the correct sound
    localparam [19:0] P_C5_LOW = 47778;
    localparam [19:0] P_E5_LOW = 37921;
    localparam [19:0] P_G5_LOW = 31887;
    
    localparam [19:0] P_SILENCE = 20'hFFFFF; // Max value, PWM disabled
    
    // Duration: 150ms per note (50MHz * 0.15 = 7,500,000 cycles)
    localparam [23:0] NOTE_DURATION = 7_500_000;
    localparam [23:0] SHORT_DURATION = 3_750_000; // 75ms

    typedef enum logic [2:0] {
        IDLE,
        SEQ_CORRECT,
        SEQ_WRONG,
        SEQ_TIMEOUT,
        SEQ_GAMEOVER,
        SEQ_BTN_PRESS
    } sound_state_t;
    
    sound_state_t state;
    logic [2:0] note_idx;
    logic [23:0] duration_counter;
    logic [19:0] current_period;
    
    // Tone Generator
    logic [19:0] tone_counter;
    logic tone_out;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tone_counter <= 0;
            tone_out <= 0;
        end else begin
            if (current_period == P_SILENCE || current_period == 0) begin
                tone_out <= 0;
                tone_counter <= 0;
            end else begin
                if (tone_counter >= current_period - 1) begin
                    tone_counter <= 0;
                    tone_out <= ~tone_out;
                end else begin
                    tone_counter <= tone_counter + 1;
                end
            end
        end
    end
    
    assign buzzer_pwm = tone_out;
    
    // Sequence FSM
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            note_idx <= 0;
            duration_counter <= 0;
            current_period <= P_SILENCE;
        end else begin
            case (state)
                IDLE: begin
                    current_period <= P_SILENCE;
                    note_idx <= 0;
                    duration_counter <= 0;
                    
                    if (sound_correct) state <= SEQ_CORRECT;
                    else if (sound_wrong) state <= SEQ_WRONG;
                    else if (sound_timeout) state <= SEQ_TIMEOUT;
                    else if (sound_gameover) state <= SEQ_GAMEOVER;
                    else if (sound_btn_press) state <= SEQ_BTN_PRESS;
                end
                
                SEQ_CORRECT: begin // C5 -> E5 -> G5
                    if (duration_counter >= NOTE_DURATION) begin
                        duration_counter <= 0;
                        if (note_idx == 2) state <= IDLE;
                        else note_idx <= note_idx + 1;
                    end else begin
                        duration_counter <= duration_counter + 1;
                    end
                    
                    case (note_idx)
                        0: current_period <= P_C5_LOW;
                        1: current_period <= P_E5_LOW;
                        2: current_period <= P_G5_LOW;
                        default: current_period <= P_SILENCE;
                    endcase
                end
                
                SEQ_WRONG: begin // G4 -> D4
                    if (duration_counter >= NOTE_DURATION) begin
                        duration_counter <= 0;
                        if (note_idx == 1) state <= IDLE;
                        else note_idx <= note_idx + 1;
                    end else begin
                        duration_counter <= duration_counter + 1;
                    end
                    
                    case (note_idx)
                        0: current_period <= P_G4;
                        1: current_period <= P_D4;
                        default: current_period <= P_SILENCE;
                    endcase
                end
                
                SEQ_TIMEOUT: begin // A4 x3 (short)
                    if (duration_counter >= SHORT_DURATION) begin
                        duration_counter <= 0;
                        if (note_idx == 5) state <= IDLE; // 6 states total (note, silence, note, silence, note, silence)
                        else note_idx <= note_idx + 1;
                    end else begin
                        duration_counter <= duration_counter + 1;
                    end
                    
                    case (note_idx)
                        0, 2, 4: current_period <= P_A4;
                        1, 3, 5: current_period <= P_SILENCE;
                        default: current_period <= P_SILENCE;
                    endcase
                end
                
                SEQ_GAMEOVER: begin // Fanfare: C4-E4-G4-C5-E5-G5-C6
                    if (duration_counter >= SHORT_DURATION) begin
                        duration_counter <= 0;
                        if (note_idx == 6) state <= IDLE;
                        else note_idx <= note_idx + 1;
                    end else begin
                        duration_counter <= duration_counter + 1;
                    end
                    
                    case (note_idx)
                        0: current_period <= P_C4;
                        1: current_period <= P_E4;
                        2: current_period <= P_G4;
                        3: current_period <= P_C5;
                        4: current_period <= P_E5;
                        5: current_period <= P_G5;
                        6: current_period <= P_C6;
                        default: current_period <= P_SILENCE;
                    endcase
                end
                
                SEQ_BTN_PRESS: begin // Short beep on C6
                    if (duration_counter >= SHORT_DURATION) begin
                        duration_counter <= 0;
                        state <= IDLE;
                    end else begin
                        duration_counter <= duration_counter + 1;
                    end
                    current_period <= P_C6;
                end
            endcase
        end
    end

endmodule
