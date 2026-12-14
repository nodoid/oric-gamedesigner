; ---------------------------------------------------------------------------
; ORIC GAME DESIGNER - runs on Oric-1 / Atmos / Stratos, text mode, 40x28.
; Boots at $0500 from tape or disk. Own charset copied to $B400; tiles live in
; charset slots 96..109 so the map can be shown and played with one character
; per tile. Sprite under edit is installed at slots 64..72 (3x3 cells).
; ---------------------------------------------------------------------------
.setcpu "6502"

SCREEN      = $BB80
CHARSET     = $B400
LASTLINE    = $BFB8      ; row 27: SCREEN + 27*40 bytes per text row

SPR_W       = 3          ; sprite is 3x3 cells of 6x8 pixels
SPR_H       = 3
SPR_COUNT   = 8
TIL_COUNT   = 14
LEVELS      = 3
MAP_W       = 32
MAP_H       = 15

; script rules: events, actions and the config slots the parser writes
.define EV_HIT   1
.define EV_PICK  2
.define EV_KILL  3
.define EV_CLEAR 4
.define AC_LIVES 1
.define AC_SCORE 2
.define AC_ADD   3
.define AC_CNT   $80     ; action | $80: the amount is a counter's value
.define AC_CADD  $90     ; $90 | n: add the amount to counter n
.define CFG_LIVES  0
.define CFG_LEVELS 1
.define CFG_SPEED  2
.define CFG_DIRS   3
.define CFG_JUMP   4
.define CFG_WALL   5
.define CFG_PICK   6
.define CFG_GOAL   7
.define CFG_RESW   8
.define CFG_RESH   9
.define CFG_COLL   10
.define CFG_SCROLL 11
.define CFG_SPEED2 12
.define CFG_PDIR   13
.define CFG_PSPD   16

SPAWN_MAX   = 3          ; extra enemies the script may place
MAXEN       = 4 + SPAWN_MAX   ; the four built-in ghosts plus the spawns
CNT_MAX     = 3          ; run-time counters the script may define
INV_N       = 15         ; the invade formation's invaders

.macro JCC target
    bcs :+
    jmp target
:
.endmacro

.macro JCS target
    bcc :+
    jmp target
:
.endmacro

.macro JIF target
    beq :+
    jmp target
:
.endmacro

.macro JNF target
    bne :+
    jmp target
:
.endmacro

.macro PTXT row, col, sym
    lda #row
    sta prow
    lda #col
    sta pcol
    lda #<sym
    sta src
    lda #>sym
    sta src+1
    jsr puts
.endmacro

.macro K row, bit
    lda #row
    ldx #bit
    jsr kchk
.endmacro

.segment "CODE"

; ------------------------------------------------------------------ start
_start:
    sei
    cld
    ldx #$ff
    txs
    lda #$1a                ; TEXT mode, 50 Hz
    sta $BFDF
    lda $026a               ; the ROM's blinking text cursor would redraw over
    and #$fe                ; the screens we paint, so switch it off
    sta $026a
    jsr copyfont
    jsr install_tiles
    jsr cls
    lda #1
    sta gametype
    lda #0
    sta test_mode           ; these live in RAM: do not trust the boot contents
    sta test_done
    sta sfx_timer
    sta map_off
    sta map_off+1
    sta cnt_cnt
    sta msg_t
    jsr script_init         ; the default rules program
    lda #AUTOTEST
    beq st_demo
    jmp run_tests
st_demo:
    lda demo_game
    beq st_boot
    cmp #4                  ; demo 4 boots into the script editor
    bcc st_demo2
    cmp #6                  ; demos 6 and 7 boot into the disk screens
    bcs st_disk
    jmp edit_script
st_demo2:
    lda demo_game           ; the template to load follows the game type
    sta gametype
    jsr load_template
    jsr install_tiles
    jmp play_test
st_disk:
    cmp #6
    bne st_dload
    jmp disk_save           ; 6: the save screen, without a key press
st_dload:
    jsr ds_write            ; 7: save first, so there is something to load
    jmp disk_load           ;    and then sit on the load screen
st_boot:
    lda bootflag
    beq st_menu
    jmp play_test
st_menu:
    jsr main_menu
    jmp _start

; ------------------------------------------------------------------ charset
copyfont:
    ldx #0
cf_l:
    lda font_data,x
    sta $B400,x
    lda font_data+256,x
    sta $B500,x
    lda font_data+512,x
    sta $B600,x
    lda font_data+768,x
    sta $B700,x
    inx
    bne cf_l
    ; a solid block in slot 127, used by the pixel editors
    ldx #0
cf_s:
    lda #$3f
    sta $B6F8,x
    inx
    cpx #8
    bne cf_s
    rts

install_tiles:              ; copy the tiles into charset slots 96..109
    ldx #0
it_l:
    lda til,x
    sta $B700,x
    inx
    cpx #(TIL_COUNT*8)
    bne it_l
    rts

install_sprite:             ; sprite sel_spr into charset slots 110..118
    lda sel_spr
    jsr spr_ptr            ; src = sprite base
    ldy #0
is_l:
    lda (src),y
    sta $B770,y
    iny
    cpy #(3*3*8)
    bne is_l
    rts

; sprite 1 into charset slots 119..127 (enemy graphic)
install_enemy:
    lda #1
    jsr spr_ptr
    ldy #0
ie_l:
    lda (src),y
    sta $B7B8,y
    iny
    cpy #(3*3*8)
    bne ie_l
    rts

; A = sprite index -> src = sprite base
spr_ptr:
    jsr mul72
    lda #<spr
    clc
    adc tmp
    sta src
    lda #>spr
    adc tmp+1
    sta src+1
    rts

; A * 72 -> tmp/tmp+1
mul72:
    sta tmp
    lda #0
    sta tmp+1
    asl tmp
    rol tmp+1               ; *2
    asl tmp
    rol tmp+1               ; *4
    asl tmp
    rol tmp+1               ; *8
    lda tmp
    sta tmp2
    lda tmp+1
    sta tmp3
    asl tmp
    rol tmp+1               ; *16
    asl tmp
    rol tmp+1               ; *32
    asl tmp
    rol tmp+1               ; *64
    lda tmp
    clc
    adc tmp2
    sta tmp
    lda tmp+1
    adc tmp3
    sta tmp+1               ; *64 + *8 = *72
    rts

; ------------------------------------------------------------------ screen
rowlo:  .repeat 28, i
        .if i = 27
        .byte <LASTLINE
        .else
        .byte <(SCREEN + i*40)
        .endif
        .endrepeat
rowhi:  .repeat 28, i
        .if i = 27
        .byte >LASTLINE
        .else
        .byte >(SCREEN + i*40)
        .endif
        .endrepeat

; A = row -> dst = row base
rowbase:
    tay
    lda rowlo,y
    sta dst
    lda rowhi,y
    sta dst+1
    rts

; A = row, X = column (0..37) -> dst = cell address
at:
    jsr rowbase
    txa
    clc
    adc dst
    sta dst
    bcc at1
    inc dst+1
at1:
    lda dst
    clc
    adc #2
    sta dst
    bcc at2
    inc dst+1
at2:
    rts

; src = string, prow/pcol = position
puts:
    lda prow
    ldx pcol
    jsr at
    ldy #0
pu_l:
    lda (src),y
    beq pu_d
    sta (dst),y
    iny
    bne pu_l
pu_d:
    rts

cls:
    ldx #0
cl_r:
    txa
    jsr rowbase
    ldy #0
    lda #7                  ; ink 7 (white)
    sta (dst),y
    iny
    lda #$10                ; paper 0 (black): Oric paper attributes are $10-$17
    sta (dst),y
    lda #32
cl_c:
    iny
    cpy #40
    beq cl_n
    sta (dst),y
    jmp cl_c
cl_n:
    inx
    cpx #28
    bne cl_r
    rts

; A = row, X = column, Y = character, count in tmp2
repchar:
    stx tmp                 ; column
    sty tmp3                ; char
    jsr at
    ldy #0
rc_l:
    cpy tmp2
    beq rc_d
    lda tmp3
    sta (dst),y
    iny
    bne rc_l
rc_d:
    rts

; ------------------------------------------------------------------ keyboard
colmask:
    .byte $fe,$fd,$fb,$f7,$ef,$df,$bf,$7f
bitmask:
    .repeat 8, i
    .byte 1 << i
    .endrepeat

; scan the matrix into keys[0..7]
scan:
    lda test_mode
    beq sc_real
    jmp scan_script
sc_real:
    lda #$0e
    sta $030f
    lda #$ff
    sta $030c
    lda #$dd
    sta $030c
    ldx #0
    lda #0
sc_cl:
    sta keys,x
    inx
    cpx #8
    bne sc_cl
    ldy #0
sc_row:
    sty tmp3
    lda $0300
    and #$f8
    sta tmp
    tya
    ora tmp
    sta $0300
    ldx #0
sc_col:
    lda colmask,x
    sta $030f
    lda #$fd
    sta $030c
    lda #$dd
    sta $030c
    lda $0300
    and #$08
    beq sc_n
    lda bitmask,x
    ldy tmp3
    ora keys,y
    sta keys,y
sc_n:
    inx
    cpx #8
    bne sc_col
    iny
    cpy #8
    bne sc_row
    rts

; test mode: one script byte per frame drives the key matrix
; 0 none, 1 up, 2 down, 3 left, 4 right, 5 space, $ff end of script
scan_script:
    ldx #0
ss_clr:
    lda #0
    sta keys,x
    inx
    cpx #8
    bne ss_clr
    ldy test_pos
    lda (test_ptr),y
    cmp #$ff
    bne ss_go
    rts
ss_go:
    inc test_pos
    cmp #1
    bne ss2
    lda #$08
    jmp ss_set
ss2:
    cmp #2
    bne ss3
    lda #$40
    jmp ss_set
ss3:
    cmp #3
    bne ss4
    lda #$20
    jmp ss_set
ss4:
    cmp #4
    bne ss5
    lda #$80
    jmp ss_set
ss5:
    cmp #5
    bne ss_out              ; 0 = no key this frame
    lda #$01
ss_set:
    sta keys+4
ss_out:
    rts

; A = row, X = bit -> Z clear if pressed
kchk:
    stx tmp
    tay
    lda keys,y
    and tmp
    rts

anykey:
    ldx #0
    lda #0
ak_l:
    ora keys,x
    inx
    cpx #8
    bne ak_l
    cmp #0                  ; set Z from the whole mask, not just row 7
    rts

delay:
    ldx #0
    ldy #0
de1:
    dex
    bne de1
    dey
    bne de1
    rts

; Return on the first sweep that sees any key held; callers act on keys[].
getkey:
gk_loop:
    jsr scan
    jsr anykey
    bne gk_held
    lda #0
    sta latched             ; no key: the next press is fresh
    jmp gk_loop
gk_held:
    lda latched
    bne gk_loop             ; still the same press, wait for release
    lda #1
    sta latched
    rts

waitrel:
    jsr scan
    jsr anykey
    bne waitrel
    rts

; ------------------------------------------------------------------ menu
menu_items:
    .byte 1
    .byte 2
    .byte 3
    .byte 4
    .byte 5
    .byte 6
    .byte 0

main_menu:
    jsr cls
    PTXT 1, 2, s_banner
    jsr show_rules
    PTXT 3, 3, s_menu
    PTXT 4, 3, s_menu2
    PTXT 5, 3, s_menu3
    PTXT 7, 3, s_menu4
    jsr show_type
    PTXT 20, 3, s_hint
mm_wait:
    jsr getkey
    ; digits 1..6 on row 0 (7,5,1,3) and row 2 (6,4,2)
    K 0, $20                ; '1'
    JIF mm_1
    K 2, $40                ; '2'
    JIF mm_2
    K 0, $80                ; '3'
    JIF mm_3
    K 2, $08                ; '4'
    JIF mm_4
    K 0, $04                ; '5'
    JIF mm_5
    K 2, $40
    JIF mm_2
    K 2, $02                ; '6' saves a design
    JIF mm_6
    K 0, $01                ; '7' saves a game tape
    JIF mm_7
    K 7, $01                ; '8' loads a design
    JIF mm_8
    K 3, $02                ; '9' saves to disk
    JIF mm_9
    K 7, $04                ; '0' loads from disk
    JIF mm_0
    K 6, $04                ; 'G' cycles the game type
    JIF mm_type
    K 1, $02                ; 'T' loads the sample design
    JIF mm_sample
    K 6, $40                ; 'S' opens the script editor
    JIF mm_script
    jmp mm_wait
mm_1:
    jmp edit_graphics
mm_2:
    jmp edit_tiles
mm_3:
    jmp edit_map
mm_4:
    jmp edit_sound
mm_5:
    jmp play_test
mm_6:
    jmp save_design
mm_7:
    jmp save_game
mm_8:
    jmp load_design
mm_9:
    jmp disk_save
mm_0:
    jmp disk_load
mm_type:
    inc gametype
    lda gametype
    cmp #4
    bcc mt_ok
    lda #1
    sta gametype
mt_ok:
    jsr show_type
    jmp mm_wait
mm_script:
    jmp edit_script
mm_sample:
    lda gametype
    jsr load_template
    jsr install_tiles
    jsr install_sprite
    jsr install_enemy
    jsr show_type
    jmp mm_wait

; the title card also shows what the current text compiles to
show_rules:
    jsr script_parse
    lda #0
    rol a                   ; A = 1 when the script does not compile
    sta sr_bad
    PTXT 9, 2, s_rl1
    lda cfg_tab+CFG_LIVES
    ldx #9
    ldy #9
    jsr putnum3
    lda cfg_tab+CFG_LEVELS
    ldx #21
    ldy #9
    jsr putnum3
    lda cfg_tab+CFG_SPEED
    ldx #32
    ldy #9
    jsr putnum3
    PTXT 11, 2, s_rl2
    lda cfg_tab+CFG_DIRS
    ldx #8
    ldy #11
    jsr putnum3
    lda cfg_tab+CFG_JUMP
    ldx #18
    ldy #11
    jsr putnum3
    lda cfg_tab+CFG_WALL
    ldx #28
    ldy #11
    jsr putnum3
    PTXT 13, 2, s_rl3
    lda cfg_tab+CFG_PICK
    ldx #8
    ldy #13
    jsr putnum3
    lda cfg_tab+CFG_GOAL
    ldx #18
    ldy #13
    jsr putnum3
    lda cfg_tab+CFG_COLL
    ldx #31
    ldy #13
    jsr putnum3
    PTXT 15, 2, s_res
    lda cfg_tab+CFG_RESW
    ora cfg_tab+CFG_RESH
    JNF sr_auto             ; 0 0 means the engine picks the size
    lda cfg_tab+CFG_RESW
    ldx #7
    ldy #15
    jsr putnum3
    PTXT 15, 10, s_xcol
    lda cfg_tab+CFG_RESH
    ldx #11
    ldy #15
    jsr putnum3
    jmp sr_scroll
sr_auto:
    PTXT 15, 7, s_auto
sr_scroll:
    PTXT 15, 17, s_scrl
    lda cfg_tab+CFG_SPEED2
    ldx #25
    ldy #15
    jsr putnum3
    PTXT 17, 2, s_para
    lda cfg_tab+CFG_PDIR
    clc
    adc #'0'
    tay
    lda #17
    ldx #8
    jsr put1
    lda cfg_tab+CFG_PDIR+1
    clc
    adc #'0'
    tay
    lda #17
    ldx #10
    jsr put1
    lda cfg_tab+CFG_PDIR+2
    clc
    adc #'0'
    tay
    lda #17
    ldx #12
    jsr put1
    PTXT 17, 15, s_psp
    lda cfg_tab+CFG_PSPD
    ldx #22
    ldy #17
    jsr putnum3
    lda cfg_tab+CFG_PSPD+1
    ldx #26
    ldy #17
    jsr putnum3
    lda cfg_tab+CFG_PSPD+2
    ldx #30
    ldy #17
    jsr putnum3
    PTXT 19, 2, s_spawn
    lda spn_cnt
    ldx #10
    ldy #19
    jsr putnum3
    lda st_set
    JNF sr_eng              ; no START line: the engine picks the cell
    lda st_x
    ldx #24
    ldy #19
    jsr putnum3
    lda st_y
    ldx #29
    ldy #19
    jsr putnum3
    jmp sr_bad_chk
sr_eng:
    PTXT 19, 24, s_eng
sr_bad_chk:
    lda sr_bad
    JNF sr_out
    PTXT 18, 2, s_rbad
    lda sp_ln
    clc
    adc #1
    ldx #19
    ldy #18
    jsr putnum3
sr_out:
    rts

; print "G GAME TYPE  <name>" on the menu
show_type:
    PTXT 6, 3, s_type
    lda gametype
    sec
    sbc #1
    asl a
    tay
    lda type_names,y
    sta src
    lda type_names+1,y
    sta src+1
    lda #6
    sta prow
    lda #16
    sta pcol
    jsr puts
    rts

; ------------------------------------------------------------------ graphics
; pixel editors share the drawing code; mode 0 = sprite, 1 = tile
edit_graphics:
    lda #0
    sta mode
    jmp gfx_loop
edit_tiles:
    lda #1
    sta mode
    jsr cls

gfx_loop:
    jsr draw_gfx
gf_wait:
    jsr getkey
    K 1, $10                ; esc -> menu
    JIF gf_out
    K 4, $08                ; up
    JIF gf_up
    K 4, $40                ; down
    JIF gf_down
    K 4, $20                ; left
    JIF gf_left
    K 4, $80                ; right
    JIF gf_right
    lda #4                  ; space paints (explicit, no macro)
    ldx #$01
    jsr kchk
    beq gf_sp_done
    jmp gf_paint
gf_sp_done:
    lda #2                  ; C clears (explicit, no macro)
    ldx #$80
    jsr kchk
    beq gf_c_done
    jmp gf_clear
gf_c_done:
    K 5, $02                ; I cycles ink (unused in text mode, kept)
    JIF gf_wait
    K 0, $02                ; N next sprite
    JIF gf_next
    jmp gf_wait
gf_out:
    jmp main_menu
gf_up:
    lda cury
    beq gf_wait
    dec cury
    jmp gfx_loop
gf_down:
    lda cury
    cmp limy
    JCS gf_wait
    inc cury
    jmp gfx_loop
gf_left:
    lda curx
    JIF gf_wait
    dec curx
    jmp gfx_loop
gf_right:
    lda curx
    cmp limx
    JCS gf_wait
    inc curx
    jmp gfx_loop
gf_next:
    lda mode
    JNF gfx_loop
    lda sel_spr
    clc
    adc #1
    and #(SPR_COUNT-1)
    sta sel_spr
    jsr install_sprite
    jmp gfx_loop
gf_paint:
    jsr set_pixel
    jmp gfx_loop
gf_clear:
    jsr clear_pixel
    jmp gfx_loop

; address of the byte holding the pixel at (curx,cury) -> dst, bit -> tmp2
; dst = address of the byte holding (pixx,pixy), tmp2 = its bit mask
pix_addr:
    lda #<spr
    sta dst
    lda #>spr
    sta dst+1
    lda mode
    bne pa_tile
    lda sel_spr             ; sprite base = spr + sel_spr*72
    jsr mul72
    lda dst
    clc
    adc tmp
    sta dst
    lda dst+1
    adc tmp+1
    sta dst+1
    lda pixy                ; cell row
    lsr a
    lsr a
    lsr a
    sta tmp4
    asl a
    clc
    adc tmp4                ; cell row * 3
    sta tmp4
    ldx pixx
    lda xcell,x
    clc
    adc tmp4                ; cell index
    asl a
    asl a
    asl a                   ; * 8
    sta tmp4
    lda pixy
    and #7
    clc
    adc tmp4                ; byte offset
    sta tmp
    lda dst
    clc
    adc tmp
    sta dst
    lda dst+1
    adc #0
    sta dst+1
    ldx pixx
    lda xbit,x
    sta tmp2
    rts

pa_tile:
    lda #<til
    sta dst
    lda #>til
    sta dst+1
    lda sel_tile
    jsr mul8
    lda dst
    clc
    adc tmp
    sta dst
    lda dst+1
    adc tmp+1
    sta dst+1
    lda pixy
    and #7
    clc
    adc dst
    sta dst
    bcc pa_t1
    inc dst+1
pa_t1:
    ldx pixx
    lda xbit,x
    sta tmp2
    rts

xcell:  .byte 0,0,0,0,0,0,1,1,1,1,1,1,2,2,2,2,2,2
xbit:   .byte $20,$10,$08,$04,$02,$01,$20,$10,$08,$04,$02,$01,$20,$10,$08,$04,$02,$01

bit6:
    .byte $20,$10,$08,$04,$02,$01

set_pixel:
    jsr pixel_base
    ldy #0
    lda (dst),y
    ora tmp2
    sta (dst),y
    jmp pixel_done

clear_pixel:
    jsr pixel_base
    lda tmp2
    eor #$ff
    sta tmp3
    ldy #0
    lda (dst),y
    and tmp3
    sta (dst),y
    jmp pixel_done

pixel_base:
    lda curx
    sta pixx
    lda cury
    sta pixy
    jmp pix_addr

pixel_done:
    ; tiles must be reinstalled, sprites too
    lda mode
    bne tp_t
    jsr install_sprite
    jmp draw_gfx
tp_t:
    jsr install_tiles
    jmp draw_gfx

; A * 8 -> tmp/tmp+1
mul8:
    sta tmp
    lda #0
    sta tmp+1
    asl tmp
    rol tmp+1
    asl tmp
    rol tmp+1
    asl tmp
    rol tmp+1
    rts

draw_gfx:
    jsr cls
    PTXT 0, 2, s_gfx
    lda mode
    beq dg_lim2
    lda #1
    sta tmp4                ; cells across
    lda #1
    jmp dg_lim
dg_lim2:
    lda #3
    sta tmp4                ; 3x3 cells
    lda #3
dg_lim:
    sta tmp3                ; cells down
    lda tmp4                ; limx = cells*6 - 1
    asl a
    sta tmp2
    asl a
    clc
    adc tmp2
    sec
    sbc #1
    sta limx
    lda tmp3                ; limy = cells*8 - 1
    asl a
    asl a
    asl a
    sec
    sbc #1
    sta limy
    lda sel_spr
    jsr spr_ptr
    lda #0
    sta gy
dg_cy:
    lda #0
    sta gx                  ; row inside the cell
dg_row:
    ; screen row = 3 + gy*8 + gx
    lda gy
    asl a
    asl a
    asl a
    clc
    adc gx
    clc
    adc #3
    jsr rowbase
    lda #0
    sta tmp2                ; cell column
dg_cx:
    lda gy
    asl a
    clc
    adc gy                  ; cell row * 3
    clc
    adc tmp2
    asl a
    asl a
    asl a
    clc
    adc gx
    tay
    lda (src),y
    sta tmp
    lda tmp2
    asl a
    sta tmp3                ; cx*2 (reuse, restored below)
    lda tmp2
    asl a
    asl a
    clc
    adc tmp3
    clc
    adc #6                  ; 2 attribute bytes + col 4
    tay
    ldx #0
dg_px:
    lda tmp
    and bit6,x
    beq dg_z
    lda #95
    jmp dg_st
dg_z:
    lda #32
dg_st:
    sta (dst),y
    iny
    inx
    cpx #6
    bne dg_px
    inc tmp2
    lda tmp2
    cmp #3
    bcc dg_cx
    inc gx
    lda gx
    cmp #8
    bcc dg_row
    inc gy
    lda gy
    cmp #3
    bcc dg_cy
    ; cursor marker
    lda cury
    clc
    adc #3
    sta tmp
    lda curx
    clc
    adc #4
    tax
    lda tmp
    ldy #111
    jsr put1
    PTXT 26, 0, s_gfx2
    rts

