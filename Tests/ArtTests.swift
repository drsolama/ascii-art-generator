import ImageIO
import SwiftUI
import UniformTypeIdentifiers

@main
struct ArtTests {
  @MainActor static func main() throws {
    if CommandLine.arguments.contains("--preview") {
      try preview(StudioView(studio: Studio(defaults: nil)), width: 1140, height: 740, dark: true)
      return
    }
    let tmp = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: tmp) }
    let original = Source.sample
    var options = Settings()
    let art = try options.convert(original)
    let text = art.text
    let rows = text.split(separator: "\n", omittingEmptySubsequences: false)
    try check(rows.count == 29 && rows.allSatisfy { $0.count == 72 }, "aspect ratio and width")
    try check(Set(text).count > 5, "range of intensities")
    try check(art.colors.count == 72 * 29, "one RGB value per cell")
    try check(String(try art.styledText().characters) == text, "styles preserve the grid")
    var mono = options
    mono.color = false
    let plain = try mono.convert(original)
    try check(plain.colors.isEmpty && plain.text == text, "monochrome preserves symbols")
    let legacy = try JSONEncoder().encode(options)
    try check(try JSONDecoder().decode(Settings.self, from: legacy).color, "color defaults on")
    let saved = try JSONEncoder().encode(mono)
    try check(try !JSONDecoder().decode(Settings.self, from: saved).color, "remember monochrome")
    let path = tmp.appendingPathComponent("sunset.png")
    let dest = CGImageDestinationCreateWithURL(
      path as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, original.image, nil)
    try check(CGImageDestinationFinalize(dest), "create test image")
    let loaded = try Source.open(path)
    try check(loaded.height == original.height && loaded.width == original.width, "decode PNG")
    let rotated = tmp.appendingPathComponent("rotated.jpg")
    let jpeg = CGImageDestinationCreateWithURL(
      rotated as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(
      jpeg, original.image, [kCGImagePropertyOrientation: 6] as CFDictionary)
    try check(CGImageDestinationFinalize(jpeg), "create oriented JPEG")
    let oriented = try Source.open(rotated)
    try check(
      oriented.width == original.height && oriented.height == original.width
        && oriented.image.width < oriented.image.height, "decode JPEG and honor EXIF orientation")
    // A solid 16 × 8 swatch. macOS can read WebP but has no built-in WebP encoder.
    let webp = tmp.appendingPathComponent("swatch.webp")
    try Data(
      base64Encoded:
        "UklGRjwAAABXRUJQVlA4IDAAAADQAQCdASoQAAgAAgA0JaACdLoB+AADsAD+8Oj3/yC5YXXI1/8gP+QH/ID/+PIAAAA="
    )!.write(to: webp)
    let swatch = try Source.open(webp)
    try check(swatch.width == 16 && swatch.height == 8, "decode WebP")
    let line = try options.convert(swatch).text.split(separator: "\n")
    try check(line.count == 18 && Set(line[0]).count == 1, "uniform WebP artwork")
    let oldData = try Data(contentsOf: path)
    try rejects("writing the original") { try loaded.save(text, to: path) }
    let linked = tmp.appendingPathComponent("alias.txt")
    try FileManager.default.linkItem(at: path, to: linked)
    try rejects("writing a hard link") { try loaded.save(text, to: linked) }
    let symlink = tmp.appendingPathComponent("alias.html")
    try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: path)
    try rejects("writing a symlink to the input") { try loaded.save(text, to: symlink) }
    try check(try Data(contentsOf: path) == oldData, "original intact")
    let output = tmp.appendingPathComponent("art.txt")
    try loaded.save(text, to: output)
    try check(try String(contentsOf: output, encoding: .utf8) == text, "roundtrip UTF-8")
    try rejects("invalid image") { _ = try Source.open(output) }

    let ctx = CGContext(
      data: nil, width: 16, height: 8, bitsPerComponent: 8, bytesPerRow: 64,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let blank = Source(image: ctx.makeImage()!, width: 16, height: 8, url: nil, frames: 1)
    options.width = 16
    try check(Set(try options.convert(blank).text) == Set(" \n"), "clear over black")
    ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 4, width: 8, height: 4))
    ctx.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
    ctx.fill(CGRect(x: 8, y: 4, width: 8, height: 4))
    ctx.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 4))
    let grid = Source(image: ctx.makeImage()!, width: 16, height: 8, url: nil, frames: 1)
    var sample = options
    sample.correction = 1
    sample.ramp = .custom
    sample.custom = "<&"
    let swatches = try sample.convert(grid)
    try check(
      [0, 15, 112, 127].map { swatches.colors[$0].hex } == [
        "#ff0000", "#00ff00", "#0000ff", "#000000",
      ], "color position and orientation")
    sample.invert = true
    try check(try sample.convert(grid).colors == swatches.colors, "invert only changes glyphs")
    let html = Format.html.encode(swatches, fenced: false)
    try check(
      html.contains("color:#ff0000\">&lt;") && html.contains("color:#00ff00\">&amp;")
        && html.contains("</span>\n<span style=\"color:#0000ff\""), "escaped HTML and line colors")
    try check(Format.text.encode(swatches, fenced: false) == swatches.text + "\n", "plain export")
    options.white = true
    try check(try options.convert(blank).colors.first?.hex == "#ffffff", "alpha compositing")
    try check(Set(try options.convert(blank).text) == Set("@\n"), "clear over white")
    options.invert = true
    try check(Set(try options.convert(blank).text) == Set(" \n"), "inversion")
    options.ramp = .custom
    options.custom = "XY"
    try check(Set(try options.convert(blank).text) == Set("X\n"), "custom ramp")
    options.custom = "x"
    try rejects("incomplete ramp") { _ = try options.convert(blank) }
    let tall = Source(image: blank.image, width: 1, height: 10000, url: nil, frames: 1)
    try rejects("too tall") { _ = try options.dimensions(for: tall) }
    try check(
      Format.html.encode(Artwork(text: "<&>", colors: []), fenced: true).contains("&lt;&amp;&gt;"),
      "escape output")
    try check(
      Format.markdown.encode(Artwork(text: "~~~", colors: []), fenced: true).hasPrefix("~~~~text"),
      "unambiguous Markdown")
    try check(
      Format.markdown.encode(Artwork(text: "abc", colors: []), fenced: false) == "abc\n",
      "no fences")
    finish()
  }
}
