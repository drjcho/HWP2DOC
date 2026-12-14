# Architecture

HWP2DOC is a Swift package with three libraries and a command line tool,
plus an AppKit app in an Xcode project that uses the package.

```
            ┌──────────────┐          ┌──────────────┐
 .hwpx ───▶ │ HWPX reader  │──┐    ┌─▶│ DOCX writer  │───▶ .docx
 .hwp  ───▶ │ HWP 5 reader │──┼─▶ Document model ─┤             │
 .docx ───▶ │ Word reader  │──┘    └─▶│ HWPX writer  │───▶ .hwpx
            └──────────────┘          │ HTML writer  │───▶ preview
                                      └──────────────┘
```

Every reader fills one document model and every writer reads it, so each
new reader or writer works with all the others.

## The libraries

### HwpxKit (`Sources/HwpxKit`)

The converter. It touches no network and reads nothing but its input and its
own resources.

| Folder | What it holds |
| --- | --- |
| `Zip` | A ZIP reader and writer with CRC checks, limits against hostile archives (entry count and sizes) and support for data descriptors |
| `Crypto` | The decryption of password protected HWPX packages (PBKDF2 and AES with CommonCrypto) |
| `Reader` | The HWPX reader: the package manifest, the header part (fonts, border fills, character, paragraph and tab properties, numbering, bullets, styles) and the section parts (paragraphs, runs, tables, pictures, notes, memos, fields, headers and footers, the saved line layout) |
| `Hwp5` | The HWP 5.0 reader: the compound file, the record stream, DocInfo and BodyText, decoded into the same model |
| `DocxRead` | The Word reader: the style cascade (defaults, table style, paragraph style, character style, direct formatting), numbering, tables, pictures, sections, headers, footers, footnotes, comments |
| `Model` | The document model: sections, blocks, paragraphs, runs, tables, pictures, notes, and the shared definitions of the document |
| `Docx` | The DOCX writer. In the fixed layout mode it reproduces the line layout Hangul saved: forced line breaks, exact line pitch, raised text, measured font widths, page starts, exact table rows |
| `HwpxWrite` | The HWPX writer: the OWPML package (`mimetype`, `version.xml`, `Contents/header.xml`, `Contents/sectionN.xml`, `BinData`, `META-INF`, `content.hpf`) |
| `Html` | A simple HTML preview writer |
| `Fonts` | The font map and the resolver that picks an installed face for a font a document names |
| `Report` | The conversion report: counts, warnings, losses, and the check that every paragraph, run and character of the input reached the output |

### HwpxLayout (`Sources/HwpxLayout`)

A layout engine (line breaking, pagination, table rows, font measurement
with Core Text) used by the PDF path and by the tests of the fixed layout.
It also lists the fonts installed on the Mac.

### Hwp2docApp (`Sources/Hwp2docApp`)

The logic of the app that does not need a window, so it can be tested: the
conversion job, output naming, the choice of output format, settings, the
check for the default app of a type, font setup.

### hwpxconv (`Sources/hwpxconv`)

The command line tool.

## The app (`App/`)

AppKit code: the app delegate (opening files, the Finder service), the
panels (progress, result, password, choice, first launch), the settings
window and the menu. Each conversion runs on a background task; a cancelled
conversion writes nothing.

## How the fixed layout works

A HWPX paragraph stores, for each line Hangul drew, where the line starts
in the text, its vertical position, its height, the space below it and its
width. The DOCX writer uses that to:

1. Break each paragraph exactly where Hangul broke it.
2. Give each line its exact pitch and move it to its vertical position.
3. Measure the text of each line with the metrics of the font Word will use
   and scale the character width slightly when the line would not fit.
4. Start each page where Hangul started it.
5. Give table rows their exact height and place cell content where Hangul
   placed it.

## How Word to HWPX works

The Word reader resolves every format the way Word shows it, then writes
the result as explicit HWPX properties, so Hangul does not need Word's
style rules. Measurements are converted where the two programs differ:

* Lengths: a twip is 5 HWP units, a point is 100.
* Line spacing: Word's single line is the height of the font (ascent,
  descent and gap); Hangul's percent is a share of the font size. HWP2DOC
  multiplies by the line height of the font.
* Page margins: Word measures the body from the page edge and draws the
  header at its own distance; Hangul puts a header area between the top
  margin and the body.
* Lists: the number Word shows is written as text with the hanging indent
  of the list level.

## Tests

About 780 tests in three suites:

* `HwpxKitTests`: readers, writers, ZIP, crypto, the report, golden DOCX
  files, the Word to HWPX round trip.
* `HwpxLayoutTests`: the layout engine and the fixed layout writer.
* `Hwp2docAppTests`: the conversion job, naming, settings, the command line
  tool.

The fixtures are synthetic. No real document is part of the repository.