put1:                       ; A=row, X=col, Y=char
    stx tmp2
    sty tmp3
    ldx tmp2
    jsr at
    ldy #0
    lda tmp3
    sta (dst),y
    rts

; ------------------------------------------------------------------ map
edit_map:
    jsr cls
    PTXT 0, 2, s_map
    jsr draw_map
    lda #0
    sta curx
    sta cury
em_wait:
    jsr getkey
    K 1, $10
    JIF em_out
    K 4, $08
    JIF em_up
    K 4, $40
    JIF em_down
    K 4, $20
    JIF em_left
    K 4, $80
    JIF em_right
    K 4, $01
    JIF em_paint
    K 1, $10
    JIF em_out
    K 1, $10
    JIF em_out
    K 5, $08                ; 'P' cycles tile
    JIF em_tile
    K 7, $02                ; 'L' cycles the level map
    JIF em_level
    jmp em_wait
em_out:
    jmp main_menu
em_up:
    lda cury
    JNF em_wait
    dec cury
    jmp em_redraw
em_down:
    lda cury
    cmp #(MAP_H-1)
    JCS em_wait
    inc cury
    jmp em_redraw
em_left:
    lda curx
    JIF em_wait
    dec curx
    jmp em_redraw
em_right:
    lda curx
    cmp #(MAP_W-1)
    JCS em_wait
    inc curx
    jmp em_redraw
em_level:
    inc level
    lda level
    cmp #(LEVELS+1)
    bcc em_lv2
    lda #1
    sta level
em_lv2:
    jsr set_map
    jsr draw_map
    jmp em_wait
em_tile:
    lda sel_tile
    clc
    adc #1
    and #(TIL_COUNT-1)
    sta sel_tile
    jsr draw_map
    jmp em_wait
em_paint:
    lda cury
    jsr mrow
    lda curx
    tay
    lda sel_tile
    sta (dst),y
    jsr draw_map
    jmp em_wait
em_redraw:
    jsr draw_map
    jmp em_wait

; A = row -> dst = map row base
mrow:
    jsr mul32
    lda #<map
    clc
    adc tmp
    sta dst
    lda #>map
    adc tmp+1
    sta dst+1
    lda map_off
    clc
    adc dst
    sta dst
    lda map_off+1
    adc dst+1
    sta dst+1
    rts

; point map_off at the map for the current level
set_map:
    jsr apply_level         ; the rules for this level, if the script has any
    lda level
    sec
    sbc #1
    tay
    lda ord_tab,y           ; ORDER decides which map this level plays
    sec
    sbc #1
    tay
    lda map_offs_lo,y
    sta map_off
    lda map_offs_hi,y
    sta map_off+1
    jsr level_lives         ; a level that names LIVES starts with that many
    rts

; LEVEL n LIVES m only takes effect when the script asked for it
level_lives:
    lda level
    sec
    sbc #1
    cmp #3
    bcc ll_ok
    lda #2
ll_ok:
    tax
    lda lev_set,x           ; LIVES is row 0 of lev_tab, level-1 its slot
    beq ll_out
    lda cfg_tab+CFG_LIVES
    sta lives
ll_out:
    rts

mul32:
    sta tmp
    lda #0
    sta tmp+1
    asl tmp
    rol tmp+1
    asl tmp
    rol tmp+1
    asl tmp
    rol tmp+1
    asl tmp
    rol tmp+1
    asl tmp
    rol tmp+1
    rts

draw_map:
    lda #0
    sta gy
dm_y:
    lda gy
    jsr mrow
    lda dst                 ; put1 reuses dst, so keep the row pointer here
    sta src
    lda dst+1
    sta src+1
    lda #0
    sta gx
dm_x:
    ldy gx
    lda (src),y
    clc
    adc #96
    sta tmp3
    lda gy
    clc
    adc #2
    sta tmp
    lda gx
    clc
    adc #2
    tax
    lda tmp
    ldy tmp3
    jsr put1
    inc gx
    lda gx
    cmp #MAP_W
    bcc dm_x
    inc gy
    lda gy
    cmp #MAP_H
    bcc dm_y
    ; cursor
    lda cury
    clc
    adc #2
    sta tmp
    lda curx
    clc
    adc #2
    tax
    lda tmp
    ldy #111
    jsr put1
    ; palette hint
    PTXT 27, 0, s_maphint
    lda #27
    ldx #30
    lda sel_tile
    clc
    adc #97
    sta tmp3
    lda #27
    ldx #30
    ldy tmp3
    jsr put1
    rts

; ------------------------------------------------------------------ sound
edit_sound:
    jsr cls
    PTXT 0, 2, s_snd
    PTXT 6, 1, s_snd2
    lda #0
    sta curx
    sta cury
    jsr draw_sound
es_wait:
    jsr getkey
    K 1, $10
    JIF es_out
    K 4, $20
    JIF es_left
    K 4, $80
    JIF es_right
    K 4, $08
    JIF es_pitch_up
    K 4, $40
    JIF es_pitch_dn
    K 4, $01
    JIF es_toggle
    K 5, $08                ; P plays
    JIF es_play
    K 0, $20                ; 1 volume down
    JIF es_voldn
    K 2, $40                ; 2 volume up
    JIF es_volup
    K 0, $80                ; 3 noise on/off
    JIF es_noise
    K 0, $02                ; N next channel
    JIF es_chan
    jmp es_wait
es_chan:
    inc cury
    lda cury
    cmp #3
    bcc es_ch2
    lda #0
    sta cury
es_ch2:
    jsr draw_sound
    jmp es_wait
es_out:
    jmp main_menu
es_left:
    lda curx
    JIF es_wait
    dec curx
    jmp es_redraw
es_right:
    lda curx
    cmp #15
    JCS es_wait
    inc curx
    jmp es_redraw
es_up:
    lda cury
    JIF es_wait
    dec cury
    jmp es_redraw
es_down:
    lda cury
    cmp #2
    JCS es_wait
    inc cury
    jmp es_redraw
es_redraw:
    jsr draw_sound
    jmp es_wait
es_toggle:
    lda cury
    jsr snd_ptr
    ldy curx
    lda (dst),y
    beq es_on
    lda #0
    sta (dst),y
    jmp es_tog2
es_on:
    lda #12
    sta (dst),y
es_tog2:
    jsr draw_sound
    jmp es_wait

es_pitch_up:
    lda cury
    jsr snd_ptr
    ldy curx
    lda (dst),y
    cmp #31
    bcs es_pu2
    clc
    adc #1
    sta (dst),y
es_pu2:
    jsr draw_sound
    jmp es_wait

es_pitch_dn:
    lda cury
    jsr snd_ptr
    ldy curx
    lda (dst),y
    beq es_pd2
    sec
    sbc #1
    sta (dst),y
es_pd2:
    jsr draw_sound
    jmp es_wait
es_play:
    jsr play_sound
    jmp es_wait

es_volup:
    lda cury
    jsr vol_ptr
    ldy curx
    lda (dst),y
    and #$0f
    cmp #15
    bcs es_vu2
    clc
    adc #1
    sta tmp5
    lda (dst),y
    and #$f0
    ora tmp5
    sta (dst),y
es_vu2:
    jsr draw_sound
    jmp es_wait

es_voldn:
    lda cury
    jsr vol_ptr
    ldy curx
    lda (dst),y
    and #$0f
    beq es_vd2
    sec
    sbc #1
    sta tmp5
    lda (dst),y
    and #$f0
    ora tmp5
    sta (dst),y
es_vd2:
    jsr draw_sound
    jmp es_wait

es_noise:
    lda cury
    jsr vol_ptr
    ldy curx
    lda (dst),y
    eor #$80
    sta (dst),y
    jsr draw_sound
    jmp es_wait

vol_ptr:                    ; A = channel -> dst = sndvol row
    jsr mul16
    lda #<sndvol
    clc
    adc tmp
    sta dst
    lda #>sndvol
    adc tmp+1
    sta dst+1
    rts

snd_ptr:                    ; A = channel -> dst = sfx row
    jsr mul16
    lda #<sfx
    clc
    adc tmp
    sta dst
    lda #>sfx
    adc tmp+1
    sta dst+1
    rts

mul16:
    sta tmp
    lda #0
    sta tmp+1
    asl tmp
    rol tmp+1
    asl tmp
    rol tmp+1
    asl tmp
    rol tmp+1
    asl tmp
    rol tmp+1
    rts

draw_sndinfo:
    lda cury
    jsr snd_ptr
    ldy curx
    lda (dst),y
    ldx #8
    jsr putdec2
    lda cury
    jsr vol_ptr
    ldy curx
    lda (dst),y
    and #$0f
    ldx #14
    jsr putdec2
    lda cury
    jsr vol_ptr
    ldy curx
    lda (dst),y
    and #$80
    beq dsi_n
    lda #49
    jmp dsi_p
dsi_n:
    lda #48
dsi_p:
    tay
    lda #1
    ldx #19
    jsr put1
    rts

putdec2:                    ; A = 0..99, X = column, row 1
    sta num
    stx numc
    lda #0
    sta numt
pd_l:
    lda num
    cmp #10
    bcc pd_d
    sec
    sbc #10
    sta num
    inc numt
    jmp pd_l
pd_d:
    lda numt
    clc
    adc #48
    tay
    lda #1
    ldx numc
    jsr put1
    lda num
    clc
    adc #48
    tay
    lda #1
    ldx numc
    inx
    jsr put1
    rts

draw_sound:
    lda #0
    sta gy
ds_y:
    lda gy
    jsr snd_ptr
    lda #0
    sta gx
ds_x:
    ldy gx
    lda (dst),y
    beq ds_off
    clc
    adc #64                 ; pitch 1..31 -> a visible glyph
    jmp ds_p
ds_off:
    lda #46                 ; '.'
ds_p:
    sta tmp3
    lda gy
    clc
    adc #4
    sta tmp
    lda gx
    clc
    adc #4
    tax
    lda tmp
    ldy tmp3
    jsr put1
    inc gx
    lda gx
    cmp #16
    bcc ds_x
    inc gy
    lda gy
    cmp #3
    bcc ds_y
    ; cursor
    lda cury
    clc
    adc #4
    sta tmp
    lda curx
    clc
    adc #4
    tax
    lda tmp
    ldy #111
    jsr put1
    jsr draw_sndinfo
    rts

; X = register, A = value
ay_wr:
    sta tmp2
    stx $030f
    lda #$ff
    sta $030c
    lda #$fd
    sta $030c
    lda #$dd
    sta $030c
    lda tmp2
    sta $030f
    lda #$ff
    sta $030c
    lda #$fd
    sta $030c
    lda #$dd
    sta $030c
    rts

; ---- short sound effects on channel A: A = 1 pickup, 2 jump, 3 fire, 4 boom
sfx_play:
    sec
    sbc #1
    tay
    lda sfx_len,y
    sta sfx_timer
    lda sfx_per,y
    sta tmp5
    lda sfx_per+1,y
    sta tmp4
    lda sfx_noise,y
    bne sfx_n
    lda #$7e                ; tone A on; bit 6 keeps port A driving the keys
    jmp sfx_m
sfx_n:
    lda #$77                ; noise A on, same port A rule
sfx_m:
    ldx #7
    jsr ay_wr
    lda tmp5
    ldx #0
    jsr ay_wr
    lda tmp4
    ldx #1
    jsr ay_wr
    lda #13
    ldx #8
    jsr ay_wr
    rts

; call once per frame: silence the effect when its time is up
sfx_tick:
    lda sfx_timer
    beq sfx_t_out
    dec sfx_timer
    bne sfx_t_out
    lda #0
    ldx #8
    jsr ay_wr
sfx_t_out:
    rts

; play the pattern: one step per call, AY channel A
play_sound:
    lda #0
    sta gy
ps_l:
    lda #$7f                ; every channel off, port A still an output
    sta mixer
    lda #0
    sta tmp4                ; channel
ps_ch:
    lda tmp4
    jsr snd_ptr
    ldy gy
    lda (dst),y
    sta tmp3                ; pitch
    lda tmp4
    jsr vol_ptr
    ldy gy
    lda (dst),y
    sta tmp2                ; volume + noise flag
    ldx tmp4
    lda tmp3
    beq ps_nt
    lda mixer
    and mtone,x
    sta mixer
ps_nt:
    lda tmp2
    and #$80
    beq ps_nn
    lda mixer
    and mnoise,x
    sta mixer
ps_nn:
    lda tmp2
    and #$0f
    sta tmp5
    lda tmp4
    clc
    adc #8
    tax
    lda tmp5
    jsr ay_wr
    lda tmp3
    beq ps_np
    asl a
    asl a
    asl a
    asl a                   ; period = pitch*16
    sta tmp5
    lda tmp4
    asl a
    tax
    lda tmp5
    jsr ay_wr
    inx
    lda #0
    jsr ay_wr
ps_np:
    inc tmp4
    lda tmp4
    cmp #3
    bcc ps_ch
    lda mixer
    ldx #7
    jsr ay_wr
    jsr delay
    jsr delay
    inc gy
    lda gy
    cmp #16
    JCC ps_l
    lda #$7f
    ldx #7
    jsr ay_wr
    rts

; ------------------------------------------------------------------ play test
play_test:
    jsr game_init
    lda gametype
    cmp #3
    JNF play_inv
    cmp #2
    JNF play_run
    jmp play_maze

; setup shared by all three games
back_menu:
    jmp main_menu

game_init:
    jsr cls
    lda #0
    sta sel_spr
    jsr install_sprite
    jsr install_enemy
    lda #$40                ; VIA T1 free-run at 50 Hz
    sta $030b
    lda #$20
    sta $0304
    lda #$4e
    sta $0305
    jsr script_parse        ; the rules the user typed, or the defaults
    lda cfg_tab+CFG_LIVES
    sta lives
    lda #0
    sta score
    sta en
    sta move_wait
    sta mv_latch
    sta dir
    sta cool
    sta fire_prev
    sta frame_ctr
    sta bslot
    sta vy
    sta grounded
    sta wave
    sta tick
    sta gh_tick
    lda #4                  ; the four built-in enemies, until a level says
    sta en_cnt
    lda #0
    sta en_first
    ldx #0
gi_clr:
    lda #0
    sta bactive,x
    inx
    cpx #3
    bne gi_clr
    ldx #0
    cpx cnt_cnt             ; run-time counters start where COUNTER put them
    bcs gi_cnt_done
gi_cnt:
    lda cnt_ini,x
    sta cnt_val,x
    inx
    cpx cnt_cnt
    bcc gi_cnt
gi_cnt_done:
    rts

; ---------------------------------------------------------------- maze game
; Top-down: tile 0 is floor, 1 a pickup, 2 the exit, 3 and up are walls.
play_maze:
    lda #1
    sta level
    jsr set_map
    lda #3
    ldx #3
    jsr player_start
    jsr init_enemies
maze_loop:
    lda test_done
    JIF test_exit
    jsr wait_frame
    inc frame_ctr
    jsr sfx_tick
    jsr scan
    jsr rt_move
    inc gh_tick
    lda gh_tick
    cmp cfg_tab+CFG_SPEED
    bcc mz_nj
    lda #0
    sta gh_tick
    jsr en_move
mz_nj:
    jsr en_hit
    lda frame_ctr
    and #1
    bne maze_loop
    jsr pt_render
    jmp maze_loop

init_enemies:
    lda #10
    sta ex
    lda #3
    sta ey
    lda #1
    sta edx
    lda #20
    sta ex+1
    lda #6
    sta ey+1
    lda #$ff
    sta edx+1
    lda #6
    sta ex+2
    lda #10
    sta ey+2
    lda #1
    sta edx+2
    lda #26
    sta ex+3
    lda #12
    sta ey+3
    lda #$ff
    sta edx+3
    lda #1                  ; DIRS 1 uses these to patrol vertically
    sta edy
    lda #$ff
    sta edy+1
    lda #1
    sta edy+2
    lda #$ff
    sta edy+3
    lda #0
    sta en_first
    jsr lev_spawn_load      ; this level's SPAWN cells first
    jsr spawn_setup
    rts

; copy the script's SPAWN cells into the enemy table after the four ghosts
spawn_setup:
    ldx #0
sps_l:
    cpx spn_cnt
    bcs sps_done
    lda spn_x,x
    sta ex+4,x
    lda spn_y,x
    sta ey+4,x
    lda #1
    sta edx+4,x
    lda #$ff
    sta edy+4,x
    inx
    jmp sps_l
sps_done:
    lda spn_cnt
    clc
    adc #4
    sta en_cnt
    rts

level_done:
    lda #EV_CLEAR
    jsr script_evt
    inc level
    lda level
    sec
    sbc #1                  ; level number from 1, LEVELS 3 by default
    cmp cfg_tab+CFG_LEVELS
    bcc lv_ok
    lda #1
    sta level
lv_ok:
    jsr set_map
    lda #1
    jsr sfx_play
    lda test_mode
    bne lv_go
    jsr cls
    PTXT 10, 8, s_level
    lda level
    ldx #16
    ldy #8
    jsr putnum3
    ldx #40
lv_wait:
    jsr wait_frame
    dex
    bne lv_wait
lv_go:
    jmp level_restart

; put the player back at the start of the current level
level_restart:
    lda gametype
    cmp #2
    JNF lr_run
    lda #3
    ldx #3
    jsr player_start
    jsr init_enemies
    lda #0
    sta cool
    rts
lr_run:
    lda #1
    ldx #12
    jsr player_start
    lda #0
    sta vy
    sta grounded
    jsr spawn_setup
    lda #4                  ; the run game has no built-in enemies
    sta en_first
    rts

; A = default column, X = default row: START x y overrides them
player_start:
    sta tmp3
    stx tmp4
    lda st_set
    JNF ps_def
    lda st_x
    sta px
    lda st_y
    sta py
    rts
ps_def:
    lda tmp3
    sta px
    lda tmp4
    sta py
    rts

test_exit:
    rts

; A = default width, X = default height, Y = widest allowed.
; RES in the script overrides the defaults; the limits keep the view inside
; the 32x15 map and the 40x28 screen.
set_view:
    sty vlimit
    sta tmp4
    stx tmp5
    lda cfg_tab+CFG_RESW
    bne sv_w
    lda tmp4
sv_w:
    cmp #8
    bcs sv_w2
    lda #8
sv_w2:
    cmp vlimit
    bcc sv_w3
    lda vlimit
sv_w3:
    sta vw
    lsr a
    sta vw2
    lda #MAP_W
    sec
    sbc vw
    sta vmaxx
    lda cfg_tab+CFG_RESH
    bne sv_h
    lda tmp5
sv_h:
    cmp #5
    bcs sv_h2
    lda #5
sv_h2:
    cmp #(MAP_H+1)
    bcc sv_h3
    lda #MAP_H
sv_h3:
    sta vh
    lsr a
    sta vh2
    lda #MAP_H
    sec
    sbc vh
    sta vmaxy
    rts

; SCROLL's second number: how many cells the camera may travel in a frame
; tmp2 = target -> camx moves towards it
cam_x:
    lda tmp2
    cmp camx
    beq cx_out
    bcs cx_up
    lda camx
    sec
    sbc tmp2
    cmp cfg_tab+CFG_SPEED2
    bcc cx_set
    lda camx
    sec
    sbc cfg_tab+CFG_SPEED2
    sta camx
    rts
cx_up:
    lda tmp2
    sec
    sbc camx
    cmp cfg_tab+CFG_SPEED2
    bcc cx_set
    lda camx
    clc
    adc cfg_tab+CFG_SPEED2
    sta camx
    rts
cx_set:
    lda tmp2
    sta camx
cx_out:
    rts

cam_y:
    lda tmp2
    cmp camy
    beq cy_out
    bcs cy_up
    lda camy
    sec
    sbc tmp2
    cmp cfg_tab+CFG_SPEED2
    bcc cy_set
    lda camy
    sec
    sbc cfg_tab+CFG_SPEED2
    sta camy
    rts
cy_up:
    lda tmp2
    sec
    sbc camy
    cmp cfg_tab+CFG_SPEED2
    bcc cy_set
    lda camy
    clc
    adc cfg_tab+CFG_SPEED2
    sta camy
    rts
cy_set:
    lda tmp2
    sta camy
cy_out:
    rts

; parallax bands: layer n is the map row n-1, tiled across the top of the
; view and scrolled sideways at its own speed. The level is drawn over it,
; so it shows through wherever the map is air.
px_draw:
    lda #0
    sta px_l
pxd_l:
    ldx px_l
    lda cfg_tab+CFG_PDIR,x
    beq pxd_next            ; direction 0 switches the layer off
    cmp #2
    bne pxd_left
    lda px_off,x
    clc
    adc cfg_tab+CFG_PSPD,x
    jmp pxd_st
pxd_left:
    lda px_off,x
    sec
    sbc cfg_tab+CFG_PSPD,x
pxd_st:
    and #31
    sta px_off,x
    lda px_l
    jsr mrow
    lda dst
    sta src
    lda dst+1
    sta src+1
    lda px_l
    clc
    adc #3                  ; the scrolling view starts on screen row 3
    sta tmp4
    lda #0
    sta gx
pxd_x:
    ldx px_l
    lda gx
    clc
    adc px_off,x
    and #31
    tay
    lda (src),y
    beq pxd_n
    clc
    adc #96
    sta tmp3
    lda gx
    clc
    adc #2
    tax
    lda tmp4
    ldy tmp3
    jsr put1
pxd_n:
    inc gx
    lda gx
    cmp vw
    bcc pxd_x
pxd_next:
    inc px_l
    lda px_l
    cmp #3
    bcc pxd_l
    rts

; ------------------------------------------------------- run and jump game
; Side view over the same 32x15 map: 0 is air, 3 and up are solid, 2 the goal.
; The view is 16x11 cells, so the level is two screens wide and scrolls.
play_run:
    lda #1
    sta level
    jsr set_map
    lda #1
    ldx #12
    jsr player_start
    lda #0
    sta vy
    sta grounded
    sta frame_ctr
    jsr spawn_setup
    lda #4                  ; only the SPAWN enemies appear in this game
    sta en_first
run_loop:
    lda test_done
    JIF test_exit
    jsr wait_frame
    inc frame_ctr
    jsr sfx_tick
    lda frame_ctr
    and #1
    bne run_loop            ; logic at 25 Hz
    jsr scan
    lda #1
    ldx #$20
    jsr kchk
    JIF back_menu
    lda #4
    ldx #$08                ; up
    jsr kchk
    bne run_jump
    lda #4
    ldx #$01                ; space
    jsr kchk
    beq run_nojump
run_jump:
    lda grounded
    beq run_nojump
    lda #0                  ; the script sets the hop height in cells
    sec
    sbc cfg_tab+CFG_JUMP
    sta vy
    lda #0
    sta grounded
    lda #2
    jsr sfx_play
run_nojump:
    lda #4
    ldx #$80                ; right
    jsr kchk
    beq run_noright
    lda #1
    jsr run_step
run_noright:
    lda #4
    ldx #$20                ; left
    jsr kchk
    beq run_noleft
    lda #$ff
    jsr run_step
run_noleft:
    jsr run_phys
    inc gh_tick                ; the spawned enemies step every SPEED frames
    lda gh_tick
    cmp cfg_tab+CFG_SPEED
    bcc rl_en
    lda #0
    sta gh_tick
    jsr en_move
rl_en:
    jsr en_hit
    jsr run_render
    jmp run_loop

