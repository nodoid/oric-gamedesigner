#!/usr/bin/env bash
# Wraps the assembled designer into an autoloading Oric TAP.
#
# A TAP is the decoded byte stream the ROM loader sees: three $16 leader
# bytes, a $24 sync, a 9-byte header, the NUL-terminated name and the data.
# The header is: 0,0, type ($80 = memory block), autorun ($C7), end address
# big endian, start address big endian, 0.
set -euo pipefail

bin=${1:-build/designer/designer.bin}
out=${2:-build/designer/designer.tap}
start=1280                      # $0500
size=$(wc -c < "$bin" | tr -d ' ')
end=$((start + size - 1))

byte() { printf "\\$(printf '%03o' "$1")"; }

{
  byte 0x16; byte 0x16; byte 0x16; byte 0x24     # leader and sync
  byte 0; byte 0; byte 0x80; byte 0xc7           # memory block, autorun
  byte $(( (end >> 8) & 0xff )); byte $(( end & 0xff ))
  byte $(( (start >> 8) & 0xff )); byte $(( start & 0xff ))
  byte 0
  printf 'DESIGNER'; byte 0
  cat "$bin"
} > "$out"

echo "designer.tap: $size bytes of code at \$0500"
