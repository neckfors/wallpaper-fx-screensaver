import AppKit
import ScreenSaver
import OpenGL.GL

@objc(WallpaperFXView)
final class WallpaperFXView: ScreenSaverView {
    private var glView: NSOpenGLView?
    private var renderer: Renderer?
    private var playlist: Playlist?
    private var started = Date()
    private var size = (width: 0, height: 0)
    private var sheet: SettingsSheet?
    private lazy var effects = Effect.load(from: Bundle(for: WallpaperFXView.self).resourceURL!.appendingPathComponent("effects"))

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1.0 / 60.0
        // Newer macOS versions leave a stopped screen saver running in the background. Quit when told it is over.
        // isPreview is not reliable there, so the size tells the small preview apart from the full screen.
        if frame.width > 400 && frame.height > 300 {
            DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screensaver.willstop"),
                                                                object: nil, queue: .main) { _ in
                if #available(macOS 14.0, *) { exit(0) }
            }
        }
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    // Done on the first frame, when the view is in its window and the screen is known.
    private func setUp() {
        let attributes: [NSOpenGLPixelFormatAttribute] = [
            UInt32(NSOpenGLPFADoubleBuffer), UInt32(NSOpenGLPFAColorSize), 24, 0
        ]
        guard let format = NSOpenGLPixelFormat(attributes: attributes),
              let view = NSOpenGLView(frame: bounds, pixelFormat: format) else { return }
        view.wantsBestResolutionOpenGLSurface = true
        view.autoresizingMask = [.width, .height]
        addSubview(view)
        guard let context = view.openGLContext else { return }
        context.makeCurrentContext()
        var interval: GLint = 1
        context.setValues(&interval, for: .swapInterval)
        let pixels = view.convertToBacking(view.bounds).size
        size = (max(1, Int(pixels.width)), max(1, Int(pixels.height)))
        renderer = Renderer(wallpaper: Wallpaper.load(for: window?.screen), width: size.width, height: size.height, effects: effects)
        playlist = Settings.load().playlist(effects)
        glView = view
        started = Date()
    }

    override func animateOneFrame() {
        if glView == nil {
            if window == nil { return }
            setUp()
        }
        guard let context = glView?.openGLContext, let renderer = renderer, let playlist = playlist else { return }
        context.makeCurrentContext()
        renderer.draw(width: size.width, height: size.height, playlist: playlist, time: Date().timeIntervalSince(started))
        context.flushBuffer()
    }

    override func startAnimation() {
        super.startAnimation()
        playlist = renderer == nil ? nil : Settings.load().playlist(effects)
    }

    override var hasConfigureSheet: Bool { return true }

    override var configureSheet: NSWindow? {
        sheet = SettingsSheet(effects: effects)
        return sheet?.window
    }
}
