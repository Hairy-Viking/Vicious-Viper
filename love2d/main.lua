-- MSX Vicious Viper — Love2D port
-- Step 3: game states, title screen, game board, snake loop

local chars = require("chars")
local font  = require("font")

local SCALE = 3
local COLS  = 32
local ROWS  = 24
local CELL  = 8
local VBASE = 0x1800

-- -------------------------------------------------------------------------
-- VRAM buffer
-- -------------------------------------------------------------------------
local vram = {}

local function initVram()
    for r = 0, ROWS-1 do
        vram[r] = {}
        for c = 0, COLS-1 do vram[r][c] = 32 end
    end
end

local function vpoke(addr, ch)
    local off = addr - VBASE
    local r   = math.floor(off / COLS)
    local c   = off % COLS
    if r >= 0 and r < ROWS and c >= 0 and c < COLS then
        vram[r][c] = ch
    end
end

local function vpeek(addr)
    local off = addr - VBASE
    local r   = math.floor(off / COLS)
    local c   = off % COLS
    if r >= 0 and r < ROWS and c >= 0 and c < COLS then
        return vram[r][c]
    end
    return 0
end

-- mirrors MSX LOCATE col,row + PRINT str
local function vprint(col, row, str)
    for i = 1, #str do
        local c = col + i - 1
        if c < COLS then vram[row][c] = str:byte(i) end
    end
end

-- -------------------------------------------------------------------------
-- Graphics — build one 8×8 Image from pattern + per-row MSX color bytes
-- -------------------------------------------------------------------------
local charImg = {}

local function buildCharImage(patternBytes, colorBytes)
    local idata = love.image.newImageData(CELL, CELL)
    for row = 0, 7 do
        local pat = patternBytes[row+1]
        local cb  = colorBytes[row+1]
        local fgI = math.floor(cb / 16)
        local bgI = cb % 16
        local fg  = chars.palette[fgI]
        local bg  = chars.palette[bgI]
        for bit = 0, 7 do
            local pixOn = (math.floor(pat / 2^bit) % 2) == 1
            local c = pixOn and fg or bg
            idata:setPixel(7-bit, row, c[1]/255, c[2]/255, c[3]/255, 1)
        end
    end
    return love.graphics.newImage(idata)
end

local function buildAsciiImage(patternBytes, colorByte)
    local rows = {}
    for i = 1, 8 do rows[i] = colorByte end
    return buildCharImage(patternBytes, rows)
end

local function drawCell(r, c)
    local ch  = vram[r][c]
    local sx  = c * CELL * SCALE
    local sy  = r * CELL * SCALE
    local img = charImg[ch]
    if img then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(img, sx, sy, 0, SCALE, SCALE)
    else
        love.graphics.setColor(0, 0, 0, 1)
        love.graphics.rectangle("fill", sx, sy, CELL*SCALE, CELL*SCALE)
    end
end

-- -------------------------------------------------------------------------
-- Game data
-- -------------------------------------------------------------------------
-- Direction offsets: 1=up, 2=left, 3=down, 4=right
local IP = {-32, -1, 32, 1}
-- Food char codes: f=102, g=103, h=104, i=105
local IB = {102, 103, 104, 105}

-- Snake circular buffer
local IS = {}      -- VRAM addresses, indices 1-750
local PU, DE       -- head pointer, tail pointer
local DI, ND       -- current direction, next direction
local CP           -- current head VRAM address
local NM           -- grow counter (tail erased only when NM==0)
local NA           -- title: counter used to occasionally shrink

-- Score / speed
local SC, HS, SP = 0, 0, 40

-- Food
local I1, I3       -- food level (1-4), food VRAM address

-- Title waypoints: when head reaches this VRAM address, change direction.
-- Checked BEFORE moving (matching BASIC lines 250-255 which run before 290).
local titleWaypoints = {
    [0x1800] = 4,   -- row  0, col  0  → right
    [0x181F] = 3,   -- row  0, col 31  → down
    [0x1AFF] = 2,   -- row 23, col 31  → left
    [0x1AE0] = 1,   -- row 23, col  0  → up
    [0x1A20] = 4,   -- row 17, col  0  → right   (inner loop)
    [0x1A3D] = 1,   -- row 17, col 29  → up
    [0x197D] = 2,   -- row 11, col 29  → left
    [0x1960] = 1,   -- row 11, col  0  → up
}

