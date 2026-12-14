// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import ImageIO
import HwpxKit

/// The content of a document that is not text. Section 9, stage 7.
///
/// A picture stands in the flow of the body, an unsupported object stands
/// inside a paragraph, and a highlight is a fill behind the text of a run.
/// The three are the things the model holds that the earlier stages of the
/// engine did not draw.
enum ContentLayout {
    /// The name of an element the engine cannot draw.
    ///
    /// The name is written inside the gray box that stands in for the
    /// element, so a reader of the PDF knows what was lost.
    static func name(of object: UnsupportedObject) -> String {
        let name = object.elementName
        return name.isEmpty ? "an unsupported object" : name
    }

    /// The size of a picture in points.
    ///
    /// The size of the picture is the size the document asks for, which is
    /// the size the picture is drawn at.
    static func size(of picture: Picture) -> LayoutSize {
        LayoutSize(width: picture.width.points, height: picture.height.points)
    }

    /// The crop of a picture, as a fraction of the size of the picture.
    ///
    /// The crop is the part of the image the picture shows. A crop that
    /// covers the whole image is no crop at all, and the image is drawn
    /// whole. The crop of the model holds the four edges of the part in the
    /// unit of the picture, so the part of the image it names is a fraction
    /// of the size the picture is drawn at.
    static func crop(of picture: Picture) -> Crop? {
        guard let clip = picture.crop else { return nil }
        guard !clip.isEmpty else { return nil }
        // The picture is at `curSz`, the size it is drawn at. The crop is in
        // the same unit, so the part of the image it names is read against
        // the size of the picture.
        let size = size(of: picture)
        guard size.width > 0, size.height > 0 else { return nil }
        let left = clip.left.points
        let top = clip.top.points
        let right = clip.right.points
        let bottom = clip.bottom.points
        let width = size.width - left - right
        let height = size.height - top - bottom
        guard width > 0, height > 0 else { return nil }
        return Crop(
            x: left / size.width,
            y: top / size.height,
            width: width / size.width,
            height: height / size.height
        )
    }
}

/// The part of an image a picture shows.
struct Crop: Equatable, Sendable {
    /// The left edge of the part, as a fraction of the width of the image.
    var x: Double
    /// The top edge of the part, as a fraction of the height of the image.
    var y: Double
    /// The width of the part, as a fraction of the width of the image.
    var width: Double
    /// The height of the part, as a fraction of the height of the image.
    var height: Double
}

/// The bytes of an image of the document, and the size it has.
enum ImageDecoder {
    /// The size of an image, in points.
    ///
    /// The size of the image is in pixels, and the PDF has no pixel, so the
    /// size is only used to work out the crop of a picture.
    ///
    /// The size is read from the header of the image before it is
    /// decoded, so an image over the limit is never decoded. Section 6.1:
    /// an image over the limit is a document that asks for too much.
    static func size(of data: Data) -> LayoutSize? {
        guard !data.isEmpty, ImageDimensionLimit.isWithinLimit(data) else { return nil }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return LayoutSize(width: Double(image.width), height: Double(image.height))
    }

    /// The bytes of an image, as the canvas takes them.
    ///
    /// The width and the height of the image travel with the bytes, so a
    /// canvas that draws the image knows how big it is.
    static func data(of item: BinaryItem?) -> ImageData? {
        guard let item, !item.data.isEmpty else { return nil }
        guard let size = size(of: item.data) else { return nil }
        return ImageData(bytes: item.data, width: size.width, height: size.height)
    }
}

/// A box that stands in for something that is not text.
///
/// An unsupported object is a gray box with the name of the element inside
/// it. A picture that is inside a paragraph is the same box with an image in
/// it.
struct InlineBox: Equatable, Sendable {
    /// The name written in the box.
    var label: String
    /// The image of the box, when the box holds a picture.
    var image: ImageData?
    /// The crop of the image, when the picture shows only a part of it.
    var crop: Crop?
    /// The size of the box.
    var size: LayoutSize

    init(
        label: String,
        image: ImageData? = nil,
        crop: Crop? = nil,
        size: LayoutSize
    ) {
        self.label = label
        self.image = image
        self.crop = crop
        self.size = size
    }
}

/// A box that has been placed in a paragraph.
struct LaidOutInlineBox: Equatable, Sendable {
    /// The box.
    var box: InlineBox
    /// The place the box starts at.
    var origin: LayoutPoint
    /// The width the box takes.
    var width: Double
    /// The height the box takes.
    var height: Double

    init(box: InlineBox, origin: LayoutPoint, width: Double, height: Double) {
        self.box = box
        self.origin = origin
        self.width = width
        self.height = height
    }
}

/// A picture that stands on its own in the flow of the body.
struct LaidOutPicture: Equatable, Sendable {
    /// The image of the picture.
    var image: ImageData
    /// The size the picture is drawn at.
    var size: LayoutSize
    /// The crop of the picture.
    var crop: Crop?

    init(image: ImageData, size: LayoutSize, crop: Crop? = nil) {
        self.image = image
        self.size = size
        self.crop = crop
    }
}
