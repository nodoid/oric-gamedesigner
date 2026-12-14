#!/usr/bin/env bash
# Builds the native Oric designer, its disk boot sector and both media images.
# Host tooling is ca65/ld65 (cc65), the shell and awk: there is no JavaScript.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/designer

size() { wc -c < "$1" | tr -d ' '; }

# The three sample designs are generated from tools/mktemplates.awk.
LC_ALL=C awk -f tools/mktemplates.awk > build/designer/templates.inc

ca65 -t none -I src/designer -I build/designer -g -o build/designer/designer.o src/designer/designer.s
ld65 -C src/designer/designer.cfg -o build/designer/designer.bin \
     -Ln build/designer/designer.lbl build/designer/designer.o

# The header sector a save writes carries the image length and one checksum per
# 256-byte sector, both derived from enddata: a stale constant would make every
# disk unreadable, so check the linker's answer against the bytes it emitted.
LBL=build/designer/designer.lbl
addr() { awk -v s="$1" '$3==s {print $2; exit}' "$LBL"; }
START=$(( 16#$(addr ._start) ))
END=$(( 16#$(addr .enddata) ))
DH=$(( 16#$(addr .dhead_init) ))
LEN=$(( END - START ))
read -r B0 B1 <<< "$(dd if=build/designer/designer.bin bs=1 skip=$(( DH - START )) count=2 2>/dev/null | od -An -v -tu1)"
if [ "$B0" -ne $(( LEN & 255 )) ] || [ "$B1" -ne $(( LEN >> 8 )) ]; then
  printf 'header length $%02x%02x does not match enddata-_start = %d\n' "$B1" "$B0" "$LEN" >&2
  exit 1
fi
SECTORS=$(( (LEN + 255) / 256 ))
if [ "$SECTORS" -gt 128 ]; then
  echo "the header's sector table holds 128 entries, the image needs $SECTORS" >&2
  exit 1
fi
# A design lives in one of the two slots the source names, which must sit clear
# of the tracks the boot sector loads the program from and inside the image.
SLOT_A=$(awk '$1=="SLOT_A"{print $3; exit}' src/designer/designer.s)
SLOT_B=$(awk '$1=="SLOT_B"{print $3; exit}' src/designer/designer.s)
TRACKS=42
if [ "$SECTORS" -le 16 ]; then PROG_LAST=4; SLOT_SPAN=0
else PROG_LAST=$(( 4 + (SECTORS - 16 + 16) / 17 )); SLOT_SPAN=$(( (SECTORS - 16 + 16) / 17 )); fi
SLOTA_LAST=$(( SLOT_A + SLOT_SPAN ))
SLOTB_LAST=$(( SLOT_B + SLOT_SPAN ))
if [ "$PROG_LAST" -ge "$SLOT_A" ]; then
  echo "the program now runs to track $PROG_LAST, into slot A at $SLOT_A" >&2
  exit 1
fi
if [ "$SLOTA_LAST" -ge "$SLOT_B" ] || [ "$SLOTB_LAST" -ge "$TRACKS" ]; then
  echo "the slots reach track $SLOTA_LAST and $SLOTB_LAST: $SLOT_A and $SLOT_B must not overlap, and $TRACKS is the last track" >&2
  exit 1
fi
echo "header: $LEN bytes, $SECTORS sectors, table fits"
echo "slots: program to track $PROG_LAST, A $SLOT_A-$SLOTA_LAST, B $SLOT_B-$SLOTB_LAST"

# src/designer/font.bin is a source file: the 1024-byte charset the app installs.
bash tools/mktap.sh build/designer/designer.bin build/designer/designer.tap

# The boot sector loads a whole number of sectors, so tell it how many.
IMG_SECTORS=$(( ( $(size build/designer/designer.bin) + 255 ) / 256 ))
ca65 -t none -D IMG_SECTORS=$IMG_SECTORS -o build/designer/boot.o src/designer/boot.s
ld65 -C src/designer/boot.cfg -o build/designer/boot.bin build/designer/boot.o
[ "$(size build/designer/boot.bin)" -eq 256 ] || {
  echo "boot.bin must be exactly 256 bytes" >&2
  exit 1
}

# mkdsk.awk builds the MFM_DISK image from a byte dump of boot.bin + the image.
LC_ALL=C cat build/designer/boot.bin build/designer/designer.bin \
  | LC_ALL=C od -An -v -tu1 \
  | LC_ALL=C awk -v imglen="$(size build/designer/designer.bin)" -f tools/mkdsk.awk \
  > build/designer/designer.dsk

# One tape per sample game: DEMO_GAME makes the image boot straight into it.
for g in 1 2 3; do
  case $g in
    1) name=maze ;;
    2) name=run ;;
    3) name=invade ;;
  esac
  ca65 -t none -I src/designer -I build/designer -D DEMO_GAME=$g \
       -o build/designer/demo$g.o src/designer/designer.s
  ld65 -C src/designer/designer.cfg -o build/designer/demo$g.bin build/designer/demo$g.o
  bash tools/mktap.sh build/designer/demo$g.bin build/designer/$name.tap
  echo "$name.tap: $(size build/designer/$name.tap) bytes, boots into game $g"
done

# A demo tape that boots into the script editor, so its screen can be captured
# without a keyboard.
ca65 -t none -I src/designer -I build/designer -D DEMO_GAME=4 \
     -o build/designer/demo4.o src/designer/designer.s
ld65 -C src/designer/designer.cfg -o build/designer/demo4.bin build/designer/demo4.o
bash tools/mktap.sh build/designer/demo4.bin build/designer/script.tap
echo "script.tap: $(size build/designer/script.tap) bytes, boots into the script editor"

# The same, with the invade sample's program loaded, for the editor screenshot.
ca65 -t none -I src/designer -I build/designer -D DEMO_GAME=5 \
     -o build/designer/demo5.o src/designer/designer.s
ld65 -C src/designer/designer.cfg -o build/designer/demo5.bin build/designer/demo5.o
bash tools/mktap.sh build/designer/demo5.bin build/designer/script-inv.tap
echo "script-inv.tap: $(size build/designer/script-inv.tap) bytes, editor with the invade program"

# The self test build drives the engines with a scripted key stream.
ca65 -t none -I src/designer -I build/designer -D AUTOTEST=1 \
     -o build/designer/autotest.o src/designer/designer.s
ld65 -C src/designer/designer.cfg -o build/designer/autotest.bin build/designer/autotest.o
bash tools/mktap.sh build/designer/autotest.bin build/designer/autotest.tap
echo "autotest.tap: $(size build/designer/autotest.tap) bytes, runs the scripted self test"

# The disk round trip needs the controller, and it writes over track 4, which is
# also where the boot sector reads the image from: it gets its own image. Boot
# this one with -k microdisc and expect SELF TEST / PASS.
ca65 -t none -I src/designer -I build/designer -D AUTOTEST=1 -D DISK_TEST=1 \
     -o build/designer/disktest.o src/designer/designer.s
ld65 -C src/designer/designer.cfg -o build/designer/disktest.bin build/designer/disktest.o
DISK_SECTORS=$(( ( $(size build/designer/disktest.bin) + 255 ) / 256 ))
ca65 -t none -D IMG_SECTORS=$DISK_SECTORS -o build/designer/bootdisk.o src/designer/boot.s
ld65 -C src/designer/boot.cfg -o build/designer/bootdisk.bin build/designer/bootdisk.o
LC_ALL=C cat build/designer/bootdisk.bin build/designer/disktest.bin \
  | LC_ALL=C od -An -v -tu1 \
  | LC_ALL=C awk -v imglen="$(size build/designer/disktest.bin)" -f tools/mkdsk.awk \
  > build/designer/disktest.dsk
echo "disktest.dsk: $(size build/designer/disktest.dsk) bytes, self test plus the save/load round trip"

# Two demo images that boot straight into the disk screens, so each can be seen
# without pressing a key: 6 lands on DISK SAVE, 7 saves first and then shows
# DISK LOAD. They write over track 4 too, so they get their own images.
for d in 6 7; do
  case $d in
    6) name=savedisk ;;
    7) name=loaddisk ;;
  esac
  ca65 -t none -I src/designer -I build/designer -D DEMO_GAME=$d \
       -o build/designer/demo$d.o src/designer/designer.s
  ld65 -C src/designer/designer.cfg -o build/designer/demo$d.bin build/designer/demo$d.o
  SECTORS=$(( ( $(size build/designer/demo$d.bin) + 255 ) / 256 ))
  ca65 -t none -D IMG_SECTORS=$SECTORS -o build/designer/boot$d.o src/designer/boot.s
  ld65 -C src/designer/boot.cfg -o build/designer/boot$d.bin build/designer/boot$d.o
  LC_ALL=C cat build/designer/boot$d.bin build/designer/demo$d.bin \
    | LC_ALL=C od -An -v -tu1 \
    | LC_ALL=C awk -v imglen="$(size build/designer/demo$d.bin)" -f tools/mkdsk.awk \
    > build/designer/$name.dsk
  echo "$name.dsk: $(size build/designer/$name.dsk) bytes, boots into a disk screen"
done

echo "designer.dsk: 42 tracks, image $(size build/designer/designer.bin) bytes at \$0500, boot sector on track 0 sector 2"
