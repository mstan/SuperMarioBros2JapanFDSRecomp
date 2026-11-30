# Windows runtime

The Windows x64 package carries the Microsoft C++ runtime DLLs the executable
needs (`MSVCP140.dll`, `VCRUNTIME140.dll`, `VCRUNTIME140_1.dll`), so no
separate Visual C++ redistributable install is required. They come from the
licensed Visual Studio redistributable directory of the compiler that built
the release (`tools/make_release.ps1`). v0.0.3 was the first package to
include them.

The package holds no disk image, BIOS, player settings or saves. The
executable contains the game's recompiled program code; `tools/make_release.ps1`
refuses to package it if it carries any other byte of the disk image or BIOS
(graphics, tables, text, BIOS data) or a path of the build machine
(`fdsrecomp/external/nesrecomp/tools/check_embedded_data.py`).
