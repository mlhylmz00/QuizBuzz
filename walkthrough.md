# QuizBuzz Pro+ Implementation Walkthrough

The QuizBuzz Pro+ project has been completely implemented in SystemVerilog and adapted for the DE1-SoC board (Intel Cyclone V). 

## Changes Made

Here is a summary of the modules implemented and their functions:

- **`quizbuzz_pro_plus.qpf` & `quizbuzz_pro_plus.qsf`**: Quartus Prime project files with pin assignments for 50MHz Clock, VGA DAC, 4 player KEYs, 3 host switches (correct/wrong/start), reset switch, GPIO Buzzer PWM, and UART RX.
- **`btn_interface.sv`**: Handles the 4 KEY buttons (active-low) with a 2-FF synchronizer and a 20ms debouncer. Includes strict priority encoder logic to declare a `winner_id` deterministically, and applies the `lockout_mask` to prevent players who guessed incorrectly from buzzing again.
- **`game_fsm.sv`**: The core logic center. Implements an 8-state state machine managing the flow (`IDLE` -> `LOAD_Q` -> `SHOW_Q` -> `BUZZ_WAIT` -> `ANSWER` -> `SCORE_UPDATE` -> `NEXT`). Features the 10-second timer, time-based bonus points, answer latching for correct state transitions, and edge-detected host controls.
- **`font_uart.sv`**: Combines the 8x8 ASCII Font ROM and the UART Receiver. Receives question data over 115200 baud UART and packs it into an 8KB BRAM instance. Provides character pixel data to the VGA controller.
- **`vga_ctrl.sv`**: Generates a 25MHz pixel clock from the 50MHz system clock and drives the DE1-SoC's ADV7123 VGA DAC at 640x480 @ 60Hz. Features a premium display with: gradient dark background, title bar with horizontal gradient, animated timer bar (green→yellow→red), 2x-scale question text, state-dependent status line, and 4 color-coded player panels (Blue/Green/Amber/Purple) with rounded corners, gradient fills, flash effects, and lockout strikethrough.
- **`sound_top.sv`**: Generates square-wave audio via PWM for a passive buzzer. Different events trigger different note sequences (Happy Arpeggio for correct, Bonk for wrong, Triple beep for timeout, Fanfare for game over).
- **`quizbuzz_top.sv`**: Top-level wrapper that instantiates all submodules with individual host switch signals and internally derived active-low reset.
- **`tb_quizbuzz.sv`**: Testbench for validating the top-level functionality in simulation.
- **`send_questions.py`**: Python script to transmit the question bank from a PC to the FPGA over UART.

## Pin Assignment Summary

| Signal | DE1-SoC Resource | Purpose |
|--------|-----------------|---------|
| `host_reset` | SW[0] | System reset (active-high, inverted internally) |
| `host_correct` | SW[1] | Moderator: Correct / True |
| `host_wrong` | SW[2] | Moderator: Wrong / False |
| `host_start` | SW[3] | Start game |
| `btn_raw[0..3]` | KEY[0..3] | Player 1–4 buzz buttons |
| `buzzer_pwm` | GPIO_0 | Passive buzzer PWM output |
| `uart_rx` | GPIO_0 | UART RX for question loading |

## How to Use

1. Open `quizbuzz_pro_plus.qpf` in **Intel Quartus Prime**.
2. Compile the design.
3. Program the `.sof` file onto your DE1-SoC board.
4. Run the python script on your PC while connected to the UART port:
   ```bash
   python send_questions.py COM3
   ```
5. Controls:
   - **SW[0] ↑** = Reset system, **↓** = Normal operation
   - **SW[3] ↑** = Start game (after questions are loaded)
   - **SW[1] ↑** = Mark answer as CORRECT (true)
   - **SW[2] ↑** = Mark answer as WRONG (false)
   - **KEY[0]–KEY[3]** = Player 1–4 buzz buttons
