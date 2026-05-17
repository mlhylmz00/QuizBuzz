`timescale 1ns / 1ps
module game_fsm (
    input  logic clk, rst_n,
    input  logic [1:0] winner_id,
    input  logic       buzz_valid,
    output logic [3:0] lockout_mask,
    output logic       quiz_active,
    input  logic host_start, host_end_game, host_correct, host_wrong,
    input  logic questions_ready,
    output logic load_next_q,
    input  logic q_loaded, no_more_q,
    output logic [2:0]  state_out,
    output logic signed [15:0] p0_score, p1_score, p2_score, p3_score,
    output logic [4:0]  time_left,
    output logic [1:0]  current_player_out,
    output logic        answer_correct_flag,
    output logic        sound_correct, sound_wrong, sound_timeout, sound_gameover
);
    typedef enum logic [2:0] {
        IDLE=3'd0, LOAD_Q=3'd1, SHOW_Q=3'd2, BUZZ_WAIT=3'd3,
        ANSWER=3'd4, SCORE_UPDATE=3'd5, NEXT=3'd6, GAME_OVER=3'd7
    } state_t;
    state_t state, next_state;

    logic signed [15:0] scores [3:0];
    assign p0_score=scores[0]; assign p1_score=scores[1];
    assign p2_score=scores[2]; assign p3_score=scores[3];

    // 30-second timer
    logic [25:0] timer_1hz;
    logic [4:0]  countdown;
    logic timer_en, timer_reset;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)           begin timer_1hz<=0; countdown<=5'd30; end
        else if (timer_reset) begin timer_1hz<=0; countdown<=5'd30; end
        else if (timer_en) begin
            if (timer_1hz>=26'd49_999_999) begin
                timer_1hz<=0;
                if (countdown>0) countdown<=countdown-5'd1;
            end else timer_1hz<=timer_1hz+26'd1;
        end
    end
    assign time_left=countdown;

    logic [1:0] current_player;
    assign current_player_out=current_player;
    logic answer_is_correct;
    assign answer_correct_flag=answer_is_correct;
    logic [3:0] lockouts;
    assign lockout_mask=lockouts;
    logic answer_ready;
    logic score_done; // prevents score from updating every cycle

    // Edge detector for start switch only
    logic hs_d;
    logic he_d;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            hs_d<=1'b0;
            he_d<=1'b0;
        end else begin
            hs_d<=host_start;
            he_d<=host_end_game;
        end
    end
    logic hs_pulse;
    logic he_pulse;
    assign hs_pulse=host_start & ~hs_d;
    assign he_pulse=host_end_game & ~he_d;

    assign state_out=state;

    // Sequential logic
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state<=IDLE;
            for (int i=0;i<4;i++) scores[i]<=16'sd0;
            current_player<=2'd0; lockouts<=4'b0;
            answer_is_correct<=1'b0; answer_ready<=1'b0; score_done<=1'b0;
        end else begin
            state<=next_state;
            case (state)
                IDLE: begin
                    for (int i=0;i<4;i++) scores[i]<=16'sd0;
                    lockouts<=4'b0; answer_is_correct<=1'b0; score_done<=1'b0;
                end
                LOAD_Q: begin
                    lockouts<=4'b0; answer_is_correct<=1'b0;
                    answer_ready<=1'b0; score_done<=1'b0;
                end
                SHOW_Q: begin
                    answer_ready<=1'b0; score_done<=1'b0;
                    if (buzz_valid && !lockouts[winner_id])
                        current_player<=winner_id;
                end
                BUZZ_WAIT: begin
                    // Gate: both switches must be DOWN first
                    if (!host_correct && !host_wrong)
                        answer_ready<=1'b1;
                    // Then accept level
                    if (answer_ready && host_correct)
                        answer_is_correct<=1'b1;
                    else if (answer_ready && host_wrong)
                        answer_is_correct<=1'b0;
                end
                SCORE_UPDATE: begin
                    // Update score ONCE only
                    if (!score_done) begin
                        score_done<=1'b1;
                        if (answer_is_correct) begin
                            if (countdown>=5'd20)
                                scores[current_player]<=scores[current_player]+16'sd100;
                            else if (countdown>=5'd10)
                                scores[current_player]<=scores[current_player]+16'sd75;
                            else
                                scores[current_player]<=scores[current_player]+16'sd50;
                        end else begin
                            scores[current_player]<=scores[current_player]-16'sd25;
                            lockouts[current_player]<=1'b1;
                        end
                    end
                end
                default: ;
            endcase
        end
    end

    // Combinational next-state
    always_comb begin
        next_state=state; quiz_active=1'b0; load_next_q=1'b0;
        timer_en=1'b0; timer_reset=1'b0;
        sound_correct=1'b0; sound_wrong=1'b0; sound_timeout=1'b0; sound_gameover=1'b0;
        
        // Priority Game Over trigger
        if (he_pulse && state != GAME_OVER && state != IDLE) begin
            sound_gameover=1'b1;
            next_state=GAME_OVER;
        end else case (state)
            IDLE: begin
                if (hs_pulse && questions_ready) next_state=LOAD_Q;
            end
            LOAD_Q: begin
                load_next_q=1'b1; timer_reset=1'b1;
                if (q_loaded) next_state=SHOW_Q;
                else if (no_more_q) begin sound_gameover=1'b1; next_state=GAME_OVER; end
            end
            SHOW_Q: begin
                quiz_active=1'b1; timer_en=1'b1;
                if (buzz_valid && !lockout_mask[winner_id]) next_state=BUZZ_WAIT;
                else if (countdown==5'd0) begin sound_timeout=1'b1; next_state=NEXT; end
                else if (lockout_mask==4'b1111) next_state=NEXT;
            end
            BUZZ_WAIT: begin
                timer_en=1'b1;
                if (answer_ready && host_correct) next_state=ANSWER;
                else if (answer_ready && host_wrong) next_state=ANSWER;
            end
            ANSWER: begin
                if (answer_is_correct) sound_correct=1'b1;
                else sound_wrong=1'b1;
                next_state=SCORE_UPDATE;
            end
            SCORE_UPDATE: begin
                if (hs_pulse) begin
                    if (answer_is_correct) next_state=NEXT;
                    else next_state=SHOW_Q;
                end
            end
            NEXT: begin
                if (no_more_q) begin sound_gameover=1'b1; next_state=GAME_OVER; end
                else next_state=LOAD_Q;
            end
            GAME_OVER: begin
                if (hs_pulse) next_state=IDLE;
            end
            default: next_state=IDLE;
        endcase
    end
endmodule
