param(
    [string]$Version = "",
    [string]$Tag = "",
    [string]$BuildDir = "",
    [string]$OutDir = "",
    [string]$IsccPath = ""
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$WindowsDir = Split-Path -Parent $ScriptDir
$RootDir = Split-Path -Parent $WindowsDir

if ([string]::IsNullOrWhiteSpace($Version)) {
    $pubspecPath = Join-Path $RootDir "pubspec.yaml"
    $pubspecLine = Select-String -Path $pubspecPath -Pattern '^version:\s*(.+)$' | Select-Object -First 1
    if (-not $pubspecLine) {
        throw "Could not find version in $pubspecPath"
    }
    $fullVersion = $pubspecLine.Matches[0].Groups[1].Value.Trim()
    $Version = ($fullVersion -split '\+')[0].Trim()
}

if ([string]::IsNullOrWhiteSpace($Tag)) {
    $Tag = "v$Version"
}

if ([string]::IsNullOrWhiteSpace($BuildDir)) {
    $BuildDir = Join-Path $RootDir "build\windows\x64\runner\Release"
} elseif (-not [System.IO.Path]::IsPathRooted($BuildDir)) {
    $BuildDir = Join-Path $RootDir $BuildDir
}

if ([string]::IsNullOrWhiteSpace($OutDir)) {
    $OutDir = Join-Path $RootDir "dist"
} elseif (-not [System.IO.Path]::IsPathRooted($OutDir)) {
    $OutDir = Join-Path $RootDir $OutDir
}

$BuildDir = [System.IO.Path]::GetFullPath($BuildDir)
$OutDir = [System.IO.Path]::GetFullPath($OutDir)

$requiredFiles = @(
    "pomelo.exe",
    "pomelo-core.exe",
    "wintun.dll",
    "flutter_windows.dll",
    "data\app.so"
)

foreach ($rel in $requiredFiles) {
    $full = Join-Path $BuildDir $rel
    if (-not (Test-Path $full)) {
        throw "Required release bundle file missing: $full"
    }
}

if ([string]::IsNullOrWhiteSpace($IsccPath)) {
    $cmd = Get-Command "ISCC.exe" -ErrorAction SilentlyContinue
    if ($cmd) {
        $IsccPath = $cmd.Source
    }
}

if ([string]::IsNullOrWhiteSpace($IsccPath)) {
    $candidates = @(
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe"
    )
    foreach ($candidate in $candidates) {
        if (Test-Path $candidate) {
            $IsccPath = $candidate
            break
        }
    }
}

if ([string]::IsNullOrWhiteSpace($IsccPath) -or -not (Test-Path $IsccPath)) {
    throw "ISCC.exe (Inno Setup 6) not found. Please install Inno Setup 6 or pass -IsccPath."
}

$ArchAllowed = "x64compatible"
try {
    $verInfo = (Get-Item $IsccPath).VersionInfo
    $rawVer = $verInfo.FileVersionRaw
    if ($null -ne $rawVer) {
        if ($rawVer.Major -lt 6 -or ($rawVer.Major -eq 6 -and $rawVer.Minor -lt 3)) {
            $ArchAllowed = "x64"
        }
    }
} catch {
    $ArchAllowed = "x64compatible"
}

$isccDir = Split-Path -Parent $IsccPath
$builtinChineseIsl = Join-Path $isccDir "Languages\ChineseSimplified.isl"
if (Test-Path $builtinChineseIsl) {
    $ChineseIslPath = "compiler:Languages\ChineseSimplified.isl"
} else {
    $ChineseIslPath = "ChineseSimplified.isl"
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$issFile = Join-Path $ScriptDir "pomelo.iss"
Write-Host "Compiling Windows installer with $IsccPath (version=$Version, tag=$Tag, arch=$ArchAllowed, isl=$ChineseIslPath)"

& $IsccPath `
    "/DMyAppVersion=$Version" `
    "/DMyAppTag=$Tag" `
    "/DBuildDir=$BuildDir" `
    "/DOutputDir=$OutDir" `
    "/DArchAllowed=$ArchAllowed" `
    "/DChineseIslPath=$ChineseIslPath" `
    $issFile

if ($LASTEXITCODE -ne 0) {
    throw "ISCC.exe failed with exit code $LASTEXITCODE"
}

$exeName = "Pomelo-$Tag-windows-x64-setup.exe"
$exePath = Join-Path $OutDir $exeName
if (-not (Test-Path $exePath)) {
    throw "Expected installer was not generated at $exePath"
}

$hash = (Get-FileHash -Path $exePath -Algorithm SHA256).Hash.ToLowerInvariant()
$sumPath = Join-Path $OutDir "SHA256SUMS-windows.txt"
"$hash  $exeName" | Out-File -FilePath $sumPath -Encoding ascii

Write-Host "Built Windows installer: $exePath"
Get-Content $sumPath
