; Vicious Viper — ZX Spectrum port
; Stage 3: snake movement (QAOP keys, wrapping arena)
; Assemble: pasmo --bin main.asm viper.bin

        org     $6000

; ============================================================
; Entry
; ============================================================
start:
        di
        ld      sp, $7FFE       ; stack at top of 16K RAM
        xor     a
        out     ($fe), a        ; black border

        ; Clear pixel RAM ($4000-$57FF = 6144 bytes)
        ld      hl, $4000
        ld      de, $4001
        ld      bc, $17ff
        ld      (hl), 0
        ldir

        ; All attributes = $07 (white ink, black paper)
        ld      hl, $5800
        ld      de, $5801
        ld      bc, $02ff
        ld      (hl), $07
        ldir

        ei
        call    title_screen

game_init:
        xor     a
        out     ($fe), a        ; black border

        ld      hl, $4000
        ld      de, $4001
        ld      bc, $17ff
        ld      (hl), 0
        ldir

        ld      hl, $5800
        ld      de, $5801
        ld      bc, $02ff
        ld      (hl), $07
        ldir

        ld      hl, 0
        ld      (score), hl
        xor     a
        ld      (rk_repeat), a  ; clear key-repeat state so no phantom blip at game start
        call    draw_board
        ld      a, $47
        ld      (cur_attr), a
        ld      hl, 0
        ld      b, 0
        ld      c, 7
        call    print_number
        call    init_snake
        call    spawn_food
game_loop:
        halt
        call    read_keys
        call    move_snake
        jr      game_loop

; ============================================================
; draw_board — game board: score bar, fence, side walls
; ============================================================
draw_board:
        ; ---- Score bar row 0 ----
        ld      a, $47          ; bright white / black paper
        ld      (cur_attr), a

        ld      b, 0
        ld      c, 1
        ld      hl, str_score_a ; "SCORE:      "
        call    print_str       ; draws cols 1-12

        ; Logo tiles 'op' at row 0, cols 13-14 (bright green)
        ld      a, $44
        ld      (cur_attr), a
        ld      b, 0
        ld      c, 13
        ld      a, 111          ; 'o' logo TL
        call    draw_char_code
        ld      c, 14
        ld      a, 112          ; 'p' logo TR
        call    draw_char_code

        ; "  HI-SCORE:" at col 15, then hi-score number at col 26 (white)
        ld      a, $47
        ld      (cur_attr), a
        ld      b, 0
        ld      c, 15
        ld      hl, str_score_b
        call    print_str       ; C=26 on return
        ld      hl, (hi_score)
        call    print_number

        ; ---- Logo decoration row 1, cols 13-14 ----
        ld      a, $44
        ld      (cur_attr), a
        ld      b, 1
        ld      c, 13
        ld      a, 113          ; 'q' logo BL
        call    draw_char_code
        ld      c, 14
        ld      a, 114          ; 'r' logo BR
        call    draw_char_code

        ; ---- Fence tiles (green on red) ----
        ld      a, $14
        ld      (cur_attr), a

        ; Top fence: row 2, cols 0-31
        ld      b, 2
        ld      c, 0
        ld      d, 32
        ld      a, 106
        call    fill_row

        ; Bottom fence: row 23, cols 0-31
        ld      b, 23
        ld      c, 0
        ld      d, 32
        ld      a, 106
        call    fill_row

        ; Side walls: rows 3-22, col 0 and col 31
        ld      b, 3
db_sides:
        ld      c, 0
        ld      a, 106
        call    draw_char_code
        ld      c, 31
        ld      a, 106
        call    draw_char_code
        inc     b
        ld      a, b
        cp      23
        jr      nz, db_sides

        ret

; ============================================================
; init_snake — 5-segment snake at row 12 heading right
; ============================================================
init_snake:
        xor     a
        ld      (stail_idx), a
        ld      a, 1
        ld      (shead_idx), a
        ld      a, 1
        ld      (sdir), a
        ld      (last_dir), a
        ld      a, 8
        ld      (tick), a
        ld      (move_speed), a
        xor     a
        ld      (grow_segs), a

        ; snake_row[0..1] = 12 (2 segments, matching MSX start)
        ld      hl, snake_row
        ld      a, 12
        ld      (hl), a
        inc     hl
        ld      (hl), a

        ; snake_col[0] = 15 (body), snake_col[1] = 16 (head)
        ld      hl, snake_col
        ld      a, 15
        ld      (hl), a
        inc     hl
        inc     a               ; 16
        ld      (hl), a

        ; Draw initial snake (bright green)
        ld      a, $44
        ld      (cur_attr), a
        ld      b, 12
        ld      c, 15
        ld      a, 101          ; body
        call    draw_char_code
        inc     c
        ld      a, 100          ; head right
        call    draw_char_code
        ret

; ============================================================
; read_keys — QAOP: update sdir (no 180-degree reversal)
; ============================================================
read_keys:
        ld      a, (sdir)       ; B = old sdir for change detection
        ld      b, a
        ld      e, 0            ; E = physical-key-pressed flag
        ; Q = up (dir 0)
        ld      a, $FB
        in      a, ($FE)
        bit     0, a
        jr      nz, rk_not_q
        ld      e, 1            ; Q physically down
        ld      a, (sdir)
        cp      2
        jr      z, rk_not_q
        xor     a
        ld      (sdir), a
rk_not_q:
        ; A = down (dir 2)
        ld      a, $FD
        in      a, ($FE)
        bit     0, a
        jr      nz, rk_not_a
        ld      e, 1            ; A physically down
        ld      a, (sdir)
        cp      0
        jr      z, rk_not_a
        ld      a, 2
        ld      (sdir), a
