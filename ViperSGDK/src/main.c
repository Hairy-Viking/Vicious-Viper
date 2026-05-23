#include <genesis.h>
#include "../res/viper_tiles.h"

/* 256-wide = exactly 32 columns. 28 Genesis rows; game uses 24, centred. */
#define COLS      32
#define ROWS      24
#define VROW_OFF  2
#define VROW(r)   ((r) + VROW_OFF)

#define VIPER_VRAM_BASE  TILE_USER_INDEX
#define VIPER_ATTR(idx)  TILE_ATTR_FULL(PAL0, FALSE, FALSE, FALSE, (VIPER_VRAM_BASE + (idx)))

/* Cell values — match MSX char codes */
#define CELL_EMPTY  32
#define CELL_BODY   101
#define CELL_WALL   106

/* Snake buffer */
#define SNAKE_MAX  750

typedef struct { u8 col; u8 row; } Pos;

/* Directions: 1=up 2=left 3=down 4=right */
#define DIR_UP    1
#define DIR_LEFT  2
#define DIR_DOWN  3
#define DIR_RIGHT 4

static const s8 DC[5] = {0,  0, -1, 0, 1};
static const s8 DR[5] = {0, -1,  0, 1, 0};

static const u8 FOOD_CH[5] = {0, 102, 103, 104, 105};

/* -------------------------------------------------------------------------
 * Game state
 * ------------------------------------------------------------------------- */
typedef enum { STATE_TITLE, STATE_PLAYING, STATE_EATING, STATE_DYING, STATE_GAMEOVER } GameState;
static GameState state;

/* -------------------------------------------------------------------------
 * Shared snake variables (reused for both title animation and gameplay)
 * ------------------------------------------------------------------------- */
static u8   grid[ROWS][COLS];

static Pos  sbuf[SNAKE_MAX];
static u16  shead, stail, sgrow;
static u8   hcol, hrow, cur_dir, nxt_dir;

static u16  score, hiscore;
static s16  sp;
static u8   food_col, food_row, food_level;
static u16  move_timer;
static u16  dying_no, dying_timer, gameover_timer;
static u8   eat_counter, eat_timer;
static u8   snd_timer;
static bool dir_held;

/* Title-specific */
static u16  title_na;       /* NA% — limits occasional grow events */
static u16  prev_joy;       /* for fresh-press detection            */

/* -------------------------------------------------------------------------
 * Title screen waypoints (BASIC lines 250-255, converted to col/row)
 * Direction change fires when the head ARRIVES at that cell.
 * ------------------------------------------------------------------------- */
typedef struct { u8 col; u8 row; u8 new_dir; } Waypoint;

static const Waypoint TITLE_WP[] = {
    { 0,  0, DIR_RIGHT},   /* row  0, col  0 → right (outer top-left)   */
    {31,  0, DIR_DOWN },   /* row  0, col 31 → down  (outer top-right)  */
    {31, 23, DIR_LEFT },   /* row 23, col 31 → left  (outer bot-right)  */
    { 0, 23, DIR_UP   },   /* row 23, col  0 → up    (outer bot-left)   */
    { 0, 17, DIR_RIGHT},   /* row 17, col  0 → right (inner detour)     */
    {29, 17, DIR_UP   },   /* row 17, col 29 → up                       */
    {29, 11, DIR_LEFT },   /* row 11, col 29 → left                     */
    { 0, 11, DIR_UP   },   /* row 11, col  0 → up (rejoin outer left)   */
    {0xFF, 0xFF, 0    },   /* sentinel                                   */
};

/* -------------------------------------------------------------------------
 * VDP helpers
 * ------------------------------------------------------------------------- */
static u16 char_to_entry(u8 ch) {
    if (ch >= 97 && ch <= 115)
        return VIPER_ATTR(VIPER_CHAR_TO_TILE(ch));
    if (ch < 128 && viper_font_tile[ch])
        return VIPER_ATTR(viper_font_tile[ch]);
    return VIPER_ATTR(VIPER_TILE_BLANK);
}

static void vdp_put(u16 col, u16 row, u8 ch) {
    u16 e = char_to_entry(ch);
    VDP_setTileMapDataRect(BG_A, &e, col, row, 1, 1, 1, DMA);
}

