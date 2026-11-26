import AppKit
import OpenGL.GL

// The surface the effects are drawn on. It is a Core Animation layer because newer macOS versions run screen
// savers inside another process, where a separate OpenGL view can stay black.
final class EffectLayer: CAOpenGLLayer {
    // Called with the size in pixels while the layer's OpenGL context is current.
    var drawFrame: ((Int, Int) -> Void)?

    override init() {
        super.init()
        isAsynchronous = false // draws only when the screen saver asks for the next frame
    }

    override init(layer: Any) {
        super.init(layer: layer)
        drawFrame = (layer as? EffectLayer)?.drawFrame
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func draw(inCGLContext context: CGLContextObj, pixelFormat: CGLPixelFormatObj,
                       forLayerTime time: CFTimeInterval, displayTime: UnsafePointer<CVTimeStamp>?) {
        CGLSetCurrentContext(context)
        var viewport = [GLint](repeating: 0, count: 4)
        glGetIntegerv(GLenum(GL_VIEWPORT), &viewport)
        drawFrame?(max(1, Int(viewport[2])), max(1, Int(viewport[3])))
        super.draw(inCGLContext: context, pixelFormat: pixelFormat, forLayerTime: time, displayTime: displayTime)
    }
}
