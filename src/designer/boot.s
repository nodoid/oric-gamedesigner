; ---------------------------------------------------------------------------
; Microdisc boot sector for an exported designer disk.
;
; The Microdisc EPROM loads track 0 sector 2 and starts executing it 23 bytes
; in. The load address is not fixed (it differs between machines), so every
; transfer below is relative: branches only, no absolute code address is ever
; jumped to. The only absolute values are the FDC ports, the zero page and the
; final jmp $0500.
;
; The image length is known when the disk is built, so the number of sectors
; comes in as IMG_SECTORS (see tools/build-designer.sh) instead of being read
; from the header sector. The data sits at track 4 sector 2 onwards, wrapping
; to the next track after sector 17, exactly as the designer writes it.
;
; FDC ports: $0310 command/status, $0311 track, $0312 sector, $0313 data,
; $0314 control latch, $0318 DRQ (bit 7 clear = a byte is ready).
; ---------------------------------------------------------------------------
.setcpu "6502"

.segment "BOOT"

.org $0400

; The 23-byte header the Microdisc EPROM expects in front of the boot code
; (the same values OSDK's FloppyBuilder boot sector uses).
        .byte $00,$00,$FF,$00,$D0,$9F,$D0,$9F,$02,$B9,$01,$00,$FF,$00
        .byte $00,$B9,$E4,$B9,$00,$00,$E6,$12,$00

DT = 4
DS = 1

; Read the sector in $02/$03 to ($00),Y, waiting for the controller before
; every byte, and leave $01 pointing at the next page. If the FDC never
; answers, $09 is set and the caller stops. The branch to the end of the macro
; is relative, so the code runs wherever it was loaded.
.macro READ_SECTOR
        .local waitbusy, tracked, waitbyte, poll, got, done
        lda $02
        cmp $0311               ; already on the right track?
        beq tracked
        lda $02
        sta $0313               ; a seek takes the track in the data register
        lda #$1f
        sta $0310
        ldx #0
waitbusy:
        lda $0310
        and #$01
        beq tracked
        dex
        bne waitbusy
tracked:
        lda $03
        sta $0312
        lda #$80                ; read sector
        sta $0310
        ldy #0
waitbyte:
        lda #$ff
        sta $08
poll:
        lda $0318
        bpl got
        dec $08
        bne poll
        lda #$ff
        sta $09
        bne done
got:
        lda $0313
        sta ($00),y
        iny
        bne waitbyte
        inc $01
done:
.endmacro

entry:
        sei
        lda #%10000100          ; drive A, side 0, controller selected
        sta $0314
        lda #$00
        sta $00
        lda #$05
        sta $01                 ; destination = $0500
        lda #DT
        sta $02
        lda #(DS+1)
        sta $03
        lda #IMG_SECTORS
        sta $05
        lda #$00
        sta $09                 ; set if the controller fails
read:
        READ_SECTOR
        lda $09
        bne booted
        inc $03
        lda $03
        cmp #18
        bcc noskip
        lda #1
        sta $03
        inc $02
noskip:
        dec $05
        bne read
booted:
        lda #%10000010          ; boot EPROM off, BASIC ROM back in for CSAVE/CLOAD
        sta $0314
        jmp $0500

        .res 256 - (* - $0400), 0
