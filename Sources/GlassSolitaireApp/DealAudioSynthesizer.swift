import Foundation

/// Natural split points found inside a deal PCM WAV recording: an opening intro, a repeatable
/// middle card-flick body between quiet valleys, and a crisp final landing tail.
struct DealAudioSegments: Equatable, Sendable {
    var sampleRate: Int
    var channels: Int
    var totalFrames: Int
    var introEndFrame: Int
    var loopStartFrame: Int
    var loopEndFrame: Int
    var tailStartFrame: Int
    var valleys: [Int]

    var duration: TimeInterval {
        sampleRate > 0 ? Double(totalFrames) / Double(sampleRate) : 0
    }
}

/// Adapts a bundled CC0 deal WAV clip to match the exact duration of a game's deal animation
/// without pitch-stretching or clicks:
/// - Short deals cut cleanly into the ending tail so the final beat lands as the last card settles.
/// - Long deals seamlessly loop the middle card-flick segment with equal-power crossfades and
///   transition into the ending tail right as the last card lands.
enum DealAudioSynthesizer {
    static let minimumDuration: TimeInterval = 0.25
    static let maximumDuration: TimeInterval = 12.0
    /// Crossfade duration between stitched segments (~32 ms: click-free, preserves card transients).
    static let crossfadeSeconds: TimeInterval = 0.032

    /// Analyzes a 16-bit PCM WAV clip to locate quiet valleys and zero-crossing-aligned split points.
    static func analyze(_ wavData: Data) -> DealAudioSegments? {
        guard let format = WAVFile.parse(wavData),
              format.audioFormat == 1,
              format.bitsPerSample == 16,
              format.sampleRate > 0,
              format.channels > 0 else {
            return nil
        }
        let frames = format.dataRange.count / format.blockAlign
        guard frames >= 128 else { return nil }
        let sr = Int(format.sampleRate)
        let ch = format.channels
        let floats = decodePCM16(wavData, format: format, frames: frames)

        // 10 ms RMS envelope, lightly smoothed over 3 bins.
        let hop = max(1, sr / 100)
        let binCount = (frames + hop - 1) / hop
        var env = [Float](repeating: 0, count: binCount)
        for b in 0..<binCount {
            let fStart = b * hop
            let fEnd = min(frames, fStart + hop)
            var sumSq: Float = 0
            for f in fStart..<fEnd {
                var mono: Float = 0
                let base = f * ch
                for c in 0..<ch { mono += floats[base + c] }
                mono /= Float(ch)
                sumSq += mono * mono
            }
            env[b] = sqrt(sumSq / Float(max(1, fEnd - fStart)))
        }
        var smooth = [Float](repeating: 0, count: binCount)
        for b in 0..<binCount {
            let lo = max(0, b - 1)
            let hi = min(binCount - 1, b + 1)
            var acc: Float = 0
            for k in lo...hi { acc += env[k] }
            smooth[b] = acc / Float(hi - lo + 1)
        }
        let peakRMS = smooth.max() ?? 1
        let threshold = peakRMS * 0.25
        let minValleyGapFrames = Int(Double(sr) * 0.18)

        var rawValleys: [(frame: Int, rms: Float)] = []
        if binCount >= 5 {
            for b in 2..<(binCount - 2) {
                if smooth[b] <= smooth[b - 1], smooth[b] <= smooth[b + 1], smooth[b] < threshold {
                    let centerFrame = min(frames - 1, b * hop + hop / 2)
                    if let last = rawValleys.last, centerFrame - last.frame < minValleyGapFrames {
                        if smooth[b] < last.rms {
                            rawValleys[rawValleys.count - 1] = (centerFrame, smooth[b])
                        }
                    } else {
                        rawValleys.append((centerFrame, smooth[b]))
                    }
                }
            }
        }

        let snapRadius = max(1, Int(Double(sr) * 0.005))
        let valleys = rawValleys.map {
            snapToQuietZeroCrossing(floats, channels: ch, around: $0.frame, radius: snapRadius, totalFrames: frames)
        }

        let minIntro = Int(Double(sr) * 0.18)
        let minTail = Int(Double(sr) * 0.18)
        let maxTail = Int(Double(sr) * 0.75)
        let minLoop = Int(Double(sr) * 0.35)

        let tailCandidates = valleys.filter { v in
            let remaining = frames - v
            return remaining >= minTail && remaining <= maxTail
        }
        let introCandidates = valleys.filter { $0 >= minIntro && $0 <= frames / 2 }

        let introEnd: Int
        let loopStart: Int
        let loopEnd: Int
        let tailStart: Int

        if let pickedTail = tailCandidates.last,
           let pickedIntro = introCandidates.first,
           pickedTail - pickedIntro >= minLoop {
            introEnd = pickedIntro
            let secondary = valleys.first { $0 > pickedIntro && pickedTail - $0 >= Int(Double(sr) * 0.80) }
            loopStart = secondary ?? pickedIntro
            loopEnd = pickedTail
            tailStart = pickedTail
        } else {
            let pIntro = snapToQuietZeroCrossing(floats, channels: ch, around: max(32, frames * 22 / 100), radius: snapRadius, totalFrames: frames)
            let pTail = snapToQuietZeroCrossing(floats, channels: ch, around: min(frames - 32, frames * 78 / 100), radius: snapRadius, totalFrames: frames)
            if pTail - pIntro >= max(64, frames / 4) {
                introEnd = pIntro
                loopStart = pIntro
                loopEnd = pTail
                tailStart = pTail
            } else {
                introEnd = frames / 4
                loopStart = frames / 4
                loopEnd = max(frames / 4 + 32, (frames * 3) / 4)
                tailStart = loopEnd
            }
        }

        return DealAudioSegments(
            sampleRate: sr,
            channels: ch,
            totalFrames: frames,
            introEndFrame: introEnd,
            loopStartFrame: loopStart,
            loopEndFrame: loopEnd,
            tailStartFrame: tailStart,
            valleys: valleys
        )
    }

