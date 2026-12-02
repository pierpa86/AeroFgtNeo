; The arcade still handles coin pricing, pilot select, joins and continues.
; UniBIOS handles its controller shortcuts and the cabinet's credit ledger.
MVS_LAST_CREDIT equ HAL_BIOS_SP+4     ; two arcade credit words
MVS_IO_TAIL     equ HAL_BIOS_SP+8
MVS_COIN_PULSE  equ HAL_BIOS_SP+9
MVS_SESSION     equ HAL_BIOS_SP+10
MVS_MODAL_KEYS  equ HAL_BIOS_SP+11
MVS_READY       equ HAL_BIOS_SP+12
BIOS_FRAME_SKIP equ $10fee1
SYSTEM_IO       equ $c0044a
CREDIT_DOWN     equ $c00456
MVS_FIX_SAVE    equ FIXMAP-$500
        if BG_VRAM+2*BG_COLS*64>MVS_FIX_SAVE
        fail "menu scratch overlaps background strips"
        endif

mvs_game_started:
        st      MVS_SESSION
        jmp     $2a626
mvs_frontend:
        sf      MVS_SESSION
        jmp     $47b4

mvs_import_credits:
        cmpi.l  #$4e555649,$c000b0
        bne.s   mvs_import_done
        tst.b   $10fd82
        bpl.s   mvs_import_done
mvs_import_balances:
        movem.l d0-d2/a0-a1,-(sp)
        lea     $d00034,a0
        lea     $109b94,a1
        moveq   #1,d2
.next:  moveq   #0,d0
        move.b  (a0)+,d0               ; the arcade caps each balance at nine
        cmpi.w  #9,d0
        bls.s   .put
        moveq   #9,d0
.put:   move.w  d0,(a1)+
        dbra    d2,.next
        move.l  $109b94,MVS_LAST_CREDIT
        st      MVS_READY
        movem.l (sp)+,d0-d2/a0-a1
mvs_import_done:
        jmp     $1250

; Keep the original sampling time on the stock BIOS. With no reset pending,
; D0 already holds the joystick sample required by hal_inputs_map. The full
; path owns the four-button hold and release.
mvs_inputs:
        cmpi.w  #$4e55,$c000b0
        beq.s   .unibios
        ifne SOFT_RB
        tst.w   HAL_RBOOT
        bne.s   .legacy
        move.b  REG_P1CNT,d0
        cmpi.b  #$0f,d0
        bhi.s   .mapped
        endif
.legacy:jmp     hal_inputs
.mapped:jmp     hal_inputs_map
.unibios:
        jsr     hal_inputs
        tst.b   MVS_READY
        bne.s   .active
        ; Old save states resume past the boot hook, with live arcade credits.
        cmpi.l  #$4e555649,$c000b0
        bne.w   .return
        tst.b   $10fd82
        bpl.w   .return
        tst.l   HAL_FRAMES
        beq.w   .return
        st      MVS_READY
        move.l  $109b94,MVS_LAST_CREDIT
.active:
        move.l  $109b94,d0
        cmp.l   MVS_LAST_CREDIT,d0
        beq.s   .buttons
        bsr.w   mvs_credit_change
.buttons:
        move.b  REG_STATUS_B,d0
        andi.b  #$0f,d0
        cmpi.b  #$0f,d0
        bne.s   .poll
        move.b  REG_STATUS_A,d0
        andi.b  #7,d0
        cmpi.b  #7,d0
        bne.s   .poll
        tst.b   MVS_IO_TAIL
        beq.w   .return
        subq.b  #1,MVS_IO_TAIL
        bra.s   .service
.poll:  move.b  #4,MVS_IO_TAIL          ; let the firmware sample key release
.service:
        bsr.w   mvs_system_io
        tst.b   MVS_COIN_PULSE
        beq.w   .return
        subq.b  #1,MVS_COIN_PULSE
        bclr    #0,IO_MIRROR+$25
.return:rts

; Debit only after the arcade has accepted Start/Continue and actually spent
; its credits. The BIOS does not run its independent forced-start path.
mvs_credit_change:
        move.l  MVS_LAST_CREDIT,d1
        move.l  d0,MVS_LAST_CREDIT
        cmpi.b  #$ff,$109b48            ; free play
        beq.s   .done
        moveq   #0,d2
        sub.w   d0,d1
        ble.s   .p1
        move.b  d1,d2
.p1:    swap    d0
        swap    d1
        sub.w   d0,d1
        ble.s   .debit
        lsl.w   #8,d1
        or.w    d1,d2
.debit: tst.w   d2
        beq.s   .done
        move.b  $10fd81,-(sp)
        move.w  $10fdb0,-(sp)
        move.w  d2,$10fdb0
        jsr     CREDIT_DOWN
        move.w  (sp)+,$10fdb0
        move.b  (sp)+,$10fd81