rk_not_a:
        ; O = left (dir 3)
        ld      a, $DF
        in      a, ($FE)
        bit     1, a
        jr      nz, rk_not_o
        ld      e, 1            ; O physically down
        ld      a, (sdir)
        cp      1
        jr      z, rk_not_o
        ld      a, 3
        ld      (sdir), a
rk_not_o:
        ; P = right (dir 1)
        ld      a, $DF
        in      a, ($FE)
        bit     0, a
        jr      nz, rk_done
        ld      e, 1            ; P physically down
        ld      a, (sdir)
        cp      3
        jr      z, rk_done
        ld      a, 1
        ld      (sdir), a
rk_done:
        ; No key physically held → kill timer and exit silently
        ld      a, e
        or      a
        jr      nz, rk_key_held
        xor     a
        ld      (rk_repeat), a
        ret

rk_key_held:
        ld      a, (sdir)
        cp      b
        jr      z, rk_same_dir  ; same direction — check repeat timer

        ; Direction changed: play blip immediately, arm initial repeat delay
        ld      a, 15           ; ~300ms before first auto-repeat
        ld      (rk_repeat), a
        jr      rk_do_blip

rk_same_dir:
        ; Count down repeat timer; fire when it hits zero
        ld      a, (rk_repeat)
        or      a
        jr      z, rk_fire_repeat   ; timer at 0: fire immediately (re-press same dir)
        dec     a
        ld      (rk_repeat), a
        ret     nz              ; still counting down
rk_fire_repeat:
        ld      a, 8            ; ~160ms between repeats
        ld      (rk_repeat), a
        ; fall through to rk_do_blip

rk_do_blip:
        ; Random-pitch blip: 20 half-cycles at random half-period (border stays black)
        call    rand8
        and     $3F
        add     a, 4            ; half-period 4-67
        ld      c, a
        ld      d, 20           ; 20 half-cycles = 10 full cycles
        xor     a               ; A=0: border black, speaker off
rk_blip:
        xor     $10
        out     ($FE), a
        ld      b, c
rk_blip_delay:
        djnz    rk_blip_delay
        dec     d
        jr      nz, rk_blip
        and     $EF
        out     ($FE), a        ; speaker off
        ret

; ============================================================
; move_snake — advance snake one cell every 8 frames (~6 Hz)
; ============================================================
move_snake:
        ld      a, (tick)
        dec     a
        ld      (tick), a
        ret     nz
        ld      a, (move_speed)
        ld      (tick), a

        ; Reject 180-degree reversal at move time
        ; (catches two-keypress bypass of read_keys check)
        ld      a, (sdir)
        ld      b, a
        ld      a, (last_dir)
        xor     b               ; bit 1 set = opposite directions (0<->2, 1<->3)
        cp      2
        jr      nz, ms_dir_ok
        ld      a, (last_dir)   ; revert to last safe direction
        ld      (sdir), a
ms_dir_ok:
        ld      a, (sdir)
        ld      (last_dir), a

        ; Get current head position
        ld      a, (shead_idx)
        ld      e, a
        ld      d, 0
        ld      hl, snake_row
        add     hl, de
        ld      b, (hl)         ; B = head row
        ld      hl, snake_col
        add     hl, de
        ld      c, (hl)         ; C = head col

        ; Draw body tile at old head position
        ld      a, $44
        ld      (cur_attr), a
        ld      a, 101
        call    draw_char_code

        ; Apply direction delta
        ld      a, (sdir)
        cp      0
        jr      nz, ms_not_up
        dec     b
        jr      ms_wrap
ms_not_up:
        cp      1
        jr      nz, ms_not_right
        inc     c
        jr      ms_wrap
ms_not_right:
        cp      2
        jr      nz, ms_left
        inc     b
        jr      ms_wrap
ms_left:
        dec     c

ms_wrap:
        ; Detect food by position so any attr can be used per food type
        ld      a, (food_row)
        cp      b
        jr      nz, ms_not_food
        ld      a, (food_col)
        cp      c
        jr      nz, ms_not_food
        ld      a, 1
        ld      (eating), a
        jr      ms_advance
ms_not_food:
        ; Not food — must be empty ($07) or it's a wall/body collision
        call    get_attr
        cp      $07
        jp      nz, game_over
        xor     a
        ld      (eating), a
        ; ~2% chance per move: mutate food down one tier (MSX line 1290: RND(1)<.03,
        ; scaled down because ZX moves faster than MSX BASIC loop with SP%=40 delay)
        call    rand8
        cp      5               ; 5/256 ≈ 2.0%
        jr      nc, ms_advance
        call    mutate_food
ms_advance:
        ; Advance head index, store new position
        ld      a, (shead_idx)
        inc     a               ; wraps 0-255 naturally
        ld      (shead_idx), a
        ld      e, a
        ld      d, 0
        ld      hl, snake_row
        add     hl, de
        ld      (hl), b
        ld      hl, snake_col
        add     hl, de
        ld      (hl), c

        ; Draw head tile at new position
        ld      a, $44
        ld      (cur_attr), a
        ld      a, (sdir)
        ld      hl, head_tiles
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        call    draw_char_code

        ; Erase tail: skip if just ate or still growing
        ld      a, (eating)
        or      a
        jr      nz, ms_ate

        ld      a, (grow_segs)
        or      a
        jr      nz, ms_growing

        ld      a, (stail_idx)
        ld      e, a
        ld      d, 0
        ld      hl, snake_row
        add     hl, de
        ld      b, (hl)
        ld      hl, snake_col
        add     hl, de
        ld      c, (hl)
        ld      a, $07
        ld      (cur_attr), a
        ld      a, ' '
        call    draw_char_code

        ld      a, (stail_idx)
        inc     a               ; wraps 0-255 naturally
        ld      (stail_idx), a
        ret

