import AppKit

// Finds the desktop picture macOS reports for a screen. It is read fresh at every start.
enum Wallpaper {
    static func load(for screen: NSScreen?) -> CGImage {
        if let screen = screen ?? NSScreen.main,
           let url = NSWorkspace.shared.desktopImageURL(for: screen),
           let image = read(url), !isPlain(image) {
            return image
        }
        return fallback()
    }

    // A picture in one single colour gives the effects nothing to show. macOS can report such a
    // picture (for example a black one), so it counts as no picture.
    static func isPlain(_ image: CGImage) -> Bool {
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return (0..<3).allSatisfy { channel in
            let values = stride(from: channel, to: pixels.count, by: 4).map { Int(pixels[$0]) }
            return values.max()! - values.min()! < 8
        }
    }

    static func read(_ url: URL) -> CGImage? {
        return NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    // Used when the desktop picture can't be read.
    static func fallback() -> CGImage {
        let width = 1920, height = 1080
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let colors = [CGColor(red: 0.04, green: 0.43, blue: 0.51, alpha: 1), CGColor(red: 0.06, green: 0.04, blue: 0.24, alpha: 1)]
        let sky = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
        context.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 600, y: height), options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
        context.setFillColor(CGColor(red: 0.82, green: 0.9, blue: 1, alpha: 0.67))
        for _ in 0..<900 {
            let size = CGFloat.random(in: 1...4.5)
            context.fillEllipse(in: CGRect(x: CGFloat.random(in: 0...1920), y: CGFloat.random(in: 0...1080), width: size, height: size))
        }
        return context.makeImage()!
    }
}
