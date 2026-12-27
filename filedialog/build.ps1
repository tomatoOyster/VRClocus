#requires -Version 5.1
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$releaseDir = Join-Path $root 'gui\build\windows\x64\runner\Release'
if (-not (Test-Path -LiteralPath (Join-Path $releaseDir 'VRClocus.exe'))) {
    throw 'Build the Flutter Windows release first.'
}
$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) {
    throw 'Could not find the .NET Framework 4.x csc.exe compiler.'
}
$fw = Split-Path -Parent $csc
$refs = @(
    (Join-Path $fw 'System.dll'),
    (Join-Path $fw 'System.Drawing.dll'),
    (Join-Path $fw 'System.Windows.Forms.dll')
) | ForEach-Object { '/r:' + $_ }
$out = Join-Path $releaseDir 'VRClocusFileDialog.exe'
& $csc /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 `
    $refs `
    ('/out:' + $out) `
    (Join-Path $PSScriptRoot 'FileDialog.cs')
if ($LASTEXITCODE -ne 0) { throw 'File dialog helper compilation failed.' }
Write-Output ('Built: ' + $out)
