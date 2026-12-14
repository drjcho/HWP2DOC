# What the reader handles and what it skips

This is the list of the elements of the HWPX format the reader handles,
and of the ones it skips. It is generated from the tables of the reader
itself, so it is the truth of the code and not a copy of it. The test
`ReaderCoverageDocumentTests` writes this file and compares it with the
one in the repository, so a change in the reader that is not
in this list fails the build.

An element the reader does not know is recorded once per distinct name,
with a count of how many times it occurred, the part it was found in and
the path inside the part. Its subtree is skipped whole. An attribute the
reader does not know on an element it knows is recorded the same way and
ignored. Neither is a failure: the read goes on.

## The elements the reader handles

The reader matches an element on its namespace URI and its local name,
never on its prefix, so a file that renames the prefix of a namespace
reads the same. The prefix in the list is the one the files of
the format use.

### The header part (`hh`)

| Element | What the reader takes from it |
|---|---|
| `hh:align` | The reader knows the element and reads it as part of the tree. |
| `hh:author` | The author of the document. |
| `hh:autoSpacing` | The reader knows the element and reads it as part of the tree. |
| `hh:backSlash` | The reader knows the element and reads it as part of the tree. |
| `hh:beginNum` | The numbers the notes start at. |
| `hh:bold` | The reader knows the element and reads it as part of the tree. |
| `hh:border` | The reader knows the element and reads it as part of the tree. |
| `hh:borderFill` | One fill of a border: its color, its image and the shape of the border. |
| `hh:borderFills` | The reader knows the element and reads it as part of the tree. |
| `hh:borderfills` | The list of the fills of the borders. |
| `hh:bottom` | One side of a fill: its color, its width and the kind of its border. |
| `hh:bottomBorder` | The reader knows the element and reads it as part of the tree. |
| `hh:breakSetting` | The reader knows the element and reads it as part of the tree. |
| `hh:bullet` | One bullet: its text and its font. |
| `hh:bullets` | The list of the bullets. |
| `hh:cellMargin` | The margin of a cell. |
| `hh:charPr` | One set of character properties: the font of each script, the size, the weight, the color and the spacing. |
| `hh:charProperties` | The list of the character properties. |
| `hh:checkbox` | A check box. Nothing is read from it. |
| `hh:compatibleDocument` | The compatible document. Nothing is read from it. |
| `hh:conveyorToDocInfo` | The document the format sent the document to. Nothing is read from it. |
| `hh:creationDate` | The date the document was made. |
| `hh:curveSegment` | The reader knows the element and reads it as part of the tree. |
| `hh:curvesegment` | The reader knows the element and reads it as part of the tree. |
| `hh:diagonal` | The reader knows the element and reads it as part of the tree. |
| `hh:distributeDocInfo` | The distribution of the document. Nothing is read from it. |
| `hh:docInfo` | The information of the document. Nothing is read from it. |
| `hh:dropCap` | A drop cap. Nothing is read from it. |
| `hh:editConfig` | The configuration of the editing. Nothing is read from it. |
| `hh:embeddedFont` | One embedded font. Nothing is read from it. |
| `hh:embeddedFontList` | The fonts the document embeds. Nothing is read from it. |
| `hh:emboss` | The reader knows the element and reads it as part of the tree. |
| `hh:endNotePr` | The properties of the endnotes. |
| `hh:engrave` | The reader knows the element and reads it as part of the tree. |
| `hh:equation` | An equation of the header. Nothing is read from it. |
| `hc:fillBrush` | The reader knows the element and reads it as part of the tree. |
| `hh:font` | The scripts of a font. |
| `hh:fontRef` | The reader knows the element and reads it as part of the tree. |
| `hh:fontScripts` | The scripts of a font. Nothing is read from it. |
| `hh:fontface` | One font of the document: its name, its type and its scripts. |
| `hh:fontfaces` | The list of the fonts of the document. |
| `hh:fontname` | The name of a font, in the language of the font. |
| `hh:footNotePr` | The properties of the footnotes. |
| `hh:forbiddenWordList` | The forbidden word list. Nothing is read from it. |
| `hh:form` | A form control. Nothing is read from it. |
| `hh:head` | The header of the document: the styles, the fonts and the properties. |
| `hh:heading` | The reader knows the element and reads it as part of the tree. |
| `hh:horizontal` | One side of a fill: its color, its width and the kind of its border. |
| `hh:imgRect` | The rectangle of a picture. |
| `hc:intent` | The reader knows the element and reads it as part of the tree. |
| `hh:italic` | The reader knows the element and reads it as part of the tree. |
| `hh:keywords` | The keywords of the document. |
| `hh:lastPrintedDate` | The date the document was printed. |
| `hh:layoutCompatibility` | The layout compatibility. Nothing is read from it. |
| `hc:left` | One side of a fill: its color, its width and the kind of its border. |
| `hh:left` | One side of a fill: its color, its width and the kind of its border. |
| `hh:leftBorder` | The reader knows the element and reads it as part of the tree. |
| `hh:level` | One level of a numbering definition: its text, its indent and its margin. |
| `hh:lineSpacing` | The line spacing of a paragraph. |
| `hh:margin` | The margins of a paragraph or of a section. |
| `hh:memoryRecordList` | The memory records. Nothing is read from it. |
| `hh:modificationDate` | The date the document was changed. |
| `hc:next` | The reader knows the element and reads it as part of the tree. |
| `hh:numbering` | One numbering definition: its id and its start. |
| `hh:numberings` | The list of the numbering definitions. |
| `hh:offset` | The reader knows the element and reads it as part of the tree. |
| `hh:outline` | The reader knows the element and reads it as part of the tree. |
| `hh:paraHead` | The reader knows the element and reads it as part of the tree. |
| `hh:paraPr` | One set of paragraph properties: the alignment, the indents, the spacing and the line spacing. |
| `hh:paraProperties` | The list of the paragraph properties. |
| `hh:placeHolder` | The placeholder of the document. Nothing is read from it. |
| `hc:prev` | The reader knows the element and reads it as part of the tree. |
| `hh:ratio` | The reader knows the element and reads it as part of the tree. |
| `hh:rect` | The rectangle of a drawing. |
| `hh:refList` | The list of the references. Nothing is read from it. |
| `hh:relSz` | The reader knows the element and reads it as part of the tree. |
| `hh:revisionNumber` | The number of the revision of the document. |
| `hc:right` | One side of a fill: its color, its width and the kind of its border. |
| `hh:right` | One side of a fill: its color, its width and the kind of its border. |
| `hh:rightBorder` | The reader knows the element and reads it as part of the tree. |
| `hh:secPr` | The properties of the section: the page size, its orientation and its margins. |
| `hh:shadow` | The reader knows the element and reads it as part of the tree. |
| `hh:slash` | The shape of a slash of a fill. |
| `hh:spacing` | The reader knows the element and reads it as part of the tree. |
| `hh:strikeout` | The reader knows the element and reads it as part of the tree. |
| `hh:style` | One style: its name, its type, and the properties it points at. |
| `hh:styles` | The list of the styles of the document. |
| `hh:subject` | The subject of the document. |
| `hh:subscript` | The reader knows the element and reads it as part of the tree. |
| `hh:substFont` | The reader knows the element and reads it as part of the tree. |
| `hh:summary` | The summary of the document. Nothing is read from it. |
| `hh:supscript` | The reader knows the element and reads it as part of the tree. |
| `hh:tab` | One tab stop of a set. |
| `hh:tabDef` | One tab stop: its position and its kind. |
| `hh:tabItem` | The reader knows the element and reads it as part of the tree. |
| `hh:tabPr` | The reader knows the element and reads it as part of the tree. |
| `hh:tabProperties` | The list of the tab stops. |
| `hh:textWrap` | The wrap of a drawing. Nothing is read from it. |
| `hh:title` | The title of the document. |
| `hh:top` | One side of a fill: its color, its width and the kind of its border. |
| `hh:topBorder` | The reader knows the element and reads it as part of the tree. |
| `hh:totalPageCount` | The number of the pages the document declares. It is not read. |
| `hh:typeInfo` | The reader knows the element and reads it as part of the tree. |
| `hh:underline` | The reader knows the element and reads it as part of the tree. |
| `hh:vertical` | One side of a fill: its color, its width and the kind of its border. |
| `hc:winBrush` | The reader knows the element and reads it as part of the tree. |

