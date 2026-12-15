import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ArtError: LocalizedError {
  case unsupported, corrupt, tooLarge, tooTall, invalidRamp, sameFile
  var errorDescription: String? {
    switch self {
    case .unsupported: return "Choose a PNG, JPEG, WebP, TIFF, GIF or BMP image."
    case .corrupt: return "The image is incomplete or could not be decoded."
    case .tooLarge: return "Choose a file up to 48 MiB and 60 megapixels."
    case .tooTall: return "Reduce the number of columns or crop this very tall image."
    case .invalidRamp: return "Enter 2–96 printable ASCII characters from dark to bright."
    case .sameFile: return "Choose another name to keep the original file unchanged."
    }
  }
}

struct Source {
  let image: CGImage
  let width: Int
  let height: Int
  let url: URL?
  let frames: Int
  static let formats: [UTType] = [.png, .jpeg, .webP, .tiff, .gif, .bmp]

  static func open(_ url: URL) throws -> Source {
    let properties = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard properties.isRegularFile == true else { throw ArtError.unsupported }
    guard let size = properties.fileSize, size <= 48 * 1024 * 1024 else { throw ArtError.tooLarge }
    guard let reader = CGImageSourceCreateWithURL(url as CFURL, nil),
      let identifier = CGImageSourceGetType(reader),
      formats.contains(where: { $0.identifier == identifier as String })
    else {
      throw ArtError.unsupported
    }
    guard let props = CGImageSourceCopyPropertiesAtIndex(reader, 0, nil) as? [CFString: Any],
      var w = props[kCGImagePropertyPixelWidth] as? Int,
      var h = props[kCGImagePropertyPixelHeight] as? Int,
      w > 0, h > 0
    else { throw ArtError.corrupt }
    guard w <= 60_000_000 / h else { throw ArtError.tooLarge }
    if (props[kCGImagePropertyOrientation] as? Int ?? 1) >= 5 { swap(&w, &h) }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 1800,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(reader, 0, options as CFDictionary),
      CGImageSourceGetStatusAtIndex(reader, 0) == .statusComplete
    else {
      throw ArtError.corrupt
    }
    return Source(
      image: image, width: w, height: h, url: url, frames: CGImageSourceGetCount(reader))
  }

  func save(_ text: String, to target: URL) throws {
    if let source = url {
      if source.resolvingSymlinksInPath() == target.resolvingSymlinksInPath() {
        throw ArtError.sameFile
      }
      if let original = try? source.resourceValues(forKeys: [.fileResourceIdentifierKey])
        .fileResourceIdentifier,
        let proposed = try? target.resourceValues(forKeys: [.fileResourceIdentifierKey])
          .fileResourceIdentifier,
        original.isEqual(proposed)
      {
        throw ArtError.sameFile
      }
    }
    try Data(text.utf8).write(to: target, options: .atomic)
  }
}

enum Ramp: String, CaseIterable, Codable {
  case classic = "Classic"
  case sparse = "Sparse"
  case dense = "Dense"
  case blocks = "Geometric"
  case custom = "Custom"
  var glyphs: String {
    switch self {
    case .classic: return " .:-=+*#%@"
    case .sparse: return " .+%@"
    case .dense: return " .'-,_:;~^+=!*i1ltfLCGO08#%&@"
    case .blocks: return " .:+oOX#"
    case .custom: return ""
    }
  }
}

struct Settings: Codable, Equatable {
  var width = 72.0
  var contrast = 1.15
  var brightness = 0.0
  var correction = 0.5
  var invert = false
  var white = false
  var ramp = Ramp.classic
  var custom = " .:+=#@"
  // Older saved settings omit this field.
  private var useSourceColors: Bool?
  var color: Bool {
    get { useSourceColors ?? true }
    set { useSourceColors = newValue }
  }

  func dimensions(for source: Source) throws -> (Int, Int) {
    let columns = Int(min(240, max(16, width)).rounded())
    let rows = max(
      1,
      (Double(columns) * Double(source.height) / Double(source.width)
        * min(1, max(0.25, correction))).rounded())
    guard rows <= 600 else { throw ArtError.tooTall }
    return (columns, Int(rows))
  }

