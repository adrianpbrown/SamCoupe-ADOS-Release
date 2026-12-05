# ADOS examples

Small machine code programs that show how to use ADOS from your own code. Each is a single source file with nothing else to include. For the full details of every call, see the [hook codes](../Docs/Hooks.md).

| Example | What it shows |
|---------|---------------|
| [CheckADOS](CheckADOS/CheckADOS.asm) | Checking whether ADOS and the ADOX extension are there, and their versions |
| [DirList](DirList/DirList.asm) | Listing a folder from your own code, with each entry's name, type and length (needs ADOX) |
| [DirTree](DirTree/DirTree.asm) | Walking every folder and disk image on a drive, listing all the files and folders (needs ADOX) |
| [DriveList](DriveList/DriveList.asm) | Finding which drives there are, with each one's format, size and interface (needs ADOX) |
| [DiskInfo](DiskInfo/DiskInfo.asm) | Reading any sector of a card or drive by its number, and asking how big the device is (needs ADOX) |

## Running

Each example has a disk image in its folder, such as [CheckADOS.mgt](CheckADOS/CheckADOS.mgt). Boot from it, in an emulator or written to a floppy: ADOS loads and runs the example. The disk also has ADOX on it, so you can type `OPEN "ADOX"`.

To run the example again, or from your own disk, load its CODE file. Each one runs at address 32768:

```
CLEAR 32767: LOAD "AUTO*" CODE 32768: CALL 32768
```

## Building

`build_examples.bat` rebuilds all the disks. It needs the [pyz80](https://github.com/simonowen/pyz80) VS Code extension, the project's `Tools` folder and an ADOS release in `Release`.

To assemble one example without those:

```
pyz80.py -o CheckADOS.mgt CheckADOS/CheckADOS.asm
```

That disk has no DOS on it unless you give pyz80 one with `-B`.

## CheckADOS

It prints one of these:

```
ADOS present, version 1.5
ADOX present, version 1.1
```

```
ADOS present, version 1.5
ADOX not loaded
```

```
ADOS not present
```

To use the checks in your own program, copy `DetectADOS` and `DetectADOX`. Both return with carry set if found, with the version in D (major) and E (minor).

- **Call `DetectADOS` first.** It only reads memory, so it is safe under any DOS, or with none.
- **Call `DetectADOX` only if ADOS was found.** It uses hook 191, and under MasterDOS a hook code above 174 crashes the machine.
- **`DetectADOS` needs the ROM paging and the system variables** to be as BASIC leaves them, so run it before your program takes the machine over. It turns interrupts off while it looks and turns them on again afterwards.

## DirList

It lists the current folder using ADOX's [hook 190](../Docs/Hooks.md#listing-a-folder): each entry's name, then `<DIR>` for a folder, or its type and length. It asks for the types of files on FAT drives too, which come from their `.info` files (a file without one is `CODE`). That is slower for a large folder: set `WithTypes` to 0 for a quicker listing, where FAT files show as `file`.

ADOX has to be loaded, so booting the disk first prints a message asking for it. Then type:

```
OPEN "ADOX"
CALL 32768
```

To list another folder, set the current one first (`DIR = "D:\GAMES"`), or change the name in `Header`. In your own program, check for ADOS and ADOX before calling hook 190, as the example does.

## DirTree

It lists everything on the current drive: the name of each file and folder, with `<DIR>` after the folders. A folder's contents follow it, indented. It goes into disk images too (DSK and MGT files on a FAT drive), marked `<IMAGE>`. To start somewhere else, change `StartPath`, for example to `D:\` or `D:\GAMES\`.

Like DirList, it needs ADOX, so after booting the disk type:

```
OPEN "ADOX"
CALL 32768
```

The listing scrolls without stopping to ask `scroll?`: before each character the program sets the ROM's scroll count (the system variable at &5C8C) to 255.

### How it remembers where it is

Each level of the tree has a frame holding the position hook 190 gave back, the batch of eight records last read, and how far through the batch it is. At a folder, the program adds the name and `\` to the path and starts the next frame. At the end of that folder it goes back a frame, shortens the path again and carries on with the next record. Hook 195 passes the path before each read.

### Carrying on after an error

Normally a failed hook stops the program with a BASIC error. DirTree sets [DVAR 48](../Docs/Hooks.md#getting-errors-back-instead-of-a-basic-error) around each read, so the error comes back to it instead, and puts it back to 0 straight afterwards.

### Limits

- **16 levels** and a path of **255 characters.** A folder or image beyond either is listed by name, followed by "(too deep to list)".
- **Disk images** are files of exactly 800K, whatever their names end in. Other files aren't gone into.
- **Hidden files and folders** aren't listed, as in `DIR`.
- **Anything that can't be read** is reported with its [error number](../Docs/Commands.md#error-messages), and the walk carries on. For example, error 118 is a disk image in too many pieces. A FAT folder with a name over 64 characters can't be entered by the name the record gives, so expect an error for it too.

## DriveList

It prints each drive letter using ADOX's [hook 188](../Docs/Hooks.md#drive-information): the format, size and interface, then the BDOS record and anything else about the drive, such as "read-only" or "mounted". The current drive is in yellow, and the default drive is named at the end. For example:

```
A: SAM 800K floppy
  removable
C: BDOS 98M Atom Lite right master
  record 1 of 126
  removable BDOS-drive
D: FAT16 20M Atom Lite right slave
  removable
Default drive A
```

## DiskInfo

It goes through the devices 0 to 8 (the card and drive slots, as [hook 188](../Docs/Hooks.md#drive-information) numbers them). For each device that is there, it prints the size from ADOX's [hook 184](../Docs/Hooks.md#sectors-by-lba). For a card or hard drive, it then reads sector 0 with hook 186 and prints the partition table, if the sector has one. A device that isn't there gives "No drive", which the example skips, so it turns errors off with DVAR 48 while it asks. For example, with a FAT card in the Atom Lite's right master slot and a BDOS card as its slave:

```
0 Atom Lite right master: 327600 sectors
  Type 06 at 63 size 40960
  Type 83 at 41023 size 8192
  Type 0F at 49215 size 278385
1 Atom Lite right slave: 201600 sectors
  No partition table
7 Floppy 1: 1600 sectors
```

The sizes and sector numbers are in 512 byte sectors. The type is the partition table's byte: 06 is FAT16 and 0F is an extended partition. A BDOS card has no partition table.

It only reads. Hook 185 writes sectors in the same way, but a mistake with it can wipe a card's partitions.
