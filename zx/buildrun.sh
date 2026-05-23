#!/bin/bash
set -e
cd "$(dirname "$0")"
pasmo --bin main.asm viper.bin
python3 mksna.py
python3 mktap.py
fuse --machine 48 viper.sna