-- -------------------------------------------------------------------------
-- Score display
-- -------------------------------------------------------------------------
local function updateScore()
    if SC > HS then HS = SC end
    -- Clear number areas
    for c = 7,  12 do vram[0][c] = 32 end
    for c = 26, 31 do vram[0][c] = 32 end
    vprint(7,  0, tostring(SC))
    vprint(26, 0, tostring(HS))
end

-- -------------------------------------------------------------------------
-- Food spawning (BASIC line 3000)
-- RND(1)*638+97+&H1800 → play area cells excluding border columns
-- -------------------------------------------------------------------------
local function spawnFood()
    local addr
    local tries = 0
    repeat
        addr = math.random(0, 637) + 97 + VBASE
        tries = tries + 1
    until vpeek(addr) == 32 or tries > 2000
    I1 = math.random(1, 4)
    I3 = addr
    vpoke(I3, IB[I1])
end

-- -------------------------------------------------------------------------
-- STATE MACHINE
-- -------------------------------------------------------------------------
local STATE = "TITLE"

-- timers
local stepTimer   = 0
local gameoverWait = 0
local dyingNo     = 0   -- counts down from 660 during death (matches NO% in BASIC)

-- ---- TITLE SCREEN ----

local function initTitle()
    STATE = "TITLE"
    initVram()

    -- Initial snake (BASIC line 200)
    IS = {}; for i=1,750 do IS[i]=0 end
    DE = 1; PU = 2
    DI = 4; ND = 4    -- heading right
    NM = 10            -- start with 10-cell grow buffer
    NA = 10
    IS[1] = 0x1800
    CP    = 0x1801
    vpoke(CP,     100)   -- 'd' head right
    vpoke(CP - 1, 101)   -- 'e' body

    -- Title text (BASIC lines 210-230)
    -- "op  VICIOUS VIPER  op"  — 'o','p' are the 2×2 snake logo top-half
    vprint(5,  2,  "op  VICIOUS VIPER  op")
    -- "s qr" … "qr s"  — 's'=tail deco, 'qr'=logo bottom-half
    vprint(3,  3,  "s qr")
    vprint(24, 3,  "qr s")
    vprint(5,  5,  "GUIDE THE SNAKE'S HEAD")
    vprint(2,  7,  "TOWARDS THE FOOD FOR POINTS")
    -- food chars inline: f g h i are custom chars (codes 102-105)
    vprint(3,  9,  "f:10   g:20   h:30   i:40")
    vprint(2,  13, "DON'T HIT YOURSELF OR THE")
    vprint(6,  15, "SURROUNDING FENCE!")
    vprint(4,  19, "PRESS SPACE OR JOYSTICK")
    vprint(8,  21, "BUTTON TO START")

    stepTimer = 0.06
end

local function stepTitle()
    -- Direction waypoints checked BEFORE moving (matches BASIC line 250/255)
    local wp = titleWaypoints[CP]
    if wp then DI = wp end

    -- Advance buffer (BASIC line 260)
    IS[PU] = CP
    PU = (PU % 750) + 1
    if NM ~= 0 then
        NM = NM - 1
    else
        vpoke(IS[DE], 32)
        DE = (DE % 750) + 1
    end

    -- Move head (BASIC line 290)
    vpoke(CP, 101)
    CP = CP + IP[DI]
    vpoke(CP, 96 + DI)

    if math.random() < 0.1 and NA < 90 then NM = 1 end
    NA = NA + 1
end

-- ---- GAME BOARD + START ----

local function setupBoard()
    initVram()
    -- Top fence row 2, bottom fence row 23
    for c = 0, COLS-1 do
        vram[2][c]  = 106
        vram[23][c] = 106
    end
    -- Left/right walls rows 3-22 (loop matches BASIC FOR F%=3 TO 23 for the walls, but only rows 3-22 are interior; row 23 already all-j)
    for r = 3, 22 do
        vram[r][0]  = 106
        vram[r][31] = 106
    end
    -- Score bar (BASIC line 1030)
    vprint(1, 0, "SCORE:      op  HI-SCORE:")
    vprint(13, 1, "qr")
    SC = 0
    updateScore()
end

local function initGame()
    setupBoard()
    SP = 40
    NM = 0

    IS = {}; for i=1,750 do IS[i]=0 end
    DE = 1; PU = 2
    DI = 4; ND = 4
    IS[1] = 0x1910   -- row 8, col 16
    CP    = 0x1911   -- row 8, col 17
    vpoke(CP,     100)   -- 'd' head right
    vpoke(CP - 1, 101)   -- 'e' body

    spawnFood()
    STATE = "PLAYING"
    stepTimer = SP * 0.004 + 0.02
end

-- ---- GAME STEP ----

