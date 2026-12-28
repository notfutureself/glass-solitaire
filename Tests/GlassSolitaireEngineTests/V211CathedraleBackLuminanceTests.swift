import CoreGraphics
import Testing
@testable import GlassSolitaireEngine

private func meanLuminance(_ image: CGImage, borderBandOnly: Bool = false) -> Double {
    let w = image.width, h = image.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    let ctx = CGContext(
        data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var sum = 0.0, count = 0.0
    for y in 0..<h {
        for x in 0..<w {
            if borderBandOnly {
                let fx = (Double(x) + 0.5) / Double(w) * 1000
                let fy = (Double(y) + 0.5) / Double(h) * 1395
                let inOuter = fx > 26 && fx < 974 && fy > 26 && fy < 1369
                let inInner = fx > 64 && fx < 936 && fy > 64 && fy < 1331
                guard inOuter && !inInner else { continue }
            }
            let i = (y * w + x) * 4
            sum += 0.2126 * Double(px[i]) + 0.7152 * Double(px[i + 1]) + 0.0722 * Double(px[i + 2])
            count += 1
        }
    }
    return sum / max(count, 1)
}

@Test func cathedraleBackIsMeasurablyDarkerThanFronts() throws {
    let back = try #require(CathedraleDeck.makeBackImage(width: 344, height: 480))
    let backMean = meanLuminance(back)
    let backBorder = meanLuminance(back, borderBandOnly: true)
    var frontMean = 0.0, frontBorder = 0.0, n = 0.0
    for suit in Suit.allCases {
        for rank in Rank.allCases {
            let face = try #require(CathedraleDeck.makeFaceImage(suit: suit, rank: rank, width: 344, height: 480))
            frontMean += meanLuminance(face)
            frontBorder += meanLuminance(face, borderBandOnly: true)
            n += 1
        }
    }
    frontMean /= n
    frontBorder /= n
    #expect(backMean < frontMean * 0.9)
    #expect(backBorder < frontBorder * 0.7)
}
