;/------------------------------------------------------------------------------------------\
;|							UNZIP - list and extract ZIP files								|
;|------------------------------------------------------------------------------------------|
;|	UNZIP zip$						List what is in a ZIP file							|
;|	UNZIP zip$, folder$				Extract it all into a folder ("" = the current one)	|
;|	UNZIP zip$, folder$, start$		... only the names that start with start$, such as	|
;|									"docs/"												|
;|																							|
;| Stored and deflated entries.  Folders are made as they are needed, and files of the same	|
;| names are replaced.  Each file is unpacked into free memory, its CRC checked, and then	|
;| saved, so it can be as big as the biggest block of free pages.  On a SAM disk a file	|
;| name over 10 characters becomes its first 7, "~" and a number.  Files ending ".info"	|
;| are extracted last, so they aren't replaced by the ones ADOS makes on a FAT drive.		|
;|																							|
;| Memory while unpacking: the output pages are put in sections A and B (ROM and DOS out,	|
;| interrupts off), with the stack here in the command area.								|
;\------------------------------------------------------------------------------------------/

							include	"ADOXAPI.asm"

PORT_LMPR:					EQU		250
LMPR_RAM:					EQU		&20						; ROM 0 off: RAM in section A

NameMax:					EQU		255						; Longest name / path
InSize:						EQU		2048					; Read from the ZIP at a time (and the tail looked
															; through for the end record)
LitNodes:					EQU		320						; Tree nodes (4 bytes each)
DistNodes:					EQU		64
ShortKeep:					EQU		7						; SAM: characters kept of a long name

; Offsets in a central directory record
CD_Size:					EQU		46
CD_Flags:					EQU		8
CD_Method:					EQU		10
CD_CRC:						EQU		16
CD_CompSize:				EQU		20
CD_FullSize:				EQU		24
CD_NameLen:					EQU		28
CD_ExtraLen:				EQU		30
CD_CommentLen:				EQU		32
CD_Local:					EQU		42
LOCAL_Size:					EQU		30
END_Size:					EQU		22

							org		ADXCMD_Base
							dump	1, &0000

							dm		"ADOC"
							db		ADXAPI_VersionNumber
							ASSERT	$ == ADXCMD_Entry

;--------------------------------------------------------------------------------------------
; The arguments
;--------------------------------------------------------------------------------------------
							ld		(EntrySP), sp

							; This may run again without being loaded again: clear the variables
							ld		hl, VarStart
							ld		de, VarStart + 1
							ld		bc, VarEnd - VarStart - 1
							ld		(hl), 0
							ldir

							call	ADXAPI_ExpectString
							ld		de, ZipName
							call	KeepString
							ld		(ZipNameLen), a
							call	ADXAPI_GetChar
							cp		","
							jr		nz, ArgsDone
							ld		a, 1
							ld		(Extracting), a
							call	ADXAPI_NextChar
							call	ADXAPI_ExpectString
							ld		de, Dest
							call	KeepString
							ld		(DestLen), a
							call	ADXAPI_GetChar
							cp		","
							jr		nz, ArgsDone
							call	ADXAPI_NextChar
							call	ADXAPI_ExpectString
							ld		de, Only
							call	KeepString
							ld		(OnlyLen), a
ArgsDone:
							call	ADXAPI_CheckEnd

;--------------------------------------------------------------------------------------------
; Open the ZIP and find its end record: the last "PK",5,6 whose comment ends the file
;--------------------------------------------------------------------------------------------
							ld		hl, ZipName
							ld		a, (ZipNameLen)
							ld		b, a
							call	ADXAPI_OpenFile
							ld		(ZipLength), hl
							ld		(ZipLength + 2), de

							; BC = how much of the end to look through
							ld		a, d
							or		e
							jr		nz, TailBig
							ld		a, h
							cp		InSize / 256
							jr		nc, TailBig
							ld		b, h
							ld		c, l
							jr		TailHave
TailBig:
							ld		bc, InSize
TailHave:
							ld		(TailLen), bc
							ld		a, b
							and		a
							jr		nz, TailRead
							ld		a, c
							cp		END_Size
							jp		c, NotZip
TailRead:
							and		a
							sbc		hl, bc
							jr		nc, TailSeek
							dec		de
TailSeek:
							call	ADXAPI_Seek
							ld		de, InBuf
							ld		bc, (TailLen)
							call	ReadExact

							ld		hl, (TailLen)
							ld		de, END_Size
							and		a
							sbc		hl, de
							ld		b, h
							ld		c, l						; BC = where to try
							ld		de, InBuf
							add		hl, de						; HL = it
FindEnd:
							push	hl
							ld		de, SigEnd
							call	CheckSig
							pop		hl
							jr		nz, FindNext
							push	hl
							ld		de, 20
							add		hl, de
							ld		e, (hl)
							inc		hl
							ld		d, (hl)						; DE = the comment's length
							ld		hl, END_Size
							add		hl, de
							add		hl, bc						; Where the file would end
							ld		de, (TailLen)
							and		a
							sbc		hl, de
							pop		hl
							jr		z, FoundEnd
FindNext:
							ld		a, b
							or		c
							jp		z, NotZip
							dec		bc
							dec		hl
							jr		FindEnd
FoundEnd:
							push	hl
							pop		ix
							ld		l, (ix + 10)
							ld		h, (ix + 11)
							ld		(Entries), hl
							ld		a, h
							and		l
							inc		a
							jp		z, TooNew					; ZIP64
							ld		l, (ix + 16)
							ld		h, (ix + 17)
							ld		(CdStart), hl
							ld		l, (ix + 18)
							ld		h, (ix + 19)
							ld		(CdStart + 2), hl
							ld		a, h
							and		l
							inc		a
							jp		z, TooNew

							ld		a, (Extracting)
							and		a
							jr		nz, Extract

;--------------------------------------------------------------------------------------------
; List
;--------------------------------------------------------------------------------------------
							ld		hl, ListEntry
							call	ForEachEntry

							ld		hl, (Count)
							call	PrintHL
							ld		hl, TextEntries
							call	PrintText
							ld		hl, Total
							call	PrintLong
							ld		hl, TextBytes
							call	PrintText
							jp		ADXAPI_CloseFile

ListEntry:
							call	NameIsDir
							jr		nz, ListFile
							ld		hl, TextDir
							call	PrintText
							jr		ListName
ListFile:
							ld		hl, Header + CD_FullSize
							call	PrintLongRight
							ld		de, Total
							ld		hl, Header + CD_FullSize
							call	AddLong
							ld		a, " "
							call	PrintA
ListName:
							ld		hl, (Count)
							inc		hl
							ld		(Count), hl
							call	PrintName
							jp		PrintCR

