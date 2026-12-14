<p align="center">
  <img src="assets/hwp2doc-banner.png" alt="HWP2DOC" width="720">
</p>

<p align="center">
  <b>Convert Hangul documents (HWP, HWPX) to Microsoft Word, and Word documents back to HWPX, on your Mac.</b><br>
  Everything runs on your Mac. Your documents are never uploaded.
</p>

<p align="center">
  <a href="https://github.com/drjcho/HWP2DOC/releases/latest">Download the latest release</a> ·
  <a href="docs/user-guide.md">User guide</a> ·
  <a href="docs/word-to-hwpx.md">Word to HWPX</a> ·
  <a href="docs/troubleshooting.md">Troubleshooting</a> ·
  <a href="docs/building.md">Build from source</a>
</p>

---

## Contents

1. [What HWP2DOC does](#what-hwp2doc-does)
2. [Requirements](#requirements)
3. [Install](#install)
4. [Use the app](#use-the-app)
5. [Use the command line tool](#use-the-command-line-tool)
6. [How faithful is the conversion?](#how-faithful-is-the-conversion)
7. [Fonts](#fonts)
8. [Privacy](#privacy)
9. [Uninstall](#uninstall)
10. [Build from source](#build-from-source)
11. [Project layout](#project-layout)
12. [License](#license)
13. [Contact](#contact)

## What HWP2DOC does

| From | To | How you start it |
| --- | --- | --- |
| HWPX (`.hwpx`, Hangul 2014 and later, KS X 6101 / OWPML) | Word (`.docx`) | Open the file with HWP2DOC |
| HWP 5.0 (`.hwp`, the binary format of Hangul) | Word (`.docx`) | Open the file with HWP2DOC |
| Word (`.docx`) | HWPX (`.hwpx`) | Right click the file in Finder, then **Quick Actions → Convert to HWPX** |

The converted file is saved next to the original with the same name and the
new extension. An existing file is never overwritten: the app writes
`report 2.docx`, `report 3.docx` and so on instead. When the folder of the
original cannot be written to, the file goes to your Downloads folder and
the app tells you so.

Highlights:

* **Page faithful Word output.** When a Hangul file carries the line layout
  Hangul computed, HWP2DOC places every line break, line height and page
  start where Hangul put it, so the Word document has the same pages as the
  Hangul one.
* **Tables, pictures, headers, footers, footnotes, page numbers and
  highlights** are carried over, and Hangul memos become Word comments.
* **Password protected HWPX files** open after you type the password. The
  password is used once and is never stored or logged.
* **Word to HWPX** keeps the text, fonts, sizes, bold, italic, underline,
  colours, alignment, indents, spacing, numbered and bulleted lists, tables
  with merged cells, borders and shading, pictures, page size and margins,
  headers, page numbers and footnotes.
* **A conversion report** lists anything that could not be carried over
  exactly, so nothing is lost silently.
* **A command line tool**, `hwpxconv`, does the same conversions from a
  script.

## Requirements

* macOS 13 Ventura or later, on Apple silicon or Intel (the app is universal).
* Microsoft Word is optional. When it is installed, the Word files use the
  Korean fonts Word ships with (Batang, Dotum, Gulim, Gungsuh), which every
  copy of Word has, so the document looks the same on other Macs and PCs.

## Install

1. Download `HWP2DOC-<version>.dmg` from the
   [releases page](https://github.com/drjcho/HWP2DOC/releases/latest).
2. Open the disk image and drag **HWP2DOC** onto **Applications**, as the
   window shows.
3. The app is not notarized by Apple yet, so macOS stops it the first time:
   1. Double click HWP2DOC in Applications. macOS says *"HWP2DOC.app" Not
      Opened*. Click **Done**, not **Move to Trash**.
   2. Open **System Settings → Privacy & Security**, scroll down to
      **Security** and click **Open Anyway** next to the message about
      HWP2DOC. Confirm with Touch ID or your password.

   macOS asks only once. The disk image has an illustrated
   [Install Guide.pdf](docs/install/Install%20Guide.pdf) in English and
   Korean with every step.
4. Open the app once. On the first launch it shows the license notice and
   offers to install the bundled Nanum fonts (optional).

To check the download, compare its checksum with the `.sha256` file next to
it on the releases page:

```
shasum -a 256 ~/Downloads/HWP2DOC-1.1.0.dmg
```

If the **Convert to HWPX** item does not appear in Finder after the first
launch, refresh the list of services:

```
/System/Library/CoreServices/pbs -update
```

and, if it is still missing, turn it on under **System Settings → Keyboard →
Keyboard Shortcuts → Services → Files and Folders → Convert to HWPX**.

## Use the app

**Hangul to Word.** Double click a `.hwp` or `.hwpx` file and choose
HWP2DOC, or drag the file onto the app icon, or right click the file and
choose **Open With → HWP2DOC**. A progress window appears, then a result
window with **Reveal in Finder**, **Open** and **Details**. Details shows the
conversion report.

To make HWP2DOC the app that opens HWPX files on a double click, open the
app's **Settings** and choose **Make default for HWPX files**.

**Word to Hangul.** Right click one or more `.docx` files in Finder and
choose **Quick Actions → Convert to HWPX** (on some Macs: **Services →
Convert to HWPX**). The HWPX file appears next to each Word file. You can also
drag a `.docx` onto the app icon.

Read the [user guide](docs/user-guide.md) for every window and setting, and
[Word to HWPX](docs/word-to-hwpx.md) for what the reverse conversion keeps.

## Use the command line tool

`hwpxconv` is built with the Swift package (see
[Build from source](#build-from-source)).

```
.build/release/hwpxconv report.hwpx --to docx --out report.docx --report report.json
.build/release/hwpxconv report.hwp --to docx
.build/release/hwpxconv memo.docx --to hwpx --out memo.hwpx
```

| Option | Meaning |
| --- | --- |
| `--to docx` / `--to hwpx` | Output format. A `.docx` input is always written as HWPX. |
| `--out PATH` | Output file. Default: next to the input, new extension. |
| `--report PATH` | Write the conversion report as JSON. |
| `--fonts resolved` / `--fonts original` | Replace missing fonts with installed ones (default), or keep the names of the document. |
| `--fontdir PATH` | A folder of extra fonts to use for this run only. |
| `--memos omit` / `--memos appendix` | For the PDF output: leave the memos out, or list them at the end. |
| `--strict` | Exit with code 2 when anything was lost. |

Exit codes: `0` success, `1` error, `2` something was lost and `--strict`
was given, `3` a password was needed or was wrong. For a protected file the
tool reads the password from the `HWPX_PASSWORD` environment variable or asks
for it without echo; it never takes a password as an argument.

## How faithful is the conversion?

Hangul, Word and Pages each lay text out with their own engine, so a
converted document is never byte for byte the same picture. HWP2DOC gets as
close as it can:

* **Hangul to Word.** Hangul stores the position of every line it drew.
  HWP2DOC writes those line breaks, line heights and page breaks into the
  Word file and measures the fonts so the text fits each line. On two long
  real world reports with many tables, Word on the Mac matched the Hangul
  PDF on about 99 percent of the text lines.
* **Word to Hangul.** Word stores no line layout, so Hangul lays the HWPX
  out again. HWP2DOC converts every measurement (Word's line heights depend
  on the font, Hangul's are a share of the font size) so the lines and pages
  come out where Word put them for the common fonts.
* **Equations** are not converted yet. A visible placeholder marks the place
  and the report lists it. Word equations become their plain text in HWPX.
* **Word comments** are not carried into HWPX.

Details and the list of what each direction keeps are in the
[user guide](docs/user-guide.md#what-is-converted) and
[Word to HWPX](docs/word-to-hwpx.md).

## Fonts

* Hangul documents name fonts such as 함초롬바탕 or 한컴 고딕 that exist only
  where Hangul is installed. HWP2DOC replaces them with a font of the same
  kind: the Korean fonts of Word when Word is installed, otherwise an
  installed font from its font map, and reports each replacement.
* The app bundles the **Nanum Gothic** and **Nanum Myeongjo** fonts (SIL
  Open Font License, see `NOTICE.md`) and offers to install them on the
  first launch, so a Mac without Word still has good Korean fonts.

## Privacy

* Documents are read and written on your Mac. Nothing about a document,
  its name or its path is ever sent anywhere.
* **The release builds on this page make no network request at all.** The
  installation report and the update check are compiled out of them.
* Passwords of protected files are used once and never stored or logged.

The full statement is in [PRIVACY.md](PRIVACY.md).

## Uninstall

Double click **Uninstall HWP2DOC.command** on the disk image, or run the
script from this repository:

```
bash scripts/uninstall.sh
```

It quits the app and removes `HWP2DOC.app`, its settings, caches and saved
state, and the Finder service. Your documents and converted files are never
touched. The Nanum fonts are kept because other apps may use them; remove
them too with:

```
bash scripts/uninstall.sh --fonts
```

See what would be removed without removing anything:

```
bash scripts/uninstall.sh --dry-run
```

## Build from source

You need Xcode 27 or later (the project file uses its JSON project format).

```
git clone https://github.com/drjcho/HWP2DOC.git
cd HWP2DOC
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer scripts/ci.sh
```

That builds the libraries and the command line tool and runs the test suite
(about 780 tests). To build the app and a disk image:

```
scripts/make-dmg.sh
```

The image is written to `dist/`. [docs/building.md](docs/building.md)
explains the build flags, signing and the release process.

## Project layout

| Path | What it is |
| --- | --- |
| `Sources/HwpxKit` | The converter library: ZIP and XML reading, the HWPX and HWP 5.0 readers, the Word reader, the document model, the DOCX, HWPX and HTML writers, the conversion report |
| `Sources/HwpxLayout` | The layout engine (line breaking, pagination, font measurement) used by the PDF path and the tests |
| `Sources/Hwp2docApp` | The logic of the app that is tested without a window: the conversion job, output naming, settings |
| `Sources/hwpxconv` | The command line tool |
| `App/` | The Xcode project and the AppKit code of the app |
| `Fonts/` | The bundled Nanum fonts and their licenses |
| `Tests/` | The test suites and their synthetic fixtures |
| `scripts/` | Build, release and uninstall scripts |
| `docs/` | User and developer documentation |
| `assets/` | The app icon, the logo and the banner |

[docs/architecture.md](docs/architecture.md) explains how the pieces fit
together.

## License

HWP2DOC is **source available**, not open source. It is published under the
PolyForm Strict License 1.0.0 with one additional restriction; see
[LICENSE.md](LICENSE.md).

* Free for personal use by individuals and for the noncommercial
  organizations the license permits.
* Use by or for a company or an educational institution needs a separate
  license. Write to app@academetry.ai.
* Changing and redistributing the software are not permitted, so pull
  requests cannot be accepted. Bug reports are very welcome.

The logo and banner were made for this project. HWP and Hangul are
trademarks of Hancom Inc.; Microsoft Word is a trademark of Microsoft
Corporation. HWP2DOC is not affiliated with either company.

## Contact

* Bugs and questions: [open an issue](https://github.com/drjcho/HWP2DOC/issues).
  If you can, attach a small sample file that shows the problem, with any
  private text removed.
* Licensing: app@academetry.ai
