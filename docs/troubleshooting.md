# Troubleshooting

## "HWP2DOC cannot be opened because the developer cannot be verified"

The app is signed but not yet notarized by Apple. Since macOS 15 the right
click **Open** shortcut no longer gets past this. Instead:

1. Double click HWP2DOC in Applications and click **Done** in the message.
   Do not click **Move to Trash**; it is the default button, so do not press
   Return either.
2. Open **System Settings → Privacy & Security**, scroll to **Security** and
   click **Open Anyway** next to the message about HWP2DOC. Confirm with
   Touch ID or your password. macOS remembers the choice.

The steps with pictures are in
[Install Guide.pdf](install/Install%20Guide.pdf). If you moved the app to
the Trash by mistake, drag it from the disk image to Applications again.

You can also remove the quarantine mark yourself:

```
xattr -dr com.apple.quarantine /Applications/HWP2DOC.app
```

## The "Convert to HWPX" item is missing

1. Open HWP2DOC once from Applications, so macOS registers its service.
2. Refresh the services list:

```
/System/Library/CoreServices/pbs -update
```

3. Open **System Settings → Keyboard → Keyboard Shortcuts → Services →
   Files and Folders** and make sure **Convert to HWPX** is ticked.
4. In Finder, right click a `.docx` file; the item is under **Quick
   Actions** or **Services**.

## Word says the file has unreadable content, or opens it as plain text

Make sure you are running the current version: select HWP2DOC.app in
Applications and choose **File → Get Info**; the version is shown there.
Old copies of the app may still be on the Mac; remove them with
the uninstall script and install the current release:

```
bash scripts/uninstall.sh
```

If the problem stays, please open an issue with the file (or a copy with
the private text removed).

## The text in Word uses a different font

Hangul fonts such as 함초롬바탕 are replaced, because Word does not have
them. With Word installed, HWP2DOC uses Word's own Korean fonts (Batang,
Dotum, Gulim, Gungsuh). Without Word it uses an installed font from its font
map; install the bundled Nanum fonts from **Settings → Set up the fonts
again** for good results. The report lists every replacement.

## Pages and LibreOffice show the Word file differently from Word

The Word files name the Korean fonts that come with Microsoft Word. Pages
and LibreOffice do not have them and use the nearest font they have, so
lines can break in other places. Word on the Mac and on Windows shows the
layout as intended.

## The report lists "loss" entries

A loss is something the converter could not carry over, such as an
equation. The place is marked in the output. Everything else in the
document is converted.

## The converted file went to Downloads

The folder of the original could not be written to (a read only disk, a
network share, a folder of another user). The result window says when this
happens.

## A password protected file does not open

Type the password exactly; HWPX passwords are case sensitive. HWP 5.0 files
locked for distribution (배포용 문서) cannot be converted.

## Removing the app completely

```
bash scripts/uninstall.sh --fonts
```

removes the app, its settings and caches, the Finder service and the
Nanum fonts it installed. Add `--dry-run` first to see the list.