;--------------------------------------------------------------------------------------------
; Extract
;--------------------------------------------------------------------------------------------
Extract:
							call	ADXAPI_FreeBlock
							ld		(FirstPage), a
							ld		a, b
							ld		(FreePages), a
							call	MakeCRCTable

							; Make the folder, and see what kind of drive it is on
							ld		hl, TextProbe
							ld		de, Name
							ld		bc, 2
							ldir
							ld		a, 1
							ld		(NameLen), a
							call	BuildPath
							jp		c, NameTooLong
							call	MakeDirs
							ld		hl, Path
							ld		a, (PathLen)
							ld		b, a
							call	ADXAPI_DriveType
							ld		(IsFAT), a

							; Everything but the .info files, then those
							xor		a
							ld		(Pass), a
							ld		hl, ExtractEntry
							call	ForEachEntry
							ld		a, 1
							ld		(Pass), a
							ld		hl, ExtractEntry
							call	ForEachEntry

							ld		hl, (Count)
							call	PrintHL
							ld		hl, TextExtracted
							call	PrintText
							ld		hl, (Skipped)
							ld		a, h
							or		l
							jr		z, ExtractDone
							call	PrintHL
							ld		hl, TextSkipped
							call	PrintText
ExtractDone:
							jp		ADXAPI_CloseFile

ExtractEntry:
							call	MatchOnly
							ret		nz
							call	NameIsInfo					; A = 1 if it is
							ld		hl, Pass
							cp		(hl)
							ret		nz

							call	PrintName
							ld		a, (NameLong)
							and		a
							ld		hl, TextTooLong
							jp		nz, Skip
							call	NameIsSafe
							ld		hl, TextUnsafe
							jp		nz, Skip

							call	NameIsDir
							jr		nz, ExtractFile
							call	BuildPath
							ld		hl, TextTooLong
							jp		c, Skip
							call	PrintCR
							jp		MakeDirs

ExtractFile:
							ld		a, (Header + CD_Flags)
							bit		0, a
							ld		hl, TextEncrypted
							jp		nz, Skip
							ld		hl, (Header + CD_Method)
							ld		a, h
							or		a
							jr		nz, BadMethod
							ld		a, l
							and		a
							jr		z, MethodOK
							cp		8
							jr		z, MethodOK
BadMethod:
							ld		hl, TextMethod
							jp		Skip
MethodOK:
							call	CheckFits
							ld		hl, TextTooBig
							jp		c, Skip

							xor		a
							ld		(Shortened), a
							ld		a, (IsFAT)
							and		a
							call	z, ShortenName
							ld		hl, TextTooLong
							jp		c, Skip
							call	BuildPath
							ld		hl, TextTooLong
							jp		c, Skip
							ld		a, (Shortened)
							and		a
							call	nz, PrintShort
							call	MakeDirs

							; The data is after the local header, its name and its extra field
							ld		hl, (Header + CD_Local)
							ld		(DataPos), hl
							ld		hl, (Header + CD_Local + 2)
							ld		(DataPos + 2), hl
							ld		hl, (DataPos)
							ld		de, (DataPos + 2)
							call	ADXAPI_Seek
							ld		de, InBuf
							ld		bc, LOCAL_Size
							call	ReadExact
							ld		hl, InBuf
							ld		de, SigLocal
							call	CheckSig
							jp		nz, Damaged
							ld		bc, LOCAL_Size
							call	AddDataPos
							ld		bc, (InBuf + 26)
							call	AddDataPos
							ld		bc, (InBuf + 28)
							call	AddDataPos
							ld		hl, (DataPos)
							ld		de, (DataPos + 2)
							call	ADXAPI_Seek

							ld		hl, Header + CD_CompSize
							ld		de, CompLeft
							ld		bc, 4
							ldir
							ld		hl, InBuf
							ld		(InPtr), hl
							ld		(InEnd), hl

							call	Unpack
							ld		hl, TextBadData
							jp		c, Skip
							call	CheckCRC
							ld		hl, TextBadCRC
							jp		c, Skip

							ld		a, (FirstPage)
							ld		(SaveBlock), a
							ld		hl, 0
							ld		(SaveBlock + 1), hl
							ld		hl, (Header + CD_FullSize)
							ld		(SaveBlock + 3), hl
							ld		a, (Header + CD_FullSize + 2)
							ld		(SaveBlock + 5), a
							ld		hl, Path
							ld		a, (PathLen)
							ld		b, a
							ld		ix, SaveBlock
							call	ADXAPI_SaveFile

							ld		hl, (Count)
							inc		hl
							ld		(Count), hl
							jp		PrintCR

; Say why the entry (its name just printed) isn't extracted
Skip:
							push	hl
							ld		hl, TextDash
							call	PrintText
							pop		hl
							call	PrintText
							ld		hl, (Skipped)
							inc		hl
							ld		(Skipped), hl
							jp		PrintCR

;--------------------------------------------------------------------------------------------
; Ways out
;--------------------------------------------------------------------------------------------
NotZip:						ld		hl, TextNotZip
							jr		Abandon
TooNew:						ld		hl, TextZip64
							jr		Abandon
NameTooLong:				ld		hl, TextTooLong
							jr		Abandon
Damaged:					ld		hl, TextDamaged
Abandon:
							ld		sp, (EntrySP)
							call	PrintText
							call	PrintCR
							jp		ADXAPI_CloseFile

