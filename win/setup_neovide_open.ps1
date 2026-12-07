[CmdletBinding()]
param(
    [switch]$Uninstall,
    [string]$BuiltExe
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$srcDir = Join-Path $PSScriptRoot "neovide-open"
$srcPath = Join-Path $srcDir "main.c"
$binDir = Join-Path $HOME ".local\bin"
$exePath = Join-Path $binDir "neovide-open.exe"

$appDisplayName = "Neovide (Single Instance)"
$progId = "NeovideOpen.File"
$appKeyName = "NeovideOpen"

$extensions = @(
    ".txt", ".md", ".markdown", ".rst", ".log", ".csv", ".tsv",
    ".json", ".jsonc", ".yaml", ".yml", ".toml", ".ini", ".cfg", ".conf", ".env",
    ".xml", ".html", ".htm", ".css", ".scss",
    ".js", ".mjs", ".cjs", ".jsx", ".ts", ".mts", ".cts", ".tsx",
    ".lua", ".vim", ".py", ".rb", ".go", ".rs", ".zig",
    ".c", ".h", ".cpp", ".cc", ".cxx", ".hpp", ".cs", ".java", ".kt",
    ".sh", ".bash", ".zsh", ".ps1", ".psm1", ".psd1", ".bat", ".cmd",
    ".sql", ".graphql", ".proto", ".dockerfile", ".gitignore", ".gitattributes", ".editorconfig"
)

function Notify-ShellAssocChanged {
    if (-not ("DotfilesShellNotify" -as [type])) {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class DotfilesShellNotify {
    [DllImport("shell32.dll")]
    public static extern void SHChangeNotify(int wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);
}
"@
    }
    # SHCNE_ASSOCCHANGED = 0x08000000, SHCNF_IDLIST = 0x0000
    [DotfilesShellNotify]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
}

function Resolve-RealNeovideExe {
    $scoopReal = Join-Path $HOME "scoop\apps\neovide\current\neovide.exe"
    if (Test-Path -LiteralPath $scoopReal) {
        return $scoopReal
    }
    $cmd = Get-Command neovide.exe -ErrorAction SilentlyContinue
    if ($cmd) {
        $shimFile = [System.IO.Path]::ChangeExtension($cmd.Source, ".shim")
        if (Test-Path -LiteralPath $shimFile) {
            $match = Select-String -LiteralPath $shimFile -Pattern '^\s*path\s*=\s*"?([^"]+)"?' | Select-Object -First 1
            if ($match -and (Test-Path -LiteralPath $match.Matches[0].Groups[1].Value)) {
                return $match.Matches[0].Groups[1].Value
            }
        }
        return $cmd.Source
    }
    return $null
}

function Copy-IconResources {
    param(
        [Parameter(Mandatory)][string]$SourceExe,
        [Parameter(Mandatory)][string]$TargetExe
    )

    if (-not ("DotfilesIconCopier" -as [type])) {
        Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class DotfilesIconCopier {
    private const uint LOAD_LIBRARY_AS_DATAFILE = 0x00000002;
    private static readonly IntPtr RT_ICON = new IntPtr(3);
    private static readonly IntPtr RT_GROUP_ICON = new IntPtr(14);

    private delegate bool EnumResNameProc(IntPtr hModule, IntPtr lpszType, IntPtr lpszName, IntPtr lParam);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr LoadLibraryEx(string lpFileName, IntPtr hFile, uint dwFlags);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool FreeLibrary(IntPtr hModule);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern bool EnumResourceNames(IntPtr hModule, IntPtr lpszType, EnumResNameProc lpEnumFunc, IntPtr lParam);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr FindResource(IntPtr hModule, IntPtr lpName, IntPtr lpType);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr LoadResource(IntPtr hModule, IntPtr hResInfo);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr LockResource(IntPtr hResData);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint SizeofResource(IntPtr hModule, IntPtr hResInfo);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr BeginUpdateResource(string pFileName, bool bDeleteExistingResources);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern bool UpdateResource(IntPtr hUpdate, IntPtr lpType, IntPtr lpName, ushort wLanguage, byte[] lpData, uint cbData);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool EndUpdateResource(IntPtr hUpdate, bool fDiscard);

    private static bool IsIntResource(IntPtr ptr) {
        return ((ulong)ptr.ToInt64() >> 16) == 0;
    }

    public static bool Copy(string sourceExe, string targetExe) {
        IntPtr src = LoadLibraryEx(sourceExe, IntPtr.Zero, LOAD_LIBRARY_AS_DATAFILE);
        if (src == IntPtr.Zero) return false;
        IntPtr upd = IntPtr.Zero;
        try {
            var icons = new List<Tuple<IntPtr, IntPtr, byte[]>>();
            Action<IntPtr> collect = (IntPtr type) => {
                EnumResourceNames(src, type, (hMod, lpType, lpName, lParam) => {
                    IntPtr res = FindResource(hMod, lpName, lpType);
                    if (res == IntPtr.Zero) return true;
                    uint size = SizeofResource(hMod, res);
                    IntPtr hGlobal = LoadResource(hMod, res);
                    IntPtr ptr = LockResource(hGlobal);
                    if (ptr != IntPtr.Zero && size > 0) {
                        byte[] data = new byte[size];
                        Marshal.Copy(ptr, data, 0, (int)size);
                        IntPtr key = IsIntResource(lpName) ? lpName : Marshal.StringToHGlobalUni(Marshal.PtrToStringUni(lpName));
                        icons.Add(Tuple.Create(lpType, key, data));
                    }
                    return true;
                }, IntPtr.Zero);
            };

            collect(RT_ICON);
            collect(RT_GROUP_ICON);
            if (icons.Count == 0) return false;

            upd = BeginUpdateResource(targetExe, false);
            if (upd == IntPtr.Zero) return false;
            bool ok = true;
            foreach (var item in icons) {
                if (!UpdateResource(upd, item.Item1, item.Item2, 0, item.Item3, (uint)item.Item3.Length)) {
                    ok = false;
                }
                if (!IsIntResource(item.Item2)) {
                    Marshal.FreeHGlobal(item.Item2);
                }
            }
            bool ended = EndUpdateResource(upd, !ok);
            upd = IntPtr.Zero;
            return ok && ended;
        } finally {
            if (upd != IntPtr.Zero) EndUpdateResource(upd, true);
            FreeLibrary(src);
        }
    }
}
"@
    }

    return [DotfilesIconCopier]::Copy($SourceExe, $TargetExe)
}

if ($Uninstall) {
    Remove-Item -Path "HKCU:\Software\Classes\Applications\neovide-open.exe" -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -Path "HKCU:\Software\Classes\$progId" -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -Path "HKCU:\Software\$appKeyName" -Recurse -Force -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path "HKCU:\Software\RegisteredApplications" -Name $appKeyName -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $exePath -Force -ErrorAction SilentlyContinue
    Notify-ShellAssocChanged
    Write-Host "Uninstalled neovide-open and removed HKCU registrations." -ForegroundColor Yellow
    return
}

New-Item -ItemType Directory -Path $binDir -Force | Out-Null

if ($BuiltExe) {
    $resolvedExe = (Resolve-Path -LiteralPath $BuiltExe).Path
    Write-Host "Installing $resolvedExe -> $exePath ..." -ForegroundColor Cyan
    Copy-Item -LiteralPath $resolvedExe -Destination $exePath -Force
} elseif (Get-Command make -ErrorAction SilentlyContinue) {
    Write-Host "Building via make ($srcDir) ..." -ForegroundColor Cyan
    & make -C $srcDir build
    if ($LASTEXITCODE -ne 0) {
        throw "make failed (exit code $LASTEXITCODE)."
    }
    Copy-Item -LiteralPath (Join-Path $srcDir "neovide-open.exe") -Destination $exePath -Force
} else {
    if (-not (Get-Command gcc -ErrorAction SilentlyContinue)) {
        throw "gcc not found on PATH. Run .\win\setup_apps.ps1 first."
    }
    Write-Host "Building $exePath ..." -ForegroundColor Cyan
    & gcc -mwindows -municode -O2 -Wall -Wextra -o $exePath $srcPath -lshell32 -luser32 -lkernel32
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to compile $srcPath (exit code $LASTEXITCODE)."
    }
}

