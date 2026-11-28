;/------------------------------------------------------------------------------------------\
;|							DriveList - find the drives from your own code					|
;|------------------------------------------------------------------------------------------|
;| Uses ADOX's hook 188, which gives a record for each drive letter: its format, the		|
;| interface it is on, its size and its state.  No disk is read, so it is quick.			|
;|																							|
;| It needs ADOS with ADOX loaded: OPEN "ADOX" first.										|
;| Load it as CODE at 32768 (CLEAR 32767: LOAD "name" CODE, then CALL 32768).				|
;| See Docs/Hooks.md, "Drive information".													|
;\------------------------------------------------------------------------------------------/

IO_LMPR:					EQU		250						; Pages sections A and B
IO_HMPR:					EQU		251						; Pages sections C and D
SVAR_DOSFLG:				EQU		&5bc2					; The DOS's page, 0 = no DOS
JSETSTRM:					EQU		&0112					; ROM: print to stream A
JCLSBL:						EQU		&014e					; ROM: clear the screen (A = 0)

DOS_Signature:				EQU		&0212					; In ADOS's page: "ADOS"
HOOK_Drives:				EQU		188
HOOK_ADOXVersion:			EQU		191

; A record from hook 188
REC_Letter:					EQU		0
REC_Format:					EQU		1						; 1 SAM floppy, 2 BDOS, 3 FAT12, 4 FAT16, 5 FAT32
REC_Interface:				EQU		2						; 0 Atom Lite, 1 Atom, 2 Trinity, 3 floppy
REC_Unit:					EQU		3						; Atom Lite: bit 0 slave, bit 1 left bay
REC_Flags:					EQU		4						; Bits below
REC_Device:					EQU		5						; Letters with the same one share a drive
REC_Sectors:				EQU		6						; 4 bytes, 512 byte sectors
REC_Records:				EQU		10						; 2 bytes, BDOS only
REC_Record:					EQU		12						; 2 bytes, BDOS only: the current one
REC_Size:					EQU		16

FLAG_Current:				EQU		0
FLAG_Removable:				EQU		1
FLAG_ReadOnly:				EQU		2
FLAG_InImage:				EQU		3
FLAG_Mounted:				EQU		4
FLAG_ActiveBDOS:			EQU		5

FORMAT_BDOS:				EQU		2
INTERFACE_AtomLite:			EQU		0
INTERFACE_Atom:				EQU		1

; Pen colours.  The screen may have 16 colours (MODE 4) or only 4 (MODE 3, where the pen is
; taken AND 3), so these are ones that show in both: never 4, which is black in MODE 3.
PEN:						EQU		16						; Print control code: the next byte is the colour
RED:						EQU		2
CYAN:						EQU		5
YELLOW:						EQU		6
WHITE:						EQU		7

Records:					EQU		8						; ADOS has at most 8 drive letters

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

							; ADOX loaded?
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

							; The drives
							ld		de, Buffer				; The buffer's offset in its page
							ld		bc, Records				; How many records it holds
							in		a, (IO_HMPR)			; ... and its page: the one in section C
							and		&1f
							rst		8
							db		HOOK_Drives
							exx
							ld		(Letters), hl			; H = current drive, L = default drive
							ld		(Count), bc
							exx

							ld		ix, Buffer
							ld		a, (Count)
							and		a
							jr		z, @Done
							ld		b, a
@NextDrive:
							push	bc
							push	ix
							call	PrintDrive
							pop		ix
							ld		de, REC_Size
							add		ix, de
							pop		bc
							djnz	@NextDrive
@Done:
							ld		hl, TextDefault
							call	PrintText
							ld		a, (Letters)
							call	PrintChar
							ld		a, 13
							call	PrintChar
							ld		bc, 0
							ret

;--------------------------------------------------------------------------------------------
; Print the record at IX: a line with the letter, format, size and interface, then one with
; the drive's state if there is anything to say
;--------------------------------------------------------------------------------------------
PrintDrive:
							bit		FLAG_Current, (ix + REC_Flags)	; The current drive in yellow
							ld		a, WHITE
							jr		z, @Colour
							ld		a, YELLOW
@Colour:
							call	SetPen
							ld		a, (ix + REC_Letter)
							call	PrintChar
							ld		a, ":"
							call	PrintChar
							ld		a, " "
							call	PrintChar

							; The format
							ld		a, (ix + REC_Format)
							dec		a
							ld		hl, FormatNames
							call	PrintName

							; The size: sectors / 2 = K, or M from 10000K up
							ld		l, (ix + REC_Sectors + 0)
							ld		h, (ix + REC_Sectors + 1)
							ld		e, (ix + REC_Sectors + 2)
							ld		d, (ix + REC_Sectors + 3)
							call	Halve
							ld		a, "K"
							ld		(Units), a
							ld		a, d
							or		e
							jr		nz, @Megabytes
							push	hl
							ld		bc, 10000
							and		a
							sbc		hl, bc
							pop		hl
							jr		c, @Size
