#!/bin/sh
# Builds WallpaperFX.saver for Apple and Intel Macs. Needs Apple's command line tools.
set -e
cd "$(dirname "$0")/.."
saver=bin/mac/WallpaperFX.saver
rm -rf bin/mac
mkdir -p "$saver/Contents/MacOS" "$saver/Contents/Resources/effects"

for arch in arm64 x86_64; do
    swiftc -O -module-name WallpaperFX -target "$arch-apple-macos11.0" \
        -emit-library -Xlinker -bundle -framework ScreenSaver -framework AppKit -framework OpenGL \
        mac/Sources/*.swift -o "bin/mac/WallpaperFX-$arch"
done
lipo -create bin/mac/WallpaperFX-arm64 bin/mac/WallpaperFX-x86_64 -output "$saver/Contents/MacOS/WallpaperFX"
rm bin/mac/WallpaperFX-arm64 bin/mac/WallpaperFX-x86_64

cp mac/Info.plist "$saver/Contents/Info.plist"
cp effects/*.glsl "$saver/Contents/Resources/effects/"

# the picture in the screen saver list, and the app icon
sips -z 58 90 docs/black-hole.png --out "$saver/Contents/Resources/thumbnail.png" >/dev/null
sips -z 116 180 docs/black-hole.png --out "$saver/Contents/Resources/thumbnail@2x.png" >/dev/null
sips -s format icns docs/icon.png --out "$saver/Contents/Resources/AppIcon.icns" >/dev/null

codesign --force --sign - "$saver" # "ad hoc" signature: required to run, but not an Apple-verified developer
ditto -c -k --keepParent "$saver" bin/mac/WallpaperFX-mac.zip
echo "Built $saver"
