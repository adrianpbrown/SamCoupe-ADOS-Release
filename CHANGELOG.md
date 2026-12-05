# Changelog

All notable changes to ADOS for the SAM Coupé.

## 1.5 (5 December 2026)

A new `ADOS-1.5.mgt` disk, `ADOS-1.5.bin`, and ADOX 1.1 (`ADOX-1.5.bin`) with its commands in `C`. `DVAR 7` is now 65. ADOX must come from the same release as ADOS, so update both.

### Added

- **`.name`** (ADOX): BDOS 1.5's decimal point command. It loads and runs a CODE file from the BDOS command record, set with `DPOKE DVAR 32,n`.
- **Hook 187** (ADOX): a BDOS drive's named records, the list `RECORD` prints, for machine code.
- **Hooks 184-186** (ADOX): read and write any sector of a card, hard drive or floppy by its number from the start of the device, and give the device's size. See Docs/Hooks.md, and the new DiskInfo example.
- **`TYPE name$,width`** shows fixed length lines, as Tasword, Outwrite and SAM Prime store them.

### Changed

- **COPY copies FAT files of any size**, up to FAT's 4 GB. Files saved to FAT can be over 32 MB, and COPY's percentage is right for big files (over about 1.6 GB it reaches 99% early).
- **LOAD of a FAT file of 4 MB or more** gives error 82, "No memory", instead of loading part of it. COPY and the stream hooks still read it.
- **`ERASE DIR` is now part of ADOX**, to make room in ADOS. Without ADOX it gives "Not understood".
- **Hook 190 with types** (bit 7 of A) is much quicker on folders of files saved by ADOS.
- **`DIR "D:\GAMES"`** lists what is in a FAT folder, as `DIR "D:\GAMES\"` does, when the name has no wildcards.
- **`TYPE`** shows files of any length (before, up to about 11.5K).
- **MAKEBOOT** gives the card's ADOS the border flash, drive at boot and drive timeout of the ADOS it runs under, so settings made with DEFAULTS on the boot disk carry over to the card.
- **FAT names:** the SAM's `£` and `©` are saved as the PC's £ and ©, and read back. Other accented PC letters show as `?`.

### Fixed

- **COPY of a FAT file of 4 MB or more** was cut short with no error.
- **`DEF KEYCODE n:` with a DOS command in its statements** no longer crashes.

## 1.4 (28 November 2026)

A new `ADOS-1.4.mgt` disk, `ADOS-1.4.bin`, and the ADOX extension (`ADOX-1.4.bin`) with its commands in `C`. `DVAR 7` is now 64.

### Added

