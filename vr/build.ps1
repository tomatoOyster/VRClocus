#requires -Version 5.1
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$releaseDir = Join-Path $root 'gui\build\windows\x64\runner\Release'
$gpp = (Get-Command g++ -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $gpp) {
    throw 'g++ (MinGW-w64) was not found. Install MSYS2/MinGW-w64 or add g++ to PATH to compile the SteamVR HUD helper.'
}
$openvr = Join-Path $PSScriptRoot 'third_party\openvr'
$source = Join-Path $PSScriptRoot 'VRClocusVRHud.cpp'
$out = Join-Path $releaseDir 'VRClocusVRHud.exe'
$dll = Join-Path $openvr 'bin\win64\openvr_api.dll'
$lib = Join-Path $openvr 'lib\win64\openvr_api.lib'
& $gpp -std=c++17 -O2 -mwindows -DUNICODE -D_UNICODE -DNOMINMAX `
    ('-I' + (Join-Path $openvr 'headers')) `
    $source `
    $lib `
    -lgdiplus -lshlwapi -lole32 -luuid -static-libgcc -static-libstdc++ `
    -o $out
if ($LASTEXITCODE -ne 0) { throw 'SteamVR HUD helper compilation failed.' }
Copy-Item -LiteralPath $dll -Destination (Join-Path $releaseDir 'openvr_api.dll') -Force
Copy-Item -LiteralPath (Join-Path $openvr 'LICENSE') -Destination (Join-Path $releaseDir 'openvr_LICENSE.txt') -Force
Write-Output ('Built: ' + $out)