; A = +1 or -1: step sideways if the target cell is not solid
run_step:
    sta tmp
    lda px
    clc
    adc tmp
    cmp #MAP_W
    bcs rs_out
    sta tmp2
    lda py
    ldx tmp2
    jsr cell_at
    cmp cfg_tab+CFG_WALL
    bcs rs_out
    lda tmp2
    sta px
    lda py
    ldx px
    jsr cell_at
    cmp cfg_tab+CFG_GOAL
    bne rs_out
    jmp level_done
rs_out:
    rts

; A = row, X = column -> A = tile
cell_at:
    stx tmp5
    jsr mrow
    ldy tmp5
    lda (dst),y
    rts

; gravity, landing and falling out of the level
run_phys:
    lda vy
    bmi rp_rise
    lda py
    clc
    adc #1
    cmp #MAP_H
    bcs rp_fall
    ldx px
    jsr cell_at
    cmp cfg_tab+CFG_WALL
    bcc rp_drop
    lda #0
    sta vy
    lda #1
    sta grounded
    rts
rp_drop:
    inc py
    lda #0
    sta grounded
    inc vy
    lda vy
    cmp #3
    bcc rp_out
    lda #2
    sta vy
rp_out:
    rts
rp_rise:
    lda py
    beq rp_stop
    lda py
    sec
    sbc #1
    ldx px
    jsr cell_at
    cmp cfg_tab+CFG_WALL
    bcs rp_stop
    dec py
    inc vy
    rts
rp_stop:
    lda #0
    sta vy
    rts
rp_fall:
    lda #4
    jsr sfx_play
    lda #EV_HIT
    jsr script_evt
    lda lives
    bmi rp_dead
    beq rp_dead
    lda #1
    ldx #12
    jsr player_start
    lda #0
    sta vy
    sta grounded
    rts
rp_dead:
    jmp pt_dead

run_render:
    jsr cls
    lda #16
    ldx #11
    ldy #18
    jsr set_view
    jsr px_draw             ; the parallax bands go under the level
    lda cfg_tab+CFG_SCROLL
    and #1
    beq rr_nocx
    lda px
    sec
    sbc vw2
    bcs rr_c1
    lda #0
rr_c1:
    cmp vmaxx
    bcc rr_c2
    lda vmaxx
rr_c2:
    sta tmp2
    jsr cam_x
rr_nocx:
    lda cfg_tab+CFG_SCROLL
    and #2
    beq rr_cam_ok
    lda py
    sec
    sbc vh2
    bcs rr_c3
    lda #0
rr_c3:
    cmp vmaxy
    bcc rr_c4
    lda vmaxy
rr_c4:
    sta tmp2
    jsr cam_y
rr_cam_ok:
    lda #0
    sta gy
rr_y:
    lda camy
    clc
    adc gy
    jsr mrow
    lda dst
    sta src
    lda dst+1
    sta src+1
    lda #0
    sta gx
rr_x:
    lda camx
    clc
    adc gx
    tay
    lda (src),y
    bne rr_draw             ; air: leave the parallax showing
    jmp rr_next
rr_draw:
    clc
    adc #96
    sta tmp3
    lda gy
    clc
    adc #3
    sta tmp4
    lda gx
    clc
    adc #2
    tax
    lda tmp4
    ldy tmp3
    jsr put1
rr_next:
    inc gx
    lda gx
    cmp vw
    bcc rr_x
    inc gy
    lda gy
    cmp vh
    bcc rr_y
    ; the runner, 3x3 cells
    lda px
    sec
    sbc camx
    clc
    adc #1
    sta sc
    lda py
    sec
    sbc camy
    clc
    adc #2
    sta sr
    lda #110
    sta ch
    jsr blit9
    ; the enemies SPAWN placed, drawn like the runner
    lda en_first
    sta en
rr_en:
    lda en
    cmp en_cnt
    bcs rr_en_done
    ldx en
    lda ex,x
    sec
    sbc camx
    bmi rr_en_next
    cmp vw
    bcs rr_en_next
    clc
    adc #1
    sta sc
    lda ey,x
    sec
    sbc camy
    bmi rr_en_next
    cmp vh
    bcs rr_en_next
    clc
    adc #2
    sta sr
    lda #119
    sta ch
    jsr blit9
rr_en_next:
    inc en
    jmp rr_en
rr_en_done:
    ; side panel
    PTXT 2, 21, s_score
    lda score
    ldx #21
    ldy #3
    jsr putnum3
    PTXT 5, 21, s_lives
    lda lives
    ldx #21
    ldy #6
    jsr putnum3
    PTXT 8, 21, s_level
    lda level
    ldx #21
    ldy #9
    jsr putnum3
    PTXT 11, 21, s_goal
    PTXT 12, 21, s_goal2
    lda #15
    ldx #21
    jsr draw_cnts
    rts

; sr = row, sc = column, ch = first character: draw a 3x3 block
blit9:
    lda #0
    sta gy
b9y:
    lda #0
    sta gx
b9x:
    lda sr
    clc
    adc gy
    sta tmp4
    lda sc
    clc
    adc gx
    tax
    lda ch
    tay
    lda tmp4
    jsr put1
    inc ch
    inc gx
    lda gx
    cmp #3
    bcc b9x
    inc gy
    lda gy
    cmp #3
    bcc b9y
    rts

; ------------------------------------------------------------ invade game
; A formation of 5x3 invaders drawn from sprite 1, the player from sprite 0.
play_inv:
    lda #1
    sta level               ; the arena is the first level, so its own SPAWNs
    lda #13
    ldx #13
    jsr player_start
    lda #1
    sta wave
    lda #1                  ; the sample tape shoots by itself
    sta demo_shot
    jsr inv_reset
inv_loop:
    lda test_done
    JIF test_exit
    jsr wait_frame
    inc frame_ctr
    jsr sfx_tick
    jsr scan
    lda #1
    ldx #$20
    jsr kchk
    JIF back_menu
    lda #4
    ldx #$80                ; right
    jsr kchk
    beq inv_nr
    lda px
    cmp #(MAP_W-2)
    bcs inv_nr
    inc px
inv_nr:
    lda #4
    ldx #$20                ; left
    jsr kchk
    beq inv_nl
    lda px
    cmp #1
    bcc inv_nl
    dec px
inv_nl:
    lda #4
    ldx #$01                ; space fires
    jsr kchk
    beq inv_nf
    lda fire_prev
    bne inv_nf
    lda #1
    sta fire_prev
    jsr inv_shoot
    jmp inv_af
inv_nf:
    lda #0
    sta fire_prev
    lda demo_game           ; the sample tape fires one shot on its own
    cmp #3
    JNF inv_ds
    jmp inv_af
inv_ds:
    dec demo_shot
    JIF inv_af               ; a shot every half second until one lands
    lda #30
    sta demo_shot
    jsr inv_shoot
inv_af:
    inc tick
    lda tick
    cmp inv_speed
    bcc inv_nm
    lda #0
    sta tick
    jsr inv_move
inv_nm:
    jsr inv_bullets
    lda frame_ctr
    and #1
    JIF inv_loop
    jsr inv_render
    jmp inv_loop

inv_reset:
    jsr lev_spawn_load      ; the arena plays the first level's SPAWN cells
    ldx #0
ir_l:
    lda #1
    sta ialive,x
    inx
    cpx #INV_N
    bne ir_l
    lda #0
    sta ir_x
ir_s:
    ldx ir_x
    cpx spn_cnt
    bcs ir_s_done
    lda #1                  ; the script's SPAWN targets come back too
    sta ialive+INV_N,x
    inc ir_x
    jmp ir_s
ir_s_done:
    lda spn_cnt
    clc
    adc #INV_N
    sta invcount
    lda #0
    sta ifx
    lda #2
    sta ify
    lda #1
    sta idir
    lda #0                  ; the new wave's SPAWN targets hold their cell
    sta spn_go
    lda wave                ; faster every wave: SPEED+5 frames down to SPEED
    cmp #5
    bcc ir_sp
    lda #5
ir_sp:
    sta tmp
    lda cfg_tab+CFG_SPEED
    clc
    adc #5
    sec
    sbc tmp
    bne ir_spd
    lda #1
ir_spd:
    sta inv_speed
    rts

inv_shoot:
    ldx #0
ish_l:
    lda bactive,x
    beq ish_ok
    inx
    cpx #3
    bne ish_l
    rts
ish_ok:
    lda #1
    sta bactive,x
    lda px
    sta bx,x
    lda py
    sec
    sbc #1
    sta by,x
    lda #1                  ; once we shoot, the SPAWN targets join the march
    sta spn_go
    lda #3
    jsr sfx_play
    rts

inv_bullets:
    ldx #0
ib_l:
    lda bactive,x
    JNF ib_next
    lda by,x
    JNF ib_kill
    dec by,x
    ldy #0
ib_e:
    lda ialive,y
    beq ib_en
    lda ifx
    clc
    adc inv_off_c,y
    cmp bx,x
    bne ib_en
    lda ify
    clc
    adc inv_off_r,y
    cmp by,x
    bne ib_en
    lda #0
    sta ialive,y
    sta bactive,x
    txa                     ; script_evt and sfx_play use X and Y
    pha
    tya
    pha
    lda #EV_KILL
    jsr script_evt
    lda #1
    jsr sfx_play
    pla
    tay
    pla
    tax
    dec invcount
    beq ib_wave
    jmp ib_next
ib_wave:
    inc wave
    jsr inv_reset
    jmp ib_next
ib_en:
    iny
    cpy #INV_N
    bne ib_e
    ldy #0
ib_s:
    cpy spn_cnt
    bcs ib_next
    lda ialive+INV_N,y
    beq ib_sn
    lda spn_x,y
    cmp bx,x
    bne ib_sn
    lda spn_y,y
    cmp by,x
    bne ib_sn
    lda #0
    sta ialive+INV_N,y
    sta bactive,x
    txa
    pha
    tya
    pha
    lda #EV_KILL
    jsr script_evt
    lda #1
    jsr sfx_play
    pla
    tay
    pla
    tax
    dec invcount
    beq ib_wave
    jmp ib_next
ib_sn:
    iny
    jmp ib_s
ib_kill:
    lda #0
    sta bactive,x
ib_next:
    inx
    cpx #3
    JIF ib_l
    rts

inv_move:
    lda ifx
    clc
    adc idir
    cmp #1
    bcc im_drop
    cmp #(MAP_W-8)
    bcs im_drop
    sta ifx
    jmp im_join
im_drop:
    lda #0
    sec
    sbc idir
    sta idir
    inc ify
    lda ify
    clc
    adc #4
    cmp py
    bcs im_land
im_join:
    lda spn_go              ; once a shot has been fired they step with the
    JNF im_out              ; formation, clamped so they stay shootable
    ldx #0
im_jl:
    cpx spn_cnt
    bcs im_out
    lda ialive+INV_N,x
    beq im_jn
    lda spn_x,x
    clc
    adc idir
    cmp #2
    bcc im_jn               ; at the edge: hold the cell, stay on the screen
    cmp #35
    bcs im_jn
    sta spn_x,x
im_jn:
    inx
    jmp im_jl
im_land:
    jmp pt_dead
im_out:
    rts

inv_render:
    jsr cls
    ldy #0
iv_l:
    lda ialive,y
    beq iv_next
    lda ifx
    clc
    adc inv_off_c,y
    sec
    sbc #1
    sta sc
    lda ify
    clc
    adc inv_off_r,y
    sec
    sbc #1
    sta sr
    lda #119
    sta ch
    tya
    pha
    jsr blit9
    pla
    tay
iv_next:
    iny
    cpy #INV_N
    bne iv_l
    ldy #0
iv_s:
    cpy spn_cnt
    bcs iv_s_done
    lda ialive+INV_N,y
    beq iv_sn
    lda spn_x,y
    JNF iv_sn
    cmp #35
    JCS iv_sn
    lda spn_y,y
    JNF iv_sn
    cmp #25
    JCS iv_sn
    sec
    sbc #1
    sta sr
    lda spn_x,y
    sec
    sbc #1
    sta sc
    lda #119
    sta ch
    tya
    pha
    jsr blit9
    pla
    tay
iv_sn:
    iny
    jmp iv_s
iv_s_done:
    lda px
    sec
    sbc #1
    sta sc
    lda py
    sec
    sbc #1
    sta sr
    lda #110
    sta ch
    jsr blit9
    ldx #0
iv_b:
    lda bactive,x
    beq iv_bn
    txa
    pha
    lda by,x
    sta tmp4
    lda bx,x
    sta tmp3
    lda tmp4
    ldx tmp3
    ldy #126
    jsr put1
    pla
    tax
iv_bn:
    inx
    cpx #3
    bne iv_b
    PTXT 26, 0, s_wave
    lda wave
    ldx #5
    ldy #26
    jsr putnum3
    PTXT 26, 12, s_score
    lda score
    ldx #18
    ldy #26
    jsr putnum3
    PTXT 26, 26, s_lives
    lda lives
    ldx #32
    ldy #26
    jsr putnum3
    lda #19
    ldx #0
    jsr draw_cnts
    rts

; A = 0..255, X = column, Y = row: print three decimal digits
putnum3:
    sta num
    stx numc
    sty numr
    lda #0
    sta numt
pn3_h:
    lda num
    cmp #100
    bcc pn3_hd
    sec
    sbc #100
    sta num
    inc numt
    jmp pn3_h
pn3_hd:
    lda numt
    clc
    adc #48
    jsr pn3_put
    lda #0
    sta numt
pn3_t:
    lda num
    cmp #10
    bcc pn3_td
    sec
    sbc #10
    sta num
    inc numt
    jmp pn3_t
pn3_td:
    lda numt
    clc
    adc #48
    jsr pn3_put
    lda num
    clc
    adc #48
    jsr pn3_put
    rts
pn3_put:
    sta tmp3
    lda numr
    ldx numc
    ldy tmp3
    jsr put1
    inc numc
    rts

;; X = counter slot: flash its NAME:nnn for a moment (AT threshold)
draw_msg:
    lda msg_t
    JNF dm_out
    dec msg_t
    lda #21
    sta dc_row
    lda #10
    sta dc_col
    ldx msg_slot
    jmp draw_one

dm_out:
    rts

; X = slot, dc_row/dc_col set: print that counter as NAME:nnn
draw_one:
    stx dc_slot
    txa
    asl a                   ; slot * VAR_W (5)
    asl a
    clc
    adc dc_slot
    clc
    adc #<cnt_nam
    sta src
    lda #>cnt_nam
    adc #0
    sta src+1
    ldy #0
dn_nam:
    lda (src),y
    beq dn_colon
    sta tmp3
    sty tmp
    lda dc_col
    clc
    adc tmp
    tax
    lda dc_row
    ldy tmp3
    jsr put1
    ldy tmp
    iny
    cpy #(VAR_W-1)
    bcc dn_nam
dn_colon:
    sty tmp
    lda dc_col
    clc
    adc tmp
    tax
    lda dc_row
    ldy #58                 ; ':'
    jsr put1
    ldx dc_slot
    lda cnt_val,x
    sta tmp3
    lda dc_col
    clc
    adc tmp
    clc
    adc #1
    tax
    lda tmp3
    ldy dc_row
    jsr putnum3
    rts

; A = first row, X = column: show the run-time counters two rows apart as
; NAME:nnn, so a script author can watch ON rules change them while playing.
draw_cnts:
    sta dc_row
    stx dc_col
    lda cnt_cnt
    JNF dc_out
    cmp #(CNT_MAX+1)        ; a render before script_parse: draw nothing
    JCS dc_out
    lda #0
    sta dc_slot
dc_l:
    lda dc_slot
    cmp cnt_cnt
    bcs dc_out
    ldx dc_slot
    jsr draw_one
    inc dc_slot
    lda dc_row
    clc
    adc #2
    sta dc_row
    jmp dc_l
dc_out:
    jsr draw_msg
    rts

; XOR of the whole script source, so the self test can tell whether anything
; wrote over the text it is about to compile
script_sum:
    lda #<script
    sta dst
    lda #>script
    sta dst+1
    lda #0
    sta tmp4
    ldx #((SCRIPT_LINES*SCRIPT_W)/256)
ssum_pg:
    ldy #0
ssum_b:
    lda (dst),y
    eor tmp4
    sta tmp4
    iny
    bne ssum_b
    inc dst+1
    dex
    bne ssum_pg
    ldx #((SCRIPT_LINES*SCRIPT_W) .mod 256)
    ldy #0
ssum_t:
    lda (dst),y
    eor tmp4
    sta tmp4
    iny
    dex
    bne ssum_t
    rts

; A = the test number to report: stop the self test if the script changed
chk_src:
    sta test_no
    jsr script_sum
    lda tmp4
    cmp src_sum
    beq cs_out
    jmp tfail
cs_out:
    rts

; X = counter slot: if it has an AT threshold and has reached it, flash it.
; Called wherever a counter changes value. The flash repeats every time the
; counter moves at or above the threshold, but never restarts the one on screen.
chk_thr:
    lda thr_set,x
    JNF ct_out
    lda msg_t
    JIF ct_out              ; the flash already up gets to finish
    lda cnt_val,x
    cmp thr_val,x
    bcc ct_out
    lda #50
    sta msg_t
    stx msg_slot
ct_out:
    rts


; ---- per-frame input ------------------------------------------------------
rt_move:
    lda #1
    ldx #$20
    jsr kchk
    beq rm_none
    jmp main_menu
rm_none:
    lda #0
    sta dir
    lda #4                  ; up
    ldx #$08
    jsr kchk
    beq rm_d
    lda #1
    sta dir
rm_d:
    lda dir
    bne rm_have
    lda #4                  ; down
    ldx #$40
    jsr kchk
    beq rm_l
    lda #2
    sta dir
rm_l:
    lda dir
    bne rm_have
    lda #4                  ; left
    ldx #$20
    jsr kchk
    beq rm_r
    lda #3
    sta dir
rm_r:
    lda dir
    bne rm_have
    lda #4                  ; right
    ldx #$80
    jsr kchk
    beq rm_have
    lda #4
    sta dir
rm_have:
    lda dir
    bne rm_press
    lda #0                  ; nothing held: arm the latch again
    sta mv_latch
    rts
rm_press:
    lda mv_latch
    JIF rm_out              ; one cell per physical press
    lda px
    sta opx
    lda py
    sta opy
    lda dir
    cmp #1
    bne rm_notup
    lda py
    beq rm_out
    dec py
    jmp rm_check
rm_notup:
    cmp #2
    bne rm_notdn
    lda py
    cmp #(MAP_H-1)
    bcs rm_out
    inc py
    jmp rm_check
rm_notdn:
    cmp #3
    bne rm_notlf
    lda px
    beq rm_out
    dec px
    jmp rm_check
rm_notlf:
    lda px
    cmp #(MAP_W-1)
    bcs rm_out
    inc px
rm_check:
    lda py
    jsr mrow
    ldy px
    lda (dst),y
    cmp cfg_tab+CFG_WALL    ; the script decides which tile is solid
    bcc rm_walk
    lda opx                 ; solid: stay put
    sta px
    lda opy
    sta py
    jmp rm_ok
rm_walk:
    cmp cfg_tab+CFG_PICK
    bne rm_notdot
    lda #0
    sta (dst),y             ; collect the pickup
    lda #EV_PICK
    jsr script_evt
    lda #1
    jsr sfx_play
    jmp rm_ok
rm_notdot:
    cmp cfg_tab+CFG_GOAL
    bne rm_ok
    jmp level_done
rm_ok:
    lda #1
    sta mv_latch
rm_out:
    rts

rt_fire:
    lda #4
    ldx #$01
    jsr kchk
    beq fire_off
    lda fire_prev
    bne fire_done
    lda #1
    sta fire_prev
    jsr spawn_bullet
    rts
fire_off:
    lda #0
    sta fire_prev
fire_done:
    rts

spawn_bullet:
    ldx #0
sb_l:
    lda bactive,x
    beq sb_ok
    inx
    cpx #3
    bne sb_l
    rts
sb_ok:
    lda #1
    sta bactive,x
    lda px
    sta bx,x
    lda py
    sta by,x
    rts

rt_bullets:
    lda frame_ctr
    and #1
    bne rb_done
    ldx #0
rb_l:
    lda bactive,x
    beq rb_next
    lda by,x
    beq rb_kill
    dec by,x
    lda by,x
    jsr mrow
    ldy bx,x
    lda (dst),y
    beq rb_next
rb_kill:
    lda #0
    sta bactive,x
rb_next:
    inx
    cpx #3
    bne rb_l
rb_done:
    rts

; bullet hits an enemy: enemy returns to its start cell, score up
rt_bhits:
    ldx #0
rbh_l:
    lda bactive,x
    beq rbh_next
    ldy #0
rbh_e:
    lda bx,x
    cmp ex,y
    bne rbh_en
    lda by,x
    cmp ey,y
    bne rbh_en
    lda #0
    sta bactive,x
    txa                     ; script_evt uses X and Y
    pha
    tya
    pha
    lda #EV_KILL
    jsr script_evt
    pla
    tay                     ; Y = the enemy index again
    jsr enemy_reset
    pla
    tax                     ; X = the bullet index again
    jmp rbh_next
rbh_en:
    iny
    cpy en_cnt
    bne rbh_e
rbh_next:
    inx
    cpx #3
    bne rbh_l
    rts

; put the enemy with index Y back on its starting cell
enemy_reset:                ; Y = enemy index
    cpy #4
    bcs er_spawn
    sty tmp4
    tya
    asl a
    tay
    lda estart,y
    ldx tmp4
    sta ex,x
    lda estart+1,y
    sta ey,x
    rts
er_spawn:                   ; a SPAWN enemy: back to the cell it was given
    tya
    sec
    sbc #4
    tax
    lda spn_x,x
    sta ex+4,x
    lda spn_y,x
    sta ey+4,x
    rts

wait_frame:
    lda test_mode
    beq wf_real
    lda test_frames
    beq wf_done
    dec test_frames
    bne wf_out
wf_done:
    lda #1
    sta test_done
wf_out:
    rts
wf_real:
    lda #$40
    sta $030d
wf_l:
    lda $030d
    and #$40
    beq wf_l
    rts

; move every enemy one cell. DIRS picks the pattern: 0 across, 1 across and
; down on alternate steps, 2 straight towards the player.
en_move:
    lda cfg_tab+CFG_DIRS
    cmp #2
    JCS en_chase
    cmp #1
    bne en_across
    lda frame_ctr
    and #1
    bne en_vert
en_across:
    lda en_first
    cmp en_cnt
    bcs em_done
    sta en
em_l:
    ldx en
    lda ex,x
    clc
    adc edx,x
    cmp #MAP_W
    bcs em_bounce
    sta ex,x
    lda ey,x
    jsr mrow
    ldy ex,x
    lda (dst),y
    cmp cfg_tab+CFG_WALL    ; ghosts walk on floor, pickups and the exit
    bcc em_next
em_bounce:
    lda #0
    sec
    sbc edx,x
    sta edx,x
em_next:
    inc en
    lda en
    cmp en_cnt
    bcc em_l
em_done:
    rts

en_vert:
    lda en_first
    cmp en_cnt
    bcs ev_done
    sta en
ev_l:
    ldx en
    lda ey,x
    clc
    adc edy,x
    cmp #MAP_H
    bcs ev_bounce
    sta ey,x
    jsr mrow
    ldy ex,x
    lda (dst),y
    cmp cfg_tab+CFG_WALL
    bcc ev_next
ev_bounce:
    lda #0
    sec
    sbc edy,x
    sta edy,x
