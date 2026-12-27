#requires -Version 5.1
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$sourceDir = $PSScriptRoot
$guiRelease = Join-Path $root 'gui\build\windows\x64\runner\Release'
$distDir = Join-Path $root 'dist'
$workDir = Join-Path $root 'build\installer'
$payloadDir = Join-Path $workDir 'payload'
$payloadZip = Join-Path $workDir 'VrcClockPayload.zip'
$manifestPath = Join-Path $sourceDir 'app.manifest'
$iconPath = Join-Path $root 'gui\windows\runner\resources\app_icon.ico'
$version = '2.1.0'
$setupPath = Join-Path $distDir ('VRClocus_Setup_' + $version + '.exe')

if (-not (Test-Path -LiteralPath (Join-Path $guiRelease 'VRClocus.exe'))) {
    throw 'GUI release build not found. Run "flutter build windows --release" in the gui directory first.'
}
if (-not (Test-Path -LiteralPath $iconPath)) {
    throw 'Application icon app_icon.ico was not found.'
}

$floatSource = Join-Path $root 'floating\FloatingCard.cs'
$floatExe = Join-Path $guiRelease 'VRClocusFloat.exe'
$locationSource = Join-Path $root 'location\VRClocusLocation.cs'
$locationExe = Join-Path $guiRelease 'VRClocusLocation.exe'
$fileDialogSource = Join-Path $root 'filedialog\FileDialog.cs'
$fileDialogExe = Join-Path $guiRelease 'VRClocusFileDialog.exe'

$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) {
    throw 'Could not find the .NET Framework 4.x csc.exe compiler.'
}
$fw = Split-Path -Parent $csc
$refs = @(
    'System.dll',
    'System.Core.dll',
    'System.Drawing.dll',
    'System.Windows.Forms.dll',
    'System.IO.Compression.dll',
    'System.IO.Compression.FileSystem.dll'
) | ForEach-Object { '/r:' + (Join-Path $fw $_) }

# 0. Compile the independent native floating translation card next to the GUI.
$floatRefs = $refs + @('/r:' + (Join-Path $fw 'System.Web.Extensions.dll'))
& $csc /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 `
    ('/win32icon:' + $iconPath) `
    $floatRefs `
    ('/out:' + $floatExe) `
    $floatSource
if ($LASTEXITCODE -ne 0) { throw 'Floating card compilation failed.' }

# 0b. Compile the Windows Geolocator helper used by the location page.
$locationWinmd = Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\UnionMetadata' -Directory -ErrorAction SilentlyContinue |
    ForEach-Object { Join-Path $_.FullName 'Windows.winmd' } |
    Where-Object { Test-Path -LiteralPath $_ } |
    Select-Object -First 1
if (-not $locationWinmd) {
    throw 'Windows SDK Windows.winmd was not found; install the Windows SDK to compile the location helper.'
}
$extraLocationRefs = @(
    (Join-Path $fw 'System.Web.Extensions.dll'),
    (Join-Path $fw 'System.Runtime.dll'),
    (Join-Path $fw 'System.Runtime.WindowsRuntime.dll'),
    $locationWinmd
) | ForEach-Object { '/r:' + $_ }
$locationRefs = $refs + $extraLocationRefs
& $csc /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 `
    ('/win32icon:' + $iconPath) `
    $locationRefs `
    ('/out:' + $locationExe) `
    $locationSource
if ($LASTEXITCODE -ne 0) { throw 'Location helper compilation failed.' }

# 0c. Compile the native Save/Open file dialog helper for settings backup.
& $csc /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 `
    ('/win32icon:' + $iconPath) `
    $refs `
    ('/out:' + $fileDialogExe) `
    $fileDialogSource
if ($LASTEXITCODE -ne 0) { throw 'File dialog helper compilation failed.' }

# 0d. Compile the SteamVR OpenVR HUD helper (needs g++/MinGW-w64).
$vrBuild = Join-Path $root 'vr\build.ps1'
if (-not (Test-Path -LiteralPath $vrBuild)) {
    throw 'SteamVR HUD build script vr\build.ps1 was not found.'
}
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $vrBuild
if ($LASTEXITCODE -ne 0) { throw 'SteamVR HUD helper compilation failed.' }

if (Test-Path -LiteralPath $workDir) {
    Remove-Item -LiteralPath $workDir -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $payloadDir, $distDir | Out-Null

# 1. Stage GUI files.
Copy-Item -Path (Join-Path $guiRelease '*') -Destination $payloadDir -Recurse -Force

# 2. Compile the uninstaller into the payload.
$uninstallerPath = Join-Path $payloadDir 'uninstall.exe'
& $csc /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 `
    ('/win32manifest:' + $manifestPath) `
    ('/win32icon:' + $iconPath) `
    $refs `
    ('/out:' + $uninstallerPath) `
    (Join-Path $sourceDir 'Common.cs') `
    (Join-Path $sourceDir 'Uninstaller.cs')
if ($LASTEXITCODE -ne 0) { throw 'Uninstaller compilation failed.' }

# 3. Build the embedded payload zip.
if (Test-Path -LiteralPath $payloadZip) { Remove-Item -LiteralPath $payloadZip -Force }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory(
    $payloadDir,
    $payloadZip,
    [System.IO.Compression.CompressionLevel]::Optimal,
    $false)

# 4. Compile the single-file installer with the payload as a manifest resource.
if (Test-Path -LiteralPath $setupPath) { Remove-Item -LiteralPath $setupPath -Force }
& $csc /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 `
    ('/win32manifest:' + $manifestPath) `
    ('/win32icon:' + $iconPath) `
    $refs `
    ('/resource:' + $payloadZip + ',' + 'VrcClockPayload.zip') `
    ('/out:' + $setupPath) `
    (Join-Path $sourceDir 'Common.cs') `
    (Join-Path $sourceDir 'Installer.cs')
if ($LASTEXITCODE -ne 0) { throw 'Installer compilation failed.' }

$size = (Get-Item -LiteralPath $setupPath).Length
Write-Output ('Built: ' + $setupPath)
Write-Output ('Size: {0:N2} MB' -f ($size / 1MB))
