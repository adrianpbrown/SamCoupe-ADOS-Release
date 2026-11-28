;/------------------------------------------------------------------------------------------\
;|								ADOX COMMAND API											|
;|------------------------------------------------------------------------------------------|
;| Include this in an ADOX command (Docs/Writing Commands.md).  A command is a CODE file	|
;| in the C folder, named as the command, which ADOX loads at &9000 and calls.  Its calls	|
;| go through this jump table at a fixed address, so a command doesn't depend on the build	|
;| of ADOS or ADOX it runs with.  Entries are only ever added at the end.					|
;\------------------------------------------------------------------------------------------/

; The command area: a command is loaded at its start, and may use all of it
ADXCMD_Base:				EQU		&9000
ADXCMD_End:					EQU		&c000

; The header at ADXCMD_Base: dm "ADOC", db the API version it needs, then the code, which
; ADOX calls with:
;	HL : The command line as typed, from the command's name to the end of the statement,
;		 0 terminated
;	BC : Its length
;	BASIC's character pointer is after the name (ADXAPI_GetChar)
; Read every argument, call ADXAPI_CheckEnd, then RET.
ADXCMD_Entry:				EQU		ADXCMD_Base + 5

ADXAPI_VersionNumber:		EQU		1						; The API version this file describes

;--------------------------------------------------------------------------------------------
; The jump table.  Registers not listed as outputs may be changed.
;--------------------------------------------------------------------------------------------
ADXAPI_Table:				EQU		&8020

