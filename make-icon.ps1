# Draws the app icon: a framed landscape picture with water ripples and tiles breaking loose.
# Writes app.ico (several sizes) and docs\icon.png (256 px).
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function New-Color($hex, $alpha = 255) {
    [Drawing.Color]::FromArgb($alpha, [Convert]::ToInt32($hex.Substring(0, 2), 16), [Convert]::ToInt32($hex.Substring(2, 2), 16), [Convert]::ToInt32($hex.Substring(4, 2), 16))
}
function New-RoundPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $d = 2 * $r
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure(); , $p
}
function New-Points($list) {
    , ([Drawing.PointF[]]@(for ($i = 0; $i -lt $list.Count; $i += 2) { New-Object Drawing.PointF($list[$i], $list[$i + 1]) }))
}

# drawn on a 256 x 256 grid and scaled to each size
function New-IconBitmap([int]$size) {
    $bmp = New-Object Drawing.Bitmap($size, $size)
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
    $g.ScaleTransform($size / 256, $size / 256)

    $back = New-RoundPath 8 8 240 240 52
    $sky = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.RectangleF(0, 0, 256, 256)), (New-Color '172554'), (New-Color '0e7490'), 90.0)
    $g.FillPath($sky, $back)
    $g.SetClip($back)

    # sun and hills
    $sun = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.RectangleF(58, 44, 72, 72)), (New-Color 'fde68a'), (New-Color 'fb923c'), 90.0)
    $g.FillEllipse($sun, 58, 46, 68, 68)
    $far = New-Object Drawing.SolidBrush((New-Color '2dd4bf'))
    $g.FillPolygon($far, (New-Points @(8, 168, 86, 100, 150, 160, 190, 128, 248, 172, 248, 176, 8, 176)))
    $near = New-Object Drawing.SolidBrush((New-Color '0f766e'))
    $g.FillPolygon($near, (New-Points @(8, 176, 52, 142, 112, 176)))

    # water with ripple rings
    $water = New-Object Drawing.SolidBrush((New-Color '0b3a63'))
    $g.FillRectangle($water, 8, 168, 240, 80)
    foreach ($ring in @(@(34, 235), @(62, 160), @(90, 90))) {
        $pen = New-Object Drawing.Pen((New-Color 'a5f3fc' $ring[1]), 7)
        $g.DrawEllipse($pen, [float](104 - $ring[0]), [float](208 - $ring[0] * .3), [float](2 * $ring[0]), [float](.6 * $ring[0]))
        $pen.Dispose()
    }

    # tiles breaking loose from the top right corner
    foreach ($tile in @(@(184, 54, 36, 14, 'f472b6'), @(150, 40, 24, -18, 'c084fc'), @(206, 104, 24, 32, '818cf8'), @(168, 92, 15, -8, 'f9a8d4'))) {
        $state = $g.Save()
        $g.TranslateTransform($tile[0], $tile[1]); $g.RotateTransform($tile[3])
        $brush = New-Object Drawing.SolidBrush((New-Color $tile[4]))
        $shape = New-RoundPath (-$tile[2] / 2) (-$tile[2] / 2) $tile[2] $tile[2] 5
        $g.FillPath($brush, $shape)
        $g.Restore($state)
    }
    $g.ResetClip()
    $edge = New-Object Drawing.Pen((New-Color 'ffffff' 70), 4)
    $g.DrawPath($edge, $back)
    $g.Dispose()
    , $bmp
}

function Get-Png($bmp) {
    $stream = New-Object IO.MemoryStream
    $bmp.Save($stream, [Drawing.Imaging.ImageFormat]::Png)
    , $stream.ToArray()
}

# Small sizes are stored as plain bitmaps (read by everything), 256 px as PNG.
function Get-Dib($bmp) {
    $n = $bmp.Width
    $stream = New-Object IO.MemoryStream
    $w = New-Object IO.BinaryWriter($stream)
    $w.Write([int]40); $w.Write([int]$n); $w.Write([int](2 * $n)); $w.Write([int16]1); $w.Write([int16]32)
    foreach ($i in 1..6) { $w.Write([int]0) }
    for ($y = $n - 1; $y -ge 0; $y--) { for ($x = 0; $x -lt $n; $x++) { $w.Write([int]$bmp.GetPixel($x, $y).ToArgb()) } }
    $maskRow = [int]([Math]::Floor(($n + 31) / 32)) * 4
    $w.Write((New-Object byte[] ($maskRow * $n)))
    $w.Flush()
    , $stream.ToArray()
}

$sizes = 16, 24, 32, 48, 64, 256
$images = @(foreach ($s in $sizes) {
    $bmp = New-IconBitmap $s
    if ($s -eq 256) { , (Get-Png $bmp) } else { , (Get-Dib $bmp) }
    $bmp.Dispose()
})

$file = New-Object IO.MemoryStream
$out = New-Object IO.BinaryWriter($file)
$out.Write([int16]0); $out.Write([int16]1); $out.Write([int16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $dim = [byte]($sizes[$i] % 256)
    $out.Write($dim); $out.Write($dim); $out.Write([byte]0); $out.Write([byte]0)
    $out.Write([int16]1); $out.Write([int16]32); $out.Write([int]$images[$i].Length); $out.Write([int]$offset)
    $offset += $images[$i].Length
}
foreach ($image in $images) { $out.Write([byte[]]$image) }
$out.Flush()
[IO.File]::WriteAllBytes("$PSScriptRoot\app.ico", $file.ToArray())

New-Item -ItemType Directory -Force "$PSScriptRoot\docs" | Out-Null
$big = New-IconBitmap 256
$big.Save("$PSScriptRoot\docs\icon.png", [Drawing.Imaging.ImageFormat]::Png)
$big.Dispose()
Write-Host 'Wrote app.ico and docs\icon.png'
