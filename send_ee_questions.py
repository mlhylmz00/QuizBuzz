import serial
import time
import sys

# Each question block is exactly 256 bytes for BRAM alignment
# Bytes 0-127   (lines 0-3): Question Text (visible always)
# Bytes 128-255 (lines 4-7): Answer Text   (visible only when SW[5] is UP)

QUESTIONS = [
    # === EASY (1-7) ===
    ("What is the unit of electrical"
     " resistance?",
     "Answer: Ohm (Omega)"),

    ("What does LED stand for?",
     "Answer: Light Emitting Diode"),

    ("What is Ohm's Law formula?",
     "Answer: V = I x R"),

    ("How many bits are in one byte?",
     "Answer: 8 bits"),

    ("What component stores electrical"
     " energy in an electric field?",
     "Answer: Capacitor"),

    ("What is the SI unit of frequency?",
     "Answer: Hertz (Hz)"),

    ("What does DC stand for?",
     "Answer: Direct Current"),

    # === MEDIUM (8-14) ===
    ("What logic gate outputs 1 only"
     " when ALL inputs are 1?",
     "Answer: AND gate"),

    ("What is the formula for power"
     " in terms of V and I?",
     "Answer: P = V x I"),

    ("What does MOSFET stand for?",
     "Answer: Metal Oxide Semiconductor"
     " Field Effect Transistor"),

    ("What is the Nyquist sampling"
     " rate for a signal with max"
     " frequency f?",
     "Answer: 2f (twice the max freq)"),

    ("What is the gain of an"
     " inverting op-amp with Rf"
     " and Rin?",
     "Answer: Gain = -Rf / Rin"),

    ("What is the time constant of"
     " an RC circuit?",
     "Answer: Tau = R x C (seconds)"),

    ("In a BJT transistor, what is"
     " the current gain beta?",
     "Answer: Beta = Ic / Ib"),

    # === HARD (15-20) ===
    ("What is the cutoff frequency"
     " of a first-order RC low-pass"
     " filter?",
     "Answer: fc = 1 / (2 x pi x RC)"),

    ("What is the resonant frequency"
     " of an LC circuit?",
     "Answer: f = 1/(2*pi*sqrt(L*C))"),

    ("What theorem states any linear"
     " circuit can be replaced by Vth"
     " and Rth in series?",
     "Answer: Thevenin's Theorem"),

    ("In digital design, what is the"
     " minimum number of NAND gates"
     " to make an XOR?",
     "Answer: 4 NAND gates"),

    ("What is the Shannon channel"
     " capacity formula?",
     "Answer: C = B*log2(1 + S/N)"
     " bits/sec"),

    ("What is the characteristic"
     " impedance of free space"
     " in ohms?",
     "Answer: 377 ohms (120*pi)"),
]


def format_question(question_text, answer_text):
    """Pack Q+A into exactly 256 bytes (128 for Q, 128 for A)."""
    q = question_text[:128].ljust(128, ' ')
    a = answer_text[:128].ljust(128, ' ')
    return (q + a).encode('ascii', errors='replace')


def main():
    if len(sys.argv) < 2:
        print("Usage: python send_ee_questions.py <COM_PORT>")
        print("Example: python send_ee_questions.py COM3")
        sys.exit(1)

    com_port = sys.argv[1]

    try:
        ser = serial.Serial(com_port, 115200, timeout=1)
        print(f"Opened {com_port} at 115200 baud.")
        print(f"Sending {len(QUESTIONS)} EE questions...\n")

        for idx, (q, a) in enumerate(QUESTIONS):
            data = format_question(q, a)
            ser.write(data)
            difficulty = "EASY" if idx < 7 else ("MEDIUM" if idx < 14 else "HARD")
            print(f"  [{difficulty}] Q{idx+1}: {q[:50]}...")
            time.sleep(0.1)

        # EOF marker
        ser.write(b'~')
        print(f"\nSent EOF marker. {len(QUESTIONS)} questions loaded!")
        ser.close()
        print("Done! Start the game with SW[3].")

    except Exception as e:
        print(f"Error: {e}")


if __name__ == '__main__':
    main()
