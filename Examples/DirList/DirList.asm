;/------------------------------------------------------------------------------------------\
;|							DirList - list a folder from your own code						|
;|------------------------------------------------------------------------------------------|
;| Uses ADOX's hook 190, which gives a record for each entry in a folder: its name, whether	|
;| it is a folder, its type and its length.  It works on any drive.							|
;|																							|
;| It lists the current folder.  Change the name in Header to list another.					|
;| WithTypes says whether to read the .info of each file on a FAT drive for its type.		|
;|																							|
;| It needs ADOS with ADOX loaded: OPEN "ADOX" first.										|
;| Load it as CODE at 32768 (CLEAR 32767: LOAD "name" CODE, then CALL 32768).				|
;| See Docs/Hooks.md, "Listing a folder".													|
;\------------------------------------------------------------------------------------------/

IO_LMPR:					EQU		250						; Pages sections A and B
IO_HMPR:					EQU		251						; Pages sections C and D
SVAR_DOSFLG:				EQU		&5bc2					; The DOS's page, 0 = no DOS
JSETSTRM:					EQU		&0112					; ROM: print to stream A
JCLSBL:						EQU		&014e					; ROM: clear the screen (A = 0)

DOS_Signature:				EQU		&0212					; In ADOS's page: "ADOS"
HOOK_List:					EQU		190
HOOK_ADOXVersion:			EQU		191

; A record from hook 190
REC_Type:					EQU		0						; SAM type, 21 = folder, 0 = not known
REC_Flags:					EQU		1						; Bit 0 protected, bit 1 disk image
REC_Length:					EQU		2						; 4 bytes
REC_NameLen:				EQU		6
REC_Name:					EQU		7						; 0 terminated
REC_Size:					EQU		72

; Pen colours.  The screen may have 16 colours (MODE 4) or only 4 (MODE 3, where the pen is
; taken AND 3), so these are ones that show in both: never 4, which is black in MODE 3.
PEN:						EQU		16						; Print control code: the next byte is the colour
RED:						EQU		2
CYAN:						EQU		5
YELLOW:						EQU		6
WHITE:						EQU		7

TYPE_BASIC:					EQU		16
TYPE_Folder:				EQU		21

Records:					EQU		8						; Asked for at a time
WithTypes:					EQU		1						; 1: real types for files on a FAT drive (slower)

Stream:						EQU		2						; The upper screen

							org		&8000
							dump	1, &0000
							autoexec

;--------------------------------------------------------------------------------------------
; The program
;--------------------------------------------------------------------------------------------
Start:
							xor		a
							call	JCLSBL
							ld		a, Stream
							call	SetStream

							; ADOS first: under another DOS hook 191 may crash the machine
							call	DetectADOS
							ld		hl, TextNoADOS
							jp		nz, PrintText			; (and back to BASIC)

							; ADOX loaded?  Without it hook 190 does nothing
							ld		bc, 0
							rst		8
							db		HOOK_ADOXVersion
							exx								; Results are in the alternate registers
							push	bc
							exx
							pop		hl						; HL = major * 256 + minor, 0 = no ADOX
							ld		a, h
							or		l
							ld		hl, TextNoADOX
							jp		z, PrintText

							ld		hl, 0
							ld		(Position), hl
							ld		(Total), hl
@NextBatch:
							ld		ix, Header				; The folder to list
							ld		hl, (Position)			; Where to carry on from
							ld		de, Buffer				; The buffer's offset in its page
							ld		bc, Records
							in		a, (IO_HMPR)			; ... which is the one in section C
							and		&1f
if WithTypes
							or		&80						; Bit 7: types for FAT files
endif
							rst		8
							db		HOOK_List
							exx
							ld		(Position), hl
							ld		(Count), bc
							exx

							ld		ix, Buffer
							ld		a, (Count)
							and		a
							jr		z, @Finished
							ld		b, a
@NextRecord:
							push	bc
							push	ix
							call	PrintRecord
							pop		ix
							ld		de, REC_Size
							add		ix, de
							ld		hl, (Total)
							inc		hl
							ld		(Total), hl
							pop		bc
							djnz	@NextRecord

							; A full buffer: there may be more
							ld		a, (Count)
							cp		Records
							jr		z, @NextBatch
@Finished:
							ld		a, CYAN
							call	SetPen
							ld		hl, (Total)
							ld		(Number), hl
							ld		hl, 0
							ld		(Number + 2), hl
							call	PrintNumber
							ld		hl, TextEntries
							call	PrintText
							ld		bc, 0
							ret

;--------------------------------------------------------------------------------------------
; Print the record at IX: the name, then <DIR>, or the type and length
;--------------------------------------------------------------------------------------------
PrintRecord:
							ld		a, (ix + REC_Type)				; Folders in yellow, files in white
							cp		TYPE_Folder
							ld		a, YELLOW
							jr		z, @Colour
							ld		a, WHITE
@Colour:
							call	SetPen
							push	ix
							pop		hl
							ld		de, REC_Name
							add		hl, de
							ld		b, (ix + REC_NameLen)
							ld		a, b
							and		a
							jr		z, @Named
@Name:
							ld		a, (hl)
							cp		" "
							jr		c, @Unprintable
							cp		127
							jr		c, @Printable
@Unprintable:
							ld		a, "?"
@Printable:
							call	PrintChar
							inc		hl
							djnz	@Name
