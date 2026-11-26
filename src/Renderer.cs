using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Reflection;
using System.Text;

// One effect = one file in effects\, built into the program by build.ps1.
class Effect
{
    public string Id, Name, Source;

    // All built-in effects, in file name order.
    public static readonly List<Effect> All = Load();

    static List<Effect> Load()
    {
        var assembly = Assembly.GetExecutingAssembly();
        var names = new List<string>(assembly.GetManifestResourceNames());
        names.Sort(StringComparer.Ordinal);
        var list = new List<Effect>();
        foreach (var resource in names)
        {
            if (!resource.StartsWith("effect.")) continue;
            string source;
            using (var reader = new StreamReader(assembly.GetManifestResourceStream(resource))) source = reader.ReadToEnd();
            // "effect.01-rain-pool.glsl" -> id "rain-pool"; the number only sets the order
            string file = Path.GetFileNameWithoutExtension(resource.Substring(7));
            string id = file.Substring(file.IndexOf('-') + 1);
            string first = source.Split('\n')[0].Trim();
            string name = first.StartsWith("// name:") ? first.Substring(8).Trim() : id;
            list.Add(new Effect { Id = id, Name = name, Source = source });
        }
        return list;
    }
}

// Decides which effect is showing at a given time.
class Playlist
{
    const double FadeSeconds = 1.5;
    readonly List<Effect> effects;
    readonly double seconds;

    public Playlist(List<Effect> list, int secondsEach, bool shuffle)
    {
        effects = new List<Effect>(list);
        seconds = secondsEach;
        if (!shuffle) return;
        var random = new Random();
        for (int i = effects.Count - 1; i > 0; i--)
        {
            int j = random.Next(i + 1);
            var swap = effects[i]; effects[i] = effects[j]; effects[j] = swap;
        }
    }

    // fade: 0 shows the plain wallpaper, 1 the full effect. Effects fade out and in when they change.
    public Effect At(double t, out float local, out float fade)
    {
        if (effects.Count == 1)
        {
            local = (float)t;
            fade = (float)Math.Min(1, t / FadeSeconds);
            return effects[0];
        }
        long slot = (long)(t / seconds);
        double into = t - slot * seconds;
        local = (float)into;
        fade = (float)Math.Max(0, Math.Min(1, Math.Min(into, seconds - into) / FadeSeconds));
        return effects[(int)(slot % effects.Count)];
    }
}

// Draws the wallpaper through the current effect. One per window (each has its own OpenGL context).
class Renderer
{
    // Shared by all effects: they only define vec3 effect().
    const string Head =
        "#version 120\n" +
        "uniform sampler2D img;\n" +
        "uniform float t, fade, asp;\n" +
        "vec2 uv;\n" +
        "float hash(float n) { return fract(sin(n) * 43758.5453); }\n" +
        "#line 1\n";
    const string Foot =
        "\nvoid main() {\n" +
        "    uv = gl_TexCoord[0].xy;\n" +
        "    vec3 plain = texture2D(img, uv).rgb;\n" +
        "    gl_FragColor = vec4(mix(plain, clamp(effect(), 0., 1.), fade), 1.);\n" +
        "}\n";

    class Compiled { public uint Program; public int T, Fade, Asp; }

    readonly Dictionary<string, Compiled> programs = new Dictionary<string, Compiled>();
    public readonly StringBuilder Errors = new StringBuilder();
    GL.ObjectFn useProgram;
    GL.Uniform1fFn uniform;