ev_next:
    inc en
    lda en
    cmp en_cnt
    bcc ev_l
ev_done:
    rts

; each ghost takes one step towards the player: across if that cell is free,
; otherwise down or up, and if both are blocked it turns round
en_chase:
    lda en_first
    cmp en_cnt
    JCS ec_done
    sta en
ec_l:
    ldx en
    lda px
    cmp ex,x
    beq ec_y
    lda #1
    bcs ec_sx
    lda #$ff
ec_sx:
    sta tmp
    lda ex,x
    clc
    adc tmp
    sta tmp2
    lda ey,x
    ldx tmp2
    jsr cell_at
    cmp cfg_tab+CFG_WALL
    bcs ec_y
    ldx en
    lda tmp2
    sta ex,x
    jmp ec_next
ec_y:
    ldx en
    lda py
    cmp ey,x
    beq ec_flip
    lda #1
    bcs ec_sy
    lda #$ff
ec_sy:
    sta tmp
    lda ey,x
    clc
    adc tmp
    cmp #MAP_H
    bcs ec_flip
    sta tmp2
    ldx en
    lda ex,x
    tax                     ; X = the ghost's column
    lda tmp2
    jsr cell_at
    cmp cfg_tab+CFG_WALL
    bcs ec_flip
    ldx en
    lda tmp2
    sta ey,x
    jmp ec_next
ec_flip:
    lda #0
    sec
    sbc edx,x
    sta edx,x
ec_next:
    inc en
    lda en
    cmp en_cnt
    JCC ec_l
ec_done:
    rts

; any enemy on the player?
en_hit:
    lda cool
    beq eh_go
    dec cool
    rts
eh_go:
    lda en_first
    cmp en_cnt
    bcs eh_out
    sta en
eh_l:
    ldx en
    lda ex,x
    sec
    sbc px
    bcs eh_dx
    eor #$ff
    clc
    adc #1
eh_dx:
    sta tmp5                ; |dx|
    lda cfg_tab+CFG_COLL
    cmp tmp5
    bcc eh_n                ; COLLIDE radius smaller than the distance
    lda ey,x
    sec
    sbc py
    bcs eh_dy
    eor #$ff
    clc
    adc #1
eh_dy:
    sta tmp5
    lda cfg_tab+CFG_COLL
    cmp tmp5
    bcc eh_n
    jmp pt_hit
eh_n:
    inc en
    lda en
    cmp en_cnt
    bcc eh_l
eh_out:
    rts

pt_hit:
    lda #4
    jsr sfx_play
    lda #EV_HIT
    jsr script_evt
    lda #40
    sta cool
    lda lives               ; the script decides what a hit costs
    bmi pt_dead
    beq pt_dead
    lda #3
    ldx #3
    jsr player_start        ; ...and where the player comes back
    lda #0
    sta vy                  ; a hit stops the jump, in the run game too
    sta grounded
    rts
pt_dead:
    jsr cls
    PTXT 12, 10, s_over
    jsr getkey
    jmp main_menu

; draw the scrolling view, the player and the enemies
pt_render:
    jsr cls
    lda #24
    ldx #11
    ldy #MAP_W
    jsr set_view
    lda cfg_tab+CFG_SCROLL
    and #1
    beq pr_cy               ; SCROLL without the x axis: camera stays put
    lda px
    sec
    sbc vw2
    bcs pr_c1
    lda #0
pr_c1:
    cmp vmaxx
    bcc pr_c2
    lda vmaxx
pr_c2:
    sta tmp2
    jsr cam_x
pr_cy:
    lda cfg_tab+CFG_SCROLL
    and #2
    beq pr_cam_ok
    lda py
    sec
    sbc vh2
    bcs pr_c3
    lda #0
pr_c3:
    cmp vmaxy
    bcc pr_c4
    lda vmaxy
pr_c4:
    sta tmp2
    jsr cam_y
pr_cam_ok:
    lda #0
    sta gy
pr_y:
    lda camy
    clc
    adc gy
    jsr mrow
    lda dst
    sta src                 ; put1 reuses dst
    lda dst+1
    sta src+1
    lda #0
    sta gx
pr_x:
    lda camx
    clc
    adc gx
    tay
    lda (src),y
    clc
    adc #96
    sta tmp3
    lda gy
    clc
    adc #2
    sta tmp4
    lda gx
    clc
    adc #4
    tax
    lda tmp4
    ldy tmp3
    jsr put1
    inc gx
    lda gx
    cmp vw
    bcc pr_x
    inc gy
    lda gy
    cmp vh
    bcc pr_y
    ; player, 3x3 cells
    lda px
    sec
    sbc camx
    clc
    adc #4
    sta sc
    lda py
    sec
    sbc camy
    clc
    adc #2
    sta sr
    lda #110
    sta ch
    lda #0
    sta gy
pr_py:
    lda #0
    sta gx
pr_px:
    lda sr
    clc
    adc gy
    sta tmp4
    lda sc
    clc
    adc gx
    tax
    lda ch
    tay
    lda tmp4
    jsr put1
    inc ch
    inc gx
    lda gx
    cmp #3
    bcc pr_px
    inc gy
    lda gy
    cmp #3
    bcc pr_py
    ; enemies
    lda en_first
    sta en
pr_e:
    ldx en
    lda ex,x
    sec
    sbc camx
    bmi pr_en
    cmp vw
    bcs pr_en
    sta tmp3
    lda ey,x
    sec
    sbc camy
    bmi pr_en
    cmp vh
    bcs pr_en
    sta tmp4
    lda vw
    sec
    sbc #2
    cmp tmp3
    bcs pr_en
    clc
    adc #4
    sta sc
    lda tmp4
    clc
    adc #2
    sta sr
    lda #119
    sta ch
    lda #0
    sta gy
pr_ey:
    lda #0
    sta gx
pr_ex:
    lda sr
    clc
    adc gy
    sta tmp4
    lda sc
    clc
    adc gx
    tax
    lda ch
    tay
    lda tmp4
    jsr put1
    inc ch
    inc gx
    lda gx
    cmp #3
    bcc pr_ex
    inc gy
    lda gy
    cmp #3
    bcc pr_ey
pr_en:
    inc en
    lda en
    cmp en_cnt
    JCC pr_e
    ; bullets
    ldx #0
pr_b:
    lda bactive,x
    beq pr_bn
    txa
    pha
    lda bx,x
    sec
    sbc camx
    bmi pr_bs
    cmp vw
    bcs pr_bs
    sta tmp3
    lda by,x
    sec
    sbc camy
    bmi pr_bs
    cmp vh
    bcs pr_bs
    clc
    adc #2
    sta tmp4
    lda tmp3
    clc
    adc #4
    tax
    lda tmp4
    ldy #126
    jsr put1
pr_bs:
    pla
    tax
pr_bn:
    inx
    cpx #3
    bne pr_b
    ; status
    PTXT 26, 0, s_play
    lda score
    ldx #6
    ldy #26
    jsr putnum3
    lda lives
    ldx #17
    ldy #26
    jsr putnum3
    lda level
    ldx #28
    ldy #26
    jsr putnum3
    lda #15
    ldx #4
    jsr draw_cnts
    rts

; ------------------------------------------------------------------ save/load
; Oric ROM CSAVE: latest "end of program" pointers set, filename in $0035.
; Machine code file (flag $AE = 1), autorun ($63 = 1).
save_design:
    lda #0
    sta bootflag
    jmp save_common
save_game:
    lda #1
    sta bootflag
save_common:
    jsr cls
    PTXT 2, 2, s_saving
    ldx #0
sv_n:
    lda s_name,x
    sta $35,x
    beq sv_nm
    inx
    jmp sv_n
sv_nm:
    lda #1
    sta $64                 ; machine code
    lda #1
    sta $63                 ; autorun
    lda #0
    sta $67                 ; fast tape
    lda #<_start
    sta $9a
    lda #>_start
    sta $9b
    lda #<(enddata-1)
    sta $9c
    lda #>(enddata-1)
    sta $9d
    jsr $e909               ; ROM CSAVE
    PTXT 4, 2, s_saved
    jsr getkey
    jmp main_menu

; ------------------------------------------------------------------ load
load_design:
    jsr cls
    ldx #0
ld_n:
    lda s_name,x
    sta $35,x
    beq ld_go
    inx
    jmp ld_n
ld_go:
    lda #0
    sta $64                 ; machine code
    lda #0
    sta $63                 ; no autorun, we are already running
    jsr $e858               ; ROM CLOAD
    jsr copyfont
    jsr install_tiles
    jsr install_sprite
    jmp main_menu

; ------------------------------------------------------------------ disk
; Track 4 holds the design: sector 1 is a header, sectors 2+ the image.
DT = 4
DS = 1

; A = track: move the head there and leave the controller ready. The seek
; command takes the track in the data register and reports busy in status bit
; 0 until the head has arrived.
dseek:
    pha                     ; the controller finishes the last sector first:
    jsr dwait               ; a command sent while it is busy is lost
    pla
    cmp $0311               ; already there?
    beq dskd
    sta $0313
    lda #$1f
    sta $0310
    ldx #0
dskw:
    lda $0310
    and #$01
    beq dskd
    dex
    bne dskw
dskd:
    rts

; Wait, with a bound, for the busy bit to clear: bit 0 of the status register.
dwait:
    ldx #0
    lda #$00
dw_l:
    lda $0310
    and #$01
    beq dw_d
    dex
    bne dw_l
dw_d:
    rts

; DRQ is bit 7 of $0318: clear means the controller has a byte ready.
dwbyte:
    lda $0318
    bmi dwbyte
    lda tmp3
    sta $0313
    rts

drbyte:
    lda $0318
    bmi drbyte
    lda $0313
    rts

disk_save:
    jsr cls
    PTXT 2, 2, s_dsave
    jsr ds_write             ; leaves the image's XOR in d_sum
    PTXT 4, 2, s_done
    PTXT 6, 2, s_sum
    lda d_sum
    ldx #7
    ldy #6
    jsr putnum3
    jsr getkey
    jmp main_menu

; The media half, without the menu screens: the self test drives this directly.
; Track 4 sector 1 is the header: length, signature, one XOR per payload sector,
; and in the last two bytes the track the live copy starts on and the XOR of the
; whole image. None of it sits inside the bytes it describes.
DH_LEN = 6
DH_SLOT = 254              ; where the design's start track lives in the header
HDR_TRK = 4                ; the live header's track
HDR_OLD = 36               ; the header of the copy a save replaced
SLOT_A = 18                ; the two copies: a save always writes the other one
SLOT_B = 26                  ; header bytes: length, signature
ds_write:
    ldx #0
dsc_i:
    lda dhead_init,x        ; length and signature live in RODATA
    sta dhead,x
    inx
    cpx #DH_LEN
    bne dsc_i
    jsr ds_cur              ; the copy on the media, if there is one
    cmp #SLOT_A
    beq dsc_b               ; it is in A, so this save goes to B
    lda #SLOT_A
    jmp dsc_s
dsc_b:
    lda #SLOT_B
dsc_s:
    sta d_trk               ; the other slot, so a bad save leaves the old one
    lda #HDR_OLD            ; keep the header being replaced, for the load
    sta d_htrk
    jsr ds_wbuf
    lda #HDR_TRK
    sta d_htrk
    lda #<_start
    sta src
    lda #>_start
    sta src+1
    lda #<(enddata-_start)
    sta rem
    lda #>(enddata-_start)
    sta rem+1
    lda #(DS+1)
    sta sect
    lda d_trk
    sta trk
    lda #0
    sta d_idx
dws_s:
    lda trk
    jsr dseek
    lda sect
    sta $0312
    lda #$a0                ; write sector
    sta $0310
    lda #0
    sta d_acc
    ldx #0
dws_b:
    lda rem
    ora rem+1
    beq dws_z
    ldy #0
    lda (src),y
    sta tmp2
    inc src
    bne dws_d
    inc src+1
dws_d:
    lda rem
    bne dws_d2
    dec rem+1
dws_d2:
    dec rem
    lda tmp2
    jmp dws_o
dws_z:
    lda #0
dws_o:
    sta tmp3
    eor d_acc
    sta d_acc
    jsr dwbyte
    inx
    bne dws_b
    ldy d_idx               ; this sector's XOR joins the header table
    lda d_acc
    sta dtbl,y
    inc d_idx
    lda rem
    ora rem+1
    beq dws_end
    inc sect
    lda sect
    cmp #18
    bcc dws_s
    lda #1
    sta sect
    inc trk
    jmp dws_s
dws_end:
    lda d_htrk
    jsr dseek
    lda #DS
    sta $0312
    lda #$a0                ; the header goes last: it describes what came before
    sta $0310
    ldx #0
dwh_h:
    lda dhead,x
    sta tmp3
    jsr dwbyte
    inx
    cpx #DH_LEN
    bne dwh_h
    lda #0
    sta d_sum               ; the whole image's XOR, from the table
    ldx #0
dwh_t:
    cpx d_idx
    beq dwh_z
    lda dtbl,x
    sta tmp3                ; the byte itself
    eor d_sum
    sta d_sum
    jsr dwbyte
    inx
    jmp dwh_t
dwh_z:
    cpx #(DH_SLOT-DH_LEN)
    beq dwh_c
    lda #0
    sta tmp3
    jsr dwbyte
    inx
    jmp dwh_z
dwh_c:
    lda d_trk
    sta tmp3
    jsr dwbyte              ; byte 254: where the live copy starts
    lda d_sum
    sta tmp3
    jsr dwbyte              ; byte 255: the whole image's XOR
    rts

; Read track d_htrk sector 1 into dbuf, and write it back there.
ds_rbuf:
    lda d_htrk
    jsr dseek
    lda #DS
    sta $0312
    lda #$80                ; read sector
    sta $0310
    ldx #0
drb_l:
    jsr drbyte
    sta dbuf,x
    inx
    bne drb_l
    rts

ds_wbuf:
    lda d_htrk
    jsr dseek
    lda #DS
    sta $0312
    lda #$a0                ; write sector
    sta $0310
    ldx #0
dwb_l:
    lda dbuf,x
    sta tmp3
    jsr dwbyte
    inx
    bne dwb_l
    rts

; A = byte 254 of the live header: the start track of the copy already on the
; media, or whatever a blank disk holds. The header is left in dbuf; no checking
; happens here, ds_read does that.
ds_cur:
    lda #HDR_TRK
    sta d_htrk
    jsr ds_rbuf
    lda dbuf+DH_SLOT
    rts

; The media holds two slots but no header at all: read whichever one begins
; with the first bytes of this program, and say what that is worth.
SALV_PROBE = 16
ds_salvage:
    sta d_trk
    lda #0
    sta d_prev
    lda #1
    sta d_salv
    lda d_trk
    jsr dseek
    lda #(DS+1)             ; sector 2: the start of the copy
    sta $0312
    lda #$80                ; read sector
    sta $0310
    ldx #0
dss_r:
    jsr drbyte
    sta dbuf,x
    inx
    bne dss_r
    ldx #0
dss_p:
    lda dbuf,x              ; does it begin with the program we are running?
    cmp _start,x
    JIF dss_bad
    inx
    cpx #SALV_PROBE
    bne dss_p
    jsr drs_copy            ; then the rest of it, unchecked
    php
    lda #0
    sta d_salv
    plp
    rts
dss_bad:
    lda #0
    sta d_salv
    sec
    rts

disk_load:
    jsr cls
dl_try:
    PTXT 2, 2, s_dload
    jsr ds_read
    JCC dl_ok
dl_bad:
    PTXT 4, 2, s_dbad
    PTXT 6, 2, s_dretry
    PTXT 8, 2, s_dsalv
    jsr getkey
    K 1, $10                ; ESC gives up, anything else has another go
    JIF dl_menu
    K 6, $40                ; 'S': the header is gone, try the slots anyway
    JIF dl_salv
    jsr cls
    jmp dl_try
dl_salv:
    lda #SLOT_A
    jsr ds_salvage
    bcc dl_salv_ok
    lda #SLOT_B
    jsr ds_salvage
    bcc dl_salv_ok
    jsr cls
    PTXT 2, 2, s_dload
    jmp dl_bad
dl_salv_ok:
    jsr cls
    jsr copyfont
    jsr install_tiles
    PTXT 4, 2, s_salv
    jsr ds_sum              ; the XOR of what came back
    PTXT 6, 2, s_sum
    lda d_sum
    ldx #7
    ldy #6
    jsr putnum3
    lda d_trk
    cmp #SLOT_A
    beq dl_sa
    PTXT 8, 2, s_slvb
    jmp dl_key
dl_sa:
    PTXT 8, 2, s_slva
    jmp dl_key
dl_ok:
    jsr copyfont
    jsr install_tiles
    PTXT 4, 2, s_done
    PTXT 6, 2, s_sum
    lda d_chk               ; the number the save screen printed
    ldx #7
    ldy #6
    jsr putnum3
    lda d_prev              ; and where the copy came from
    bne dl_p
    lda d_trk
    cmp #SLOT_A
    beq dl_a
    PTXT 8, 2, s_slot_b
    jmp dl_key
dl_a:
    PTXT 8, 2, s_slot_a
    jmp dl_key
dl_p:
    lda d_trk
    cmp #SLOT_A
    beq dl_ap
    PTXT 8, 2, s_slot_bp
    jmp dl_key
dl_ap:
    PTXT 8, 2, s_slot_ap
dl_key:
    jsr getkey
dl_menu:
    jmp main_menu

; The live header is track 4 sector 1 and the one it replaced is kept on track
; 36. If the live copy does not come back whole, the previous one is tried, so a
; save that went wrong costs nothing. Carry set means both failed.
ds_read:
    lda #0
    sta d_salv
    lda #HDR_TRK
    sta d_htrk
    lda #0
    sta d_prev
    jsr drs_one
    bcc drs_ok
    lda #HDR_OLD
    sta d_htrk
    lda #1
    sta d_prev
    jsr drs_one
    bcc drs_ok
    sec
    rts
drs_ok:
    clc
    rts

drs_one:
    jsr drs_head
    bcs drs_one_x
    jsr drs_copy
drs_one_x:
    rts

; Copy the payload the header describes, one checked sector at a time.
drs_copy:
    lda #<_start
    sta src
    lda #>_start
    sta src+1
    lda #<(enddata-_start)
    sta rem
    lda #>(enddata-_start)
    sta rem+1
    lda #(DS+1)
    sta sect
    lda d_trk               ; the header says which copy is live
    sta trk
    lda #0
    sta d_idx
drs_s:
    lda trk
    jsr dseek
    lda sect
    sta $0312
    lda #$80                ; read sector
    sta $0310
    ldx #0
    lda #0
    sta d_acc
drs_b:
    jsr drbyte
    sta dbuf,x
    eor d_acc
    sta d_acc
    inx
    bne drs_b
    lda d_salv
    bne drs_cok             ; no header to compare it with
    ldy d_idx
    lda d_acc
    cmp dtbl,y              ; does this sector match the header?
    bne drs_bad
drs_cok:
    ldy #0
drs_c:
    lda rem
    ora rem+1
    beq drs_cend
    lda dbuf,y
    sta (src),y
    lda rem
    bne drs_c3
    dec rem+1
drs_c3:
    dec rem
    iny
    bne drs_c              ; 256 bytes, or the end of the image
drs_cend:
    inc src+1               ; every sector starts on a page
    inc d_idx
    lda rem
    ora rem+1
    beq drs_end
    inc sect
    lda sect
    cmp #18
    bcc drs_s
    lda #1
    sta sect
    inc trk
    jmp drs_s
drs_end:
    clc
    rts
drs_bad:
    sec
    rts

; The header: length, "DSGN", one XOR per payload sector, then the whole
; image's XOR in the last byte of the sector.
drs_head:
    lda d_htrk
    jsr dseek
    lda #DS
    sta $0312
    lda #$80                ; read sector
    sta $0310
    ldx #0
drs_h:
    jsr drbyte
    sta dhead,x
    inx
    cpx #DH_LEN
    bne drs_h
    lda dhead               ; the header has to describe this program
    cmp #<(enddata-_start)
    bne drs_hbad
    lda dhead+1
    cmp #>(enddata-_start)
    bne drs_hbad
    ldx #2
drs_sig:
    lda dhead,x
    cmp dhead_init,x        ; "DSGN"
    bne drs_hbad
    inx
    cpx #DH_LEN
    bne drs_sig
    lda #<(enddata-_start)  ; one table byte per 256-byte sector
    beq drs_n1
    lda #>(enddata-_start)
    clc
    adc #1
    jmp drs_n2
drs_n1:
    lda #>(enddata-_start)
drs_n2:
    sta d_cnt
    ldx #0
drs_t:
    jsr drbyte
    sta dtbl,x
    inx
    cpx d_cnt
    bne drs_t
    lda d_cnt               ; then skip the filler to the last byte
    clc
    adc #DH_LEN
drs_z:
    cmp #DH_SLOT
    beq drs_zc
    pha
    jsr drbyte
    pla
    clc
    adc #1
    jmp drs_z
drs_zc:
    jsr drbyte
    sta d_trk               ; byte 254: the live copy's start track
    jsr drbyte
    sta d_chk               ; byte 255: the whole image's XOR
    clc
    rts
drs_hbad:
    sec
    rts

; A = the XOR of the bytes a save writes (_start..enddata), also left in d_sum.
; Saving and loading print it, so the two screens can be compared by eye.
ds_sum:
    lda #<_start
    sta src
    lda #>_start
    sta src+1
    lda #0
    sta tmp3
dss_l:
    ldy #0
    lda (src),y
    eor tmp3
    sta tmp3
    inc src
    bne dss_c
    inc src+1
dss_c:
    lda src
    cmp #<enddata
    bne dss_l
    lda src+1
    cmp #>enddata
    bne dss_l
    lda tmp3
    sta d_sum
    rts

; ------------------------------------------------------------------ script
; A line language the user types into the designer. One statement per line:
;
;   LIVES 5           starting lives
;   LEVELS 3          maps the game cycles through (1..3)
;   SPEED 4           enemies step every SPEED frames
;   DIRS 0            enemy movement: 0 across, 1 across and down, 2 chase
;   JUMP 3            jump height in cells
;   WALL 3            first tile number that is solid
;   PICK 1            tile number that is a pickup
;   GOAL 2            tile number that ends the level
;   ON HIT LIVES -1   when the player is hit, lose a life
;   ON KILL SCORE 10  when an enemy is shot, score 10
;   VAR HOP 2         a name that stands for a number
;   JUMP HOP          ...so this line means JUMP 2
;   REPEAT 3 ... END  compile the lines between three times
;   LEVEL 2 SPEED 2   one rule for one level (see lev_base)
;   START 3 3         the cell the player begins each level on
;   SPAWN 20 5        an extra enemy at that map cell (up to three)
;   JUMP HOP+1        numbers may be sums of numbers and VAR names
;
; The source is SCRIPT_LINES lines of SCRIPT_W characters in `script`.
; script_parse turns it into cfg_tab[] and evt_tab[], which the engines read.

SCRIPT_LINES = 20
SCRIPT_W     = 32
EVT_MAX      = 10
VAR_MAX      = 6          ; named numbers the script may define
VAR_W        = 5          ; four characters plus the terminating zero
LEV_FIELDS   = 12         ; the rules LEVEL can give one level on its own

