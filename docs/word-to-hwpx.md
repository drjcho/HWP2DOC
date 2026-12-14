# Word to HWPX

HWP2DOC 1.1 adds the reverse direction: a Word document (`.docx`) becomes a
Hangul document (`.hwpx`) that Hangul, Hancom Docs and other HWPX editors
open.

## How to use it

* **Finder:** right click one or more `.docx` files, choose **Quick Actions
  → Convert to HWPX** (or **Services → Convert to HWPX**).
* **App icon:** drag `.docx` files onto HWP2DOC.
* **Command line:**

```
.build/release/hwpxconv letter.docx --to hwpx --out letter.hwpx
```

The HWPX file is saved next to the Word file and never overwrites an
existing file.

## What is kept

| Word | HWPX |
| --- | --- |
| Paragraph styles, character styles, document defaults, table styles | Resolved into the paragraph and character properties of each paragraph and run, exactly as Word shows them |
| Fonts (including theme fonts) | Same font names; the Korean and Latin fonts of a run are kept apart |
| Size, bold, italic, underline styles, strikeout, colour, highlight, shading, superscript, subscript, character spacing, width scale, raised and lowered text, all caps | Character properties |
| Alignment, left and right indents, first line and hanging indents, space before and after (including "don't add space between paragraphs of the same style") | Paragraph properties |
| Line spacing: single, 1.5, double, multiple, exactly, at least | Converted to Hangul's line spacing. Word's line height depends on the font, Hangul's is a share of the font size, so HWP2DOC uses the line height of each font to compute the share |
| Page breaks, keep with next, keep lines together, widow control | Kept |
| Numbered and bulleted lists | The number or bullet Word shows ("1.", "a)", "가.", "•") is written in front of the paragraph with the indent and tab of the list level |
| Tab stops | Kept |
| Tables | Grid widths, merged cells across columns and rows, borders from the table, its style and each cell, shading, cell margins, vertical alignment, row heights (exact rows keep their height), header rows, alignment and indent of the table, tables inside cells |
| Pictures (PNG, JPEG, GIF, BMP, TIFF, EMF, WMF) | Embedded with their size |
| Page size, orientation, margins, gutter, columns | Section properties; Word's header and footer distances become Hangul's header and footer areas |
| Several sections | Several HWPX sections |
| Headers and footers | Kept; a footer that only shows the page number becomes Hangul's page number at the same place |
| Footnotes | Hangul footnotes |
| Hyperlinks | Their text |
| Fields (date, page) | Their current result |
| Equations | Their plain text |
| Document title, author, subject, keywords | HWPX metadata |

## What is not kept (yet)

* **Comments.** Word comments are left out of the HWPX.
* **Tracked changes.** The document is converted as it reads with the
  changes accepted; deleted text is left out.
* **Text boxes, shapes, SmartArt and charts.** They are left out, and so is
  the text inside a text box.
* **Floating pictures** are placed in line with the text where they are
  anchored.
* **Equations** become text.

## Checking the result

Hangul lays the HWPX out again with its own engine. HWP2DOC was checked by
converting Word files to HWPX, reading the HWPX back with the app's Hangul
reader (which matches Hangul to about 99 percent of the lines on real
reports) and comparing the pages line by line with the original Word file
in Word. Documents in the common fonts (Calibri, Cambria, Times New Roman,
Arial, Malgun Gothic, Batang, Dotum, Gulim) come out with the same lines on
the same pages. With a font HWP2DOC has no measurements for, line heights
are estimated and a long document can drift by a line or two per page.

Please report a document that converts badly, with a sample if you can:
[open an issue](https://github.com/drjcho/HWP2DOC/issues).
