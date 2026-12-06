param(
    [string]$OutDir = "",
    [string]$Arch = "amd64",
    [string]$MihomoVersion = "v1.19.34",
    [switch]$DownloadWintun,
    [switch]$Console
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$CoreDir = Split-Path -Parent $ScriptDir
$RootDir = Split-Path -Parent $CoreDir

if ([string]::IsNullOrWhiteSpace($OutDir)) {
    $OutDir = Join-Path $RootDir "windows\runner\resources\core"
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$BuildTime = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
$SubsystemFlag = if ($Console) { "" } else { " -H=windowsgui" }
$LdFlags = "-s -w$SubsystemFlag -X github.com/metacubex/mihomo/constant.Version=$MihomoVersion -X github.com/metacubex/mihomo/constant.BuildTime=$BuildTime"
$OutExe = Join-Path $OutDir "pomelo-core.exe"

Write-Host "Building pomelo-core.exe (windows/$Arch, mihomo $MihomoVersion) -> $OutExe"

Push-Location $CoreDir
try {
    $env:GOOS = "windows"
    $env:GOARCH = $Arch
    $env:CGO_ENABLED = "0"
    go build -tags "with_gvisor" -trimpath -ldflags $LdFlags -o $OutExe ./cmd/pomelo-core
    if ($LASTEXITCODE -ne 0) {
        throw "go build failed with exit code $LASTEXITCODE"
    }
}
finally {
    Pop-Location
}

if ($DownloadWintun) {
    $WintunVersion = "0.14.1"
    $WintunUrl = "https://www.wintun.net/builds/wintun-$WintunVersion.zip"
    $ExpectedSha256 = "07C256185D6EE3652E09FA55C0B673E2624B565E02C4B9091C79CA7D2F24EF51"

    $TmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("pomelo-wintun-" + [Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null
    try {
        $ZipPath = Join-Path $TmpDir "wintun.zip"
        Write-Host "Downloading Wintun $WintunVersion..."
        Invoke-WebRequest -Uri $WintunUrl -OutFile $ZipPath -UseBasicParsing

        $ActualHash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash.ToUpperInvariant()
        if ($ActualHash -ne $ExpectedSha256) {
            throw "Wintun SHA-256 mismatch! Expected $ExpectedSha256, got $ActualHash"
        }

        $ExtractDir = Join-Path $TmpDir "extracted"
        Expand-Archive -Path $ZipPath -DestinationPath $ExtractDir -Force

        $WintunArch = switch ($Arch) {
            "arm64" { "arm64" }
            "386"   { "x86" }
            default { "amd64" }
        }
        $SourceDll = Join-Path $ExtractDir "wintun\bin\$WintunArch\wintun.dll"
        if (-not (Test-Path $SourceDll)) {
            throw "wintun.dll not found at $SourceDll"
        }
        $DestDll = Join-Path $OutDir "wintun.dll"
        Copy-Item -Path $SourceDll -Destination $DestDll -Force
        Write-Host "Extracted wintun.dll -> $DestDll"
    }
    finally {
        Remove-Item -Recurse -Force -Path $TmpDir -ErrorAction SilentlyContinue
    }
}

Write-Host "Done."
