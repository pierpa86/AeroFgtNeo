; Native backing for the two arcade tilemaps. Each of 256 object columns
; contributes rows 16..31. An arcade object is at most eight tiles tall
; the shrink renderer also writes two transparent guard rows.
	ifne VRAM_STAGE
TM_FIRST        equ (SPR_L1+BG_COLS)*64+32
	if TM_FIRST+255*64+31>=BG_VRAM
	fail "logical tilemaps exceed the object columns"
	endif
TM_BLOCK        equ $100280       ; TL/TR at 0/2, BL/BR at 128/130
; Translate a logical map byte offset in D1 into an LSPC word address.
; A 2x2 arcade block occupies four consecutive words in TL,TR,BL,BR order.
tm_address:
	move.w  d2,-(sp)
	moveq   #0,d2
	move.b  d1,d2
	andi.w  #$3f00,d1
	add.w   .offset(pc,d2.w),d1
	move.w  (sp)+,d2
	rts
.offset:
toff set 0
	rept 128
	dc.w TM_FIRST+((toff&$60)*2)+(toff&$1c)+((toff&$80)/64)+((toff&2)/2)
toff set toff+2
	endr

; Two bitmaps encode zero, standard, uniform fill or mixed cells by writer.
; The fused sprite path leaves the old list comparison work area free after FX_HSHD.
TM_BLOCK_A      equ G_DX_BUF0+$500
TM_BLOCK_B      equ TM_BLOCK_A+256
	if BG_WHITE>=FX_HMAGIC
	fail "tile format bits overlap HUD state"
	endif

; A3 = cell in either map. Update its dirty bit and format in the same critical
; section as the native four-word write. D1 changes, but D0 and A0 are preserved.
TM_TAG macro
	movem.l d0/d2/a0,-(sp)
	move.w  a3,d0
	move.w  d0,d1
	lsr.w   #8,d1
	andi.w  #31,d1
	andi.w  #$207c,d0
	cmpi.w  #$2000,d0
	blo.s   .offset\@
	subi.w  #$2000-128,d0
.offset\@:
	lea     TM_DIRTY,a0
	move.l  (a0,d0.w),d2
	bset    d1,d2
	move.l  d2,(a0,d0.w)
	st      TM_ANY
	lea     TM_BLOCK_A,a0
	ifc     \1,mixed
	; A logical clear invalidates the four physical words. Materialise zeros
	; before the first single-cell edit, preserving the other three cells.
	move.l  (a0,d0.w),d2
	lea     256(a0),a0
	or.l    (a0,d0.w),d2
	lea     -256(a0),a0
	btst    d1,d2
	bne.s   .valid\@
	movem.w d0-d1,-(sp)
	move.w  a3,d1
	andi.w  #$ff7c,d1
	bsr     tm_address
	move.w  #1,REG_VRAMMOD
	move.w  d1,REG_VRAMADDR
	rept 4
	move.w  #0,REG_VRAMRW
	endr
	movem.w (sp)+,d0-d1
.valid\@:
	endif
	move.l  (a0,d0.w),d2
	ifc     \1,flat
	bclr    d1,d2
	else
	bset    d1,d2
	endif
	move.l  d2,(a0,d0.w)
	lea     TM_BLOCK_B,a0
	move.l  (a0,d0.w),d2
	ifc     \1,standard
	bclr    d1,d2
	else
	bset    d1,d2
	endif
	move.l  d2,(a0,d0.w)
	movem.l (sp)+,d0/d2/a0
	endm

tm_store_block:
	move.w  sr,-(sp)
	ori.w   #$0700,sr
	move.w  d1,-(sp)
	TM_TAG  standard
	move.w  a3,d1
	bsr     tm_address
	move.w  #1,REG_VRAMMOD
	move.w  d1,REG_VRAMADDR
	addq.w  #2,d0
	move.w  d0,REG_VRAMRW
	subq.w  #2,d0
	move.w  d0,REG_VRAMRW
	addq.w  #3,d0
	move.w  d0,REG_VRAMRW
	subq.w  #2,d0
	move.w  d0,REG_VRAMRW
	move.w  (sp)+,d1
	move.w  (sp)+,sr
	addq.w  #3,d0
	rts