$realNeovide = Resolve-RealNeovideExe
$iconSpec = "`"$exePath`",0"
if ($realNeovide) {
    if (Copy-IconResources -SourceExe $realNeovide -TargetExe $exePath) {
        Write-Host "Embedded Neovide icon from $realNeovide." -ForegroundColor DarkGray
    } else {
        $iconSpec = "`"$realNeovide`",0"
    }
}

$openCmd = "`"$exePath`" `"%1`""

# 1. Applications\neovide-open.exe (Open With menu)
$appReg = "HKCU:\Software\Classes\Applications\neovide-open.exe"
New-Item -Path "$appReg\DefaultIcon" -Force | Out-Null
New-Item -Path "$appReg\shell\open\command" -Force | Out-Null
New-Item -Path "$appReg\SupportedTypes" -Force | Out-Null
Set-ItemProperty -Path $appReg -Name "FriendlyAppName" -Value $appDisplayName
Set-ItemProperty -Path "$appReg\DefaultIcon" -Name "(Default)" -Value $iconSpec
Set-ItemProperty -Path "$appReg\shell\open\command" -Name "(Default)" -Value $openCmd
foreach ($ext in $extensions) {
    Set-ItemProperty -Path "$appReg\SupportedTypes" -Name $ext -Value ""
}

# 2. ProgID (NeovideOpen.File)
$progIdReg = "HKCU:\Software\Classes\$progId"
New-Item -Path "$progIdReg\DefaultIcon" -Force | Out-Null
New-Item -Path "$progIdReg\shell\open\command" -Force | Out-Null
Set-ItemProperty -Path $progIdReg -Name "(Default)" -Value "Neovide File"
Set-ItemProperty -Path $progIdReg -Name "FriendlyTypeName" -Value $appDisplayName
Set-ItemProperty -Path "$progIdReg\DefaultIcon" -Name "(Default)" -Value $iconSpec
Set-ItemProperty -Path "$progIdReg\shell\open\command" -Name "(Default)" -Value $openCmd

# 3. RegisteredApplications / Capabilities (Settings -> Default apps)
$capReg = "HKCU:\Software\$appKeyName\Capabilities"
$assocReg = "$capReg\FileAssociations"
New-Item -Path $assocReg -Force | Out-Null
Set-ItemProperty -Path $capReg -Name "ApplicationName" -Value $appDisplayName
Set-ItemProperty -Path $capReg -Name "ApplicationDescription" -Value "Open files in an existing Neovide instance, or launch a new one."
foreach ($ext in $extensions) {
    Set-ItemProperty -Path $assocReg -Name $ext -Value $progId
}

New-Item -Path "HKCU:\Software\RegisteredApplications" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\RegisteredApplications" -Name $appKeyName -Value "Software\$appKeyName\Capabilities"

Notify-ShellAssocChanged

Write-Host "Installed $exePath and registered '$appDisplayName' for Windows Default Apps." -ForegroundColor Green
Write-Host "Settings -> Apps -> Default apps -> search '$appDisplayName' (or Open With -> Choose another app)." -ForegroundColor Cyan
