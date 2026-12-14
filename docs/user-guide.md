# HWP2DOC user guide

This guide walks through every window of HWP2DOC and explains what each
conversion keeps. For installing and removing the app see the
[README](../README.md).

## Contents

1. [The first launch](#the-first-launch)
2. [Converting a Hangul file to Word](#converting-a-hangul-file-to-word)
3. [Converting a Word file to HWPX](#converting-a-word-file-to-hwpx)
4. [The result window and the report](#the-result-window-and-the-report)
5. [Password protected files](#password-protected-files)
6. [Settings](#settings)
7. [Where the converted file goes](#where-the-converted-file-goes)
8. [What is converted](#what-is-converted)
9. [Converting many files](#converting-many-files)

## The first launch

The first time HWP2DOC opens it shows two windows:

1. **License and privacy.** A short summary of the license (free for
   personal use and permitted noncommercial organizations; companies and
   educational institutions need a license) and of what the app sends. The
   release builds send nothing. Choose **Accept and continue**.
2. **Set up the fonts.** HWP2DOC carries the Nanum Gothic and Nanum
   Myeongjo fonts. Tick **Install the bundled fonts into your font folder**
   to copy them into `~/Library/Fonts`. A font that is already there is
   left alone. You can run this step again later from Settings.

A file you opened to launch the app is converted right after these windows.

## Converting a Hangul file to Word

Any of these starts a conversion of a `.hwpx` or `.hwp` file:

* Double click the file, if HWP2DOC is the default app for it.
* Right click the file, choose **Open With → HWP2DOC**.
* Drag the file onto the HWP2DOC icon in the Dock or in Applications.

A **Converting** window shows the progress; **Cancel** stops the conversion
and writes nothing. When it is done the **Converted** window appears.

Several files can be dropped at once; they are converted one after another.

## Converting a Word file to HWPX

* Right click one or more `.docx` files in Finder and choose **Quick
  Actions → Convert to HWPX**. On some versions of macOS the item is under
  **Services**.
* Or drag the `.docx` onto the HWP2DOC icon.

The HWPX file is written next to the Word file. Open it in Hangul, Hancom
Docs or any other HWPX editor. [Word to HWPX](word-to-hwpx.md) lists what
the conversion keeps.

If the menu item is missing, see [Troubleshooting](troubleshooting.md#the-convert-to-hwpx-item-is-missing).

## The result window and the report

The **Converted** window shows one line such as

```
Converted. 0 font substitutions, 1 losses.
```

and the path of the new file, with three buttons:

| Button | What it does |
| --- | --- |
| Reveal in Finder | Shows the new file in a Finder window |
| Open | Opens the new file with the default app for its type |
| Details | Shows the conversion report |

The report starts with counts (paragraphs, runs, characters, tables, cells,
merged cells, pictures, memos, highlights). Then come the entries:

* **loss**: something could not be carried over and is marked in the
  output, for example an equation.
* **warning**: an approximation, for example a font replaced by another.
* One summary line for markup that this version does not read, mostly
  editor settings that do not change how the document looks.

A report with a loss opens on its own, so a loss is never silent.

## Password protected files

When a HWPX file is protected, the app asks for the password. A wrong
password asks again. The password is passed to the reader once and is not
stored, logged or written to the report. The converted Word file is **not**
password protected; the result window says so.

HWP 5.0 files with a distribution lock (배포용 문서) cannot be converted.

## Settings

Open **HWP2DOC → Settings** from the menu bar.

| Setting | What it does |
| --- | --- |
| Remembered output | When the app offers more than one output format, it can remember your choice. **Forget the choice** clears it. Holding Option while opening a file shows the choice again. |
| Make default for HWPX files | Makes HWP2DOC open `.hwpx` files on a double click. macOS asks you to confirm. |
| Memos in the PDF | For builds with the PDF output: leave memos out or list them at the end. |
| Set up the fonts again | Shows the font setup window of the first launch. |
| Privacy | Shows the notice of the first launch again and opens the privacy document. |

## Where the converted file goes

* Next to the original, with the same name and the new extension.
* If that name is taken, `name 2.docx`, `name 3.docx` and so on. An existing
  file is never overwritten.
* If the folder of the original cannot be written to (a read only disk, a
  shared folder), the file goes to your **Downloads** folder and the result
  window says so.

## What is converted

### Hangul (HWPX, HWP 5.0) to Word

| Kept | Notes |
| --- | --- |
| Text, character formats | Font, size, bold, italic, underline, strikeout, colour, character spacing and width, superscript and subscript |
| Paragraph formats | Alignment, indents, hanging indents, spacing, line spacing, keep together rules |
| The page layout of Hangul | Line breaks, line heights and page breaks follow the layout Hangul saved in the file |
| Tables | Merged cells, borders, shading, cell margins, row heights, tables inside tables, captions |
| Pictures | Size, cropping and position; captions |
| Headers, footers, page numbers | Page numbers become a Word page number field |
| Footnotes and endnotes | As Word footnotes and endnotes |
| Highlights (형광펜) | As Word highlighting |
| Memos (메모) | As Word comments |
| Bullets and outline numbers | As the text Hangul shows |
| Equations | Not yet: a visible placeholder and a loss entry in the report |

### Word to HWPX

See [Word to HWPX](word-to-hwpx.md).

## Converting many files

* Drop a whole selection of files on the app icon; they are converted in
  turn.
* For scripts and folders of files, use the command line tool:

```
for f in ~/Documents/reports/*.hwpx; do .build/release/hwpxconv "$f" --to docx; done
```
