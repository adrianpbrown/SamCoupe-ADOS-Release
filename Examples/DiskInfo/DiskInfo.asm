;/------------------------------------------------------------------------------------------\
;|					DiskInfo - read any sector of a card or drive by its number				|
;|------------------------------------------------------------------------------------------|
;| Uses ADOX's hooks 184 and 186: for each device (card, hard drive or floppy drive) it		|
;| prints the size hook 184 gives, then reads sector 0 with hook 186 and prints the			|
;| partition table in it, if it has one.													|
;|																							|
;| It needs ADOS with ADOX loaded: OPEN "ADOX" first.										|
;| Load it as CODE at 32768 (CLEAR 32767: LOAD "name" CODE, then CALL 32768).				|
;| See Docs/Hooks.md, "Sectors by LBA".														|
;\------------------------------------------------------------------------------------------/

IO_LMPR:					EQU		250						; Pages sections A and B
IO_HMPR:					EQU		251						; Pages sections C and D
SVAR_DOSFLG:				EQU		&5bc2					; The DOS's page, 0 = no DOS
JSETSTRM:					EQU		&0112					; ROM: print to stream A
JCLSBL:						EQU		&014e					; ROM: clear the screen (A = 0)

DOS_Signature:				EQU		&0212					; In ADOS's page: "ADOS"
DOS_Errors:					EQU		&0250					; ... DVAR 48: not 0, errors come back to us
HOOK_DeviceSize:			EQU		184
HOOK_ReadSectors:			EQU		186
HOOK_ADOXVersion:			EQU		191

Devices:					EQU		9						; 0-8
FirstFloppy:				EQU		7						; 7 and 8 are the floppy drives
ERR_NoDrive:				EQU		103						; Hook 184: there is no such device

; A partition table: four entries of 16 bytes at offset 446 of sector 0, then &55, &AA
MBR_Entries:				EQU		446
MBR_EntrySize:				EQU		16
MBR_Type:					EQU		4						; In an entry: 0 = not used
MBR_First:					EQU		8						; 4 bytes: its first sector
MBR_Sectors:				EQU		12						; 4 bytes: how many
MBR_Signature:				EQU		510

; Pen colours that show in MODE 3 and MODE 4 (see DriveList)
PEN:						EQU		16
RED:						EQU		2
CYAN:						EQU		5
YELLOW:						EQU		6
WHITE:						EQU		7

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
							call	JSETSTRM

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

							xor		a
@NextDevice:
							ld		(Device), a
							call	ShowDevice
							ld		a, (Device)
							inc		a
							cp		Devices
							jr		c, @NextDevice
							ld		bc, 0
							ret

;--------------------------------------------------------------------------------------------
; Device number Device: its size, then its partition table
;--------------------------------------------------------------------------------------------
ShowDevice:
							; The size.  With DVAR 48 set an error comes back here, rather than
							; stopping the program: a device that isn't there gives "No drive".
							ld		a, 1
							call	SetErrors
							ld		a, (Device)
							rst		8
							db		HOOK_DeviceSize
							call	Results
							ret		z						; No such device
							ret		c						; Another error (reported)

							; The device and its size
							ld		a, YELLOW
							call	SetPen
							ld		a, (Device)
							ld		hl, DeviceNames
							call	PrintName
							ld		a, WHITE
							call	SetPen
							ld		hl, (Size)
							ld		de, (Size + 2)
							call	PrintNumber
							ld		hl, TextSectors
							call	PrintText

							; The floppy drives have no partition table
							ld		a, (Device)
							cp		FirstFloppy
							ret		nc

							; Sector 0 to Buffer, which is in the page in section C (this one)
							ld		a, 1
							call	SetErrors
							ld		hl, 0					; DE:HL = the sector
							ld		de, 0
							in		a, (IO_HMPR)
							and		&1f
							ld		c, a					; C = the buffer's page
							ld		b, 1					; B = how many
							ld		ix, Buffer				; IX = its offset (bits 14-15 ignored)
							ld		a, (Device)
							rst		8
							db		HOOK_ReadSectors
							call	Results
							ret		c

							; A partition table ends &55, &AA.  (A BDOS card, or a FAT card with no
							; table, has none.)
							ld		hl, (Buffer + MBR_Signature)
							ld		de, &aa55
							and		a
							sbc		hl, de
							ld		hl, TextNoTable
							jp		nz, PrintText

							ld		ix, Buffer + MBR_Entries
							ld		b, 4
@Entry:
							push	bc
							ld		a, (ix + MBR_Type)
							and		a
							call	nz, ShowEntry
							ld		de, MBR_EntrySize
							add		ix, de
							pop		bc
							djnz	@Entry
							ret

