import Foundation

/// Reads and rewrites uncompressed PCM WAV data.
enum WAVFile {
    struct Format: Equatable, Sendable {
        var audioFormat: UInt16
        var channels: Int
        var sampleRate: UInt32
        var bitsPerSample: Int
        var blockAlign: Int
        var dataRange: Range<Int>
    }

    private static func u16(_ d: Data, _ i: Int) -> UInt16 {
        UInt16(d[d.startIndex + i]) | (UInt16(d[d.startIndex + i + 1]) << 8)
    }

    private static func u32(_ d: Data, _ i: Int) -> UInt32 {
        UInt32(d[d.startIndex + i]) | (UInt32(d[d.startIndex + i + 1]) << 8)
            | (UInt32(d[d.startIndex + i + 2]) << 16) | (UInt32(d[d.startIndex + i + 3]) << 24)
    }

    private static func tag(_ d: Data, _ i: Int) -> String {
        String(decoding: d[(d.startIndex + i)..<(d.startIndex + i + 4)], as: UTF8.self)
    }

    /// Parses the RIFF chunks. Returns nil for anything that is not uncompressed integer or float PCM.
    static func parse(_ data: Data) -> Format? {
        guard data.count >= 12, tag(data, 0) == "RIFF", tag(data, 8) == "WAVE" else { return nil }
        var offset = 12
        var fmt: (UInt16, Int, UInt32, Int, Int)?
        var dataRange: Range<Int>?
        while offset + 8 <= data.count {
            let id = tag(data, offset)
            let size = Int(u32(data, offset + 4))
            let body = offset + 8
            guard size >= 0, body + size <= data.count else {
                // A truncated data chunk still plays what is there.
                if id == "data", body <= data.count { dataRange = body..<data.count }
                break
            }
            if id == "fmt ", size >= 16 {
                var format = u16(data, body)
                let channels = Int(u16(data, body + 2))
                let rate = u32(data, body + 4)
                let align = Int(u16(data, body + 12))
                let bits = Int(u16(data, body + 14))
                if format == 0xFFFE, size >= 40 {
                    // WAVE_FORMAT_EXTENSIBLE: the sub-format GUID starts with the real format code.
                    format = u16(data, body + 24)
                }
                fmt = (format, channels, rate, align, bits)
            } else if id == "data" {
                dataRange = body..<(body + size)
            }
            offset = body + size + (size & 1)
        }
        guard let fmt, let dataRange else { return nil }
        let (format, channels, rate, align, bits) = fmt
        guard format == 1 || format == 3, channels > 0, bits > 0, bits % 8 == 0 else { return nil }
        let frameBytes = channels * bits / 8
        guard align == frameBytes else { return nil }
        return Format(
            audioFormat: format,
            channels: channels,
            sampleRate: rate,
            bitsPerSample: bits,
            blockAlign: align,
            dataRange: dataRange
        )
    }

    static func frameCount(_ data: Data) -> Int? {
        guard let format = parse(data) else { return nil }
        return format.dataRange.count / format.blockAlign
    }

    static func duration(_ data: Data) -> TimeInterval? {
        guard let format = parse(data), format.sampleRate > 0 else { return nil }
        let frames = format.dataRange.count / format.blockAlign
        return Double(frames) / Double(format.sampleRate)
    }

    /// Encodes interleaved 16-bit signed PCM samples into a standard RIFF WAVE buffer.
    static func encodePCM16(samples: [Int16], channels: Int, sampleRate: UInt32) -> Data {
        let align = channels * 2
        let payloadBytes = samples.count * 2
        var out = Data()
        out.reserveCapacity(44 + payloadBytes)
        func append32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { out.append(contentsOf: $0) } }
        func append16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { out.append(contentsOf: $0) } }
        out.append(contentsOf: Array("RIFF".utf8))
        append32(UInt32(36 + payloadBytes))
        out.append(contentsOf: Array("WAVE".utf8))
        out.append(contentsOf: Array("fmt ".utf8))
        append32(16)
        append16(1)
        append16(UInt16(channels))
        append32(sampleRate)
        append32(sampleRate * UInt32(align))
        append16(UInt16(align))
        append16(16)
        out.append(contentsOf: Array("data".utf8))
        append32(UInt32(payloadBytes))
        samples.withUnsafeBytes { raw in
            out.append(contentsOf: raw)
        }
        return out
    }

    /// The same clip played backwards: sample frames in reverse order, each frame's channels kept
    /// together (stereo stays L R, L R), written as a plain PCM WAV.
    static func reversed(_ data: Data) -> Data? {
        guard let format = parse(data) else { return nil }
        let frames = format.dataRange.count / format.blockAlign
        guard frames > 0 else { return nil }
        let align = format.blockAlign
        let base = data.startIndex + format.dataRange.lowerBound
        var samples = Data(count: frames * align)
        samples.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) in
            data.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
                for frame in 0..<frames {
                    let from = base - data.startIndex + (frames - 1 - frame) * align
                    let to = frame * align
                    dst.baseAddress!.advanced(by: to)
                        .copyMemory(from: src.baseAddress!.advanced(by: from), byteCount: align)
                }
            }
        }
        var out = Data()
        func append32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { out.append(contentsOf: $0) } }
        func append16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { out.append(contentsOf: $0) } }
        let payload = UInt32(samples.count)
        out.append(contentsOf: Array("RIFF".utf8))
        append32(36 + payload)
        out.append(contentsOf: Array("WAVE".utf8))
        out.append(contentsOf: Array("fmt ".utf8))
        append32(16)
        append16(format.audioFormat)
        append16(UInt16(format.channels))
        append32(format.sampleRate)
        append32(format.sampleRate * UInt32(align))
        append16(UInt16(align))
        append16(UInt16(format.bitsPerSample))
        out.append(contentsOf: Array("data".utf8))
        append32(payload)
        out.append(samples)
        return out
    }
}
