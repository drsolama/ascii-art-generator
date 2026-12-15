import CoreGraphics
import Foundation

extension Source {
  // A built-in landscape lets the first launch double as an interactive example.
  static var sample: Source {
    let width = 900
    let height = 720
    let color = CGColorSpaceCreateDeviceRGB()
    let c = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
      space: color, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    func rgb(_ hex: Int) -> CGColor {
      CGColor(
        red: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    func gradient(_ from: Int, _ to: Int, _ bottom: Int, _ top: Int) {
      let g = CGGradient(
        colorsSpace: color, colors: [rgb(from), rgb(to)] as CFArray, locations: [0, 1])!
      c.drawLinearGradient(
        g, start: CGPoint(x: 0, y: bottom), end: CGPoint(x: 0, y: top), options: [])
    }
    gradient(0xff9f64, 0x391984, 0, height)
    c.setFillColor(rgb(0xffebb2))
    c.fillEllipse(in: CGRect(x: 314, y: 260, width: 325, height: 325))
    for i in 0..<50 {
      c.setFillColor(rgb(0xffebb2))
      let size = CGFloat(i % 4 + 1)
      c.fillEllipse(
        in: CGRect(
          x: CGFloat(i * 193 % 900), y: CGFloat(465 + i * 79 % 255), width: size, height: size))
    }
    func hills(_ points: [(Int, Int)], _ tint: Int) {
      c.beginPath()
      c.move(to: .zero)
      for (x, y) in points { c.addLine(to: CGPoint(x: x, y: y)) }
      c.addLine(to: CGPoint(x: width, y: 0))
      c.closePath()
      c.setFillColor(rgb(tint))
      c.fillPath()
    }
    hills(
      [
        (0, 370), (140, 490), (254, 390), (328, 440), (439, 322), (520, 350), (612, 300),
        (747, 459), (900, 360),
      ], 0xb0589b)
    hills(
      [
        (0, 400), (98, 360), (168, 406), (350, 258), (458, 294), (570, 236), (790, 410), (900, 440),
      ], 0x602e87)
    gradient(0x271746, 0xf38791, 0, 244)
    for i in 0..<21 {
      c.setFillColor(rgb(i % 4 == 0 ? 0xf3a59d : 0xffdcaf))
      let span = 15 + i * 65 % 141
      c.fill(CGRect(x: 470 - span / 2 + i * 41 % 47, y: 49 + 9 * i, width: span, height: i % 4 + 3))
    }
    hills(
      [
        (0, 350), (140, 246), (266, 198), (363, 177), (248, 128), (528, 50), (680, 130), (590, 188),
        (747, 239), (900, 320),
      ], 0x201534)
    return Source(image: c.makeImage()!, width: width, height: height, url: nil, frames: 1)
  }
}
