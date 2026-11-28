;/------------------------------------------------------------------------------------------\
;|							CheckADOS - are ADOS and ADOX there?							|
;|------------------------------------------------------------------------------------------|
;| Two routines to copy into your own program, and a small program that prints what they	|
;| find:																					|
;|	DetectADOS	- is the DOS in memory ADOS, and which version?								|
;|	DetectADOX	- is the ADOX extension loaded, and which version?							|
;|																							|
;| Load it as CODE at 32768 (CLEAR 32767: LOAD "name" CODE, then CALL 32768).				|
;| It works under any DOS.  See Docs/Hooks.md, "Is ADOS loaded?".							|
;\------------------------------------------------------------------------------------------/

IO_LMPR:					EQU		250						; Pages sections A and B
SVAR_DOSFLG:				EQU		&5bc2					; The DOS's page, 0 = no DOS
JSETSTRM:					EQU		&0112					; ROM: print to stream A
JCLSBL:						EQU		&014e					; ROM: clear the screen (A = 0)

; Pen colours.  The screen may have 16 colours (MODE 4) or only 4 (MODE 3, where the pen is
; taken AND 3), so these are ones that show in both: never 4, which is black in MODE 3.
PEN:						EQU		16						; Print control code: the next byte is the colour
RED:						EQU		2
CYAN:						EQU		5
YELLOW:						EQU		6
WHITE:						EQU		7

DOS_Signature:				EQU		&0212					; In ADOS's page: "ADOS", major, minor
HOOK_ADOXVersion:			EQU		191

							org		&8000
							dump	1, &0000
							autoexec

;--------------------------------------------------------------------------------------------
; The program
;--------------------------------------------------------------------------------------------
Start:
							xor		a
							call	JCLSBL
							ld		a, 2					; The upper screen
							call	JSETSTRM

							call	DetectADOS
							jr		nc, @NoADOS
							ld		hl, TextADOS
							call	PrintVersion

							; Only ask about ADOX once ADOS is known to be there: under
							; MasterDOS a hook code above 174 crashes the machine
							call	DetectADOX
							jr		nc, @NoADOX
							ld		hl, TextADOX
							call	PrintVersion
							jr		@Done
@NoADOX:
							ld		hl, TextNoADOX
							call	PrintText
							jr		@Done
@NoADOS:
							ld		hl, TextNoADOS
							call	PrintText
@Done:
							ld		bc, 0
							ret

;--------------------------------------------------------------------------------------------
; Is the DOS ADOS?  It looks for ADOS's name in the DOS page, and calls no hook, so it is
; safe whatever DOS is loaded (or none).
;
; The DOS page is paged into section A (in place of ROM 0) for a moment.  That also moves
; section B, which holds the system variables and BASIC's stack, so interrupts are off and
; nothing is pushed or called until it is back.  So this code can be anywhere from 32768 up.
;--------------------------------------------------------------------------------------------
; INPUT:
;	Interrupts on (they are turned on again)
; OUTPUT:
;	Carry set : ADOS.  D = major version, E = minor version
;	Carry clear : not ADOS, or no DOS
;	Corrupts A, BC, DE, HL
;--------------------------------------------------------------------------------------------
DetectADOS:
							ld		a, (SVAR_DOSFLG)
							and		a
							ret		z						; No DOS (carry clear)
							and		&1f
							or		&20						; RAM, not ROM 0, in section A
							ld		b, a

							di
							in		a, (IO_LMPR)
							ld		c, a					; C = the paging to put back
							and		&c0						; Keep the other two bits
							or		b
							out		(IO_LMPR), a
							ld		a, c
							ld		hl, DOS_Signature
							ld		de, Signature
							ld		bc, 6
							ldir
							out		(IO_LMPR), a
							ei

							ld		hl, Signature
							ld		de, SignatureWanted
							ld		b, 4
@Compare:
							ld		a, (de)
							cp		(hl)
							jr		nz, @Different
							inc		hl
							inc		de
							djnz	@Compare
							ld		d, (hl)					; Major
							inc		hl
							ld		e, (hl)					; Minor
							scf
							ret
@Different:
							and		a						; Carry clear
							ret

;--------------------------------------------------------------------------------------------
; Is ADOX loaded?  Hook 191 gives back ADOX's version in BC'.  Without ADOX the hook does
; nothing, and BC' comes back as BC went in, so pass 0 (not a version).
;
; ONLY call this after DetectADOS has said the DOS is ADOS.
;--------------------------------------------------------------------------------------------
; INPUT:
;	None
; OUTPUT:
;	Carry set : ADOX.  D = major version, E = minor version
;	Carry clear : no ADOX
;	Corrupts A, BC, DE, HL and the alternate registers
;--------------------------------------------------------------------------------------------
DetectADOX:
							ld		bc, 0
							rst		8
							db		HOOK_ADOXVersion
							exx								; Results are in the alternate registers
							push	bc
							exx
							pop		de						; D = major, E = minor
							ld		a, d
							or		e
							ret		z						; Still 0: no ADOX (carry clear)
							scf
							ret

;--------------------------------------------------------------------------------------------
; Printing
;--------------------------------------------------------------------------------------------
; Print the text at HL, then the version D.E and a new line
PrintVersion:
							push	de
							call	PrintText
							pop		de
							ld		a, d
							call	PrintNumber
							ld		a, "."
							rst		16
							ld		a, e
							call	PrintNumber
							ld		hl, TextEndLine
							jr		PrintText

; Print A (0 - 99)
PrintNumber:
							ld		b, "0" - 1
@Tens:
							inc		b
							sub		10
							jr		nc, @Tens
							add		a, "0" + 10
							ld		c, a					; The units digit
							ld		a, b
							cp		"0"
							jr		z, @Units				; No leading zero
							push	bc
							rst		16
							pop		bc
@Units:
							ld		a, c
							rst		16
							ret

; Print the 0 terminated text at HL (keeps DE)
PrintText:
							ld		a, (hl)
							inc		hl
							and		a
							ret		z
							push	de
							push	hl
							rst		16
							pop		hl
							pop		de
							jr		PrintText

TextADOS:					db		PEN, CYAN
							dm		"ADOS present, version "
							db		0
TextADOX:					db		PEN, CYAN
							dm		"ADOX present, version "
							db		0
TextNoADOX:					db		PEN, YELLOW
							dm		"ADOX not loaded"
							db		PEN, WHITE, 13, 0
TextNoADOS:					db		PEN, RED
							dm		"ADOS not present"
							db		PEN, WHITE, 13, 0
TextEndLine:				db		PEN, WHITE, 13, 0

SignatureWanted:			dm		"ADOS"
Signature:					ds		6						; What the DOS page holds
