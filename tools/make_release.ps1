<#
make_release.ps1 -- build and zip the Windows release.

  release\SuperMarioBros2JapanFDSRecomp-windows-x64.zip
    SuperMarioBros2JapanFDSRecomp.exe, SDL2.dll, the VC++ runtime DLLs, assets\, mods\packages\,
    README.txt, LICENSE.txt, PERMISSIONS.md, WINDOWS-RUNTIME.md

The zip never contains a disk image, the BIOS, a capture file or saves. Building
needs your own disk image and bios\disksys.rom (see README.md). The program
carries their recompiled code only; check_embedded_data.py refuses a program
that carries any other byte of them or a build-machine path. The player
supplies both files again at run time.

Default native RAM views are derived from the supplied disk image and the
checked-in observed-PC/profile metadata; no private capture file is required.
Explicit -Captures or -Ingest can supplement those views. Captures contain game
bytes and stay private. -Ingest runs the original routes before compiling them.

Publish after smoke-testing the zip from a scratch directory:
  gh release create vX.Y.Z release\SuperMarioBros2JapanFDSRecomp-windows-x64.zip --title "vX.Y.Z" --notes-file <notes.md>

Usage: powershell -File tools\make_release.ps1 [-Ingest] [-Captures FILE] [-SkipBuild] [-BuildDir build_release]
#>
param(
  [string]$BuildDir = 'build_release',
  [switch]$SkipBuild,
  [string]$CMake = '',
  [string]$Captures = '',
  [switch]$Ingest,
  [string]$ArchiveName = 'SuperMarioBros2JapanFDSRecomp-windows-x64.zip'
)
$ErrorActionPreference = 'Stop'
$name = 'SuperMarioBros2JapanFDSRecomp'
$root = Split-Path -Parent $PSScriptRoot
$build = if ([IO.Path]::IsPathRooted($BuildDir)) { $BuildDir } else { Join-Path $root $BuildDir }
$out = Join-Path $root 'release'
if ([IO.Path]::GetFileName($ArchiveName) -ne $ArchiveName) { throw 'ArchiveName must be a filename.' }
# Visual Studio's CMake: another cmake on PATH (e.g. MSYS2's) has no VS generator.
if (-not $CMake) {
  $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
  if (Test-Path $vswhere) {
    $vsroot = & $vswhere -latest -products * -property installationPath
    $candidate = Join-Path $vsroot 'Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
    if (Test-Path $candidate) { $CMake = $candidate }
  }
  if (-not $CMake) { $CMake = 'cmake' }
}

if ($Ingest -and -not $Captures) { $Captures = Join-Path $root 'cyc_captures.txt' }
if ($Captures) { $Captures = [IO.Path]::GetFullPath($Captures) }
if ($Ingest) {
  # Capture pass: a headless build (with whatever captures exist) runs every route.
  $ingestBuild = Join-Path $root 'build_ingest'
  $pre = if (Test-Path $Captures) { "-DNESRECOMP_CYCLE_CAPTURES=$Captures" } else { '-DNESRECOMP_CYCLE_CAPTURES=' }
  & $CMake -S $root -B $ingestBuild -G 'Visual Studio 17 2022' -A x64 -DNESRECOMP_HEADLESS=ON $pre
  if ($LASTEXITCODE -ne 0) { throw "ingest configure failed ($LASTEXITCODE)" }
  & $CMake --build $ingestBuild --config Release --parallel
  if ($LASTEXITCODE -ne 0) { throw "ingest build failed ($LASTEXITCODE)" }
  $headless = Get-ChildItem -LiteralPath $ingestBuild -Recurse -Filter "$name.exe" | Where-Object { $_.FullName -notmatch '\\CMakeFiles\\' } | Select-Object -First 1
  python (Join-Path $root 'routes\run_routes.py') $headless.FullName --capture-log $Captures
  if ($LASTEXITCODE -ne 0) { throw "routes failed ($LASTEXITCODE)" }
}
$capArg = '-DNESRECOMP_CYCLE_CAPTURES='
if ($Captures -and (Test-Path -LiteralPath $Captures)) { $capArg = "-DNESRECOMP_CYCLE_CAPTURES=$Captures"; Write-Host "Additional private views: $Captures" }
elseif ($Captures) { throw "Explicit capture file does not exist: $Captures" }
else { Write-Host 'Native views: deriving the qualified default recipe from the supplied disk image.' }

if (-not $SkipBuild) {
  & $CMake -S $root -B $build -G 'Visual Studio 17 2022' -A x64 -DNESRECOMP_DEV_UI=OFF -DNESRECOMP_HEADLESS=OFF -DNESRECOMP_BUILD_INPUT_PATHS=OFF -DNESRECOMP_ENABLE_TRACE:BOOL=OFF $capArg
  if ($LASTEXITCODE -ne 0) { throw "configure failed ($LASTEXITCODE)" }
  & $CMake --build $build --config Release --parallel
  if ($LASTEXITCODE -ne 0) { throw "build failed ($LASTEXITCODE)" }
}
$cache = Join-Path $build 'CMakeCache.txt'
if (-not (Select-String -LiteralPath $cache -Pattern '^NESRECOMP_DEV_UI:BOOL=OFF$' -Quiet)) {
  throw 'refusing to package a build with NESRECOMP_DEV_UI on'
}
if (-not (Select-String -LiteralPath $cache -Pattern '^NESRECOMP_ENABLE_TRACE:BOOL=OFF$' -Quiet)) {
  throw 'refusing to package a diagnostic build'
}
$exe = Get-ChildItem -LiteralPath $build -Recurse -Filter "$name.exe" | Where-Object { $_.FullName -notmatch '\\CMakeFiles\\' } |
       Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $exe) { throw "no $name.exe under $build" }
