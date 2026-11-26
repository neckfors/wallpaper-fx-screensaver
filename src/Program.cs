using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Wallpaper FX")]
[assembly: AssemblyProduct("Wallpaper FX")]
[assembly: AssemblyCompany("neckfors")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

static class Program
{
    public const string AppName = "Wallpaper FX", Version = "1.0";

    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);

    static bool quit;

    [STAThread]
    static void Main(string[] args)
    {
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        string mode = args.Length > 0 ? args[0].ToLowerInvariant() : "/c";
        if (mode == "/s") RunFullScreen(null);
        else if (mode == "/bench") RunFullScreen(args[1]);
        else if (mode.StartsWith("/p") && args.Length > 1) RunPreview(new IntPtr(long.Parse(args[1])));
        // development: /shot out.png effect-id seconds [picture] [width height]
        else if (mode == "/shot")
            Snapshot(args[1], args[2], double.Parse(args[3], CultureInfo.InvariantCulture), args.Length > 4 ? args[4] : null,
                args.Length > 6 ? int.Parse(args[5]) : 1920, args.Length > 6 ? int.Parse(args[6]) : 1080);
        else Application.Run(new SettingsForm());
    }

    // benchFile: when set, runs for 7 seconds, ignores input and writes the frame rate to that file.
    static void RunFullScreen(string benchFile)
    {
        Point start = Cursor.Position;
        var clock = new Stopwatch();
        var views = new List<GLForm>();
        var screens = new List<Screen>(Screen.AllScreens);
        screens.Sort((a, b) => a.Primary.CompareTo(b.Primary)); // primary last
        var playlist = Settings.Load().CreatePlaylist();
        Action exit = delegate { if (benchFile == null) quit = true; };
        foreach (var screen in screens)
        {
            var view = new GLForm(screen.Bounds, IntPtr.Zero) { TopMost = true, BackColor = Color.Black };
            view.KeyDown += delegate { exit(); };
            view.MouseDown += delegate { exit(); };
            view.MouseWheel += delegate { exit(); };
            view.MouseMove += delegate
            {
                var p = Cursor.Position;
                if (!clock.IsRunning || clock.ElapsedMilliseconds < 700) start = p;
                else if (Math.Abs(p.X - start.X) + Math.Abs(p.Y - start.Y) > 12) exit();
            };
            view.FormClosed += delegate { quit = true; };
            using (var picture = Wallpaper.Load(screen.Bounds, screen.Bounds.Width, screen.Bounds.Height, null))
            {
                view.Show();
                view.Bounds = screen.Bounds;
                // only the primary monitor waits for vertical sync, so extra monitors don't halve the frame rate
                view.InitGL(screen.Primary ? 1 : 0, picture);
            }
            views.Add(view);
        }
        views[views.Count - 1].Activate();
        Cursor.Hide();
        clock.Start();

        var gaps = new List<double>();
        double previous = 0;
        timeBeginPeriod(1); // lets Sleep(1) really mean about 1 ms
        double frameStart = 0;
        while (!quit)
        {
            // normally vertical sync sets the pace; if the driver ignores it, don't run the graphics card flat out
            while (clock.Elapsed.TotalSeconds - frameStart < 1.0 / 240) Thread.Sleep(1);
            frameStart = clock.Elapsed.TotalSeconds;
            Application.DoEvents();
            if (quit) break;
            double t = clock.Elapsed.TotalSeconds;
            foreach (var v in views) v.Render(playlist, t);
            foreach (var v in views) GL.SwapBuffers(v.DC);
            GL.glFinish(); // don't queue frames ahead; keeps motion timing even
            if (benchFile == null) continue;
            double ms = clock.Elapsed.TotalMilliseconds;
            if (ms > 1000) gaps.Add(ms - previous);
            previous = ms;
            if (ms > 7000) quit = true;
        }
        Cursor.Show();
        if (benchFile != null && gaps.Count > 0)
        {
            gaps.Sort();
            double sum = 0;
            foreach (var g in gaps) sum += g;
            File.WriteAllText(benchFile, string.Format(CultureInfo.InvariantCulture, "frames={0} fps={1:F1} p99ms={2:F1} maxms={3:F1} errors={4}",
                gaps.Count, 1000 * gaps.Count / sum, gaps[(int)(gaps.Count * .99)], gaps[gaps.Count - 1], views[0].Renderer.Errors));
        }
    }

    // The small monitor in the Windows screen saver settings dialog.
    static void RunPreview(IntPtr parent)
    {
        var view = new GLForm(Rectangle.Empty, parent);
        view.Show();
        var size = view.ClientSize;
        using (var picture = Wallpaper.Load(Screen.PrimaryScreen.Bounds, Math.Max(1, size.Width), Math.Max(1, size.Height), null))
            view.InitGL(1, picture);
        var playlist = Settings.Load().CreatePlaylist();
        var clock = Stopwatch.StartNew();
        while (IsWindow(parent) && !view.IsDisposed)
        {
            Application.DoEvents();
            if (view.IsDisposed) break;
            view.Render(playlist, clock.Elapsed.TotalSeconds);
            GL.SwapBuffers(view.DC);
            Thread.Sleep(10);
        }
    }

    // Renders one frame of one effect to a PNG file. Shader errors go to <file>.log.
    static void Snapshot(string path, string effectId, double t, string picturePath, int width, int height)
    {
        var chosen = Effect.All.FindAll(e => e.Id == effectId);
        var playlist = new Playlist(chosen, 45, false);
        using (var view = new GLForm(new Rectangle(-32000, -32000, width, height), IntPtr.Zero))
        {
            view.Show();
            int w = view.ClientSize.Width, h = view.ClientSize.Height;
            using (var picture = Wallpaper.Load(Screen.PrimaryScreen.Bounds, w, h, picturePath))
                view.InitGL(0, picture);
            File.WriteAllText(path + ".log", string.Format("effects={0} size={1}x{2} {3}", Effect.All.Count, w, h, view.Renderer.Errors));
            view.Render(playlist, t);
            using (var bmp = new Bitmap(w, h, PixelFormat.Format32bppRgb))
            {
                var data = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, bmp.PixelFormat);
                GL.glReadPixels(0, 0, w, h, GL.BGRA, GL.UNSIGNED_BYTE, data.Scan0);
                bmp.UnlockBits(data);
                bmp.RotateFlip(RotateFlipType.RotateNoneFlipY);
                bmp.Save(path, ImageFormat.Png);
            }
        }
    }
}
