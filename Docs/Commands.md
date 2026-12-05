# ADOS commands

This guide covers every command ADOS adds to SAM BASIC, and how the ROM's own file commands (LOAD, SAVE, VERIFY) behave on each kind of drive. The same commands work on every drive: SAM floppies, BDOS records on a Trinity or Atom Lite, FAT16/FAT32 partitions, and SAM disk images kept on FAT drives.

For disk images, see [Disk Images](Disk%20Images.md). For machine code programs, including reading files a piece at a time, see [Hook Codes](Hooks.md). For the hidden `.info` files that hold SAM file details on FAT, see [SAM Info Format](SAM%20Info%20Format.md).

## Quick reference

| Command | What it does |
|---------|--------------|
| `DIR` | List the current directory |
| `DIR "X:name"` | List a drive, a folder or matching files |
| `DIR ?` | List every file on a SAM disk, in any directory |
| `DIR 1` / `DIR 2` | List drive 1 (A:) or 2 (the BDOS card, or B:) |
| `DIR = "X:path"` | Change the current drive and directory |
| `DIR #s` | List to stream s, e.g. `DIR #3` to the printer (needs [ADOX](#the-adox-extension)) |
| `PATH$` | The current drive and path, as a string |
| `LOAD`, `SAVE`, `VERIFY` | The ROM's commands, on any drive |
| `LOAD n` | Load file number n of the `DIR` listing (SAM disks and disk images) |
| `ERASE "name"` | Erase files (wildcards allowed) |
| `RENAME "old" TO "new"` | Rename a file or directory |
| `OPEN DIR "name"` | Make a directory |
| `ERASE DIR "name"` | Erase an empty directory (needs [ADOX](#the-adox-extension)) |
| `RENAME DIR "old" TO "new"` | Rename a directory |
| `COPY "from" TO "to"` | Copy files between any drives |
| `COPY "A:" TO "D:X.MGT"` | Copy a whole SAM disk |
| `FORMAT "X:name"` | Make a blank disk image on a FAT drive |
| `OPEN "X:" TO "image"` | Mount a disk image on a free drive letter |
| `CLOSE "X:"` | Unmount it |
| `OPEN "ADOX"` | Load the [ADOX extension](#the-adox-extension) |
| `CLOSE` | Remove ADOX |
| `CD name`, `TYPE "name"`, ... | [Commands from the C folder](#commands-from-the-c-folder) (needs ADOX) |
| `RECORD` | List the named BDOS records |
| `RECORD n` / `RECORD "name"` | Select a BDOS record |
| `.name` | Run a CODE file from the BDOS command record, as in BDOS 1.5 (needs [ADOX](#the-adox-extension)) |
| `BOOT`, F9 | Load and run the `AUTO*` file |

## Drives, names and paths

### Drive letters

ADOS finds the drives once, when the SAM starts. Cards and disks with partitions aren't scanned again until the next reset.

| Letter | Drive |
|--------|-------|
| A, B | Floppy drives 1 and 2 (`D1:` also works for A:) |
| C onwards | Every other drive and partition, in the order they are found |

A and B always belong to the floppies, even when there is no second drive (a disk image can still be mounted on B:). The other drives are found in this order: Atom Lite right bay (master, then slave), Atom Lite left bay, Atom Classic master, Atom Classic slave, Trinity. Each FAT partition, and the BDOS records, takes the next letter, so an Atom Classic with two partitions and an SD card as slave gives C: and D: on the hard disk and E: on the card. Up to 12 drive letters can be in use at once, counting the floppy drives and mounted disk images. If more drives and partitions are found than that, the extra ones get no letter, and a disk image can't be mounted until a letter is freed with CLOSE. A floppy drive that is fitted always has its letter, even with no disk in it.

`D2:` is the BDOS card in use, as in BDOS, or B: if there is no BDOS card. With more than one BDOS card it is the one used last (see [BDOS programs](#bdos-programs)).

A name with no drive letter uses the current drive. `DIR = "D:"` changes the current drive.

### Paths

The same path rules apply on every drive:

| Part | Meaning |
|------|---------|
| `\` or `/` at the start | The root of the drive |
| `\` or `/` between names | Separates folders |
| `..` | Up one level (`^` also works) |
| `GAMES.MGT` | A disk image on a FAT drive is a folder you can go into |

```
LOAD "D:\GAMES\CHAOS.MGT\chaos"
DIR = "A:\UTILS"
DIR = ".."
```

On SAM disks the folders are MasterDOS directories, so a disk made by MasterDOS works unchanged.

### File names

- **SAM disks** use names of up to 10 characters, as SAMDOS and MasterDOS do.
- **FAT drives** take long names of up to 64 characters (a longer name is cut to its first 64; a file made on a PC with a longer name can still be reached with a wildcard or its 8.3 name). Case is ignored when matching, and a file can be found by its long name or its short 8.3 name. A name can't start with `.` or contain `" * / : < > ? \ |`. The SAM's `£` and `©` are saved as the PC's £ and © (in the long name; the 8.3 name has `_`), and a PC's £ and © read back as the SAM's. Other accented PC letters, which the SAM has no characters for, show as `?` — a wildcard, so `LOAD "D:caf?.txt"` still finds `café.txt`.
- **The whole name**, drive and path included, can be up to 255 characters, in ADOS's commands and in LOAD, SAVE, VERIFY and MERGE: `SAVE "D:\PICS\HOLIDAY SNAPS.SCR" SCREEN$`. The SAM ROM on its own refuses a LOAD or SAVE name over 14 characters. ADOS takes the longer ones on ROM 3.0; with an older ROM the limit stays at 14. Tape names stay at 10.

### Wildcards

`?` matches any one character and `*` matches the rest of the name. DIR, ERASE and COPY accept wildcards. SAVE, RENAME, OPEN DIR and FORMAT need a plain name and give error 89, "Bad file name", if the name has wildcards.

## Listing and moving around

### DIR

```
DIR                       the current directory
DIR "A:"                  another drive
DIR 1                     drive 1 (A:), as in SAMDOS and MasterDOS
DIR "D:\GAMES"            what is in a folder
DIR "D:\GAMES\CHAOS.MGT\" what is in a disk image
DIR "*.BIN"               matching files only
DIR "A:CHAOS*"
```

A name with no wildcards that is a folder on a FAT drive lists what is in the folder: `DIR "D:\GAMES"` is the same as `DIR "D:\GAMES\"`. Otherwise the last part is a name to match. To list what is in a disk image or a SAM directory, end the name with `\`.

`DIR 1` is drive A: and `DIR 2` is `D2:`: the BDOS card in use, or B: if there is none. `DIR 0` is the current drive, and any other number gives error 103, "No drive". The number must start with a digit: use `DIR "C:"` for the other drives.

On a SAM disk each line shows the entry number, name, size in sectors and file type, then a total such as `12 files, 640K free`. On a BDOS drive the heading also shows the record. As in MasterDOS, CODE files are shown as `C` with their start address and length, and a BASIC program that runs itself shows its auto-run line:

```
A:\
  1 INTRO       12 BASIC 10
  2 GAMES        1 <DIR>
  3 TITLE       49 SCREEN$
  4 MCODE       14 C 32768,6912
 4 files, 731K free
```

On a FAT drive the heading shows the full path, such as `D:\GAMES`. Each line shows the name and its size in bytes (or in K for files of 64K and over), or `<DIR>` for a folder, then the number of files. Hidden files and `.info` files aren't listed.

### DIR ?

```
DIR ?
```

Lists every file on the current SAM disk, whatever directory it is in. On a FAT drive it lists the current folder only.

### DIR #s

```
DIR #3                    the current directory, to the printer
DIR #3;"D:\GAMES\"        anything DIR takes, after a ; or ,
```

Lists to stream s (0 to 15) instead of the screen. Stream 3 is the printer. The listing after it goes back to the screen. This needs the [ADOX extension](#the-adox-extension); without it `DIR #` gives "Nonsense in BASIC".

### DIR =

```
DIR = "D:"                change drive
DIR = "D:\GAMES"          change drive and folder
DIR = "SAVES"             into a folder on the current drive
DIR = ".."                up one level
DIR = "\"                 to the root
DIR = "D:\GAMES\CHAOS.MGT"   into a disk image
```

Each drive remembers its own current directory. A missing folder gives error 116, "Dir not found". Programs can do the same through hook 145.

### PATH$

```
PRINT PATH$
```

Gives the current drive and path, for example `A:\UTILS` or `D:\GAMES\SAVES`. Inside a disk image it gives only the path inside the image (see [Not done yet](#not-done-yet)).

## Loading and saving

LOAD, SAVE, VERIFY and their forms (`CODE`, `SCREEN$`, `LINE`, and so on) are the ROM's own commands. ADOS supplies the file handling behind them, so they work the same on every drive:

```
SAVE "D:\WORK\GAME" LINE 10
LOAD "D:\WORK\GAME"
SAVE "A:PIC" SCREEN$
SAVE "D:DATA.BIN" CODE 32768, 1000
VERIFY "D:DATA.BIN" CODE
```

**Replacing a file.** SAVE replaces a file of the same name. A protected file (SAM) or a read-only file (FAT) isn't replaced, and gives error 109, "File name used". So does saving over a folder's name, or over a disk image that is mounted or that a drive is inside.

**Dates.** If a clock is fitted, SAVE stamps the file with the date and time. On a SAM disk the stamp goes where MasterDOS keeps it. On a FAT drive it is the file's date, the one a PC shows. With no clock, a SAM file has no date and a FAT file is dated 1 January 1980.

**Loading by number.** On a SAM disk (a floppy, a BDOS record, or a FAT drive inside a disk image) `LOAD n` loads the file that `DIR` lists as number n, as SAMDOS and BDOS do:

```
DIR
LOAD 3
```

The number is the file's entry in the directory, so a name that `DIR` shows in another folder, or a number with no file, gives error 107, "File not found". BASIC, CODE and SCREEN$ files load as `LOAD "name"` would. On a FAT drive outside an image there are no numbers, and you get "Bad device".

### Files on FAT drives

A file saved to a FAT drive holds only its data, so a PC can read it as it is. The SAM details (type, name, load and run addresses) go in a hidden file beside it with `.info` added to the name. For example, `GAME.BIN` gets `GAME.BIN.info`. ADOS keeps the two together: ERASE removes both and RENAME renames both.

A file with no `.info`, such as one copied from a PC, loads as CODE at 32768. Give an address to load it elsewhere:

```
LOAD "D:MUSIC.DAT" CODE 49152
```

The length always comes from the file's size on the card. A file of 4 MB or more can't be loaded, as it wouldn't fit in memory, and gives error 82, "No memory". COPY copies it, and a program can read it a piece at a time with the [stream hooks](Hooks.md#streaming-a-file).

## Files and directories

### ERASE

```
ERASE "OLDFILE"
ERASE "D:\TEMP\*"
ERASE "A:TEST?"
```

Erases every matching file. Protected (SAM) and read-only (FAT) files are skipped. If nothing matches you get error 107, "File not found". ERASE skips a disk image that is mounted or that a drive is inside.

### RENAME

```
RENAME "OLD" TO "NEW"
RENAME "D:\WORK\DRAFT.TXT" TO "FINAL.TXT"
```

The new name stays on the same drive and in the same directory as the old one, so give only the name after TO. If the new name already exists you get error 109, "File name used". RENAME works on directories too. On a FAT drive the renamed file is dated with the time of the rename.

### OPEN DIR

```
OPEN DIR "GAMES"
OPEN DIR "D:\WORK\SAVES"
```

Makes a directory. On a SAM disk this is a MasterDOS directory. On a FAT drive it is an ordinary folder that a PC can use.

### ERASE DIR

```
ERASE DIR "GAMES"
```

Erases a directory. It must be empty, or you get error 117, "Dir not empty". On a FAT drive a hidden `.info` file still counts as something in the folder.

ERASE DIR is part of [ADOX](#the-adox-extension). Without ADOX loaded the editor won't accept it, and a program that already has it stops with error 29, "Not understood". To have it all the time, [load ADOX at boot](#loading-adox-at-boot).

### RENAME DIR

```
RENAME DIR "GAMES" TO "OLDGAMES"
```

The same as RENAME. It's there for MasterDOS users.

## Copying

### COPY files

```
COPY "A:CHAOS" TO "D:\GAMES\CHAOS"      one file, new name
COPY "A:*" TO "D:\BACKUP\"              every file, same names
COPY "D:\PICS\*.SCR" TO "A:"            matching files
COPY "D:README.TXT" TO "D:\DOCS\"       same drive, another folder
```

COPY works between any two drives, SAM or FAT, in either direction. If the target's name is blank or has wildcards, each file keeps its own name. Directories are not copied.

While it copies, COPY shows each file's name and how far it has got, from 0% to 100%, on one line of the screen. The figure counts every sector read and written, so on a small file it can reach 99% early and then stay there until the file is finished. The same happens on a file of more than about 1.6 GB.

As in MasterDOS, a file bigger than free memory is copied in several passes: COPY reads as much as fits, writes it, and goes back for the rest, so a file of any size can be copied, up to FAT's limit of 4 GB. COPY needs at least 32K of free memory in one block (16K holds a copy of the DOS while it switches between the two files); with less it gives error 82, "No memory". The more memory is free, the fewer passes it takes.

The copy keeps the file's type and addresses. The copy is dated when it is made, as if it had just been saved. A PC file copied from one FAT drive to another gains a `.info`.

### COPY a whole disk

If one side is only a drive letter and that drive is a SAM disk, COPY copies the whole disk, every track and sector:

```
COPY "A:" TO "B:"                 floppy to floppy
COPY "A:" TO "D:\BACKUP.MGT"      floppy to a disk image (made if it isn't there)
COPY "C:" TO "D:\RECORD5.MGT"     the current BDOS record to a disk image
COPY "D:\BACKUP.MGT" TO "A:"      disk image to a floppy (it must be formatted)
```

The target is overwritten completely. The copy goes through 32K of free memory at a time, and shows how far it has got as a percentage. See [Disk Images](Disk%20Images.md#copying-whole-disks) for more.

## Disk images

### FORMAT

```
FORMAT "D:\WORK.MGT"
```

Makes a new, empty SAM disk image (819,200 bytes) on a FAT drive. If the name is already used you get error 109, "File name used". FORMAT doesn't format real floppies. Using it on a drive that isn't FAT gives error 91, "Bad device".

### OPEN "X:" TO

```
OPEN "B:" TO "D:\GAMES\CHAOS.MGT"
LOAD "B:chaos"
```

Gives a disk image its own drive letter. The letter must be free (not used by any drive), or you get error 91, "Bad device". You also get error 91 if all 8 drive letters are already in use. The mount lasts until CLOSE or reset.

### CLOSE "X:"

```
CLOSE "B:"
```

Unmounts a disk image. If the drive was the current drive, ADOS goes back to the default drive. CLOSE on a letter that isn't a mounted image gives error 91, "Bad device".

`OPEN #` and `CLOSE #` (streams) are still the ROM's.

## BDOS records

These work on a Trinity or Atom Lite holding BDOS records. On any other drive RECORD gives error 91, "Bad device", except as noted for FAT drives below.

As in BDOS, SYMBOL + Z types the `RECORD` keyword.

### RECORD

```
RECORD
```

Lists the records that have names, with their numbers. A name is up to 16 characters, and ends early at a 0 byte: AL-BDOS ends names with zeros, BDOS pads them with spaces. A machine code program can read the same list with ADOX's [hook 187](Hooks.md#bdos-record-names).

### RECORD n

```
RECORD 5
```

Selects record 5 on the current drive. You start in that record's root directory. A record that doesn't exist gives error 114, "No record".

### RECORD "name"

```
RECORD "GAMES DISK"
```

Selects a record by its name. Case is ignored.

### RECORD on a FAT drive

For users used to BDOS records, RECORD also works with disk images on a FAT drive:

```
RECORD "CHAOS.MGT"     the same as DIR = "CHAOS.MGT"
RECORD 0               leave the disk image
```

RECORD 0 can't leave a mounted image (error 91); use CLOSE instead.

### BDOS programs

Programs written for BDOS keep working: ADOS has BDOS's DOS variables and hook codes (see [Hook Codes](Hooks.md#bdos-compatibility)). BDOS had one card, its drive 2. In ADOS, drive 2 is the BDOS card used last, so with a card in the Atom and another in the Trinity, it follows whichever you used last. At boot it is the first one found. Each card keeps its own record.

`PEEK DVAR 25` is that card's current record, and `POKE DVAR 25,n` selects record n on it, as in BDOS. ADOS takes the new record the next time the card is used, from its root directory.

```
DIR "D:"                  D: is now the BDOS card that drive 2 and the DVARs mean
POKE DVAR 25,7: LOAD "D2:MENU"
```

### .name

```
DPOKE DVAR 32,5           record 5 is the command record
.mycode                   load and run MYCODE from it
.my code                  the same: spaces are left out
```

BDOS 1.5's decimal point command, which needs [ADOX](#the-adox-extension). Keep your machine code utilities in one record of the BDOS card, the command record, and run any of them by name from wherever you are. The current drive, record and directory don't change.

- **The command record** is DVAR 32, a 2-byte number set with `DPOKE`. It is a record on the BDOS card that drive 2 means (see [BDOS programs](#bdos-programs)), and its file is looked for in the record's root directory. DVAR 32 is 0 at boot, and while it is 0 you get error 114, "No record". BDOS takes 0 to mean floppy drive 1 instead.
- **The name** runs to the end of the statement, so another statement can follow after a colon: `.mycode: PRINT "done"`. It is up to 10 characters. With no name, or a longer one, you get error 81, "Nonsense". A BASIC keyword in it, or any of `* ? / \ "`, gives error 89. There are no arguments.
- **The file** must be CODE, saved to load somewhere from 32768 to 65535, with an execute address there, for example `SAVE "mycode" CODE 32768,1000,32768`. Otherwise you get error 94, "Wrong type".
- **Where it runs.** As in BDOS, the file is loaded into the screen's memory, not where it was saved. 32768 becomes the start of the screen, and the execute address moves with it. Write the code so it can run at any address, and keep it no longer than the screen: 24K in modes 3 and 4. It shows on the screen while it loads, which BDOS hides.
- **Without ADOX** a line starting with `.` gives "Nonsense in BASIC", as before.

## Booting

**F9** loads and runs the file whose name starts with `AUTO` on the current drive, in the current directory. If there isn't one, nothing happens.

**BOOT** does the same once ADOS is loaded, but reports error 101, "No AUTO file", if there isn't one.

The AUTO file must be BASIC, CODE or SCREEN$, or you get error 94, "Wrong type". BASIC programs run from their auto-start line, as with LOAD.

## The ADOX extension

ADOS fits in one 16K page, because some programs expect the DOS to use only one. More commands come in ADOX, an optional second page that ADOS loads only when you ask for it: with `OPEN "ADOX"`, or as it boots. ADOX adds:

- `DIR #s`: list to a stream, such as the printer (see [DIR #s](#dir-s))
- `ERASE DIR`: erase an empty directory (see [ERASE DIR](#erase-dir))
- `.name`: run a CODE file from the BDOS command record (see [.name](#name))
- Hooks 184-186: machine code programs can read and write any sector of a card, hard drive or floppy by its number from the start of the device, and find out how big the device is (see [Sectors by LBA](Hooks.md#sectors-by-lba))
- Hook 187: machine code programs can list a BDOS drive's records and their names (see [BDOS record names](Hooks.md#bdos-record-names))
- Hook 188: machine code programs can find out which drives there are (see [Drive information](Hooks.md#drive-information))
- Hook 190: machine code programs can read a folder's entries, with their types (see [Listing a folder](Hooks.md#listing-a-folder))
- Commands of your own, loaded from a folder as they are used (see [Commands from the C folder](#commands-from-the-c-folder))

### OPEN "ADOX"

```
OPEN "ADOX"
OPEN "C:ADOX"
```

Loads ADOX from a drive, in the current directory unless the name says otherwise. If ADOX is already loaded, nothing happens, so an AUTO program can safely do `OPEN "ADOX"` every time. The errors:

| Error | Meaning |
|-------|---------|
| 107 "File not found" | There is no file with that name |
| 94 "Wrong type" | The file isn't ADOX for this ADOS: it was built for a different ADOS, or it is 16K or more |
| 82 "No memory" | There is no free 16K page |

Once loaded, ADOX takes a 16K page, the highest free one, kept out of BASIC's way in the same way as the DOS's own page.

### CLOSE

```
CLOSE
```

`CLOSE` on its own removes ADOX. Its page is free again. Without ADOX loaded, `CLOSE` on its own gives "Nonsense in BASIC".

### Loading ADOX at boot

ADOS can load ADOX as it boots, with no command. Run the **DEFAULTS** utility on the release disk (`LOAD "DEFAULTS" CODE`), which also changes other settings (see [DEFAULTS](Utilities.md#defaults)). It changes DVAR 49 in the disk's ADOS boot file, and works with ADOS 1.4 or later. For an Atom Lite card that boots ADOS by itself, MAKEBOOT asks the same question when it puts ADOS on the card. Run it again to change your answer.

When it boots, ADOS looks for ADOX on the current drive. If it booted from an Atom Lite card, it looks on the first drive of that card. The start-up screen says what happened:

| Start-up screen | Meaning |
|-----------------|---------|
| `ADOX Extension: Loaded` | Loaded |
| `ADOX Extension: Not found` | There is no ADOX file there, or it couldn't be read |
| `ADOX Extension: Doesn't match this ADOS` | ADOX is from a different ADOS build, or is 16K or more |
| `ADOX Extension: No memory` | No free 16K page |

Whatever the message, ADOS carries on and works as normal. With loading at boot turned off, there is no ADOX Extension line.

### Commands from the C folder

With ADOX loaded, a command that neither BASIC nor ADOS knows is looked for in the folder **C**, in the root of the drive ADOX was loaded from. A file there with the command's name is loaded into ADOX's page and run. Type it like any other command, with its arguments separated by commas ([CD](#cd) also takes a name without quotes), on its own or in a program:

```
CD GAMES
TYPE "D:\NOTES.TXT"
TYPE "LETTER",64
10 FOR n=1 TO 3: TYPE "NOTE"+STR$ n: NEXT n
```

The release has three:

| Command | What it does |
|---------|--------------|
| `CD name` | Changes the current drive and directory (see [CD](#cd)) |
| `TYPE name$ [,width]` | Shows a text file of any length, from any drive. With a width, the file is fixed length lines (see below) |
| `UNZIP zip$ [,folder$ [,start$]]` | Lists or extracts a ZIP file (see [UNZIP](#unzip)) |

TYPE without a width shows CR, LF and CR LF line ends as new lines and tabs as spaces, and leaves out other control characters. Word processors such as Tasword and Outwrite, and diskzines such as SAM Prime, store text as fixed length lines padded with spaces instead, often 32, 42, 64 or 85 characters long. Give that length as the width (1 to 255) and TYPE shows each line without its trailing spaces. Every byte then takes a column, so a byte that isn't printable (under 32, or 128 and over) shows as a space. For example, `TYPE "LETTER",64` shows a 64 column document; choose a screen as wide as the lines (`MODE 3` and `CSIZE`) to see them as they were written.

How it works:

- **Names.** A command's name starts with a letter and has letters, digits and `_`. It can't be a BASIC keyword. Capitals don't matter. On a SAM disk it can be up to 10 characters, on a FAT drive up to 31. The file has no extension.
- **Arguments** are BASIC expressions separated by commas, so text goes in quotes. The ROM checks this as you type the line. CD is the exception.
- **Your own procedures come first.** If the program has a `DEF PROC` of the same name, that runs instead.
- **Not found.** If there is no C folder, no disk or no file of that name, you get the usual error 12, "Missing DEF PROC", which `ON ERROR` can trap.
- **The last command is kept.** Using it again doesn't read the disk. It is read again after another command has been used, or after `CLOSE` and `OPEN "ADOX"`. So if you replace a command's file, or change disks, the old one runs until then.
- **Your current drive and directory** are not changed by loading a command.

A file in C that isn't a command, is over 12K, or was written for a newer ADOX gives error 94, "Wrong type".

The release disk has the commands in its C folder. For a FAT card, copy the release's `C` folder to the root of the drive that has `ADOX`. To write a command, see [Writing Commands](Writing%20Commands.md).

### CD

```
CD GAMES                  into a folder
CD ..                     up one level
CD \                      to the root
CD D:\GAMES\CHAOS.MGT     another drive, and into a disk image
CD D:                     change drive
CD "My Games"             quotes for a name with a space
CD "D:\"+g$               ... or for an expression
```

`CD` does what [DIR =](#dir-) does, with the same errors, but the quotes can be left out.

- **Without quotes** the name is taken as it is typed, up to a space or the end of the statement. So `CD a$` goes into a folder called `a$`: to use a variable, start with a quote, as in `CD ""+a$`.
- **Quotes are needed** for a name with a space, or with a BASIC keyword in it (such as `NEW` or `DATA`).
- **Another statement** can follow: `CD GAMES: DIR`. The colon after a drive letter is part of the name, so `CD D:\GAMES: DIR` and `CD D: : DIR` work.
- **Entering the line.** Names such as `..` and `D:\GAMES` aren't BASIC, so they are only accepted while ADOX is loaded. Without it the line can't be typed in. A program that already has them loads as usual.

### UNZIP

```
UNZIP "D:\GAMES.ZIP"                    list what is in it
UNZIP "D:\GAMES.ZIP","D:\GAMES"         extract it all into a folder
UNZIP "D:\GAMES.ZIP",""                 ... into the current directory
UNZIP "D:\GAMES.ZIP","A:OUT","docs/"    only what is in its folder docs
```

- **Folders** in the ZIP are made as they are needed, and so is the folder you extract into.
- **Files of the same names are replaced** without asking.
- **Third argument:** only the names starting with this are extracted, capitals ignored. They keep their full path, so the last example makes `A:OUT\docs`. End it with `/` to take just that folder.
- **Types:** every file is saved as CODE, loading at 32768. On a FAT drive, a `.info` file in the ZIP is extracted after the others, so a file zipped with its `.info` keeps its SAM type and addresses.
- **SAM disks:** a file name over 10 characters becomes its first 7, `~` and a number (`screenshot1.png` becomes `screens~01`), and UNZIP shows the new name. Longer folder names are cut to 10.
- **Size:** each file is unpacked into free memory before it is saved, so it can be no bigger than the biggest block of free 16K pages.
- **Checks:** a file is saved only if its CRC is right.

A file that can't be extracted is named with the reason, and UNZIP carries on:

| Message | Meaning |
|---------|---------|
| `CRC error`, `bad data` | The file is damaged |
| `too big for memory` | See Size above |
| `encrypted` | It needs a password, which UNZIP doesn't support |
| `unknown packing` | Only stored and deflated files (the usual kinds) are supported |
| `unsafe name` | The name would put it outside the folder, such as `..` or a drive letter |
| `name too long` | The whole path is over 255 characters |

DOS errors, such as a full or protected disk, stop UNZIP with the usual report. ZIP64 files aren't supported.

### Which ADOX

**ADOX must come from the same release as ADOS.** Each ADOX is built for one ADOS build and won't run with another, so update both together. The release disk has `ADOX` on it. For a FAT card, copy `ADOX-x.y.bin` from the release to the card and rename it `ADOX`, with no extension. The commands in the C folder don't depend on the build, so they carry on working with later versions of ADOS.

## Settings

ADOS keeps its settings in DOS variables, read with `PEEK DVAR n` and changed with `POKE DVAR n,value`. To keep a change for the next boot, use the [DEFAULTS](Utilities.md#defaults) utility (DVAR 0, 46, 47 and 49).

| DVAR | Setting | Default |
|------|---------|---------|
| 0 | Border flash while sectors are read or written. The colour is (DVAR 0 AND 7) AND the sector number. 0 turns the flash off | 7 |
| 1-45 | Laid out as in BDOS, for BDOS programs: DVAR 25 is the BDOS card's current record (see [BDOS programs](#bdos-programs)). The full list is in [Hook Codes](Hooks.md#bdos-compatibility) | |
| 7 | The version × 10 + 50 (65 is ADOS 1.5). Don't change it | 65 |
| 32 | The BDOS command record, for [.name](#name). A 2-byte number: set it with `DPOKE DVAR 32,n` | 0 |
| 46 | Drive timeout, about 1.5 seconds per unit. A floppy drive with no disk gives "No disk" after it | 3 |
| 47 | The drive selected at boot. If there is no such drive, the first letter that has a drive is used | "A" |
| 48 | For machine code programs only: not 0 gives hook errors back to the program instead of reporting them. See [Hook Codes](Hooks.md#getting-errors-back-instead-of-a-basic-error) | 0 |
| 49 | Not 0: load ADOX at boot. Set it in the boot file with the DEFAULTS utility (see [Loading ADOX at boot](#loading-adox-at-boot)) | 0 |

```
POKE DVAR 0,0             no border flash
POKE DVAR 47,CODE "C"     start on C: next time
```

Leave DVAR 48 at 0 in BASIC. While it is set, failed commands give no error message.

## Error messages

ADOS uses the same error numbers as SAMDOS, so programs that trap DOS errors keep working. Errors 114 onwards are new.

| No. | Message | Usual cause |
|-----|---------|-------------|
| 81 | Nonsense | A command's syntax is wrong, for example a missing TO |
| 82 | No memory | COPY has less than 32K of free memory in one block, `OPEN "ADOX"` has no free 16K page, or LOAD of a FAT file of 4 MB or more |
| 83 | Bad statement | Something extra after the command |
| 85 | Disk error | The drive reported a fault |
| 87 | No disk | No disk or card in the drive |
| 89 | Bad file name | A bad name, wildcards where they aren't allowed, or a name too long |
| 91 | Bad device | The wrong kind of drive for the command, or a letter already in use |
| 93 | Verify failed | VERIFY found a difference |
| 94 | Wrong type | The file isn't the type asked for |
| 101 | No AUTO file | BOOT found no `AUTO*` file |
| 103 | No drive | No drive has that letter |
| 104 | Protected | The disk, card or image can't be written to |
| 105 | Disk full | The drive is full |
| 106 | Dir full | No free directory entries |
| 107 | File not found | No file matches the name |
| 108 | End of file | A file ended sooner than expected |
| 109 | File name used | The name exists, or the file is protected |
| 113 | Bad hook | A program called a hook ADOS doesn't know |
| 114 | No record | The BDOS record doesn't exist |
| 115 | Not a SAM disk | The disk isn't in a format ADOS can read |
| 116 | Dir not found | No directory with that name |
| 117 | Dir not empty | ERASE DIR on a directory that still holds files |
| 118 | Fragmented | A disk image is in more than 12 pieces on the card |
| 119 | File not open | A stream hook with no file open (see [Hook Codes](Hooks.md)) |

## Not done yet

- **Other SAMDOS and MasterDOS commands.** Only the commands in this guide are in ADOS. Others, such as BASIC streams to a file (`OPEN #` to a file), aren't done yet. Machine code can read files as streams through the [hook codes](Hooks.md#streaming-a-file).
- **FAT12** drives can't be read.
- **Dates on FAT.** DIR doesn't show dates, and RENAME gives a FAT file the time of the rename. ADOS sets only the date a file was written, not the dates it was created and last opened.
- **Single-drive copies.** MasterDOS asks you to swap disks when you copy from one floppy to another in the same drive. ADOS doesn't, so copy through a second drive or a disk image.
- **Inside a disk image**, the DIR heading and PATH$ show only the path inside the image, not the FAT folder and image name.
