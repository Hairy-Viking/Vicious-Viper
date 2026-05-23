#!/usr/bin/env python3
"""
generate_tiles.py
Converts MSX custom character data (from vicious_viper.txt BASIC DATA statements)
into SGDK-compatible C tile arrays and a 16-colour VDP palette.

Output: ../res/viper_tiles.h

Genesis tile format: 8x8 pixels, 4bpp.
Each row = 1 u32, pixels packed left-to-right in nibbles (MSN = leftmost pixel).
Each tile = 8 u32s = 32 bytes.

Palette format: VDP colour word = 0000 BBB0 GGG0 RRR0 (each component 0-7).
"""

# ---------------------------------------------------------------------------
# MSX custom character pattern data
# Source: BASIC DATA lines 130 (chars a-h), 138 (chars i-n), 144 (chars o-s)
# Index 0 = 'a'(97) ... index 18 = 's'(115)
# ---------------------------------------------------------------------------
PATTERNS = [
    # [0] 'a'(97)  snake head dir1 (up)
    [0x22, 0x63, 0xF7, 0xB7, 0xFF, 0x7E, 0x3C, 0x3C],
    # [1] 'b'(98)  snake head dir2 (left)
    [0x38, 0x6C, 0xFF, 0x3F, 0x0F, 0x3F, 0xFC, 0x38],
    # [2] 'c'(99)  snake head dir3 (down)
    [0x3C, 0x3C, 0x7E, 0xFF, 0xED, 0xEF, 0xC6, 0x44],
    # [3] 'd'(100) snake head dir4 (right)
    [0x1C, 0x36, 0xFF, 0xFC, 0xF0, 0xFC, 0x3F, 0x1C],
    # [4] 'e'(101) body segment
    [0x3C, 0x7E, 0xFF, 0xFF, 0xFF, 0xFF, 0x7E, 0x3C],
    # [5] 'f'(102) food 10 pts
    [0x08, 0x10, 0x54, 0xFE, 0xFE, 0xFE, 0xFE, 0x7C],
    # [6] 'g'(103) food 20 pts
    [0x06, 0x08, 0x10, 0x10, 0x38, 0x7C, 0x7C, 0x38],
    # [7] 'h'(104) food 30 pts
    [0x00, 0x28, 0xFE, 0xAA, 0xFE, 0x54, 0x38, 0x10],
    # [8] 'i'(105) food 40 pts
    [0x08, 0x1C, 0x2A, 0x7F, 0x77, 0x3E, 0x36, 0x63],
    # [9] 'j'(106) fence/wall
    [0xFF, 0xD5, 0xAB, 0xD5, 0xAB, 0xD5, 0xAB, 0xFF],
    # [10] 'k'(107) eat flash 1
    [0x00, 0x00, 0x00, 0x18, 0x18, 0x00, 0x00, 0x00],
    # [11] 'l'(108) eat flash 2
    [0x00, 0x00, 0x18, 0x24, 0x24, 0x18, 0x00, 0x00],
    # [12] 'm'(109) eat flash 3  (also used for GAME OVER box border)
    [0x00, 0x18, 0x3C, 0x66, 0x66, 0x3C, 0x18, 0x00],
    # [13] 'n'(110) eat flash 4
    [0x3C, 0x7E, 0xE7, 0xC3, 0xC3, 0xE7, 0x7E, 0x3C],
    # [14] 'o'(111) 2×2 logo top-left
    [0x00, 0x01, 0x06, 0x1D, 0x2A, 0x2A, 0x2A, 0x1F],
    # [15] 'p'(112) 2×2 logo top-right
    [0x1B, 0x8F, 0x65, 0x11, 0xC9, 0xA9, 0xB1, 0xF3],
    # [16] 'q'(113) 2×2 logo bot-left
    [0x4C, 0xF7, 0xF0, 0x18, 0x07, 0x02, 0x3E, 0xFE],
    # [17] 'r'(114) 2×2 logo bot-right
    [0x7F, 0x9F, 0x31, 0x41, 0x81, 0x81, 0xF9, 0xFD],
    # [18] 's'(115) score bar / title decoration
    [0x3C, 0x42, 0x9D, 0xA1, 0xA1, 0x9D, 0x42, 0x3C],
]