    /// Synthesizes a click-free 16-bit PCM WAV adapted to targetDuration seconds.
    static func synthesize(
        from wavData: Data,
        targetDuration: TimeInterval,
        segments providedSegments: DealAudioSegments? = nil
    ) -> Data? {
        guard let format = WAVFile.parse(wavData),
              format.audioFormat == 1,
              format.bitsPerSample == 16,
              format.sampleRate > 0,
              format.channels > 0 else {
            return nil
        }
        let sourceFrames = format.dataRange.count / format.blockAlign
        guard sourceFrames >= 128 else { return nil }
        guard let seg = providedSegments ?? analyze(wavData) else { return nil }

        let sr = seg.sampleRate
        let ch = seg.channels
        let clampedDuration = min(maximumDuration, max(minimumDuration, targetDuration))
        let targetFrames = max(64, Int((clampedDuration * Double(sr)).rounded()))
        let src = decodePCM16(wavData, format: format, frames: sourceFrames)

        let nearTolerance = Int(Double(sr) * 0.045)
        var out: [Float]
        if abs(targetFrames - sourceFrames) <= nearTolerance {
            out = src
        } else {
            let tailFullFrames = max(1, sourceFrames - seg.tailStartFrame)
            let loopLength = max(1, seg.loopEndFrame - seg.loopStartFrame)
            let desiredXfade = Int(Double(sr) * crossfadeSeconds)
            let xfade = max(16, min(desiredXfade, min(loopLength / 3, tailFullFrames / 3)))

            if targetFrames < sourceFrames {
                out = renderShortened(
                    src: src,
                    channels: ch,
                    sourceFrames: sourceFrames,
                    targetFrames: targetFrames,
                    tailStart: seg.tailStartFrame,
                    xfade: xfade
                )
            } else {
                out = renderExtended(
                    src: src,
                    channels: ch,
                    sourceFrames: sourceFrames,
                    targetFrames: targetFrames,
                    seg: seg,
                    xfade: xfade
                )
            }
        }

        let outFrames = out.count / ch
        applyEdgeFades(&out, frames: outFrames, channels: ch, sampleRate: sr)
        let pcm16 = encodeFloatsToPCM16(out)
        return WAVFile.encodePCM16(samples: pcm16, channels: ch, sampleRate: format.sampleRate)
    }