- **ADOX, an optional extension.** `OPEN "ADOX"` loads it and `CLOSE` removes it. It can also load as ADOS boots. Without it, ADOS is as before.
- **`DIR #s`** lists to a stream, such as the printer (ADOX).
- **Commands from the `C` folder** (ADOX): `CD`, `TYPE` and `UNZIP` are included, and you can write your own; see Docs/Writing Commands.md.
- **Hooks for machine code** (ADOX): 188 (the drives), 189 (make a directory), 190 (list a folder) and 191 (ADOX's version).
- **DEFAULTS**, a utility that sets the border flash, the drive at boot, loading ADOX at boot and the drive timeout.
- **MAKEBOOT** asks whether the card should load ADOX, and can make its `C` folder and copy ADOX and the commands there.
- **SYMBOL + Z** types `RECORD`, as in BDOS.

### Changed

- **Trinity cards** are set up, sized and laid out as BDOS 15t beta 6 does it. On a card set up with beta 5 the records may not be found, mainly on cards with 1024-byte blocks (typically 2GB). Not yet tested on a Trinity.

### Fixed

- **Files over 512K on SAM disks** now list, copy and save at their full length.
- **Execute addresses in `.info` files** on FAT drives are now correct. Files saved with 1.3 may hold an address 16384 too high in the plain execute address item.
- **Trinity MMC and standard SD cards** are sized correctly, so their BDOS records read properly.

## 1.3b (26 November 2026)

A new `ADOS-1.3.mgt` disk and `ADOS-1.3.bin`. `DVAR 7` is still 63. If you use a floppy drive or a Gotek, download it again.

### Fixed

- **Floppy disks and Goteks no longer fail with `85 Disk error`.** On a real SAM, `DIR`, `LOAD` and booting ADOS from floppy could stall for many seconds, retrying the same sector (the border stays on one colour), and then stop with error 85. ADOS was too slow taking each byte from the disk controller, so the controller reported lost data. The sector transfer is now as quick as MasterDOS's. SimCoupe doesn't time this, so the fault only showed on real hardware.
- **Booting from floppy recovers from a bad read sooner.** After resetting the head, the boot loader now waits for it to finish before seeking again.

## 1.3a (25 November 2026)

A new `ADOS-1.3.mgt` disk. ADOS itself is the same as in 1.3 (`DVAR 7` is still 63, and `ADOS-1.3.bin` is unchanged). If you downloaded the 1.3 disk, download it again.

### Fixed

- **BDOS2FAT and MAKEBOOT now wait for key presses.** They went on without one, so they stopped at their first question and returned to BASIC with the screen cleared.
- **Messages can be read before the utilities return to BASIC.** Both now ask for a key first.
- **MAKEBOOT's final message starts on a fresh screen**, so it isn't cleared part way through.

### Changed

- **The utilities start as soon as they load:** `CLEAR 32767: LOAD "BDOS2FAT" CODE` or `CLEAR 32767: LOAD "MAKEBOOT" CODE`. No `CALL` is needed.
- **The boot file on the disk is now named `ADOS`**, not `main.O`.

## 1.3 (25 November 2026)

### Added

- **ADOS can boot from an Atom Lite card**, with no floppy disk, using the Atom Lite boot ROM (AL BOOT ROM). On a BDOS card, hold B while resetting to boot BDOS instead. A card boot shows no start-up screen. Tested in SimCoupe, not yet on real hardware.
- **MAKEBOOT** sets a card up for this, on the SAM itself: FAT cards with free sectors before the partition or in their reserved area, and AL-BDOS cards with a record that has never been formatted. It is on the ADOS disk; see Docs/Utilities.md.
- **BDOS2FAT** turns a BDOS drive into a FAT32 drive, on the SAM itself, with every record that holds files as an 800K disk image. It is on the ADOS disk; see Docs/Utilities.md.
- **`LOAD n`** loads a file by its number in the `DIR` listing, on SAM disks, BDOS records and disk images.

### Fixed

- **Loads that carry on after one header now work**, such as a SCREEN$ and its palette.
- **Hook 129 works when IX points at the caller's own memory** (&8000 and above).
- **`RECORD` no longer shows `?` after record names.** AL-BDOS ends a name with 0 bytes rather than spaces, and ADOS printed them. A name now ends at its first 0 byte.

## 1.2 (25 November 2026)

### Fixed

- **Atom Lite cards formatted by AL-BDOS 2.x are now found as BDOS cards.** AL-BDOS 2.x puts a PC-style FAT16 boot sector on sector 0 of the card, so that a PC sees a normal card. ADOS 1.1 took these cards for a small FAT16 drive, and the records could not be reached. ADOS now recognises the AL-BDOS boot sector. It also checks that a FAT drive really has a FAT, so a card whose boot sector has been renamed is still found as BDOS.

## 1.1 (24 November 2026)

First public release.

- One DOS for floppy drives, the Atom Classic and Atom Lite IDE interfaces, and the Trinity SD card interface.
- BDOS records and PC FAT16 / FAT32 cards and drives, each with its own drive letter from C:.
- Reads and writes MasterDOS disks, including subdirectories and date stamps.
- Files dated from an Atom Lite, SAMBUS or Dallas clock.
- BDOS programs work as under BDOS: BDOS's DVARs, `D2:` for the BDOS card, and BDOS's record and sector hooks.
- Streams (hooks 158, 159, 161 and 192–194) and a direct entry (`CALL &8209`) for programs that have taken the machine over.
- Hook 195 gives a long name (up to 255 characters, with a drive and path) to the next hook that reads a header.

See `Docs/ADOS User Manual.html` for the full details.