# ---------------------------------------------------------------------------
# MSX custom character color data
# Source: BASIC DATA lines 170 (a-h), 178 (i-p), 186 (q-s)
# MSX color byte: high nibble = fg index, low nibble = bg index
# ---------------------------------------------------------------------------
COLORS = [
    # 'a'-'d': snake heads — C1 = fg 12 (dark green), bg 1 (black)
    [0xC1]*8,
    [0xC1]*8,
    [0xC1]*8,
    [0xC1]*8,
    # 'e': body — D1=magenta, 41=dark blue, 71=cyan
    [0xD1, 0xD1, 0x41, 0x71, 0x71, 0x41, 0xD1, 0xD1],
    # 'f': food 10 — A1 = fg 10 (dark yellow)
    [0xA1]*8,
    # 'g': food 20 — F1=white top, D1=magenta bottom
    [0xF1, 0xF1, 0xF1, 0xF1, 0xD1, 0xD1, 0xD1, 0xD1],
    # 'h': food 30 — D1=magenta
    [0xD1]*8,
    # 'i': food 40 — D1=magenta, 21=med green, 41=dark blue
    [0xD1, 0xD1, 0x21, 0x21, 0x21, 0x21, 0x41, 0x41],
    # 'j': wall — 31=lt green, D1=magenta, 81=med red, 51=lt blue
    [0x31, 0x31, 0xD1, 0xD1, 0x81, 0x81, 0x51, 0x51],
    # 'k': flash 1 — F1=white, 21=med green middle
    [0xF1, 0xF1, 0xF1, 0x21, 0x21, 0xF1, 0xF1, 0xF1],
    # 'l': flash 2 — all white
    [0xF1]*8,
    # 'm': flash 3 — F1=white, 41=dark blue bands
    [0xF1, 0x41, 0x41, 0xF1, 0xF1, 0x41, 0x41, 0xF1],
    # 'n': flash 4 — D1=magenta, 81=med red centre
    [0xD1, 0xD1, 0x81, 0x81, 0x81, 0x81, 0xD1, 0xD1],
    # 'o','p','q','r': logo — 21 = medium green
    [0x21]*8,
    [0x21]*8,
    [0x21]*8,
    [0x21]*8,
    # 's': score deco — 91 = fg 9 (light red)
    [0x91]*8,
]

# ---------------------------------------------------------------------------
# MSX ROM font patterns for ASCII chars used in the game
# Color for all: 0xF1 = fg 15 (white), bg 1 (black)
# ---------------------------------------------------------------------------
FONT_COLOR = 0xF1

