param(
    [string]$TargetRef = "latest-tag",
    [string]$VersionOverride = "",
    [switch]$Fast,
    [switch]$SkipRebase,
    [switch]$SkipInstall
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

if (-not (Get-Command "java" -ErrorAction SilentlyContinue)) {
    $detectedJavaHome = [System.Environment]::GetEnvironmentVariable("JAVA_HOME", "Machine")
    if (-not $detectedJavaHome) {
        $detectedJavaHome = [System.Environment]::GetEnvironmentVariable("JAVA_HOME", "User")
    }
    if (-not $detectedJavaHome) {
        $jdkCandidates = @(
            (Get-ChildItem "C:\Program Files\Java" -Directory -Filter "jdk-17*" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1),
            (Get-ChildItem "C:\Program Files\Eclipse Adoptium" -Directory -Filter "jdk-17*" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1)
        ) | Where-Object { $_ -ne $null }
        if ($jdkCandidates.Count -gt 0) {
            $detectedJavaHome = $jdkCandidates[0].FullName
        }
    }
    if ($detectedJavaHome -and (Test-Path (Join-Path $detectedJavaHome "bin\java.exe"))) {
        $env:JAVA_HOME = $detectedJavaHome
        $env:PATH = (Join-Path $detectedJavaHome "bin") + ";" + $env:PATH
        Write-Host "==> Using detected JDK 17 at $detectedJavaHome" -ForegroundColor Cyan
    }
}

Write-Host "==> Checking prerequisites..." -ForegroundColor Cyan
$missing = @()
foreach ($tool in @("git", "cargo", "node", "pnpm.cmd", "java")) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        $missing += $tool
    }
}
if ($missing.Count -gt 0) {
    Write-Error "Missing required tools: $($missing -join ', '). Install JDK 17 (e.g. 'winget install EclipseAdoptium.Temurin.17.JDK') and ensure all tools are on PATH."
    exit 1
}

if (-not $SkipRebase) {
    Write-Host "==> Fetching upstream refs and tags from origin..." -ForegroundColor Cyan
    git fetch origin --tags
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    if ($TargetRef -eq "latest-tag") {
        $resolvedRef = (git tag --list "v*" --sort=-v:refname | Select-Object -First 1)
        if (-not $resolvedRef) {
            Write-Error "No v* tags found on origin."
            exit 1
        }
    } else {
        $resolvedRef = $TargetRef
    }

    Write-Host "==> Rebasing current branch onto $resolvedRef..." -ForegroundColor Cyan
    git rebase $resolvedRef
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Rebase stopped due to conflicts. Resolve conflicts, run 'git rebase --continue', then re-run with -SkipRebase."
        exit $LASTEXITCODE
    }
}

if ($VersionOverride) {
    $appVersion = $VersionOverride.TrimStart("v")
} else {
    $latestTag = (git tag --list "v*" --sort=-v:refname | Select-Object -First 1)
    if (-not $latestTag) {
        Write-Error "No v* tags found to determine app version. Pass -VersionOverride explicitly."
        exit 1
    }
    $appVersion = $latestTag.TrimStart("v")
}

$envProd = Join-Path $repoRoot "packages\app-lib\.env.prod"
$envTarget = Join-Path $repoRoot "packages\app-lib\.env"
if (-not (Test-Path $envTarget) -or ((Get-Item $envProd).LastWriteTimeUtc -gt (Get-Item $envTarget).LastWriteTimeUtc)) {
    Write-Host "==> Copying packages/app-lib/.env.prod to packages/app-lib/.env..." -ForegroundColor Cyan
    Copy-Item $envProd $envTarget -Force
}

if (-not $SkipInstall) {
    Write-Host "==> Installing JS dependencies with pnpm.cmd..." -ForegroundColor Cyan
    pnpm.cmd install
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

$versionFiles = @(
    "apps/app/Cargo.toml",
    "packages/app-lib/Cargo.toml",
    "apps/app-frontend/package.json"
)
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$buildExitCode = 1

try {
    Write-Host "==> Temporarily setting app version to $appVersion..." -ForegroundColor Cyan

    foreach ($cargoRelPath in @("apps/app/Cargo.toml", "packages/app-lib/Cargo.toml")) {
        $fullPath = Join-Path $repoRoot $cargoRelPath
        $content = [System.IO.File]::ReadAllText($fullPath)
        $updated = ([regex]'(?m)^version\s*=\s*"1\.0\.0-local"').Replace(
            $content,
            "version = `"$appVersion`"",
            1
        )
        if ($updated -eq $content) {
            Write-Error "Could not find 'version = `"1.0.0-local`"' in $cargoRelPath."
            exit 1
        }
        [System.IO.File]::WriteAllText($fullPath, $updated, $utf8NoBom)
    }

    $pkgJsonRelPath = "apps/app-frontend/package.json"
    $pkgJsonFullPath = Join-Path $repoRoot $pkgJsonRelPath
    $pkgJsonContent = [System.IO.File]::ReadAllText($pkgJsonFullPath)
    $pkgJsonUpdated = ([regex]'(?m)^(\s*)"version"\s*:\s*"1\.0\.0-local"').Replace(
        $pkgJsonContent,
        "`${1}`"version`": `"$appVersion`"",
        1
    )
    if ($pkgJsonUpdated -eq $pkgJsonContent) {
        Write-Error "Could not find '`"version`": `"1.0.0-local`"' in $pkgJsonRelPath."
        exit 1
    }
    [System.IO.File]::WriteAllText($pkgJsonFullPath, $pkgJsonUpdated, $utf8NoBom)

    if ($Fast) {
        Write-Host "==> Building Windows NSIS installer with release-with-thin-lto (version $appVersion, official auto-updater disabled)..." -ForegroundColor Cyan
        pnpm.cmd --filter=@modrinth/app run tauri build --bundles nsis -- --profile release-with-thin-lto
        $outputDir = "target\release-with-thin-lto\bundle\nsis\"
    } else {
        Write-Host "==> Building Windows NSIS installer (version $appVersion, official auto-updater disabled)..." -ForegroundColor Cyan
        pnpm.cmd --filter=@modrinth/app run tauri build --bundles nsis
        $outputDir = "target\release\bundle\nsis\"
    }
    $buildExitCode = $LASTEXITCODE
} finally {
    Write-Host "==> Restoring version files so git branch stays clean..." -ForegroundColor Cyan
    git checkout -- @versionFiles Cargo.lock
}

if ($buildExitCode -ne 0) {
    exit $buildExitCode
}

Write-Host "==> Build complete! Installer output (version $appVersion) is under $outputDir" -ForegroundColor Green
