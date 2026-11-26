using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

// Finds the wallpaper Windows is showing right now. It is read fresh at every start.
static class Wallpaper
{
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int Left, Top, Right, Bottom; }

    // Only the first methods of the interface are declared; their order matters.
    [ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDesktopWallpaper
    {
        void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorId, [MarshalAs(UnmanagedType.LPWStr)] string path);
        [return: MarshalAs(UnmanagedType.LPWStr)] string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorId);
        [return: MarshalAs(UnmanagedType.LPWStr)] string GetMonitorDevicePathAt(uint index);
        uint GetMonitorDevicePathCount();
        RECT GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitorId);
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern bool SystemParametersInfo(uint action, uint size, StringBuilder value, uint flags);

    // The wallpaper of the monitor at these bounds (monitors can have different ones).
    static string ForMonitor(Rectangle bounds)
    {
        try
        {
            var type = Type.GetTypeFromCLSID(new Guid("C2CF3110-460E-4FC1-B9D0-8A1C0C9CC4BD"));
            var desktop = (IDesktopWallpaper)Activator.CreateInstance(type);
            uint count = desktop.GetMonitorDevicePathCount();
            for (uint i = 0; i < count; i++)
            {
                string id = desktop.GetMonitorDevicePathAt(i);
                try
                {
                    var r = desktop.GetMonitorRECT(id);
                    if (r.Left == bounds.Left && r.Top == bounds.Top) return desktop.GetWallpaper(id);
                }
                catch (COMException) { } // a monitor that is no longer attached
            }
        }
        catch (Exception) { } // fall back to the other ways below
        return null;
    }

    static string Current()
    {
        var path = new StringBuilder(1024);
        return SystemParametersInfo(0x73, (uint)path.Capacity, path, 0) ? path.ToString() : null; // SPI_GETDESKWALLPAPER
    }

    // The wallpaper cropped to fill width x height.
    public static Bitmap Load(Rectangle monitor, int width, int height, string overridePath)
    {
        string own = ForMonitor(monitor), shared = Current();
        var candidates = new List<string>();
        if (overridePath != null) candidates.Add(overridePath);
        candidates.Add(own);
        candidates.Add(shared);
        // Windows' own copy of the picture. Skipped for a plain colour desktop, where it holds an old picture.
        if (!string.IsNullOrEmpty(own) || !string.IsNullOrEmpty(shared))
            candidates.Add(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), @"Microsoft\Windows\Themes\TranscodedWallpaper"));

        foreach (var file in candidates)
        {
            if (string.IsNullOrEmpty(file) || !File.Exists(file)) continue;
            try
            {
                using (var stream = File.OpenRead(file))
                using (var source = Image.FromStream(stream))
                    return Fill(source, width, height);
            }
            catch (Exception) { } // a format Windows can show but this can't read: try the next one
        }
        return Fallback(width, height);
    }

    static Bitmap Fill(Image source, int width, int height)
    {
        var result = new Bitmap(width, height, PixelFormat.Format32bppRgb);
        using (var g = Graphics.FromImage(result))
        using (var edges = new ImageAttributes())
        {
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            edges.SetWrapMode(WrapMode.TileFlipXY); // no dim border from the resize
            float scale = Math.Max((float)width / source.Width, (float)height / source.Height);
            int w = Math.Min(source.Width, (int)Math.Round(width / scale)), h = Math.Min(source.Height, (int)Math.Round(height / scale));
            g.DrawImage(source, new Rectangle(0, 0, width, height),
                (source.Width - w) / 2, (source.Height - h) / 2, w, h, GraphicsUnit.Pixel, edges);
        }
        return result;
    }

    // Used when there is no wallpaper picture (a plain colour desktop).
    static Bitmap Fallback(int width, int height)
    {
        var result = new Bitmap(width, height, PixelFormat.Format32bppRgb);
        using (var g = Graphics.FromImage(result))
        using (var sky = new LinearGradientBrush(new Rectangle(0, 0, width, height), Color.FromArgb(16, 10, 60), Color.FromArgb(10, 110, 130), 60f))
        using (var dot = new SolidBrush(Color.FromArgb(170, 210, 230, 255)))
        {
            g.FillRectangle(sky, 0, 0, width, height);
            var random = new Random(5);
            for (int i = 0; i < 900; i++)
            {
                float size = (float)(random.NextDouble() * height / 300 + 1);
                g.FillEllipse(dot, random.Next(width), random.Next(height), size, size);
            }
        }
        return result;
    }
}
