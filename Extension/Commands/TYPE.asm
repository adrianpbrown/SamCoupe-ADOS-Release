;/------------------------------------------------------------------------------------------\
;|								TYPE - show a text file										|
;|------------------------------------------------------------------------------------------|
;|	TYPE name$					Print a file's text ("X:path/name", on any drive)		|
;|																							|
;| The file is loaded after this code, so it can be up to about 11.8K.  CR, LF and CR LF	|
;| line ends are all shown as new lines, tabs as a space, and other control characters		|
;| are left out.																			|
;\------------------------------------------------------------------------------------------/

							include	"ADOXAPI.asm"

							org		ADXCMD_Base
							dump	1, &0000

							dm		"ADOC"
							db		ADXAPI_VersionNumber
							ASSERT	$ == ADXCMD_Entry

							call	ADXAPI_ExpectString
							push	hl
							push	bc
							call	ADXAPI_CheckEnd
							pop		bc
							pop		hl
							ld		de, Text
							ld		ix, ADXCMD_End - Text
							call	ADXAPI_LoadFile

							; BC = its length
							ld		hl, Text
							ld		e, 0						; The character before
@Next:
							ld		a, b
							or		c
							jr		z, @Done
							ld		a, (hl)
							inc		hl
							dec		bc
							ld		d, e
							ld		e, a
							cp		&0a
							jr		nz, @NotLF
							ld		a, d
							cp		&0d
							jr		z, @Next					; CR LF: the CR did it
							ld		a, &0d
							jr		@Print
@NotLF:
							cp		&09
							jr		nz, @NotTab
							ld		a, " "
@NotTab:
							cp		&0d
							jr		z, @Print
							cp		" "
							jr		c, @Next
							cp		128
							jr		nc, @Next
@Print:
							push	hl
							push	de
							push	bc
							call	ADXAPI_PrintChar
							pop		bc
							pop		de
							pop		hl
							jr		@Next

							; End on a new line
@Done:
							ld		a, e
							cp		&0d
							ret		z
							cp		&0a
							ret		z
							ld		a, &0d
							jp		ADXAPI_PrintChar

Text:
							ASSERT	$ < ADXCMD_End
