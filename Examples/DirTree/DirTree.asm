;/------------------------------------------------------------------------------------------\
;|							DirTree - list everything on a drive							|
;|------------------------------------------------------------------------------------------|
;| Walks the directory tree with ADOX's hook 190, printing the name of every file and		|
;| folder, with <DIR> after the folders.  Each folder's contents follow it, indented.		|
;| It goes into disk images (DSK / MGT files on a FAT drive) too, marked <IMAGE>.			|
;| A folder or image that can't be read is reported, and the walk carries on.				|
;|																							|
;| It lists the current drive from its root.  Change StartPath to start somewhere else.		|
;|																							|
;| How it remembers where it is: each level of the tree has its own frame, holding the		|
;| hook's position in that folder, the batch of records it last read, and how far through	|
;| the batch it is.  Going into a folder starts the next frame and adds the folder's name	|
;| to the path.  At the end of a folder, the frame before carries on where it left off.		|
;|																							|
;| It needs ADOS with ADOX loaded: OPEN "ADOX" first.										|
;| Load it as CODE at 32768 (CLEAR 32767: LOAD "name" CODE, then CALL 32768).				|
;| See Docs/Hooks.md, "Listing a folder".													|
;\------------------------------------------------------------------------------------------/

IO_LMPR:					EQU		250						; Pages sections A and B
SVAR_DOSFLG:				EQU		&5bc2					; The DOS's page, 0 = no DOS
JSETSTRM:					EQU		&0112					; ROM: print to stream A
JCLSBL:						EQU		&014e					; ROM: clear the screen (A = 0)
SVAR_SCRCT:					EQU		&5c8c					; Scrolls left before the ROM asks "scroll?"

DOS_Signature:				EQU		&0212					; In ADOS's page: "ADOS"
DOS_Errors:					EQU		&0250					; ... DVAR 48: not 0, errors come back to us
HOOK_List:					EQU		190
HOOK_ADOXVersion:			EQU		191
HOOK_LongName:				EQU		195

; A record from hook 190
REC_Type:					EQU		0						; 21 = folder
REC_Flags:					EQU		1						; Bit 1: a disk image
REC_NameLen:				EQU		6
REC_Name:					EQU		7
REC_Size:					EQU		72
TYPE_Folder:				EQU		21
FLAG_Image_Bit:				EQU		1

ProgramPage:				EQU		1						; The page at 32768-49151
Batch:						EQU		8						; Records read at a time
MaxDepth:					EQU		16						; Levels of folders, the start included
MaxPath:					EQU		255						; The longest path hook 195 takes
Indent:						EQU		2						; Spaces for each level

; A level's frame (IX)
FRAME_Position:				EQU		0						; 2 - hook 190's position in the folder
FRAME_Count:				EQU		2						; 1 - records in the batch
FRAME_Index:				EQU		3						; 1 - the next one to print
FRAME_PathLen:				EQU		4						; 1 - the length of the folder's path
FRAME_Records:				EQU		5						; The batch
FRAME_Size:					EQU		FRAME_Records + Batch * REC_Size

; Pen colours, ones that show with 16 colours (MODE 4) and with 4 (MODE 3)
PEN:						EQU		16						; Print control code: the next byte is the colour
RED:						EQU		2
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

							; The first frame: the starting folder
							ld		hl, StartPath
							ld		de, Path
							ld		bc, StartPathEnd - StartPath
							ldir
							ld		a, StartPathEnd - StartPath
							ld		(PathLen), a
							xor		a
							ld		(Depth), a
							ld		ix, Frames
							call	OpenFrame

;--------------------------------------------------------------------------------------------
; Print the next entry of the folder the frame at IX is in
;--------------------------------------------------------------------------------------------
NextEntry:
							ld		a, (ix + FRAME_Index)
							cp		(ix + FRAME_Count)
							jr		c, @HaveEntry

							; The batch is used up.  If it was a full one there may be more.
							ld		a, (ix + FRAME_Count)
							cp		Batch
							jr		nz, LeaveFolder
							call	ReadBatch
							jr		NextEntry

@HaveEntry:
							; IY = the record
							inc		(ix + FRAME_Index)
							push	ix
							pop		hl
							ld		de, FRAME_Records
							add		hl, de
							ld		de, REC_Size
							and		a
							jr		z, @Found
							ld		b, a