  func convert(_ source: Source) throws -> Artwork {
    let glyphs = Array((ramp == .custom ? custom : ramp.glyphs).utf8)
    guard (2...96).contains(glyphs.count), glyphs.allSatisfy({ (32...126).contains($0) }) else {
      throw ArtError.invalidRamp
    }
    let (w, h) = try dimensions(for: source)
    guard
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          | CGBitmapInfo.byteOrder32Big.rawValue),
      let pixels = context.data?.assumingMemoryBound(to: UInt8.self)
    else { throw ArtError.corrupt }
    let bounds = CGRect(x: 0, y: 0, width: w, height: h)
    context.setFillColor(gray: white ? 1 : 0, alpha: 1)
    context.fill(bounds)
    context.interpolationQuality = .high
    context.draw(source.image, in: bounds)
    var bytes = [UInt8]()
    bytes.reserveCapacity((w + 1) * h)
    var colors = [RGB]()
    if color { colors.reserveCapacity(w * h) }
    for y in 0..<h {
      try Task.checkCancellation()
      if y > 0 { bytes.append(10) }
      for x in 0..<w {
        let p = pixels.advanced(by: (y * w + x) * 4)
        if color { colors.append(RGB(red: p[0], green: p[1], blue: p[2])) }
        let luma = (0.2126 * Double(p[0]) + 0.7152 * Double(p[1]) + 0.0722 * Double(p[2])) / 255
        let adjusted = min(1, max(0, (luma - 0.5) * contrast + 0.5 + brightness))
        let level = invert ? 1 - adjusted : adjusted
        bytes.append(glyphs[Int((level * Double(glyphs.count - 1)).rounded())])
      }
    }
    return Artwork(text: String(decoding: bytes, as: UTF8.self), colors: colors)
  }
}

struct RGB: Equatable {
  let red, green, blue: UInt8
  var hex: String { String(format: "#%02x%02x%02x", red, green, blue) }
}

struct Artwork {
  let text: String
  // One sample per cell, excluding row separators. Empty for monochrome.
  let colors: [RGB]
  static let empty = Artwork(text: "", colors: [])

  func runs(_ emit: (Substring, RGB?) throws -> Void) rethrows {
    guard !colors.isEmpty else { return try emit(text[...], nil) }
    var start = text.startIndex
    var index = 0
    var previous: RGB?
    for i in text.indices {
      let newline = text[i] == "\n"
      let current = newline ? nil : colors[index]
      if current != previous {
        if i != start { try emit(text[start..<i], previous) }
        start = i
        previous = current
      }
      if !newline { index += 1 }
    }
    if start != text.endIndex { try emit(text[start...], previous) }
  }
}

enum Format: String, CaseIterable {
  case text = "Plain text"
  case markdown = "Markdown"
  case html = "HTML"
  var ext: String { self == .text ? "txt" : self == .html ? "html" : "md" }

  func encode(_ art: Artwork, fenced: Bool) -> String {
    let text = art.text
    switch self {
    case .text: return text + "\n"
    case .markdown:
      guard fenced else { return text + "\n" }
      var marker = "~~~"
      while text.contains(marker) { marker += "~" }
      return "\(marker)text\n\(text)\n\(marker)\n"
    case .html:
      var markup = ""
      art.runs { run, color in
        let escaped = run.replacingOccurrences(of: "&", with: "&amp;")
          .replacingOccurrences(of: "<", with: "&lt;")
          .replacingOccurrences(of: ">", with: "&gt;")
        if let color {
          markup += "<span style=\"color:\(color.hex)\">\(escaped)</span>"
        } else {
          markup += escaped
        }
      }
      return """
        <!doctype html><html lang="en"><meta charset="utf-8"><title>ASCII artwork</title>
        <style>body{background:#10141e;color:#edfaff}pre{font:14px/1.2 monospace;font-variant-ligatures:none}</style>
        <pre>\(markup)</pre></html>
        """
    }
  }
}
