;/------------------------------------------------------------------------------------------\
;|								TYPE - show a text file										|
;|------------------------------------------------------------------------------------------|
;|	TYPE name$ [,width]			Print a file's text ("X:path/name", on any drive)		|
;|																							|
;| The file is read a piece at a time, so it can be any length.								|
;|																							|
;| Without a width, CR, LF and CR LF line ends are all shown as new lines, tabs as a space,	|
;| and other control characters are left out.												|
;|																							|
;| With a width (1-255) the file is fixed length lines, as Tasword, Outwrite or a diskzine	|
;| store them: each width bytes is a line, shown without its trailing spaces.  Every byte	|
;| takes a column, so any that isn't printable (under 32, or 128 and over) is a space.		|
;\------------------------------------------------------------------------------------------/

							include	"ADOXAPI.asm"

							org		ADXCMD_Base
							dump	1, &0000

							dm		"ADOC"
							db		ADXAPI_VersionNumber
							ASSERT	$ == ADXCMD_Entry

							; The command stays loaded between uses, so set everything up
							xor		a
							ld		(Width), a
							ld		(LineLen), a
							ld		(Before), a

							call	ADXAPI_ExpectString
							ld		a, b
							ld		(NameLen), a
							and		a
							jr		z, @Kept
							ld		de, Name
							ld		c, b
							ld		b, 0
							ldir
@Kept:
							call	ADXAPI_GetChar
							cp		","
							jr		nz, @Args
							call	ADXAPI_NextChar
							call	ADXAPI_ExpectNumber
							ld		a, b
							and		a
							jr		nz, @Range
							or		c
							jr		nz, @Width
@Range:
							ld		a, ADXERR_OutOfRange
							jp		ADXAPI_Error
@Width:
							ld		(Width), a
@Args:
							call	ADXAPI_CheckEnd

							ld		hl, Name
							ld		a, (NameLen)
							ld		b, a
							call	ADXAPI_OpenFile
@Read:
							ld		de, Buffer
							ld		bc, BufferSize
							call	ADXAPI_ReadFile
							ld		a, b
							or		c
							jr		z, @Done
							ld		hl, Buffer
@Next:
							ld		a, (hl)
							inc		hl
							push	hl
							push	bc
							call	PutChar
							pop		bc
							pop		hl
							dec		bc
							ld		a, b
							or		c
							jr		nz, @Next
							jr		@Read

@Done:
							call	ADXAPI_CloseFile
							ld		a, (Width)
							and		a
							jr		z, @EndText
							ld		a, (LineLen)
							and		a
							ret		z
							jr		FlushLine

							; End on a new line
@EndText:
							ld		a, (Before)
							cp		&0d
							ret		z
							cp		&0a
							ret		z
							ld		a, &0d
							jp		ADXAPI_PrintChar

;--------------------------------------------------------------------------------------------
; Show the file's next byte.  INPUT: A
PutChar:
							ld		e, a
							ld		a, (Width)
							and		a
							jr		nz, PutFixed

							; Text with line ends
							ld		a, (Before)
							ld		d, a
							ld		a, e
							ld		(Before), a
							cp		&0a
							jr		nz, @NotLF
							ld		a, d
							cp		&0d
							ret		z						; CR LF: the CR did it
							ld		a, &0d
							jp		ADXAPI_PrintChar
@NotLF:
							cp		&09
							jr		nz, @NotTab
							ld		a, " "
@NotTab:
							cp		&0d
							jp		z, ADXAPI_PrintChar
							cp		" "
							ret		c
							cp		128
							ret		nc
							jp		ADXAPI_PrintChar

							; Fixed length lines.  A = the width, E = the byte
PutFixed:
							ld		d, a
							ld		a, e
							cp		" "
							jr		c, @Space
							cp		128
							jr		c, @Keep
@Space:
							ld		a, " "
@Keep:
							ld		hl, LineLen
							ld		c, (hl)
							inc		(hl)
							ld		b, 0
							ld		hl, LineBuf
							add		hl, bc
							ld		(hl), a
							ld		a, c
							inc		a
							cp		d
							ret		nz

; Print the line without its trailing spaces, then a new line
FlushLine:
							ld		a, (LineLen)
							ld		c, a
							ld		b, 0
							xor		a
							ld		(LineLen), a
							ld		hl, LineBuf
							add		hl, bc
@Trim:
							ld		a, c
							and		a
							jr		z, @NewLine
							dec		hl
							ld		a, (hl)
							cp		" "
							jr		nz, @Print
							dec		c
							jr		@Trim
@Print:
							ld		hl, LineBuf
							call	ADXAPI_PrintString
@NewLine:
							ld		a, &0d
							jp		ADXAPI_PrintChar

;--------------------------------------------------------------------------------------------
; Workspace, after the code (not in the file)
CodeEnd:
Width:						EQU		CodeEnd						; 0 = text with line ends
LineLen:					EQU		Width + 1
Before:						EQU		LineLen + 1					; The byte before
NameLen:					EQU		Before + 1
Name:						EQU		NameLen + 1					; 255
LineBuf:					EQU		Name + 255					; 255
Buffer:						EQU		LineBuf + 255
BufferSize:					EQU		8192
							ASSERT	Buffer + BufferSize <= ADXCMD_End
