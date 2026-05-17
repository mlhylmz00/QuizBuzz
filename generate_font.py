import re

with open('font8x8.h', 'r') as f:
    content = f.read()

# Extract blocks of bytes like { 0x00, 0x00, ... }
matches = re.findall(r'\{([0x0-9A-Fa-f, \n]+)\}', content)

out = '    initial begin\n'
out += '        for (int i=0; i<128; i++) begin\n'
out += '            for (int j=0; j<8; j++) font_rom[i][j] = 8\'h00;\n'
out += '        end\n'

for char_idx, match in enumerate(matches):
    if char_idx > 127: break
    bytes_str = match.replace('\n', '').split(',')
    for row_idx in range(8):
        if row_idx < len(bytes_str) and bytes_str[row_idx].strip():
            val = bytes_str[row_idx].strip()
            out += f'        font_rom[{char_idx}][{row_idx}] = 8\'h{int(val, 16):02X};\n'

out += '    end\n'

with open('font_init.sv', 'w') as f:
    f.write(out)