static void vdp_print(u16 col, u16 row, const char *s) {
    u16 buf[COLS]; u16 n = 0;
    while (*s && col + n < COLS) { buf[n] = char_to_entry((u8)*s++); n++; }
    VDP_setTileMapDataRect(BG_A, buf, col, row, n, 1, n, DMA);
}

static void vdp_fill(u16 col, u16 row, u8 ch, u16 count) {
    u16 buf[COLS]; u16 e = char_to_entry(ch);
    for (u16 i = 0; i < count; i++) buf[i] = e;
    VDP_setTileMapDataRect(BG_A, buf, col, row, count, 1, count, DMA);
}

/* -------------------------------------------------------------------------
 * Grid
 * ------------------------------------------------------------------------- */
static void grid_set(u8 col, u8 row, u8 ch) {
    grid[row][col] = ch;
    vdp_put(col, VROW(row), ch);
}

/* -------------------------------------------------------------------------
 * Score display
 * ------------------------------------------------------------------------- */
static void print_num(u16 col, u16 row, u16 val) {
    char buf[8]; s16 i = 7;
    buf[i] = '\0';
    if (val == 0) { buf[--i] = '0'; }
    else { while (val > 0) { buf[--i] = '0' + (val % 10); val /= 10; } }
    vdp_fill(col, row, CELL_EMPTY, 5);
    vdp_print(col, row, buf + i);
}

static void update_score(void) {
    if (score > hiscore) hiscore = score;
    print_num(7,  VROW(0), score);
    print_num(26, VROW(0), hiscore);
}

/* -------------------------------------------------------------------------
 * Board layout (game only — title screen has its own clear layout)
 * ------------------------------------------------------------------------- */
static void draw_board(void) {
    VDP_clearPlane(BG_A, TRUE);
    vdp_print(1,  VROW(0), "SCORE:      op  HI-SCORE:");
    vdp_print(13, VROW(1), "qr");
    vdp_fill(0, VROW(2),  CELL_WALL, COLS);
    vdp_fill(0, VROW(23), CELL_WALL, COLS);
    for (u16 r = 3; r <= 22; r++) {
        vdp_put(0,        VROW(r), CELL_WALL);
        vdp_put(COLS - 1, VROW(r), CELL_WALL);
    }
}

static void init_grid_game(void) {
    for (u8 r = 0; r < ROWS; r++)
        for (u8 c = 0; c < COLS; c++)
            grid[r][c] = CELL_EMPTY;
    for (u8 c = 0; c < COLS; c++) {
        grid[2][c]  = CELL_WALL;
        grid[23][c] = CELL_WALL;
    }
    for (u8 r = 3; r <= 22; r++) {
        grid[r][0]        = CELL_WALL;
        grid[r][COLS - 1] = CELL_WALL;
    }
}

/* -------------------------------------------------------------------------
 * Food
 * ------------------------------------------------------------------------- */
static void spawn_food(void) {
    u8 c, r;
    do {
        u16 idx = random() % 600;
        c = 1 + (u8)(idx % 30);
        r = 3 + (u8)(idx / 30);
    } while (grid[r][c] != CELL_EMPTY);
    food_level = (u8)(random() % 4) + 1;
    food_col   = c;
    food_row   = r;
    grid_set(c, r, FOOD_CH[food_level]);
}

/* -------------------------------------------------------------------------
 * Title screen
 * ------------------------------------------------------------------------- */
