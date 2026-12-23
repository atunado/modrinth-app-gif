param(
    [switch]$Uninstall
)

$ErrorActionPreference = "Stop"

$taskName = "ModrinthCustomGifUpdateCheck"
$repoRoot = Split-Path -Parent $PSScriptRoot
$checkerScript = Join-Path $PSScriptRoot "check-and-update-custom.ps1"
$stateDir = Join-Path $env:LOCALAPPDATA "ModrinthCustomUpdater"
$statePath = Join-Path $stateDir "state.json"

if ($Uninstall) {
    $existing = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($existing) {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
        Write-Host "==> Zamanlanmis gorev kaldirildi: $taskName" -ForegroundColor Green
    } else {
        Write-Host "==> Kaldirilacak gorev bulunamadi: $taskName" -ForegroundColor Yellow
    }
    exit 0
}

if (-not (Test-Path $checkerScript)) {
    Write-Error "Bulunamadi: $checkerScript"
    exit 1
}

if (-not (Test-Path $statePath)) {
    Push-Location $repoRoot
    try {
        $latestTag = git tag --list "v*" --sort=-v:refname | Select-Object -First 1
    } finally {
        Pop-Location
    }
    $initialVersion = if ($latestTag) { $latestTag.Trim().TrimStart("v") } else { "0.0.0" }
    if (-not (Test-Path $stateDir)) {
        New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $stateJson = [PSCustomObject]@{
        lastBuiltVersion = $initialVersion
        lastCheckedUtc   = ""
    } | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText($statePath, $stateJson, $utf8NoBom)
    Write-Host "==> Ilk durum dosyasi olusturuldu ($statePath): v$initialVersion" -ForegroundColor Cyan
}

$action = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$checkerScript`""

$logonTrigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$logonTrigger.Delay = "PT2M"

$dailyTrigger = New-ScheduledTaskTrigger -Daily -At "14:00"

$principal = New-ScheduledTaskPrincipal `
    -UserId $env:USERNAME `
    -LogonType Interactive `
    -RunLevel Limited

$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -MultipleInstances IgnoreNew `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 5)

Register-ScheduledTask `
    -TaskName $taskName `
    -Action $action `
    -Trigger @($logonTrigger, $dailyTrigger) `
    -Principal $principal `
    -Settings $settings `
    -Description "Modrinth App resmi guncellemelerini kontrol eder ve GIF yamali ozel derleme icin onay sorar." `
    -Force | Out-Null

Write-Host "==> Zamanlanmis gorev kaydedildi: $taskName (oturum acilisindan 2 dk sonra + her gun 14:00)" -ForegroundColor Green
