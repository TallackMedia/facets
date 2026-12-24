import AppKit
// frame <window.png> <out.png> <width> <height>: the window centred at its own size on the
// store pictures' dark backdrop, with a soft shadow and no transparency, as the App Store
// asks. Exits 1 if the window doesn't fit.
func fail(_ text: String) -> Never { FileHandle.standardError.write(Data((text + "\n").utf8)); exit(1) }
let args = CommandLine.arguments
guard args.count == 5, let width = Int(args[3]), let height = Int(args[4]),
      let source = NSImage(contentsOfFile: args[1])?.cgImage(forProposedRect: nil, context: nil, hints: nil)
else { fail("usage: frame <window.png> <out.png> <width> <height>") }
guard source.width < width, source.height < height else { fail("\(args[1]) is \(source.width) x \(source.height): too big for \(width) x \(height)") }
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let colours = [CGColor(srgbRed: 0.20, green: 0.22, blue: 0.27, alpha: 1), CGColor(srgbRed: 0.06, green: 0.065, blue: 0.08, alpha: 1)]
context.drawLinearGradient(CGGradient(colorsSpace: space, colors: colours as CFArray, locations: [0, 1])!,
                           start: CGPoint(x: 0, y: height), end: CGPoint(x: width / 4, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
let scale = CGFloat(width) / 1440 // twice as big for a Retina picture
context.setShadow(offset: CGSize(width: 0, height: -20 * scale), blur: 60 * scale, color: CGColor(gray: 0, alpha: 0.55))
context.draw(source, in: CGRect(x: (width - source.width) / 2, y: (height - source.height) / 2, width: source.width, height: source.height))
let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: args[2]))