### The body parts (`hp`)

| Element | What the reader takes from it |
|---|---|
| `hp:autoNum` | The reader knows the element and reads it as part of the tree. |
| `hp:background` | The background of a section. |
| `hp:bookmark` | A bookmark. Nothing is read from it. |
| `hp:booleanParam` | The reader knows the element and reads it as part of the tree. |
| `hp:borderFill` | The fill of a border. |
| `hp:bottom` | The bottom margin of a table. |
| `hp:caption` | The caption of a table, with the side it sits on. |
| `hp:case` | One case of the switch. |
| `hp:cellAddr` | The address of a cell. |
| `hp:cellList` | The list of the cells of a row. |
| `hp:cellMargin` | The margin of a cell. |
| `hp:cellSpan` | The span of a cell, which is the merge. |
| `hp:cellSz` | The size of a cell. |
| `hp:colPr` | The reader knows the element and reads it as part of the tree. |
| `hp:columnPr` | The columns of a section. |
| `hp:ctrl` | A control of the format. The controls of the page number and of the header are read. |
| `hp:curSz` | The reader knows the element and reads it as part of the tree. |
| `hp:default` | The default case of the switch. |
| `hp:endNote` | An endnote, with its number. |
| `hp:endNotePr` | The properties of the endnotes. |
| `hp:equation` | An equation. It is read as an unsupported object. |
| `hp:fieldBegin` | The start of a field. |
| `hp:fieldEnd` | The end of a field. |
| `hp:floatParam` | The reader knows the element and reads it as part of the tree. |
| `hp:footNote` | A footnote, with its number. |
| `hp:footNotePr` | The properties of the footnotes. |
| `hp:footer` | The reader knows the element and reads it as part of the tree. |
| `hp:grid` | The grid of a drawing. |
| `hp:header` | The reader knows the element and reads it as part of the tree. |
| `hp:hiddenText` | Hidden text. Nothing is read from it. |
| `hp:highlight` | A highlight, with its color. |
| `hp:hyperlink` | A link, with its address. |
| `hp:imgClip` | The reader knows the element and reads it as part of the tree. |
| `hp:imgDim` | The reader knows the element and reads it as part of the tree. |
| `hp:imgRect` | The rectangle of a picture. |
| `hp:inMargin` | The inner margin of a table. |
| `hp:integerParam` | The reader knows the element and reads it as part of the tree. |
| `hp:lef` | The left margin of a table. |
| `hp:lineBreak` | A break of the line. |
| `hp:lineseg` | One segment of a line: the position of the text and its size. |
| `hp:linesegarray` | The segments of the lines of a paragraph. |
| `hp:margin` | The margins of a paragraph or of a section. |
| `hp:markpenBegin` | The start of a marked region, with its color. |
| `hp:markpenEnd` | The end of a marked region. |
| `hp:memo` | A memo, with its author, its date and its text. |
| `hp:newNum` | The reader knows the element and reads it as part of the tree. |
| `hp:offset` | The offset of a field. Nothing is read from it. |
| `hp:orgSz` | The reader knows the element and reads it as part of the tree. |
| `hp:outMargin` | The outer margin of a table. |
| `hp:p` | One paragraph: its style and its properties. |
| `hp:pageNum` | The reader knows the element and reads it as part of the tree. |
| `hp:pagePr` | The setup of the page: its size, its orientation and its margins. |
| `hp:parameters` | The reader knows the element and reads it as part of the tree. |
| `hp:pic` | One picture: its size and the binary item it shows. |
| `hp:pos` | The reader knows the element and reads it as part of the tree. |
| `hp:rect` | The rectangle of a drawing. |
| `hp:right` | The right margin of a table. |
| `hp:run` | One run of text: the character properties it points at. |
| `hp:secPr` | The properties of the section. |
| `hp:shapeComment` | The comment of a shape. |
| `hp:stringParam` | The reader knows the element and reads it as part of the tree. |
| `hp:subList` | A list of the items of a cell. |
| `hp:switch` | The conditional switch of the format. |
| `hp:sz` | The size of a shape. |
| `hp:t` | The text of a run. |
| `hp:tab` | A tab. |
| `hp:tbl` | One table: its size, its border fill and its break mode. |
| `hp:tc` | One cell of a table: its border fill and whether it is a header cell. |
| `hp:top` | The top margin of a table. |
| `hp:tr` | One row of a table. |

