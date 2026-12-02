# Package the Windows release through the engine's packager. No publishing.
# Building needs your own disk image and bios\disksys.rom (see README.md); the zip
# never contains either, a capture file or saves.
#   powershell -File tools\make_release.ps1 [-Ingest] [-Captures FILE] [-SkipBuild] [-BuildDir build_release]
# -Ingest first runs the routes on a headless build and merges the RAM code they
# ran into the capture file (captures contain game bytes and stay private).
param([string]$Rom, [string]$Bios, [string]$BuildDir='build_release', [string]$EngineRoot, [string]$RecompUi, [switch]$SkipBuild,
      [string]$Captures='', [switch]$Ingest, [string]$ArchiveName='SuperMarioBros2JapanFDSRecomp-windows-x64.zip')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if (-not $EngineRoot) { $EngineRoot=Join-Path $root 'fdsrecomp/external/nesrecomp' }
$disk=if ($Rom) { $Rom } else { Join-Path $root 'Super Mario Bros. 2 (Japan) (Debug Value 0).fds' }
$biosArgs=if ($Bios) { @("-DNESRECOMP_FDS_BIOS=$Bios") } else { @() }
if ($Ingest -and -not $Captures) { $Captures=Join-Path $root 'cyc_captures.txt' }
if ($Captures) { $Captures=[IO.Path]::GetFullPath($Captures) }
if ($Ingest) {
    $ingest=Join-Path $root 'build_ingest'
    $pre=if (Test-Path -LiteralPath $Captures) { "-DNESRECOMP_CYCLE_CAPTURES=$Captures" } else { '-DNESRECOMP_CYCLE_CAPTURES=' }
    & (Join-Path $EngineRoot 'tools/build_cycle_windows.ps1') -ProjectRoot $root -Rom $disk -BuildDir $ingest -EngineRoot $EngineRoot -RecompUi $RecompUi -CMakeArgs (@('-DNESRECOMP_HEADLESS=ON', $pre) + $biosArgs)
    $exe=Get-ChildItem -LiteralPath $ingest -Recurse -Filter 'SuperMarioBros2JapanFDSRecomp.exe' | Where-Object { $_.FullName -notmatch '\CMakeFiles\' } | Select-Object -First 1
    Push-Location $root
    try { python (Join-Path $EngineRoot 'tools/cyc/run_routes.py') $exe.FullName --capture-log $Captures; if ($LASTEXITCODE) { throw "routes failed ($LASTEXITCODE)" } }
    finally { Pop-Location }
}
$cmakeArgs=@('-DNESRECOMP_CYCLE_CAPTURES=')
if ($Captures) {
    if (-not (Test-Path -LiteralPath $Captures)) { throw "Explicit capture file does not exist: $Captures" }
    $cmakeArgs=@("-DNESRECOMP_CYCLE_CAPTURES=$Captures")
}
$cmakeArgs += $biosArgs
$extra=@{}
foreach ($doc in 'PERMISSIONS.md','WINDOWS-RUNTIME.md') { $extra[$doc]=Join-Path $root $doc }
& (Join-Path $EngineRoot 'tools/package_cycle_windows.ps1') -ProjectRoot $root -Target 'SuperMarioBros2JapanFDSRecomp' -Title 'Super Mario Bros. 2 (Japan)' -BuildDir $BuildDir -Rom $disk -EngineRoot $EngineRoot -RecompUi $RecompUi -SkipBuild:$SkipBuild -CMakeArgs $cmakeArgs -ArchiveName $ArchiveName -AdditionalFiles $extra -ReadmeText @'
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

Widescreen is on by default (Fit to screen). Choose 16:9, 21:9 or 32:9 on the
Mods page, or turn it off for 4:3.

License: PolyForm Noncommercial 1.0.0 (Game-LICENSE.txt). Super Mario Bros. 2 and the
Famicom Disk System are trademarks of Nintendo; not affiliated with Nintendo.
'@