static void init_title(void) {
    state = STATE_TITLE;
    VDP_clearPlane(BG_A, TRUE);

    /* Title text — mirrors BASIC lines 210-230.
       Custom chars f/g/h/i (102-105) render inline via char_to_entry. */
    vdp_print(5,  VROW(2),  "op  VICIOUS VIPER  op");
    vdp_print(3,  VROW(3),  "s qr");
    vdp_print(24, VROW(3),  "qr s");
    vdp_print(5,  VROW(5),  "GUIDE THE SNAKE'S HEAD");
    vdp_print(2,  VROW(7),  "TOWARDS THE FOOD FOR POINTS");
    vdp_print(3,  VROW(9),  "f:10   g:20   h:30   i:40");
    vdp_print(2,  VROW(13), "DON'T HIT YOURSELF OR THE");
    vdp_print(6,  VROW(15), "SURROUNDING FENCE!");
    vdp_print(4,  VROW(19), "PRESS START OR FIRE BUTTON");
    vdp_print(10, VROW(21), "TO START");

    /* Title snake — mirrors BASIC line 200.
       Body at row 0 col 0, head at col 1, heading right.
       NM=10 so it grows to 10 cells before tail starts erasing. */
    for (u16 i = 0; i < SNAKE_MAX; i++) { sbuf[i].col = 0; sbuf[i].row = 0; }
    shead = 0; stail = 0;
    sgrow = 10;
    title_na = 10;
    cur_dir = DIR_RIGHT; nxt_dir = DIR_RIGHT;
    hcol = 1; hrow = 0;
    sbuf[shead].col = 0; sbuf[shead].row = 0;
    shead = (shead + 1) % SNAKE_MAX;
    vdp_put(0, VROW(0), CELL_BODY);
    vdp_put(1, VROW(0), (u8)(96 + DIR_RIGHT));

    move_timer = 0;
    prev_joy   = 0xFFFF;
    PSG_setEnvelope(0, PSG_ENVELOPE_MIN);
    snd_timer  = 0;
}

static void step_title(void) {
    /* Check waypoints BEFORE moving (matches BASIC lines 250-255) */
    for (u16 i = 0; TITLE_WP[i].col != 0xFF; i++) {
        if (hcol == TITLE_WP[i].col && hrow == TITLE_WP[i].row) {
            cur_dir = TITLE_WP[i].new_dir;
            break;
        }
    }

    /* Store head in buffer */
    sbuf[shead].col = hcol;
    sbuf[shead].row = hrow;
    shead = (shead + 1) % SNAKE_MAX;

    /* Erase or grow tail — stail only advances when NOT growing */
    if (sgrow > 0) {
        sgrow--;
    } else {
        Pos t = sbuf[stail];
        stail = (stail + 1) % SNAKE_MAX;
        vdp_put(t.col, VROW(t.row), CELL_EMPTY);
    }

    /* Old head → body */
    vdp_put(hcol, VROW(hrow), CELL_BODY);

    /* Move head */
    hcol = (u8)((s16)hcol + DC[cur_dir]);
    hrow = (u8)((s16)hrow + DR[cur_dir]);
    vdp_put(hcol, VROW(hrow), (u8)(96 + cur_dir));

    /* Occasionally grow snake — 10% per step, capped at 90 steps (BASIC NA%/NM%) */
    if ((random() % 100) < 10 && title_na < 90) {
        sgrow = 5;
    }
    title_na++;
}

/* -------------------------------------------------------------------------
 * YM2612 helpers — channel 1 (part 0, ch index 0) for death sweep.
 * Single carrier (op4), ops 1/3/2 silenced → near-pure sine wave.
 * Algorithm 7: all ops are carriers, but only op4 has audible TL.
 * ------------------------------------------------------------------------- */

/* -------------------------------------------------------------------------
 * Game snake and step
 * ------------------------------------------------------------------------- */
static void init_snake(void) {
    for (u16 i = 0; i < SNAKE_MAX; i++) { sbuf[i].col = 0; sbuf[i].row = 0; }
    shead = 0; stail = 0; sgrow = 0;
    cur_dir = DIR_RIGHT; nxt_dir = DIR_RIGHT;
    hcol = 17; hrow = 8;
    sbuf[shead].col = 16; sbuf[shead].row = 8;
    shead = (shead + 1) % SNAKE_MAX;
    grid_set(16, 8, CELL_BODY);
    grid_set(17, 8, (u8)(96 + DIR_RIGHT));
}

static u16 move_delay(void) {
    return (u16)(sp / 6) + 2;
}

