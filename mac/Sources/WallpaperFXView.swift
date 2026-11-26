import AppKit
import ScreenSaver

@objc(WallpaperFXView)
final class WallpaperFXView: ScreenSaverView {
    private var surface: EffectLayer?
    private var renderer: Renderer?
    private var playlist: Playlist?
    private var started = Date()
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
        let surface = EffectLayer()
        surface.frame = bounds
        surface.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        surface.contentsScale = window?.backingScaleFactor ?? 1
        let wallpaper = Wallpaper.load(for: window?.screen)
        surface.drawFrame = { [weak self] width, height in
            guard let self = self else { return }
            // made here because it needs the layer's OpenGL context
            if self.renderer == nil {
                self.renderer = Renderer(wallpaper: wallpaper, width: width, height: height, effects: self.effects)
            }
            guard let playlist = self.playlist else { return }
            self.renderer?.draw(width: width, height: height, playlist: playlist, time: Date().timeIntervalSince(self.started))
        }
        wantsLayer = true
        layer?.addSublayer(surface)
        playlist = Settings.load().playlist(effects)
        self.surface = surface
        started = Date()
    }

    override func animateOneFrame() {
        if surface == nil {
            if window == nil { return }
            setUp()
        }
        surface?.setNeedsDisplay()
    }

    override func startAnimation() {
        super.startAnimation()
        playlist = surface == nil ? nil : Settings.load().playlist(effects)
    }

    override var hasConfigureSheet: Bool { return true }

    override var configureSheet: NSWindow? {
        // One sheet for the life of the view: its buttons only work while this object exists,
        // and macOS may ask for the window more than once.
        if let sheet = sheet {
            sheet.refresh()
            return sheet.window
        }
        let made = SettingsSheet(effects: effects)
        sheet = made
        return made.window
    }
}