ms_growing:
        ld      a, (grow_segs)
        dec     a
        ld      (grow_segs), a
        ret

ms_ate:
        call    eat_flash
        ; Score counts up 2pts per step, like MSX line 4000 (FOR I%=type*10 TO 2 STEP -2)
        ; sc_count = type * 10 (10/20/30/40); each iteration adds 2 and beeps
        ld      a, (food_tile)
        sub     101             ; A = type 1-4
        ld      l, a
        ld      h, 0
        add     hl, hl          ; *2
        ld      d, h
        ld      e, l
        add     hl, hl          ; *4
        add     hl, hl          ; *8
        add     hl, de          ; *10
        ld      a, l
        ld      (sc_count), a   ; sc_count = 10/20/30/40

sc_loop:
        ; Add 2 to score
        ld      hl, (score)
        inc     hl
        inc     hl
        ld      (score), hl
        ; Redraw score display
        ld      a, $47
        ld      (cur_attr), a
        ld      b, 0
        ld      c, 7
        call    print_number
        ; Update hi-score if beaten
        ld      hl, (score)
        ld      de, (hi_score)
        xor     a
        sbc     hl, de
        jr      c, sc_no_hi
        ld      hl, (score)
        ld      (hi_score), hl
        ld      b, 0
        ld      c, 26
        call    print_number
sc_no_hi:
        ; Rising-pitch beep: half-period = sc_count (40→2), 10 half-cycles
        ld      a, (sc_count)
        ld      c, a
        ld      d, 10
        xor     a               ; border black, speaker off
sc_beep:
        xor     $10
        out     ($FE), a
        ld      b, c
sc_delay:
        djnz    sc_delay
        dec     d
        jr      nz, sc_beep
        and     $EF
        out     ($FE), a        ; speaker off

        ld      a, (sc_count)
        sub     2
        ld      (sc_count), a
        jr      nz, sc_loop     ; loop until sc_count hits 0

ms_no_hiscore:
        ; Recompute tick = max(2, 8 - score/50)  — matching MSX SP%=40-(SC%/25)
        ld      hl, (score)
        ld      b, 6            ; max 6 steps down (tick 8→2)
        ld      de, 150
ms_spd:
        xor     a               ; clear carry for clean sbc
        sbc     hl, de          ; HL -= 50
        jr      c, ms_spd_done  ; undershot: stop here
        djnz    ms_spd          ; keep subtracting until b=0
ms_spd_done:
        ld      a, b
        add     a, 2            ; move_speed = remaining_steps + 2
        ld      (move_speed), a

        ; grow_segs = type*2 - 1 (eat frame already skips tail once)
        ld      a, (food_tile)
        sub     101
        add     a, a            ; type * 2
        dec     a               ; -1 for this frame
        ld      (grow_segs), a
        call    spawn_food
        ret

; ============================================================
; eat_flash — cycle head through eat-flash tiles 107-110
; Duration: (food_type * 5) flashes, 2 frames each
; ============================================================
eat_flash:
        ; flash count = (food_tile - 101) * 5
        ld      a, (food_tile)
        sub     101
        ld      d, a            ; save type
        add     a, a            ; *2
        add     a, a            ; *4
        add     a, d            ; *5
        ld      (ef_count), a

        ; Load head position into B, C
        ld      a, (shead_idx)
        ld      e, a
        ld      d, 0
        ld      hl, snake_row
        add     hl, de
        ld      b, (hl)
        ld      hl, snake_col
        add     hl, de
        ld      c, (hl)

ef_loop:
        halt                    ; sync to frame start — beam is now at top of screen

        ; Flash border for the whole frame: food colour on odd count, black on even
        ; Changing immediately after halt means the colour applies from line 0 downward
        ld      a, (food_tile)
        sub     102
        ld      hl, food_borders
        ld      d, 0
        ld      e, a
        add     hl, de
        ld      a, (hl)         ; A = food border colour
        ld      d, a            ; save in D briefly
        ld      a, (ef_count)
        and     1               ; odd frame → food colour, even frame → black
        jr      z, ef_bdr_blk
        ld      a, d
        jr      ef_bdr_out
ef_bdr_blk:
        xor     a
ef_bdr_out:
        out     ($FE), a
        ld      (pn_tmp), a     ; stash border colour for the beep below

        ; Random eat-flash tile 107-110 in a random bright colour
        call    rand8
        and     $03
        add     a, 107
        ld      d, a            ; D = tile code (rand8 only clobbers AF/HL, not D)
        call    rand8
        and     $07             ; ink 0-7
        jr      nz, ef_col_ok
        ld      a, 7            ; avoid black-on-black (ink 0 → use white)
ef_col_ok:
        or      $40             ; bright, black paper
        ld      (cur_attr), a
        ld      a, d
        call    draw_char_code  ; BC preserved; A/HL/DE clobbered — border colour in pn_tmp

        ; Rising-pitch chirp: speaker toggles only, border stays constant this frame
        push    bc              ; C free to reuse until pop
        ld      a, (pn_tmp)     ; A = this frame's border colour (speaker off)
        ld      c, a            ; keep in C while we compute half-period
        ld      a, (ef_count)
        add     a, a
        add     a, a
        add     a, a
        add     a, 8            ; half-period range 16-168
        ld      d, a
        ld      e, 20
        ld      a, c            ; restore: A = border colour, speaker off
ef_beep:
        xor     $10             ; toggle speaker bit only — border bits unchanged
        out     ($fe), a
        ld      b, d
