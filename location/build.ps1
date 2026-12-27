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
$winmd = Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\UnionMetadata' -Directory -ErrorAction SilentlyContinue |
    ForEach-Object { Join-Path $_.FullName 'Windows.winmd' } |
    Where-Object { Test-Path -LiteralPath $_ } |
    Select-Object -First 1
if (-not $winmd) {
    throw 'Windows SDK Windows.winmd was not found; install the Windows SDK to compile the location helper.'
}
$refs = @(
    (Join-Path $fw 'System.dll'),
    (Join-Path $fw 'System.Core.dll'),
    (Join-Path $fw 'System.Web.Extensions.dll'),
    (Join-Path $fw 'System.Runtime.dll'),
    (Join-Path $fw 'System.Runtime.WindowsRuntime.dll'),
    $winmd
) | ForEach-Object { '/r:' + $_ }
$out = Join-Path $releaseDir 'VRClocusLocation.exe'
& $csc /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 `
    $refs `
    ('/out:' + $out) `
    (Join-Path $PSScriptRoot 'VRClocusLocation.cs')
if ($LASTEXITCODE -ne 0) { throw 'Location helper compilation failed.' }
Write-Output ('Built: ' + $out)
