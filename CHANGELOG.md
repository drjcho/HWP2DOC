# Changelog

## 1.1.0 (build 2), December 2026

### New

* **Word to HWPX.** Right click a `.docx` in Finder and choose **Convert to
  HWPX**, or drag it onto the app. `hwpxconv` converts a `.docx` too. See
  [docs/word-to-hwpx.md](docs/word-to-hwpx.md).
* A new app icon: a 태극 in the two blues of Hangul and Word, with a ㅎ and
  text lines.
* The disk image opens as an install window that shows where to drag the
  app, and holds an illustrated install guide in English and Korean.
* `scripts/uninstall.sh` and `scripts/make-dmg.sh`.

### Improved

* Hangul headers and footers written inside the section are now read.
* ZIP files written with data descriptors (Google Docs, some other tools)
  now open.
* Tables with cells merged over rows keep their row heights.
* The report window sums up skipped editor settings in one line instead of
  listing each one.
* Word output on the Mac: exact table rows no longer grow by the bottom cell
  margin, cell borders that Hangul shares between neighbouring cells are
  drawn, and the spaces of Dotum, Gulim and Batang are measured correctly.
* When Microsoft Word is installed, the Word files use Word's own Korean
  fonts, so they look the same on every Mac and PC with Word.

## 1.0.0 (build 1), December 2026

* First release: HWPX and HWP 5.0 to Word with the page layout of Hangul,
  password protected HWPX files, the conversion report, the bundled Nanum
  fonts and the `hwpxconv` command line tool.
