; Native AES title. The original routines still build the logo, debit Start,
; select the pilots and initialize difficulty and player lives.
AES_OWNER       equ MVS_READY+1          ; 0 P1, nonzero P2
        include "neo.inc"
        include "aes_imports.inc"
        org AES_PREPARE_AT
; Select the bootstrap before raster synchronization. On MVS, setting up
; the signature and clearing six mirror bytes here takes exactly the same
; time as the displaced LEA and six iterations of hal_io_init's byte loop.
aes_prepare:
        move.l  $c000b0,BOOT_CREDIT_TAG
        tst.b   $10fd82
        bpl.s   .home
        nop
.clear: lea     IO_MIRROR,a0
        move.l  #-1,(a0)+
        move.w  #-1,(a0)+
        rts
.home:  move.l  #$4e555649,BOOT_CREDIT_TAG
        bra.s   .clear
aes_or_mvs_boot:
        cmpi.l  #$4e555649,BOOT_CREDIT_TAG
        bne.s   .stock
        tst.b   $10fd82
        bpl.s   aes_boot
        jmp     mvs_import_balances
.stock: jmp     $1250
aes_boot:
        lea     HAL_SOFTDIP+6,a1
        lea     hal_dipdata+1,a0
        moveq   #0,d1
        move.b  hal_dipdata,d1
        subq.w  #1,d1
.defaults:
        moveq   #0,d0
        move.b  (a0)+,d0
        move.b  (a0)+,(a1)+             ; same default as the MVS option
        add.w   d0,d0
        adda.w  d0,a0
        dbra    d1,.defaults
        jsr     hal_dips
        jsr     $ed6                     ; refresh the arcade's latched DSW bytes
        move.l  #$00050000,$109b94       ; five shared credits, no second balance
        move.l  $109b94,$109db0          ; seeding is not a coin edge
        jmp     $1250

aes_attract_keys:
        move.w  $109b84,d0
        tst.b   $10fd82
        bmi.s   .mvs
        andi.w  #12,d0
        beq.s   .idle
        btst    #2,d0
        seq     AES_OWNER
        ori     #1,ccr
.idle:  rts
.mvs:   jmp     $1824

aes_or_mvs_title:
        ; The final logo DBRA leaves D5.w = $ffff. Its low byte sets the
        ; title flag. The original prompt preserves D3/D6/A3 itself or
        ; overwrites them before use. Match its MVS entry and return cycles.
        move.b  d5,$10d27c
        tst.b   $10fd82
        bpl.s   .open
        jsr     $4c2c
        rept 6
        nop
        endr
        jmp     $664e
.open:  jsr     $2bd7e                   ; original title palette setup
        move.w  PALETTES+2*32+2,-(sp)
        move.w  PALETTES+2*32+30,-(sp)
        move.w  PALETTES+3*32+2,-(sp)
        move.w  PALETTES+3*32+30,-(sp)
        moveq   #0,d5                    ; selected row
        bsr     aes_keys
        move.w  d0,d4                    ; a held opening Start must be released
.redraw:
        bsr     aes_draw
.wait:  jsr     $aee                     ; original frame wait, audio and input
        bsr     aes_keys
        move.w  d4,d1
        move.w  d0,d4
        not.w   d1
        and.w   d0,d1                    ; rising edges
        beq.w   .wait
        btst    #0,d1
        beq.s   .down
        subq.w  #1,d5
        bpl.s   .redraw
        moveq   #2,d5
        bra.w   .redraw
.down:  btst    #1,d1
        beq.s   .edit
        addq.w  #1,d5
        cmpi.w  #3,d5
        blo.s   .redraw
        moveq   #0,d5
        bra.w   .redraw
.edit:  tst.w   d5
        beq.s   .start
        moveq   #1,d2
        btst    #3,d1
        bne.s   .value
        btst    #2,d1
        beq.w   .wait
        moveq   #-1,d2
.value: lea     HAL_SOFTDIP+6+AES_DIFFICULTY_INDEX,a0
        moveq   #AES_DIFFICULTY_COUNT,d3
        cmpi.w  #1,d5
        beq.s   .step
        lea     HAL_SOFTDIP+6+AES_LIVES_INDEX,a0
        moveq   #AES_LIVES_COUNT,d3