static void game_step(void) {
    u8 diff = (nxt_dir > cur_dir) ? nxt_dir - cur_dir : cur_dir - nxt_dir;
    if (diff != 2) cur_dir = nxt_dir;

    /* Movement blip — only when a direction is held, matches BASIC IF STICK<>0 */
    if (dir_held) {
        PSG_setTone(0, (u16)((random() % 200) + 20));
        PSG_setEnvelope(0, PSG_ENVELOPE_MAX);
        snd_timer = 2;
    }

    sbuf[shead].col = hcol;
    sbuf[shead].row = hrow;
    shead = (shead + 1) % SNAKE_MAX;

    if (sgrow > 0) {
        sgrow--;
    } else {
        Pos t = sbuf[stail];
        stail = (stail + 1) % SNAKE_MAX;
        grid_set(t.col, t.row, CELL_EMPTY);
    }

    grid_set(hcol, hrow, CELL_BODY);

    u8 nc   = (u8)((s16)hcol + DC[cur_dir]);
    u8 nr   = (u8)((s16)hrow + DR[cur_dir]);
    u8 cell = grid[nr][nc];

    if (cell == FOOD_CH[food_level]) {
        hcol = nc; hrow = nr;
        grid_set(hcol, hrow, (u8)(96 + cur_dir));
        eat_counter = (u8)(food_level * 10);
        eat_timer   = 3;
        snd_timer   = 0;
        state       = STATE_EATING;
        PSG_setEnvelope(0, PSG_ENVELOPE_MAX);
    } else if (cell != CELL_EMPTY) {
        hcol = nc; hrow = nr;
        vdp_put(hcol, VROW(hrow), (u8)(96 + cur_dir));
        PSG_setEnvelope(0, PSG_ENVELOPE_MIN);
        snd_timer   = 0;
        state       = STATE_DYING;
        dying_no    = 660;
        dying_timer = 0;
    } else {
        if ((random() % 100) < 3) {
            if (food_level > 1) {
                food_level--;
                grid_set(food_col, food_row, FOOD_CH[food_level]);
            } else {
                grid_set(food_col, food_row, CELL_EMPTY);
                spawn_food();
            }
        }
        hcol = nc; hrow = nr;
        grid_set(hcol, hrow, (u8)(96 + cur_dir));
    }
}

/* -------------------------------------------------------------------------
 * Eat animation (BASIC line 4000)
 * FOR I%=I1%*10 TO 2 STEP-2: flash head k-n, random ascending tone, SC+=2
 * ------------------------------------------------------------------------- */
static void step_eating(void) {
    /* Flash head through chars k/l/m/n (107-110) */
    vdp_put(hcol, VROW(hrow), (u8)(107 + (u8)(random() % 4)));

    /* Random-pitch sound — period shrinks as eat_counter falls → rising pitch */
    u16 period = (u16)(random() % ((u16)eat_counter * 5 + 1)) + 1;
    if (period > 1023) period = 1023;
    PSG_setTone(0, period);

    score += 2;
    update_score();

    eat_counter -= 2;
    if (eat_counter == 0) {
        PSG_setEnvelope(0, PSG_ENVELOPE_MIN);
        sgrow = (u8)(food_level * 2);
        sp    = 25 - (s16)(score / 50);
        if (sp < 0) sp = 0;
        spawn_food();
        vdp_put(hcol, VROW(hrow), (u8)(96 + cur_dir));  /* restore head */
        state      = STATE_PLAYING;
        move_timer = move_delay();
    }
}

/* -------------------------------------------------------------------------
 * Death animation (BASIC line 2035)
 * dying_no counts 660→2 (330 steps), cycling head char, unwinding tail.
 * ------------------------------------------------------------------------- */
