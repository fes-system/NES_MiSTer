; SPDX-License-Identifier: GPL-3.0-or-later
; The FES player for NSF music files.
;
; The loader (NES.sv, GameLoader) puts a file's 128-byte header at $4100 and
; this program at $4180-$4FFF. The mapper (rtl/mappers/misc.sv, module NSF)
; reads the reset vector from $4FFC and draws the note meters over screen rows
; 4 to 29 by itself. This program sets up the machine, shows the titles, and
; calls the tune's INIT and PLAY as the NSF 1 specification asks.
;
; Mapper registers used here:
;   $5FF0/1  play period in microseconds, low and high byte
;   $5FF2    bit 7 is set at the end of a period; a write clears it
;   $5FF3    expansion sound chips in use, as header byte $7B
;   $5FF6-F  4 KiB bank at $6000, $7000 .. $F000
;   $402B    copy of the $4015 status, read by the note meters
;
; Pad: Right or A next song, Left or B previous song, Start restarts the song,
; Select stops and starts it. Up held plays four times as fast, Down held at
; half speed.
;
; Build: python3 fes/nsf-player/build.py (needs cc65's ca65 and ld65).

        .setcpu "6502"

SONGS    = $4106                ; header fields
FIRST    = $4107
LOAD     = $4108
INIT     = $410A
PLAY     = $410C
TITLE    = $410E
ARTIST   = $412E
RIGHTS   = $414E
NTSC_US  = $416E
BANKS    = $4170
PAL_US   = $4178
CHIPS    = $417B

PERIOD   = $5FF0
TICK     = $5FF2
CHIPSEL  = $5FF3
BANKSEL  = $5FF0                ; + page number, 6 to 15
STATUS   = $402B

; A tune owns all RAM but $01F0-$01FF, which the specification leaves to players.
song     = $01F0                ; from 1
region   = $01F1                ; 0 NTSC, 1 PAL
stopped  = $01F2                ; not 0 while stopped
pad      = $01F3                ; buttons: A B Select Start Up Down Left Right
last     = $01F4
ticks    = $01F5
tmp      = $01F6
digits   = $01F8                ; 3 bytes, hundreds first

ptr      = $00                  ; only used while no tune is set up

BTN_A = $80
BTN_B = $40
BTN_SELECT = $20
BTN_START = $10
BTN_UP = $08
BTN_DOWN = $04
BTN_LEFT = $02
BTN_RIGHT = $01

        .segment "CODE"

start:  sei
        cld
        ldx #$EF                ; stack below the player's own bytes
        txs
        ldx #0
        stx $2000               ; no NMI: the tune's vectors are not ours
        stx $2001
        stx stopped
        stx ticks
        stx last

        ; The PPU ignores writes until its second frame. The time between two
        ; frames also tells the machine: a turn of the loop takes 12 clocks, so
        ; Y ends at 9 on NTSC, 10 on PAL and 11 on Dendy, whose tunes are NTSC.
        bit $2002
:       bit $2002
        bpl :-
        ldy #0
count:  inx
        bne :+
        iny
:       bit $2002
        bpl count
        lda #0
        cpy #10
        bne :+
        lda #1
:       sta region

        jsr tiles
        jsr screen

        lda CHIPS
        sta CHIPSEL

        ldx region              ; play period, or the machine's frame when 0
        beq :+
        ldx #PAL_US - NTSC_US
:       lda NTSC_US,x
        ldy NTSC_US+1,x
        bne :+
        ldx region
        lda frame_lo,x
        ldy frame_hi,x
:       sta PERIOD
        sty PERIOD+1

        ldx FIRST
        beq :+
        cpx SONGS
        bcc play_x
        beq play_x
:       ldx #1
play_x: stx song
        jsr begin

        ; One turn for each play period.
main:   lda TICK
        bpl main
        sta TICK
        inc ticks
        jsr buttons
        jsr call_play
        lda $4015
        sta STATUS
        jmp main

frame_lo: .lobytes 16639, 19997
frame_hi: .hibytes 16639, 19997

; ---- the tune --------------------------------------------------------------

call_play:
        lda stopped
        bne done
        lda pad
        and #BTN_DOWN
        beq :+
        lda ticks               ; half speed: leave out every second call
        lsr a
        bcs done
:       lda pad
        and #BTN_UP
        beq once
        jsr once
        jsr once
        jsr once
once:   jmp (PLAY)
done:   rts

; Set up the machine for the current song and call its INIT.
begin:  jsr silence
        jsr map

        lda CHIPS               ; clear $6000-$7FFF; with FDS it holds the tune
        and #$04
        bne ram
        ldx #$60
        lda #0
        sta ptr
        tay
page:   stx ptr+1
:       sta (ptr),y
        iny
        bne :-
        inx
        bpl page

ram:    lda #0
        tax
:       sta $0000,x
        sta $0200,x
        sta $0300,x
        sta $0400,x
        sta $0500,x
        sta $0600,x
        sta $0700,x
        inx
        bne :-
:       sta $0100,x             ; up to the stack in use
        inx
        cpx #$E0
        bne :-

        jsr number
        lda #0
        sta stopped
        ldx region
        ldy song
        dey
        tya
        ldy #0
        jmp (INIT)

; Banks from the header, or the file laid out from its load address.
map:    ldx #7
        lda #0
:       ora BANKS,x
        dex
        bpl :-
        tax
        beq flat
        ldx #7
:       lda BANKS,x
        sta BANKSEL+8,x
        dex
        bpl :-
        lda BANKS+6             ; FDS tunes also map $6000 and $7000
        sta BANKSEL+6
        lda BANKS+7
        sta BANKSEL+7
        rts
flat:   lda LOAD+1
        lsr a
        lsr a
        lsr a
        lsr a
        sta tmp
        ldx #6
:       txa
        sec
        sbc tmp
        sta BANKSEL,x
        inx
        cpx #16
        bne :-
        rts

; Every sound chip quiet, and the APU as the specification leaves it to INIT.
silence:
        lda #0
        sta $4015
        ldx #$13
:       sta $4000,x
        dex
        bpl :-
        lda #$0F
        sta $4015
        lda #$40                ; no frame IRQ
        sta $4017

        lda CHIPS
        sta tmp
        lsr tmp                 ; VRC6
        bcc :+
        lda #0
        sta $9000
        sta $A000
        sta $B000
:       lsr tmp                 ; VRC7
        bcc :+
        jsr quiet_vrc7
:       lsr tmp                 ; FDS
        bcc :+
        lda #$80
        sta $4080
        sta $4084
        sta $4087
        sta $4089
        lda #$E8
        sta $408A
:       lsr tmp                 ; MMC5
        bcc :+
        lda #$30
        sta $5000
        sta $5004
        lda #0
        sta $5011
        sta $5015
:       lsr tmp                 ; N163
        bcc :++
        lda #$80                ; from address 0, stepping by itself
        sta $F800
        lda #0
        ldx #$80
:       sta $4800
        dex
        bne :-
:       lsr tmp                 ; Sunsoft 5B
        bcc :+
        ldx #7                  ; tones and noise off
        stx $C000
        lda #$3F
        sta $E000
        lda #0
        inx                     ; the three volumes
        stx $C000
        sta $E000
        inx
        stx $C000
        sta $E000
        inx
        stx $C000
        sta $E000
:       rts

; Six channels: key off, no pitch, volume lowest.
quiet_vrc7:
        ldx #5
:       txa
        ora #$20
        ldy #0
        jsr vrc7
        txa
        ora #$10
        jsr vrc7
        txa
        ora #$30
        ldy #$0F
        jsr vrc7
        dex
        bpl :-
        rts

; VRC7 register A = Y. The chip needs 6 clocks after the address and 42 after
; the data.
vrc7:   sta $9010
        nop
        nop
        nop
        sty $9030
        tya
        ldy #12
:       dey
        bne :-
        tay
        rts

; ---- the pad ---------------------------------------------------------------

; Read until two readings agree, as sample playback can disturb one. Then act
; on the buttons that went down.
buttons:
        lda pad
        sta last
        jsr read
:       lda pad
        sta tmp
        jsr read
        cmp tmp
        bne :-

        lda last
        eor #$FF
        and pad
        beq idle
        tay
        and #BTN_RIGHT | BTN_A
        bne next
        tya
        and #BTN_LEFT | BTN_B
        bne previous
        tya
        and #BTN_START
        bne again
        tya
        and #BTN_SELECT
        beq idle
        lda stopped
        bne again               ; stopped: start the song from its beginning
        inc stopped
        jmp silence

next:   ldx song
        cpx SONGS               ; before counting up: song 255 is the last there can be
        inx
        bcc go
        ldx #1
        bne go
previous:
        ldx song
        dex
        bne go
        ldx SONGS
        bne go
        inx
go:     stx song
again:  jmp begin
idle:   rts

read:   lda #1
        sta $4016
        sta pad                 ; the 1 drops out after eight bits
        lsr a
        sta $4016
:       lda $4016
        lsr a
        rol pad
        bcc :-
        lda pad
        rts

; ---- the screen ------------------------------------------------------------

; Tiles: hexadecimal digits at $00, wide meters at $10, letters at $20, and at
; $80 eight sets of meters, one for each pixel a note can be at. Letters use
; colour 1, meters colour 2. The mapper picks them by these numbers.
tiles:  lda #0
        sta $2006
        sta $2006
        ldx #0                  ; 0-9
:       lda font + ('0' - ' ') * 8,x
        jsr text_row
        cpx #80
        bne :-
        ldx #0                  ; A-F
:       lda font + ('A' - ' ') * 8,x
        jsr text_row
        cpx #48
        bne :-

        lda #$7E                ; $10-$1F: periods of noise and samples
        ldy #$FF
        jsr meters

        lda #<font              ; $20-$7F
        sta ptr
        lda #>font
        sta ptr+1
        ldx #96
glyph:  ldy #0
:       lda (ptr),y
        sta $2007
        iny
        cpy #8
        bne :-
        lda #0
:       sta $2007
        dey
        bne :-
        lda ptr
        clc
        adc #8
        sta ptr
        bcc :+
        inc ptr+1
:       dex
        bne glyph

        ldx #0                  ; $80-$FF
:       txa
        pha
        lda thin,x
        ldy wide,x
        jsr meters
        pla
        tax
        inx
        cpx #8
        bne :-
        rts

; One row of a letter, and after its eighth row the empty second plane.
text_row:
        sta $2007
        inx
        txa
        and #7
        bne :++
        ldy #8
        lda #0
:       sta $2007
        dey
        bne :-
:       rts

; Sixteen meter tiles, for the levels 0 to 15: from the bottom one wide row
; (Y) for each two steps, and a thin row (A) on top for an odd one.
meters: sta ptr
        sty ptr+1
        lda #0
        sta tmp                 ; the level
level:  ldy #8
        lda #0
:       sta $2007               ; colour 2: first plane empty
        dey
        bne :-
        ldy #7                  ; the row, counted from the bottom
rows:   tya
        asl a
        ora #1                  ; the level that puts a thin row here
        cmp tmp
        beq edge
        lda #0
        bcs put
        lda ptr+1
        bcc put
edge:   lda ptr
put:    sta $2007
        dey
        bpl rows
        inc tmp
        lda tmp
        cmp #16
        bne level
        rts

thin:   .byte $80, $40, $20, $10, $08, $04, $02, $01
wide:   .byte $C0, $E0, $70, $38, $1C, $0E, $07, $03

; Colours, an empty picture and the three titles. The picture is still off.
screen: lda #$3F
        jsr address0
        ldx #8
:       lda #$0F                ; black, white, green, grey
        sta $2007
        lda #$30
        sta $2007
        lda #$2A
        sta $2007
        lda #$10
        sta $2007
        dex
        bne :-

        lda #$20
        jsr address0
        ldy #4
        lda #' '
:       cpy #1
        bne :+
        cpx #$C0                ; the last 64 bytes are the colour areas
        bcc :+
        lda #0
:       sta $2007
        inx
        bne :--
        dey
        bne :--

        ldx #RIGHTS - TITLE     ; row 0 is cut off unless the borders are shown
        ldy #$01
        jsr line
        ldx #0
        ldy #$21
        jsr line
        ldx #ARTIST - TITLE
        ldy #$41
        jsr line

        ldx #0                  ; row 3: SONG nnn/nnn
        lda #$20
        sta $2006
        lda #$61
        sta $2006
:       lda label,x
        beq :+
        sta $2007
        inx
        bne :-
:       lda SONGS
        jsr decimal
        jsr print
        jsr vblank
        lda #0
        sta $2005
        sta $2005
        lda #$0A                ; background on, also in the first column
        sta $2001
        rts

label:  .byte "SONG    /", 0

; A header text of up to 30 letters, X bytes after TITLE, at PPU address
; $2000 + Y.
line:   lda #$20
        sta $2006
        sty $2006
        ldy #30
:       lda TITLE,x
        beq :++
        cmp #' '
        bcc other
        cmp #$7F
        bcc :+
other:  lda #'?'                ; no tile for it
:       sta $2007
        inx
        dey
        bne :--
:       rts

address0:                       ; PPU address A * 256; leaves X = 0
        sta $2006
        ldx #0
        stx $2006
        rts

; The current song's number, drawn in the vertical blank.
number: lda song
        jsr decimal
        jsr vblank
        lda #$20
        sta $2006
        lda #$66
        sta $2006
        jsr print
        lda #0
        sta $2006
        sta $2006
        sta $2005
        sta $2005
        rts

vblank: bit $2002
:       bit $2002
        bpl :-
        rts

; digits = A as three characters, blanks instead of leading zeros.
decimal:
        ldx #'0'
        stx digits
        stx digits+1
        sec
:       sbc #100
        bcc :+
        inc digits
        bne :-
:       adc #100
        sec
:       sbc #10
        bcc :+
        inc digits+1
        bne :-
:       adc #10 + '0'
        sta digits+2
        ldx #' '
        lda digits
        cmp #'0'
        bne :+
        stx digits
        lda digits+1
        cmp #'0'
        bne :+
        stx digits+1
:       rts

print:  ldx #0
:       lda digits,x
        sta $2007
        inx
        cpx #3
        bne :-
        rts

; The FES Console font's letters $20-$7F, written by build.py from font.txt.
font:   .incbin "font.bin"

        .segment "VECTORS"
        .word start             ; $4FFC, all the mapper maps