ef_dly: djnz    ef_dly
        dec     e
        jr      nz, ef_beep
        and     $EF
        out     ($fe), a        ; speaker off — border stays for rest of frame
        pop     bc

        ld      a, (ef_count)
        dec     a
        ld      (ef_count), a
        jr      nz, ef_loop

        ; Restore correct head tile and clear border
        xor     a
        out     ($FE), a        ; black border
        ld      a, $44
        ld      (cur_attr), a
        ld      a, (sdir)
        ld      hl, head_tiles
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        call    draw_char_code
        ret

; ============================================================
; title_screen — draw title/instructions, wait for Space
; ============================================================
title_screen:
        ; Logo tiles (bright green) — row 2, matching MSX col 5
        ld      a, $44
        ld      (cur_attr), a
        ld      b, 2
        ld      c, 5
        ld      a, 111          ; TL
        call    draw_char_code
        ld      c, 6
        ld      a, 112          ; TR
        call    draw_char_code
        ld      c, 23
        ld      a, 111
        call    draw_char_code
        ld      c, 24
        ld      a, 112
        call    draw_char_code

        ; Logo bottom — row 3
        ld      b, 3
        ld      c, 5
        ld      a, 113          ; BL
        call    draw_char_code
        ld      c, 6
        ld      a, 114          ; BR
        call    draw_char_code
        ld      c, 23
        ld      a, 113
        call    draw_char_code
        ld      c, 24
        ld      a, 114
        call    draw_char_code

        ; "VICIOUS VIPER" centred between the logos — row 2, col 8
        ld      a, $47
        ld      (cur_attr), a
        ld      b, 2
        ld      c, 8
        ld      hl, str_ts_title
        call    print_str

        ; Instructions
        ld      b, 5
        ld      c, 5
        ld      hl, str_ts_g1
        call    print_str

        ld      b, 7
        ld      c, 2
        ld      hl, str_ts_g2
        call    print_str

        ; Food scoring row 9 — each type drawn in its own colour
        ld      b, 9
        ld      a, $44          ; apple: green
        ld      (cur_attr), a
        ld      c, 3
        ld      a, 102
        call    draw_char_code
        ld      a, $47
        ld      (cur_attr), a
        inc     c
        ld      hl, str_ts_f10
        call    print_str       ; draws ":10   ", C advances to 10

        ld      a, $42          ; cherry: red
        ld      (cur_attr), a
        ld      a, 103
        call    draw_char_code
        ld      a, $47
        ld      (cur_attr), a
        inc     c
        ld      hl, str_ts_f20
        call    print_str       ; draws ":20   ", C advances to 17

        ld      a, $43          ; raspberry: magenta
        ld      (cur_attr), a
        ld      a, 104
        call    draw_char_code
        ld      a, $47
        ld      (cur_attr), a
        inc     c
        ld      hl, str_ts_f30
        call    print_str       ; draws ":30   ", C advances to 24

        ld      a, $46          ; turnip: yellow
        ld      (cur_attr), a
        ld      a, 105
        call    draw_char_code
        ld      a, $47
        ld      (cur_attr), a
        inc     c
        ld      hl, str_ts_f40
        call    print_str       ; draws ":40"

        ; Warnings
        ld      b, 13
        ld      c, 2
        ld      hl, str_ts_w1
        call    print_str

        ld      b, 15
        ld      c, 6
        ld      hl, str_ts_w2
        call    print_str

        ; Controls line — bright white, row 18
        ld      a, $47          ; bright white, no flash
        ld      (cur_attr), a
        ld      b, 18
        ld      c, 1
        ld      hl, str_ts_keys
        call    print_str

        ; Press Space — bright white, flashing
        ld      a, $C7          ; flash + bright white
        ld      (cur_attr), a
        ld      b, 20
        ld      c, 6
        ld      hl, str_ts_press
        call    print_str

        ; ---- Initialise demo snake: body cols 0-8 row 0, head-right col 9 ----
        ; NOTE: draw_char_code clobbers DE, so D cannot be used as a counter.
        ; Instead compare C against the target column after each draw.
        ld      a, $44
        ld      (cur_attr), a
        ld      b, 0
        ld      c, 0
ts_bi:  ld      a, 101
        call    draw_char_code  ; BC preserved, DE clobbered
        inc     c
        ld      a, c
        cp      9               ; stop when cols 0-8 are done (C reaches 9)
        jr      c, ts_bi        ; jr c = jump if A < 9
        ld      a, 100          ; head-right at col 9
        call    draw_char_code

        ; Buffer: row[0..9]=0, col[0..9]=0..9
        ld      hl, ts_buf_row
        xor     a
        ld      b, 10
ts_ri:  ld      (hl), a
        inc     hl
        djnz    ts_ri
        ld      hl, ts_buf_col
        xor     a
        ld      b, 10
ts_ci:  ld      (hl), a
        inc     hl
        inc     a
        djnz    ts_ci

        ; Reset title snake state
        ld      a, 4
        ld      (ts_tick), a
        ld      a, 9
        ld      (ts_head_idx), a
        xor     a
        ld      (ts_tail_idx), a
        ld      (ts_grow), a
        ld      (ts_na), a
        ld      (ts_row), a     ; head row = 0
        ld      a, 9
        ld      (ts_col), a     ; head col = 9
        ld      a, 1
        ld      (ts_dir), a     ; direction = right

ts_wait:
        halt
        ld      a, $7F
        in      a, ($FE)
        bit     0, a
        jr      z, ts_exit      ; Space pressed → start game
        call    ts_step
        jr      ts_wait
ts_exit:
        ret

; ============================================================
; ts_step — advance demo snake one step (moves every ts_tick frames)
; ============================================================
ts_step:
        ld      a, (ts_tick)
        dec     a
        ld      (ts_tick), a
        ret     nz
        ld      a, 4
        ld      (ts_tick), a

        ; Scan corner table — update direction if head is at a corner
        ld      hl, ts_corners
        ld      b, 8
