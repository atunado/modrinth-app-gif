param(
    [string]$TargetRef = "latest-tag",
    [switch]$SkipRebase,
    [switch]$SkipInstall
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

Write-Host "==> Checking prerequisites..." -ForegroundColor Cyan
$missing = @()
foreach ($tool in @("git", "cargo", "node", "pnpm.cmd", "java")) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        $missing += $tool
    }
}
if ($missing.Count -gt 0) {
    Write-Error "Missing required tools: $($missing -join ', '). Install JDK 17+ (e.g. 'winget install EclipseAdoptium.Temurin.17.JDK') and ensure all tools are on PATH."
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

Write-Host "==> Building Windows NSIS installer (using tauri.conf.json, official auto-updater disabled)..." -ForegroundColor Cyan
pnpm.cmd --filter=@modrinth/app run tauri build --bundles nsis
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Build complete! Installer output is under target\release\bundle\nsis\" -ForegroundColor Green
