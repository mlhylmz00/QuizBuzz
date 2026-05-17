import serial
import time
import sys

# Each question block is exactly 256 bytes for BRAM alignment
# The VGA controller displays 4 lines of 64 characters per question.
# Bytes 0-127 (lines 1 & 2): Question Text
# Bytes 128-255 (lines 3 & 4): Answer Text

def format_question(question_text, answer_text):
    # Ensure ASCII and truncate if necessary
    q_text = question_text[:128]
    a_text = answer_text[:128]
    
    # Pad with spaces to exact sizes
    q_padded = q_text.ljust(128, ' ')
    a_padded = a_text.ljust(128, ' ')
    
    return (q_padded + a_padded).encode('ascii', errors='ignore')

def main():
    if len(sys.argv) < 2:
        print("Usage: python send_questions.py <COM_PORT>")
        sys.exit(1)
        
    com_port = sys.argv[1]
    
    # Sample question bank
    questions = [
        ("Q: Turkiye'nin baskenti neresidir?", "A: Ankara"),
        ("Q: Pi sayisinin ilk 3 basamagi nedir?", "A: 3.14"),
        ("Q: Suyun kimyasal formulu nedir?", "A: H2O"),
        ("Q: Dunyaya en yakin yildiz hangisidir?", "A: Gunes")
    ]
    
    try:
        # Connect to DE1-SoC UART
        ser = serial.Serial(com_port, 115200, timeout=1)
        print(f"Opened {com_port} at 115200 baud.")
        
        # Send each question
        for idx, (q, a) in enumerate(questions):
            data = format_question(q, a)
            ser.write(data)
            print(f"Sent question {idx+1}/{len(questions)} ({len(data)} bytes)")
            time.sleep(0.1) # Small delay to prevent overflow
            
        # Send EOF marker (~) to signal completion to font_uart FSM
        ser.write(b'~')
        print("Sent EOF marker (~).")
        
        ser.close()
        print("Questions loaded successfully!")
        
    except Exception as e:
        print(f"Error: {e}")

if __name__ == '__main__':
    main()
