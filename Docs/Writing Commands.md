# Writing ADOX commands

An ADOX command is a small machine code program in the folder **C** (see [Commands from the C folder](Commands.md#commands-from-the-c-folder)). ADOX loads it at &9000 in its own page when the command is used, and calls it. Commands call ADOX through a jump table at a fixed address, so one build of a command works with any ADOS and ADOX that have the table.

The examples are [CD](../Extension/Commands/CD.asm) (a word without quotes), [TYPE](../Extension/Commands/TYPE.asm) (a string and an optional number, reading a file in pieces) and [UNZIP](../Extension/Commands/UNZIP.asm) (reading a large file in pieces, free memory, saving and making folders). Include [ADOXAPI.asm](../Extension/Commands/ADOXAPI.asm), which names everything below.

## The file

A CODE file (on FAT, a plain file with no extension), named as the command.

| Offset | Contents |
|--------|----------|
| 0 | `"ADOC"` |
| 4 | The API version it needs: 1 (`ADXAPI_VersionNumber`) |
| 5 | The code. ADOX calls it here |

```
                include "ADOXAPI.asm"

                org     ADXCMD_Base
                dump    1, &0000

                dm      "ADOC"
                db      ADXAPI_VersionNumber

                call    ADXAPI_CheckEnd         ; No arguments
                ld      a, "!"
                jp      ADXAPI_PrintChar
```

## Being called

On entry:

- **HL** points to the command line as typed, from the name to the end of the statement, 0 terminated, and **BC** is its length.
- BASIC's character pointer is just after the name.
- Stream 2 (the screen) is selected.

Read the arguments with the calls below, call `ADXAPI_CheckEnd`, do the work, and `RET`. The whole statement must have been read, or BASIC reports "Not understood".

A command is only called when the line runs, never while it is being typed. The ROM has already accepted the line as a procedure call, so the arguments are expressions separated by commas.

## Calls

Registers not listed as results may be changed.

| Call | In | Result |
|------|----|--------|
| `ADXAPI_Version` | | A = API version, BC = ADOX version (major × 256 + minor) |
| `ADXAPI_GetChar` | | A = the current character of the line (spaces skipped) |
| `ADXAPI_NextChar` | | Moves on one character; A = it |
| `ADXAPI_CheckEnd` | | Error 83 unless the statement ends here |
| `ADXAPI_ExpectNumber` | | BC = a numeric expression, 0 to 65535 |
| `ADXAPI_ExpectString` | | HL = a string expression, B = its length |
| `ADXAPI_PrintChar` | A = character | |
| `ADXAPI_PrintString` | HL = text, BC = length | |
| `ADXAPI_SetStream` | A = stream | |
| `ADXAPI_Error` | A = error number | Doesn't return |
| `ADXAPI_LoadFile` | HL = name, B = its length, DE = where, IX = most bytes | BC = bytes loaded |
| `ADXAPI_OpenFile` | HL = name, B = its length | DE:HL = the file's length |
| `ADXAPI_ReadFile` | DE = where, BC = bytes | BC = bytes read |
| `ADXAPI_Seek` | DE:HL = position | |
| `ADXAPI_CloseFile` | | |
| `ADXAPI_SaveFile` | HL = name, B = its length, IX = where the data is (below) | |
| `ADXAPI_MakeDir` | HL = name, B = its length | |
| `ADXAPI_FreeBlock` | | A = first page, B = how many |
| `ADXAPI_DriveType` | HL = name, B = its length | A = 0 a SAM disk, 1 a FAT drive |
| `ADXAPI_ListDir` | HL = folder or pattern, B = its length, DE = buffer, C = records it holds, IX = position, A = flags | BC = records stored, HL = next position |
| `ADXAPI_Erase` | HL = name, B = its length | |
| `ADXAPI_FileInfo` | HL = name, B = its length, DE = 48 byte buffer | The header there, DE:HL = the file's length |
| `ADXAPI_ReadWord` | | HL = the next word of the line, B = its length |
| `ADXAPI_SetDir` | HL = drive and / or path, B = its length | |

The string `ADXAPI_ExpectString` gives is in the DOS's buffer. Use it, or copy it, before another call that reads a string or takes a name. It can be that call's name as it is.

`ADXAPI_ReadWord` reads text without quotes: up to a space or the end of the statement, keeping the colon after a drive letter. The word is in the same buffer as a string. A BASIC keyword in it gives error 89. The ROM still checks the line as it is entered, so text that isn't an expression (such as `..`) can't be typed in: ADOX makes an exception for `CD` only.

`ADXAPI_SetDir` changes the current drive and directory as `DIR =` does.

`ADXAPI_LoadFile` loads only into the command area (error 30 otherwise), and gives error 82 if the file is longer than IX, or 107 if it isn't there. A name without a drive or path is looked for in the current directory.

## Large files, saving and folders

- **Reading in pieces.** `ADXAPI_OpenFile` opens a file of any size, and `ADXAPI_ReadFile` reads the next piece of it into the command area, fewer bytes than asked for at the end. `ADXAPI_Seek` moves to any position (error 108 past the end). One file can be open at a time, and other calls can come between reads. It is the DOS's [stream](Hooks.md#streaming-a-file), so opening a file closes one a program had open.
- **Free memory.** `ADXAPI_FreeBlock` finds the biggest block of free 16K pages (error 82 if it is under 2). They are the command's until it returns. Nothing marks them used.
- **Saving.** `ADXAPI_SaveFile` saves a CODE file, load address 32768, replacing a file of the same name. IX points to 6 bytes in the command area: the first page, the offset in it (a word, 0 to &3FFF) and the length (3 bytes). The data carries on into the following pages, so it can be a block from `ADXAPI_FreeBlock`.
- **Folders.** `ADXAPI_MakeDir` makes a directory, and does nothing if it is there already (a disk image on a FAT drive counts as a directory). The directories above it must exist.
- **Drive type.** `ADXAPI_DriveType` says whether names there are SAM names (10 characters) or FAT names. The directories in the name must exist.

## Listing, erasing and file details

- **Listing a folder.** `ADXAPI_ListDir` fills a buffer in the command area with a 72 byte record for each entry `DIR` would show, the same [record](Hooks.md#the-record) as hook 190 (`ADXREC_Type` and the rest). Give a folder's name ending in `\`, a pattern such as `*.BIN`, or a length of 0 for the current folder. Start with IX = 0, and while BC comes back equal to C, call again with IX = the HL given back. Set A to `ADXLIST_Types` to get the [types of files on a FAT drive](Hooks.md#types-of-fat-files), which is slower, otherwise 0. Other calls can come between, including reads of the open file.
- **Does a file exist?** A pattern that matches nothing gives 0 records and no error, so list a name to find out whether it is there. The folders in the name must exist.
- **Erasing.** `ADXAPI_Erase` works as [ERASE](Commands.md#erase): wildcards are allowed, protected and read only files are left, and it gives error 107 if nothing matches. As with `ERASE`, a name or pattern that matches a folder on a SAM disk removes the folder even if it has files in it, so check each entry's type when erasing from a listing.
- **File details.** `ADXAPI_FileInfo` copies the file's 48 byte SAM header to a buffer in the command area: the type, name, start address, length and run address (`ADXHDR_Type` and the rest). It also returns the full length in DE:HL. A file on a FAT drive gets its details from its `.info`, as it does when loaded. It gives error 107 for a folder or a file that isn't there.

## Paging

A command runs in section C, with ADOX in the same page and the DOS in section B. To reach other pages, such as a free block, it can change LMPR itself if it keeps to these rules, as UNZIP does: interrupts off, its stack in the command area, and LMPR and the stack put back before any call.

## Rules

- **Memory:** &9000 to &BFFF is the command's, code and data together. The file can be up to 12K. Don't use &8000-&8FFF (ADOX) or &C000 up.
- **Set up your variables every time.** A command used twice running isn't loaded again, so it starts with whatever it left behind.
- **No hooks.** A command runs inside the DOS, so it can't use `RST 8`. Use the calls above.
- **Errors don't come back.** A call that fails ends the command with a BASIC error.
- **Check where you load.** `ADXAPI_LoadFile` doesn't stop you loading over your own code: give it a destination after it.

The API only grows: new calls are added at the end of the table with a higher version number, so a command written for version 1 keeps working.

## Building

`Tools/build_commands.py` assembles every source in `Extension/Commands`:

```
python Tools/build_commands.py --add DISK.mgt     into the C folder of a SAM disk image
python Tools/build_commands.py --out FOLDER       as files, to copy to a FAT card
```

A source is named as its command, up to 10 characters.
