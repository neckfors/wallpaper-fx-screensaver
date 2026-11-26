#!/bin/sh
# Renders every effect and loads the built screen saver. Run build.sh first.
set -e
cd "$(dirname "$0")/.."
mkdir -p bin/mac/shots
swiftc -module-name snapshot -framework ScreenSaver -framework AppKit -framework OpenGL \
    mac/Sources/Renderer.swift mac/Sources/Wallpaper.swift mac/test/main.swift -o bin/mac/snapshot
# docs/rain-pool.png is made from a sample picture, so no real wallpaper is involved
bin/mac/snapshot effects docs/rain-pool.png bin/mac/shots bin/mac/WallpaperFX.saver
lipo -info bin/mac/WallpaperFX.saver/Contents/MacOS/WallpaperFX
codesign --verify --strict bin/mac/WallpaperFX.saver