FONT = {
    32:  [0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00],  # space
    45:  [0x00,0x00,0x00,0x7E,0x00,0x00,0x00,0x00],  # -
    48:  [0x3C,0x66,0x6E,0x76,0x66,0x66,0x3C,0x00],  # 0
    49:  [0x18,0x38,0x18,0x18,0x18,0x18,0x7E,0x00],  # 1
    50:  [0x3C,0x66,0x06,0x0C,0x18,0x30,0x7E,0x00],  # 2
    51:  [0x3C,0x66,0x06,0x1C,0x06,0x66,0x3C,0x00],  # 3
    52:  [0x0C,0x1C,0x3C,0x6C,0x7E,0x0C,0x0C,0x00],  # 4
    53:  [0x7E,0x60,0x7C,0x06,0x06,0x66,0x3C,0x00],  # 5
    54:  [0x1C,0x30,0x60,0x7C,0x66,0x66,0x3C,0x00],  # 6
    55:  [0x7E,0x06,0x0C,0x18,0x18,0x18,0x18,0x00],  # 7
    56:  [0x3C,0x66,0x66,0x3C,0x66,0x66,0x3C,0x00],  # 8
    57:  [0x3C,0x66,0x66,0x3E,0x06,0x0C,0x38,0x00],  # 9
    58:  [0x00,0x18,0x18,0x00,0x18,0x18,0x00,0x00],  # :
    65:  [0x18,0x3C,0x66,0x66,0x7E,0x66,0x66,0x00],  # A
    66:  [0x7C,0x66,0x66,0x7C,0x66,0x66,0x7C,0x00],  # B
    67:  [0x3C,0x66,0x60,0x60,0x60,0x66,0x3C,0x00],  # C
    68:  [0x78,0x6C,0x66,0x66,0x66,0x6C,0x78,0x00],  # D
    69:  [0x7E,0x60,0x60,0x78,0x60,0x60,0x7E,0x00],  # E
    70:  [0x7E,0x60,0x60,0x78,0x60,0x60,0x60,0x00],  # F
    71:  [0x3C,0x66,0x60,0x6E,0x66,0x66,0x3C,0x00],  # G
    72:  [0x66,0x66,0x66,0x7E,0x66,0x66,0x66,0x00],  # H
    73:  [0x3C,0x18,0x18,0x18,0x18,0x18,0x3C,0x00],  # I
    74:  [0x1E,0x0C,0x0C,0x0C,0x0C,0x6C,0x38,0x00],  # J
    75:  [0x66,0x6C,0x78,0x70,0x78,0x6C,0x66,0x00],  # K
    76:  [0x60,0x60,0x60,0x60,0x60,0x60,0x7E,0x00],  # L
    77:  [0x63,0x77,0x7F,0x6B,0x63,0x63,0x63,0x00],  # M
    78:  [0x66,0x76,0x7E,0x7E,0x6E,0x66,0x66,0x00],  # N
    79:  [0x3C,0x66,0x66,0x66,0x66,0x66,0x3C,0x00],  # O
    80:  [0x7C,0x66,0x66,0x7C,0x60,0x60,0x60,0x00],  # P
    81:  [0x3C,0x66,0x66,0x66,0x6A,0x6C,0x36,0x00],  # Q
    82:  [0x7C,0x66,0x66,0x7C,0x6C,0x66,0x66,0x00],  # R
    83:  [0x3C,0x66,0x60,0x3C,0x06,0x66,0x3C,0x00],  # S
    84:  [0x7E,0x18,0x18,0x18,0x18,0x18,0x18,0x00],  # T
    85:  [0x66,0x66,0x66,0x66,0x66,0x66,0x3C,0x00],  # U
    86:  [0x66,0x66,0x66,0x66,0x66,0x3C,0x18,0x00],  # V
    87:  [0x63,0x63,0x63,0x6B,0x7F,0x77,0x63,0x00],  # W
    88:  [0x66,0x66,0x3C,0x18,0x3C,0x66,0x66,0x00],  # X
    89:  [0x66,0x66,0x66,0x3C,0x18,0x18,0x18,0x00],  # Y
    90:  [0x7E,0x06,0x0C,0x18,0x30,0x60,0x7E,0x00],  # Z
    39:  [0x0C,0x0C,0x18,0x00,0x00,0x00,0x00,0x00],  # '
    33:  [0x18,0x18,0x18,0x18,0x18,0x00,0x18,0x00],  # !
}

# ---------------------------------------------------------------------------
# MSX palette → Genesis VDP colour (0000 BBB0 GGG0 RRR0)
# Each component is 0-7, stored shifted left by 1 in the 4-bit nibble.
# ---------------------------------------------------------------------------
MSX_RGB = [
    (0, 0, 0),    # 0  transparent → black
    (0, 0, 0),    # 1  black
    (1, 5, 2),    # 2  medium green   {33, 200, 66}
    (3, 6, 3),    # 3  light green    {94, 220, 120}
    (2, 2, 6),    # 4  dark blue      {84, 85, 237}
    (4, 3, 7),    # 5  light blue     {128, 118, 241}
    (6, 2, 2),    # 6  dark red       {212, 82, 77}
    (2, 6, 7),    # 7  cyan           {66, 235, 245}
    (7, 2, 2),    # 8  medium red     {252, 85, 84}
    (7, 3, 3),    # 9  light red      {255, 121, 120}
    (6, 5, 2),    # 10 dark yellow    {212, 193, 84}
    (6, 6, 4),    # 11 light yellow   {230, 206, 128}
    (1, 5, 1),    # 12 dark green     {33, 176, 59}  — slightly darker G
    (6, 2, 5),    # 13 magenta        {201, 91, 186}
    (6, 6, 6),    # 14 gray           {204, 204, 204}
    (7, 7, 7),    # 15 white          {255, 255, 255}
]

