import AppKit
import OpenGL.GL

// One effect = one file in effects/, the same files the Windows version uses.
struct Effect {
    let id: String
    let name: String
    let source: String

    // All effects in a folder, in file name order.
    static func load(from folder: URL) -> [Effect] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "glsl" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { file in
                guard let source = try? String(contentsOf: file, encoding: .utf8) else { return nil }
                // "01-rain-pool.glsl" -> id "rain-pool"; the number only sets the order
                let stem = file.deletingPathExtension().lastPathComponent
                let id = stem.firstIndex(of: "-").map { String(stem[stem.index(after: $0)...]) } ?? stem
                let first = source.prefix { !$0.isNewline }.trimmingCharacters(in: .whitespaces)
                let name = first.hasPrefix("// name:") ? first.dropFirst(8).trimmingCharacters(in: .whitespaces) : id
                return Effect(id: id, name: name, source: source)
            }
    }
}

// Decides which effect is showing at a given time.
struct Playlist {
    private let fadeSeconds = 1.5
    private let effects: [Effect]
    private let seconds: Double

    init(_ list: [Effect], secondsEach: Int, shuffle: Bool) {
        effects = shuffle ? list.shuffled() : list
        seconds = Double(secondsEach)
    }

    // fade: 0 shows the plain wallpaper, 1 the full effect. Effects fade out and in when they change.
    func at(_ t: Double) -> (effect: Effect, local: Float, fade: Float)? {
        if effects.isEmpty { return nil }
        if effects.count == 1 { return (effects[0], Float(t), Float(min(1, t / fadeSeconds))) }
        let slot = Int(t / seconds)
        let into = t - Double(slot) * seconds
        let fade = max(0, min(1, min(into, seconds - into) / fadeSeconds))
        return (effects[slot % effects.count], Float(into), Float(fade))
    }
}

// Draws the wallpaper through the current effect. Needs a current OpenGL context.
final class Renderer {
    // Shared by all effects: they only define vec3 effect().
    private static let head = """
    #version 120
    uniform sampler2D img;
    uniform float t, fade, asp;
    vec2 uv;
    float hash(float n) { return fract(sin(n) * 43758.5453); }
    #line 1

    """
    private static let foot = """

    void main() {
        uv = gl_TexCoord[0].xy;
        vec3 plain = texture2D(img, uv).rgb;
        gl_FragColor = vec4(mix(plain, clamp(effect(), 0., 1.), fade), 1.);
    }
    """

    private struct Compiled {
        let program: GLuint
        let t, fade, asp: GLint
    }

    private var programs: [String: Compiled] = [:]
    private var texture: GLuint = 0
    private(set) var errors = ""

    init(wallpaper: CGImage, width: Int, height: Int, effects: [Effect]) {
        glGenTextures(1, &texture)
        glBindTexture(GLenum(GL_TEXTURE_2D), texture)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), GL_CLAMP_TO_EDGE)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), GL_CLAMP_TO_EDGE)
        upload(wallpaper, width: width, height: height)
        effects.forEach(compile)
    }

    // The picture cropped to fill width x height. The first row in memory is the top of the picture.
    private func upload(_ image: CGImage, width: Int, height: Int) {
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info) else { return }
        context.interpolationQuality = .high
        let scale = max(CGFloat(width) / CGFloat(image.width), CGFloat(height) / CGFloat(image.height))
        let w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
        context.draw(image, in: CGRect(x: (CGFloat(width) - w) / 2, y: (CGFloat(height) - h) / 2, width: w, height: h))
        glTexImage2D(GLenum(GL_TEXTURE_2D), 0, GL_RGB8, GLsizei(width), GLsizei(height), 0,
                     GLenum(GL_BGRA), GLenum(GL_UNSIGNED_INT_8_8_8_8_REV), context.data)
    }

    private func compile(_ effect: Effect) {
        let shader = glCreateShader(GLenum(GL_FRAGMENT_SHADER))
        (Renderer.head + effect.source + Renderer.foot).withCString { text in
            var pointer: UnsafePointer<GLchar>? = text
            glShaderSource(shader, 1, &pointer, nil)
        }
        glCompileShader(shader)
        var ok: GLint = 0
        glGetShaderiv(shader, GLenum(GL_COMPILE_STATUS), &ok)
        if ok == 0 {
            var log = [GLchar](repeating: 0, count: 4096)
            glGetShaderInfoLog(shader, 4096, nil, &log)
            errors += "\(effect.id): \(String(cString: log))\n"
            return
        }
        let program = glCreateProgram()
        glAttachShader(program, shader)
        glLinkProgram(program)
        glGetProgramiv(program, GLenum(GL_LINK_STATUS), &ok)
        if ok == 0 {
            errors += "\(effect.id): could not link\n"
            return
        }
        programs[effect.id] = Compiled(program: program, t: glGetUniformLocation(program, "t"),
                                       fade: glGetUniformLocation(program, "fade"), asp: glGetUniformLocation(program, "asp"))
    }

    func draw(width: Int, height: Int, playlist: Playlist, time: Double) {
        glViewport(0, 0, GLsizei(width), GLsizei(height))
        glBindTexture(GLenum(GL_TEXTURE_2D), texture)
        if let now = playlist.at(time), let c = programs[now.effect.id] {
            glUseProgram(c.program)
            glUniform1f(c.t, now.local)
            glUniform1f(c.fade, now.fade)
            glUniform1f(c.asp, Float(width) / Float(height))
        } else {
            glUseProgram(0)
            glEnable(GLenum(GL_TEXTURE_2D)) // no working effect: just the wallpaper
        }
        glBegin(GLenum(GL_QUADS))
        glTexCoord2f(0, 0); glVertex2f(-1, 1)
        glTexCoord2f(1, 0); glVertex2f(1, 1)
        glTexCoord2f(1, 1); glVertex2f(1, -1)
        glTexCoord2f(0, 1); glVertex2f(-1, -1)
        glEnd()
    }
}