local function stepGame()
    -- Apply pending direction (can't reverse: |ND-DI| must not be 2)
    if math.abs(ND - DI) ~= 2 then DI = ND end

    -- Advance buffer
    IS[PU] = CP
    PU = (PU % 750) + 1
    if NM ~= 0 then
        NM = NM - 1
    else
        vpoke(IS[DE], 32)
        DE = (DE % 750) + 1
    end

    -- Peek at the cell the head is about to enter
    local nextAddr = CP + IP[DI]
    local cell     = vpeek(nextAddr)

    -- Mark old head position as body
    vpoke(CP, 101)
    CP = nextAddr

    if cell == IB[I1] then
        -- Eat food (BASIC line 4000 simplified — no sound yet)
        SC = SC + I1 * 10
        updateScore()
        NM = I1 * 2
        SP = math.max(0, 40 - math.floor(SC / 25))
        spawnFood()
        vpoke(CP, 96 + DI)
    elseif cell ~= 32 then
        -- Collision: wall or self (BASIC line 2000)
        vpoke(CP, 96 + DI)
        STATE   = "DYING"
        dyingNo = 660
        stepTimer = 0.02
    else
        -- Random food degradation (BASIC line 5000, RND<0.03)
        if math.random() < 0.03 then
            I1 = I1 - 1
            if I1 > 0 then
                vpoke(I3, IB[I1])
            else
                vpoke(I3, 32)
                spawnFood()
            end
        end
        vpoke(CP, 96 + DI)
    end
end

-- ---- DYING ANIMATION (BASIC line 2035) ----
-- NO% runs 660→2 (330 iters), cycling head char and erasing tail.

local function stepDying()
    vpoke(CP, 97 + (dyingNo % 4))   -- cycle head through 'a'-'d'

    -- Erase tail (guarded so we don't vpoke to address 0)
    local tailAddr = IS[DE]
    if tailAddr ~= 0 and tailAddr ~= CP - IP[DI] then
        vpoke(tailAddr, 32)
    end
    DE = (DE % 750) + 1

    dyingNo = dyingNo - 2
    if dyingNo <= 2 then
        -- Show GAME OVER box (BASIC line 2040)
        STATE = "GAMEOVER"
        gameoverWait = 0
        -- Box border with 'm' (109 = eat anim 3, expanding circle)
        for c = 10, 22 do vram[10][c] = 109; vram[14][c] = 109 end
        for r = 11, 13 do
            vram[r][10] = 109; vram[r][22] = 109
            for c = 11, 21 do vram[r][c] = 32 end
        end
        vprint(12, 12, "GAME OVER")
    end
end

-- -------------------------------------------------------------------------
-- love callbacks
-- -------------------------------------------------------------------------
function love.load()
    love.graphics.setDefaultFilter("nearest", "nearest")
    math.randomseed(os.time())

    -- Custom chars 'a'(97) – 's'(115)
    for i = 1, #chars.patterns do
        charImg[96 + i] = buildCharImage(chars.patterns[i], chars.colors[i])
    end
    -- MSX ROM font for standard ASCII
    for code, pat in pairs(font.patterns) do
        charImg[code] = buildAsciiImage(pat, font.defaultColor)
    end

    initTitle()
end

function love.update(dt)
    stepTimer = stepTimer - dt

    if STATE == "TITLE" then
        if stepTimer <= 0 then
            stepTimer = 0.06
            stepTitle()
        end

    elseif STATE == "PLAYING" then
        if stepTimer <= 0 then
            stepTimer = SP * 0.004 + 0.02
            stepGame()
        end

    elseif STATE == "DYING" then
        if stepTimer <= 0 then
            stepTimer = 0.02
            stepDying()
        end

    elseif STATE == "GAMEOVER" then
        gameoverWait = gameoverWait + dt
        if gameoverWait > 3.0 then
            initTitle()
        end
    end
end

function love.draw()
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 0, 0, COLS*CELL*SCALE, ROWS*CELL*SCALE)
    for r = 0, ROWS-1 do
        for c = 0, COLS-1 do
            drawCell(r, c)
        end
    end
end

function love.keypressed(key)
    if key == "escape" then
        love.event.quit()

    elseif STATE == "TITLE" then
        if key == "space" or key == "return" then
            initGame()
        end

    elseif STATE == "PLAYING" then
        if     key == "up"    or key == "w" then ND = 1
        elseif key == "left"  or key == "a" then ND = 2
        elseif key == "down"  or key == "s" then ND = 3
        elseif key == "right" or key == "d" then ND = 4
        end
    end
end