$bin = $exe.DirectoryName
foreach ($need in @('SDL2.dll', 'assets', 'mods\packages')) {
  if (-not (Test-Path (Join-Path $bin $need))) { throw "missing $need beside $($exe.FullName)" }
}

New-Item -ItemType Directory -Force -Path $out | Out-Null
$stage = Join-Path $out ('stage-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $stage | Out-Null
Copy-Item $exe.FullName, (Join-Path $bin 'SDL2.dll') $stage
foreach ($dll in 'msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll') {
  Copy-Item -LiteralPath (Join-Path $bin $dll) -Destination $stage
}
Copy-Item -Recurse (Join-Path $bin 'assets') $stage
# Mod packages only; mods\state.toml is the player's selection, never shipped.
New-Item -ItemType Directory -Force (Join-Path $stage 'mods') | Out-Null
Copy-Item -Recurse (Join-Path $bin 'mods\packages') (Join-Path $stage 'mods')
Copy-Item (Join-Path $root 'LICENSE') (Join-Path $stage 'LICENSE.txt')
Copy-Item (Join-Path $root 'PERMISSIONS.md') (Join-Path $stage 'PERMISSIONS.md')
Copy-Item (Join-Path $root 'WINDOWS-RUNTIME.md') (Join-Path $stage 'WINDOWS-RUNTIME.md')
@'
Super Mario Bros. 2 (Japan) - FDS Static Recompilation
======================================================

A native PC build of Super Mario Bros. 2 for the Famicom Disk System, produced by
statically recompiling its 6502 code with fdsrecomp (github.com/mstan/fdsrecomp).
The real FDS BIOS runs: you see the Nintendo boot screen and the disk load.

No game data is included. You need:
  - the disk image "Super Mario Bros. 2 (Japan) (Debug Value 0).fds"
    (SHA-1 3b8c8998b4887d6dd676965943d69a320738ab9c)
  - the FDS BIOS (any file name; 8192 bytes, CRC32 5E607DCF)

1. Run SuperMarioBros2JapanFDSRecomp.exe and select the disk image.
2. Settings > System > Select BIOS... and pick the BIOS (remembered in config.ini).
3. Play.

Keys: arrows, Z = A, X = B, Enter = Start, Backslash = Select,
D = Disk, Escape = Menu, Tab = fast-forward. Controller: A/X = A/B, LB = Disk, RB = Menu.
Disk: press once to see the drive state; press again while it shows to swap sides.
Rebind everything on the launcher's Controls page.

Widescreen (experimental, off by default): enable it on the launcher's Mods
screen or in the in-game menu's Mods section. Fit window, 16:9, 21:9 or 32:9.

License: PolyForm Noncommercial 1.0.0 (LICENSE.txt). Super Mario Bros. 2 and the
Famicom Disk System are trademarks of Nintendo; not affiliated with Nintendo.
'@ | Set-Content -Encoding utf8 (Join-Path $stage 'README.txt')

$banned = Get-ChildItem -LiteralPath $stage -Recurse -File | Where-Object {
  $_.Extension -in '.fds', '.qd', '.rom', '.nes', '.ips', '.fdssave', '.sav' -or $_.Name -match 'capture|config\.ini|rom\.cfg|^state\.toml$'
}
if ($banned) { throw "refusing to package: $($banned.FullName -join ', ')" }
# The program may carry the game's compiled code, never its other bytes
# (graphics, tables, text, BIOS data) or the build machine's paths.
$found = Select-String -LiteralPath $cache -Pattern '^_?Python3_EXECUTABLE:[^=]+=(.+)$' | Select-Object -First 1
$python = if ($found) { $found.Matches[0].Groups[1].Value.Trim() } else { 'python' }
$checker = Join-Path $root 'fdsrecomp/external/nesrecomp/tools/check_embedded_data.py'
& $python $checker --exe (Join-Path $stage "$name.exe") --build-dir $build --json (Join-Path $out 'embedded-data.json')
if ($LASTEXITCODE -ne 0) { throw 'refusing to package: the program carries image data or a build path (see release\embedded-data.json)' }

$zip = Join-Path $out $ArchiveName
if (Test-Path $zip) { Remove-Item -Force $zip }
# Windows PowerShell's Compress-Archive writes backslash entry names; the
# engine's archiver writes portable '/' names and verifies every entry.
. (Join-Path $root 'fdsrecomp/external/nesrecomp/tools/release_windows_common.ps1')
New-VerifiedReleaseArchive $stage $zip
Write-Host "wrote $zip"
$stageAbsolute = [IO.Path]::GetFullPath($stage)
$outPrefix = [IO.Path]::GetFullPath($out).TrimEnd('\') + '\'
if (-not $stageAbsolute.StartsWith($outPrefix, [StringComparison]::OrdinalIgnoreCase)) {
  throw "Refusing cleanup outside release directory: $stageAbsolute"
}
Remove-Item -LiteralPath $stageAbsolute -Recurse -Force
