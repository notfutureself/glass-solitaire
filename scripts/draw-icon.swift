import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Draws the app icon at 1024 pixels. `build-app.sh` scales the flat PNG with `sips` and packs an `.icns`.
/// A second argument is an Icon Composer package (`.icon`) whose layers are this same artwork:
/// green background, gold frame, cards, and the heart. macOS builds default, dark, tinted, and clear from those layers.
let destination = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let iconPackage = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : nil
let size = 1024
let space = CGColorSpaceCreateDeviceRGB()

func rgba(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [red, green, blue, alpha])!
}

func fill(_ context: CGContext, _ path: CGPath, _ color: CGColor) {
    context.addPath(path)
    context.setFillColor(color)
    context.fillPath()
}

func heart(in rect: CGRect) -> CGPath {
    let path = CGMutablePath()
    let width = rect.width
    let height = rect.height
    path.move(to: CGPoint(x: rect.midX, y: rect.minY + height * 0.06))
    path.addCurve(
        to: CGPoint(x: rect.minX + width * 0.02, y: rect.minY + height * 0.58),
        control1: CGPoint(x: rect.midX - width * 0.02, y: rect.minY + height * 0.32),
        control2: CGPoint(x: rect.minX - width * 0.02, y: rect.minY + height * 0.34)
    )
    path.addArc(
        center: CGPoint(x: rect.minX + width * 0.27, y: rect.minY + height * 0.72),
        radius: width * 0.25,
        startAngle: .pi,
        endAngle: 0,
        clockwise: false
    )
    path.addArc(
        center: CGPoint(x: rect.maxX - width * 0.27, y: rect.minY + height * 0.72),
        radius: width * 0.25,
        startAngle: .pi,
        endAngle: 0,
        clockwise: false
    )
    path.addCurve(
        to: CGPoint(x: rect.midX, y: rect.minY + height * 0.06),
        control1: CGPoint(x: rect.maxX + width * 0.02, y: rect.minY + height * 0.34),
        control2: CGPoint(x: rect.midX + width * 0.02, y: rect.minY + height * 0.32)
    )
    path.closeSubpath()
    return path
}

func card(_ context: CGContext, rect: CGRect, rotation: CGFloat, fillColor: CGColor, shadow: Bool = true) {
    context.saveGState()
    context.translateBy(x: rect.midX, y: rect.midY)
    context.rotate(by: rotation)
    context.translateBy(x: -rect.midX, y: -rect.midY)
    if shadow {
        context.setShadow(offset: CGSize(width: 0, height: -18), blur: 28, color: rgba(0, 0, 0, 0.35))
    }
    let shape = CGPath(roundedRect: rect, cornerWidth: rect.width * 0.08, cornerHeight: rect.width * 0.08, transform: nil)
    fill(context, shape, fillColor)
    context.restoreGState()
}

guard let context = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: space,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Could not create the icon context.\n", stderr)
    exit(1)
}

let canvas = CGRect(x: 0, y: 0, width: size, height: size)
context.clear(canvas)

let felt = CGPath(roundedRect: canvas.insetBy(dx: 24, dy: 24), cornerWidth: 220, cornerHeight: 220, transform: nil)
fill(context, felt, rgba(0.05, 0.34, 0.23))
let inner = CGPath(
    roundedRect: canvas.insetBy(dx: 58, dy: 58),
    cornerWidth: 190,
    cornerHeight: 190,
    transform: nil
)
context.addPath(inner)
context.setStrokeColor(rgba(0.85, 0.74, 0.38, 0.85))
context.setLineWidth(18)
context.strokePath()

let cardSize = CGSize(width: 470, height: 660)
let cardRect = CGRect(
    x: (CGFloat(size) - cardSize.width) / 2,
    y: (CGFloat(size) - cardSize.height) / 2 - 10,
    width: cardSize.width,
    height: cardSize.height
)
card(context, rect: cardRect.offsetBy(dx: -150, dy: 36), rotation: -0.18, fillColor: rgba(0.10, 0.22, 0.42))
card(context, rect: cardRect.offsetBy(dx: 150, dy: 28), rotation: 0.16, fillColor: rgba(0.93, 0.94, 0.91))
card(context, rect: cardRect, rotation: -0.04, fillColor: rgba(0.98, 0.97, 0.94))

let heartRect = cardRect.insetBy(dx: 130, dy: 210).offsetBy(dx: -8, dy: -20)
fill(context, heart(in: heartRect), rgba(0.78, 0.12, 0.18))

let indexFont = CTFontCreateWithName("Times-Bold" as CFString, 92, nil)
let indexText = CFAttributedStringCreate(
    nil,
    "A" as CFString,
    [
        kCTFontAttributeName: indexFont,
        kCTForegroundColorAttributeName: rgba(0.78, 0.12, 0.18)
    ] as CFDictionary
)!
let line = CTLineCreateWithAttributedString(indexText)
context.saveGState()
context.textMatrix = CGAffineTransform(translationX: cardRect.minX + 36, y: cardRect.maxY - 130)
CTLineDraw(line, context)
context.restoreGState()

guard let image = context.makeImage() else {
    fputs("Could not read the icon bitmap.\n", stderr)
    exit(1)
}
let url = URL(fileURLWithPath: destination) as CFURL
guard let writer = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else {
    fputs("Could not open the icon file.\n", stderr)
    exit(1)
}
CGImageDestinationAddImage(writer, image, nil)
guard CGImageDestinationFinalize(writer) else {
    fputs("Could not write the icon file.\n", stderr)
    exit(1)
}