; boot: wipe the source, load the default program, compile it
script_init:
    jsr script_clear
    lda #0
    ldx #<d_lives
    ldy #>d_lives
    jsr script_line
    lda #1
    ldx #<d_levels
    ldy #>d_levels
    jsr script_line
    lda #2
    ldx #<d_speed
    ldy #>d_speed
    jsr script_line
    lda #3
    ldx #<d_dirs
    ldy #>d_dirs
    jsr script_line
    lda #4
    ldx #<d_jump
    ldy #>d_jump
    jsr script_line
    lda #5
    ldx #<d_wall
    ldy #>d_wall
    jsr script_line
    lda #6
    ldx #<d_pick
    ldy #>d_pick
    jsr script_line
    lda #7
    ldx #<d_goal
    ldy #>d_goal
    jsr script_line
    lda #8
    ldx #<d_coll
    ldy #>d_coll
    jsr script_line
    lda #9
    ldx #<d_scroll
    ldy #>d_scroll
    jsr script_line
    lda #10
    ldx #<d_res
    ldy #>d_res
    jsr script_line
    lda #11
    ldx #<d_para
    ldy #>d_para
    jsr script_line
    lda #12
    ldx #<d_pick_ev
    ldy #>d_pick_ev
    jsr script_line
    lda #13
    ldx #<d_kill_ev
    ldy #>d_kill_ev
    jsr script_line
    lda #14
    ldx #<d_hit_ev
    ldy #>d_hit_ev
    jsr script_line
    lda demo_game
    cmp #3                  ; the invade sample shows the newer statements
    beq si_inv
    cmp #5                  ; and so does its editor tape
    JNF si_inv
    lda #15
    ldx #<d_lvl2
    ldy #>d_lvl2
    jsr script_line
    lda #16
    ldx #<d_lvl3
    ldy #>d_lvl3
    jsr script_line
    lda #17
    ldx #<d_rep
    ldy #>d_rep
    jsr script_line
    lda #18
    ldx #<d_hit_sc
    ldy #>d_hit_sc
    jsr script_line
    lda #19
    ldx #<d_end
    ldy #>d_end
    jsr script_line
    jsr script_parse
    rts
si_inv:
    lda #15
    ldx #<d_sp_inv          ; before any LEVEL line, so every level gets it
    ldy #>d_sp_inv
    jsr script_line
    lda #16
    ldx #<d_c_hits
    ldy #>d_c_hits
    jsr script_line
    lda #17
    ldx #<d_h_add
    ldy #>d_h_add
    jsr script_line
    lda #18
    ldx #<d_at_h
    ldy #>d_at_h
    jsr script_line
    lda #19
    ldx #<d_lvl3
    ldy #>d_lvl3
    jsr script_line
    jsr script_parse
    rts

; the whole source buffer to zero
script_clear:
    lda #<script
    sta dst
    lda #>script
    sta dst+1
    lda #0
    ldx #((SCRIPT_LINES*SCRIPT_W)/256)
    beq scl_tail
scl_pg:
    ldy #0
scl_b:
    sta (dst),y
    iny
    bne scl_b
    inc dst+1
    dex
    bne scl_pg
scl_tail:
    ldx #((SCRIPT_LINES*SCRIPT_W) .mod 256)
    beq scl_out
    ldy #0
scl_t:
    sta (dst),y
    iny
    dex
    bne scl_t
scl_out:
    rts

; A = line number, X/Y = zero-terminated text: store it in that line
script_line:
    stx src
    sty src+1
    jsr mul32
    lda #<script
    clc
    adc tmp
    sta dst
    lda #>script
    adc tmp+1
    sta dst+1
    ldy #0
sln_l:
    cpy #SCRIPT_W
    bcs sln_out
    lda (src),y
    beq sln_pad
    sta (dst),y
    iny
    jmp sln_l
sln_pad:
    lda #0
sln_p:
    cpy #SCRIPT_W
    bcs sln_out
    sta (dst),y
    iny
    jmp sln_p
sln_out:
    rts

; A = line number -> dst = the line inside the source
sp_getptr:
    jsr mul32
    lda #<script
    clc
    adc tmp
    sta dst
    lda #>script
    adc tmp+1
    sta dst+1
    rts

; the values a blank or broken script falls back on
cfg_defaults:
    lda #3
    sta cfg_tab+CFG_LIVES
    sta cfg_tab+CFG_LEVELS
    sta cfg_tab+CFG_JUMP
    sta cfg_tab+CFG_WALL
    lda #4
    sta cfg_tab+CFG_SPEED
    lda #0
    sta cfg_tab+CFG_DIRS
    sta evt_cnt
    lda #1
    sta cfg_tab+CFG_PICK
    lda #2
    sta cfg_tab+CFG_GOAL
    lda #0                  ; 0 = the engine's own defaults
    sta cfg_tab+CFG_RESW
    sta cfg_tab+CFG_RESH
    sta cfg_tab+CFG_COLL
    sta cfg_tab+CFG_PDIR
    sta cfg_tab+CFG_PDIR+1
    sta cfg_tab+CFG_PDIR+2
    lda #3                  ; the camera follows both axes
    sta cfg_tab+CFG_SCROLL
    lda #8                  ; ...and may jump straight to the target
    sta cfg_tab+CFG_SPEED2
    lda #1
    sta cfg_tab+CFG_PSPD
    sta cfg_tab+CFG_PSPD+1
    sta cfg_tab+CFG_PSPD+2
    rts

; ------------------------------------------------------- per level rules
; LEVEL 3 SPEED 2 keeps SPEED 2 for level 3 alone. lev_tab holds one row per
; field (see lev_base) and level; lev_set marks the slots the script named, so
; every other one falls back on the base rules.
lev_slot:                   ; A = field, p_lev = 1..3 -> X = the slot
    sta tmp3
    asl a
    clc
    adc tmp3                ; field*3
    sta tmp3
    lda p_lev
    sec
    sbc #1
    clc
    adc tmp3
    tax
    lda #1
    sta lev_set,x
    rts

; fill every slot the script did not set from the base rules
lev_final:
    lda #0
    sta tmp3                ; field
lf_f:
    lda #0
    sta tmp4                ; level-1
lf_l:
    lda tmp3
    asl a
    clc
    adc tmp3
    clc
    adc tmp4
    tax
    lda lev_set,x
    bne lf_next
    ldy tmp3
    lda lev_base,y
    tay
    lda cfg_tab,y
    sta lev_tab,x
lf_next:
    inc tmp4
    lda tmp4
    cmp #3
    bcc lf_l
    inc tmp3
    lda tmp3
    cmp #LEV_FIELDS
    bcc lf_f
    rts

; a level starts: copy the rules that level was given into cfg_tab
apply_level:
    lda level
    sec
    sbc #1
    cmp #3
    bcc al_ok
    lda #2                  ; only three levels have a row of their own
    sta tmp4                ; level-1
    jmp al_go
al_ok:
    sta tmp4                ; level-1
al_go:
    lda #0
    sta tmp3                ; field
al_l:
    lda tmp3
    asl a
    clc
    adc tmp3
    clc
    adc tmp4                ; field*3 + level-1
    tax
    ldy tmp3
    lda lev_base,y
    tay                     ; Y = the cfg_tab slot
    lda lev_tab,x
    sta cfg_tab,y
    inc tmp3
    lda tmp3
    cmp #LEV_FIELDS
    bcc al_l
    rts

; compile the source: carry set (and sp_ln = the bad line) on a syntax error
script_parse:
    jsr cfg_defaults
    lda #0
    sta sp_ln
    sta var_cnt
    sta rp_depth
    sta rp_jump
    sta sp_tick
    sta p_lev
    sta st_set
    sta spn_cnt
    sta lsp_cnt
    sta lsp_cnt+1
    sta lsp_cnt+2
    sta cnt_cnt
    sta msg_t
    sta thr_set
    sta thr_set+1
    sta thr_set+2
    sta tmp4
    lda #1
    sta ord_tab
    lda #2
    sta ord_tab+1
    lda #3
    sta ord_tab+2
    ldx #0
    lda #0                  ; the ord defaults above left 3 in A
sp_cls:
    sta lev_set,x
    inx
    cpx #(LEV_FIELDS*3)
    bne sp_cls
sp_l:
    lda sp_ln
    jsr sp_getptr
    jsr parse_line
    bcs sp_bad
    inc sp_tick
    beq sp_bad              ; a script cannot expand for ever
    lda rp_jump
    beq sp_next
    lda #0
    sta rp_jump
    lda rp_start
    sta sp_ln
    jmp sp_l
sp_next:
    inc sp_ln
    lda sp_ln
    cmp #SCRIPT_LINES
    bcc sp_l
    lda rp_depth
    JNF sp_fin              ; REPEAT with no END
    sec
    rts
sp_fin:
    jsr lev_final
    clc
    rts
sp_bad:
    sec
    rts

; one line: <keyword> <number>, ON <event> <action> <number>,
;           VAR <name> <number>, REPEAT <n>, END, LEVEL <n> <keyword> <number>
parse_line:
    ldy #0
    jsr p_skip_sp
    cpy #SCRIPT_W
    JCS pl_ok
    lda (dst),y
    JNF pl_ok
    jsr p_read_tok
    lda tlen
    JNF pl_ok
    lda tokbuf
    cmp #'O'
    JIF pl_cfg
    lda tokbuf+1
    cmp #'N'
    JNF pl_event
pl_cfg:
    jsr p_match_kw
    JNF pl_bad
    sta pkw
    cmp #13
    JCS pl_special
    ldx pkw
    dex
    lda kwn_args,x
    sta pargc
    lda #0
    sta pargi
pl_arg:
    jsr p_skip_sp
    jsr p_read_num
    JCS pl_bad
    ldx pargi
    sta pargs,x
    inc pargi
    lda pargi
    cmp pargc
    bcc pl_arg
    lda pkw
    cmp #9
    bcs pl_multi
    ldx pkw                ; LIVES..GOAL are one number each
    dex
    lda pargs
    sta cfg_tab,x
    jmp pl_ok
pl_multi:
    cmp #9
    bne pl_k10
    lda pargs               ; RES width height
    sta cfg_tab+CFG_RESW
    lda pargs+1
    sta cfg_tab+CFG_RESH
    jmp pl_ok
pl_k10:
    cmp #10
    bne pl_k11
    lda pargs               ; COLLIDE radius
    sta cfg_tab+CFG_COLL
    jmp pl_ok
pl_k11:
    cmp #11
    bne pl_k12
    lda pargs               ; SCROLL axes speed
    sta cfg_tab+CFG_SCROLL
    lda pargs+1
    bne pl_k11b
    lda #1                  ; a speed of 0 would freeze the camera
pl_k11b:
    sta cfg_tab+CFG_SPEED2
    jmp pl_ok
pl_k12:
    lda pargs               ; PARALLAX layer direction speed
    JNF pl_ok               ; layer 0 does nothing
    sec
    sbc #1
    cmp #3
    JCS pl_bad
    tay
    lda pargs+1
    sta cfg_tab+CFG_PDIR,y
    lda pargs+2
    bne pl_k12b
    lda #1
pl_k12b:
    sta cfg_tab+CFG_PSPD,y
    jmp pl_ok
pl_special:
    cmp #13
    bne pl_sp1
    jmp pl_var
pl_sp1:
    cmp #14
    bne pl_sp2
    jmp pl_repeat
pl_sp2:
    cmp #15
    JIF pl_sp3
    jmp pl_end             ; END
pl_sp3:
    cmp #16
    JIF pl_sp4
    jmp pl_level           ; LEVEL
pl_sp4:
    cmp #17
    JIF pl_sp5
    jmp pl_start           ; START
pl_sp5:
    cmp #18
    JIF pl_sp6
    jmp pl_spawn           ; SPAWN
pl_sp6:
    cmp #19
    JIF pl_sp7
    jmp pl_counter         ; COUNTER
pl_sp7:
    cmp #20
    JIF pl_sp8
    jmp pl_order           ; ORDER
pl_sp8:
    cmp #21
    JIF pl_bad
    jmp pl_at              ; AT

; AT <counter> <n>: flash the counter on the playfield when it reaches n
pl_at:
    jsr p_skip_sp
    jsr p_read_tok
    sty fv_p
    lda tlen
    JNF pl_bad
    jsr p_cnt_find
    JCC pl_bad              ; only a COUNTER's value has a threshold
    stx pamt
    ldy fv_p
    jsr p_skip_sp
    jsr p_read_num
    JCS pl_bad
    ldx pamt
    sta thr_val,x
    lda #1
    sta thr_set,x
    jmp pl_ok

; VAR <name> <number>: the name may be used wherever a number goes
pl_var:
    jsr p_skip_sp
    jsr p_read_tok
    sty fv_p                ; the copy loop below uses Y, so keep the line position
    lda tlen
    JNF pl_bad
    cmp #VAR_W              ; names are at most four characters
    JCS pl_bad
    jsr p_var_find
    bcs pv_have
    ldx var_cnt
    cpx #VAR_MAX
    JCS pl_bad
    inc var_cnt
pv_have:
    stx fv_i
    txa
    asl a
    asl a
    clc
    adc fv_i                ; slot*VAR_W
    tax
    ldy #0
pv_nm:
    lda tokbuf,y
    sta var_nam,x
    cmp #0
    beq pv_val
    iny
    inx
    jmp pv_nm
pv_val:
    lda fv_i
    sta pamt
    ldy fv_p
    jsr p_skip_sp
    jsr p_read_snum
    JCS pl_bad
    ldx pamt
    sta var_val,x
    jmp pl_ok

; REPEAT <n> ... END: the block is compiled n times
pl_repeat:
    lda rp_depth
    JNF pr_go
    jmp pl_bad              ; no nested blocks
pr_go:
    jsr p_skip_sp
    jsr p_read_num
    JCS pl_bad
    cmp #1
    JCC pl_bad
    cmp #11                 ; keep the expansion small
    JCS pl_bad
    sta rp_left
    lda sp_ln
    clc
    adc #1
    sta rp_start
    lda #1
    sta rp_depth
    jmp pl_ok

; END closes the block
pl_end:
    lda rp_depth
    JNF pl_bad              ; END with no REPEAT above it
    lda rp_left
    cmp #2
    bcc pl_end_last
    dec rp_left
    lda #1
    sta rp_jump             ; go back to the first line of the block
    clc
    rts
pl_end_last:
    lda #0
    sta rp_depth
    clc
    rts

; LEVEL <n> <keyword> <number>: a rule for that level alone
pl_level:
    jsr p_skip_sp
    jsr p_read_num
    JCS pl_bad
    cmp #4
    JCS pl_bad              ; 0 puts the scope back on the base rules
    sta p_lev
    jsr p_skip_sp
    jsr p_read_tok
    lda tlen
    JNF pl_ok               ; LEVEL n on its own only moves the scope
    jsr p_match_kw
    JNF pl_bad
    sta pkw
    cmp #2                  ; LEVELS belongs to the whole game
    JNF pl_bad
    cmp #18                 ; SPAWN on a LEVEL line is that level's own list
    JNF pl_lev_spawn
    cmp #12                 ; PARALLAX has a layer of its own
    JCS pl_bad
    sec
    sbc #1
    tax
    lda lev_kf,x
    sta pargi               ; the first cfg slot the keyword writes
    lda lev_kn,x
    sta pargc               ; how many numbers it takes
pl_lev_l:
    jsr p_skip_sp
    jsr p_read_num
    JCS pl_bad
    sta pval
    lda p_lev
    JNF pl_lev_base
    lda pargi
    jsr lev_slot
    lda pval
    sta lev_tab,x
    jmp pl_lev_next
pl_lev_base:
    ldx pargi
    lda lev_base,x
    tay
    lda pval
    sta cfg_tab,y
pl_lev_next:
    inc pargi
    dec pargc
    JIF pl_lev_l
    jmp pl_ok

; START <x> <y>: the cell the player begins each level on
pl_start:
    jsr p_skip_sp
    jsr p_read_num
    JCS pl_bad
    cmp #MAP_W
    JCS pl_bad
    sta st_x
    jsr p_skip_sp
    jsr p_read_num
    JCS pl_bad
    cmp #MAP_H
    JCS pl_bad
    sta st_y
    lda #1
    sta st_set
    jmp pl_ok

; SPAWN <x> <y>: an extra enemy on that map cell, on every level
pl_spawn:
    lda spn_cnt
    cmp #SPAWN_MAX
    JCS pl_bad              ; a fourth would not fit the enemy table
    jsr p_spawn_cell
    JCS pl_bad
    lda p_lev
    JNF pl_sp_all
    jsr sp_add              ; a LEVEL line put the scope on one level
    JCS pl_bad
    jmp pl_sp_act
pl_sp_all:
    lda #1
    sta sp_li
pl_sp_al:
    lda sp_li
    jsr sp_add
    JCS pl_bad              ; a fourth would not fit that level's list
    inc sp_li
    lda sp_li
    cmp #(LEVELS+1)
    bcc pl_sp_al
pl_sp_act:
    ldx spn_cnt
    lda sp_v
    sta spn_x,x
    lda sp_v+1
    sta spn_y,x
    inc spn_cnt
    jmp pl_ok

; SPAWN <x> <y> on a LEVEL line: only that level gets the extra enemy
pl_lev_spawn:
    jsr p_spawn_cell
    JCS pl_bad
    lda p_lev
    jsr sp_add
    JCS pl_bad
    ldx spn_cnt
    cpx #SPAWN_MAX
    JCS pl_bad
    lda sp_v
    sta spn_x,x
    lda sp_v+1
    sta spn_y,x
    inc spn_cnt
    jmp pl_ok

; read the two cell numbers of a SPAWN line into sp_v/sp_v+1
p_spawn_cell:
    jsr p_skip_sp
    jsr p_read_num
    JCS psc_bad
    cmp #MAP_W
    JCS psc_bad
    sta sp_v
    jsr p_skip_sp
    jsr p_read_num
    JCS psc_bad
    cmp #MAP_H
    JCS psc_bad
    sta sp_v+1
    clc
    rts
psc_bad:
    sec
    rts

; A = level 1..3: append sp_v/sp_v+1 to that level's own list
sp_add:
    sec
    sbc #1
    cmp #LEVELS
    JCS spa_bad
    sta sp_t
    asl a
    clc
    adc sp_t
    sta sp_b
    ldx sp_t
    lda lsp_cnt,x
    cmp #SPAWN_MAX
    JCS spa_bad
    clc
    adc sp_b
    tay
    lda sp_v
    sta lsp_x,y
    lda sp_v+1
    sta lsp_y,y
    ldx sp_t
    inc lsp_cnt,x
    clc
    rts
spa_bad:
    sec
    rts

; copy the running level's SPAWN cells into the list the game plays from
lev_spawn_load:
    lda level
    JNF lsl_one
    cmp #(LEVELS+1)
    bcc lsl_ok
lsl_one:
    lda #1
lsl_ok:
    sec
    sbc #1
    sta sp_t
    asl a
    clc
    adc sp_t
    sta sp_b
    ldx sp_t
    lda lsp_cnt,x
    sta spn_cnt
    ldx #0
lsl_l:
    cpx spn_cnt
    bcs lsl_out
    txa
    clc
    adc sp_b
    tay
    lda lsp_x,y
    sta spn_x,x
    lda lsp_y,y
    sta spn_y,x
    inx
    jmp lsl_l
lsl_out:
    rts

; COUNTER <name> <n>: a number the game itself changes while it runs
pl_counter:
    jsr p_skip_sp
    jsr p_read_tok
    sty fv_p
    lda tlen
    JNF pl_bad
    cmp #VAR_W
    JCS pl_bad
    jsr p_cnt_find
    bcs pcn_have
    ldx cnt_cnt
    cpx #CNT_MAX
    JCS pl_bad
    inc cnt_cnt
pcn_have:
    stx fv_i
    txa
    asl a
    asl a
    clc
    adc fv_i
    tax
    ldy #0
pcn_nm:
    lda tokbuf,y
    sta cnt_nam,x
    cmp #0
    beq pcn_val
    iny
    inx
    jmp pcn_nm
pcn_val:
    lda fv_i
    sta pamt
    ldy fv_p
    jsr p_skip_sp
    jsr p_read_snum
    JCS pl_bad
    ldx pamt
    sta cnt_ini,x
    sta cnt_val,x
    jmp pl_ok

; ORDER <a> <b> <c>: which of the three maps each level plays
pl_order:
    ldx #0
po_l:
    jsr p_skip_sp
    jsr p_read_num
    JCS pl_bad
    cmp #1
    JCC pl_bad
    cmp #4
    JCS pl_bad
    sta ord_tab,x
    inx
    cpx #3
    bne po_l
    jmp pl_ok

pl_event:
    jsr p_skip_sp
    jsr p_read_tok
    jsr p_match_ev
    JNF pl_bad
    sta pev
    jsr p_skip_sp
    jsr p_read_tok
    jsr p_match_ac
    JNF pl_bad
    sta pac
    cmp #AC_ADD
    JNF pl_ev_add
    jsr p_skip_sp
    sty fv_y                ; a number, or a counter read while the game runs
    jsr p_read_tok
    jsr p_cnt_find
    bcc pl_ev_num
    txa
    sta pamt                ; the counter's slot
    lda pac
    ora #AC_CNT
    sta pac
    jmp pl_ev_store
pl_ev_num:
    ldy fv_y
    jsr p_read_snum
    bcs pl_bad
    sta pamt                ; signed: keep the value A, not pval
    jmp pl_ev_store
pl_ev_add:
    jsr p_skip_sp
    jsr p_read_tok
    sty fv_p                ; just past the name: p_cnt_find uses Y
    jsr p_cnt_find
    bcc pl_bad              ; ADD needs a counter that was defined
    txa
    ora #AC_CADD
    sta pac
    ldy fv_p
    jsr p_skip_sp
    jsr p_read_snum
    bcs pl_bad
    sta pamt
pl_ev_store:
    ldx evt_cnt
    cpx #EVT_MAX
    bcs pl_ok               ; table full: extra rules are dropped
    lda evt_cnt
    asl a
    clc
    adc evt_cnt
    tay
    lda pev
    sta evt_tab,y
    lda pac
    sta evt_tab+1,y
    lda pamt
    sta evt_tab+2,y
    inc evt_cnt
pl_ok:
    clc
    rts
pl_bad:
    sec
    rts

; skip spaces from Y upwards
p_skip_sp:
    cpy #SCRIPT_W
    bcs pss_out
    lda (dst),y
    beq pss_out
    cmp #' '
    bne pss_out
    iny
    jmp p_skip_sp
pss_out:
    rts

; read a token into tokbuf, upper-cased; tlen = length
p_read_tok:
    lda #0
    sta tlen
prt_l:
    cpy #SCRIPT_W
    bcs prt_done
    lda (dst),y
    beq prt_done
    cmp #' '
    beq prt_done
    cmp #'+'                ; a sum starts its next term here
    beq prt_done
    cmp #'-'
    beq prt_done
    cmp #'a'
    bcc prt_st
    cmp #('z'+1)
    bcs prt_st
    and #$5f                ; fold to upper case
prt_st:
    ldx tlen
    cpx #10
    bcs prt_sk
    sta tokbuf,x
    inc tlen
prt_sk:
    iny
    jmp prt_l
prt_done:
    ldx tlen
    lda #0
    sta tokbuf,x
    lda tlen
    rts

; one term from Y: decimal digits, or the name of a VAR. A = value,
; carry set when the line has neither there.
p_num_term:
    lda #0
    sta pval
    sta pdigits
ptm_l:
    cpy #SCRIPT_W
    bcs ptm_done
    lda (dst),y
    cmp #'0'
    bcc ptm_done
    cmp #('9'+1)
    bcs ptm_done
    sec
    sbc #'0'
    sta tmp2
    lda pval                ; pval = pval*10 + digit
    asl a
    sta tmp4
    asl a
    asl a
    clc
    adc tmp4
    clc
    adc tmp2
    sta pval
    inc pdigits
    iny
    jmp ptm_l