@Skip:
							add		hl, de
							djnz	@Skip
@Found:
							push	hl
							pop		iy
							call	PrintEntry

							; Folders and disk images are gone into
							ld		a, (iy + REC_Type)
							cp		TYPE_Folder
							jr		z, EnterFolder
							bit		FLAG_Image_Bit, (iy + REC_Flags)
							jr		z, NextEntry

;--------------------------------------------------------------------------------------------
; Go into the folder (or disk image) whose record is at IY
;--------------------------------------------------------------------------------------------
EnterFolder:
							; Room for another frame?
							ld		a, (Depth)
							cp		MaxDepth - 1
							jr		nc, @TooDeep

							; Room in the path for the name and a \ ?
							ld		a, (PathLen)
							add		a, (iy + REC_NameLen)
							jr		c, @TooDeep
							cp		MaxPath
							jr		nc, @TooDeep

							; Add them to the path
							ld		a, (PathLen)
							ld		e, a
							ld		d, 0
							ld		hl, Path
							add		hl, de
							ex		de, hl					; DE = the end of the path
							push	iy
							pop		hl
							ld		bc, REC_Name
							add		hl, bc					; HL = the name
							ld		c, (iy + REC_NameLen)
							ld		b, 0
							ldir
							ld		a, 92					; A backslash
							ld		(de), a
							ld		a, (PathLen)
							add		a, (iy + REC_NameLen)
							inc		a
							ld		(PathLen), a

							ld		hl, Depth
							inc		(hl)
							ld		de, FRAME_Size
							add		ix, de
							call	OpenFrame
							jp		NextEntry

@TooDeep:
							ld		hl, TextTooDeep
							call	PrintText
							jp		NextEntry

;--------------------------------------------------------------------------------------------
; The end of a folder: back to the one it is in, or finished
;--------------------------------------------------------------------------------------------
LeaveFolder:
							ld		hl, Depth
							ld		a, (hl)
							and		a
							jr		z, @Finished
							dec		(hl)
							ld		de, -FRAME_Size
							add		ix, de
							ld		a, (ix + FRAME_PathLen)
							ld		(PathLen), a
							jp		NextEntry
@Finished:
							ld		bc, 0
							ret								; To BASIC

;--------------------------------------------------------------------------------------------
; Start the frame at IX on the folder in Path.  It is marked as having used up a full batch,
; so the first one is read when the first entry is wanted.
;--------------------------------------------------------------------------------------------
OpenFrame:
							ld		(ix + FRAME_Position + 0), 0
							ld		(ix + FRAME_Position + 1), 0
							ld		(ix + FRAME_Count), Batch
							ld		(ix + FRAME_Index), Batch
							ld		a, (PathLen)
							ld		(ix + FRAME_PathLen), a
							ret

;--------------------------------------------------------------------------------------------
; Read the next batch of records of the folder in Path into the frame at IX
;--------------------------------------------------------------------------------------------
ReadBatch:
							; Have an error (an image in too many pieces, say) come back here, rather
							; than stop the program with a BASIC error
							ld		a, 1
							call	SetErrors

							; The path is the name for the next hook (it is only used once)
							ld		a, (PathLen)
							ld		c, a
							ld		b, 0
							ld		de, Path
							ld		a, ProgramPage			; Path's page
							rst		8
							db		HOOK_LongName

							push	ix
							push	ix
							pop		hl
							ld		de, FRAME_Records
							add		hl, de
							ex		de, hl					; DE = the buffer's offset in its page
							ld		l, (ix + FRAME_Position + 0)
							ld		h, (ix + FRAME_Position + 1)
							ld		ix, Header				; (Its name is ignored)
							ld		bc, Batch
							; The buffer's page.  Bit 7 clear: FAT files' types aren't needed.
							ld		a, ProgramPage
							rst		8
							db		HOOK_List
							exx
							push	hl						; The next position
							push	bc						; The records read
							exx
							pop		bc
							pop		hl
							pop		ix
							ld		(ix + FRAME_Position + 0), l
							ld		(ix + FRAME_Position + 1), h
							ld		(ix + FRAME_Count), c
							ld		(ix + FRAME_Index), 0

							; Errors go to BASIC again.  Carry in F' = it failed, A' = the error number.
							ex		af, af'
							push	af
							ex		af, af'
							xor		a
							call	SetErrors
							pop		af
							ret		nc

							; Report it.  A batch of nothing makes this the end of the folder.
							ld		(ix + FRAME_Count), 0
							push	af
							call	PrintIndent
							ld		hl, TextError
							call	PrintText
							pop		af
							call	PrintNumber
							ld		hl, TextErrorEnd
							jp		PrintText