.done:  rts

mvs_system_io:
        moveq   #0,d7
        move.b  REG_STATUS_B,d7
        tst.b   MVS_MODAL_KEYS
        beq.s   .new
        ; Swallow the trailing Start or Coin when the two switches release
        ; on different frames. The arcade must not see a fresh edge.
        move.b  d7,d0
        andi.b  #3,d0
        cmpi.b  #3,d0
        bne.w   .consume
        btst    #0,REG_STATUS_A
        beq.w   .consume
        sf      MVS_MODAL_KEYS
.new:   btst    #0,d7
        bne.s   .normal
        ifne SOFT_RB
        move.b  REG_P1CNT,d0
        andi.b  #$f0,d0
        beq.w   .done                  ; hal_inputs owns Start+A+B+C+D
        endif
        btst    #0,REG_STATUS_A
        beq.s   .menu
        btst    #1,d7
        beq.s   .menu
        move.b  REG_P1CNT,d0
        andi.b  #$70,d0
        bne.s   .normal
.menu:  st      MVS_MODAL_KEYS
        bsr.w   mvs_menu_fix_save
        ifne FIX_BLANK
        move.b  d0,REG_CRTFIX
        else
        move.b  d0,REG_BRDFIX
        endif
.normal:
        move.w  $10fe00,-(sp)          ; BIOS accepted balance before polling
        move.b  BIOS_FRAME_SKIP,-(sp)
        move.b  BIOS_USER_MODE,-(sp)
        st      BIOS_FRAME_SKIP
        tst.b   MVS_MODAL_KEYS
        bne.s   .io
        move.b  d7,d0
        andi.b  #$0a,d0
        cmpi.b  #$0a,d0
        beq.s   .io
        tst.b   MVS_SESSION
        bne.s   .io
        ; Also protect an active game resumed from an older save state.
        tst.b   $10908c
        bne.s   .slots
        tst.l   $109e52
        bne.s   .io
.slots: moveq   #0,d1
        moveq   #5,d0
        lea     $d00124,a0
.count: tst.w   (a0)
        beq.s   .next
        addq.w  #1,d1
.next:  addq.l  #4,a0
        dbra    d0,.count
        cmpi.w  #2,d1
        blo.s   .io
        clr.b   BIOS_FRAME_SKIP        ; native Select callback and cabinet policy
        move.b  #1,BIOS_USER_MODE
.io:    jsr     SYSTEM_IO
        move.b  (sp)+,BIOS_USER_MODE
        move.b  (sp)+,BIOS_FRAME_SKIP
        move.w  (sp)+,d1
        tst.b   MVS_MODAL_KEYS
        beq.s   .select
        move.b  d0,REG_CRTFIX
        bsr.w   mvs_menu_fix_restore
.consume: ori.b #5,IO_MIRROR+$25        ; consume the menu chord
        rts
.select:
        move.b  REG_STATUS_B,d0
        andi.b  #$0a,d0
        cmpi.b  #$0a,d0
        beq.s   .done
        btst    #0,REG_STATUS_A
        beq.s   .done
        cmp.w   $10fe00,d1             ; only if UniBIOS actually granted credit
        bhs.s   .done
        move.b  #4,MVS_COIN_PULSE
.done:  rts

mvs_demo_end:
        cmpi.b  #4,$10fd81
        beq.s   .yield
        cmpi.b  #5,$10fd81
        beq.s   .yield
        rts
.yield: jmp     hal_return_slot

; Save the game's FIX map in unused LSPC VRAM for the duration of the menu.
; The cartridge-font variant clears surrounding cells with the transparent tile.
mvs_menu_fix_save:
        move.w  #1,REG_VRAMMOD
        move.w  #FIXMAP,d0
        move.w  #MVS_FIX_SAVE,d1
        move.w  #$500-1,d2
.next:  move.w  d0,REG_VRAMADDR
        move.w  REG_VRAMRW,d3
        ifne FIX_BLANK
        move.w  #FIX_BLANK,REG_VRAMRW
        else
        move.w  #$20,REG_VRAMRW
        endif
        move.w  d1,REG_VRAMADDR
        move.w  d3,REG_VRAMRW
        addq.w  #1,d0
        addq.w  #1,d1
        dbra    d2,.next
        rts
mvs_menu_fix_restore:
        move.w  #1,REG_VRAMMOD
        move.w  #MVS_FIX_SAVE,d0
        move.w  #FIXMAP,d1
        move.w  #$500-1,d2
.next:  move.w  d0,REG_VRAMADDR
        move.w  REG_VRAMRW,d3
        move.w  d1,REG_VRAMADDR
        move.w  d3,REG_VRAMRW
        addq.w  #1,d0
        addq.w  #1,d1
        dbra    d2,.next
        rts