    public Renderer(Bitmap wallpaper)
    {
        uint texture;
        GL.glGenTextures(1, out texture);
        GL.glBindTexture(GL.TEXTURE_2D, texture);
        GL.glTexParameteri(GL.TEXTURE_2D, GL.MIN_FILTER, (int)GL.LINEAR);
        GL.glTexParameteri(GL.TEXTURE_2D, GL.MAG_FILTER, (int)GL.LINEAR);
        GL.glTexParameteri(GL.TEXTURE_2D, GL.WRAP_S, (int)GL.CLAMP_TO_EDGE);
        GL.glTexParameteri(GL.TEXTURE_2D, GL.WRAP_T, (int)GL.CLAMP_TO_EDGE);
        var data = wallpaper.LockBits(new Rectangle(0, 0, wallpaper.Width, wallpaper.Height), ImageLockMode.ReadOnly, PixelFormat.Format32bppRgb);
        GL.glTexImage2D(GL.TEXTURE_2D, 0, 0x8051, wallpaper.Width, wallpaper.Height, 0, GL.BGRA, GL.UNSIGNED_BYTE, data.Scan0);
        wallpaper.UnlockBits(data);
        Compile();
    }

    void Compile()
    {
        var createShader = GL.Load<GL.CreateShaderFn>("glCreateShader");
        useProgram = GL.Load<GL.ObjectFn>("glUseProgram");
        if (createShader == null || useProgram == null)
        {
            Errors.AppendLine("This graphics driver has no shader support.");
            return;
        }
        var shaderSource = GL.Load<GL.ShaderSourceFn>("glShaderSource");
        var compile = GL.Load<GL.ObjectFn>("glCompileShader");
        var shaderStatus = GL.Load<GL.GetStatusFn>("glGetShaderiv");
        var shaderLog = GL.Load<GL.GetLogFn>("glGetShaderInfoLog");
        var createProgram = GL.Load<GL.CreateProgramFn>("glCreateProgram");
        var attach = GL.Load<GL.AttachFn>("glAttachShader");
        var link = GL.Load<GL.ObjectFn>("glLinkProgram");
        var programStatus = GL.Load<GL.GetStatusFn>("glGetProgramiv");
        var location = GL.Load<GL.UniformLocationFn>("glGetUniformLocation");
        uniform = GL.Load<GL.Uniform1fFn>("glUniform1f");

        foreach (var effect in Effect.All)
        {
            uint shader = createShader(GL.FRAGMENT_SHADER);
            shaderSource(shader, 1, new[] { Head + effect.Source + Foot }, IntPtr.Zero);
            compile(shader);
            int ok;
            shaderStatus(shader, GL.COMPILE_STATUS, out ok);
            if (ok == 0)
            {
                var log = new byte[4096];
                int length;
                shaderLog(shader, log.Length, out length, log);
                Errors.AppendLine(effect.Id + ": " + Encoding.ASCII.GetString(log, 0, length));
                continue;
            }
            uint program = createProgram();
            attach(program, shader);
            link(program);
            programStatus(program, GL.LINK_STATUS, out ok);
            if (ok == 0) { Errors.AppendLine(effect.Id + ": could not link"); continue; }
            programs[effect.Id] = new Compiled
            {
                Program = program, T = location(program, "t"), Fade = location(program, "fade"), Asp = location(program, "asp")
            };
        }
    }

    public void Draw(int width, int height, Playlist playlist, double t)
    {
        if (width < 1 || height < 1) return;
        GL.glViewport(0, 0, width, height);
        float local, fade;
        var effect = playlist.At(t, out local, out fade);
        Compiled c;
        if (programs.TryGetValue(effect.Id, out c))
        {
            useProgram(c.Program);
            uniform(c.T, local);
            uniform(c.Fade, fade);
            uniform(c.Asp, (float)width / height);
        }
        else
        {
            if (useProgram != null) useProgram(0);
            GL.glEnable(GL.TEXTURE_2D); // without shaders: just the wallpaper
        }
        GL.glBegin(GL.QUADS);
        GL.glTexCoord2f(0, 0); GL.glVertex2f(-1, 1);
        GL.glTexCoord2f(1, 0); GL.glVertex2f(1, 1);
        GL.glTexCoord2f(1, 1); GL.glVertex2f(1, -1);
        GL.glTexCoord2f(0, 1); GL.glVertex2f(-1, -1);
        GL.glEnd();
    }
}
