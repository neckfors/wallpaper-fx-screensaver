# Builds WallpaperFX.scr with the C# compiler that is already part of Windows.
$ErrorActionPreference = 'Stop'
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
# every file in effects\ becomes an effect in the program
$effects = Get-ChildItem "$PSScriptRoot\effects\*.glsl" | ForEach-Object { "/resource:$($_.FullName),effect.$($_.Name)" }
$sources = Get-ChildItem "$PSScriptRoot\src\*.cs" | ForEach-Object { $_.FullName }
New-Item -ItemType Directory -Force "$PSScriptRoot\bin" | Out-Null
& $csc /nologo /codepage:65001 /target:winexe /optimize+ "/out:$PSScriptRoot\bin\WallpaperFX.scr" `
    "/win32manifest:$PSScriptRoot\app.manifest" "/win32icon:$PSScriptRoot\app.ico" `
    /r:System.Windows.Forms.dll /r:System.Drawing.dll $effects $sources
if ($LASTEXITCODE -ne 0) { throw 'Build failed' }
Write-Host "Built $PSScriptRoot\bin\WallpaperFX.scr"
