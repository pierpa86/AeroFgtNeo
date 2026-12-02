; Sprite tile codes normally come straight from the active stage's two P-ROM
; tables. Only pages written by game logic need copies in CPU work RAM.
	ifne VRAM_STAGE
LUT_PAGES       equ $100000         ; 128 page pointers
LUT_BOUNCE      equ $100200         ; 128 bytes, largest piece is 8 x 8 words
LUT_WORK        equ G_SLIPLOG       ; seven mutable 256-byte pages

LUT_LINEAR equ LAY_SETS+4           ; first half, excluding the writable page at index 0
lut_init:
	clr.l   LUT_LINEAR
	lea     LUT_PAGES,a0
	moveq   #127,d0
.i:	move.l  #lut_boot,(a0)+
	dbra    d0,.i
	lea     lut_boot,a4
	lea     lut_boot,a5
	bra.s   lut_overlays

; Original stage loader at $2bbca. A4 and A5 address the two 16 KiB sources.
lut_stage:
	move.l  a4,LUT_LINEAR
	movem.l d0-d3/a0-a1,-(sp)
	lea     LUT_PAGES,a0
	moveq   #63,d0
	move.l  a4,d1
	move.l  a5,d2
.s:	move.l  d1,(a0)+
	move.l  d2,252(a0)
	addi.l  #256,d1
	addi.l  #256,d2
	dbra    d0,.s
	bsr.s   lut_overlays
	lea     $4000(a4),a4
	lea     $4000(a5),a5
	move.w  #$ffff,d7
	st      CITY_LAYOUT_PENDING
	addq.w  #1,FZ_LUTGEN
	movem.l (sp)+,d0-d3/a0-a1
	tst.l   -4(a5)
	rts

lut_overlays:
	lea     .list(pc),a0
	lea     LUT_WORK,a1
	moveq   #6,d3
.p:	moveq   #0,d0
	move.b  (a0)+,d0
	lsl.w   #2,d0
	lea     LUT_PAGES,a2
	adda.w  d0,a2
	movea.l (a2),a3
	move.l  a1,(a2)
	moveq   #63,d0
.copy:	move.l  (a3)+,(a1)+
	dbra    d0,.copy
	dbra    d3,.p
	rts
.list:	dc.b $00,$40,$58,$5f,$70,$71,$7f
	even
lut_boot:
v	set 0
	rept 256
	dc.b (-v)&255
v	set v+1
	endr
	even

; A1 returns a contiguous run of up to 64 tile codes at byte offset D0.
; Most page neighbours are contiguous. Bridge the exceptional boundaries in
; the bounce buffer, applying the arcade lookup RAM's 15-bit byte wrap.
lut_resolve:
	movem.l d0-d2/a0,-(sp)
	andi.w  #$7ffe,d0
	move.w  d0,d1
	lsr.w   #6,d1
	andi.w  #$1fc,d1
	lea     LUT_PAGES,a0
	movea.l (a0,d1.w),a1
	andi.w  #$ff,d0
	adda.w  d0,a1
	cmpi.w  #128,d0
	bls.s   .ok
	addq.w  #4,d1
	andi.w  #$1fc,d1
	move.l  (a0,d1.w),d1
	move.w  #256,d2
	sub.w   d0,d2                   ; bytes remaining on the first page
	movea.l a1,a0
	adda.w  d2,a0
	cmpa.l  d1,a0
	beq.s   .ok
	movem.l a2-a3,-(sp)
	lea     LUT_BOUNCE,a2
	move.w  #128,d0
	sub.w   d2,d0
	lsr.w   #1,d2
	subq.w  #1,d2
.one:	move.w  (a1)+,(a2)+
	dbra    d2,.one
	movea.l d1,a3
	lsr.w   #1,d0
	subq.w  #1,d0
.two:	move.w  (a3)+,(a2)+
	dbra    d0,.two
	lea     LUT_BOUNCE,a1
	movem.l (sp)+,a2-a3
.ok:	movem.l (sp)+,d0-d2/a0
	rts

; The shape generator knows its exact rectangle. At this point D2-D4 and
; D6 are scratch. Common runs require just one page pointer and no stack saves.
; D5 = even byte offset, D2 = words minus one, A1 = contiguous result.
lut_shape:
	cmpi.w  #256,d5
	blo.s   .paged
	cmpi.w  #$4000-128,d5          ; even the largest rectangle stays in this half
	bhi.s   .paged
	movea.l LUT_LINEAR,a1
	move.l  a1,d6
	beq.s   .paged                  ; before the first stage load, pages repeat
	adda.w  d5,a1
	rts
.paged:
	move.w  d5,d4
	lsr.w   #6,d4
	andi.w  #$1fc,d4
	lea     LUT_PAGES,a1
	movea.l (a1,d4.w),a1
	moveq   #0,d6
	move.b  d5,d6
	adda.w  d6,a1
	add.w   d2,d2
	add.w   d6,d2                   ; last word offset relative to the first page
	cmpi.w  #256,d2
	blo.s   .ok
	addq.w  #4,d4
	andi.w  #$1fc,d4
	move.l  a0,-(sp)
	lea     LUT_PAGES,a0
	move.l  (a0,d4.w),d3
	move.w  #256,d4
	sub.w   d6,d4
	lea     (a1,d4.w),a0
	cmpa.l  d3,a0
	beq.s   .restore
	lea     LUT_BOUNCE,a0
	lsr.w   #1,d4
	subq.w  #1,d4
.head:
	move.w  (a1)+,(a0)+
	dbra    d4,.head
	movea.l d3,a1
	subi.w  #256,d2
	lsr.w   #1,d2
.tail:
	move.w  (a1)+,(a0)+
	dbra    d2,.tail
	lea     LUT_BOUNCE,a1
.restore:
	movea.l (sp)+,a0
.ok:
	rts

lut_d5_a1:
	move.w  d0,-(sp)
	move.w  d5,d0
	bsr     lut_resolve
	move.w  (sp)+,d0
	rts
lut_d1_a1:
	move.w  d0,-(sp)
	move.w  d1,d0
	bsr     lut_resolve
	move.w  (sp)+,d0
	rts
lut_word_d3:
	move.l  a1,-(sp)
	lea     LUT_PAGES,a1
	move.w  d3,d4
	lsr.w   #6,d4
	andi.w  #$1fc,d4
	movea.l (a1,d4.w),a1
	move.w  d3,d4
	andi.w  #$fe,d4
	move.w  (a1,d4.w),d4
	movea.l (sp)+,a1
	rts
lut_pair:
	movem.l d0/a1,-(sp)
	move.w  d4,d0
	bsr     lut_resolve
	move.w  (a1)+,d3
	move.w  (a1),d4
	movem.l (sp)+,d0/a1
	rts
lut_d4_a4:
	movem.l d0/a1,-(sp)
	move.w  d4,d0
	bsr     lut_resolve
	movea.l a1,a4
	movem.l (sp)+,d0/a1
	rts
lut_d4_a6:
	movem.l d0/a1,-(sp)
	move.w  d4,d0
	bsr     lut_resolve
	movea.l a1,a6
	movem.l (sp)+,d0/a1
	rts
lut_d0_a2:
	move.l  a1,-(sp)
	bsr     lut_resolve
	movea.l a1,a2
	movea.l (sp)+,a1
	rts
lut_d0_a3:
	move.l  a1,-(sp)
	bsr     lut_resolve
	movea.l a1,a3
	movea.l (sp)+,a1
	rts
	endif
