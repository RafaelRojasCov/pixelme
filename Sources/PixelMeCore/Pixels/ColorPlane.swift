/// The colour pixels of a captured display, RGBA 8-bit, row 0 at the top.
///
/// Only the "ignore patterns" level needs colour, so the app builds it lazily:
/// the first scan that asks pays for the conversion, once per capture.

import Foundation

public final class ColorPlane: @unchecked Sendable {
    public typealias Pixels = (bytes: [UInt8], bytesPerRow: Int)

    public let width: Int
    public let height: Int
    private let lock = NSLock()
    private var load: (@Sendable () -> Pixels?)?
    private var loaded: Pixels?

    public init(width: Int, height: Int, load: @escaping @Sendable () -> Pixels?) {
        self.width = width
        self.height = height
        self.load = load
    }

    /// Already-converted pixels, tightly packed RGBA.
    public convenience init(width: Int, height: Int, rgba: [UInt8]) {
        precondition(rgba.count >= width * height * 4, "pixel array too small")
        self.init(width: width, height: height, load: { (rgba, width * 4) })
    }

    /// The pixels, converting on first use; nil if conversion failed.
    public func pixels() -> Pixels? {
        lock.lock(); defer { lock.unlock() }
        if let loaded { return loaded }
        guard let load else { return nil }
        self.load = nil
        loaded = load()
        return loaded
    }
}
