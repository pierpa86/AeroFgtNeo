; Physical LSPC layout. The logical tilemap backing has a fixed VRAM address.
LAY_MIN equ G_DX_LIST+$340
LAY_MIN4 equ G_DX_LIST+$342
LAY_MIN8 equ G_DX_LIST+$344
LAY_GUARD equ G_DX_LIST+$346
LAY_MINSC3 equ G_DX_LIST+$348
LAY_MINSC2 equ G_DX_LIST+$34a
LAY_FG equ G_DX_LIST+$34c
LAY_FGSC2 equ G_DX_LIST+$34e
LAY_FGSC3 equ G_DX_LIST+$350
LAY_FGSC4 equ G_DX_LIST+$352
LAY_DATA equ G_DX_LIST+$354
LAY_DIST equ G_DX_LIST+$356
LAY_POOL1 equ G_DX_LIST+$358
LAY_POOL2 equ G_DX_LIST+$35a
LAY_STRIDE equ G_DX_LIST+$35c
LAY_CAP equ G_DX_LIST+$35e
LAY_SETS equ G_DX_LIST+$360
FIX_MIN equ SPR_PB
FIX_MIN4 equ SPR_PB+4
FIX_MIN8 equ SPR_PB+8
FIX_GUARD equ SPR_PB-1
FIX_MINSC3 equ SCB3+SPR_PB
FIX_MINSC2 equ SCB2+SPR_PB
FIX_FG equ SPR_L1
FIX_FGSC2 equ SCB2+SPR_L1
FIX_FGSC3 equ SCB3+SPR_L1
FIX_FGSC4 equ SCB4+SPR_L1
FIX_DATA equ (SPR_L1-SPR_L0-BG_COLS)*64
FIX_DIST equ SPR_L1-SPR_L0
FIX_POOL1 equ SPR_POOL-1
FIX_POOL2 equ SPR_POOL-2
	ifne VRAM_STAGE
FIX_CAP equ LOW_CAP
FIX_STRIDE equ LOW_STRIDE
	endif
VIDEO_OPERAND macro
	ifne VRAM_STAGE
	\1.w LAY_\2,\3
	else
	\1.w #FIX_\2,\3
	endif
	endm
CMP_RING_INDEX macro
	ifne VRAM_STAGE
	move.l d7,-(sp)
	move.w (a0,d0.w),d7
	cmp.w LAY_MIN,d7
	movem.l (sp)+,d7
	else
	cmpi.w #SPR_PB,(a0,d0.w)
	endif
	endm
CMP_RING_LIMIT macro
	ifne VRAM_STAGE
	move.l d7,-(sp)
	move.w SS_HMIN(a6),d7
	cmp.w LAY_MIN,d7
	movem.l (sp)+,d7
	else
	cmpi.w #SPR_PB,SS_HMIN(a6)
	endif
	endm