### The section element (`hs`)

| Element | What the reader takes from it |
|---|---|
| `hs:sec` | The body part it wraps, read as one section. |

### The core resources (`hc`)

| Element | What the reader takes from it |
|---|---|
| `hc:img` | The id of the binary item the picture shows. |

## The attributes the reader handles

The table is keyed by the element. An attribute that is not in the row
of its element is one the reader does not know, and is recorded and
ignored.

### The header part (`hh`)

| Element | The attributes the reader reads |
|---|---|
| `hh:beginNum` | `endnote`, `footnote`, `page`, `pic`, `sec`, `shape`, `tbl` |
| `hh:borderFill` | `borderFill`, `fill`, `id` |
| `hh:bottom` | `borderType`, `color`, `width` |
| `hh:bullet` | `fontRef`, `id`, `text` |
| `hh:charPr` | `bold`, `color`, `hangulfontRef`, `hanguloffset`, `hangulratio`, `hangulrelSz`, `hangulspacing`, `hanjafontRef`, `hanjaoffset`, `hanjaratio`, `hanjarelSz`, `hanjaspacing`, `height`, `id`, `italic`, `japaneseRelSz`, `japanesefontRef`, `japaneseoffset`, `japaneseratio`, `japanesespacing`, `latinfontRef`, `latinoffset`, `latinratio`, `latinrelSz`, `latinspacing`, `offset`, `otherfontRef`, `otheroffset`, `otherratio`, `otherrelSz`, `otherspacing`, `outline`, `ratio`, `relSz`, `shadeColor`, `shadow`, `spacing`, `strikeout`, `symbolfontRef`, `symboloffset`, `symbolratio`, `symbolrelSz`, `symbolspacing`, `underline`, `userfontRef`, `useroffset`, `userratio`, `userrelSz`, `userspacing`, `vertAlign` |
| `hh:fontface` | `font`, `id`, `isEmbedded`, `lang`, `type` |
| `hh:horizontal` | `borderType`, `color`, `width` |
| `hh:left` | `borderType`, `color`, `width` |
| `hh:level` | `indent`, `margin`, `text` |
| `hh:numbering` | `id`, `start` |
| `hh:paraPr` | `align`, `borderFillIDRef`, `breakSetting`, `bulletIDRef`, `bulletLevel`, `columnBreak`, `condense`, `heading`, `id`, `indentFirstLine`, `indentLeft`, `indentRight`, `lineSpacing`, `lineSpacingType`, `pageBreak`, `snapToGrid`, `spaceAfter`, `spaceBefore`, `tabDefIDRef` |
| `hh:right` | `borderType`, `color`, `width` |
| `hh:slash` | `Crooked`, `isCounter`, `type` |
| `hh:style` | `basedOn`, `charPrIDRef`, `id`, `linkStyleIDRef`, `name`, `nextStyleIDRef`, `paraPrIDRef`, `type` |
| `hh:tabDef` | `id`, `tab` |
| `hh:top` | `borderType`, `color`, `width` |
| `hh:vertical` | `borderType`, `color`, `width` |