;--------------------------------------------------------------------------------------------
; Call HL for each entry in the central directory, its record in Header and its name in Name
; (NameLen, 0 terminated, cleaned for printing; NameLong NZ if it didn't fit)
;--------------------------------------------------------------------------------------------
ForEachEntry:
							ld		(EntryRoutine), hl
							ld		hl, (CdStart)
							ld		(CdPos), hl
							ld		hl, (CdStart + 2)
							ld		(CdPos + 2), hl
							ld		hl, (Entries)
							ld		(EntriesLeft), hl
FEE_Next:
							ld		hl, (EntriesLeft)
							ld		a, h
							or		l
							ret		z
							dec		hl
							ld		(EntriesLeft), hl

							ld		hl, (CdPos)
							ld		de, (CdPos + 2)
							call	ADXAPI_Seek
							ld		de, Header
							ld		bc, CD_Size
							call	ReadExact
							ld		hl, Header
							ld		de, SigCentral
							call	CheckSig
							jp		nz, Damaged

							; The name (only the first NameMax characters of a longer one)
							xor		a
							ld		(NameLong), a
							ld		bc, (Header + CD_NameLen)
							ld		a, b
							and		a
							jr		z, FEE_Fits
							ld		a, 1
							ld		(NameLong), a
							ld		bc, NameMax
FEE_Fits:
							ld		a, c
							ld		(NameLen), a
							ld		hl, Name
							add		hl, bc
							ld		(hl), 0
							ld		de, Name
							call	ReadExact
							call	CleanName

							; Where the next record is
							ld		bc, CD_Size
							call	AddCdPos
							ld		bc, (Header + CD_NameLen)
							call	AddCdPos
							ld		bc, (Header + CD_ExtraLen)
							call	AddCdPos
							ld		bc, (Header + CD_CommentLen)
							call	AddCdPos

							ld		hl, FEE_Next
							push	hl
							ld		hl, (EntryRoutine)
							jp		(hl)

AddCdPos:					ld		hl, CdPos
							jr		AddBC
AddDataPos:					ld		hl, DataPos
; Add BC to the 4 byte number at HL
AddBC:
							ld		a, (hl)
							add		a, c
							ld		(hl), a
							inc		hl
							ld		a, (hl)
							adc		a, b
							ld		(hl), a
							inc		hl
							ret		nc
							inc		(hl)
							ret		nz
							inc		hl
							inc		(hl)
							ret

; Add the 4 byte number at HL to the one at DE
AddLong:
							ld		b, 4
							and		a
AL_Loop:
							ld		a, (de)
							adc		a, (hl)
							ld		(de), a
							inc		hl
							inc		de
							djnz	AL_Loop
							ret

; Read BC bytes of the ZIP to DE, all of them
ReadExact:
							ld		a, b
							or		c
							ret		z
							push	bc
							call	ADXAPI_ReadFile
							pop		hl
							and		a
							sbc		hl, bc
							ret		z
							jp		Damaged

; Z if the 4 bytes at HL are those at DE (BC kept)
CheckSig:
							push	bc
							ld		b, 4
CS_Loop:
							ld		a, (de)
							cp		(hl)
							jr		nz, CS_End
							inc		hl
							inc		de
							djnz	CS_Loop
CS_End:
							pop		bc
							ret

; Copy a string (HL, B characters) to DE.  A = its length
KeepString:
							ld		a, b
							and		a
							ret		z
							ld		c, b
							ld		b, 0
							ldir
							ret

;--------------------------------------------------------------------------------------------
; Names
;--------------------------------------------------------------------------------------------
; "\" becomes "/", and characters that can't be in a file name become "_"
CleanName:
							ld		a, (NameLen)
							and		a
							ret		z
							ld		b, a
							ld		hl, Name
CN_Loop:
							ld		a, (hl)
							cp		&5c							; Backslash
							jr		nz, CN_NotSlash
							ld		(hl), "/"
							jr		CN_Next
CN_NotSlash:
							cp		" "
							jr		c, CN_Bad
							cp		127
							jr		nc, CN_Bad
							push	hl
							push	bc
							ld		hl, BadChars
							ld		bc, BadCharsEnd - BadChars
							cpir
							pop		bc
							pop		hl
							jr		nz, CN_Next
CN_Bad:
							ld		(hl), "_"
CN_Next:
							inc		hl
							djnz	CN_Loop
							ret

; Z if the name ends in "/": a folder
NameIsDir:
							ld		a, (NameLen)
							and		a
							jr		z, NID_No
							ld		e, a
							ld		d, 0
							ld		hl, Name - 1
							add		hl, de
							ld		a, (hl)
							cp		"/"
							ret
NID_No:
							inc		a
							ret

; A = 1 if the name ends in ".info", else 0
NameIsInfo:
							ld		a, (NameLen)
							cp		5
							jr		c, NII_No
							sub		5
							ld		e, a
							ld		d, 0
							ld		hl, Name
							add		hl, de
							ld		de, TextInfo
							ld		b, 5
NII_Loop:
							ld		a, (hl)
							call	Lower
							ld		c, a
							ld		a, (de)
							cp		c
							jr		nz, NII_No
							inc		hl
							inc		de
							djnz	NII_Loop
							ld		a, 1
							ret
NII_No:
							xor		a
							ret

Lower:
							cp		"A"
							ret		c
							cp		"Z" + 1
							ret		nc
							add		a, 32
							ret

; Z if the name starts with Only (capitals don't matter)
MatchOnly:
							ld		a, (OnlyLen)
							and		a
							ret		z
							ld		b, a
							ld		hl, Only
							ld		de, Name
MO_Loop:
							ld		a, (hl)
							cp		&5c
							jr		nz, MO_Char
							ld		a, "/"
MO_Char:
							call	Lower
							ld		c, a
							ld		a, (de)
							call	Lower
							cp		c
							ret		nz
							inc		hl
							inc		de
							djnz	MO_Loop
							ret

; Z if the name stays inside the folder: no drive, no leading "/", and no part that is empty,
; ".", ".." or "^"
NameIsSafe:
							ld		a, (NameLen)
							and		a
							jr		z, NIS_Bad
							ld		b, a
							ld		hl, Name
							ld		c, 0						; Characters in this part
							ld		d, 0						; ... that aren't dots
NIS_Loop:
							ld		a, (hl)
							cp		":"
							jr		z, NIS_Bad
							cp		"/"
							jr		nz, NIS_Char
							call	NIS_Part
							jr		nz, NIS_Bad
							ld		c, 0
							ld		d, 0
							jr		NIS_Next
NIS_Char:
							inc		c
							cp		"."
							jr		z, NIS_Next
							cp		"^"							; (ADOS's other "..")
							jr		z, NIS_Next
							inc		d
NIS_Next:
							inc		hl
							djnz	NIS_Loop
							ld		a, c						; The last part may be empty (a folder)
							and		a
							ret		z
NIS_Part:
							ld		a, c
							and		a
							jr		z, NIS_Bad
							ld		a, d
							and		a
							jr		nz, NIS_Good
							ld		a, c						; Only dots: "." and ".." are not allowed
							cp		3
							jr		c, NIS_Bad
NIS_Good:
							xor		a
							ret
NIS_Bad:
							or		1
							ret

; A SAM disk: a file name (the last part) over 10 characters becomes its first ShortKeep, "~"
; and a number.  Carry if the numbers have run out.
ShortenName:
							ld		a, (NameLen)
							ld		b, a
							ld		c, 0						; C = the last part's length
							ld		e, a
							ld		d, 0
							ld		hl, Name
							add		hl, de
SN_Back:
							dec		hl
							ld		a, (hl)
							cp		"/"
							jr		z, SN_Start
							inc		c
							djnz	SN_Back
							dec		hl
SN_Start:
							inc		hl							; HL = the last part
							ld		a, c
							cp		11
							ccf
							ret		nc							; It fits
							ld		a, (ShortCount)
							cp		99
							scf
							ret		z
							inc		a
							ld		(ShortCount), a
							ld		de, ShortKeep
							add		hl, de
							ld		(hl), "~"
							inc		hl
							ld		b, "0" - 1
SN_Tens:
							inc		b
							sub		10
							jr		nc, SN_Tens
							add		a, "0" + 10
							ld		(hl), b
							inc		hl
							ld		(hl), a
							inc		hl
							ld		(hl), 0
							ld		de, Name
							and		a
							sbc		hl, de
							ld		a, l
							ld		(NameLen), a
							ld		a, 1
							ld		(Shortened), a
							and		a
							ret

PrintShort:
							ld		hl, TextAs
							call	PrintText
							ld		hl, Name
							ld		a, (NameLen)
							ld		e, a
							ld		d, 0
							add		hl, de
PS_Back:
							dec		hl
							ld		a, (hl)
							cp		"/"
							jr		z, PS_Found
							push	hl
							ld		de, Name
							and		a
							sbc		hl, de
							pop		hl
							jr		nz, PS_Back
							dec		hl
PS_Found:
							inc		hl
							jp		PrintText

; Path = the folder, "/" if it needs one, and the name.  Carry if it is too long.
BuildPath:
							ld		de, Path
							ld		a, (DestLen)
							and		a
							jr		z, BP_Name
							ld		c, a
							ld		b, 0
							ld		hl, Dest
							ldir
							dec		hl
							ld		a, (hl)
							cp		":"
							jr		z, BP_Name
							cp		"/"
							jr		z, BP_Name
							cp		&5c
							jr		z, BP_Name
							ld		a, "/"
							ld		(de), a
							inc		de
BP_Name:
							ld		hl, 65536 - Path
							add		hl, de						; HL = the length so far
							ld		a, (NameLen)
							ld		c, a
							ld		b, 0
							add		hl, bc
							ld		a, h
							and		a
							scf
							ret		nz
							ld		a, l
							ld		(PathLen), a
							ld		hl, Name
							ld		a, c
							and		a
							ret		z
							ldir
							ret

; Make each folder in Path: what is before each "/" or "\"
MakeDirs:
							ld		b, 0						; B = characters before this one
MD_Loop:
							ld		a, (PathLen)
							cp		b
							ret		z
							ld		e, b
							ld		d, 0
							ld		hl, Path
							add		hl, de
							ld		a, (hl)
							call	IsSeparator
							jr		nz, MD_Next
							ld		a, b
							and		a
							jr		z, MD_Next					; The root
							dec		hl
							ld		a, (hl)
							cp		":"
							jr		z, MD_Next					; A drive's root
							call	IsSeparator
							jr		z, MD_Next
							cp		"^"
							jr		z, MD_Next
							cp		"."							; "." or ".." (a name can't end in a dot)
							jr		z, MD_Next

							; The one made last, or above it?
							ld		a, (LastDirLen)
							cp		b
							jr		c, MD_Make
							jr		z, MD_Compare
							ld		hl, LastDir
							add		hl, de
							ld		a, (hl)
							call	IsSeparator
							jr		nz, MD_Make
MD_Compare:
							push	bc
							ld		hl, Path
							ld		de, LastDir
MD_Same:
							ld		a, (de)
							cp		(hl)
							jr		nz, MD_Differ
							inc		hl
							inc		de
							djnz	MD_Same
							pop		bc
							jr		MD_Next
MD_Differ:
							pop		bc
MD_Make:
							push	bc
							ld		a, b
							ld		(LastDirLen), a
							ld		c, b
							ld		b, 0
							ld		hl, Path
							ld		de, LastDir
							ldir
							pop		bc
							push	bc
							ld		hl, Path
							call	ADXAPI_MakeDir
							pop		bc
MD_Next:
							inc		b
							jr		MD_Loop

IsSeparator:
							cp		"/"
							ret		z
							cp		&5c
							ret

; Carry if the entry is bigger than the free pages
CheckFits:
							ld		a, (Header + CD_FullSize + 3)
							and		a
							scf
							ret		nz
							ld		a, (Header + CD_FullSize + 2)
							cp		8							; 512K
							ccf
							ret		c
							add		a, a
							add		a, a
							ld		c, a
							ld		hl, (Header + CD_FullSize)
							ld		a, h
							rlca
							rlca
							and		3
							or		c							; Whole pages
							ld		c, a
							ld		a, h
							and		&3f
							or		l
							jr		z, CF_Whole
							inc		c
CF_Whole:
							ld		a, (FreePages)
							cp		c
							ret

;--------------------------------------------------------------------------------------------
; Printing
;--------------------------------------------------------------------------------------------
PrintCR:
							ld		a, &0d
PrintA:
							push	hl
							push	de
							push	bc
							call	ADXAPI_PrintChar
							pop		bc
							pop		de
							pop		hl
							ret

; The text at HL, to its 0
PrintText:
							ld		a, (hl)
							and		a
							ret		z
							call	PrintA
							inc		hl
							jr		PrintText

PrintName:
							ld		hl, Name
							jr		PrintText

; HL as a number
PrintHL:
							ld		(Number), hl
							ld		hl, 0
							ld		(Number + 2), hl
							ld		hl, Number
; The 4 byte number at HL
PrintLong:
							call	ToDecimal
							jr		PrintText

; ... at the right of 8 columns
PrintLongRight:
							call	ToDecimal
							ld		a, e						; Digits
PLR_Pad:
							cp		8
							jr		nc, PrintText
							push	af
							ld		a, " "
							call	PrintA
							pop		af
							inc		a
							jr		PLR_Pad

; HL = the 4 byte number at HL in decimal, 0 terminated; E = how many digits
ToDecimal:
							ld		de, Work
							ld		bc, 4
							ldir
							ld		hl, DigitsEnd
							ld		(hl), 0
							ld		e, 0
TD_Digit:
							; Work / 10, the remainder in A
							push	hl
							ld		hl, Work + 3
							ld		c, 4
							xor		a
TD_Byte:
							ld		b, 8
TD_Bit:
							sla		(hl)
							rla
							cp		10
							jr		c, TD_Small
							sub		10
							inc		(hl)
TD_Small:
							djnz	TD_Bit
							dec		hl
							dec		c
							jr		nz, TD_Byte
							pop		hl
							add		a, "0"
							dec		hl
							ld		(hl), a
							inc		e
							push	hl
							ld		hl, Work
							ld		a, (hl)
							inc		hl
							or		(hl)
							inc		hl
							or		(hl)
							inc		hl
							or		(hl)
							pop		hl
							jr		nz, TD_Digit
							ret

;--------------------------------------------------------------------------------------------
; Unpacking.  Engine_Enter switches to the stack here, with the DOS's paging kept to go back
; to; the code between runs with interrupts off and the output in sections A and B.
;--------------------------------------------------------------------------------------------
; Run the routine at HL that way.  Its carry comes back.
Engine:
							ld		(DosSP), sp
							di
							in		a, (PORT_LMPR)
							ld		(DosLMPR), a
							ld		sp, StackTop
							call	JumpHL
EngineExit:
							ld		a, (DosLMPR)				; (Carry kept)
							out		(PORT_LMPR), a
							ld		sp, (DosSP)
							ei
							ret
JumpHL:						jp		(hl)

; Unpacking has failed
Fail:
							scf
							jr		EngineExit

; Unpack the entry to the free pages.  Carry if the data is bad.
Unpack:
							ld		hl, Header + CD_FullSize
							ld		de, OutSize
							ld		bc, 3
							ldir
							ld		hl, Header + CD_FullSize
							ld		de, OutLeft
							ld		bc, 3
							ldir
							ld		hl, UnpackBody
							jr		Engine

; The next byte goes at &4000, the start of section B: the page before is in section A
UnpackBody:
							ld		a, (FirstPage)
							dec		a
							and		&1f
							or		LMPR_RAM
							ld		(Window), a
							out		(PORT_LMPR), a
							ld		hl, &4000
							ld		(OutPtr), hl
							xor		a
							ld		(BitBuf), a
							ld		a, (Header + CD_Method)
							and		a
							jr		nz, Inflate

							; Stored
UB_Stored:
							ld		hl, (OutLeft)
							ld		a, (OutLeft + 2)
							or		h
							or		l
							ret		z							; (carry clear)
							call	GetByte
							call	PutByte
							jr		UB_Stored

;--------------------------------------------------------------------------------------------
; Deflate (RFC 1951)
;--------------------------------------------------------------------------------------------
Inflate:
							ld		b, 1
							call	ReadBits
							ld		a, e
							ld		(LastBlock), a
							ld		b, 2
							call	ReadBits
							ld		a, e
							and		a
							jr		z, StoredBlock
							dec		a
							jr		z, FixedBlock
							dec		a
							jp		nz, Fail
							call	DynamicTrees
							jr		Codes
FixedBlock:
							call	FixedTrees
							jr		Codes
StoredBlock:
							xor		a							; From the next whole byte
							ld		(BitBuf), a
							call	GetByte
							ld		e, a
							call	GetByte
							ld		d, a
							call	GetByte						; The length again, inverted
							xor		&ff
							cp		e
							jp		nz, Fail
							call	GetByte
							xor		&ff
							cp		d
							jp		nz, Fail
SB_Loop:
							ld		a, d
							or		e
							jr		z, BlockDone
							call	GetByte
							push	de
							call	PutByte
							pop		de
							dec		de
							jr		SB_Loop

; Literals and matches up to the end of block code
Codes:
							ld		hl, LitTree
							call	Decode
							ld		a, d
							and		a
							jr		nz, NotLiteral
							ld		a, e
							call	PutByte
							jr		Codes
NotLiteral:
							ld		hl, -257
							add		hl, de
							jr		c, Match
							ld		a, e
							and		a
							jp		nz, Fail
BlockDone:
							ld		a, (LastBlock)
							and		a
							jr		z, Inflate
							ld		hl, (OutLeft)				; All of it there?
							ld		a, (OutLeft + 2)
							or		h
							or		l
							ret		z							; (carry clear)
							jp		Fail

Match:
							; L = the length code - 257
							ld		a, h
							and		a
							jp		nz, Fail
							ld		a, l
							cp		29
							jp		nc, Fail
							ld		e, l
							ld		d, 0
							ld		hl, LenExtra
							add		hl, de
							ld		b, (hl)
							ld		hl, LenBase
							add		hl, de
							add		hl, de
							ld		a, (hl)
							inc		hl
							ld		h, (hl)
							ld		l, a
							push	hl
							call	ReadBits
							pop		hl
							add		hl, de
							push	hl							; The length

							ld		hl, DistTree
							call	Decode
							ld		a, d
							and		a
							jp		nz, Fail
							ld		a, e
							cp		30
							jp		nc, Fail
							; Extra bits: code / 2 - 1, none below 4
							ld		b, 0
							cp		4
							jr		c, M_Extra
							srl		a
							dec		a
							ld		b, a
M_Extra:
							ld		hl, DistBase
							add		hl, de
							add		hl, de
							ld		a, (hl)
							inc		hl
							ld		h, (hl)
							ld		l, a
							push	hl
							call	ReadBits
							pop		hl
							add		hl, de
							ex		de, hl						; DE = the distance
							pop		bc							; BC = the length
							call	CopyMatch
							jp		Codes

; Output the byte in A
PutByte:
							ld		hl, (OutLeft)
							ld		b, a
							ld		a, h
							or		l
							jr		nz, PB_Count
							ld		a, (OutLeft + 2)
							and		a
							jp		z, Fail						; More than the ZIP says
							dec		a
							ld		(OutLeft + 2), a
PB_Count:
							dec		hl
							ld		(OutLeft), hl
							ld		hl, (OutPtr)
							ld		(hl), b
							inc		hl
							bit		7, h
							jr		z, PB_Store
							call	NextWindow
							ld		h, &40
PB_Store:
							ld		(OutPtr), hl
							ret

; The output has reached &8000: move on a page (it goes on at &4000)
NextWindow:
							ld		a, (Window)
							inc		a
							ld		(Window), a
							out		(PORT_LMPR), a
							ret

; Copy BC bytes from DE bytes back
CopyMatch:
							; A:HL = how much is out
							ld		(Length), bc
							ld		hl, (OutSize)
							ld		bc, (OutLeft)
							and		a
							sbc		hl, bc
							ld		a, (OutLeft + 2)
							ld		c, a
							ld		a, (OutSize + 2)
							sbc		a, c
							; ... less the distance: where it is copied from
							and		a
							jr		nz, CM_Back
							sbc		hl, de						; (carry clear from the AND)
							jp		c, Fail						; Back past the start
							jr		CM_Have
CM_Back:
							and		a
							sbc		hl, de
							sbc		a, 0
CM_Have:
							ld		(FarFrom), hl
							ld		(FarFrom + 2), a

							; Count it
							ld		bc, (Length)
							ld		hl, (OutLeft)
							and		a
							sbc		hl, bc
							ld		(OutLeft), hl
							jr		nc, CM_Counted
							ld		a, (OutLeft + 2)
							sub		1
							jp		c, Fail
							ld		(OutLeft + 2), a
CM_Counted:
							; Up to 16K back is always in sections A and B
							ld		hl, &4000
							and		a
							sbc		hl, de
							jr		c, CM_Far
							ld		hl, (OutPtr)
							and		a
							sbc		hl, de
							ld		de, (OutPtr)
CM_Near:
							ldi
							bit		7, d
							jr		z, CM_NearNext
							call	NextWindow
							ld		d, &40
							ld		a, h						; The source moves with the window
							sub		&40
							ld		h, a
CM_NearNext:
							ld		a, b
							or		c
							jr		nz, CM_Near
							ld		(OutPtr), de
							ret

							; Further: page its source in, and bring it here first (it can't overlap)
CM_Far:
							ld		hl, (FarFrom)
							ld		a, (FarFrom + 2)
							add		a, a
							add		a, a
							ld		e, a
							ld		a, h
							rlca
							rlca
							and		3
							or		e
							ld		e, a
							ld		a, (FirstPage)
							add		a, e
							or		LMPR_RAM
							out		(PORT_LMPR), a
							ld		a, h
							and		&3f
							ld		h, a
							ld		de, Bounce
							push	bc
							ldir
							pop		bc
							ld		a, (Window)
							out		(PORT_LMPR), a
							ld		hl, Bounce
							ld		de, (OutPtr)
CM_FarCopy:
							ldi
							bit		7, d
							jr		z, CM_FarNext
							call	NextWindow
							ld		d, &40
CM_FarNext:
							ld		a, b
							or		c
							jr		nz, CM_FarCopy
							ld		(OutPtr), de
							ret

; The next byte of the packed data (BC, DE, HL kept)
GetByte:
							push	hl
							ld		hl, (InPtr)
							ld		a, (InEnd)
							cp		l
							jr		nz, GB_Have
							ld		a, (InEnd + 1)
							cp		h
							jr		nz, GB_Have
							call	Refill
							ld		hl, (InPtr)
GB_Have:
							ld		a, (hl)
							inc		hl
							ld		(InPtr), hl
							pop		hl
							ret

; Read more of it: out to the DOS's paging and stack for the call
Refill:
							push	bc
							push	de
							ld		(EngineSP), sp
							ld		a, (DosLMPR)
							out		(PORT_LMPR), a
							ld		sp, (DosSP)
							ei
							call	ReadMore
							di
							ld		sp, (EngineSP)
							push	af
							ld		a, (Window)
							out		(PORT_LMPR), a
							pop		af
							jp		c, Fail
							pop		de
							pop		bc
							ret

; Carry if there is no more
ReadMore:
							ld		bc, InSize
							ld		hl, (CompLeft + 2)
							ld		a, h
							or		l
							jr		nz, RM_Read
							ld		hl, (CompLeft)
							ld		a, h
							or		l
							scf
							ret		z
							ld		a, h
							cp		InSize / 256
							jr		nc, RM_Read
							ld		b, h
							ld		c, l
RM_Read:
							ld		de, InBuf
							call	ADXAPI_ReadFile
							ld		a, b
							or		c
							scf
							ret		z
							ld		hl, InBuf
							ld		(InPtr), hl
							add		hl, bc
							ld		(InEnd), hl
							ld		hl, (CompLeft)
							and		a
							sbc		hl, bc
							ld		(CompLeft), hl
							ld		hl, (CompLeft + 2)
							ld		bc, 0
							sbc		hl, bc
							ld		(CompLeft + 2), hl
							and		a
							ret

; DE = the next B bits (0 to 16), the first the lowest
ReadBits:
							ld		de, 0
							ld		a, b
							and		a
							ret		z
							ld		hl, 1
							ld		a, (BitBuf)
							ld		c, a
RB_Loop:
							srl		c
							call	z, MoreBits
							jr		nc, RB_Zero
							ld		a, e
							or		l
							ld		e, a
							ld		a, d
							or		h
							ld		d, a
RB_Zero:
							add		hl, hl
							djnz	RB_Loop
							ld		a, c
							ld		(BitBuf), a
							ret

; C holds the bits still to use under a 1 that marks their end: when that is all that was
; left, the next byte.  Out: carry = its first bit
MoreBits:
							call	GetByte
							scf
							rra
							ld		c, a
							ret

; DE = the next symbol of the code whose tree is at HL.  A node is two words (for a 0 bit and
; a 1 bit): another node's address (&8000 up), a symbol, or &7FFF for neither.
Decode:
							ld		a, (BitBuf)
							ld		c, a
DC_Loop:
							srl		c
							call	z, MoreBits
							jr		nc, DC_Zero
							inc		hl
							inc		hl
DC_Zero:
							ld		e, (hl)
							inc		hl
							ld		d, (hl)
							ex		de, hl
							bit		7, h
							jr		nz, DC_Loop
							ld		a, h
							cp		&7f
							jp		z, Fail
							ld		a, c
							ld		(BitBuf), a
							ex		de, hl
							ret

;--------------------------------------------------------------------------------------------
; Build the tree for the code with the lengths at HL, BC symbols, in the nodes from DE up to
; (BuildLimit)
;--------------------------------------------------------------------------------------------
BuildTree:
							ld		(BuildLens), hl
							ld		(BuildCount), bc
							ld		(BuildRoot), de
							call	NewNodeAt
							ld		(BuildNext), de

							; How many of each length
							ld		hl, LenCount
							ld		b, 32
BT_Clear:
							ld		(hl), 0
							inc		hl
							djnz	BT_Clear
							ld		hl, (BuildLens)
							ld		bc, (BuildCount)
BT_Count:
							ld		a, (hl)
							inc		hl
							add		a, a
							ld		e, a
							ld		d, 0
							push	hl
							ld		hl, LenCount
							add		hl, de
							inc		(hl)
							jr		nz, BT_Counted
							inc		hl
							inc		(hl)
BT_Counted:
							pop		hl
							dec		bc
							ld		a, b
							or		c
							jr		nz, BT_Count

							; The first code of each length.  Too many for the lengths is bad data.
							ld		hl, 0
							ld		(LenCount), hl				; (Length 0 = not used)
							ld		(NextCode), hl				; DE' not needed: HL = the code
							ld		(CodesLeft), hl
							ld		hl, 1
							ld		(CodesLeft), hl
							ld		ix, LenCount
							ld		iy, NextCode
							ld		de, 0						; DE = the code
							ld		b, 15
BT_Next:
							ld		hl, (CodesLeft)
							add		hl, hl
							push	bc
							ld		c, (ix + 2)
							ld		b, (ix + 3)
							and		a
							sbc		hl, bc
							pop		bc
							jp		c, Fail
							ld		(CodesLeft), hl
							ld		l, (ix + 0)
							ld		h, (ix + 1)
							add		hl, de
							add		hl, hl
							ex		de, hl
							ld		(iy + 2), e
							ld		(iy + 3), d
							inc		ix
							inc		ix
							inc		iy
							inc		iy
							djnz	BT_Next

							; Each symbol's code into the tree
							ld		hl, 0
							ld		(BuildSymbol), hl
BT_Symbol:
							ld		hl, (BuildLens)
							ld		a, (hl)
							inc		hl
							ld		(BuildLens), hl
							and		a
							jr		z, BT_SymbolDone
							ld		b, a						; B = its length
							add		a, a
							ld		e, a
							ld		d, 0
							ld		hl, NextCode
							add		hl, de
							ld		e, (hl)
							inc		hl
							ld		d, (hl)						; DE = its code
							inc		de
							ld		(hl), d
							dec		hl
							ld		(hl), e
							dec		de
							ex		de, hl
							ld		a, 16						; Its first bit to the top
							sub		b
							jr		z, BT_Aligned
BT_Align:
							add		hl, hl
							dec		a
							jr		nz, BT_Align
BT_Aligned:
							ex		de, hl
							ld		hl, (BuildRoot)
BT_Bit:
							sla		e
							rl		d
							jr		nc, BT_Side
							inc		hl
							inc		hl
BT_Side:
							dec		b
							jr		z, BT_Leaf
							inc		hl
							bit		7, (hl)
							jr		z, BT_Grow
							ld		a, (hl)
							dec		hl
							ld		l, (hl)
							ld		h, a
							jr		BT_Bit
BT_Grow:
							dec		hl
							push	de
							ld		de, (BuildNext)
							ld		(hl), e
							inc		hl
							ld		(hl), d
							push	de
							call	NewNodeAt
							ld		(BuildNext), de
							pop		hl
							pop		de
							jr		BT_Bit
BT_Leaf:
							ld		de, (BuildSymbol)
							ld		(hl), e
							inc		hl
							ld		(hl), d
BT_SymbolDone:
							ld		hl, (BuildSymbol)
							inc		hl
							ld		(BuildSymbol), hl
							ld		de, (BuildCount)
							and		a
							sbc		hl, de
							jr		nz, BT_Symbol
							ret

; An empty node at DE, DE = the one after it
NewNodeAt:
							ld		hl, (BuildLimit)
							and		a
							sbc		hl, de
							jp		z, Fail
							ex		de, hl
							ld		(hl), &ff
							inc		hl
							ld		(hl), &7f
							inc		hl
							ld		(hl), &ff
							inc		hl
							ld		(hl), &7f
							inc		hl
							ex		de, hl
							ret

; The two trees from the lengths in Lens: BC literal / length codes, then DE distance codes
BothTrees:
							push	de
							ld		hl, LitTree + LitNodes * 4
							ld		(BuildLimit), hl
							ld		hl, Lens
							push	bc
							ld		de, LitTree
							call	BuildTree
							pop		bc
							ld		hl, DistTree + DistNodes * 4
							ld		(BuildLimit), hl
							ld		hl, Lens
							add		hl, bc
							pop		bc
							ld		de, DistTree
							jp		BuildTree

FixedTrees:
							ld		hl, Lens
							ld		bc, 144 * 256 + 8
							call	FillLens
							ld		bc, 112 * 256 + 9
							call	FillLens
							ld		bc, 24 * 256 + 7
							call	FillLens
							ld		bc, 8 * 256 + 8
							call	FillLens
							ld		bc, 32 * 256 + 5
							call	FillLens
							ld		bc, 288
							ld		de, 32
							jr		BothTrees

; B lengths of C from HL
FillLens:
							ld		(hl), c
							inc		hl
							djnz	FillLens
							ret

DynamicTrees:
							ld		b, 5
							call	ReadBits
							ld		hl, 257
							add		hl, de
							ld		(LitCount), hl
							ld		b, 5
							call	ReadBits
							inc		de
							ld		(DistCount), de
							ld		b, 4
							call	ReadBits
							ld		a, e
							add		a, 4
							ld		(CLCount), a

							; The code the lengths are written in
							ld		hl, Lens
							ld		bc, 19 * 256
							call	FillLens
							ld		hl, CLOrder
DT_CL:
							push	hl
							ld		b, 3
							call	ReadBits
							ld		a, e
							pop		hl
							ld		c, (hl)
							inc		hl
							push	hl
							ld		b, 0
							ld		hl, Lens
							add		hl, bc
							ld		(hl), a
							pop		hl
							ld		a, (CLCount)
							dec		a
							ld		(CLCount), a
							jr		nz, DT_CL
							ld		hl, DistTree + DistNodes * 4
							ld		(BuildLimit), hl
							ld		hl, Lens
							ld		bc, 19
							ld		de, DistTree
							call	BuildTree

							; The lengths of both codes, as one run
							ld		hl, (LitCount)
							ld		de, (DistCount)
							add		hl, de
							ld		(LensLeft), hl
							ld		hl, Lens
							ld		(LensPtr), hl
DT_Length:
							ld		hl, (LensLeft)
							ld		a, h
							or		l
							jr		z, DT_Done
							ld		hl, DistTree
							call	Decode
							ld		a, e
							cp		16
							jr		nc, DT_Repeat
							ld		bc, 256						; B = 1 of it
							ld		b, 1
							ld		c, a
							jr		DT_Put
DT_Repeat:
							jr		nz, DT_Zeros
							ld		b, 2						; 16: the one before, 3 to 6 times
							call	ReadBits
							ld		a, e
							add		a, 3
							ld		hl, (LensPtr)
							ld		de, Lens
							and		a
							sbc		hl, de
							jp		z, Fail
							ld		hl, (LensPtr)
							dec		hl
							ld		c, (hl)
							ld		b, a
							jr		DT_Put
DT_Zeros:
							cp		17
							jr		nz, DT_Many
							ld		b, 3						; 17: 3 to 10 zeros
							call	ReadBits
							ld		a, e
							add		a, 3
							jr		DT_Zero
DT_Many:
							cp		18
							jp		nz, Fail
							ld		b, 7						; 18: 11 to 138 zeros
							call	ReadBits
							ld		a, e
							add		a, 11
DT_Zero:
							ld		b, a
							ld		c, 0
DT_Put:
							ld		hl, (LensLeft)
							ld		a, h
							or		l
							jp		z, Fail
							dec		hl
							ld		(LensLeft), hl
							ld		hl, (LensPtr)
							ld		(hl), c
							inc		hl
							ld		(LensPtr), hl
							djnz	DT_Put
							jr		DT_Length
DT_Done:
							ld		bc, (LitCount)
							ld		de, (DistCount)
							jp		BothTrees

;--------------------------------------------------------------------------------------------
; CRC-32: a table of 256 values, a page for each of their bytes
;--------------------------------------------------------------------------------------------
MakeCRCTable:
							ld		c, 0
MCT_Entry:
							ld		l, c						; D:E:H:L = the value
							ld		h, 0
							ld		de, 0
							ld		b, 8
MCT_Bit:
							srl		d
							rr		e
							rr		h
							rr		l
							jr		nc, MCT_Zero
							ld		a, d
							xor		&ed
							ld		d, a
							ld		a, e
							xor		&b8
							ld		e, a
							ld		a, h
							xor		&83
							ld		h, a
							ld		a, l
							xor		&20
							ld		l, a
MCT_Zero:
							djnz	MCT_Bit
							ld		a, h
							ld		b, CRCTable / 256
							push	bc
							ld		h, b
							ld		b, a
							ld		a, l
							ld		l, c
							ld		(hl), a
							inc		h
							ld		(hl), b
							inc		h
							ld		(hl), e
							inc		h
							ld		(hl), d
							pop		bc
							inc		c
							jr		nz, MCT_Entry
							ret

; Carry unless the CRC of the unpacked data is the ZIP's
CheckCRC:
							ld		hl, CRCBody
							jp		Engine

CRCBody:
							exx
							push	bc
							push	de
							push	hl
							exx
							ld		hl, (OutSize)
							ld		(CRCLeft), hl
							ld		a, (OutSize + 2)
							ld		(CRCLeft + 2), a
							ld		a, (FirstPage)
							or		LMPR_RAM
							ld		(Window), a
							ld		bc, &ffff					; The CRC: C (low), B, E, D
							ld		de, &ffff
CRC_Page:
							; BC' = the bytes in this page
							exx
							ld		bc, &4000
							ld		a, (CRCLeft + 2)
							and		a
							jr		nz, CRC_Take
							ld		hl, (CRCLeft)
							ld		a, h
							cp		&40
							jr		nc, CRC_Take
							or		l
							jr		z, CRC_Done
							ld		b, h
							ld		c, l
CRC_Take:
							ld		hl, (CRCLeft)
							and		a
							sbc		hl, bc
							ld		(CRCLeft), hl
							ld		a, (CRCLeft + 2)
							sbc		a, 0
							ld		(CRCLeft + 2), a
							ld		a, (Window)
							out		(PORT_LMPR), a
							inc		a
							ld		(Window), a
							ld		hl, 0
							exx
CRC_Byte:
							exx
							ld		a, (hl)
							exx
							xor		c
							ld		l, a
							ld		h, CRCTable / 256
							ld		a, (hl)
							xor		b
							ld		c, a
							inc		h
							ld		a, (hl)
							xor		e
							ld		b, a
							inc		h
							ld		a, (hl)
							xor		d
							ld		e, a
							inc		h
							ld		d, (hl)
							exx
							cpi									; On HL', BC' - 1
							exx
							jp		pe, CRC_Byte
							jr		CRC_Page
CRC_Done:
							exx
							; Inverted, it should be the ZIP's
							ld		hl, Header + CD_CRC
							ld		a, c
							cpl
							cp		(hl)
							jr		nz, CRC_Wrong
							inc		hl
							ld		a, b
							cpl
							cp		(hl)
							jr		nz, CRC_Wrong
							inc		hl
							ld		a, e
							cpl
							cp		(hl)
							jr		nz, CRC_Wrong
							inc		hl
							ld		a, d
							cpl
							cp		(hl)
							jr		nz, CRC_Wrong
							and		a
							jr		CRC_Out
CRC_Wrong:
							scf
CRC_Out:
							exx
							pop		hl
							pop		de
							pop		bc
							exx
							ret

;--------------------------------------------------------------------------------------------
; Tables and text
;--------------------------------------------------------------------------------------------
LenBase:					dw		3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31
							dw		35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258
LenExtra:					db		0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2
							db		3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0
DistBase:					dw		1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193
							dw		257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145
							dw		8193, 12289, 16385, 24577
CLOrder:					db		16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15

SigEnd:						db		"P", "K", 5, 6
SigCentral:					db		"P", "K", 1, 2
SigLocal:					db		"P", "K", 3, 4
BadChars:					db		&22, "*", "<", ">", "?", "|"
BadCharsEnd:

TextProbe:					db		"x", 0
TextInfo:					dm		".info"
TextDir:					dm		"     DIR "
							db		0
TextEntries:				dm		" entries, "
							db		0
TextBytes:					dm		" bytes"
							db		&0d, 0
TextExtracted:				dm		" files extracted"
							db		&0d, 0
TextSkipped:				dm		" skipped"
							db		&0d, 0
TextDash:					dm		" - "
							db		0
TextAs:						dm		" as "
							db		0
TextTooLong:				dm		"name too long"
							db		0
TextUnsafe:					dm		"unsafe name"
							db		0
TextEncrypted:				dm		"encrypted"
							db		0
TextMethod:					dm		"unknown packing"
							db		0
TextTooBig:					dm		"too big for memory"
							db		0
TextBadData:				dm		"bad data"
							db		0
TextBadCRC:					dm		"CRC error"
							db		0
TextNotZip:					dm		"Not a ZIP file"
							db		0
TextZip64:					dm		"ZIP64 files aren't supported"
							db		0
TextDamaged:				dm		"The ZIP file is damaged"
							db		0

;--------------------------------------------------------------------------------------------
; Variables (cleared as the command starts)
;--------------------------------------------------------------------------------------------
VarStart:
ZipNameLen:					db		0
DestLen:					db		0
OnlyLen:					db		0
Extracting:					db		0
ZipLength:					ds		4
TailLen:					dw		0
Entries:					dw		0
EntriesLeft:				dw		0
EntryRoutine:				dw		0
CdStart:					ds		4
CdPos:						ds		4
DataPos:					ds		4
CompLeft:					ds		4
Total:						ds		4
Count:						dw		0
Skipped:					dw		0
Number:						ds		4
Work:						ds		4
Digits:						ds		10
DigitsEnd:					db		0
NameLen:					db		0
NameLong:					db		0
PathLen:					db		0
LastDirLen:					db		0
Pass:						db		0
IsFAT:						db		0
Shortened:					db		0
ShortCount:					db		0
FirstPage:					db		0
FreePages:					db		0
SaveBlock:					ds		6
DosSP:						dw		0
DosLMPR:					db		0
EngineSP:					dw		0
Window:						db		0
OutPtr:						dw		0
OutSize:					ds		3
OutLeft:					ds		3
FarFrom:					ds		3
Length:						dw		0
CRCLeft:					ds		3
InPtr:						dw		0
InEnd:						dw		0
BitBuf:						db		0
LastBlock:					db		0
BuildLens:					dw		0
BuildCount:					dw		0
BuildRoot:					dw		0
BuildNext:					dw		0
BuildLimit:					dw		0
BuildSymbol:				dw		0
CodesLeft:					dw		0
LenCount:					ds		32
NextCode:					ds		32
LitCount:					dw		0
DistCount:					dw		0
CLCount:					db		0
LensLeft:					dw		0
LensPtr:					dw		0
VarEnd:

EntrySP:					dw		0						; (Set before the variables are cleared)

;--------------------------------------------------------------------------------------------
; Buffers, after the file (not part of it)
;--------------------------------------------------------------------------------------------
CodeEnd:
ZipName:					EQU		CodeEnd
Dest:						EQU		ZipName + NameMax + 1
Only:						EQU		Dest + NameMax + 1
Name:						EQU		Only + NameMax + 1
Path:						EQU		Name + NameMax + 1
LastDir:					EQU		Path + NameMax + 1
Header:						EQU		LastDir + NameMax + 1
Lens:						EQU		Header + CD_Size
Bounce:						EQU		Lens + 320
LitTree:					EQU		Bounce + 258
DistTree:					EQU		LitTree + LitNodes * 4
InBuf:						EQU		DistTree + DistNodes * 4
CRCTable:					EQU		(InBuf + InSize + 255) / 256 * 256
StackTop:					EQU		CRCTable + 1024 + 256

							PRINT	"UNZIP: code ", CodeEnd - ADXCMD_Base, ", ends at ", StackTop
							ASSERT	StackTop <= ADXCMD_End
