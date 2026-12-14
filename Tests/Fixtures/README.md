# Synthetic fixtures

The synthetic fixtures and the golden files of the tests.

Everything in this folder is **synthetic**: a fixture is built from the column
layout of the format, never copied from the confidential reference sample. No
part of the reference sample enters this repository or its history.

The reference sample and the reference PDF are read from environment variables
(`HWP2DOC_SAMPLE`, `HWP2DOC_REFERENCE_PDF`) at test time and never committed.
The reader uses `HWPX_SAMPLE` for the same sample.

## The parts

`parts/` holds the fixtures as hand written XML, one part per feature. A test
assembles them into a package at run time with the project's own ZIP writer,
so a fixture stays readable in a diff.

`parts/header.xml` is the header part every body part is read against.
`parts/header0.xml` and `parts/footer0.xml` are the header and the footer
that `notes-and-header-footer.xml` names. It
carries the fonts of every script, a border fill with every border style, the
character and paragraph properties of every line spacing type, the tab
definitions, a numbering, the bullets and the styles.

| Part | The feature it carries |
| --- | --- |
| `basic.xml` | Paragraphs, a tab, a line break and the cached line segments. |
| `bullet.xml` | A paragraph with a bullet, and the private use code point. |
| `caption.xml` | A caption above a table and a caption below it. |
| `content.hpf` | The manifest of a package: the parts under their identifiers, and the spine. |
| `deep-nesting.xml` | XML that nests deeper than the reader accepts. |
| `empty-runs.xml` | An empty run, an empty text and a run of spaces. |
| `highlight.xml` | A mark pen highlight and a shaded character property. |
| `highlight-inside-text.xml` | A mark pen inside a text element, splitting its text. |
| `hyperlink.xml` | A hyperlink. |
| `landscape.xml` | A page with `landscape="NARROWLY"` and a switch with both branches. |
| `line-spacing.xml` | One paragraph for every line spacing type. |
| `memo.xml` | A memo field with an author, a date and a time. |
| `notes-and-header-footer.xml` | A section with a header, a footer, a footnote and an endnote. |
| `page-break.xml` | A paragraph that starts a new page. |
| `picture-equation.xml` | A picture and an equation, which the reader cannot model. |
| `picture-ref.xml` | A picture that names its image with `hc:img` and `binaryItemIDRef`. |
| `renamed-prefix.xml` | `basic.xml` with the paragraph namespace bound to `zz`. |
| `switch-default-only.xml` | A page whose switch holds only the default branch. |
| `table-header.xml` | A table with a header row and a border fill on the table and on its cells. |
| `table-merged.xml` | A cell merged across columns and a cell merged down rows. |
| `table-nested.xml` | A table inside a cell. |
| `table-pagebreak.xml` | A table whose second row starts a new page. |
| `table-wide.xml` | A table of twenty one columns and three rows. |
| `unknown-attribute.xml` | An attribute the reader does not know. |
| `unknown-element.xml` | An element the reader does not know. |
| `unknown-subtree.xml` | An unknown element with a known element inside it. |

Each fixture is named after the format rule it confirms.

<<<<<<< HEAD
## The golden files

`Golden/` holds the DOCX the writer produces for each fixture, one file per
fixture. The test compares the bytes, so a change in the writer shows up as
a difference and not as a silent update.

The files are written only by the flag of the command line tool:

```
swift run hwpxconv --regenerate
```

The fixture that nests too deeply has no golden file: the reader refuses it
with a typed error, so there is no DOCX to keep.

## The golden HTML files

`golden/` holds the HTML the writer produced for each fixture, one file per
fixture. They are the record of what the writer does, and a test compares
every run against them.

The files are regenerated only with a deliberate flag, so a change in the
writer has to be accepted on purpose:

```
HWP2DOC_UPDATE_GOLDEN=1 swift test --filter HtmlGoldenTests
```

Without the flag the test fails when the output and the file differ. A
golden file with an embedded image has to be regenerated again when the
reader changes the identifier of a binary item.