ptm_done:
    lda pdigits
    beq ptm_var
    lda pval
    clc
    rts
ptm_var:
    jsr p_find_var          ; a name given to VAR is a number too
    rts

; a number position from Y: terms joined by + or -, e.g. 3, HOP+1, 9-2.
; A = value and carry clear, or carry set when there is no term or a sign
; with nothing after it.
p_read_num:
    jsr p_num_term
    bcs prn_out
    sta pacc
prn_op:
    cpy #SCRIPT_W
    bcs prn_end
    lda (dst),y
    cmp #'+'
    beq prn_plus
    cmp #'-'
    beq prn_minus
    jmp prn_end
prn_plus:
    iny
    jsr p_skip_sp
    jsr p_num_term
    bcs prn_err
    clc
    adc pacc
    sta pacc
    jmp prn_op
prn_minus:
    iny
    jsr p_skip_sp
    jsr p_num_term
    bcs prn_err
    sta tmp3
    lda pacc
    sec
    sbc tmp3
    sta pacc
    jmp prn_op
prn_end:
    lda pacc
    clc
    rts
prn_err:
    sec
prn_out:
    rts

; carry set and X = the slot when tokbuf names a variable
p_var_find:
    lda #0
    sta fv_i
pvf_l:
    ldx fv_i
    cpx var_cnt
    bcs pvf_no
    txa
    asl a
    asl a
    clc
    adc fv_i                ; slot*VAR_W
    tax
    ldy #0
pvf_c:
    lda tokbuf,y
    cmp var_nam,x
    bne pvf_n
    cmp #0
    beq pvf_yes
    iny
    inx
    jmp pvf_c
pvf_n:
    inc fv_i
    jmp pvf_l
pvf_yes:
    ldx fv_i
    sec
    rts
pvf_no:
    clc
    rts

; carry set and X = the slot when tokbuf names a run-time counter
p_cnt_find:
    lda #0
    sta fv_i
pcf_l:
    ldx fv_i
    cpx cnt_cnt
    bcs pcf_no
    txa
    asl a
    asl a
    clc
    adc fv_i                ; slot*VAR_W
    tax
    ldy #0
pcf_c:
    lda tokbuf,y
    cmp cnt_nam,x
    bne pcf_n
    cmp #0
    beq pcf_yes
    iny
    inx
    jmp pcf_c
pcf_n:
    inc fv_i
    jmp pcf_l
pcf_yes:
    ldx fv_i
    sec
    rts
pcf_no:
    clc
    rts

; a number position: decimal digits, or the name of a VAR
p_find_var:
    sty fv_y
    jsr p_read_tok
    sty fv_p
    lda tlen
    JNF pfv_no
    jsr p_var_find
    bcc pfv_no
    lda var_val,x
    ldy fv_p                ; the token stays read
    clc
    rts
pfv_no:
    ldy fv_y
    sec
    rts

; optional sign then decimal, two's complement in A
p_read_snum:
    lda (dst),y
    cmp #'-'
    beq prs_neg
    cmp #'+'
    bne prs_pos
    iny
prs_pos:
    jsr p_read_num
    rts
prs_neg:
    iny
    jsr p_read_num
    bcs prs_out
    eor #$ff
    clc
    adc #1
    rts
prs_out:
    rts

; A = 1..n for the matching name in the table at src, 0 when none match
p_match:
    sty pm_y                ; the caller keeps reading the line from Y
    stx pm_n
    lda #0
    sta pm_i
pm_l:
    lda pm_i
    cmp pm_n
    bcs pm_none
    asl a
    tay
    lda (src),y
    sta pnptr
    iny
    lda (src),y
    sta pnptr+1
    jsr tok_eq
    bcc pm_hit
    inc pm_i
    jmp pm_l
pm_none:
    lda #0
    jmp pm_out
pm_hit:
    lda pm_i
    clc
    adc #1
pm_out:
    ldy pm_y                ; restore the line position
    rts
p_match_kw:
    lda #<kwn_tab
    sta src
    lda #>kwn_tab
    sta src+1
    ldx #21
    jmp p_match
p_match_ev:
    lda #<evn_tab
    sta src
    lda #>evn_tab
    sta src+1
    ldx #4
    jmp p_match
p_match_ac:
    lda #<acn_tab
    sta src
    lda #>acn_tab
    sta src+1
    ldx #3
    jmp p_match

; carry clear when tokbuf equals the zero-terminated string at pnptr
tok_eq:
    ldy #0
te_l:
    lda tokbuf,y
    cmp (pnptr),y
    bne te_ne
    cmp #0
    beq te_eq
    iny
    bne te_l
te_ne:
    sec
    rts
te_eq:
    clc
    rts

; A = event: apply every matching rule in evt_tab
script_evt:
    sta sev_ev
    lda #0
    sta sev_i
sev_l:
    ldx sev_i
    cpx evt_cnt
    bcs sev_out
    lda sev_i
    asl a
    clc
    adc sev_i
    tay
    lda evt_tab,y
    cmp sev_ev
    bne sev_next
    lda evt_tab+1,y
    cmp #AC_CADD
    bcs sev_add             ; add the amount to a run-time counter
    cmp #(AC_CNT+AC_LIVES)
    bcs sev_cnt             ; the amount is a counter's value
    lda evt_tab+2,y
    sta sev_amt
    lda evt_tab+1,y
    jmp sev_apply
sev_cnt:
    lda evt_tab+2,y          ; the counter's slot, not the action number
    tax
    lda cnt_val,x
    sta sev_amt
    lda evt_tab+1,y
    and #$7f
sev_apply:
    cmp #AC_LIVES
    bne sev_score
    lda lives
    clc
    adc sev_amt
    sta lives               ; the caller tests for 0 or negative
    jmp sev_next
sev_score:
    lda score
    clc
    adc sev_amt
    bcs sev_zero            ; went below zero: clamp instead of wrapping
    sta score
    jmp sev_next
sev_zero:
    lda #0
    sta score
    jmp sev_next
sev_add:
    and #$0f
    tax
    lda evt_tab+2,y
    sta sev_amt
    lda cnt_val,x
    clc
    adc sev_amt
    sta cnt_val,x
    jsr chk_thr             ; did that cross the counter's AT threshold?
sev_next:
    inc sev_i
    jmp sev_l
sev_out:
    rts

; --------------------------------------------------------- script editor
edit_script:
    lda #0
    sta sx_line
    sta sx_col
    sta sx_err
    jsr script_parse        ; show the values the current text compiles to
    jsr sed_all
sed_wait:
    jsr getkey
    K 1, $10                ; ESC compiles the text and returns to the menu
    JIF sed_esc
    K 7, $20                ; RETURN: next line
    JIF sed_ret
    K 5, $20                ; DEL: erase the character to the left
    JIF sed_del
    K 4, $08
    JIF sed_up
    K 4, $40
    JIF sed_down
    K 4, $20
    JIF sed_left
    K 4, $80
    JIF sed_right
    jsr sed_type
    jmp sed_wait
sed_up:
    lda sx_line
    JNF sed_wait
    dec sx_line
    jmp sed_full
sed_down:
    lda sx_line
    cmp #(SCRIPT_LINES-1)
    JCS sed_wait
    inc sx_line
    jmp sed_full
sed_left:
    lda sx_col
    JNF sed_wait
    dec sx_col
    jmp sed_full
sed_right:
    lda sx_col
    cmp #(SCRIPT_W-1)
    JCS sed_wait
    inc sx_col
    jmp sed_full
sed_ret:
    lda sx_line
    clc
    adc #1
    cmp #SCRIPT_LINES
    JCS sed_wait
    sta sx_line
    lda #0
    sta sx_col
    jmp sed_full
sed_del:
    lda sx_col
    JNF sed_wait
    dec sx_col
    lda sx_line
    jsr sp_getptr
    ldy sx_col
sdl_l:
    iny
    cpy #SCRIPT_W
    bcs sed_full
    lda (dst),y
    dey
    sta (dst),y
    beq sed_full
    iny
    jmp sdl_l
sed_esc:
    lda sx_err
    bne sed_out              ; a second ESC leaves a script that still has errors
    jsr script_parse
    bcc sed_good
    lda #1
    sta sx_err
    PTXT 27, 1, s_sed_bad
    lda sp_ln
    clc
    adc #1
    ldx #11
    ldy #27
    jsr putnum3
    jmp sed_wait
sed_good:
    PTXT 27, 1, s_sed_ok
    jsr sed_status
    jmp sed_wait
sed_out:
    lda #0
    sta sx_err
    jmp main_menu
sed_full:
    jsr sed_all
    jmp sed_wait

; any printable key pressed becomes the character at the cursor
sed_type:
    lda #0
    sta tmp4                ; matrix row
sdt_r:
    lda #0
    sta tmp3                ; matrix column
sdt_c:
    lda tmp4
    asl a
    asl a
    asl a
    clc
    adc tmp3
    tay
    lda keymap,y
    beq sdt_n
    sta tmp5
    lda tmp3
    tay
    lda bitmask,y
    sta tmp2
    lda tmp4
    ldx tmp2
    jsr kchk
    beq sdt_n
    lda tmp5
    jmp sed_put
sdt_n:
    inc tmp3
    lda tmp3
    cmp #8
    bcc sdt_c
    inc tmp4
    lda tmp4
    cmp #8
    bcc sdt_r
    jmp sed_wait

; A = character: overwrite at the cursor and step right
sed_put:
    sta tmp4
    lda sx_line
    jsr sp_getptr
    ldy sx_col
    lda tmp4
    sta (dst),y
    lda sx_col
    cmp #(SCRIPT_W-1)
    bcs sed_put2
    inc sx_col
sed_put2:
    jsr sed_status
    lda sx_line
    jsr sed_line
    jmp sed_wait

sed_all:
    jsr cls
    PTXT 0, 1, s_scrh
    PTXT 1, 1, s_scrh2
    lda #0
    sta sx_ln
sed_all_l:
    lda sx_ln
    jsr sed_line
    inc sx_ln
    lda sx_ln
    cmp #SCRIPT_LINES
    bcc sed_all_l
    jmp sed_status

; A = line: draw it at row line+2, the cursor cell in inverse video
sed_line:
    sta sx_ln
    jsr sp_getptr
    lda dst
    sta src
    lda dst+1
    sta src+1
    lda sx_ln
    clc
    adc #2
    sta sr
    lda #0
    sta sx_i
sln_l2:
    ldy sx_i
    lda (src),y
    bne sln_have
    lda #32
sln_have:
    sta tmp5
    lda sx_line
    cmp sx_ln
    bne sln_put
    lda sx_col
    cmp sx_i
    bne sln_put
    lda tmp5
    ora #$80                ; inverse video marks the cursor
    sta tmp5
sln_put:
    lda sx_i
    clc
    adc #2
    tax
    lda sr
    ldy tmp5
    jsr put1
    inc sx_i
    lda sx_i
    cmp #SCRIPT_W
    bcc sln_l2
    rts

sed_status:
    PTXT 22, 1, s_scra
    lda cfg_tab+CFG_DIRS
    ldx #6
    ldy #22
    jsr putnum3
    lda cfg_tab+CFG_JUMP
    ldx #15
    ldy #22
    jsr putnum3
    lda cfg_tab+CFG_WALL
    ldx #24
    ldy #22
    jsr putnum3
    PTXT 23, 1, s_scrb
    lda cfg_tab+CFG_PICK
    ldx #6
    ldy #23
    jsr putnum3
    lda cfg_tab+CFG_GOAL
    ldx #15
    ldy #23
    jsr putnum3
    lda sx_line
    clc
    adc #1
    ldx #24
    ldy #23
    jsr putnum3
    lda sx_col
    clc
    adc #1
    ldx #32
    ldy #23
    jsr putnum3
    PTXT 24, 1, s_scrc
    lda cfg_tab+CFG_LIVES
    ldx #7
    ldy #24
    jsr putnum3
    lda cfg_tab+CFG_LEVELS
    ldx #18
    ldy #24
    jsr putnum3
    lda cfg_tab+CFG_SPEED
    ldx #28
    ldy #24
    jsr putnum3
    PTXT 25, 1, s_res
    lda cfg_tab+CFG_RESW
    ldx #6
    ldy #25
    jsr putnum3
    lda #25
    ldx #10
    ldy #'X'
    jsr put1
    lda cfg_tab+CFG_RESH
    ldx #12
    ldy #25
    jsr putnum3
    PTXT 25, 17, s_coll
    lda cfg_tab+CFG_COLL
    ldx #26
    ldy #25
    jsr putnum3
    PTXT 26, 1, s_scrd
    lda cfg_tab+CFG_SCROLL
    ldx #9
    ldy #26
    jsr putnum3
    PTXT 26, 13, s_spd
    lda cfg_tab+CFG_SPEED2
    ldx #18
    ldy #26
    jsr putnum3
    PTXT 26, 22, s_para
    lda cfg_tab+CFG_PDIR
    ldx #27
    ldy #26
    jsr putnum3
    lda cfg_tab+CFG_PDIR+1
    ldx #31
    ldy #26
    jsr putnum3
    lda cfg_tab+CFG_PDIR+2
    ldx #35
    ldy #26
    jsr putnum3
    rts

; ------------------------------------------------------------------ strings
s_banner:   .byte "ORIC GAME DESIGNER",0
s_menu:     .byte "1 SPRITES   2 TILES   3 MAP",0
s_menu2:    .byte "4 SOUND  5 PLAY  6 SAVE  7 GAME",0
s_menu3:    .byte "8 LOAD  9 DISK SAVE  0 DISK LOAD",0
s_hint:     .byte "PICK A NUMBER OR LETTER",0
s_gfx:      .byte "SPRITE EDITOR  N=NEXT  SPACE=DRAW",0
s_gfx2:     .byte "ARROWS MOVE  SPACE  ESC=MENU",0
s_map:      .byte "MAP  ARROWS  SPACE  P=TILE  ESC",0
s_maphint:  .byte "TILE:",0
s_snd:      .byte "SOUND 3CH  SPACE  UP/DN  N CH  P PLAY",0
s_snd2:     .byte "P:    V:    N:  1/2=VOL 3=NOISE",0
s_play:     .byte "SCORE:000  LIVES:000  LEVEL:000",0
s_over:     .byte "GAME OVER - PRESS A KEY",0
s_saving:   .byte "SAVING DESIGN TO TAPE...",0
s_dsave:    .byte "SAVING DESIGN TO DISK...",0
s_dload:    .byte "LOADING DESIGN FROM DISK...",0
s_saved:    .byte "DONE - PRESS A KEY",0
s_done:     .byte "DONE - PRESS A KEY",0
s_sum:      .byte "SUM:",0
s_dbad:     .byte "LOAD FAILED - BAD CHECKSUM",0
s_dretry:   .byte "ESC GIVES UP  OTHERS RETRY",0
s_dsalv:    .byte "S SALVAGES THE SLOTS ANYWAY",0
s_salv:     .byte "SALVAGED - NO HEADER",0
s_slva:     .byte "SLOT A  -  UNVERIFIED",0
s_slvb:     .byte "SLOT B  -  UNVERIFIED",0
s_slot_a:   .byte "SLOT A  -  THIS COPY",0
s_slot_b:   .byte "SLOT B  -  THIS COPY",0
s_slot_ap:  .byte "SLOT A  -  PREVIOUS COPY",0
s_slot_bp:  .byte "SLOT B  -  PREVIOUS COPY",0
s_name:     .byte "DESIGN",0
s_type:     .byte "G GAME TYPE:",0
s_tmaze:    .byte "MAZE",0
s_trun:     .byte "RUN AND JUMP",0
s_tinv:     .byte "INVADE",0
s_clear:    .byte "LEVEL COMPLETE - PRESS A KEY",0
s_score:    .byte "SCORE",0
s_lives:    .byte "LIVES",0
s_goal:     .byte "GOAL",0
s_goal2:    .byte "RIGHT",0
s_wave:     .byte "WAVE",0
s_level:    .byte "LEVEL",0
s_menu4:    .byte "S SCRIPT RULES (PSEUDOCODE)",0
s_scrh:     .byte "SCRIPT - RULES FOR THIS GAME",0
s_scrh2:    .byte "RET NEW LINE  DEL BACK  ESC COMPILES",0
s_scra:     .byte "DIRS:    JUMP:    WALL:",0
s_scrb:     .byte "PICK:    GOAL:    LINE:    COL:",0
s_scrc:     .byte "LIVES:    LEVELS:    SPEED:",0
s_scrd:     .byte "SCROLL:",0
s_spd:      .byte "SPD:",0
s_para:     .byte "PARA:",0
s_res:      .byte "RES:",0
s_coll:     .byte "COLLIDE:",0
s_sed_ok:   .byte "COMPILED - THE RULES ARE ACTIVE",0
s_sed_bad:  .byte "BAD LINE",0
s_rl1:      .byte "LIVES:     LEVELS:     SPEED:",0
s_rl2:      .byte "DIRS:     JUMP:     WALL:",0
s_rl3:      .byte "PICK:     GOAL:     COLLIDE:",0
s_scrl:     .byte "SCROLL:",0
s_psp:      .byte "SPEED:",0
s_xcol:     .byte "X",0
s_auto:     .byte "AUTO",0
s_rbad:     .byte "SCRIPT BAD LINE:",0
s_spawn:    .byte "SPAWNS:       START:",0
s_eng:      .byte "ENGINE",0
s_test:     .byte "SELF TEST",0
s_pass:     .byte "PASS",0
s_fail:     .byte "FAIL",0
s_px:       .byte "PX",0
s_sc:       .byte "SC",0
s_py:       .byte "PY",0
s_gr:       .byte "GR",0
s_fc:       .byte "FC",0
s_tf:       .byte "TF",0
s_ev:       .byte "EV",0
s_lv:       .byte "LV",0
s_dsp:      .byte "SPD",0
s_ddr:      .byte "DIR",0
s_dln:      .byte "LN",0

type_names: .word s_tmaze, s_trun, s_tinv
; the default rules program, loaded into the script editor at boot
d_lives:    .byte "LIVES 3",0
d_levels:   .byte "LEVELS 3",0
d_speed:    .byte "SPEED 4",0
d_dirs:     .byte "DIRS 0",0
d_jump:     .byte "JUMP 3",0
d_wall:     .byte "WALL 3",0
d_pick:     .byte "PICK 1",0
d_goal:     .byte "GOAL 2",0
d_coll:     .byte "COLLIDE 0",0
d_scroll:   .byte "SCROLL 3 8",0
d_res:      .byte "RES 0 0",0
d_para:     .byte "PARALLAX 1 0 1",0
d_pick_ev:  .byte "ON PICK SCORE 1",0
d_kill_ev:  .byte "ON KILL SCORE 10",0
d_hit_ev:   .byte "ON HIT LIVES -1",0
d_lvl2:     .byte "LEVEL 2 SPEED 2",0
d_lvl3:     .byte "LEVEL 3 DIRS 2",0
d_rep:      .byte "REPEAT 2",0
d_hit_sc:   .byte "ON HIT SCORE 5",0
d_end:      .byte "END",0
; the invade sample's own last lines: a counter, its threshold and a target
d_c_hits:   .byte "COUNTER HITS 0",0
d_h_add:    .byte "ON KILL ADD HITS 1",0
d_at_h:     .byte "AT HITS 1",0
d_sp_inv:   .byte "SPAWN 27 8",0
; keyword, event and action names looked up by the parser
kwn_tab:    .word k_lives, k_levels, k_speed, k_dirs, k_jump, k_wall, k_pick, k_goal
            .word k_res, k_coll, k_scroll, k_para
            .word k_var, k_repeat, k_end, k_level
            .word k_start, k_spawn, k_counter, k_order, k_at
kwn_args:   .byte 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 2, 3, 0, 0, 0, 0, 0, 0, 0, 0
            .byte 0
k_lives:    .byte "LIVES",0
k_levels:   .byte "LEVELS",0
k_speed:    .byte "SPEED",0
k_dirs:     .byte "DIRS",0
k_jump:     .byte "JUMP",0
k_wall:     .byte "WALL",0
k_pick:     .byte "PICK",0
k_goal:     .byte "GOAL",0
k_res:      .byte "RES",0
k_coll:     .byte "COLLIDE",0
k_scroll:   .byte "SCROLL",0
k_para:     .byte "PARALLAX",0
k_var:      .byte "VAR",0
k_repeat:   .byte "REPEAT",0
k_end:      .byte "END",0
k_level:    .byte "LEVEL",0
k_start:    .byte "START",0
k_spawn:    .byte "SPAWN",0
k_counter:  .byte "COUNTER",0
k_order:    .byte "ORDER",0
k_at:       .byte "AT",0
; which cfg slots repeat per level, and which keywords LEVEL accepts
lev_base:   .byte CFG_LIVES, CFG_SPEED, CFG_DIRS, CFG_JUMP, CFG_WALL, CFG_PICK
            .byte CFG_GOAL, CFG_COLL, CFG_RESW, CFG_RESH, CFG_SCROLL, CFG_SPEED2
; LEVEL takes keywords 1..11 (2 = LEVELS is refused), each starting at
; lev_kf[kw-1] and reading lev_kn[kw-1] numbers (RES and SCROLL take two)
lev_kf:     .byte 0, 0, 1, 2, 3, 4, 5, 6, 8, 7, 10
lev_kn:     .byte 1, 0, 1, 1, 1, 1, 1, 1, 2, 1, 2
evn_tab:    .word e_hit, e_pick, e_kill, e_clear
e_hit:      .byte "HIT",0
e_pick:     .byte "PICK",0
e_kill:     .byte "KILL",0
e_clear:    .byte "CLEAR",0
acn_tab:    .word a_lives, a_score, a_add
a_lives:    .byte "LIVES",0
a_score:    .byte "SCORE",0
a_add:      .byte "ADD",0
; the matrix of the Oric keyboard: keymap[row*8+column] = ASCII, 0 = not text
keymap:     .byte "7","N","5","V",0,"1","X","3"
            .byte "J","T","R","F",0,"Q","D",0
            .byte "M","6","B","4",0,"Z","2","C"
            .byte "K","9",";","-",0,0,0,0
            .byte " ",",",".",0,0,0,0,0
            .byte "U","I","O","P",0,0,"]","["
            .byte "Y","H","G","E",0,"A","S","W"
            .byte "8","L","0","/",0,0,0,"="
; formation offsets for the 15 invaders (5 columns, 3 rows)
inv_off_c:  .byte 0,2,4,6,8, 0,2,4,6,8, 0,2,4,6,8
inv_off_r:  .byte 0,0,0,0,0, 2,2,2,2,2, 4,4,4,4,4
; map offsets for the three levels (480 bytes each)
map_offs_lo: .byte 0, $e0, $c0
map_offs_hi: .byte 0, 1, 3
; sound effects: period, length in frames, noise flag
sfx_per:    .word 200, 420, 90, 55
sfx_len:    .byte 5, 7, 4, 12
sfx_noise:  .byte 0, 0, 1, 1

