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

func render(_ effect: Effect, at time: Double) -> [UInt8] {
    renderer.draw(width: width, height: height, playlist: Playlist([effect], secondsEach: 45, shuffle: false), time: time)
    glFinish()
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    glReadPixels(0, 0, GLsizei(width), GLsizei(height), GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), &pixels)
    return pixels
}

// Average difference (0 to 255) per colour between two rendered frames.
func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
    var sum = 0
    for i in 0..<a.count where i % 4 != 3 { sum += abs(Int(a[i]) - Int(b[i])) }
    return Double(sum) / Double(width * height * 3)
}

// At time 0 the effect is faded out, so the frame must match the picture: right way up, right colours.
let plain = render(effects[0], at: 0)
let original = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: args[2])))!
var off = 0.0, samples = 0.0
for y in stride(from: 5, to: height, by: 10) {
    for x in stride(from: 5, to: width, by: 10) {
        let want = original.colorAt(x: x * original.pixelsWide / width, y: y * original.pixelsHigh / height)!
        let i = ((height - 1 - y) * width + x) * 4 // OpenGL returns the bottom row first
        for (channel, value) in [want.redComponent, want.greenComponent, want.blueComponent].enumerated() {
            off += abs(Double(plain[i + channel]) - Double(value) * 255)
            samples += 1
        }
    }
}
print("rendered plain wallpaper, difference from the picture: \(off / samples)")
if off / samples > 8 { fail("the wallpaper is not drawn correctly") }

for effect in effects {
    let pixels = render(effect, at: times[effect.id] ?? 5)
    let change = difference(pixels, plain)
    print("rendered \(effect.id), changes the wallpaper by \(change)")
    if change < 1 { fail("\(effect.id) has no visible effect") }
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
guard let surface = saver.layer?.sublayers?.compactMap({ $0 as? CAOpenGLLayer }).first else {
    fail("the screen saver did not start drawing")
}
// Draw one frame through the saver's own layer, into the off-screen buffer, starting from black.
context.makeCurrentContext()
glBindFramebufferEXT(GLenum(GL_FRAMEBUFFER_EXT), framebuffer)
glViewport(0, 0, GLsizei(width), GLsizei(height))
glClearColor(0, 0, 0, 1)
glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
let current = CGLGetCurrentContext()!
surface.draw(inCGLContext: current, pixelFormat: CGLGetPixelFormat(current)!, forLayerTime: 0, displayTime: nil)
glFinish()
var frame = [UInt8](repeating: 0, count: width * height * 4)
glReadPixels(0, 0, GLsizei(width), GLsizei(height), GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), &frame)
let black = [UInt8](repeating: 0, count: width * height * 4)
print("the saver's layer draws, brightness \(difference(frame, black))")
if difference(frame, black) < 3 { fail("the saver's layer draws only black") }

// macOS may ask for the options window more than once; its buttons must keep working.
guard saver.hasConfigureSheet, let first = saver.configureSheet, let second = saver.configureSheet else { fail("no options window") }
if first !== second { fail("the options window changes between requests") }
func buttons(in view: NSView) -> [NSButton] {
    return view.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons(in: $0) }
}
let ok = buttons(in: first.contentView!).first { $0.title == "OK" }
if ok?.target == nil { fail("the OK button does nothing") }
first.contentView!.layoutSubtreeIfNeeded()
print("the .saver loads, draws and has an options window of size \(first.frame.size)")
let desktop = NSScreen.main.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
print("desktop picture on this machine: \(desktop?.path ?? "none") readable: \(desktop.flatMap { Wallpaper.read($0) } != nil)")
