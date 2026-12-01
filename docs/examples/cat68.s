; print the catalog of the prefix through the CATALOG vector, then of /DOCS by name
CATALOG	equ	$1020
	org $21000
	sub.l a0,a0		; A0 = 0: the prefix
	jsr CATALOG
	bne .r			; D0.B = the ProDOS error (Z clear)
	lea path,a0		; A0 = a counted pathname
	jsr CATALOG
.r:
	rts
path:	dc.b 5,"/DOCS"