@Megabytes:
							ld		b, 10					; / 1024
@Shift:
							call	Halve
							djnz	@Shift
							ld		a, "M"
							ld		(Units), a
@Size:
							ld		(Number), hl
							ld		(Number + 2), de
							call	PrintNumber
							ld		a, (Units)
							call	PrintChar
							ld		a, " "
							call	PrintChar

							; The interface, and which drive on it
							ld		a, CYAN
							call	SetPen
							ld		a, (ix + REC_Interface)
							ld		hl, InterfaceNames
							call	PrintName
							ld		a, (ix + REC_Interface)
							cp		INTERFACE_AtomLite
							jr		nz, @NotAtomLite
							ld		hl, TextRight
							bit		1, (ix + REC_Unit)
							jr		z, @Bay
							ld		hl, TextLeft
@Bay:
							call	PrintText
							jr		@MasterSlave
@NotAtomLite:
							cp		INTERFACE_Atom
							jr		nz, @Line2
@MasterSlave:
							ld		hl, TextMaster
							bit		0, (ix + REC_Unit)
							jr		z, @Unit
							ld		hl, TextSlave
@Unit:
							call	PrintText
@Line2:
							ld		a, 13
							call	PrintChar
							ld		a, WHITE
							call	SetPen

							; BDOS: the current record
							ld		a, (ix + REC_Format)
							cp		FORMAT_BDOS
							jr		nz, @State
							ld		hl, TextRecord
							call	PrintText
							ld		l, (ix + REC_Record + 0)
							ld		h, (ix + REC_Record + 1)
							call	PrintWord
							ld		hl, TextOf
							call	PrintText
							ld		l, (ix + REC_Records + 0)
							ld		h, (ix + REC_Records + 1)
							call	PrintWord
							ld		a, 13
							call	PrintChar
@State:
							; A word for each flag that is set (not "current": the colour says it)
							ld		a, (ix + REC_Flags)
							ld		c, a
							and		%00111111
							ret		z
							ld		hl, FlagNames
							ld		b, 6
							ld		a, " "
							call	PrintChar
							ld		a, " "
							call	PrintChar
@Flag:
							ld		e, (hl)
							inc		hl
							ld		d, (hl)
							inc		hl
							srl		c
							jr		nc, @NoFlag
							ex		de, hl
							call	PrintText
							ex		de, hl
@NoFlag:
							djnz	@Flag
							ld		a, 13
							jp		PrintChar

; DE:HL = DE:HL / 2
Halve:
							srl		d
							rr		e
							rr		h
							rr		l
							ret

; Print entry A (from 0) of the table of text addresses at HL
PrintName:
							add		a, a
							ld		e, a
							ld		d, 0
							add		hl, de
							ld		e, (hl)
							inc		hl
							ld		d, (hl)
							ex		de, hl
							jp		PrintText

; Print HL in decimal
PrintWord:
							ld		(Number), hl
							ld		hl, 0
							ld		(Number + 2), hl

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
FormatNames:				dw		TextSAM, TextBDOS, TextFAT12, TextFAT16, TextFAT32
InterfaceNames:				dw		TextAtomLite, TextAtom, TextTrinity, TextFloppy
FlagNames:					dw		TextNone, TextRemovable, TextReadOnly, TextInImage, TextMounted, TextActive

TextSAM:					dm		"SAM "
							db		0
TextBDOS:					dm		"BDOS "
							db		0
TextFAT12:					dm		"FAT12 "
							db		0
TextFAT16:					dm		"FAT16 "
							db		0
TextFAT32:					dm		"FAT32 "
							db		0
TextAtomLite:				dm		"Atom Lite"
							db		0
TextAtom:					dm		"Atom"
							db		0
TextTrinity:				dm		"Trinity"
							db		0
TextFloppy:					dm		"floppy"
							db		0
TextRight:					dm		" right"
							db		0
TextLeft:					dm		" left"
							db		0
TextMaster:					dm		" master"
							db		0
TextSlave:					dm		" slave"
							db		0
TextRecord:					dm		"  record "
							db		0
TextOf:						dm		" of "
							db		0
TextNone:					db		0
TextRemovable:				dm		"removable "
							db		0
TextReadOnly:				dm		"read-only "
							db		0
TextInImage:				dm		"in-image "
							db		0
TextMounted:				dm		"mounted "
							db		0
TextActive:					dm		"BDOS-drive"
							db		0
TextDefault:				db		PEN, WHITE
							dm		"Default drive "
							db		0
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

Letters:					ds		2
Count:						ds		2
Number:						ds		4
Units:						ds		1
Buffer:						ds		Records * REC_Size
