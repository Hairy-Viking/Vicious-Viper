#!/usr/bin/env python3
"""Build viper.tap: BASIC loader 'Viper' + game machine code.

Tape layout:
  Block 1 – BASIC header  (type 0, name "Viper", autostart line 10)
  Block 2 – BASIC data
  Block 3 – CODE header   (type 3, name "viper", load address 0x8000)
  Block 4 – CODE data

BASIC loader:
  10 BORDER 0: PAPER 0: INK 7: BRIGHT 1: CLS
  20 PRINT AT 11,2; FLASH 1;"VICIOUS VIPER IS LOADING..."
  30 LOAD "" CODE
  40 RANDOMIZE USR 32768
"""

ORG = 0x6000

# ── TAP block helpers ─────────────────────────────────────────────────────────

def xor_all(data):
    c = 0
    for b in data:
        c ^= b
    return c

def tap_block(flag, payload):
    """Wrap payload in a TAP block: length(2LE) + flag + payload + checksum."""
    body = bytes([flag]) + bytes(payload)
    body += bytes([xor_all(body)])
    return len(body).to_bytes(2, 'little') + body

def header_block(btype, name, data_len, param1, param2):
    name_b = name.encode('ascii')[:10].ljust(10)
    hdr = (bytes([btype]) + name_b +
           data_len.to_bytes(2, 'little') +
           param1.to_bytes(2, 'little') +
           param2.to_bytes(2, 'little'))
    return tap_block(0x00, hdr)

def data_block(data):
    return tap_block(0xFF, data)

# ── ZX Spectrum BASIC helpers ─────────────────────────────────────────────────

def num(n):
    """Number literal: ASCII digits + 0x0E + 5-byte integer float."""
    digits = str(n).encode('ascii')
    # Small integer format: 0x00, 0x00, lo, hi, 0x00
    return digits + bytes([0x0E, 0x00, 0x00, n & 0xFF, (n >> 8) & 0xFF, 0x00])

def basic_line(lineno, *parts):
    body = b''.join(p if isinstance(p, bytes) else bytes(p) for p in parts)
    body += b'\r'  # line terminator
    return lineno.to_bytes(2, 'big') + len(body).to_bytes(2, 'little') + body

# ── ZX Spectrum BASIC token constants ─────────────────────────────────────────
AT        = b'\xac'
CODE      = b'\xaf'
INK       = b'\xd9'
PAPER     = b'\xda'
FLASH     = b'\xdb'
BRIGHT    = b'\xdc'
BORDER    = b'\xe7'
LOAD      = b'\xef'
POKE      = b'\xf4'
PRINT     = b'\xf5'
RANDOMIZE = b'\xf9'
CLS       = b'\xfb'
USR       = b'\xc0'

# ── Build BASIC program ───────────────────────────────────────────────────────
# "VICIOUS VIPER IS LOADING..." = 27 chars; centred on 32 cols → col 2.

MSG = b'VICIOUS VIPER IS LOADING...'

line10 = basic_line(10,
    BORDER, num(0), b':',
    PAPER,  num(0), b':',
    INK,    num(7), b':',
    BRIGHT, num(1), b':',
    CLS,
)

line20 = basic_line(20,
    PRINT,
    AT, num(11), b',', num(2), b';',
    FLASH, num(1), b';',
    b'"', MSG, b'"',
)

line25 = basic_line(25,
    POKE, num(23693), b',', num(0),   # ATTR_P = black on black, hides ROM load message
)

line30 = basic_line(30,
    LOAD, b'""', CODE,
)

line40 = basic_line(40,
    RANDOMIZE, USR, num(ORG),
)

prog = line10 + line20 + line25 + line30 + line40

# ── Load game binary ──────────────────────────────────────────────────────────
with open('viper.bin', 'rb') as f:
    code = f.read()

# ── Assemble TAP ──────────────────────────────────────────────────────────────
tap = b''
tap += header_block(0, 'Viper', len(prog), 10, len(prog))  # BASIC, autostart 10
tap += data_block(prog)
tap += header_block(3, 'viper', len(code), ORG, 0x8000)    # CODE at 0x8000
tap += data_block(code)

with open('viper.tap', 'wb') as f:
    f.write(tap)

print(f'viper.tap written ({len(tap)} bytes, BASIC={len(prog)}b, CODE={len(code)}b)')