ts_cl:  ld      a, (ts_row)
        cp      (hl)
        inc     hl
        jr      nz, ts_cm       ; row mismatch: skip col
        ld      a, (ts_col)
        cp      (hl)
        inc     hl
        jr      nz, ts_cn       ; col mismatch: skip dir
        ld      a, (hl)
        ld      (ts_dir), a
        inc     hl
        jr      ts_cs
ts_cm:  inc     hl              ; skip col byte
ts_cn:  inc     hl              ; skip dir byte
        djnz    ts_cl
ts_cs:
        ; Draw body tile at current head position (head is about to move)
        ld      a, $44
        ld      (cur_attr), a
        ld      a, (ts_row)
        ld      b, a
        ld      a, (ts_col)
        ld      c, a
        ld      a, 101
        call    draw_char_code  ; BC preserved

        ; Record current head position in circular buffer
        ld      a, (ts_head_idx)
        ld      e, a
        ld      d, 0
        ld      hl, ts_buf_row
        add     hl, de
        ld      a, (ts_row)
        ld      (hl), a
        ld      hl, ts_buf_col
        add     hl, de
        ld      a, (ts_col)
        ld      (hl), a
        ld      a, (ts_head_idx)
        inc     a
        and     $3F             ; 64-entry buffer
        ld      (ts_head_idx), a

        ; Tail: MSX NM% logic — skip erase while growing, else erase and
        ; randomly trigger 1-segment growth (10% chance, first 80 moves only)
        ld      a, (ts_grow)
        or      a
        jr      z, ts_do_erase
        dec     a               ; ts_grow > 0: decrement and skip erase
        ld      (ts_grow), a
        jr      ts_no_erase
ts_do_erase:
        ld      a, (ts_tail_idx)
        ld      e, a
        ld      d, 0
        ld      hl, ts_buf_row
        add     hl, de
        ld      b, (hl)
        ld      hl, ts_buf_col
        add     hl, de
        ld      c, (hl)
        ld      a, $07
        ld      (cur_attr), a
        ld      a, ' '
        call    draw_char_code
        ld      a, (ts_tail_idx)
        inc     a
        and     $3F             ; 64-entry buffer
        ld      (ts_tail_idx), a
        ; Random growth check (MSX: RND(1)<.1 AND NA%<90)
        ld      a, (ts_na)
        cp      90              ; only grow for first 90 moves (MSX: NA%<90)
        jr      nc, ts_no_erase
        inc     a
        ld      (ts_na), a
        call    rand8
        cp      26              ; ~10% chance (26/256 ≈ 10.2%)
        jr      nc, ts_no_erase
        ld      a, 1
        ld      (ts_grow), a    ; trigger 1-segment growth
ts_no_erase:

        ; Move head: apply direction delta
        ld      a, (ts_dir)
        or      a
        jr      nz, tsd_nu
        ld      a, (ts_row)
        dec     a
        ld      (ts_row), a
        jr      tsd_done
tsd_nu: cp      1
        jr      nz, tsd_nr
        ld      a, (ts_col)
        inc     a
        ld      (ts_col), a
        jr      tsd_done
tsd_nr: cp      2
        jr      nz, tsd_l
        ld      a, (ts_row)
        inc     a
        ld      (ts_row), a
        jr      tsd_done
tsd_l:  ld      a, (ts_col)
        dec     a
        ld      (ts_col), a
tsd_done:
        ; Draw new head tile
        ld      a, $44
        ld      (cur_attr), a
        ld      a, (ts_row)
        ld      b, a
        ld      a, (ts_col)
        ld      c, a
        ld      a, (ts_dir)
        ld      hl, head_tiles
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        call    draw_char_code
        ret

; ============================================================
; death_anim — spin head, erase body from tail, beeper sound
; ============================================================
death_anim:
        xor     a
        ld      (da_tile), a

da_loop:
        ; Exit when tail has caught up to head (snake fully shrunk)
        ld      a, (stail_idx)
        ld      b, a
        ld      a, (shead_idx)
        cp      b
        jr      z, da_spin_only

        ; Draw spinning head tile (cycles 97-100)
        ld      a, (shead_idx)
        ld      e, a
        ld      d, 0
        ld      hl, snake_row
        add     hl, de
        ld      b, (hl)         ; B = head row
        ld      hl, snake_col
        add     hl, de
        ld      c, (hl)         ; C = head col
        ld      a, $44
        ld      (cur_attr), a
        ld      a, (da_tile)
        add     a, 97           ; tile 97-100
        call    draw_char_code  ; BC preserved

        ; Advance spin tile index 0-3
        ld      a, (da_tile)
        inc     a
        and     $03
        ld      (da_tile), a

        ; Erase one tail segment
        ld      a, (stail_idx)
        ld      e, a
        ld      d, 0
        ld      hl, snake_row
        add     hl, de
        ld      b, (hl)         ; B = tail row
        ld      hl, snake_col
        add     hl, de
        ld      c, (hl)         ; C = tail col
        ld      a, $07
        ld      (cur_attr), a
        ld      a, ' '
        call    draw_char_code

        ; Advance tail index (8-bit wrap)
        ld      a, (stail_idx)
        inc     a
        ld      (stail_idx), a

        ; Beep: MSX-like AY sawtooth pattern
        ; MSX: period = (val AND $0F)*256 + val, val=NO%MOD256 (decrementing)
        ; Within each 16-step group period falls (pitch rises); at boundary it
        ; jumps back up (pitch drops) — the characteristic wah-wah crunch.
        ; Mirror: stail_idx AND $0F is phase within group (0=low, 15=high)
        ; outer = (15-phase)*4+1  →  61 (low ~123Hz) down to 1 (high ~7.6kHz)
        ld      a, (stail_idx)
        and     $0F             ; 0-15 within 16-step group
        ld      b, a
        ld      a, 15
        sub     b               ; 15-phase (15=low, 0=high)
        add     a, a
        add     a, a            ; *4  →  60..0
        inc     a               ; +1  →  61..1
        ld      d, a            ; D = outer delay count

        ld      e, 4            ; 4 half-cycles per beep event
        ; Flash border: red on odd stail_idx, black on even
        ld      a, (stail_idx)
        and     1
        jr      z, da_bdr_blk
        ld      a, 2            ; red border, speaker off
        jr      da_bdr_set
