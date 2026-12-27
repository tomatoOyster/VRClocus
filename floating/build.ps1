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
    'System.dll',
    'System.Core.dll',
    'System.Drawing.dll',
    'System.Windows.Forms.dll',
    'System.Web.Extensions.dll'
) | ForEach-Object { '/r:' + (Join-Path $fw $_) }
$out = Join-Path $releaseDir 'VRClocusFloat.exe'
& $csc /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 `
    $refs `
    ('/out:' + $out) `
    (Join-Path $PSScriptRoot 'FloatingCard.cs')
if ($LASTEXITCODE -ne 0) { throw 'Floating card compilation failed.' }
Write-Output ('Built: ' + $out)