static void step_dying(void) {
    /* Death sweep — mirrors BASIC SOUND 0/1, NO% MOD 256.
       When the formula lands in the clamped low zone, flutter with
       random pitches so it chatters instead of droning. */
    u8  v      = (u8)(dying_no % 256);
    u16 period = (u16)v + ((u16)(v & 0x0F) << 8);
    if (period == 0) period = 1;
    if (period > 1023) period = (u16)(random() % 400) + 624;
    PSG_setTone(0, period);
    PSG_setEnvelope(0, PSG_ENVELOPE_MAX);
    dying_timer = 2;

    vdp_put(hcol, VROW(hrow), (u8)(97 + (dying_no % 4)));

    if (stail != shead) {
        Pos t = sbuf[stail];
        stail = (stail + 1) % SNAKE_MAX;
        grid_set(t.col, t.row, CELL_EMPTY);
    }

    dying_no -= 1;
    if (dying_no == 0 || stail == shead) {
        /* GAME OVER box — 'm' (109) border, rows 10-14, cols 10-22 */
        for (u16 c = 10; c <= 22; c++) {
            grid_set(c, 10, 109);
            grid_set(c, 14, 109);
        }
        for (u16 r = 11; r <= 13; r++) {
            grid_set(10, r, 109);
            grid_set(22, r, 109);
            for (u16 c = 11; c <= 21; c++)
                grid_set(c, r, CELL_EMPTY);
        }
        vdp_print(12, VROW(12), "GAME OVER");
        /* BEEP — brief high tone matching BASIC line 2040 */
        PSG_setFrequency(0, 1200);
        PSG_setEnvelope(0, PSG_ENVELOPE_MAX);
        snd_timer      = 4;
        state          = STATE_GAMEOVER;
        gameover_timer = 180;
    }
}

/* -------------------------------------------------------------------------
 * Init game (called from title on button press)
 * ------------------------------------------------------------------------- */
static void init_game(void) {
    state = STATE_PLAYING;
    score = 0; sp = 25;
    init_grid_game();
    draw_board();
    update_score();
    init_snake();
    spawn_food();
    move_timer = 0;
    nxt_dir    = DIR_RIGHT;
}

/* -------------------------------------------------------------------------
 * Input
 * ------------------------------------------------------------------------- */
static void read_input(void) {
    u16 joy = JOY_readJoypad(JOY_1);

    if (state == STATE_TITLE) {
        u16 pressed = joy & ~prev_joy;
        if (pressed & (BUTTON_A | BUTTON_B | BUTTON_C | BUTTON_START))
            init_game();
    } else if (state == STATE_PLAYING) {
        if      (joy & BUTTON_UP)    { nxt_dir = DIR_UP;    dir_held = TRUE; }
        else if (joy & BUTTON_DOWN)  { nxt_dir = DIR_DOWN;  dir_held = TRUE; }
        else if (joy & BUTTON_LEFT)  { nxt_dir = DIR_LEFT;  dir_held = TRUE; }
        else if (joy & BUTTON_RIGHT) { nxt_dir = DIR_RIGHT; dir_held = TRUE; }
        else                           dir_held = FALSE;
    } else if (state == STATE_GAMEOVER) {
        u16 pressed = joy & ~prev_joy;
        if (pressed & (BUTTON_A | BUTTON_B | BUTTON_C | BUTTON_START))
            init_title();
    }

    prev_joy = joy;
}

/* -------------------------------------------------------------------------
 * Entry point
 * ------------------------------------------------------------------------- */
int main(bool hardReset) {
    VDP_setScreenWidth256();
    VDP_setScreenHeight224();

    PAL_setPalette(PAL0, viper_palette, DMA);
    VDP_loadTileData((const u32 *)viper_tiles, VIPER_VRAM_BASE, VIPER_TOTAL_TILES, DMA);

    JOY_init();
    PSG_reset();
    hiscore = 0;

    init_title();

    while (1) {
        read_input();

        if (state == STATE_TITLE) {
            if (move_timer == 0) {
                step_title();
                move_timer = 3;
            } else {
                move_timer--;
            }
        } else if (state == STATE_PLAYING) {
            if (move_timer == 0) {
                game_step();
                move_timer = move_delay();
            } else {
                move_timer--;
            }
        } else if (state == STATE_EATING) {
            if (eat_timer == 0) {
                step_eating();
                eat_timer = 3;
            } else {
                eat_timer--;
            }
        } else if (state == STATE_DYING) {
            if (dying_timer == 0) {
                step_dying();   /* step_dying sets dying_timer itself */
            } else {
                dying_timer--;
            }
        } else if (state == STATE_GAMEOVER) {
            if (gameover_timer > 0) {
                gameover_timer--;
            } else {
                init_title();
            }
        }

        if (state != STATE_DYING && state != STATE_EATING && snd_timer > 0) {
            if (--snd_timer == 0)
                PSG_setEnvelope(0, PSG_ENVELOPE_MIN);
        }

        SYS_doVBlankProcess();
    }

    return 0;
}