da_bdr_blk:
        xor     a               ; black border, speaker off
da_bdr_set:
da_beep:
        xor     $10
        out     ($fe), a
        push    de              ; save E=half-cycle count, D=outer count
        ld      b, d            ; B = outer iterations
da_outer:
        push    bc
        ld      b, 15           ; inner count (fixed — sets freq scale)
da_inner: djnz  da_inner
        pop     bc
        dec     b
        jr      nz, da_outer
        pop     de
        dec     e
        jr      nz, da_beep
        and     $EF
        out     ($fe), a        ; speaker off, border stays

        halt
        jp      da_loop

da_spin_only:
        ; Snake fully shrunk — spin head 20 more frames
        ld      a, (shead_idx)
        ld      e, a
        ld      d, 0
        ld      hl, snake_row
        add     hl, de
        ld      b, (hl)         ; B = head row
        ld      hl, snake_col
        add     hl, de
        ld      c, (hl)         ; C = head col
        ld      e, 20           ; spin 20 frames
da_spin:
        ; Flash border: red on odd E, black on even
        ld      a, e
        and     1
        jr      z, da_sp_blk
        ld      a, 2
        jr      da_sp_bdr
da_sp_blk:
        xor     a
da_sp_bdr:
        out     ($FE), a
        push    de              ; save E (draw_char_code clobbers DE)
        ld      a, $44
        ld      (cur_attr), a
        ld      a, (da_tile)
        add     a, 97
        call    draw_char_code  ; BC preserved
        ld      a, (da_tile)
        inc     a
        and     $03
        ld      (da_tile), a
        pop     de              ; restore E=remaining frames
        halt
        dec     e
        jr      nz, da_spin

        ; Erase the head
        ld      a, $07
        ld      (cur_attr), a
        ld      a, ' '
        call    draw_char_code
        ret

; ============================================================
; game_over — flash border red and freeze
; ============================================================
game_over:
        ld      a, 2
        out     ($fe), a        ; red border
        call    death_anim

        ; Draw box border: rows 10-14, cols 9-21 with tile 109 (m)
        ld      a, $45          ; bright cyan
        ld      (cur_attr), a
        ld      b, 10
go_box:
        ld      c, 9
        ld      d, 22
        ld      a, 109
        call    fill_row
        inc     b
        ld      a, b
        cp      15
        jr      nz, go_box

        ; Clear interior: rows 11-13, cols 10-20
        ld      a, $07
        ld      (cur_attr), a
        ld      b, 11
go_clr:
        ld      c, 10
        ld      d, 21
        ld      a, ' '
        call    fill_row
        inc     b
        ld      a, b
        cp      14
        jr      nz, go_clr

        ; Print "GAME OVER" at row 12, col 11
        ld      a, $47
        ld      (cur_attr), a
        ld      b, 12
        ld      c, 11
        ld      hl, str_game_over
        call    print_str

        ; Pause ~3 seconds (150 frames) then auto-return to title
        ld      bc, 150
go_wait:
        halt
        dec     bc
        ld      a, b
        or      c
        jr      nz, go_wait

        ; Restart: clear screen, show title, then new game
        xor     a
        out     ($fe), a

        ld      hl, $4000
        ld      de, $4001
        ld      bc, $17ff
        ld      (hl), 0
        ldir

        ld      hl, $5800
        ld      de, $5801
        ld      bc, $02ff
        ld      (hl), $07
        ldir

        call    title_screen
        jp      game_init

; ============================================================
; print_number — print HL as 4-digit decimal at B=row, C=col
; Advances C by 4; clobbers AF, DE, HL
; ============================================================
print_number:
        ld      de, 1000
        call    pn_digit
        ld      de, 100
        call    pn_digit
        ld      de, 10
        call    pn_digit
        ld      de, 1
        call    pn_digit
        ret

pn_digit:
        ld      a, '0' - 1
pnd_loop:
        inc     a
        ld      (pn_tmp), a     ; save digit char across xor a
        xor     a               ; clear carry
        sbc     hl, de
        ld      a, (pn_tmp)
        jr      nc, pnd_loop
        add     hl, de          ; restore remainder
        push    hl              ; draw_char_code trashes HL
        call    draw_char_code  ; A=digit, B=row, C=col; BC preserved
        pop     hl              ; restore remainder for next digit
        inc     c
        ret

; ============================================================
; rand8 — pseudo-random byte in A; mixes R register + seed
; Clobbers AF, HL
; ============================================================
rand8:
        ld      hl, (rand_seed)
        ld      a, r
        xor     l
        rl      h
        xor     h
        ld      l, a
        ld      (rand_seed), hl
        ret

; ============================================================
; get_attr — read attribute byte at B=row, C=col; returns A
; Clobbers AF, DE; preserves BC, HL
; ============================================================
get_attr:
        ld      a, b
        srl     a
        srl     a
        srl     a
        or      $58
        ld      d, a
        ld      a, b
        and     $07
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        or      c
        ld      e, a
        ld      a, (de)
        ret

