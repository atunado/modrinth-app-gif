param(
    [switch]$CheckOnly,
    [switch]$ForcePrompt,
    [switch]$RunBuild,
    [string]$TargetVersion = ""
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$stateDir = Join-Path $env:LOCALAPPDATA "ModrinthCustomUpdater"
$statePath = Join-Path $stateDir "state.json"
$updatesUrl = "https://launcher-files.modrinth.com/updates.json"

function Get-LocalTagVersion {
    Push-Location $repoRoot
    try {
        $tag = git tag --list "v*" --sort=-v:refname | Select-Object -First 1
        if ($tag) {
            return $tag.Trim().TrimStart("v")
        }
        return "0.0.0"
    } finally {
        Pop-Location
    }
}

function Read-UpdaterState {
    if (Test-Path $statePath) {
        try {
            $parsed = Get-Content -Path $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($parsed -and $parsed.lastBuiltVersion) {
                return [PSCustomObject]@{
                    lastBuiltVersion = ([string]$parsed.lastBuiltVersion).Trim().TrimStart("v")
                    lastCheckedUtc   = [string]$parsed.lastCheckedUtc
                }
            }
        } catch {
        }
    }

    $initial = [PSCustomObject]@{
        lastBuiltVersion = (Get-LocalTagVersion)
        lastCheckedUtc   = ""
    }
    Save-UpdaterState -State $initial
    return $initial
}

function Save-UpdaterState {
    param([Parameter(Mandatory = $true)]$State)
    if (-not (Test-Path $stateDir)) {
        New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $json = $State | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText($statePath, $json, $utf8NoBom)
}

function Parse-SemVerParts {
    param([string]$Version)
    $clean = $Version.Trim().TrimStart("v")
    $clean = ($clean -split '[-+]')[0]
    $parts = $clean -split '\.'
    $nums = @(0, 0, 0)
    for ($i = 0; $i -lt [Math]::Min(3, $parts.Count); $i++) {
        $n = 0
        if ([int]::TryParse($parts[$i], [ref]$n)) {
            $nums[$i] = $n
        }
    }
    return $nums
}

function Compare-SemVer {
    param(
        [string]$Left,
        [string]$Right
    )
    $l = Parse-SemVerParts -Version $Left
    $r = Parse-SemVerParts -Version $Right
    for ($i = 0; $i -lt 3; $i++) {
        if ($l[$i] -lt $r[$i]) { return -1 }
        if ($l[$i] -gt $r[$i]) { return 1 }
    }
    return 0
}

function Test-ModrinthForeground {
    try {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class Win32Foreground {
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);
}
"@ -ErrorAction Stop
    } catch {
        # Already defined in this session
    }
    try {
        $hwnd = [Win32Foreground]::GetForegroundWindow()
        if ($hwnd -eq [IntPtr]::Zero) { return $false }
        [uint32]$pidOut = 0
        [void][Win32Foreground]::GetWindowThreadProcessId($hwnd, [ref]$pidOut)
        if ($pidOut -eq 0) { return $false }
        $proc = Get-Process -Id $pidOut -ErrorAction SilentlyContinue
        return ($null -ne $proc -and $proc.ProcessName -eq "Modrinth App")
    } catch {
        return $false
    }
}

function Show-UpdateYesNo {
    param(
        [Parameter(Mandatory = $true)][string]$Title,
        [Parameter(Mandatory = $true)][string]$Message
    )
    Add-Type -AssemblyName System.Windows.Forms
    $result = [System.Windows.Forms.MessageBox]::Show(
        $Message,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Information
    )
    return ($result -eq [System.Windows.Forms.DialogResult]::Yes)
}

if ($RunBuild) {
    $ErrorActionPreference = "Stop"
    try {
        Write-Host "==========================================================" -ForegroundColor Cyan
        Write-Host " Modrinth App (GIF Ozel Surum) Otomatik Guncelleme" -ForegroundColor Cyan
        if ($TargetVersion) {
            Write-Host " Hedef Surum: v$TargetVersion" -ForegroundColor Cyan
        }
        Write-Host "==========================================================" -ForegroundColor Cyan

        Set-Location $repoRoot
        Write-Host "==> Resmi git etiketleri kontrol ediliyor..." -ForegroundColor Cyan
        git fetch origin --tags
        if ($LASTEXITCODE -ne 0) {
            throw "git fetch origin --tags basarisiz oldu (kod: $LASTEXITCODE)."
        }

        $targetRef = "latest-tag"
        if ($TargetVersion) {
            $tagName = "v$($TargetVersion.TrimStart('v'))"
            git rev-parse --verify "refs/tags/$tagName" *> $null
            if ($LASTEXITCODE -eq 0) {
                $targetRef = $tagName
            }
        }

        $buildScript = Join-Path $PSScriptRoot "sync-and-build-custom.ps1"
        $buildArgs = @{
            TargetRef = $targetRef
            Fast      = $true
        }
        if ($TargetVersion) {
            $buildArgs.VersionOverride = $TargetVersion.TrimStart("v")
        }

        & $buildScript @buildArgs
        if ($LASTEXITCODE -ne 0) {
            throw "Derleme betigi hata ile sonlandi (kod: $LASTEXITCODE)."
        }

        $bundleDir = Join-Path $repoRoot "target\release-with-thin-lto\bundle\nsis"
        $installer = Get-ChildItem -Path $bundleDir -Filter "Modrinth App_*_x64-setup.exe" -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1

        if (-not $installer) {
            throw "Kurulum dosyasi bulunamadi: $bundleDir"
        }

        $state = Read-UpdaterState
        $builtVersion = if ($TargetVersion) { $TargetVersion.TrimStart("v") } else { Get-LocalTagVersion }
        $state.lastBuiltVersion = $builtVersion
        $state.lastCheckedUtc = (Get-Date).ToUniversalTime().ToString("o")
        Save-UpdaterState -State $state

        $running = Get-Process -Name "Modrinth App" -ErrorAction SilentlyContinue
        if ($running) {
            $shouldClose = Show-UpdateYesNo `
                -Title "Modrinth App Açık" `
                -Message "Yeni sürüm (v$builtVersion) başarıyla derlendi.`nKurulumun başlaması için açık olan Modrinth App kapatılsın mı?"
            if ($shouldClose) {
                Stop-Process -Name "Modrinth App" -Force -ErrorAction SilentlyContinue
                Start-Sleep -Seconds 2
            } else {
                Write-Host "==> Uygulama acik birakildi. Hazir kurulum dosyasi: $($installer.FullName)" -ForegroundColor Yellow
                Start-Sleep -Seconds 4
                exit 0
            }
        }

        Write-Host "==> Kurulum baslatiliyor: $($installer.FullName)" -ForegroundColor Green
        Start-Process -FilePath $installer.FullName -ArgumentList "/UPDATE"
        Write-Host "==> Tamamlandi! v$builtVersion kurulumu baslatildi." -ForegroundColor Green
        Start-Sleep -Seconds 3
        exit 0
    } catch {
        Write-Host ""
        Write-Host "HATA: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host ""
        Read-Host "Hata olustu. Pencereyi kapatmak icin Enter'a bas" | Out-Null
        exit 1
    }
}

$state = Read-UpdaterState
$currentVersion = $state.lastBuiltVersion

try {
    $manifest = Invoke-RestMethod -Uri $updatesUrl -TimeoutSec 10 -UseBasicParsing
} catch {
    if ($CheckOnly) {
        Write-Error "Failed to fetch $updatesUrl : $($_.Exception.Message)"
        exit 1
    }
    exit 0
}

if (-not $manifest -or -not $manifest.version) {
    if ($CheckOnly) {
        Write-Error "Unexpected updates.json payload (missing 'version' field)."
        exit 1
    }
    exit 0
}

$latestVersion = ([string]$manifest.version).Trim().TrimStart("v")
$state.lastCheckedUtc = (Get-Date).ToUniversalTime().ToString("o")
Save-UpdaterState -State $state

$isNewer = (Compare-SemVer -Left $latestVersion -Right $currentVersion) -gt 0

if ($CheckOnly) {
    Write-Host "Current: v$currentVersion | Latest: v$latestVersion | UpdateAvailable: $isNewer"
    exit 0
}

if (-not $isNewer -and -not $ForcePrompt) {
    exit 0
}

$promptTitle = "Modrinth App (GIF Özel Sürüm) Güncellemesi"
$promptMessage = @(
    "Yeni Modrinth App sürümü çıktı: v$latestVersion (Mevcut: v$currentVersion).",
    "GIF yaması korunarak (-Fast ile ~3-5 dk) derlenip güncellensin mi?",
    "- Evet: Derleme penceresini açar ve bitince kurulumu başlatır.",
    "- Hayır: Şimdilik erteler."
) -join "`n"

if (-not $ForcePrompt -and -not (Test-ModrinthForeground)) {
    exit 0
}

$accepted = Show-UpdateYesNo -Title $promptTitle -Message $promptMessage
if ($accepted) {
    Start-Process -FilePath "powershell.exe" -ArgumentList @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", "`"$PSCommandPath`"",
        "-RunBuild",
        "-TargetVersion", $latestVersion
    )
}