@Named:
							ld		a, " "
							call	PrintChar

							ld		a, (ix + REC_Type)
							cp		TYPE_Folder
							ld		hl, TextFolder
							jp		z, PrintText

							; The type's name: BASIC to SCREEN$, else just "file"
							ld		hl, TextFile
							sub		TYPE_BASIC
							cp		TYPE_Folder - TYPE_BASIC
							jr		nc, @HaveType
							add		a, a
							ld		e, a
							ld		d, 0
							ld		hl, TypeNames
							add		hl, de
							ld		e, (hl)
							inc		hl
							ld		d, (hl)
							ex		de, hl
@HaveType:
							ld		a, CYAN
							call	SetPen
							call	PrintText
							ld		a, " "
							call	PrintChar

							ld		l, (ix + REC_Length + 0)
							ld		h, (ix + REC_Length + 1)
							ld		(Number), hl
							ld		l, (ix + REC_Length + 2)
							ld		h, (ix + REC_Length + 3)
							ld		(Number + 2), hl
							call	PrintNumber

							ld		hl, TextImage
							bit		1, (ix + REC_Flags)
							call	nz, PrintText
							ld		hl, TextProtected
							bit		0, (ix + REC_Flags)
							call	nz, PrintText
							ld		a, WHITE
							call	SetPen
							ld		a, 13
							jp		PrintChar

;--------------------------------------------------------------------------------------------
; Print the 32 bit Number in decimal (destroys it)
;--------------------------------------------------------------------------------------------
PrintNumber:
							ld		b, 0					; Digits stacked
@Digit:
							; Number = Number / 10, A = the remainder
							push	bc
							ld		hl, Number + 3
							ld		b, 4
							xor		a
@Byte:
							ld		c, (hl)
							ld		d, 8
@Bit:
							sla		c
							rla
							cp		10
							jr		c, @NoSubtract
							sub		10
							inc		c
@NoSubtract:
							dec		d
							jr		nz, @Bit
							ld		(hl), c
							dec		hl
							djnz	@Byte
							pop		bc

							add		a, "0"
							push	af
							inc		b

							ld		hl, Number
							ld		a, (hl)
							inc		hl
							or		(hl)
							inc		hl
							or		(hl)
							inc		hl
							or		(hl)
							jr		nz, @Digit
@Print:
							pop		af
							call	PrintChar
							djnz	@Print
							ret

;--------------------------------------------------------------------------------------------
; Is the DOS ADOS?  Z if it is (CheckADOS explains how).  Corrupts A, BC, DE, HL
;--------------------------------------------------------------------------------------------
DetectADOS:
							ld		a, (SVAR_DOSFLG)
							and		a
							jr		z, @None
							and		&1f
							or		&20						; RAM, not ROM 0, in section A
							ld		b, a
							di
							in		a, (IO_LMPR)
							ld		c, a
							and		&c0
							or		b
							out		(IO_LMPR), a
							ld		a, c
							ld		hl, DOS_Signature
							ld		de, Signature
							ld		bc, 4
							ldir
							out		(IO_LMPR), a
							ei
							ld		hl, Signature
							ld		de, SignatureWanted
							ld		b, 4
@Compare:
							ld		a, (de)
							cp		(hl)
							ret		nz
							inc		hl
							inc		de
							djnz	@Compare
							ret								; Z
@None:
							inc		a						; NZ
							ret

;--------------------------------------------------------------------------------------------
; Printing (all keep BC, DE, HL and IX)
;--------------------------------------------------------------------------------------------
SetStream:
							jp		JSETSTRM

PrintChar:
							push	bc
							push	de
							push	hl
							push	ix
							rst		16
							pop		ix
							pop		hl
							pop		de
							pop		bc
							ret

; Print in colour A from here on (keeps HL)
SetPen:
							push	af
							ld		a, PEN
							call	PrintChar
							pop		af
							jr		PrintChar

; Print the 0 terminated text at HL
PrintText:
							ld		a, (hl)
							inc		hl
							and		a
							ret		z
							call	PrintChar
							jr		PrintText

;--------------------------------------------------------------------------------------------
; The folder to list, as a 48 byte header: a type (not used), then 14 characters.  Blank is
; the current folder.  End a folder's name with \, for example "D:\GAMES\      ".  For a
; name over 14 characters use hook 195 first.
;--------------------------------------------------------------------------------------------
Header:						db		0
							dm		"              "
							ds		48 - 15

TypeNames:					dw		TextBASIC, TextNumbers, TextStrings, TextCODE, TextSCREEN

TextBASIC:					dm		"BASIC"
							db		0
TextNumbers:				dm		"DATA"
							db		0
TextStrings:				dm		"DATA$"
							db		0
TextCODE:					dm		"CODE"
							db		0
TextSCREEN:					dm		"SCREEN$"
							db		0
TextFile:					dm		"file"
							db		0
TextFolder:					db		PEN, YELLOW
							dm		"<DIR>"
							db		PEN, WHITE, 13, 0
TextImage:					dm		" image"
							db		0
TextProtected:				dm		" protected"
							db		0
TextEntries:				db		PEN, CYAN
							dm		" entries"
							db		PEN, WHITE, 13, 0
TextNoADOS:					db		PEN, RED
							dm		"ADOS not present"
							db		PEN, WHITE, 13, 0
TextNoADOX:					db		PEN, RED
							dm		"Needs ADOX: "
							db		PEN, YELLOW
							dm		"OPEN "
							db		34
							dm		"ADOX"
							db		34, PEN, WHITE, 13, 0

SignatureWanted:			dm		"ADOS"
Signature:					ds		4

Position:					ds		2
Count:						ds		2
Total:						ds		2
Number:						ds		4
Buffer:						ds		Records * REC_Size
