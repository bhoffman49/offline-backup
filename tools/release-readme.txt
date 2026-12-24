OFFLINE BACKUP
==============

Copies the folders you choose onto USB drives you keep unplugged ("offline"), so a
ransomware attack, a failed disk or a bad mistake on your PC cannot reach them.
Each drive remembers which folders it is for, and the app keeps an archive of
replaced and deleted files and checksums on the drive.

This is a beta. It has been tested well, but on few PCs - keep more than one backup.


WHAT YOU NEED
-------------
- Windows 10 or 11, 64-bit.
- One or more USB drives you can dedicate to backups.


INSTALL
-------
1. Unzip this folder somewhere you can write to, for example
   Documents\OfflineBackup. (Under Program Files works too; the settings then go
   to %APPDATA%\OfflineBackup.)
2. Start OfflineBackup.exe. Its window opens; closing it keeps the program running
   in the tray, by the clock. Add  /tray  to a shortcut to start it in the tray only.

The first time, Windows may say "Windows protected your PC" because the program is
new and has no Microsoft code-signing certificate. Click "More info", then
"Run anyway".


FIRST BACKUP
------------
1. Give a USB drive the name OFFLINE-A: in File Explorer, right-click the drive,
   Rename (or Properties), and type OFFLINE-A. The app only ever writes to drives
   named OFFLINE-A ... OFFLINE-Z - never to any other drive.
2. Plug it in. The window says it is new.
3. Click the Drives tab, type what the drive is for, click Add folder for
   each folder it should back up, then Set up this drive.
4. Click the Backup tab, then Start copy. A preview shows what will be copied
   - click Copy. The progress shows under the list of drives.
5. When it says "safe to unplug", unplug the drive and keep it somewhere else.

Next time, plug the drive in and click Start copy: only what changed is copied,
moved files are moved on the drive, and the preview shows it all first.


GOOD TO KNOW
------------
- Press F1 in the program for the user guide.
- Nothing on the drive changes before you click Copy in the preview.
- Files that would be overwritten or deleted are first kept in the day's archive
  on the drive (ARCHIVE\MMDDYY, e.g. ARCHIVE\112326 for 23 Nov 2026), for 90 days
  (Settings), or less when the drive gets full.
- Restore gets files back: from the newest copy or a day's archive, to where they
  came from or to another folder. A preview comes first, and files already on the
  PC in another version are left alone unless you tick Replace.
- Verify, on the Backup tab, reads every file back and checks it against the
  checksums taken when it was copied. MD5 check checks any .md5 file - each
  backed-up folder has one next to it on the drive, readable by other tools too -
  and .sha1, .sha256, .sfv and other checksum lists.
- Checksum Applet makes a checksum list for any folder, and if you like a small
  checksum.exe next to it that checks the files on any PC, with nothing installed.
- Each drive keeps its own folder list. Untick a folder to stop updating it;
  Remove it to take its copy off the drive (into the archive).
- Settings holds what is the same for every drive: folders for new drives,
  folders never copied, the safety check, how long archives are kept, the log file.
  Changes on the Drives and Settings pages wait until you click Save.
- Encrypted drives: a drive encrypted with VeraCrypt (veracrypt.fr) works like any
  other once VeraCrypt has mounted it and it is named OFFLINE-x. The app never asks
  for the password. After the copy, click Dismount X: (or dismount it in VeraCrypt),
  then unplug. If Windows offers to format the encrypted drive, never click Format.
  More in README.md on the project page.


CHECKING THE SIGNATURE (OPTIONAL)
---------------------------------
OfflineBackup.exe.sig is my OpenPGP signature for OfflineBackup.exe, made with the
Level103 key:
  9946 A07A B26D 38C8 AF26  8A9D 2607 B16E 1EEE 221F
With that public key imported:
  gpg --verify OfflineBackup.exe.sig OfflineBackup.exe
It should say "Good signature from Level103 Communications".


UNINSTALL
---------
Exit it from the tray icon's menu and delete its folder. Your drives and their
backups stay as they are.


LICENSE
-------
MIT - see LICENSE.txt. No warranty.