; ---------------------------------------------------------------- self test
; Built with -D AUTOTEST=1. Drives the engines with a scripted key stream and
; checks the results, so gameplay can be verified without a keyboard.
run_tests:
    lda #1
    sta test_mode
    jsr cls
    PTXT 0, 2, s_test
    jsr script_sum          ; the source the guards below compare against
    lda tmp4
    sta src_sum

    ; 1: maze movement and pickups
    lda #1
    sta test_no
    lda #1
    jsr load_template
    lda #1
    sta gametype
    jsr game_init
    lda #200
    sta cool
    lda #<scr_maze
    sta test_ptr
    lda #>scr_maze
    sta test_ptr+1
    lda #0
    sta test_pos
    sta test_done
    lda #40
    sta test_frames
    jsr play_maze
    lda px
    cmp #5
    JIF tfail
        lda score
    cmp #2
    JIF tfail
    lda #81
    jsr chk_src

    ; 2: finishing a level advances to the next map
    lda #2
    sta test_no
    lda #1
    sta level
    jsr set_map
    jsr level_done
    lda level
    cmp #2
    JIF tfail
    lda map_off
    cmp #$e0
    JIF tfail
    lda map_off+1
    cmp #1
    JIF tfail
    lda #82
    jsr chk_src

    ; 3: the runner jumps and lands
    lda #3
    sta test_no
    lda #2
    jsr load_template
    lda #2
    sta gametype
    jsr game_init
    lda #1
    sta level
    jsr set_map
    lda #1
    sta px
    lda #12
    sta py
    lda #0
    sta vy
    sta frame_ctr
    lda #1
    sta grounded
    lda #<scr_jump
    sta test_ptr
    lda #>scr_jump
    sta test_ptr+1
    lda #0
    sta test_pos
    sta test_done
    lda #8
    sta test_frames
    jsr run_loop
    lda py
    cmp #12
    JCS tfail
    lda #<scr_none
    sta test_ptr
    lda #>scr_none
    sta test_ptr+1
    lda #0
    sta test_pos
    sta test_done
    lda #40
    sta test_frames
    jsr run_loop
    lda py
    cmp #12
    JIF tfail
    lda grounded
    JNF tfail
    lda #83
    jsr chk_src

    ; 4: reaching the goal advances the level
    lda #4
    sta test_no
    lda #1
    sta level
    jsr set_map
    lda #30
    sta px
    lda #12
    sta py
    lda #0
    sta vy
    sta grounded
    sta frame_ctr
    lda #<scr_right
    sta test_ptr
    lda #>scr_right
    sta test_ptr+1
    lda #0
    sta test_pos
    sta test_done
    lda #8
    sta test_frames
    jsr run_loop
    lda level
    cmp #2
    JIF tfail

    lda #84
    jsr chk_src

    ; 5: invade fires a bullet
    lda #5
    sta test_no
    lda #3
    jsr load_template
    lda #3
    sta gametype
    jsr game_init
    lda #13
    sta px
    sta py
    lda #1
    sta wave
    jsr inv_reset
    lda #<scr_fire
    sta test_ptr
    lda #>scr_fire
    sta test_ptr+1
    lda #0
    sta test_pos
    sta test_done
    lda #6
    sta test_frames
    jsr inv_loop
    lda bactive
    JNF tfail

    ; 6: a bullet kills an invader
    lda #6
    sta test_no
    lda #1
    sta bactive
    lda ifx
    sta bx
    lda ify
    clc
    adc #1
    sta by
    lda #0
    sta score
    jsr inv_bullets
    lda score
    cmp #10
    JIF tfail
    lda invcount
    cmp #14
    JIF tfail

    ; 7: the parser reads the rules the user typed
    lda #7
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_cfg1
    ldy #>ts_cfg1
    jsr script_line
    lda #1
    ldx #<ts_cfg2
    ldy #>ts_cfg2
    jsr script_line
    lda #2
    ldx #<ts_cfg3
    ldy #>ts_cfg3
    jsr script_line
    lda #3
    ldx #<ts_cfg4
    ldy #>ts_cfg4
    jsr script_line
    lda #4
    ldx #<ts_cfg5
    ldy #>ts_cfg5
    jsr script_line
    lda #5
    ldx #<ts_cfg6
    ldy #>ts_cfg6
    jsr script_line
    lda #6
    ldx #<ts_cfg7
    ldy #>ts_cfg7
    jsr script_line
    lda #7
    ldx #<ts_cfg8
    ldy #>ts_cfg8
    jsr script_line
    lda #8
    ldx #<ts_cfg9
    ldy #>ts_cfg9
    jsr script_line
    jsr script_parse
    JCS tfail
    lda cfg_tab+CFG_LIVES
    cmp #7
    JIF tfail
    lda cfg_tab+CFG_LEVELS
    cmp #2
    JIF tfail
    lda cfg_tab+CFG_WALL
    cmp #9
    JIF tfail
    lda cfg_tab+CFG_SPEED
    cmp #6
    JIF tfail
    lda evt_cnt
    cmp #1
    JIF tfail
    lda evt_tab
    cmp #EV_HIT
    JIF tfail
    lda evt_tab+2
    cmp #$fe                ; -2
    JIF tfail
    lda cfg_tab+CFG_RESW
    cmp #10
    JIF tfail
    lda cfg_tab+CFG_RESH
    cmp #8
    JIF tfail
    lda cfg_tab+CFG_COLL
    cmp #1
    JIF tfail
    lda cfg_tab+CFG_SCROLL
    cmp #1
    JIF tfail
    lda cfg_tab+CFG_SPEED2
    cmp #2
    JIF tfail
    lda cfg_tab+CFG_PDIR+1
    cmp #1
    JIF tfail
    lda cfg_tab+CFG_PSPD+1
    cmp #3
    JIF tfail

    ; 8: ON HIT LIVES -2 is applied by script_evt
    lda #8
    sta test_no
    lda #3
    sta lives
    lda #EV_HIT
    jsr script_evt
    lda lives
    cmp #1
    JIF tfail

    ; 9: LEVELS 2 wraps the level progression after two maps
    lda #9
    sta test_no
    lda #1
    sta level
    jsr level_done
    lda level
    cmp #2
    JIF tfail
    jsr level_done
    lda level
    cmp #1
    JIF tfail

    ; 10: COLLIDE 1 makes a ghost one cell away count as a hit
    lda #10
    sta test_no
    lda #3
    sta lives
    lda #0
    sta cool
    lda px
    clc
    adc #1
    sta ex
    lda py
    sta ey
    jsr en_hit
    lda lives
    cmp #1
    JIF tfail

    ; 11-14: the view and the camera follow RES and SCROLL
    lda #0
    sta cfg_tab+CFG_RESW
    sta cfg_tab+CFG_RESH
    lda #3
    sta cfg_tab+CFG_SCROLL
    lda #8
    sta cfg_tab+CFG_SPEED2
    lda #12
    sta px
    sta py
    jsr run_render
    lda #11
    sta test_no
    lda vw
    cmp #16
    JIF tfail
    lda #12
    sta test_no
    lda vh
    cmp #11
    JIF tfail
    lda #13
    sta test_no
    lda camx
    cmp #4
    JIF tfail
    lda #14
    sta test_no
    lda camy
    cmp #4
    JIF tfail
    ; 15: the scrolling view draws the run course's ground row
    lda #15
    sta test_no
    lda #2
    jsr load_template
    lda #2
    sta gametype
    lda #1
    sta level
    jsr set_map
    lda #0                  ; the per-level RES above is the base rule
    sta cfg_tab+CFG_RESW
    sta cfg_tab+CFG_RESH
    lda #3
    sta cfg_tab+CFG_SCROLL
    lda #8
    sta cfg_tab+CFG_SPEED2
    lda #1
    sta px
    lda #12
    sta py
    lda #4                  ; no enemy sprites in this view
    sta en_first
    jsr run_render
    lda #16
    sta test_no
    lda #13
    ldx #0
    jsr cell_at
    cmp #3
    JIF tfail
    lda #17
    sta test_no
    lda #12                 ; view row 9 is map row 13
    ldx #12                 ; a column clear of the 3x3 player sprite
    jsr at
    ldy #0
    lda (dst),y
    cmp #(3+96)
    JIF tfail

    ; 18: the sample design's tiles really land in the charset (tile 3 = solid)
    lda #18
    sta test_no
    lda til+24
    cmp #63
    JIF tfail
    lda #19
    sta test_no
    lda #3
    jsr load_template
    lda til+24
    cmp #63
    JIF tfail
    lda #20
    sta test_no
    lda #1
    jsr load_template
    lda til+24
    cmp #63
    JIF tfail
    lda til+31
    cmp #63
    JIF tfail

    ; 21-25: LEVEL rules are in force from the moment that level starts
    lda #21
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_l1
    ldy #>ts_l1
    jsr script_line
    lda #1
    ldx #<ts_l2
    ldy #>ts_l2
    jsr script_line
    lda #2
    ldx #<ts_l3
    ldy #>ts_l3
    jsr script_line
    jsr script_parse
    JCS tfail
    lda #22
    sta test_no
    lda #1
    sta level
    jsr set_map
    lda cfg_tab+CFG_SPEED
    cmp #5
    JIF tfail
    lda #23
    sta test_no
    lda cfg_tab+CFG_DIRS
    JIF tfail              ; level 1 was never given a DIRS
    lda #24
    sta test_no
    lda #3
    sta level
    jsr set_map
    lda cfg_tab+CFG_SPEED
    cmp #2
    JIF tfail
    lda #25
    sta test_no
    lda cfg_tab+CFG_DIRS
    cmp #2
    JIF tfail

    ; 26-29: a name from VAR stands in for its number
    lda #26
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_v1
    ldy #>ts_v1
    jsr script_line
    lda #1
    ldx #<ts_v2
    ldy #>ts_v2
    jsr script_line
    lda #2
    ldx #<ts_v3
    ldy #>ts_v3
    jsr script_line
    jsr script_parse
    JCS tfail
    lda #27
    sta test_no
    lda cfg_tab+CFG_JUMP
    cmp #2
    JIF tfail
    lda #28
    sta test_no
    lda evt_cnt
    cmp #1
    JIF tfail
    lda #29
    sta test_no
    lda evt_tab+2
    cmp #2
    JIF tfail

    ; 30-32: REPEAT ... END compiles the block the given number of times
    lda #30
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_r1
    ldy #>ts_r1
    jsr script_line
    lda #1
    ldx #<ts_r2
    ldy #>ts_r2
    jsr script_line
    lda #2
    ldx #<ts_r3
    ldy #>ts_r3
    jsr script_line
    jsr script_parse
    JCS tfail
    lda #31
    sta test_no
    lda evt_cnt
    cmp #3
    JIF tfail
    lda #32
    sta test_no
    lda #0
    sta score
    lda #EV_PICK
    jsr script_evt
    lda score
    cmp #12
    JIF tfail

    ; 33: REPEAT without END is a syntax error
    lda #33
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_o1
    ldy #>ts_o1
    jsr script_line
    lda #1
    ldx #<ts_o2
    ldy #>ts_o2
    jsr script_line
    jsr script_parse
    JCC tfail

    ; 34: RES cannot be given per level
    lda #34
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_o3
    ldy #>ts_o3
    jsr script_line
    jsr script_parse
    JCC tfail

    ; 35-36: the title card shows the compiled rules
    lda #35
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_o4
    ldy #>ts_o4
    jsr script_line
    jsr script_parse
    JCS tfail
    jsr show_rules
    lda #36
    sta test_no
    lda #9
    ldx #34
    jsr at
    ldy #0
    lda (dst),y
    cmp #'6'
    JIF tfail

    ; 37-38: a number may be a sum of numbers and VAR names
    lda #37
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_a1
    ldy #>ts_a1
    jsr script_line
    lda #1
    ldx #<ts_a2
    ldy #>ts_a2
    jsr script_line
    lda #2
    ldx #<ts_a3
    ldy #>ts_a3
    jsr script_line
    jsr script_parse
    JCS tfail
    lda cfg_tab+CFG_JUMP
    cmp #4
    JIF tfail
    lda #38
    sta test_no
    lda evt_tab+2
    cmp #5
    JIF tfail

    ; 39: a sign with nothing after it is a syntax error
    lda #39
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_a4
    ldy #>ts_a4
    jsr script_line
    jsr script_parse
    JCC tfail

    ; 40-42: LEVEL also sets the tiles and the view for one level
    lda #40
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_p1
    ldy #>ts_p1
    jsr script_line
    lda #1
    ldx #<ts_p2
    ldy #>ts_p2
    jsr script_line
    lda #2
    ldx #<ts_p3
    ldy #>ts_p3
    jsr script_line
    lda #3
    ldx #<ts_p4
    ldy #>ts_p4
    jsr script_line
    jsr script_parse
    JCS tfail
    lda #1
    sta level
    jsr set_map
    lda cfg_tab+CFG_WALL
    cmp #3
    JIF tfail
    lda #41
    sta test_no
    lda #2
    sta level
    jsr set_map
    lda cfg_tab+CFG_WALL
    cmp #5
    JIF tfail
    lda cfg_tab+CFG_RESW
    cmp #12
    JIF tfail
    lda cfg_tab+CFG_RESH
    cmp #6
    JIF tfail
    lda #42
    sta test_no
    lda #3
    sta level
    jsr set_map
    lda cfg_tab+CFG_SCROLL
    cmp #1
    JIF tfail
    lda cfg_tab+CFG_SPEED2
    cmp #4
    JIF tfail
    lda cfg_tab+CFG_WALL
    cmp #3
    JIF tfail

    ; 43: a fourth SPAWN does not fit the enemy table
    lda #43
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_s1
    ldy #>ts_s1
    jsr script_line
    lda #1
    ldx #<ts_s2
    ldy #>ts_s2
    jsr script_line
    lda #2
    ldx #<ts_s3
    ldy #>ts_s3
    jsr script_line
    lda #3
    ldx #<ts_s5
    ldy #>ts_s5
    jsr script_line
    lda #4
    ldx #<ts_s6
    ldy #>ts_s6
    jsr script_line
    jsr script_parse
    JCC tfail

    ; 44-46: START and SPAWN reach the maze
    lda #44
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_s1
    ldy #>ts_s1
    jsr script_line
    lda #1
    ldx #<ts_s2
    ldy #>ts_s2
    jsr script_line
    lda #2
    ldx #<ts_s3
    ldy #>ts_s3
    jsr script_line
    lda #3
    ldx #<ts_s4
    ldy #>ts_s4
    jsr script_line
    jsr script_parse
    JCS tfail
    lda #0
    sta test_done
    sta test_frames
    lda #<scr_none
    sta test_ptr
    lda #>scr_none
    sta test_ptr+1
    lda #0
    sta test_pos
    jsr play_maze
    lda px
    cmp #7
    JIF tfail
    lda py
    cmp #9
    JIF tfail
    lda #45
    sta test_no
    jsr init_enemies        ; fresh positions, so a step cannot move them
    lda en_cnt
    cmp #6
    JIF tfail
    lda ex+4
    cmp #20
    JIF tfail
    lda ey+4
    cmp #5
    JIF tfail
    lda #46
    sta test_no
    lda #3
    sta lives
    lda #0
    sta cool
    lda px
    sta ex+4
    lda py
    sta ey+4
    jsr en_hit
    lda lives
    cmp #2
    JIF tfail
    lda px
    cmp #7
    JIF tfail

    ; 47: the title card counts the spawns
    lda #47
    sta test_no
    jsr show_rules
    lda #19
    ldx #12
    jsr at
    ldy #0
    lda (dst),y
    cmp #'2'
    JIF tfail

    ; 48: a run-time counter is raised by ADD and read back by SCORE
    lda #48
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_c1
    ldy #>ts_c1
    jsr script_line
    lda #1
    ldx #<ts_c2
    ldy #>ts_c2
    jsr script_line
    lda #2
    ldx #<ts_c3
    ldy #>ts_c3
    jsr script_line
    jsr script_parse
    JCS tfail
    jsr game_init
    lda #EV_PICK
    jsr script_evt
    lda #EV_KILL
    jsr script_evt
    lda score
    cmp #3
    JIF tfail

    ; 49: ADD needs a counter that was defined
    lda #49
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_c4
    ldy #>ts_c4
    jsr script_line
    jsr script_parse
    JCC tfail

    ; 50: ORDER chooses which map each level plays
    lda #50
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_o5
    ldy #>ts_o5
    jsr script_line
    jsr script_parse
    JCS tfail
    lda #1
    sta level
    jsr set_map
    lda map_off
    cmp #$c0
    JIF tfail
    lda map_off+1
    cmp #3
    JIF tfail
    lda #2
    sta level
    jsr set_map
    lda map_off
    JIF tfail
    lda map_off+1
    JIF tfail

    ; 51: ORDER only takes the three maps
    lda #51
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_o6
    ldy #>ts_o6
    jsr script_line
    jsr script_parse
    JCC tfail

    ; 52: LEVEL 2 LIVES 5 resets the count only when level 2 starts
    lda #52
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_o7
    ldy #>ts_o7
    jsr script_line
    lda #1
    ldx #<ts_o8
    ldy #>ts_o8
    jsr script_line
    jsr script_parse
    JCS tfail
    lda #1
    sta level
    lda #1
    sta lives
    jsr set_map
    lda lives
    cmp #1
    JIF tfail
    lda #2
    sta level
    jsr set_map
    lda lives
    cmp #5
    JIF tfail

    ; 53: SPAWN puts extra invaders in the invade game
    lda #53
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_i1
    ldy #>ts_i1
    jsr script_line
    lda #1
    ldx #<ts_c5
    ldy #>ts_c5
    jsr script_line
    jsr script_parse
    JCS tfail
    lda #3
    sta gametype
    jsr game_init
    lda #13
    ldx #13
    jsr player_start
    lda #1
    sta wave
    jsr inv_reset
    lda invcount
    cmp #16
    JIF tfail
    lda ialive+INV_N
    JNF tfail

    ; 54: a bullet kills the spawned invader and pays for it
    lda #54
    sta test_no
    lda #0
    sta score
    lda #1
    sta bactive
    lda #5
    sta bx
    lda #6
    sta by
    jsr inv_bullets
    lda invcount
    cmp #15
    JIF tfail
    lda score
    cmp #10
    JIF tfail
    lda ialive+INV_N
    JIF tfail

    ; 55: the counters are shown while the game runs
    lda #55
    sta test_no
    lda #1
    sta cnt_cnt
    ldx #0
t55_n:
    lda t55_name,x
    sta cnt_nam,x
    inx
    cpx #VAR_W
    bne t55_n
    lda #12
    sta cnt_val
    jsr cls
    lda #20
    ldx #0
    jsr draw_cnts
    lda SCREEN + 20*40 + 2 + 0
    cmp #72                 ; 'H'
    JIF tfail
    lda SCREEN + 20*40 + 2 + 4
    cmp #58                 ; ':'
    JIF tfail
    lda SCREEN + 20*40 + 2 + 5
    cmp #48                 ; '0'
    JIF tfail
    lda SCREEN + 20*40 + 2 + 7
    cmp #50                 ; '2'
    JIF tfail

    ; 56: with no COUNTER lines the playfield stays clear
    lda #56
    sta test_no
    lda #0
    sta cnt_cnt
    jsr cls
    lda #20
    ldx #0
    jsr draw_cnts
    lda SCREEN + 20*40 + 2
    cmp #32
    JIF tfail

    ; 57: a SPAWN target holds its cell until the player fires
    lda #57
    sta test_no
    lda #3
    sta gametype
    jsr game_init
    lda #1
    sta level               ; the arena plays the first level's list
    sta lsp_cnt             ; level 1's own list, which inv_reset loads
    lda #20
    sta lsp_x
    lda #10
    sta lsp_y
    lda #13
    ldx #13
    jsr player_start
    lda #1
    sta wave
    jsr inv_reset
    jsr inv_move
    lda spn_x
    cmp #20
    JIF tfail

    ; 58: once a bullet is fired it marches with the formation
    lda #58
    sta test_no
    lda #0
    sta bactive
    sta bactive+1
    sta bactive+2
    jsr inv_shoot
    jsr inv_move
    lda spn_x
    cmp #21
    JIF tfail
    jsr inv_move
    lda spn_x
    cmp #22
    JIF tfail

    ; 59: a counter crossing its AT threshold flashes the message once
    lda #59
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_c1
    ldy #>ts_c1
    jsr script_line
    lda #1
    ldx #<ts_t1
    ldy #>ts_t1
    jsr script_line
    lda #2
    ldx #<ts_c2
    ldy #>ts_c2
    jsr script_line
    jsr script_parse
    JCS tfail
    lda cnt_ini             ; game_init would seed the running value
    sta cnt_val
    lda #0
    sta msg_t
    lda #EV_PICK
    jsr script_evt
    lda cnt_val
    cmp #3
    JNF t59a
    lda #61                 ; the pick did not raise the counter to 3
    sta test_no
    jmp tfail
t59a:
    lda msg_t
    JNF t59b
    lda #62                 ; it flashed before the threshold
    sta test_no
    jmp tfail
t59b:
    lda #EV_PICK
    jsr script_evt
    lda #EV_PICK
    jsr script_evt
    lda cnt_val
    cmp #5
    JNF t59c
    lda #63                 ; three picks did not reach 5
    sta test_no
    jmp tfail
t59c:
    lda msg_t
    JIF t59d
    lda #64                 ; reaching 5 did not flash
    sta test_no
    jmp tfail
t59d:
    lda thr_set
    cmp #1
    JNF t59e
    lda #65                 ; the threshold disarmed itself
    sta test_no
    jmp tfail
t59e:
    lda #0
    sta msg_t               ; let the first flash finish
    lda #EV_PICK
    jsr script_evt
    lda msg_t
    JIF t59f
    lda #66                 ; a later crossing did not flash
    sta test_no
    jmp tfail
t59f:
    lda #10
    sta msg_t               ; a flash is already up
    lda #EV_PICK
    jsr script_evt
    lda msg_t
    cmp #10
    JNF t59g
    lda #67                 ; it restarted the flash that was showing
    sta test_no
    jmp tfail
t59g:

    ; 60: AT naming a counter that does not exist is an error
    lda #60
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_t2
    ldy #>ts_t2
    jsr script_line
    jsr script_parse
    JCC tfail

    ; 61: LEVEL 2 SPAWN puts a target on that level alone
    lda #61
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_p6
    ldy #>ts_p6
    jsr script_line
    jsr script_parse
    JCS tfail
    lda #1
    sta level
    jsr lev_spawn_load
    jsr spawn_setup
    lda en_cnt
    cmp #4
    JIF tfail              ; level 1 keeps its four ghosts
    lda #2
    sta level
    jsr lev_spawn_load
    jsr spawn_setup
    lda en_cnt
    cmp #5
    JIF tfail
    lda ex+4
    cmp #7
    JIF tfail
    lda ey+4
    cmp #8
    JIF tfail

    ; 62: a plain SPAWN lands on every level's list
    lda #62
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_i1
    ldy #>ts_i1
    jsr script_line
    jsr script_parse
    JCS tfail
    lda lsp_cnt
    cmp #1
    JIF tfail
    lda lsp_cnt+1
    cmp #1
    JIF tfail
    lda lsp_cnt+2
    cmp #1
    JIF tfail
    lda #3
    sta level
    jsr lev_spawn_load
    jsr spawn_setup
    lda en_cnt
    cmp #5
    JIF tfail
    lda ex+4
    cmp #5
    JIF tfail
    jsr script_sum          ; the guard must see the rewrite the tests just did
    lda tmp4
    cmp src_sum
    JNF tfail

    ; 63: the bytes the saves write reach the text and the tables a design needs
    lda #63
    sta test_no
    lda #<enddata
    sec
    sbc #<(script+SCRIPT_LINES*SCRIPT_W)
    lda #>enddata
    sbc #>(script+SCRIPT_LINES*SCRIPT_W)
    bcc t63z                ; enddata stops before the end of the text
    lda #<enddata
    sec
    sbc #<(lsp_y+LEVELS*SPAWN_MAX)
    lda #>enddata
    sbc #>(lsp_y+LEVELS*SPAWN_MAX)
    bcc t63z                ; the per-level SPAWN lists sit above it
    lda #<enddata
    sec
    sbc #<(thr_val+CNT_MAX)
    lda #>enddata
    sbc #>(thr_val+CNT_MAX)
    bcs t63y                ; the AT thresholds sit above it