    // MARK: - Shortening & Extending

    private static func renderShortened(
        src: [Float],
        channels ch: Int,
        sourceFrames: Int,
        targetFrames: Int,
        tailStart: Int,
        xfade: Int
    ) -> [Float] {
        let fullTail = max(1, sourceFrames - tailStart)
        let tailLen = min(fullTail, max(min(fullTail, targetFrames / 2), min(fullTail, targetFrames - xfade - 16)))
        let effectiveTailStart = sourceFrames - tailLen
        let effectiveXfade = max(8, min(xfade, min(tailLen / 2, max(8, targetFrames - tailLen))))
        let bodyFrames = max(effectiveXfade, targetFrames - tailLen + effectiveXfade)

        var out = [Float](repeating: 0, count: targetFrames * ch)
        let copyBody = min(bodyFrames, sourceFrames)
        for f in 0..<copyBody {
            let base = f * ch
            for c in 0..<ch { out[base + c] = src[base + c] }
        }
        let tailWriteStart = targetFrames - tailLen
        for i in 0..<tailLen {
            let dstFrame = tailWriteStart + i
            guard dstFrame >= 0, dstFrame < targetFrames else { continue }
            let srcFrame = effectiveTailStart + i
            let dstBase = dstFrame * ch
            let srcBase = srcFrame * ch
            if i < effectiveXfade {
                let t = Float(i) / Float(max(1, effectiveXfade))
                let fadeOut = cos(t * Float.pi * 0.5)
                let fadeIn = sin(t * Float.pi * 0.5)
                for c in 0..<ch {
                    out[dstBase + c] = out[dstBase + c] * fadeOut + src[srcBase + c] * fadeIn
                }
            } else {
                for c in 0..<ch {
                    out[dstBase + c] = src[srcBase + c]
                }
            }
        }
        return out
    }

    private static func renderExtended(
        src: [Float],
        channels ch: Int,
        sourceFrames: Int,
        targetFrames: Int,
        seg: DealAudioSegments,
        xfade: Int
    ) -> [Float] {
        let tailLen = max(1, sourceFrames - seg.tailStartFrame)
        let loopStart = seg.loopStartFrame
        let loopEnd = max(loopStart + 32, seg.loopEndFrame)
        let loopLen = loopEnd - loopStart
        let effectiveXfade = max(16, min(xfade, min(loopLen / 3, tailLen / 3)))
        let bodyTarget = max(seg.loopEndFrame, targetFrames - tailLen + effectiveXfade)

        var out = [Float](repeating: 0, count: targetFrames * ch)

        let initialCopy = min(seg.loopEndFrame, bodyTarget)
        for f in 0..<initialCopy {
            let base = f * ch
            for c in 0..<ch { out[base + c] = src[base + c] }
        }
        var cursor = initialCopy

        var tileIndex = 0
        while cursor < bodyTarget {
            let remaining = bodyTarget - cursor
            let tileStart: Int
            if tileIndex % 2 == 1,
               let midValley = seg.valleys.first(where: { $0 > loopStart + loopLen / 4 && $0 < loopEnd - loopLen / 4 }),
               loopEnd - midValley >= effectiveXfade * 3 {
                tileStart = midValley
            } else {
                tileStart = loopStart
            }
            let available = loopEnd - tileStart
            let chunk = min(available, remaining + effectiveXfade)
            let overlap = min(effectiveXfade, min(cursor, chunk))
            let writeStart = cursor - overlap

            for i in 0..<chunk {
                let dstFrame = writeStart + i
                guard dstFrame >= 0, dstFrame < targetFrames else { continue }
                let srcFrame = tileStart + i
                let dstBase = dstFrame * ch
                let srcBase = srcFrame * ch
                if i < overlap {
                    let t = Float(i) / Float(max(1, overlap))
                    let fadeOut = cos(t * Float.pi * 0.5)
                    let fadeIn = sin(t * Float.pi * 0.5)
                    for c in 0..<ch {
                        out[dstBase + c] = out[dstBase + c] * fadeOut + src[srcBase + c] * fadeIn
                    }
                } else {
                    for c in 0..<ch {
                        out[dstBase + c] = src[srcBase + c]
                    }
                }
            }
            cursor = writeStart + chunk
            tileIndex += 1
            if chunk <= overlap { break }
        }

        let tailWriteStart = targetFrames - tailLen
        for i in 0..<tailLen {
            let dstFrame = tailWriteStart + i
            guard dstFrame >= 0, dstFrame < targetFrames else { continue }
            let srcFrame = seg.tailStartFrame + i
            let dstBase = dstFrame * ch
            let srcBase = srcFrame * ch
            if i < effectiveXfade {
                let t = Float(i) / Float(max(1, effectiveXfade))
                let fadeOut = cos(t * Float.pi * 0.5)
                let fadeIn = sin(t * Float.pi * 0.5)
                for c in 0..<ch {
                    out[dstBase + c] = out[dstBase + c] * fadeOut + src[srcBase + c] * fadeIn
                }
            } else {
                for c in 0..<ch {
                    out[dstBase + c] = src[srcBase + c]
                }
            }
        }
        return out
    }

