import AppKit
import CoreGraphics

/// MacForge's icon: a spark struck off hot metal.
///
/// Drawn rather than hand-authored as SVG so every size is rendered at its own scale —
/// a 16pt icon is not a 1024pt icon shrunk, and the small sizes are where most icons
/// turn to mush.
func draw(size s: CGFloat, into ctx: CGContext) {
  let rect = CGRect(x: 0, y: 0, width: s, height: s)
  ctx.saveGState()

  // macOS 26 icon grid: the art sits inside a rounded square with generous margin.
  let inset = s * 0.085
  let body = rect.insetBy(dx: inset, dy: inset)
  let radius = body.width * 0.225
  let squircle = CGPath(
    roundedRect: body,
    cornerWidth: radius,
    cornerHeight: radius,
    transform: nil
  )

  // Cold steel ground, lit slightly from the top.
  ctx.addPath(squircle)
  ctx.clip()
  let steel = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [
      CGColor(red: 0.16, green: 0.20, blue: 0.26, alpha: 1),
      CGColor(red: 0.07, green: 0.09, blue: 0.12, alpha: 1)
    ] as CFArray,
    locations: [0, 1]
  )!
  ctx.drawLinearGradient(
    steel,
    start: CGPoint(x: 0, y: body.maxY),
    end: CGPoint(x: 0, y: body.minY),
    options: []
  )

  // A forge glow rising from the lower edge, so the spark has somewhere to come from.
  let glow = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [
      CGColor(red: 1.0, green: 0.42, blue: 0.16, alpha: 0.55),
      CGColor(red: 1.0, green: 0.42, blue: 0.16, alpha: 0.0)
    ] as CFArray,
    locations: [0, 1]
  )!
  ctx.drawRadialGradient(
    glow,
    startCenter: CGPoint(x: body.midX, y: body.minY + body.height * 0.66),
    startRadius: 0,
    endCenter: CGPoint(x: body.midX, y: body.minY + body.height * 0.66),
    endRadius: body.width * 0.52,
    options: []
  )

  /// An anvil. A four-point sparkle would have been easier to draw and, in 2026, would
  /// have said "AI feature" rather than "forge" — that glyph has been thoroughly claimed.
  /// An anvil still reads as making something by hand, and it survives being 16pt wide.
  func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
    CGPoint(x: body.minX + body.width * x, y: body.minY + body.height * y)
  }
  let anvil = CGMutablePath()
  anvil.move(to: p(0.255, 0.790))
  anvil.addLine(to: p(0.250, 0.672))
  anvil.addLine(to: p(0.360, 0.672)) // shoulder under the face
  anvil.addLine(to: p(0.425, 0.470)) // waist
  anvil.addLine(to: p(0.238, 0.352))
  anvil.addLine(to: p(0.238, 0.222)) // base
  anvil.addLine(to: p(0.762, 0.222))
  anvil.addLine(to: p(0.762, 0.352))
  anvil.addLine(to: p(0.575, 0.470))
  anvil.addLine(to: p(0.640, 0.672))
  anvil.addLine(to: p(0.830, 0.672))
  anvil.addLine(to: p(0.830, 0.790)) // the face
  anvil.closeSubpath()

  // The horn, drawn separately so it can curve. A straight taper off the face reads as
  // an arrowhead rather than as part of the tool.
  let horn = CGMutablePath()
  horn.move(to: p(0.258, 0.790))
  horn.addCurve(
    to: p(0.088, 0.706),
    control1: p(0.190, 0.788),
    control2: p(0.125, 0.752)
  )
  horn.addCurve(
    to: p(0.258, 0.672),
    control1: p(0.130, 0.686),
    control2: p(0.190, 0.673)
  )
  horn.closeSubpath()
  anvil.addPath(horn)

  ctx.saveGState()
  ctx.addPath(anvil)
  ctx.clip()
  let metal = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [
      CGColor(red: 0.94, green: 0.96, blue: 0.99, alpha: 1),
      CGColor(red: 0.62, green: 0.68, blue: 0.77, alpha: 1)
    ] as CFArray,
    locations: [0, 1]
  )!
  ctx.drawLinearGradient(metal, start: p(0, 0.78), end: p(0, 0.24), options: [])

  // Heat catching the face, so the metal looks worked rather than cast.
  let heat = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [
      CGColor(red: 1.0, green: 0.52, blue: 0.18, alpha: 0.9),
      CGColor(red: 1.0, green: 0.52, blue: 0.18, alpha: 0.0)
    ] as CFArray,
    locations: [0, 1]
  )!
  ctx.drawLinearGradient(heat, start: p(0, 0.755), end: p(0, 0.58), options: [])
  ctx.restoreGState()

  // A hairline top edge, the way macOS icons catch light.
  ctx.addPath(squircle)
  ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.10))
  ctx.setLineWidth(max(1, s * 0.004))
  ctx.strokePath()

  ctx.restoreGState()
}

func render(_ pixels: Int, to url: URL) {
  let ctx = CGContext(
    data: nil,
    width: pixels,
    height: pixels,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
  )!
  ctx.setAllowsAntialiasing(true)
  ctx.interpolationQuality = .high
  draw(size: CGFloat(pixels), into: ctx)
  let image = ctx.makeImage()!
  let rep = NSBitmapImageRep(cgImage: image)
  rep.size = NSSize(width: pixels, height: pixels)
  try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
/// Every size macOS asks for, each drawn at its own scale.
let sizes: [(Int, String)] = [
  (16, "icon_16x16"), (32, "icon_16x16@2x"), (32, "icon_32x32"), (64, "icon_32x32@2x"),
  (128, "icon_128x128"), (256, "icon_128x128@2x"), (256, "icon_256x256"),
  (512, "icon_256x256@2x"), (512, "icon_512x512"), (1024, "icon_512x512@2x")
]
for (px, name) in sizes {
  render(px, to: out.appending(path: "\(name).png"))
}

print("rendered \(sizes.count) sizes")
