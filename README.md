# <img src="docs/icon.png" width="40" alt=""> Wallpaper FX

A screensaver for Windows (and [Mac](#mac)) that takes **your current desktop wallpaper** and brings it to life.
Change your wallpaper and the screensaver uses the new one the next time it starts.
Install, Settings, Good to know and Build below are about Windows.

| Rain Pool | Tile Wave | Black Hole |
|---|---|---|
| ![Rain Pool](docs/rain-pool.png) | ![Tile Wave](docs/tile-wave.png) | ![Black Hole](docs/black-hole.png) |
| Raindrops ripple the picture like water. | Tiles flip over in a diagonal wave. | A wandering black hole bends the picture. |

## Install

1. Download `WallpaperFX.zip` from the [latest release](https://github.com/neckfors/wallpaper-fx-screensaver/releases/latest).
2. Unzip `WallpaperFX.scr` into a folder where it can stay (Windows runs it from there).
3. Right-click the file and choose **Install**. (On Windows 11 it may be under **Show more options**.)
4. In the window that opens, set the wait time and press **OK**.

Right-click the file and choose **Test** to try it right away. Move the mouse or press a key to leave.

The program is not code-signed, so Windows may warn about it or block it. If you'd rather not run
a downloaded program, build it yourself from this source (see below).

## Settings

Press **Settings** in the Windows screen saver window to choose which effects play, how many seconds
each one lasts, and whether the order is random. The effects fade through your plain wallpaper when they change.

![Settings window](docs/settings.png)

## Good to know

- Needs Windows 10 or 11 and a graphics card with OpenGL 2.0.
- With several monitors, each one shows its own wallpaper. The picture is cropped to fill the screen.
- A video or live wallpaper from another program isn't used; you get the picture Windows itself has set.
  With a plain colour desktop, the screensaver draws its own night sky.
- Nothing is sent anywhere. The wallpaper is only read on your computer.
- To remove it, pick another screensaver and delete the file.

## Build

No downloads needed; it uses the C# compiler that is already part of Windows:

```powershell
powershell -ExecutionPolicy Bypass -File build.ps1
```

The result is `bin\WallpaperFX.scr`. The icon is drawn by `make-icon.ps1`.

## Mac

The Mac version has the same effects and settings. It needs macOS 11 or newer, on Apple or Intel processors.

**On the first try on a real Mac, version 1.0 showed a black screen. Version 1.0.1 aims to fix that and is not yet confirmed on a real Mac.** It is built and checked automatically on a GitHub Mac: every
effect renders, and the screen saver file loads, draws and opens its options window.

1. Download `WallpaperFX-mac.zip` from the [latest release](https://github.com/neckfors/wallpaper-fx-screensaver/releases/latest).
2. Unzip it and double-click `WallpaperFX.saver` to install it.
3. Pick **Wallpaper FX** in the screen saver settings. **Options** there chooses the effects, the seconds
   per effect and random order.

To build it yourself instead, install Apple's command line tools (`xcode-select --install`), download this
source, and run this in its folder. The result is `bin/mac/WallpaperFX.saver`. The source is in `mac/`.

```sh
sh mac/build.sh
```

- The app is not verified by Apple, so macOS blocks the downloaded copy until you allow it
  in **System Settings → Privacy & Security**.
- macOS may not let a screen saver read your desktop picture, and moving (aerial or dynamic) wallpapers
  may not match. If the picture can't be read or is one plain colour, you get a night sky instead.

## Add an effect

Each effect is one small GLSL file in `effects\`, used by both Windows and Mac.
Add a file, for example `04-my-effect.glsl`, and build again.
It shows up in the screensaver and in Settings. The number sets the order.

```glsl
// name: My Effect
vec3 effect() {
    return texture2D(img, uv + vec2(sin(uv.y * 20. + t) * .01, 0.)).rgb;
}
```

The first line is the name shown in Settings. These are ready to use:

| Name | Meaning |
|---|---|
| `img` | the wallpaper |
| `uv` | position on the screen, 0 to 1, from the top left |
| `t` | seconds since the effect started |
| `asp` | screen width divided by height |
| `hash(n)` | a random-looking number from 0 to 1 |

Fading in and out is handled for you. To check one frame without starting the screensaver:

```powershell
.\bin\WallpaperFX.scr /shot C:\temp\frame.png my-effect 5
```

Shader errors are written to `frame.png.log`.

## Support

If you like the app, you can support the author on [PayPal](https://paypal.me/neckfors). Thank you!
