# QuizBuzz Pro+ Implementation Plan

This document outlines the architecture and plan to implement the QuizBuzz Pro+ project entirely on the DE1-SoC board (Intel Cyclone V) instead of the originally targeted AMD Kria KV260, fulfilling all requirements outlined in the `quizbuzz_pro_plus.pdf`. 

## User Review Required

> [!IMPORTANT]
> The target board has been changed from **AMD Kria KV260 (Xilinx/Vivado)** to **DE1-SoC (Intel/Quartus)**. This requires changing the toolchain, clocking mechanism (from MMCM to Altera PLL), and board constraints (from `.xdc` to `.qsf`).

## Open Questions

> [!WARNING]
> Please provide feedback on the following questions before we proceed:
> 1. **Buttons**: The DE1-SoC has 4 built-in pushbuttons (`KEY[0]` to `KEY[3]`). Would you like to use these for the players, or will you connect external 30mm arcade buttons to the GPIO headers as suggested in the PDF?
> 2. **Audio/Buzzer**: The DE1-SoC has a dedicated Audio CODEC, but the PDF mentions a "pasif buzzer" driven by PWM. Should I implement a simple PWM output to a GPIO pin for an external passive buzzer, or try to interface with the onboard Audio CODEC (which is significantly more complex)?
> 3. **HDL Language**: The PDF specifies `SystemVerilog`. I see some existing VHDL UART files in the folder. Do you want me to write everything in SystemVerilog (as requested by the PDF) or reuse the VHDL files and write the rest in VHDL?
> 4. **Quartus Project**: Do you want me to create the Quartus project configuration files (`.qpf`, `.qsf`) including pin assignments, or just provide the source code (`.sv` files)?

## Proposed Changes

We will implement the system using 5 main SystemVerilog modules as defined in the PDF, adapting them for the DE1-SoC architecture.

### 1. btn_interface (Button Interface)
- Implement `debounce.sv`, `synchronizer.sv`, `priority_encoder.sv`, and `lockout_reg.sv`.
- Adapt for DE1-SoC's 50MHz clock. If using onboard `KEY`s, account for active-low logic.

#### [NEW] btn_interface.sv

### 2. game_fsm (Game Logic & Scoring)
- Implement the 8-state FSM (`IDLE`, `LOAD_Q`, `SHOW_Q`, `BUZZ_WAIT`, `ANSWER`, `SCORE_UPDATE`, `NEXT`, `GAME_OVER`).
- Implement the `countdown_timer.sv` (10s) and `score_calc.sv` with the specified time bonus logic.

#### [NEW] game_fsm.sv

### 3. vga_ctrl (VGA Controller)
- Adapt the VGA timing for DE1-SoC's ADV7123 VGA DAC (which uses 8-bit RGB channels).
- 640x480 @ 60Hz requires a 25.175 MHz pixel clock. We will infer a clock divider or instantiate an Altera PLL from the DE1-SoC's 50MHz `CLOCK_50`.
- Implement sprite engine for the score boxes, countdown timer, and text rendering.

#### [NEW] vga_ctrl.sv

### 4. font_uart (Font ROM & Question Loader)
- Implement the 8x8 ASCII Font ROM.
- Implement UART RX (115200 baud, 8N1) adapted for DE1-SoC's 50MHz clock.
- Implement Altera-compatible BRAM inference for the question bank.

#### [NEW] font_uart.sv

### 5. sound_top & Top-Level Integration
- Implement `pwm_audio.sv` for generating the specified note sequences (correct, wrong, timeout, game over).
- Create `quizbuzz_top.sv` to connect all modules.
- Create `tb_quizbuzz.sv` for simulation.
- Create `send_questions.py` for uploading the questions via PC.

#### [NEW] sound_top.sv
#### [NEW] quizbuzz_top.sv
#### [NEW] tb_quizbuzz.sv
#### [NEW] send_questions.py
#### [NEW] de1_soc.qsf (Pin constraints for DE1-SoC)

## Verification Plan

### Automated Tests
- We will write a top-level testbench (`tb_quizbuzz.sv`) to simulate the full game flow (IDLE -> SHOW_Q -> BUZZ -> SCORE -> NEXT).
- Verify VGA timing and logic using ModelSim/Questa waveform viewer.

### Manual Verification
- Compile the project in Quartus Prime.
- Load the `.sof` file onto the DE1-SoC board.
- Run the `send_questions.py` script to load the question bank via UART.
- Play the game using the buttons and observe the VGA monitor and audio output.