def msx_to_vdp(idx):
    r, g, b = MSX_RGB[idx]
    return ((b & 7) << 9) | ((g & 7) << 5) | ((r & 7) << 1)

# ---------------------------------------------------------------------------
# Build one tile's worth of u32 data from pattern + per-row color bytes
# ---------------------------------------------------------------------------
def make_tile(pattern_bytes, color_bytes):
    words = []
    for row in range(8):
        pat = pattern_bytes[row]
        cb  = color_bytes[row]
        fg  = (cb >> 4) & 0xF
        bg  = cb & 0xF
        word = 0
        for bit in range(8):
            # bit 7 of the pattern byte = leftmost pixel
            pixel_on = (pat >> (7 - bit)) & 1
            color = fg if pixel_on else bg
            word |= (color << ((7 - bit) * 4))
        words.append(word)
    return words

# ---------------------------------------------------------------------------
# Collect all tiles in order
# Tile 0: blank (all zeros = transparent/black)
# Tiles 1-19: custom game chars a(97) … s(115)
# Tiles 20+: ASCII font chars (space=20, then densely packed, see FONT_TILE_BASE)
# ---------------------------------------------------------------------------
tiles = []

# Tile 0: blank
tiles.append([0] * 8)

# Tiles 1-19: custom chars
for i in range(len(PATTERNS)):
    tiles.append(make_tile(PATTERNS[i], COLORS[i]))

CUSTOM_TILE_BASE = 1   # tile index of 'a'(97)

# ASCII font tiles — pack only the chars we actually use
# We map ASCII code → tile index via a lookup table in the header
font_codes = sorted(FONT.keys())
FONT_TILE_BASE = len(tiles)   # first ASCII font tile index

font_tile_map = {}  # ascii code → tile index
for code in font_codes:
    font_tile_map[code] = len(tiles)
    tiles.append(make_tile(FONT[code], [FONT_COLOR] * 8))

TOTAL_TILES = len(tiles)

# ---------------------------------------------------------------------------
# Write header
# ---------------------------------------------------------------------------
lines = []
lines.append("/* viper_tiles.h — auto-generated by tools/generate_tiles.py */")
lines.append("/* DO NOT EDIT — regenerate by running: python3 tools/generate_tiles.py */")
lines.append("")
lines.append("#pragma once")
lines.append("#include <genesis.h>")
lines.append("")