    // MARK: - PCM Helpers

    private static func decodePCM16(_ data: Data, format: WAVFile.Format, frames: Int) -> [Float] {
        let ch = format.channels
        let totalSamples = frames * ch
        var out = [Float](repeating: 0, count: totalSamples)
        let start = data.startIndex + format.dataRange.lowerBound
        let scale: Float = 1.0 / 32768.0
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            let ptr = base.advanced(by: start - data.startIndex)
            for i in 0..<totalSamples {
                let lo = ptr.load(fromByteOffset: i * 2, as: UInt8.self)
                let hi = ptr.load(fromByteOffset: i * 2 + 1, as: UInt8.self)
                let sample = Int16(bitPattern: UInt16(lo) | (UInt16(hi) << 8))
                out[i] = Float(sample) * scale
            }
        }
        return out
    }

    private static func encodeFloatsToPCM16(_ floats: [Float]) -> [Int16] {
        var out = [Int16](repeating: 0, count: floats.count)
        for i in 0..<floats.count {
            let clamped = max(-1.0, min(1.0, floats[i]))
            let scaled = (clamped * 32767.0).rounded()
            out[i] = Int16(max(-32768.0, min(32767.0, scaled)))
        }
        return out
    }

    private static func snapToQuietZeroCrossing(
        _ floats: [Float],
        channels ch: Int,
        around center: Int,
        radius: Int,
        totalFrames: Int
    ) -> Int {
        let lo = max(1, center - radius)
        let hi = min(totalFrames - 2, center + radius)
        var bestFrame = max(0, min(totalFrames - 1, center))
        var bestScore = Float.greatestFiniteMagnitude
        for f in lo...hi {
            var mag: Float = 0
            let base = f * ch
            for c in 0..<ch { mag += abs(floats[base + c]) }
            if mag < bestScore {
                bestScore = mag
                bestFrame = f
            }
        }
        return bestFrame
    }

    private static func applyEdgeFades(_ buffer: inout [Float], frames: Int, channels ch: Int, sampleRate sr: Int) {
        let fadeIn = min(frames / 8, max(16, Int(Double(sr) * 0.003)))
        let fadeOut = min(frames / 4, max(32, Int(Double(sr) * 0.012)))
        for f in 0..<fadeIn {
            let gain = Float(f) / Float(max(1, fadeIn))
            let base = f * ch
            for c in 0..<ch { buffer[base + c] *= gain }
        }
        for i in 0..<fadeOut {
            let f = frames - 1 - i
            guard f >= 0 else { break }
            let gain = Float(i) / Float(max(1, fadeOut))
            let base = f * ch
            for c in 0..<ch { buffer[base + c] *= gain }
        }
    }
}
