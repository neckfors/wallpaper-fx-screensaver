using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Security;
using System.Windows.Forms;

// OpenGL bindings (ships with Windows and the graphics driver).
[SuppressUnmanagedCodeSecurity]
static class GL
{
    public const uint QUADS = 7, TEXTURE_2D = 0x0DE1, COLOR_BUFFER_BIT = 0x4000, BGRA = 0x80E1, UNSIGNED_BYTE = 0x1401,
        LINEAR = 0x2601, MIN_FILTER = 0x2801, MAG_FILTER = 0x2800, WRAP_S = 0x2802, WRAP_T = 0x2803, CLAMP_TO_EDGE = 0x812F,
        FRAGMENT_SHADER = 0x8B30, COMPILE_STATUS = 0x8B81, LINK_STATUS = 0x8B82;
    const string Lib = "opengl32.dll";
    [DllImport(Lib)] public static extern void glViewport(int x, int y, int w, int h);
    [DllImport(Lib)] public static extern void glClearColor(float r, float g, float b, float a);
    [DllImport(Lib)] public static extern void glClear(uint mask);
    [DllImport(Lib)] public static extern void glEnable(uint cap);
    [DllImport(Lib)] public static extern void glBegin(uint mode);
    [DllImport(Lib)] public static extern void glEnd();
    [DllImport(Lib)] public static extern void glVertex2f(float x, float y);
    [DllImport(Lib)] public static extern void glTexCoord2f(float u, float v);
    [DllImport(Lib)] public static extern void glGenTextures(int n, out uint id);
    [DllImport(Lib)] public static extern void glBindTexture(uint target, uint id);
    [DllImport(Lib)] public static extern void glTexParameteri(uint target, uint name, int value);
    [DllImport(Lib)] public static extern void glTexImage2D(uint target, int level, int internalFormat, int w, int h, int border, uint format, uint type, IntPtr pixels);
    [DllImport(Lib)] public static extern void glReadPixels(int x, int y, int w, int h, uint format, uint type, IntPtr pixels);
    [DllImport(Lib)] public static extern void glFinish();
    [DllImport(Lib)] public static extern IntPtr wglCreateContext(IntPtr dc);
    [DllImport(Lib)] public static extern bool wglMakeCurrent(IntPtr dc, IntPtr rc);
    [DllImport(Lib)] static extern IntPtr wglGetProcAddress(string name);

    // Functions newer than OpenGL 1.1 are looked up from the driver.
    public delegate bool SwapIntervalFn(int interval);
    public delegate uint CreateShaderFn(uint type);
    public delegate void ShaderSourceFn(uint shader, int count, [MarshalAs(UnmanagedType.LPArray, ArraySubType = UnmanagedType.LPStr)] string[] source, IntPtr lengths);
    public delegate void ObjectFn(uint id);
    public delegate void AttachFn(uint program, uint shader);
    public delegate void GetStatusFn(uint id, uint name, out int value);
    public delegate void GetLogFn(uint id, int max, out int length, [Out] byte[] log);
    public delegate uint CreateProgramFn();
    public delegate int UniformLocationFn(uint program, [MarshalAs(UnmanagedType.LPStr)] string name);
    public delegate void Uniform1fFn(int location, float value);

    // Returns null when the driver doesn't have the function. Needs a current context.
    public static T Load<T>(string name) where T : class
    {
        IntPtr p = wglGetProcAddress(name);
        return p == IntPtr.Zero ? null : (T)(object)Marshal.GetDelegateForFunctionPointer(p, typeof(T));
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct PixelFormat
    {
        public ushort Size, Version;
        public uint Flags;
        public byte PixelType, ColorBits, R, Rs, G, Gs, B, Bs, A, As, Accum, Ar, Ag, Ab, Aa, Depth, Stencil, Aux, Layer, Reserved;
        public uint LayerMask, VisibleMask, DamageMask;
    }
    [DllImport("gdi32.dll")] public static extern int ChoosePixelFormat(IntPtr dc, ref PixelFormat f);
    [DllImport("gdi32.dll")] public static extern bool SetPixelFormat(IntPtr dc, int format, ref PixelFormat f);
    [DllImport("gdi32.dll")] public static extern bool SwapBuffers(IntPtr dc);
    [DllImport("user32.dll")] public static extern IntPtr GetDC(IntPtr hwnd);
}

// A window that the graphics card draws into.
class GLForm : Form
{
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);

    readonly IntPtr parent;
    public IntPtr DC, RC;
    public Renderer Renderer;

    public GLForm(Rectangle bounds, IntPtr parentWindow)
    {
        parent = parentWindow;
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        AutoScaleMode = AutoScaleMode.None;
        ShowInTaskbar = false;
        Bounds = bounds;
        Text = Program.AppName;
        SetStyle(ControlStyles.Opaque | ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint, true);
    }

    protected override CreateParams CreateParams
    {
        get
        {
            var p = base.CreateParams;
            p.ClassStyle |= 0x20; // CS_OWNDC
            if (parent != IntPtr.Zero)
            {
                RECT r;
                GetClientRect(parent, out r);
                p.Parent = parent;
                p.Style = 0x40000000 | 0x10000000 | 0x06000000; // child, visible, clip
                p.ExStyle = 0;
                p.X = 0; p.Y = 0; p.Width = r.Right; p.Height = r.Bottom;
            }
            return p;
        }
    }

    public void InitGL(int swapInterval, Bitmap wallpaper)
    {
        DC = GL.GetDC(Handle);
        var f = new GL.PixelFormat { Size = 40, Version = 1, Flags = 0x25, ColorBits = 32 }; // window, OpenGL, double buffer
        GL.SetPixelFormat(DC, GL.ChoosePixelFormat(DC, ref f), ref f);
        RC = GL.wglCreateContext(DC);
        if (RC == IntPtr.Zero || !GL.wglMakeCurrent(DC, RC)) throw new InvalidOperationException("OpenGL is not available.");
        var interval = GL.Load<GL.SwapIntervalFn>("wglSwapIntervalEXT");
        if (interval != null) interval(swapInterval);
        Renderer = new Renderer(wallpaper);
    }

    public void Render(Playlist playlist, double t)
    {
        GL.wglMakeCurrent(DC, RC);
        Renderer.Draw(ClientSize.Width, ClientSize.Height, playlist, t);
    }
}
