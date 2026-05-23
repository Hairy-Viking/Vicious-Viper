#!/usr/bin/env python3
"""Pack viper.bin into a 48K ZX Spectrum .sna snapshot."""
import struct

ORG   = 0x6000
START = 0x6000

with open('viper.bin', 'rb') as f:
    code = f.read()

# 49152-byte RAM image ($4000-$FFFF)
ram = bytearray(49152)

# Copy binary to its load address
ram[ORG - 0x4000 : ORG - 0x4000 + len(code)] = code

# Push start address onto stack so the emulator can RETN into it
SP = 0xFFFE
ram[SP - 0x4000]     = START & 0xFF
ram[SP - 0x4000 + 1] = START >> 8

# 27-byte SNA header (registers; everything not listed defaults to 0)
hdr = bytearray(27)
struct.pack_into('<H', hdr, 23, SP)   # SP
hdr[25] = 1                           # IM 1
hdr[26] = 0                           # border black

with open('viper.sna', 'wb') as f:
    f.write(hdr)
    f.write(ram)

print(f'viper.sna written ({27 + len(ram)} bytes)')