### The body parts (`hp`)

| Element | The attributes the reader reads |
|---|---|
| `hp:bottom` | `margin` |
| `hp:caption` | `side` |
| `hp:case` | `namespace` |
| `hp:cellAddr` | `col`, `row` |
| `hp:cellMargin` | `bottom`, `left`, `right`, `top` |
| `hp:cellSpan` | `col`, `row` |
| `hp:cellSz` | `height`, `width` |
| `hp:ctrl` | `name`, `type`, `value` |
| `hp:endNote` | `number` |
| `hp:equation` | `equation` |
| `hp:fieldBegin` | `type` |
| `hp:footNote` | `number` |
| `hp:footer` | `applyPageType`, `id` |
| `hp:footerReference` | `id`, `partName`, `type` |
| `hp:header` | `applyPageType`, `id` |
| `hp:headerReference` | `id`, `partName`, `type` |
| `hp:hyperlink` | `url` |
| `hp:inMargin` | `bottom`, `left`, `right`, `top` |
| `hp:lef` | `margin` |
| `hp:lineSpacing` | `type`, `value` |
| `hp:lineseg` | `baseline`, `flags`, `horzPos`, `horzSize`, `spacing`, `textHeight`, `textPos`, `vertPos`, `vertSize` |
| `hp:margin` | `bottom`, `indentFirstLine`, `indentLeft`, `indentRight`, `left`, `right`, `spaceAfter`, `spaceBefore`, `top` |
| `hp:markpenBegin` | `color` |
| `hp:numbering` | `newNum`, `prefixChar`, `suffixChar`, `type` |
| `hp:outMargin` | `bottom`, `left`, `right`, `top` |
| `hp:p` | `pageBreak`, `paraPrIDRef`, `styleIDRef` |
| `hp:pagePr` | `borderFillIDRef`, `bottom`, `break`, `footer`, `gutter`, `header`, `height`, `landscape`, `left`, `right`, `top`, `width` |
| `hp:pic` | `height`, `img`, `relativeHeight`, `textWrap`, `width` |
| `hp:right` | `margin` |
| `hp:run` | `charPrIDRef` |
| `hp:subList` | `vertAlign` |
| `hp:sz` | `height`, `width` |
| `hp:tbl` | `borderFillIDRef`, `colCnt`, `pageBreak`, `repeatHeader`, `rowCnt` |
| `hp:tc` | `borderFillIDRef`, `hasMargin`, `header` |
| `hp:top` | `margin` |
| `hp:wrap` | `level` |