if let iconPackage {
    writeIconPackage(at: iconPackage)
}

func writeIconPackage(at path: String) {
    let root = URL(fileURLWithPath: path, isDirectory: true)
    let assets = root.appendingPathComponent("Assets", isDirectory: true)
    do {
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
    } catch {
        fputs("Could not create the icon package.\n", stderr)
        exit(1)
    }

    func layer(_ name: String, _ body: (CGContext) -> Void) {
        guard let layerContext = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            fputs("Could not create a layer context.\n", stderr)
            exit(1)
        }
        layerContext.clear(canvas)
        body(layerContext)
        guard let layerImage = layerContext.makeImage() else {
            fputs("Could not read a layer bitmap.\n", stderr)
            exit(1)
        }
        let url = assets.appendingPathComponent(name) as CFURL
        guard let layerWriter = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else {
            fputs("Could not open a layer file.\n", stderr)
            exit(1)
        }
        CGImageDestinationAddImage(layerWriter, layerImage, nil)
        guard CGImageDestinationFinalize(layerWriter) else {
            fputs("Could not write a layer file.\n", stderr)
            exit(1)
        }
    }

    layer("cards-back.png") { context in
        card(context, rect: cardRect.offsetBy(dx: -150, dy: 36), rotation: -0.18, fillColor: rgba(0.10, 0.22, 0.42), shadow: false)
        card(context, rect: cardRect.offsetBy(dx: 150, dy: 28), rotation: 0.16, fillColor: rgba(0.93, 0.94, 0.91), shadow: false)
    }
    layer("card-face.png") { context in
        card(context, rect: cardRect, rotation: -0.04, fillColor: rgba(0.98, 0.97, 0.94), shadow: false)
    }
    layer("mark.png") { context in
        let heartRect = cardRect.insetBy(dx: 130, dy: 210).offsetBy(dx: -8, dy: -20)
        fill(context, heart(in: heartRect), rgba(0.78, 0.12, 0.18))
        let indexFont = CTFontCreateWithName("Times-Bold" as CFString, 92, nil)
        let indexText = CFAttributedStringCreate(
            nil,
            "A" as CFString,
            [
                kCTFontAttributeName: indexFont,
                kCTForegroundColorAttributeName: rgba(0.78, 0.12, 0.18)
            ] as CFDictionary
        )!
        let line = CTLineCreateWithAttributedString(indexText)
        context.saveGState()
        context.textMatrix = CGAffineTransform(translationX: cardRect.minX + 36, y: cardRect.maxY - 130)
        CTLineDraw(line, context)
        context.restoreGState()
    }
    layer("frame.png") { context in
        let inner = CGPath(
            roundedRect: canvas.insetBy(dx: 58, dy: 58),
            cornerWidth: 190,
            cornerHeight: 190,
            transform: nil
        )
        context.addPath(inner)
        context.setStrokeColor(rgba(0.85, 0.74, 0.38, 0.85))
        context.setLineWidth(18)
        context.strokePath()
    }

    // The green felt is the icon fill, so tinted mode can replace it. The cards, the heart,
    // and the frame stay separate groups (four is the limit). Groups are front to back:
    // the heart sits on the face card, and the gold frame stays behind the cards.
    // Glass stays off the thin frame and the heart so those strokes stay crisp. Card groups
    // keep a shadow in place of the flat icon's drop shadow.
    let manifest = """
    {
      "fill" : {
        "solid" : "srgb:0.05000,0.34000,0.23000,1.00000"
      },
      "groups" : [
        {
          "layers" : [
            {
              "glass" : false,
              "image-name" : "mark.png",
              "name" : "Heart"
            }
          ],
          "name" : "Heart",
          "shadow" : {
            "kind" : "none",
            "opacity" : 0
          },
          "translucency" : {
            "enabled" : false,
            "value" : 0
          }
        },
        {
          "layers" : [
            {
              "glass" : true,
              "image-name" : "card-face.png",
              "name" : "Face card"
            }
          ],
          "lighting" : "combined",
          "name" : "Face card",
          "shadow" : {
            "kind" : "neutral",
            "opacity" : 0.4
          },
          "translucency" : {
            "enabled" : false,
            "value" : 0
          }
        },
        {
          "layers" : [
            {
              "glass" : true,
              "image-name" : "cards-back.png",
              "name" : "Rear cards"
            }
          ],
          "lighting" : "combined",
          "name" : "Rear cards",
          "shadow" : {
            "kind" : "neutral",
            "opacity" : 0.45
          },
          "translucency" : {
            "enabled" : false,
            "value" : 0
          }
        },
        {
          "layers" : [
            {
              "glass" : false,
              "image-name" : "frame.png",
              "name" : "Frame"
            }
          ],
          "name" : "Frame",
          "shadow" : {
            "kind" : "none",
            "opacity" : 0
          },
          "translucency" : {
            "enabled" : false,
            "value" : 0
          }
        }
      ],
      "supported-platforms" : {
        "squares" : "shared"
      }
    }
    """
    do {
        try manifest.write(to: root.appendingPathComponent("icon.json"), atomically: true, encoding: .utf8)
    } catch {
        fputs("Could not write icon.json.\n", stderr)
        exit(1)
    }
}