t63z:
    lda #70
    sta test_no
    jmp tfail
t63y:

    ; 64: the length and signature a save writes describe the image this build
    ; actually is. A number typed in by hand would drift as the program grew
    ; and make every disk it wrote unreadable.
    lda #64
    sta test_no
    lda dhead_init
    cmp #<(enddata-_start)
    JIF tfail
    lda dhead_init+1
    cmp #>(enddata-_start)
    JIF tfail

.ifdef DISK_TEST
    ; 65: a design pushed through DISK SAVE and DISK LOAD comes back whole, and
    ; the next save goes to the other slot so this copy stays readable.
    lda #65
    sta test_no
    jsr script_clear
    lda #0
    ldx #<ts_d1
    ldy #>ts_d1
    jsr script_line
    lda #1
    ldx #<ts_d2
    ldy #>ts_d2
    jsr script_line
    lda #2
    ldx #<ts_d3
    ldy #>ts_d3
    jsr script_line
    lda #3
    ldx #<ts_d4
    ldy #>ts_d4
    jsr script_line
    lda #4
    ldx #<ts_d5
    ldy #>ts_d5
    jsr script_line
    jsr script_parse
    JCS dt_x1
    lda thr_set
    cmp #1
    JIF dt_x2              ; AT did not arm the counter
    lda lsp_cnt+2
    cmp #2                 ; SPAWN 9 9 plus LEVEL 3 SPAWN 4 4
    JIF dt_x3              ; LEVEL 3 SPAWN did not reach level 3's list
    ; known bytes at both ends of the sprite, tile and map areas: a save
    ; covers the whole image, so the graphics have to come back as well
    lda #$a1
    sta spr
    sta til
    sta map
    lda #$b2
    sta spr+(SPR_COUNT*SPR_W*SPR_H*8)-1
    sta til+(TIL_COUNT*8)-1
    sta map+(MAP_W*MAP_H*LEVELS)-1
    jsr script_sum
    lda tmp4
    sta dt_exp
    jsr ds_write           ; the design goes out over track 4
    lda d_sum              ; and its XOR goes into the header
    sta dt_chk
    jsr dt_fill            ; the copy in RAM is wiped
    lda spr
    cmp #$5a
    JIF dt_x4              ; the wipe did not take, so the load proves nothing
    jsr script_sum
    lda tmp4
    cmp dt_exp
    JNF dt_x4
    jsr ds_read            ; DISK LOAD
    JCS dt_x0              ; the checksum did not match the header
    lda d_prev             ; the live copy is the one that came back
    cmp #0
    JIF dt_x0
    lda spr
    cmp #$a1
    JIF dt_x8
    jsr ds_sum             ; and the whole image has to be the one we saved
    lda d_sum
    cmp dt_chk
    JIF dt_x9
    jsr script_sum
    lda tmp4
    cmp dt_exp
    JIF dt_x5              ; the text did not come back
    lda thr_set
    cmp #1
    JIF dt_x6              ; the AT arming was lost
    lda thr_val
    cmp #2
    JIF dt_x6
    lda lsp_cnt+2
    cmp #2
    JIF dt_x7              ; level 3's SPAWN list was lost
    lda lsp_x+6            ; the plain SPAWN's cell comes first
    cmp #9
    JIF dt_x7
    lda lsp_y+6
    cmp #9
    JIF dt_x7
    lda lsp_x+7            ; then the one the LEVEL 3 line added
    cmp #4
    JIF dt_x7
    lda lsp_y+7
    cmp #4
    JIF dt_x7
    lda spr                ; the sprites came back
    cmp #$a1
    JIF dt_x8
    lda til                ; the tiles came back
    cmp #$a1
    JIF dt_x8
    lda map                ; the map came back
    cmp #$a1
    JIF dt_x8
    lda spr+(SPR_COUNT*SPR_W*SPR_H*8)-1
    cmp #$b2
    JIF dt_x8
    lda til+(TIL_COUNT*8)-1
    cmp #$b2
    JIF dt_x8
    lda map+(MAP_W*MAP_H*LEVELS)-1
    cmp #$b2
    JIF dt_x8
    lda d_trk               ; a second save must take the other slot
    sta dt_trk
    jsr ds_write
    lda d_trk
    cmp dt_trk
    JNF dt_xa
    jsr ds_read             ; and that copy must be this design too
    JCS dt_xb
    lda d_prev              ; still the live copy, not the one before
    cmp #0
    JIF dt_xb
    jsr script_sum
    lda tmp4
    cmp dt_exp
    JIF dt_xb
    jmp dt_ok
dt_x0:
    lda #80
    jmp dt_bad
dt_x1:
    lda #71
    jmp dt_bad
dt_x2:
    lda #72
    jmp dt_bad
dt_x3:
    lda #73
    jmp dt_bad
dt_x4:
    lda #74
    jmp dt_bad
dt_x5:
    lda #75
    jmp dt_bad
dt_x6:
    lda #76
    jmp dt_bad
dt_x7:
    lda #77
    jmp dt_bad
dt_x8:
    lda #78
    jmp dt_bad
dt_x9:
    lda #79
    jmp dt_bad
dt_xa:
    lda #84
    jmp dt_bad
dt_xb:
    lda #85
dt_bad:
    sta test_no
    jmp tfail
dt_ok:

    ; 66: damage the live copy, then the one before it. The first load falls
    ; back to the previous design, because the header it replaced is still on
    ; track 36; with both gone there is nothing left and the load has to stop.
    lda #66
    sta test_no
    lda d_trk               ; the copy the last save went to
    sta dt_trk
    jsr dseek
    lda #2                  ; sector 2: its first 256 bytes
    sta $0312
    lda #$a0                ; write sector
    sta $0310
    ldx #0
t66_w:
    lda #$5a                ; junk, all of it
    sta tmp3
    jsr dwbyte
    inx
    bne t66_w
    jsr dt_fill             ; wipe RAM as well
    jsr ds_read
    JCS t66_x1              ; the older copy was not tried
    lda d_prev
    cmp #1
    JIF t66_x1              ; and it did not say where it came from
    lda spr                 ; the older copy is this design
    cmp #$a1
    JIF t66_x2
    jsr script_sum
    lda tmp4
    cmp dt_exp
    JIF t66_x3
    lda d_trk               ; now the copy the load fell back to goes too
    cmp dt_trk
    JNF t66_x4              ; same slot: nothing was fallen back to
    jsr dseek
    lda #2
    sta $0312
    lda #$a0
    sta $0310
    ldx #0
t66_w2:
    lda #$5a
    sta tmp3
    jsr dwbyte
    inx
    bne t66_w2
    jsr ds_read
    bcc t66_x5              ; with both gone the load has to stop
    jmp dt_ok2
t66_x1:
    lda #86
    jmp t66_bad
t66_x2:
    lda #87
    jmp t66_bad
t66_x3:
    lda #88
    jmp t66_bad
t66_x4:
    lda #89
    jmp t66_bad
t66_x5:
    lda #90
t66_bad:
    sta test_no
    jmp tfail
dt_ok2:

    ; 67: with no header on the media at all the slots are still readable, but
    ; only a copy that begins with this program is taken.
    lda #67
    sta test_no
    jsr ds_write            ; a known copy, in whichever slot is free
    lda d_trk
    sta dt_trk
    lda #HDR_TRK            ; then both headers go
    jsr dt_kill
    lda #HDR_OLD
    jsr dt_kill
    jsr dt_fill
    lda dt_trk
    jsr ds_salvage
    JCS t67_x1              ; the copy was not read at all
    lda spr
    cmp #$a1
    JIF t67_x2              ; the salvage did not bring the design back
    jsr script_sum
    lda tmp4
    cmp dt_exp
    JIF t67_x2
    lda dt_trk              ; the other slot is junk: it must be refused
    cmp #SLOT_A
    beq t67_b
    lda #SLOT_A
    jmp t67_s
t67_b:
    lda #SLOT_B
t67_s:
    jsr ds_salvage
    JCC t67_x3              ; junk was taken for a design
    jmp dt_ok3
t67_x1:
    lda #91
    jmp t67_bad
t67_x2:
    lda #92
    jmp t67_bad
t67_x3:
    lda #93
t67_bad:
    sta test_no
    jmp tfail
dt_ok3:
.endif


    jsr cls
    PTXT 6, 12, s_test
    PTXT 9, 12, s_pass
t_hang:
    jmp t_hang

tfail:
    jsr cls
    PTXT 4, 12, s_fail
    lda test_no
    ldx #12
    ldy #5
    jsr putnum3
    PTXT 7, 10, s_px
    lda px
    ldx #14
    ldy #7
    jsr putnum3
    PTXT 7, 20, s_sc
    lda score
    ldx #24
    ldy #7
    jsr putnum3
    PTXT 9, 10, s_py
    lda py
    ldx #14
    ldy #9
    jsr putnum3
    PTXT 9, 20, s_gr
    lda grounded
    ldx #24
    ldy #9
    jsr putnum3
    PTXT 11, 10, s_fc
    lda frame_ctr
    ldx #14
    ldy #11
    jsr putnum3
    PTXT 11, 20, s_tf
    lda test_frames
    ldx #24
    ldy #11
    jsr putnum3
    PTXT 13, 10, s_ev
    lda evt_cnt
    ldx #14
    ldy #13
    jsr putnum3
    PTXT 15, 4, s_dsp
    lda cfg_tab+CFG_SPEED
    ldx #8
    ldy #15
    jsr putnum3
    PTXT 15, 12, s_ddr
    lda cfg_tab+CFG_DIRS
    ldx #16
    ldy #15
    jsr putnum3
    PTXT 15, 20, s_dln
    lda sp_ln
    ldx #23
    ldy #15
    jsr putnum3

t_hang2:
    jmp t_hang2

.ifdef DISK_TEST
; Write a pattern over spr..enddata, so the reload has something to undo: that
; covers the sprites, the tiles, the maps and the script, not just the counters.
; A = track: put 256 bytes of junk over its first sector.
dt_kill:
    jsr dseek
    lda #DS
    sta $0312
    lda #$a0                ; write sector
    sta $0310
    ldx #0
dtk_l:
    lda #$5a
    sta tmp3
    jsr dwbyte
    inx
    bne dtk_l
    rts

dt_fill:
    lda #<spr
    sta dst
    lda #>spr
    sta dst+1
dtf_l:
    ldy #0
    lda #$5a
    sta (dst),y
    inc dst
    bne dtf_x
    inc dst+1
dtf_x:
    lda dst
    cmp #<enddata
    bne dtf_l
    lda dst+1
    cmp #>enddata
    bne dtf_l
    rts
.endif

scr_maze:  .byte 4,0,4,0,4,0,4,0,4,0,4,0,4,0,4,0,4,0,4,0
           .byte 4,0,4,0,4,0,4,0,4,0,4,0,4,0,4,0,4,0,4,0,$ff
scr_jump:  .byte 1,0,0,0,0,0,0,0,$ff
scr_none:  .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
           .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,$ff
scr_right: .byte 4,4,4,4,4,4,4,4,$ff
scr_fire:  .byte 5,0,0,0,0,0,$ff
ts_cfg1:   .byte "LIVES 7",0
ts_cfg2:   .byte "LEVELS 2",0
ts_cfg3:   .byte "WALL 9",0
ts_cfg4:   .byte "ON HIT LIVES -2",0
ts_cfg5:   .byte "SPEED 6",0
ts_cfg6:   .byte "RES 10 8",0
ts_cfg7:   .byte "COLLIDE 1",0
ts_cfg8:   .byte "SCROLL 1 2",0
ts_cfg9:   .byte "PARALLAX 2 1 3",0
ts_l1:     .byte "SPEED 5",0
ts_l2:     .byte "LEVEL 3 DIRS 2",0
ts_l3:     .byte "LEVEL 3 SPEED 2",0
ts_v1:     .byte "VAR HOP 2",0
ts_v2:     .byte "JUMP HOP",0
ts_v3:     .byte "ON HIT SCORE HOP",0
ts_r1:     .byte "REPEAT 3",0
ts_r2:     .byte "ON PICK SCORE 4",0
ts_r3:     .byte "END",0
ts_o1:     .byte "REPEAT 2",0
ts_o2:     .byte "ON HIT SCORE 1",0
ts_o3:     .byte "LEVEL 1 PARALLAX 1 1 1",0
ts_o4:     .byte "SPEED 6",0
ts_a1:     .byte "VAR HOP 3",0
ts_a2:     .byte "JUMP HOP+1",0
ts_a3:     .byte "ON PICK SCORE 2+3",0
ts_a4:     .byte "SPEED 1+",0
ts_p1:     .byte "WALL 3",0
ts_p2:     .byte "LEVEL 2 WALL 5",0
ts_p3:     .byte "LEVEL 2 RES 12 6",0
ts_p4:     .byte "LEVEL 3 SCROLL 1 4",0
ts_s1:     .byte "START 7 9",0
ts_s2:     .byte "SPAWN 20 5",0
ts_s3:     .byte "SPAWN 24 6",0
ts_s4:     .byte "ON HIT LIVES -1",0
ts_s5:     .byte "SPAWN 1 1",0
ts_s6:     .byte "SPAWN 2 2",0
ts_c1:     .byte "COUNTER RAGE 2",0
ts_c2:     .byte "ON PICK ADD RAGE 1",0
ts_c3:     .byte "ON KILL SCORE RAGE",0
ts_c4:     .byte "ON PICK ADD NOPE 1",0
ts_c5:     .byte "ON KILL SCORE 10",0
ts_o5:     .byte "ORDER 3 1 2",0
ts_o6:     .byte "ORDER 0 1 2",0
ts_o7:     .byte "LIVES 3",0
ts_o8:     .byte "LEVEL 2 LIVES 5",0
ts_i1:     .byte "SPAWN 5 5",0
ts_p6:     .byte "LEVEL 2 SPAWN 7 8",0
t55_name:  .byte "HITS",0
ts_t1:     .byte "AT RAGE 5",0
ts_t2:      .byte "AT NOPE 5",0
ts_d1:      .byte "COUNTER HITS 0",0
ts_d2:      .byte "ON KILL ADD HITS 1",0
ts_d3:      .byte "AT HITS 2",0
ts_d4:      .byte "SPAWN 9 9",0
ts_d5:      .byte "LEVEL 3 SPAWN 4 4",0

; ------------------------------------------------------------------ data
.segment "RODATA"
.ifndef DEMO_GAME
DEMO_GAME = 0
.endif
.ifndef AUTOTEST
AUTOTEST = 0
.endif
bootflag:   .byte 0
demo_game:  .byte DEMO_GAME
dhead_init: .byte <(enddata-_start), >(enddata-_start), 68, 83, 71, 78
estart:     .byte 10, 3, 20, 6, 6, 10, 26, 12
mtone:      .byte $fe, $fd, $fb
mnoise:     .byte $f7, $ef, $df
font_data:
    .incbin "font.bin"

; the three sample designs (generated by tools/mktemplates.awk)
.include "templates.inc"

tpl_tiles_tab: .word tpl_tiles, tpl_tiles+(TIL_COUNT*8), tpl_tiles+(2*TIL_COUNT*8)
tpl_map_tab:   .word tpl_map, tpl_map+1440, tpl_map+2880
tpl_spr_tab:   .word tpl_spr, tpl_spr+144, tpl_spr+288
tpl_sfx_tab:   .word tpl_sfx, tpl_sfx+48, tpl_sfx+96

; A = game type 1..3: copy that sample design into the working data
load_template:
    sec
    sbc #1
    asl a
    sta tmp5
    ldx tmp5
    lda tpl_tiles_tab,x
    sta src
    lda tpl_tiles_tab+1,x
    sta src+1
    lda #<til
    sta dst
    lda #>til
    sta dst+1
    lda #(TIL_COUNT*8)
    sta tmp2
    lda #0
    sta tmp3
    jsr copyblock
    ldx tmp5
    lda tpl_map_tab,x
    sta src
    lda tpl_map_tab+1,x
    sta src+1
    lda #<map
    sta dst
    lda #>map
    sta dst+1
    lda #<(MAP_W*MAP_H*LEVELS)
    sta tmp2
    lda #>(MAP_W*MAP_H*LEVELS)
    sta tmp3
    jsr copyblock
    ldx tmp5
    lda tpl_spr_tab,x
    sta src
    lda tpl_spr_tab+1,x
    sta src+1
    lda #<spr
    sta dst
    lda #>spr
    sta dst+1
    lda #(2*72)
    sta tmp2
    lda #0
    sta tmp3
    jsr copyblock
    ldx tmp5
    lda tpl_sfx_tab,x
    sta src
    lda tpl_sfx_tab+1,x
    sta src+1
    lda #<sfx
    sta dst
    lda #>sfx
    sta dst+1
    lda #48
    sta tmp2
    lda #0
    sta tmp3
    jsr copyblock
    rts

; copy tmp3:tmp2 bytes from src to dst
copyblock:
    ldy #0
cb_l:
    lda (src),y
    sta (dst),y
    iny
    bne cb_n
    inc src+1
    inc dst+1
cb_n:
    lda tmp2
    bne cb_d
    dec tmp3
cb_d:
    dec tmp2
    lda tmp2
    ora tmp3
    bne cb_l
    rts

.segment "BSS"
.segment "ZEROPAGE"
dst:        .res 2
src:        .res 2
tmp:        .res 2
tmp2:       .res 1
tmp3:       .res 1
tmp4:       .res 1
tmp5:       .res 1
prow:       .res 1
pcol:       .res 1
test_ptr:   .res 2
pnptr:      .res 2
; the disk copy state has to live outside _start..enddata, or the load writes
; over the counters that steer it while it is still running
rem:        .res 2
sect:       .res 1
trk:        .res 1
dt_exp:     .res 1            ; the design's XOR before DISK SAVE
dt_trk:     .res 1            ; the slot the first of two saves used
dt_chk:     .res 1            ; the image's XOR, to compare after DISK LOAD
d_sum:      .res 1            ; the XOR a save writes and a load reads back
d_chk:      .res 1            ; the XOR the header on the media carries
d_acc:      .res 1            ; the XOR of the sector in hand
d_idx:      .res 1            ; which payload sector
d_trk:      .res 1            ; the track the live copy starts on
d_htrk:     .res 1            ; the track the header is being read from
d_prev:     .res 1            ; 1 = this load fell back to the older copy
d_salv:     .res 1            ; 1 = a slot is being read with no header

d_cnt:      .res 1            ; how many table bytes the header carries

.segment "BSS"
keys:       .res 8
press:      .res 8
curx:       .res 1
limx:       .res 1
pixx:       .res 1
pixy:       .res 1
limy:       .res 1
cury:       .res 1
gx:         .res 1
gy:         .res 1
mode:       .res 1
sel_spr:    .res 1
sel_tile:   .res 1
px:         .res 1
py:         .res 1
score:      .res 1
lives:      .res 1
camx:       .res 1
camy:       .res 1
gametype:   .res 1
level:      .res 1
map_off:    .res 2
sfx_timer:  .res 1
inv_speed:  .res 1
test_mode:  .res 1
test_frames:.res 1
test_done:  .res 1
test_pos:   .res 1
test_no:    .res 1
vy:         .res 1
grounded:   .res 1
wave:       .res 1
tick:       .res 1
ifx:        .res 1
ify:        .res 1
idir:       .res 1
invcount:   .res 1
ialive:     .res (INV_N+SPAWN_MAX)
ir_x:       .res 1
numr:       .res 1
en:         .res 1
latched:    .res 1
move_wait:  .res 1
mv_latch:   .res 1
dir:        .res 1
cool:       .res 1
fire_prev:  .res 1
frame_ctr:  .res 1
bslot:      .res 1
bactive:    .res 3
bx:         .res 3
by:         .res 3
dhead:      .res 6
ex:         .res MAXEN
ey:         .res MAXEN
edx:        .res MAXEN
opx:        .res 1
sr:         .res 1
sc:         .res 1
ch:         .res 1
opy:        .res 1
spr:        .res (SPR_COUNT*SPR_W*SPR_H*8)
til:        .res (TIL_COUNT*8)
map:        .res (MAP_W*MAP_H*LEVELS)
sfx:        .res (3*16)
sndvol:     .res (3*16)
mixer:      .res 1
num:        .res 1
numt:       .res 1
numc:       .res 1
pm_y:       .res 1
pamt:       .res 1
pargc:      .res 1
pargi:      .res 1
pargs:      .res 3
vw:         .res 1
vh:         .res 1
vw2:        .res 1
vh2:        .res 1
vmaxx:      .res 1
vmaxy:      .res 1
vlimit:     .res 1
px_off:     .res 3
px_l:       .res 1
pval:       .res 1
pdigits:    .res 1
pacc:       .res 1
p_lev:      .res 1
fv_i:       .res 1
fv_y:       .res 1
fv_p:       .res 1
var_cnt:    .res 1
var_nam:    .res (VAR_MAX*VAR_W)
var_val:    .res VAR_MAX
rp_depth:   .res 1
rp_left:    .res 1
rp_start:   .res 1
rp_jump:    .res 1
sp_tick:    .res 1
lev_tab:    .res (LEV_FIELDS*3)
lev_set:    .res (LEV_FIELDS*3)
sr_bad:     .res 1
tlen:       .res 1
pm_i:       .res 1
pm_n:       .res 1
pkw:        .res 1
pev:        .res 1
pac:        .res 1
sp_ln:      .res 1
tokbuf:     .res 12
sev_ev:     .res 1
sev_i:      .res 1
sev_amt:    .res 1
sx_line:    .res 1
sx_col:     .res 1
sx_err:     .res 1
sx_ln:      .res 1
sx_i:       .res 1
gh_tick:    .res 1
edy:        .res MAXEN
en_first:   .res 1
en_cnt:     .res 1
st_x:       .res 1
st_y:       .res 1
st_set:     .res 1
spn_cnt:    .res 1            ; the SPAWN list the running level plays
spn_x:      .res SPAWN_MAX
spn_y:      .res SPAWN_MAX
spn_go:     .res 1
demo_shot:  .res 1
lsp_cnt:    .res LEVELS       ; one list per level, copied into the above
lsp_x:      .res (LEVELS*SPAWN_MAX)
lsp_y:      .res (LEVELS*SPAWN_MAX)
sp_v:       .res 2
sp_t:       .res 1
sp_b:       .res 1
sp_li:      .res 1
dc_row:     .res 1
thr_set:    .res CNT_MAX
thr_val:    .res CNT_MAX
msg_t:      .res 1
src_sum:    .res 1
msg_slot:   .res 1
dc_col:     .res 1
dc_slot:    .res 1
ord_tab:    .res 3
cnt_cnt:    .res 1
cnt_nam:    .res (CNT_MAX*VAR_W)
cnt_val:    .res CNT_MAX
cnt_ini:    .res CNT_MAX
evt_cnt:    .res 1
evt_tab:    .res (EVT_MAX*3)
cfg_tab:    .res 19
script:     .res (SCRIPT_LINES*SCRIPT_W)
enddata:

.segment "BUF"
; Outside the saved image, so a load cannot write over them: the per-sector
; checksums and the buffer a sector is checked in before it is kept.
dtbl:       .res 128
dbuf:       .res 256