tm_flat_block:
	move.w  sr,-(sp)
	ori.w   #$0700,sr
	move.w  d1,-(sp)
	TM_TAG  flat
	move.w  a3,d1
	bsr     tm_address
	move.w  #1,REG_VRAMMOD
	move.w  d1,REG_VRAMADDR
	rept 4
	move.w  d7,REG_VRAMRW
	endr
	move.w  (sp)+,d1
	move.w  (sp)+,sr
	rts

; Both the original string and hexadecimal writers can be used outside video.
tm_one:
	cmpa.l  #G_VRAM0,a3
	blo.w   .cpu
	cmpa.l  #G_VRAM1+$2000,a3
	bhs.w   .cpu
	move.w  sr,-(sp)
	ori.w   #$0700,sr
	move.w  d1,-(sp)
	TM_TAG  mixed
	move.w  a3,d1
	bsr     tm_address
	move.w  d1,REG_VRAMADDR
	move.w  d2,REG_VRAMRW
	move.w  (sp)+,d1
	move.w  (sp)+,sr
	tst.w   d2
	rts
.cpu:	move.w  d2,(a3)
	rts
tm_text:
	bsr.w   tm_one
	lea     128(a3),a3
	rts
tm_hex:
	add.w   d2,d0
	move.w  d2,-(sp)
	move.w  d0,d2
	bsr.w   tm_one
	move.w  (sp)+,d2
	tst.w   d0
	rts

; A cleared block decodes as four zeros in either layer, independently of
; previous VRAM contents. Whole-block writers always replace all four words.
tm_zero_layer:
	movem.l d0/d2/a0,-(sp)
	move.w  sr,-(sp)
	ori.w   #$0700,sr
	moveq   #0,d2
	lea     TM_BLOCK_A,a0
	cmpa.l  #G_VRAM0,a3
	beq.s   .tagclear
	lea     128(a0),a0
.tagclear:
	moveq   #31,d0
.reset:
	move.l  d2,256(a0)
	move.l  d2,(a0)+
	dbra    d0,.reset
	move.w  (sp)+,sr
	lea     $2000(a3),a3
	movem.l (sp)+,d0/d2/a0
	move.w  #$ffff,d7
	rts

tm_boot_clear:
	movea.l (a1)+,a2
	move.l  (a1)+,d4
	cmpa.l  #G_VRAM0,a2
	beq.s   .map
	cmpa.l  #G_VRAM1,a2
	beq.s   .map
	subq.w  #1,d4
	jmp     $510
.map:	movem.l d7/a3,-(sp)
	movea.l a2,a3
	bsr     tm_zero_layer
	movem.l (sp)+,d7/a3
	jmp     $504

tm_boot_test:
	movea.l (a1)+,a2
	move.l  (a1)+,d4
	cmpa.l  #G_VRAM0,a2
	beq.s   .map
	cmpa.l  #G_VRAM1,a2
	beq.s   .map
	subq.w  #1,d4
	jmp     $4a2
.map:	movem.l d0-d3/a0,-(sp)
	move.w  a2,d3
	addi.w  #TM_FIRST,d3
	move.w  #1,REG_VRAMMOD
	moveq   #127,d0
.wgroup: move.w d3,REG_VRAMADDR
	moveq   #31,d1
	move.w  d3,d2
.write:	move.w  d2,REG_VRAMRW
	addq.w  #1,d2
	dbra    d1,.write
	addi.w  #64,d3
	move.b  d0,REG_WATCHDOG
	dbra    d0,.wgroup
	move.w  a2,d3
	addi.w  #TM_FIRST,d3
	moveq   #127,d0
.rgroup: moveq  #31,d1
	move.w  d3,d2
.read:	move.w  d2,REG_VRAMADDR
	nop
	nop
	nop
	nop
	cmp.w   REG_VRAMRW,d2
	bne.s   .bad
	addq.w  #1,d2
	dbra    d1,.read
	addi.w  #64,d3
	move.b  d0,REG_WATCHDOG
	dbra    d0,.rgroup
	bra.s   .end
.bad:	bset    d6,d7
.end:	movem.l (sp)+,d0-d3/a0
	addq.w  #1,d6
	jmp     $496
	endif