; ============================================================
; spawn_food — place random food tile (102-105) in the arena
; Retries until an empty cell ($07 attribute) is found
; ============================================================
spawn_food:
sf_retry:
        call    rand8
        and     $1F             ; 0-31
        cp      3
        jr      c, sf_retry
        cp      23
        jr      nc, sf_retry
        ld      b, a            ; B = row (3-22)

        call    rand8
        and     $1F
        cp      1
        jr      c, sf_retry
        cp      31
        jr      nc, sf_retry
        ld      c, a            ; C = col (1-30)

        call    get_attr        ; A = attribute at (B,C)
        cp      $07
        jr      nz, sf_retry    ; occupied, try again

        ld      a, b
        ld      (food_row), a
        ld      a, c
        ld      (food_col), a

        call    rand8
        and     $03
        ld      e, a            ; E = type index 0-3 (preserved for attr lookup)
        add     a, 102          ; tile 102-105
        ld      (food_tile), a
        ld      d, 0
        ld      hl, food_attrs
        add     hl, de          ; food_attrs[type]
        ld      a, (hl)
        ld      (cur_attr), a
        ld      a, (food_tile)
        call    draw_char_code
        ret

; ============================================================
; mutate_food — degrade food one tier; if apple, spawn fresh food
; Matches MSX line 5000: I1%=I1%-1 → redraw or respawn
; Clobbers AF, HL, DE; preserves BC (head position)
; ============================================================
mutate_food:
        push    bc              ; save head position across food drawing calls
        ld      a, (food_row)
        ld      b, a
        ld      a, (food_col)
        ld      c, a
        ; Erase current food tile
        ld      a, $07
        ld      (cur_attr), a
        ld      a, ' '
        call    draw_char_code  ; BC preserved
        ; Downgrade type: food_tile 105→104→103→102→101(gone)
        ld      a, (food_tile)
        dec     a
        ld      (food_tile), a
        cp      101
        jr      z, mf_spawn     ; was apple — fully gone, spawn new food
        ; Still a valid type: redraw at same cell with new tile and colour
        sub     102             ; type index 0-3
        ld      hl, food_attrs
        ld      d, 0
        ld      e, a
        add     hl, de
        ld      a, (hl)
        ld      (cur_attr), a
        ld      a, (food_tile)
        call    draw_char_code
        pop     bc
        ret
mf_spawn:
        call    spawn_food      ; picks new position, sets food_row/col/tile
        pop     bc              ; restore head position
        ret

; ============================================================
; print_str — draw null-terminated ASCII string
; In:  B=row, C=col, HL=string pointer; uses cur_attr
; Out: BC/HL advanced past string; clobbers AF, DE
; ============================================================
print_str:
        ld      a, (hl)
        or      a
        ret     z
        push    hl
        call    draw_char_code  ; A=char, B=row, C=col (BC preserved)
        pop     hl
        inc     hl
        inc     c
        jr      print_str

; ============================================================
; fill_row — draw one tile code across a span of columns
; In:  B=row, C=start_col, D=end_col (exclusive), A=char_code
;      uses cur_attr
; ============================================================
fill_row:
        ld      (fr_char), a
        ld      a, d
        ld      (fr_end), a
fr_next:
        ld      a, (fr_char)
        call    draw_char_code  ; BC preserved by draw_tile inside
        inc     c
        ld      a, (fr_end)
        cp      c
        jr      nz, fr_next
        ret

