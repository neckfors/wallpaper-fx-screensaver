using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Windows.Forms;
using Microsoft.Win32;

// Saved for the current user in the registry.
class Settings
{
    const string Key = @"Software\neckfors\WallpaperFX";

    // Turned-off effects are saved (not turned-on ones), so effects added later start turned on.
    public readonly List<string> Disabled = new List<string>();
    public int Seconds = 45;
    public bool Shuffle;

    public static Settings Load()
    {
        var s = new Settings();
        using (var key = Registry.CurrentUser.OpenSubKey(Key))
        {
            if (key == null) return s;
            s.Disabled.AddRange(Convert.ToString(key.GetValue("Disabled", "")).Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries));
            var seconds = key.GetValue("Seconds") as int?;
            if (seconds != null) s.Seconds = Math.Max(10, Math.Min(600, seconds.Value));
            s.Shuffle = (key.GetValue("Shuffle") as int?) == 1;
        }
        return s;
    }

    public void Save()
    {
        using (var key = Registry.CurrentUser.CreateSubKey(Key))
        {
            key.SetValue("Disabled", string.Join(",", Disabled.ToArray()));
            key.SetValue("Seconds", Seconds, RegistryValueKind.DWord);
            key.SetValue("Shuffle", Shuffle ? 1 : 0, RegistryValueKind.DWord);
        }
    }

    public Playlist CreatePlaylist()
    {
        var chosen = Effect.All.FindAll(e => !Disabled.Contains(e.Id));
        if (chosen.Count == 0) chosen = Effect.All;
        return new Playlist(chosen, Seconds, Shuffle);
    }
}

// The window behind the Settings button in Windows' screen saver dialog.
class SettingsForm : Form
{
    const string SupportUrl = "https://paypal.me/neckfors", ProjectUrl = "https://github.com/neckfors/wallpaper-fx-screensaver";

    public SettingsForm()
    {
        var settings = Settings.Load();
        SuspendLayout();
        AutoScaleDimensions = new SizeF(96, 96);
        AutoScaleMode = AutoScaleMode.Dpi;
        Font = new Font("Segoe UI", 9f);
        Text = Program.AppName + " settings";
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = MinimizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(340, 330);

        Add(new Label { Text = "Effects" }, 16, 14, 308, 20);
        var list = new CheckedListBox { CheckOnClick = true, IntegralHeight = false };
        foreach (var effect in Effect.All) list.Items.Add(effect.Name, !settings.Disabled.Contains(effect.Id));
        Add(list, 16, 36, 308, 110);

        Add(new Label { Text = "Seconds per effect" }, 16, 160, 150, 22);
        var seconds = new NumericUpDown { Minimum = 10, Maximum = 600, Increment = 5, Value = settings.Seconds };
        Add(seconds, 254, 157, 70, 24);
        var shuffle = new CheckBox { Text = "Random order", Checked = settings.Shuffle };
        Add(shuffle, 16, 188, 308, 24);
        Add(new Label { Text = "Uses your current desktop wallpaper.", ForeColor = SystemColors.GrayText }, 16, 220, 308, 20);

        Add(Link("♥ Support the author", SupportUrl), 16, 248, 160, 20);
        Add(Link("About, version " + Program.Version, ProjectUrl), 176, 248, 148, 20).TextAlign = ContentAlignment.TopRight;

        var ok = new Button { Text = "OK" };
        var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel };
        Add(ok, 158, 286, 80, 28);
        Add(cancel, 244, 286, 80, 28);
        AcceptButton = ok;
        CancelButton = cancel;
        cancel.Click += delegate { Close(); };
        ok.Click += delegate
        {
            if (list.CheckedItems.Count == 0)
            {
                MessageBox.Show(this, "Turn on at least one effect.", Program.AppName);
                return;
            }
            // keep turned-off ids this version doesn't know about
            for (int i = 0; i < Effect.All.Count; i++)
            {
                settings.Disabled.Remove(Effect.All[i].Id);
                if (!list.GetItemChecked(i)) settings.Disabled.Add(Effect.All[i].Id);
            }
            settings.Seconds = (int)seconds.Value;
            settings.Shuffle = shuffle.Checked;
            settings.Save();
            Close();
        };
        ResumeLayout(false);
    }

    T Add<T>(T control, int x, int y, int width, int height) where T : Control
    {
        control.SetBounds(x, y, width, height);
        Controls.Add(control);
        return control;
    }

    static LinkLabel Link(string text, string url)
    {
        var link = new LinkLabel { Text = text };
        link.LinkClicked += delegate { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); };
        return link;
    }
}
