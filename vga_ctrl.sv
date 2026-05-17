`timescale 1ns / 1ps
module vga_ctrl (
    input  logic clk_50, rst_n,
    output logic [7:0] vga_r, vga_g, vga_b,
    output logic vga_hs, vga_vs, vga_clk, vga_sync_n, vga_blank_n,
    input  logic [2:0]  state_in,
    input  logic signed [15:0] p0_score, p1_score, p2_score, p3_score,
    input  logic [4:0]  time_left,
    input  logic [3:0]  lockout_mask,
    input  logic [1:0]  current_player,
    input  logic        answer_correct_flag,
    input  logic        reveal_answer,
    output logic [6:0] char_code,
    output logic [2:0] char_row,
    input  logic [7:0] font_row_data,
    output logic [7:0] vga_q_addr,
    input  logic [7:0] vga_q_data
);
    // === 25 MHz pixel clock ===
    logic clk_25;
    always_ff @(posedge clk_50 or negedge rst_n) begin
        if (!rst_n) clk_25 <= 1'b0; else clk_25 <= ~clk_25;
    end
    assign vga_clk = clk_25;

    // === VGA 640x480 timing ===
    localparam H_DISP=640, H_FP=16, H_SYNC=96, H_BP=48, H_TOT=800;
    localparam V_DISP=480, V_FP=10, V_SYNC=2, V_BP=33, V_TOT=525;
    logic [9:0] hc, vc;
    always_ff @(posedge clk_25 or negedge rst_n) begin
        if (!rst_n) begin hc<=10'd0; vc<=10'd0; end
        else if (hc == H_TOT-1) begin
            hc <= 10'd0;
            vc <= (vc == V_TOT-1) ? 10'd0 : vc + 10'd1;
        end else hc <= hc + 10'd1;
    end
    assign vga_hs = ~(hc >= H_DISP+H_FP && hc < H_DISP+H_FP+H_SYNC);
    assign vga_vs = ~(vc >= V_DISP+V_FP && vc < V_DISP+V_FP+V_SYNC);
    logic act;
    assign act = (hc < H_DISP) && (vc < V_DISP);
    assign vga_blank_n = act;
    assign vga_sync_n = 1'b0;

    // === Frame counter for flash animation ===
    logic [5:0] fcnt;
    always_ff @(posedge clk_25 or negedge rst_n) begin
        if (!rst_n) fcnt <= 6'd0;
        else if (hc==0 && vc==0) fcnt <= (fcnt==6'd59) ? 6'd0 : fcnt + 6'd1;
    end
    logic flash;
    assign flash = fcnt[3];

    logic [9:0] x, y;
    assign x = hc;
    assign y = vc;

    // ============================================================
    // ZONE: Question Text (2x scale, y=80..207, x=40..551)
    // ============================================================
    logic in_txt;
    assign in_txt = (x >= 10'd40 && x < 10'd552 && y >= 10'd80 && y < 10'd208);
    logic [2:0] txt_font_row;
    assign txt_font_row = (y - 10'd80) >> 1;  // 0..7 repeating
    logic [2:0] txt_line;
    assign txt_line = (y - 10'd80) >> 4;       // 0..7 text rows
    // Prefetch for BRAM latency
    logic [9:0] px2;
    assign px2 = x + 10'd2;
    logic [4:0] pcol;
    assign pcol = (px2 >= 10'd40) ? ((px2 - 10'd40) >> 4) : 5'd0;
    assign vga_q_addr = {txt_line, pcol};
    // Text pixel extraction
    logic [2:0] txt_subx;
    assign txt_subx = (x - 10'd40) >> 1;

    // ============================================================
    // ZONE: Title "QuizBuzz" (2x, y=12..27, x=272..399)
    // ============================================================
    logic in_title;
    assign in_title = (x >= 10'd272 && x < 10'd400 && y >= 10'd12 && y < 10'd28);
    logic [2:0] title_idx;
    assign title_idx = (x - 10'd272) >> 4;
    logic [6:0] title_char;
    always_comb begin
        case (title_idx)
            3'd0: title_char = 7'd81;  // Q
            3'd1: title_char = 7'd117; // u
            3'd2: title_char = 7'd105; // i
            3'd3: title_char = 7'd122; // z
            3'd4: title_char = 7'd66;  // B
            3'd5: title_char = 7'd117; // u
            3'd6: title_char = 7'd122; // z
            3'd7: title_char = 7'd122; // z
        endcase
    end

    // ============================================================
    // Winner Detection (for GAME OVER screen)
    // ============================================================
    logic [1:0] winner_pid;
    logic signed [15:0] max_score;
    always_comb begin
        winner_pid = 2'd0;
        max_score = p0_score;
        if (p1_score > max_score) begin winner_pid = 2'd1; max_score = p1_score; end
        if (p2_score > max_score) begin winner_pid = 2'd2; max_score = p2_score; end
        if (p3_score > max_score) begin winner_pid = 2'd3; max_score = p3_score; end
    end

    // GAME OVER text: "GAME OVER" (9 chars, x=248..391, y=90..105)
    logic in_go_text;
    assign in_go_text = (state_in == 3'd7) && (x >= 10'd248 && x < 10'd392 && y >= 10'd90 && y < 10'd106);
    logic [3:0] go_idx;
    assign go_idx = (x - 10'd248) >> 4;
    logic [6:0] go_char;
    always_comb begin
        case (go_idx)
            4'd0: go_char = 7'd71;  // G
            4'd1: go_char = 7'd65;  // A
            4'd2: go_char = 7'd77;  // M
            4'd3: go_char = 7'd69;  // E
            4'd4: go_char = 7'd32;  // (space)
            4'd5: go_char = 7'd79;  // O
            4'd6: go_char = 7'd86;  // V
            4'd7: go_char = 7'd69;  // E
            4'd8: go_char = 7'd82;  // R
            default: go_char = 7'd32;
        endcase
    end

    // Winner line: "<NAME> WINS!" (y=130..145)
    // Max 10 chars: 5 name + space + WINS!
    logic in_win_text;
    assign in_win_text = (state_in == 3'd7) && (x >= 10'd240 && x < 10'd400 && y >= 10'd130 && y < 10'd146);
    logic [3:0] win_idx;
    assign win_idx = (x - 10'd240) >> 4;
    logic [6:0] win_char;
    always_comb begin
        win_char = 7'd32;
        case (win_idx)
            // First 5 chars: winner's name
            4'd0, 4'd1, 4'd2, 4'd3, 4'd4: begin
                case (winner_pid)
                    2'd0: case (win_idx)
                        4'd0: win_char=7'd77; 4'd1: win_char=7'd101;
                        4'd2: win_char=7'd108; 4'd3: win_char=7'd105;
                        4'd4: win_char=7'd104; default: win_char=7'd32;
                    endcase
                    2'd1: case (win_idx)
                        4'd0: win_char=7'd69; 4'd1: win_char=7'd114;
                        4'd2: win_char=7'd100; 4'd3: win_char=7'd105;
                        default: win_char=7'd32;
                    endcase
                    2'd2: case (win_idx)
                        4'd0: win_char=7'd69; 4'd1: win_char=7'd102;
                        4'd2: win_char=7'd101; default: win_char=7'd32;
                    endcase
                    2'd3: case (win_idx)
                        4'd0: win_char=7'd69; 4'd1: win_char=7'd110;
                        4'd2: win_char=7'd101; 4'd3: win_char=7'd115;
                        default: win_char=7'd32;
                    endcase
                endcase
            end
            4'd5: win_char = 7'd32;  // space
            4'd6: win_char = 7'd87;  // W
            4'd7: win_char = 7'd73;  // I
            4'd8: win_char = 7'd78;  // N
            4'd9: win_char = 7'd83;  // S
            default: win_char = 7'd32;
        endcase
    end

    // ============================================================
    // Panel geometry
    // ============================================================
    localparam [9:0] PY0 = 10'd310, PY1 = 10'd460;
    localparam [7:0] PW = 8'd140;
    localparam [9:0] PX0 = 10'd20, PX1 = 10'd170, PX2 = 10'd330, PX3 = 10'd480;

    logic in_p0, in_p1, in_p2, in_p3, in_any;
    assign in_p0 = (x>=PX0 && x<PX0+PW && y>=PY0 && y<PY1);
    assign in_p1 = (x>=PX1 && x<PX1+PW && y>=PY0 && y<PY1);
    assign in_p2 = (x>=PX2 && x<PX2+PW && y>=PY0 && y<PY1);
    assign in_p3 = (x>=PX3 && x<PX3+PW && y>=PY0 && y<PY1);
    assign in_any = in_p0 | in_p1 | in_p2 | in_p3;

    logic [1:0] pid;
    logic [9:0] panel_x0;
    always_comb begin
        if (in_p0)      begin pid=2'd0; panel_x0=PX0; end
        else if (in_p1) begin pid=2'd1; panel_x0=PX1; end
        else if (in_p2) begin pid=2'd2; panel_x0=PX2; end
        else            begin pid=2'd3; panel_x0=PX3; end
    end

    logic [7:0] px_l, py_l;
    assign px_l = x - panel_x0;
    assign py_l = y - PY0;

    // Rounded corners (6px)
    logic corner;
    assign corner = (px_l<6 && py_l<6 && (px_l+py_l)<6) ||
                    (px_l>=PW-6 && py_l<6 && ((PW-8'd1-px_l)+py_l)<6) ||
                    (px_l<6 && py_l>=8'd144 && (px_l+(8'd149-py_l))<6) ||
                    (px_l>=PW-6 && py_l>=8'd144 && ((PW-8'd1-px_l)+(8'd149-py_l))<6);

    logic on_bord;
    assign on_bord = in_any && !corner && (px_l<2 || px_l>=PW-2 || py_l<2 || py_l>=8'd148);

    // ============================================================
    // ZONE: Player Name (2x, y=316..331, px_l=30..109 within panel)
    // ============================================================
    logic in_name;
    assign in_name = in_any && (y>=10'd316 && y<10'd332) && (px_l>=8'd30 && px_l<8'd110);
    logic [2:0] name_char_idx;
    assign name_char_idx = (px_l - 8'd30) >> 4;  // 0..4
    logic [6:0] name_char;
    // Player names via case statement (Quartus-friendly)
    always_comb begin
        name_char = 7'd32; // space default
        case (pid)
            2'd0: case (name_char_idx) // Melih
                3'd0: name_char=7'd77;  3'd1: name_char=7'd101;
                3'd2: name_char=7'd108; 3'd3: name_char=7'd105;
                3'd4: name_char=7'd104; default: name_char=7'd32;
            endcase
            2'd1: case (name_char_idx) // Erdi
                3'd0: name_char=7'd69;  3'd1: name_char=7'd114;
                3'd2: name_char=7'd100; 3'd3: name_char=7'd105;
                default: name_char=7'd32;
            endcase
            2'd2: case (name_char_idx) // Efe
                3'd0: name_char=7'd69;  3'd1: name_char=7'd102;
                3'd2: name_char=7'd101; default: name_char=7'd32;
            endcase
            2'd3: case (name_char_idx) // Enes
                3'd0: name_char=7'd69;  3'd1: name_char=7'd110;
                3'd2: name_char=7'd101; 3'd3: name_char=7'd115;
                default: name_char=7'd32;
            endcase
        endcase
    end

    // ============================================================
    // ZONE: Score Digits (2x, y=370..385, px_l=38..101 within panel)
    // ============================================================
    logic in_score;
    assign in_score = in_any && (y>=10'd370 && y<10'd386) && (px_l>=8'd38 && px_l<8'd102);
    logic [2:0] sc_char_idx;
    assign sc_char_idx = (px_l - 8'd38) >> 4;  // 0..3
    // BCD conversion (no division — use subtraction chain)
    logic signed [15:0] cur_score;
    logic [9:0] abs_score;
    logic is_neg;
    logic [3:0] hundreds, tens, ones;
    logic [9:0] rem1, rem2;
    logic [6:0] sc_char;
    always_comb begin
        case (pid)
            2'd0: cur_score = p0_score;
            2'd1: cur_score = p1_score;
            2'd2: cur_score = p2_score;
            default: cur_score = p3_score;
        endcase
        is_neg = cur_score[15];
        abs_score = is_neg ? (~cur_score[9:0] + 10'd1) : cur_score[9:0];
        // Hundreds
        if      (abs_score >= 10'd900) begin hundreds=4'd9; rem1=abs_score-10'd900; end
        else if (abs_score >= 10'd800) begin hundreds=4'd8; rem1=abs_score-10'd800; end
        else if (abs_score >= 10'd700) begin hundreds=4'd7; rem1=abs_score-10'd700; end
        else if (abs_score >= 10'd600) begin hundreds=4'd6; rem1=abs_score-10'd600; end
        else if (abs_score >= 10'd500) begin hundreds=4'd5; rem1=abs_score-10'd500; end
        else if (abs_score >= 10'd400) begin hundreds=4'd4; rem1=abs_score-10'd400; end
        else if (abs_score >= 10'd300) begin hundreds=4'd3; rem1=abs_score-10'd300; end
        else if (abs_score >= 10'd200) begin hundreds=4'd2; rem1=abs_score-10'd200; end
        else if (abs_score >= 10'd100) begin hundreds=4'd1; rem1=abs_score-10'd100; end
        else                           begin hundreds=4'd0; rem1=abs_score; end
        // Tens
        if      (rem1 >= 10'd90) begin tens=4'd9; rem2=rem1-10'd90; end
        else if (rem1 >= 10'd80) begin tens=4'd8; rem2=rem1-10'd80; end
        else if (rem1 >= 10'd70) begin tens=4'd7; rem2=rem1-10'd70; end
        else if (rem1 >= 10'd60) begin tens=4'd6; rem2=rem1-10'd60; end
        else if (rem1 >= 10'd50) begin tens=4'd5; rem2=rem1-10'd50; end
        else if (rem1 >= 10'd40) begin tens=4'd4; rem2=rem1-10'd40; end
        else if (rem1 >= 10'd30) begin tens=4'd3; rem2=rem1-10'd30; end
        else if (rem1 >= 10'd20) begin tens=4'd2; rem2=rem1-10'd20; end
        else if (rem1 >= 10'd10) begin tens=4'd1; rem2=rem1-10'd10; end
        else                     begin tens=4'd0; rem2=rem1; end
        ones = rem2[3:0];
        // Build ASCII char for this digit position
        case (sc_char_idx)
            3'd0: sc_char = is_neg ? 7'd45 : 7'd32;                              // sign
            3'd1: sc_char = (abs_score>=10'd100) ? (7'd48+{3'd0,hundreds}) : 7'd32; // hundreds
            3'd2: sc_char = (abs_score>=10'd10)  ? (7'd48+{3'd0,tens})     : 7'd32; // tens
            3'd3: sc_char = 7'd48 + {3'd0, ones};                                 // ones
            default: sc_char = 7'd32;
        endcase
    end

    // ============================================================
    // Font ROM multiplexer
    // ============================================================
    logic [2:0] go_subx;
    assign go_subx = (x - 10'd248) >> 1;
    logic [2:0] win_subx;
    assign win_subx = (x - 10'd240) >> 1;

    always_comb begin
        if (in_go_text)
            begin char_code = go_char;    char_row = (y - 10'd90) >> 1; end
        else if (in_win_text)
            begin char_code = win_char;   char_row = (y - 10'd130) >> 1; end
        else if (in_title)
            begin char_code = title_char; char_row = (y - 10'd12) >> 1; end
        else if (in_name)
            begin char_code = name_char;  char_row = (y - 10'd316) >> 1; end
        else if (in_score)
            begin char_code = sc_char;    char_row = (y - 10'd370) >> 1; end
        else
            begin char_code = vga_q_data[6:0]; char_row = txt_font_row; end
    end

    // Font pixel for each zone (all read from same font_row_data)
    logic title_px, name_px, score_px, txt_px;
    logic [2:0] title_subx, name_subx, score_subx;
    assign title_subx = (x - 10'd272) >> 1;
    assign name_subx  = (px_l - 8'd30) >> 1;
    assign score_subx = (px_l - 8'd38) >> 1;
    assign title_px = font_row_data[3'd7 - title_subx[2:0]];
    assign name_px  = font_row_data[3'd7 - name_subx[2:0]];
    assign score_px = font_row_data[3'd7 - score_subx[2:0]];
    assign txt_px   = font_row_data[3'd7 - txt_subx[2:0]];
    logic go_px, win_px;
    assign go_px  = font_row_data[3'd7 - go_subx[2:0]];
    assign win_px = font_row_data[3'd7 - win_subx[2:0]];

    // ============================================================
    // Panel colors
    // ============================================================
    logic [7:0] pb_r, pb_g, pb_b, ph_r, ph_g, ph_b;
    always_comb begin
        case (pid)
            2'd0: begin pb_r=8'h15;pb_g=8'h65;pb_b=8'hC0; ph_r=8'h42;ph_g=8'hA5;ph_b=8'hF5; end
            2'd1: begin pb_r=8'h2E;pb_g=8'h7D;pb_b=8'h32; ph_r=8'h66;ph_g=8'hBB;ph_b=8'h6A; end
            2'd2: begin pb_r=8'hE6;pb_g=8'h51;pb_b=8'h00; ph_r=8'hFF;ph_g=8'hA7;ph_b=8'h26; end
            default: begin pb_r=8'h6A;pb_g=8'h1B;pb_b=8'h9A; ph_r=8'hAB;ph_g=8'h47;ph_b=8'hBC; end
        endcase
    end

    logic p_win, p_lock, p_champion;
    assign p_win = (state_in==3'd3 || state_in==3'd4 || state_in==3'd5) && (pid==current_player) && in_any;
    assign p_lock = in_any && lockout_mask[pid];
    assign p_champion = (state_in==3'd7) && (pid==winner_pid) && in_any; // GAME OVER winner highlight

    // ============================================================
    // Timer bar (y=50..65, x=40..599) — no division
    // ============================================================
    logic in_tbar;
    assign in_tbar = (y>=10'd50 && y<10'd66 && x>=10'd40 && x<10'd600);
    // 560 pixels total. time_left * 19 ≈ 560/30 per second
    logic [9:0] tfill;
    assign tfill = {5'd0, time_left} * 10'd19; // max 30*19=570
    logic [7:0] tr, tg;
    always_comb begin
        if (time_left > 5'd20)      begin tr=8'h20; tg=8'hE0; end
        else if (time_left > 5'd10) begin tr=8'hE0; tg=8'hD0; end
        else                        begin tr=8'hE0; tg=8'h30; end
    end

    // ============================================================
    // Pixel generation
    // ============================================================
    logic [7:0] r, g, b;

    always_ff @(posedge clk_25) begin
        if (!act) begin
            r <= 8'd0; g <= 8'd0; b <= 8'd0;
        end else begin
            // Default: dark gradient background
            r <= 8'h08 + {4'd0, y[8:5]};
            g <= 8'h08 + {4'd0, y[8:5]};
            b <= 8'h14 + {4'd0, y[8:4]};

            // --- Title bar (y=10..41) ---
            if (y >= 10'd10 && y < 10'd42) begin
                r <= 8'h10 + {4'd0, x[7:4]};
                g <= 8'h20 + {4'd0, x[7:3]};
                b <= 8'h80 + {4'd0, x[7:3]};
                if (y >= 10'd40) begin r<=8'h40; g<=8'hC0; b<=8'hFF; end
            end

            // --- Title text ---
            if (in_title && title_px) begin r<=8'hFF; g<=8'hFF; b<=8'hFF; end

            // --- Timer bar ---
            if (in_tbar) begin
                if ((x - 10'd40) < tfill) begin r<=tr; g<=tg; b<=8'h10; end
                else begin r<=8'h1A; g<=8'h1A; b<=8'h1A; end
                if (y==10'd50 || y==10'd65) begin r<=8'h40; g<=8'h40; b<=8'h50; end
            end

            // --- Question text / GAME OVER overlay ---
            if (state_in == 3'd7) begin
                // GAME OVER: show "GAME OVER" and winner name
                if (in_go_text && go_px) begin
                    if (flash) begin r<=8'hFF; g<=8'hD7; b<=8'h00; end // gold flash
                    else       begin r<=8'hFF; g<=8'hAA; b<=8'h00; end
                end
                if (in_win_text && win_px) begin
                    r<=8'hFF; g<=8'hFF; b<=8'hFF;
                end
            end else begin
                // Normal: show question, gate answer with reveal
                if (in_txt && txt_px) begin
                    if (y < 10'd144 || reveal_answer)
                        begin r<=8'hFF; g<=8'hFF; b<=8'hFF; end
                end
            end
            if ((y==10'd78 || y==10'd209) && x>=10'd38 && x<=10'd553) begin
                r<=8'h30; g<=8'h50; b<=8'h80;
            end

            // --- Status line (y=270..289) ---
            if (y >= 10'd270 && y < 10'd290) begin
                case (state_in)
                    3'd0: begin r<=8'h40; g<=8'h40; b<=8'h60; end
                    3'd2: begin r<=8'h10; g<=8'h30; b<=8'h10; end
                    3'd3: if (flash) begin r<=8'hFF;g<=8'hD7;b<=8'h00; end
                          else      begin r<=8'h80;g<=8'h6B;b<=8'h00; end
                    3'd4, 3'd5: if (answer_correct_flag) begin r<=8'h00;g<=8'hA0;b<=8'h00; end
                                else begin r<=8'hA0; g<=8'h00; b<=8'h00; end
                    3'd7: if (flash) begin r<=8'hFF;g<=8'hD7;b<=8'h00; end
                          else      begin r<=8'hCC;g<=8'hAA;b<=8'h00; end
                    default: begin r<=8'h20; g<=8'h20; b<=8'h30; end
                endcase
                if (y==10'd270 || y==10'd289) begin r<=8'h50; g<=8'h50; b<=8'h70; end
            end

            // --- Player panels ---
            if (in_any && !corner) begin
                // Base panel color
                if (on_bord) begin r<=ph_r; g<=ph_g; b<=ph_b; end
                else if (p_lock) begin
                    r<=8'h1A; g<=8'h1A; b<=8'h1A;
                    if (((px_l + py_l) & 8'h07) < 8'd2) begin r<=8'h30;g<=8'h10;b<=8'h10; end
                end
                else if (p_champion && flash) begin
                    // Winner gold glow in GAME OVER
                    r<=8'hFF; g<=8'hD7; b<=8'h00;
                end
                else if (p_champion) begin
                    r<=8'hCC; g<=8'hAA; b<=8'h00;
                end
                else if (p_win && flash) begin
                    r<=ph_r+8'h30; g<=ph_g+8'h30; b<=ph_b+8'h30;
                end
                else begin r<=pb_r; g<=pb_g; b<=pb_b; end

                // Header stripe (dark bar for name area)
                if (py_l>=8'd2 && py_l<8'd26 && px_l>=8'd2 && px_l<PW-2 && !p_lock && !p_champion) begin
                    r<=pb_r>>1; g<=pb_g>>1; b<=pb_b>>1;
                end

                // Player name text (white)
                if (in_name && name_px && (!p_lock || state_in==3'd7)) begin
                    r<=8'hFF; g<=8'hFF; b<=8'hFF;
                end

                // Score text (always visible in GAME OVER)
                if (in_score && score_px && (!p_lock || state_in==3'd7)) begin
                    r<=8'hFF; g<=8'hFF; b<=8'hFF;
                end
            end
        end
    end

    assign vga_r = r;
    assign vga_g = g;
    assign vga_b = b;

endmodule