; ============================================================
; draw_char_code — draw one character at B=row, C=col
; In:  A=char_code
;        97-115 → custom tile from tile_data
;        else   → ROM font at $3C00 + code*8
;      B=row, C=col; uses cur_attr
; BC preserved (via draw_tile's push/pop)
; ============================================================
draw_char_code:
        cp      97
        jr      c, dcc_rom
        cp      116
        jr      nc, dcc_rom
        ; Custom tile: index = A-97, byte offset = index*8
        sub     97
        add     a, a
        add     a, a
        add     a, a
        ld      l, a
        ld      h, 0
        ld      de, tile_data
        add     hl, de
        jr      dcc_draw
dcc_rom:
        ; ROM font: $3C00 + code*8
        ld      l, a
        ld      h, 0
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      de, $3c00
        add     hl, de
dcc_draw:
        ld      a, (cur_attr)
        call    draw_tile
        ret

; ============================================================
; draw_tile — blit 8x8 tile to pixel + attribute memory
; In:  B=row (0-23), C=col (0-31)
;      HL=pointer to 8 pattern bytes (advanced +8 on return)
;      A=attribute byte
; BC preserved; clobbers AF, DE
; ============================================================
draw_tile:
        push    bc
        push    af

        ; Pixel base:  D=$40|(row&$18)   E=((row&7)<<5)|col
        ld      a, b
        and     $18
        or      $40
        ld      d, a
        ld      a, b
        and     $07
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        or      c
        ld      e, a

        ; Copy 8 pixel rows; each row is +$100 from the last
        ld      b, 8
dt_pix:
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     d               ; next pixel row
        djnz    dt_pix

        ; Attribute address: D=$58|(row>>3)   E unchanged
        pop     af              ; A = attribute
        pop     bc              ; B = row, C = col

        push    af
        ld      a, b
        srl     a
        srl     a
        srl     a               ; row >> 3 = band (0/1/2)
        or      $58
        ld      d, a
        pop     af
        ld      (de), a

        ret

; ============================================================
; Variables
; ============================================================
cur_attr:  defb $07             ; current draw attribute
fr_char:   defb 0               ; fill_row: tile char code
fr_end:    defb 0               ; fill_row: end column
shead_idx: defb 4               ; head index in circular snake buffer
stail_idx: defb 0               ; tail index
sdir:      defb 1               ; 0=up 1=right 2=down 3=left
last_dir:  defb 1               ; direction of last actual move
tick:      defb 8               ; countdown to next move
move_speed:defb 8               ; frames between moves (decreases with score)
rand_seed: defw $1234           ; PRNG state
food_row:  defb 0
food_col:  defb 0
food_tile: defb 102             ; tile code of current food item
eating:    defb 0               ; 1 when snake just ate food this move
grow_segs: defb 0               ; remaining moves to skip tail erase
ef_count:  defb 0               ; eat_flash: remaining flash frames
score:     defw 0               ; current score
hi_score:  defw 0               ; all-time high score (persists between games)
sc_count:  defb 0               ; score count-up loop counter (2pts per step)
pn_tmp:    defb 0               ; scratch byte for print_number
da_tile:   defb 0               ; death_anim: head spin tile index (0-3)
ts_row:    defb 0               ; title snake: head row
ts_col:    defb 9               ; title snake: head col
ts_dir:    defb 1               ; title snake: direction
ts_tick:   defb 4               ; title snake: frame countdown
ts_head_idx: defb 9             ; title snake: buffer head index
ts_tail_idx: defb 0             ; title snake: buffer tail index
ts_grow:     defb 0             ; title snake: segments still to grow (MSX NM%)
ts_na:       defb 0             ; title snake: move counter for growth cap (MSX NA%)
rk_repeat:   defb 0             ; key-repeat countdown (0 = idle, >0 = counting)

; ============================================================
; String data
; ============================================================
str_score_a:   defb "SCORE:      ", 0
str_score_b:   defb "  HI-SCORE:", 0
str_game_over: defb "GAME OVER", 0

; Title screen strings
str_ts_title:  defb "VICIOUS VIPER", 0
str_ts_g1:     defb "GUIDE THE SNAKE'S HEAD", 0
str_ts_g2:     defb "TOWARDS THE FOOD FOR POINTS", 0
str_ts_f10:    defb ":10   ", 0
str_ts_f20:    defb ":20   ", 0
str_ts_f30:    defb ":30   ", 0
str_ts_f40:    defb ":40", 0
str_ts_w1:     defb "DON'T HIT YOURSELF OR THE", 0
str_ts_w2:     defb "SURROUNDING FENCE!", 0
str_ts_keys:   defb "Q: UP A: DOWN O: LEFT P: RIGHT", 0
str_ts_press:  defb "PRESS SPACE TO START", 0

; ============================================================
; Custom tile patterns — chars 'a'(97) through 's'(115)
; 8 bytes each, bit 7 = leftmost pixel
; ============================================================
tile_data:
        defb    $22,$63,$f7,$b7,$ff,$7e,$3c,$3c  ; a(97)  head up
        defb    $38,$6c,$ff,$3f,$0f,$3f,$fc,$38  ; b(98)  head left
        defb    $3c,$3c,$7e,$ff,$ed,$ef,$c6,$44  ; c(99)  head down
        defb    $1c,$36,$ff,$fc,$f0,$fc,$3f,$1c  ; d(100) head right
        defb    $3c,$7e,$ff,$ff,$ff,$ff,$7e,$3c  ; e(101) body
        defb    $08,$10,$54,$fe,$fe,$fe,$fe,$7c  ; f(102) food 10
        defb    $06,$08,$10,$10,$38,$7c,$7c,$38  ; g(103) food 20
        defb    $00,$28,$fe,$aa,$fe,$54,$38,$10  ; h(104) food 30
        defb    $08,$1c,$2a,$7f,$77,$3e,$36,$63  ; i(105) food 40
        defb    $ff,$d5,$ab,$d5,$ab,$d5,$ab,$ff  ; j(106) wall
        defb    $00,$00,$00,$18,$18,$00,$00,$00  ; k(107) eat flash 1
        defb    $00,$00,$18,$24,$24,$18,$00,$00  ; l(108) eat flash 2
        defb    $00,$18,$3c,$66,$66,$3c,$18,$00  ; m(109) eat flash 3
        defb    $3c,$7e,$e7,$c3,$c3,$e7,$7e,$3c  ; n(110) eat flash 4
        defb    $00,$01,$06,$1d,$2a,$2a,$2a,$1f  ; o(111) logo TL
        defb    $1b,$8f,$65,$11,$c9,$a9,$b1,$f3  ; p(112) logo TR
        defb    $4c,$f7,$f0,$18,$07,$02,$3e,$fe  ; q(113) logo BL
        defb    $7f,$9f,$31,$41,$81,$81,$f9,$fd  ; r(114) logo BR
        defb    $3c,$42,$9d,$a1,$a1,$9d,$42,$3c  ; s(115) score deco

head_tiles: defb 97, 100, 99, 98        ; dir 0-3 (up/right/down/left)
food_attrs:   defb $44, $42, $43, $46  ; tile 102-105: green(apple), red(cherry), magenta(raspberry), yellow(turnip)
food_borders: defb 4, 2, 3, 6         ; matching border colors: green, red, magenta, yellow

; Title snake path: 8 corner entries of (row, col, new_dir)
; Matches MSX path — outer perimeter + inner rectangle
ts_corners:
        defb  0,  0, 1          ; top-left     → right
        defb  0, 31, 2          ; top-right    → down
        defb 23, 31, 3          ; bottom-right → left
        defb 23,  0, 0          ; bottom-left  → up
        defb 17,  0, 1          ; inner BL     → right
        defb 17, 29, 0          ; inner BR     → up
        defb 11, 29, 3          ; inner TR     → left
        defb 11,  0, 0          ; inner TL     → up (continue up left edge)

ts_buf_row: defs 64, 0
ts_buf_col: defs 64, 0

snake_row:  defs 256, 0
snake_col:  defs 256, 0