; Versions.  OUTPUT: A = API version, BC = ADOX version (major * 256 + minor)
ADXAPI_Version:				EQU		ADXAPI_Table + 0 * 3
; The current character of the BASIC line (spaces skipped).  OUTPUT: A
ADXAPI_GetChar:				EQU		ADXAPI_Table + 1 * 3
; Move on one character, then as GetChar.  OUTPUT: A
ADXAPI_NextChar:			EQU		ADXAPI_Table + 2 * 3
; "Statement end" error unless at the end of the statement
ADXAPI_CheckEnd:			EQU		ADXAPI_Table + 3 * 3
; Evaluate a numeric expression, 0-65535.  OUTPUT: BC
ADXAPI_ExpectNumber:		EQU		ADXAPI_Table + 4 * 3
; Evaluate a string expression.  OUTPUT: HL = the string, B = its length (up to 255).  It is
; in the DOS's buffer: use or copy it before another call that reads a string or takes a
; name (it can be that call's name)
ADXAPI_ExpectString:		EQU		ADXAPI_Table + 5 * 3
; Print a character to the current stream (the screen when a command starts).  INPUT: A
ADXAPI_PrintChar:			EQU		ADXAPI_Table + 6 * 3
; Print BC characters at HL
ADXAPI_PrintString:			EQU		ADXAPI_Table + 7 * 3
; Select the stream to print to.  INPUT: A
ADXAPI_SetStream:			EQU		ADXAPI_Table + 8 * 3
; Abandon the command with a BASIC / DOS error.  INPUT: A = the error (ADXERR_xx)
ADXAPI_Error:				EQU		ADXAPI_Table + 9 * 3
; Load a file into the command area.  INPUT: HL = its name ("X:path/name", the drive and path
; can be left out), B = the name's length, DE = where, IX = the most bytes there is room
; for.  OUTPUT: BC = bytes loaded.  Errors: Not found, No memory (longer than IX), Integer
; out of range (DE to DE + IX isn't in the command area)
ADXAPI_LoadFile:			EQU		ADXAPI_Table + 10 * 3


; One file can be open at a time, to be read a piece at a time (this is the DOS's stream:
; opening a file closes one a program had open).  INPUT: HL = its name, B = the name's length.
; OUTPUT: DE:HL = its length
ADXAPI_OpenFile:			EQU		ADXAPI_Table + 11 * 3
; Read from the open file.  INPUT: DE = where (in the command area), BC = how many bytes.
; OUTPUT: BC = bytes read (fewer at the end of the file)
ADXAPI_ReadFile:			EQU		ADXAPI_Table + 12 * 3
; Move to a position in the open file.  INPUT: DE:HL = the position
ADXAPI_Seek:				EQU		ADXAPI_Table + 13 * 3
; Close the open file
ADXAPI_CloseFile:			EQU		ADXAPI_Table + 14 * 3
; Save a CODE file (load address 32768), replacing one of that name.  INPUT: HL = the name,
; B = its length, IX = a block in the command area: db first page, dw offset in it (0 to
; &3FFF), 3 bytes = the length.  The data carries on into the following pages.
ADXAPI_SaveFile:			EQU		ADXAPI_Table + 15 * 3
; Make a directory, unless it is there already (a disk image on a FAT drive counts as one).
; INPUT: HL = the name, B = its length.  The directories above it must exist.
ADXAPI_MakeDir:				EQU		ADXAPI_Table + 16 * 3
; The biggest block of free 16K pages, the command's to use until it returns (nothing marks
; them used).  OUTPUT: A = its first page, B = how many.  Error: No memory (under 2 pages)
ADXAPI_FreeBlock:			EQU		ADXAPI_Table + 17 * 3
; The kind of drive a name is on.  INPUT: HL = the name, B = its length (its directories must
; exist).  OUTPUT: A = 0 a SAM disk (names of 10 characters), 1 a FAT drive
ADXAPI_DriveType:			EQU		ADXAPI_Table + 18 * 3

; List a folder: a record (ADXREC_xx) for each entry DIR would show.  INPUT: HL = the folder
; or pattern, B = its length (0 = the current folder; end a folder's name with "\"), DE = a
; buffer in the command area, C = how many records it holds (not 0), IX = the position (0 to
; start), A = ADXLIST_Types for the types of files on a FAT drive, else 0.  OUTPUT: BC =
; records stored (fewer than C: there are no more), HL = the position to carry on from
ADXAPI_ListDir:				EQU		ADXAPI_Table + 19 * 3
; Erase files, as ERASE does (wildcards allowed; protected files are left).  INPUT: HL = the
; name, B = its length.  Error: Not found (nothing matched)
ADXAPI_Erase:				EQU		ADXAPI_Table + 20 * 3
; A file's SAM header and length.  INPUT: HL = the name, B = its length, DE = where to put the
; header (ADXHDR_Size bytes in the command area).  OUTPUT: DE:HL = the length.  Error: Not
; found (a folder isn't a file)
ADXAPI_FileInfo:			EQU		ADXAPI_Table + 21 * 3

; A word of the line as it is typed, without quotes: up to a space or the end of the
; statement (the ":" after a drive letter is part of it).  Moves BASIC's character pointer
; past it.  OUTPUT: HL = the word, B = its length (0 = there isn't one), in the DOS's buffer
; as ADXAPI_ExpectString's.  Error: Invalid file name (it has a BASIC keyword in it).  When a
; line is entered, ADOX only lets through text that isn't an expression for CD
ADXAPI_ReadWord:			EQU		ADXAPI_Table + 22 * 3
; Change the current drive and / or directory, as DIR = does.  INPUT: HL = "X:path" (either
; part can be left out), B = its length.  Errors: as DIR =
ADXAPI_SetDir:				EQU		ADXAPI_Table + 23 * 3

ADXAPI_TableEnd:			EQU		ADXAPI_Table + 24 * 3

;--------------------------------------------------------------------------------------------
; A record of ADXAPI_ListDir (as hook 190's)
ADXREC_Type:				EQU		0						; SAM type, 21 = folder, 0 = not known
ADXREC_Flags:				EQU		1						; Bit 0 protected, bit 1 disk image
ADXREC_Length:				EQU		2						; 4 bytes
ADXREC_NameLen:				EQU		6
ADXREC_Name:				EQU		7						; 0 terminated
ADXREC_Size:				EQU		72
ADXLIST_Types:				EQU		&80

; The header ADXAPI_FileInfo gives
ADXHDR_Type:				EQU		0
ADXHDR_Name:				EQU		1						; 10, space padded
ADXHDR_Start:				EQU		31						; Page, then offset (a word, &8000-&BFFF)
ADXHDR_Length:				EQU		34						; 16K pages, then the rest (a word, bit 15 set)
ADXHDR_Run:					EQU		37						; CODE: page (&FF = none), offset to run it at
ADXHDR_Size:				EQU		48

;--------------------------------------------------------------------------------------------
; Errors for ADXAPI_Error
ADXERR_OutOfRange:			EQU		30						; Integer out of range
ADXERR_Nonsense:			EQU		81
ADXERR_NoMemory:			EQU		82
ADXERR_InvalidName:			EQU		89
ADXERR_WrongType:			EQU		94
ADXERR_NotFound:			EQU		107
ADXERR_EndOfFile:			EQU		108
