# Builds an Oricutron/Euphoric "MFM_DISK" image from a byte dump of the boot
# sector followed by the designer image:
#
#   cat boot.bin designer.bin | od -An -v -tu1 | awk -v imglen=N -f tools/mkdsk.awk
#
# Layout: track 0 sector 1 is the SEDORIC header the boot EPROM checks, sector 2
# the boot sector, sector 3 the DOS directory blob; track 4 sector 1 is the
# design header (length + "DSGN") and sectors 2.. hold the image, wrapping to
# the next track after sector 17, matching what the designer writes itself.
#
# The container stores the decoded byte stream (A1 syncs, FE ID records, FB data
# marks, CRCs) rather than MFM cells, which is what Oricutron scans for.

function xor16(a, b) {
  return xn[int(a / 4096), int(b / 4096)] * 4096 \
       + xn[int(a / 256) % 16, int(b / 256) % 16] * 256 \
       + xn[int(a / 16) % 16, int(b / 16) % 16] * 16 \
       + xn[a % 16, b % 16]
}

function xor8(a, b) {
  return xn[int(a / 16), int(b / 16)] * 16 + xn[a % 16, b % 16]
}

function crc_init() { crc = 65535 }

function crc_add(byte) {
  crc = xor16((crc * 256) % 65536, crctbl[xor8(int(crc / 256), byte)])
}

# emit without touching the CRC
function put(byte) { printf "%c", byte }

# emit and include in the running CRC
function putc(byte) { crc_add(byte); printf "%c", byte }

function putcrc() { put(int(crc / 256)); put(crc % 256) }

function sector_index(t, s) {
  if (t == 4 && s >= 2) return s - 2
  if (t >= 5) return 16 + (t - 5) * 17 + (s - 1)
  return -1
}

function load_sector(t, s,   i, idx, base) {
  for (i = 0; i < SIZE; i++) sec[i] = 0
  if (t == 0 && s == 1) {
    for (i = 0; i < 64; i++) sec[i] = sec1[i]
  } else if (t == 0 && s == 2) {
    for (i = 0; i < SIZE; i++) sec[i] = raw[i + 1]
  } else if (t == 0 && s == 3) {
    for (i = 0; i < 32; i++) sec[i] = sys[i]
  } else if (t == 4 && s == 1) {
    sec[0] = imglen % 256
    sec[1] = int(imglen / 256) % 256
    sec[2] = 68; sec[3] = 83; sec[4] = 71; sec[5] = 78      # "DSGN"
  } else {
    idx = sector_index(t, s)
    if (idx >= 0) {
      base = 257 + idx * SIZE
      for (i = 0; i < SIZE && idx * SIZE + i < imglen; i++) sec[i] = raw[base + i]
    }
  }
}

function write_header(   i) {
  split("77 70 77 95 68 73 83 75", m, " ")          # "MFM_DISK"
  for (i = 1; i <= 8; i++) put(m[i] + 0)
  put(1); put(0); put(0); put(0)                    # sides
  put(TRACKS); put(0); put(0); put(0)               # tracks
  put(1); put(0); put(0); put(0)                    # geometry
  for (i = 20; i < 256; i++) put(78)                # filler, as Oricutron writes it
}

function write_sector(t, s,   i) {
  for (i = 0; i < 40; i++) put(78)
  for (i = 0; i < 12; i++) put(0)
  crc_init()
  putc(161); putc(161); putc(161); putc(254)        # A1 A1 A1 FE
  putc(t); putc(0); putc(s); putc(1)
  putcrc()
  for (i = 0; i < 22; i++) put(78)
  for (i = 0; i < 12; i++) put(0)
  load_sector(t, s)
  crc_init()
  putc(161); putc(161); putc(161); putc(251)        # A1 A1 A1 FB
  for (i = 0; i < 256; i++) putc(sec[i])
  putcrc()
}

BEGIN {
  SECTORS = 17; SIZE = 256; TRACKS = 42; TRACK_BYTES = 6400
  SECTOR_BYTES = 40 + 12 + 8 + 2 + 22 + 12 + 4 + 256 + 2

  for (i = 0; i < 16; i++)
    for (j = 0; j < 16; j++) {
      v = 0; p = 1; a = i; b = j
      for (k = 0; k < 4; k++) {
        if ((a % 2) != (b % 2)) v += p
        a = int(a / 2); b = int(b / 2); p *= 2
      }
      xn[i, j] = v
    }

  for (n = 0; n < 256; n++) {
    c = n * 256
    for (k = 0; k < 8; k++) {
      hi = (c >= 32768)
      c = (c * 2) % 65536
      if (hi) c = xor16(c, 4129)                 # 0x1021
    }
    crctbl[n] = c
  }

  # 64-byte sector 1 header: jmp, padding, drive/length fields, "SEDORIC "
  split("76 0 4 0 0 0 0 0 32 32 32 32 32 32 32 32 0 0 3 0 0 0 1 0 83 69 68 79 82 73 67 32", one, " ")
  for (i = 1; i <= 32; i++) sec1[i - 1] = one[i] + 0
  for (i = 32; i < 64; i++) sec1[i] = 32

  # 32-byte DOS system/directory blob
  split("0 0 2 83 89 83 84 69 77 68 79 83 1 0 2 0 2 0 0 66 79 79 84 85 80 67 79 77 0 0 0 0", dirblob, " ")
  for (i = 1; i <= 32; i++) sys[i - 1] = dirblob[i] + 0
}

{ for (i = 1; i <= NF; i++) raw[++nraw] = $i + 0 }

END {
  write_header()
  for (t = 0; t < TRACKS; t++) {
    for (s = 1; s <= SECTORS; s++) write_sector(t, s)
    for (i = SECTORS * SECTOR_BYTES; i < TRACK_BYTES; i++) put(78)
  }
}
