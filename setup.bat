@echo off
setlocal

:: fdsrecomp/ and recomp-ui/ are git submodules pinned by this repo.
git submodule update --init fdsrecomp recomp-ui
if errorlevel 1 exit /b 1
git -C fdsrecomp submodule update --init --recursive external/nesrecomp
if errorlevel 1 ( echo Error: submodule update failed & exit /b 1 )

if not exist "bios\disksys.rom" echo Missing bios\disksys.rom - supply your own FDS BIOS dump (see bios\disksys.toml).
if not exist "Super Mario Bros. 2 (Japan) (Debug Value 0).fds" echo Missing Super Mario Bros. 2 (Japan) (Debug Value 0).fds - supply your own disk image (see game.toml).

echo Ready - fdsrecomp + recomp-ui checked out at their pinned commits.
echo Build: cmake -S . -B build ^&^& cmake --build build --config Release
