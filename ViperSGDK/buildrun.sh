#!/bin/bash
# Usage: ./buildrun.sh        — NTSC (default)
#        ./buildrun.sh pal    — PAL 50 Hz
REGION=""
if [ "$1" = "pal" ]; then REGION="-r E"; fi

DEP_DIR=$SGDK_HELPER/.deps $SGDK_HELPER/sgdk-helper.sh rom \
    && /usr/games/blastem $REGION out/rom.bin
