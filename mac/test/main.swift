// Build check: renders one frame of every effect to a PNG, then loads the finished .saver the way macOS would.
// Usage: snapshot <effects folder> <picture> <output folder> <WallpaperFX.saver>
import AppKit
import ScreenSaver
import OpenGL.GL

func fail(_ message: String) -> Never {
    print("FAILED: \(message)")
    exit(1)
}

let args = CommandLine.arguments
let width = 960, height = 540
_ = NSApplication.shared

let effects = Effect.load(from: URL(fileURLWithPath: args[1]))
if effects.isEmpty { fail("no effects found") }
guard let picture = Wallpaper.read(URL(fileURLWithPath: args[2])) else { fail("cannot read the picture") }

let attributes: [NSOpenGLPixelFormatAttribute] = [UInt32(NSOpenGLPFAColorSize), 24, 0]
guard let format = NSOpenGLPixelFormat(attributes: attributes),
      let context = NSOpenGLContext(format: format, share: nil) else { fail("no OpenGL on this machine") }
context.makeCurrentContext()
print("OpenGL: \(String(cString: glGetString(GLenum(GL_RENDERER))!))")

// draw into an off-screen buffer
var framebuffer: GLuint = 0, colorBuffer: GLuint = 0
glGenFramebuffersEXT(1, &framebuffer)
glBindFramebufferEXT(GLenum(GL_FRAMEBUFFER_EXT), framebuffer)
glGenRenderbuffersEXT(1, &colorBuffer)
glBindRenderbufferEXT(GLenum(GL_RENDERBUFFER_EXT), colorBuffer)
glRenderbufferStorageEXT(GLenum(GL_RENDERBUFFER_EXT), GLenum(GL_RGBA8), GLsizei(width), GLsizei(height))
glFramebufferRenderbufferEXT(GLenum(GL_FRAMEBUFFER_EXT), GLenum(GL_COLOR_ATTACHMENT0_EXT), GLenum(GL_RENDERBUFFER_EXT), colorBuffer)

let renderer = Renderer(wallpaper: picture, width: width, height: height, effects: effects)
if !renderer.errors.isEmpty { fail(renderer.errors) }

let times = ["rain-pool": 12.3, "tile-wave": 2.7, "black-hole": 9.0]
for effect in effects {
    let playlist = Playlist([effect], secondsEach: 45, shuffle: false)
    renderer.draw(width: width, height: height, playlist: playlist, time: times[effect.id] ?? 5)
    glFinish()
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    glReadPixels(0, 0, GLsizei(width), GLsizei(height), GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), &pixels)
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                  bytesPerRow: width * 4, bitsPerPixel: 32)!
    for row in 0..<height { // OpenGL returns the bottom row first
        pixels.withUnsafeBufferPointer { source in
            (bitmap.bitmapData! + row * width * 4).update(from: source.baseAddress! + (height - 1 - row) * width * 4, count: width * 4)
        }
    }
    let file = URL(fileURLWithPath: args[3]).appendingPathComponent("\(effect.id).png")
    try! bitmap.representation(using: .png, properties: [:])!.write(to: file)
    print("rendered \(effect.id)")
}

guard let bundle = Bundle(url: URL(fileURLWithPath: args[4])), bundle.load(),
      let type = bundle.principalClass as? ScreenSaverView.Type,
      let saver = type.init(frame: NSRect(x: 0, y: 0, width: width, height: height), isPreview: true) else {
    fail("the .saver bundle does not load")
}
let window = NSWindow(contentRect: saver.frame, styleMask: .borderless, backing: .buffered, defer: false)
window.contentView = saver
saver.startAnimation()
for _ in 0..<30 { saver.animateOneFrame() }
saver.stopAnimation()
if saver.subviews.isEmpty { fail("the screen saver did not start drawing") }
if !saver.hasConfigureSheet || saver.configureSheet == nil { fail("no options window") }
print("the .saver loads, draws and has an options window")

let desktop = NSScreen.main.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
print("desktop picture on this machine: \(desktop?.path ?? "none") readable: \(desktop.flatMap { Wallpaper.read($0) } != nil)")
