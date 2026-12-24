import AppKit

/// `CGWindowListCreateImage` is marked unavailable once the deployment target is macOS 27.
/// The capture probes in this target still use it through dlsym, the same way KlondikeMotionTests does.
func CGWindowListCreateImage(
    _ rect: CGRect,
    _ option: CGWindowListOption,
    _ windowID: CGWindowID,
    _ imageOption: CGWindowImageOption
) -> CGImage? {
    typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
        return nil
    }
    let capture = unsafeBitCast(symbol, to: Capture.self)
    return capture(rect, option.rawValue, windowID, imageOption.rawValue)?.takeUnretainedValue()
}