### The core resources (`hc`)

| Element | The attributes the reader reads |
|---|---|
| `hc:img` | `binaryItemIDRef` |

## The elements the reader knows but does not use

These elements are read, so their attributes are not recorded as
unknown, but nothing in the model comes from them. They are listed here
so the gap between the format and the model is on the record.

- `hh:fontScripts`: the scripts of the fonts of the document are not read.
- `hh:placeHolder`: the placeholder of the document is not read.
- `hh:embeddedFontList`: the fonts the document embeds are not read, so a document that carries its fonts falls back to the table of substitution.
- `hh:memoryRecordList`: the memory records are not read.
- `hh:forbiddenWordList`: the forbidden word list is not read.
- `hh:layoutCompatibility`: the layout compatibility is not read.
- `hh:compatibleDocument`: the compatible document is not read.
- `hh:docInfo`: the document information is not read.
- `hh:summary`: the summary is not read.
- `hh:curvesegment`: the curve segment of a drawing is not read.
- `hh:curveSegment`: the curve segment of a drawing is not read.
- `hh:form`: the form controls are not read.
- `hh:checkbox`: the check boxes are not read.
- `hh:dropCap`: the drop cap is not read.
- `hh:textWrap`: the text wrap of a drawing is not read.
- `hp:offset`: the offset of a field is not read.
- `hp:hyperlink`: the address of a link is read but no link is written to the DOCX.
- `hp:equation`: an equation is read as an unsupported object and is drawn as a box.
- `hp:memo`: a memo is counted and its text is kept, but the DOCX writer writes it as a comment.
- `hp:bookmark`: a bookmark is not read.
- `hp:hiddenText`: hidden text is not read.
- `hp:cellAddr`: the address of a cell is read but the grid is built from the rows.
- `hp:cellSpan`: the span of a cell is read and the merges are counted.
- `hp:cellSz`: the size of a cell is read but the layout uses the grid of the table.

## What the reader does not read

These are the parts of the format the reader does not reach. Each one
is a gap, not a failure: a document that carries one of them converts,
and the part is left out.

- The embedded fonts of a document (`hh:embeddedFontList`). A document that carries its fonts falls back to the table of substitution.
- The number of the pages of the document that the header declares (`hh:totalPageCount`) is not read, so the page count of the PDF is the count of the engine and not the count of the document.
- The drawings of a shape (`hp:rect`, `hp:grid` and the drawing elements of the header) are read as boxes. Their paths, their fills and their strokes are not read.
- The fields of the format (`hp:fieldBegin`, `hp:fieldEnd`) are read as a nesting of fields. The type of a field is kept only for the notes and the memos.
- The bullets with a private code point are mapped to the plain character the DOCX writer maps them to. The list of the numbering definitions of the document is not written to the DOCX.
- The encryption of the legacy ZIP is detected and refused with a typed error. The document is not decrypted.
- The footer and the header of a section are read as parts of their own. The page number that the format can ask for (`hp:ctrl` with the name `pageNum`) is not read from the body, so the page number of the PDF comes from the engine.