;--------------------------------------------------------------------------------------------
; POKE DVAR 48, A: not 0, a hook's error comes back to the program.  Only leave it set around
; your own calls.  The DOS page is paged into section A for a moment, as in DetectADOS, so
; nothing is pushed or called while it is.  Corrupts A, C, DE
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
; Print the record at IY, indented by its depth: the name, then <DIR> for a folder or
; <IMAGE> for a disk image
;--------------------------------------------------------------------------------------------
PrintEntry:
							call	PrintIndent
							ld		a, (iy + REC_Type)
							cp		TYPE_Folder
							ld		a, YELLOW
							jr		z, @Colour
							bit		FLAG_Image_Bit, (iy + REC_Flags)
							jr		nz, @Colour
							ld		a, WHITE
@Colour:
							push	af
							ld		a, PEN
							call	PrintChar
							pop		af
							call	PrintChar

							push	iy
							pop		hl
							ld		de, REC_Name
							add		hl, de
							ld		b, (iy + REC_NameLen)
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
							ld		a, (iy + REC_Type)
							cp		TYPE_Folder
							ld		hl, TextFolder
							call	z, PrintText
							ld		hl, TextImage
							bit		FLAG_Image_Bit, (iy + REC_Flags)
							call	nz, PrintText
							ld		hl, TextEndLine
							jp		PrintText

; Print the spaces for the depth
PrintIndent:
							ld		a, (Depth)
							and		a
							ret		z
							ld		b, a
@Level:
							ld		c, Indent
@Space:
							ld		a, " "
							call	PrintChar
							dec		c
							jr		nz, @Space
							djnz	@Level
							ret

; Print A in decimal
PrintNumber:
							ld		c, 0					; NZ once a digit has been printed
							ld		d, 100
							call	@Digit
							ld		d, 10
							call	@Digit
							add		a, "0"
							jr		PrintChar
@Digit:
							ld		b, "0" - 1
@Count:
							inc		b
							sub		d
							jr		nc, @Count
							add		a, d					; A = what is left
							ld		e, a
							ld		a, b
							cp		"0"
							jr		nz, @Print
							bit		0, c
							jr		z, @Done				; No leading zeros
@Print:
							ld		c, 1
							call	PrintChar
@Done:
							ld		a, e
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
; Printing (both keep BC, DE, IX and IY)
;--------------------------------------------------------------------------------------------
PrintChar:
							; No "scroll?" prompt: keep the ROM's count topped up as we go
							push	af
							ld		a, 255
							ld		(SVAR_SCRCT), a
							pop		af
							push	bc
							push	de
							push	hl
							push	ix
							push	iy
							rst		16
							pop		iy
							pop		ix
							pop		hl
							pop		de
							pop		bc
							ret

; Print the 0 terminated text at HL
PrintText:
							ld		a, (hl)
							inc		hl
							and		a
							ret		z
							call	PrintChar
							jr		PrintText

;--------------------------------------------------------------------------------------------
; Where to start: a drive and / or folder, ending with \.  "\" is the root of the current
; drive; "D:\" is the root of D:, "D:\GAMES\" everything in that folder.
;--------------------------------------------------------------------------------------------
StartPath:					dm		"\"
StartPathEnd:

Header:						ds		48						; For hook 190

TextFolder:					dm		" <DIR>"
							db		0
TextImage:					dm		" <IMAGE>"
							db		0
TextError:					db		PEN, RED
							dm		"(can't be read: error "
							db		0
TextErrorEnd:				dm		")"
TextEndLine:				db		PEN, WHITE, 13, 0
TextTooDeep:				db		PEN, RED
							dm		"(too deep to list)"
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

Depth:						ds		1						; The frame in use, 0 = the start
PathLen:					ds		1
Path:						ds		MaxPath
Frames:						ds		MaxDepth * FRAME_Size
							ASSERT	$ <= &c000				; All in ProgramPage, as the hooks are told