# Tile index constants for game code
lines.append("/* Tile indices in VRAM (loaded starting at TILE_USER_INDEX) */")
lines.append(f"#define VIPER_TILE_BLANK        0")
lines.append(f"#define VIPER_TILE_HEAD_UP      {CUSTOM_TILE_BASE + 0}   /* 'a'(97)  */")
lines.append(f"#define VIPER_TILE_HEAD_LEFT    {CUSTOM_TILE_BASE + 1}   /* 'b'(98)  */")
lines.append(f"#define VIPER_TILE_HEAD_DOWN    {CUSTOM_TILE_BASE + 2}   /* 'c'(99)  */")
lines.append(f"#define VIPER_TILE_HEAD_RIGHT   {CUSTOM_TILE_BASE + 3}   /* 'd'(100) */")
lines.append(f"#define VIPER_TILE_BODY         {CUSTOM_TILE_BASE + 4}   /* 'e'(101) */")
lines.append(f"#define VIPER_TILE_FOOD_10      {CUSTOM_TILE_BASE + 5}   /* 'f'(102) */")
lines.append(f"#define VIPER_TILE_FOOD_20      {CUSTOM_TILE_BASE + 6}   /* 'g'(103) */")
lines.append(f"#define VIPER_TILE_FOOD_30      {CUSTOM_TILE_BASE + 7}   /* 'h'(104) */")
lines.append(f"#define VIPER_TILE_FOOD_40      {CUSTOM_TILE_BASE + 8}   /* 'i'(105) */")
lines.append(f"#define VIPER_TILE_WALL         {CUSTOM_TILE_BASE + 9}   /* 'j'(106) */")
lines.append(f"#define VIPER_TILE_FLASH1       {CUSTOM_TILE_BASE + 10}  /* 'k'(107) */")
lines.append(f"#define VIPER_TILE_FLASH2       {CUSTOM_TILE_BASE + 11}  /* 'l'(108) */")
lines.append(f"#define VIPER_TILE_FLASH3       {CUSTOM_TILE_BASE + 12}  /* 'm'(109) */")
lines.append(f"#define VIPER_TILE_FLASH4       {CUSTOM_TILE_BASE + 13}  /* 'n'(110) */")
lines.append(f"#define VIPER_TILE_LOGO_TL      {CUSTOM_TILE_BASE + 14}  /* 'o'(111) */")
lines.append(f"#define VIPER_TILE_LOGO_TR      {CUSTOM_TILE_BASE + 15}  /* 'p'(112) */")
lines.append(f"#define VIPER_TILE_LOGO_BL      {CUSTOM_TILE_BASE + 16}  /* 'q'(113) */")
lines.append(f"#define VIPER_TILE_LOGO_BR      {CUSTOM_TILE_BASE + 17}  /* 'r'(114) */")
lines.append(f"#define VIPER_TILE_SCORE_DECO   {CUSTOM_TILE_BASE + 18}  /* 's'(115) */")
lines.append(f"")
lines.append(f"/* MSX char code to tile index: custom chars 97-115 */")
lines.append(f"#define VIPER_CHAR_TO_TILE(c)   ((c) - 97 + VIPER_TILE_HEAD_UP)")
lines.append(f"")
lines.append(f"/* ASCII font tile base index */")
lines.append(f"#define VIPER_FONT_TILE_BASE    {FONT_TILE_BASE}")
lines.append(f"")
lines.append(f"#define VIPER_TOTAL_TILES       {TOTAL_TILES}")
lines.append("")

# Font lookup table: ascii code → tile index (0 = no tile = use blank)
lines.append("/* ASCII code → tile index (0 = blank/unsupported) */")
lines.append("static const u16 viper_font_tile[128] = {")
row_parts = []
for code in range(128):
    row_parts.append(str(font_tile_map.get(code, 0)))
    if len(row_parts) == 16:
        lines.append("    " + ", ".join(row_parts) + ",")
        row_parts = []
if row_parts:
    lines.append("    " + ", ".join(row_parts))
lines.append("};")
lines.append("")

# Palette
lines.append("/* VDP palette — 16 entries, one per MSX colour index 0-15 */")
lines.append("static const u16 viper_palette[16] = {")
pal_vals = [f"0x{msx_to_vdp(i):04X}" for i in range(16)]
lines.append("    " + ", ".join(pal_vals))
lines.append("};")
lines.append("")

# Tile data
lines.append(f"/* All {TOTAL_TILES} tiles as u32 arrays (8 u32s per tile = 32 bytes) */")
lines.append(f"static const u32 viper_tiles[{TOTAL_TILES}][8] = {{")
for ti, tile_words in enumerate(tiles):
    hex_words = ", ".join(f"0x{w:08X}" for w in tile_words)
    lines.append(f"    {{ {hex_words} }},  /* tile {ti} */")
lines.append("};")
lines.append("")

out_path = "../res/viper_tiles.h"
with open(out_path, "w") as f:
    f.write("\n".join(lines))

print(f"Generated {out_path}")
print(f"  {TOTAL_TILES} tiles total ({CUSTOM_TILE_BASE}-{CUSTOM_TILE_BASE+18} custom, {FONT_TILE_BASE}+ font)")
print(f"  Palette: {len(MSX_RGB)} colours")
print(f"  Font ASCII codes covered: {sorted(font_tile_map.keys())}")