.step:  add.b   (a0),d2
        bpl.s   .max
        move.w  d3,d2
        subq.w  #1,d2
.max:   cmp.b   d3,d2
        blo.s   .put
        moveq   #0,d2
.put:   move.b  d2,(a0)
        jsr     hal_dips
        jsr     $ed6
        bra.w   .redraw
.start: andi.w  #$90,d1                  ; A or the owner's Start
        beq.w   .wait
        moveq   #-1,d5
        bsr     aes_draw                 ; remove the overlay before leaving
        move.w  (sp)+,PALETTES+3*32+30
        move.w  (sp)+,PALETTES+3*32+2
        move.w  (sp)+,PALETTES+2*32+30
        move.w  (sp)+,PALETTES+2*32+2
        moveq   #4,d2
        tst.b   AES_OWNER
        beq.s   .admit
        moveq   #8,d2
.admit: moveq   #1,d6
        jmp     $66c8                    ; arcade admission and credit debit

aes_keys:
        moveq   #0,d0
        move.b  REG_P1CNT,d0
        move.b  REG_STATUS_B,d1
        tst.b   AES_OWNER
        beq.s   .p1
        move.b  REG_P2CNT,d0
        lsr.b   #2,d1
.p1:    bset    #7,d0
        btst    #0,d1
        bne.s   .out
        bclr    #7,d0
.out:   not.b   d0
        rts

; The arcade font is already rotated for the portrait monitor. FIX rows
; advance horizontally on that monitor. Publish only when the menu changes.
aes_draw:
        bsr     .beam
        bcs.s   aes_draw
        move.w  sr,-(sp)
        ori.w   #$0700,sr
        bsr     .beam                    ; an IRQ may have run before the mask
        bcc.s   .safe
        move.w  (sp)+,sr
        bra.s   aes_draw
.safe:
        move.w  #1,REG_VRAMMOD
        move.w  #$100c,PALETTES+2*32+2
        move.w  #$7fff,PALETTES+2*32+30
        move.w  #$100c,PALETTES+3*32+2
        move.w  #$6fc1,PALETTES+3*32+30
        move.w  #FIXMAP+32*(39-17)+6,d6
        lea     .game(pc),a0
        moveq   #0,d3
        bsr.s   .line
        lea     AES_DIFFICULTY_LABEL,a0
        moveq   #1,d3
        bsr.s   .line
        lea     AES_LIVES_LABEL,a0
        moveq   #2,d3
        bsr.s   .line
        move.w  #1,REG_VRAMMOD
        move.w  (sp)+,sr
        rts
.beam:  jsr     hal_vpos
        subi.w  #24,d0
        cmpi.w  #200,d0                  ; carry if the beam is on lines 24..223
        rts
.line:  move.w  d6,REG_VRAMADDR
        subi.w  #64,d6                   ; next line two character rows down
        move.w  #$2000,d7
        cmp.w   d3,d5
        bne.s   .label
        move.w  #$3000,d7
.label: moveq   #11,d2
        bsr.s   .text
        tst.w   d3
        beq.s   .end
        moveq   #0,d0
        move.b  HAL_SOFTDIP+6+AES_DIFFICULTY_INDEX,d0
        cmpi.w  #1,d3
        beq.s   .option
        move.b  HAL_SOFTDIP+6+AES_LIVES_INDEX,d0
.option:mulu    #12,d0
        adda.w  d0,a0                    ; label followed by BIOS option strings
        moveq   #6,d2
.text:  moveq   #0,d0
        move.b  (a0)+,d0
        move.w  #FIX_BLANK,d1
        cmpi.b  #32,d0
        beq.s   .word
        tst.w   d5
        bmi.s   .word
        add.w   d0,d0
        lea     S_REMAP+$8000,a1
        move.w  (a1,d0.w),d1
        or.w    d7,d1
.word:  move.w  d1,REG_VRAMRW
        dbra    d2,.text
.end:   rts
.game:  dc.b "GAME START  "
        even
