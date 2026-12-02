; The BIOS mirrors the first 160 bytes of the game's block. The cartridge also
; commits at the arcade name-entry exit, including on a single-slot cabinet.
RANK_TABLE      equ $10d1ae
RANK_DEFAULTS   equ $ac4e
RANK_BYTES      equ 10*16
RANK_MAGIC      equ $41465231       ; "AFR1"
RANK_STRIDE     equ RANK_BYTES+8    ; payload, checksum, commit marker

rank_bios_init:
	lea     RANK_DEFAULTS,a0
	lea     RANK_TABLE,a1
	bsr.w   rank_copy
	jmp     SYSTEM_RETURN

; a2 = selected game's assigned block or zero. Physical slot and backup
; index are independent. Check the mapped cartridge against the directory.
rank_block:
	suba.l  a2,a2
	tst.b   $10fd82
	bpl.s   .done
	moveq   #0,d0
	move.b  $d00108,d0
	cmpi.w  #6,d0
	bhs.s   .done
	lsl.w   #2,d0
	lea     $d00124,a0
	adda.w  d0,a0
	cmpi.w  #CART_NGH,(a0)+
	bne.s   .done
	move.w  (a0),d0
	cmpi.w  #8,d0
	bhs.s   .done
	mulu.w  #$1000,d0
	lea     $d00320,a2
	adda.l  d0,a2
.done:	rts

rank_copy:
	moveq   #RANK_BYTES/4-1,d0
.next:	move.l  (a0)+,(a1)+
	dbra    d0,.next
	rts

; a0 = payload. Returns d1 and advances a0 to its checksum.
rank_check:
	moveq   #0,d1
	moveq   #RANK_BYTES/4-1,d0
.next:	rol.l   #5,d1
	add.l   (a0)+,d1
	dbra    d0,.next
	rts

; Z if the record at a0 is complete.
rank_valid:
	cmpi.l  #RANK_MAGIC,RANK_BYTES+4(a0)
	bne.s   .done
	bsr.s   rank_check
	cmp.l   (a0),d1
.done:	rts

rank_after_defaults:
	movem.l d1/a0/a3,-(sp)
	bsr.s   rank_block
	move.l  a2,d0
	beq.s   .done
	movea.l a2,a3
	movea.l a2,a0
	bsr.s   rank_valid
	beq.s   .copy
	lea     RANK_STRIDE(a2),a3
	movea.l a3,a0
	bsr.s   rank_valid
	bne.s   .done
.copy:	movea.l a3,a0
	lea     RANK_TABLE,a1
	bsr.s   rank_copy
.done:	movem.l (sp)+,d1/a0/a3
	movem.l (sp)+,d0/a1-a2          ; displaced arcade epilogue
	rts

rank_after_initials:
	movem.l d0-d1/a0-a3,-(sp)
	move.w  sr,-(sp)
	bsr.w   rank_block
	move.l  a2,d0
	beq.s   .done
	movea.l a2,a0
	bsr.s   rank_valid
	bne.s   .first
	movea.l a2,a0
	bsr.s   .same
	beq.s   .done
	ori.w   #$0700,sr
	move.b  d0,REG_SRAMUNLOCK
	lea     RANK_STRIDE(a2),a3
	movea.l a2,a0
	bsr.s   .write
	bra.s   .primary
.first:	lea     RANK_DEFAULTS,a0
	bsr.s   .same
	beq.s   .done
	ori.w   #$0700,sr
	move.b  d0,REG_SRAMUNLOCK
.primary:
	movea.l a2,a3
	lea     RANK_TABLE,a0
	bsr.s   .write
	move.b  d0,REG_SRAMLOCK
.done:	move.w  (sp)+,sr
	movem.l (sp)+,d0-d1/a0-a3
	lea     32(sp),sp               ; displaced arcade epilogue
	rts
.same:	lea     RANK_TABLE,a1
	moveq   #RANK_BYTES/4-1,d0
.cmp:	cmpm.l  (a0)+,(a1)+
	dbne    d0,.cmp
	rts
.write:	clr.l   RANK_BYTES+4(a3)
	movea.l a3,a1
	bsr.w   rank_copy
	movea.l a3,a0
	bsr.w   rank_check
	move.l  d1,(a1)+
	move.l  #RANK_MAGIC,(a1)
	rts
