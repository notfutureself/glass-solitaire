import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Places the Icon Composer Default export on the macOS icon grid for the fallback `.icns`.
/// `actool` renders its own fallback `AppIcon.icns` on that grid, but only up to 256 pixels,
/// so the full set (16 to 1024) is rebuilt here from the 1024 px Default rendition.
/// The grid matches `actool` and Apple's own macOS 26 icons: the 1024 px artwork fills
/// 856 px, centered on a 1024 px transparent canvas.
/// Usage: place-icon-fallback <default-1024.png> <grid-1024.png>
let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    fputs("Usage: place-icon-fallback <default-1024.png> <grid-1024.png>\n", stderr)
    exit(2)
}
let canvas = 1024
let content = 856

guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: arguments[1]) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    fputs("Could not read the Default icon export.\n", stderr)
    exit(1)
}
guard image.width == canvas, image.height == canvas else {
    fputs("The Default icon export must be 1024 by 1024 pixels.\n", stderr)
    exit(1)
}
guard let context = CGContext(
    data: nil,
    width: canvas,
    height: canvas,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Could not create the icon canvas.\n", stderr)
    exit(1)
}
context.interpolationQuality = .high
let offset = CGFloat(canvas - content) / 2
context.draw(image, in: CGRect(x: offset, y: offset, width: CGFloat(content), height: CGFloat(content)))

guard let output = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(
        URL(fileURLWithPath: arguments[2]) as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
      ) else {
    fputs("Could not create the fallback icon image.\n", stderr)
    exit(1)
}
CGImageDestinationAddImage(destination, output, nil)
guard CGImageDestinationFinalize(destination) else {
    fputs("Could not write the fallback icon image.\n", stderr)
    exit(1)
}