; The partition table entry at IX: its type, first sector and size
ShowEntry:
							ld		a, CYAN
							call	SetPen
							ld		hl, TextType
							call	PrintText
							ld		a, (ix + MBR_Type)
							call	PrintHex
							ld		hl, TextFrom
							call	PrintText
							ld		l, (ix + MBR_First + 0)
							ld		h, (ix + MBR_First + 1)
							ld		e, (ix + MBR_First + 2)
							ld		d, (ix + MBR_First + 3)
							call	PrintNumber
							ld		hl, TextSize
							call	PrintText
							ld		l, (ix + MBR_Sectors + 0)
							ld		h, (ix + MBR_Sectors + 1)
							ld		e, (ix + MBR_Sectors + 2)
							ld		d, (ix + MBR_Sectors + 3)
							call	PrintNumber
							ld		a, WHITE
							call	SetPen
							ld		a, 13
							jp		PrintChar

;--------------------------------------------------------------------------------------------
; After a hook: put DVAR 48 back to 0, keep DE':HL' in Size, and report an error.
; Z if the error was "No drive", else C if there was another one
;--------------------------------------------------------------------------------------------
Results:
							exx
							ld		(Size), hl
							ld		(Size + 2), de
							exx
							ex		af, af'					; Carry in F' = it failed, A' = the error
							push	af
							ex		af, af'
							xor		a
							call	SetErrors
							pop		af
							jr		c, @Error
							or		1						; NZ, NC
							ret
@Error:
							cp		ERR_NoDrive
							ret		z
							push	af
							ld		a, RED
							call	SetPen
							ld		hl, TextDevice
							call	PrintText
							ld		a, (Device)
							call	PrintDigit
							ld		hl, TextError
							call	PrintText
							pop		af
							ld		l, a
							ld		h, 0
							ld		de, 0
							call	PrintNumber
							ld		a, WHITE
							call	SetPen
							ld		a, 13
							call	PrintChar
							or		1
							scf								; NZ, C
							ret

;--------------------------------------------------------------------------------------------
; POKE DVAR 48, A: not 0, a hook's error comes back to the program.  Only leave it set around
; your own calls.  The DOS page is paged into section A for a moment, so nothing is pushed or
; called while it is.  Corrupts A, C, DE
;--------------------------------------------------------------------------------------------
SetErrors:
							ld		e, a
							ld		a, (SVAR_DOSFLG)
							and		&1f
							or		&20						; RAM, not ROM 0, in section A
							ld		d, a
							di
							in		a, (IO_LMPR)
							ld		c, a					; C = the paging to put back
							and		&40						; (Not write protected)
							or		d
							out		(IO_LMPR), a
							ld		a, e
							ld		(DOS_Errors), a
							ld		a, c
							out		(IO_LMPR), a
							ei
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

; Print in colour A from here on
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
							jr		PrintText

; Print A as two hex digits
PrintHex:
							push	af
							rrca
							rrca
							rrca
							rrca
							call	@Nibble
							pop		af
@Nibble:
							and		15
							cp		10
							jr		c, PrintDigit
							add		a, "A" - "0" - 10
PrintDigit:
							add		a, "0"
							jr		PrintChar

; Print DE:HL in decimal
PrintNumber:
							ld		(Number), hl
							ld		(Number + 2), de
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
DeviceNames:				dw		TextDev0, TextDev1, TextDev2, TextDev3, TextDev4
							dw		TextDev5, TextDev6, TextDev7, TextDev8

TextDev0:					dm		"0 Atom Lite right master: "
							db		0
TextDev1:					dm		"1 Atom Lite right slave: "
							db		0
TextDev2:					dm		"2 Atom Lite left master: "
							db		0
TextDev3:					dm		"3 Atom Lite left slave: "
							db		0
TextDev4:					dm		"4 Atom master: "
							db		0
TextDev5:					dm		"5 Atom slave: "
							db		0
TextDev6:					dm		"6 Trinity: "
							db		0
TextDev7:					dm		"7 Floppy 1: "
							db		0
TextDev8:					dm		"8 Floppy 2: "
							db		0
TextSectors:				dm		" sectors"
							db		13, 0
TextNoTable:				dm		"  No partition table"
							db		13, 0
TextType:					dm		"  Type "
							db		0
TextFrom:					dm		" at "
							db		0
TextSize:					dm		" size "
							db		0
TextDevice:					dm		"Device "
							db		0
TextError:					dm		": error "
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

Device:						ds		1
Size:						ds		4
Number:						ds		4
Buffer:						ds		512
