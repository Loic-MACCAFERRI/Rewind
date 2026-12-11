@echo off
rem Builds RewindLauncher.exe with the C# compiler that comes with Windows
rem (.NET Framework 4): no extra tools needed. Run it from this folder.
set CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
"%CSC%" /nologo /target:winexe /optimize+ /codepage:65001 /win32icon:icon.ico /out:RewindLauncher.exe ^
  /reference:System.IO.Compression.dll /reference:System.IO.Compression.FileSystem.dll ^
  /reference:System.Windows.Forms.dll /reference:System.Drawing.dll RewindLauncher.cs
