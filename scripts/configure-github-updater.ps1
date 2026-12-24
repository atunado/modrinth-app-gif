param(
    [Parameter(Mandatory = $true)]
    [string]$Repo,
    [string]$PubKey = "",
    [string]$PubKeyPath = ""
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$configPath = Join-Path $repoRoot "apps\app\tauri-custom-release.conf.json"

if ($Repo -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') {
    Write-Error "Gecersiz repo formati: '$Repo'. Ornek: kullaniciadin/code"
    exit 1
}

if (-not $PubKey -and -not $PubKeyPath) {
    Write-Error "-PubKey veya -PubKeyPath parametresinden birini vermelisiniz."
    exit 1
}

if ($PubKeyPath) {
    if (-not (Test-Path $PubKeyPath)) {
        Write-Error "Acik anahtar dosyasi bulunamadi: $PubKeyPath"
        exit 1
    }
    $PubKey = Get-Content -Path $PubKeyPath -Raw -Encoding UTF8
}

$PubKey = $PubKey.Trim()

try {
    $decodedBytes = [System.Convert]::FromBase64String($PubKey)
    $decodedText = [System.Text.Encoding]::UTF8.GetString($decodedBytes)
} catch {
    Write-Error "PubKey gecerli bir base64 Tauri acik anahtari degil. Lutfen .key.pub dosyasinin icerigini kullanin."
    exit 1
}

if ($decodedText -match '(?i)secret\s+key|encrypted\s+secret') {
    Write-Error "GUVENLIK ENGELI: Bu bir gizli anahtar (private key) gibi gorunuyor! Lutfen ASLA .key dosyasini girmeyin; yalnizca .key.pub acik anahtarini kullanin."
    exit 1
}

if ($decodedText -notmatch '^untrusted comment:.*public key') {
    Write-Error "Dogrulanamayan Tauri acik anahtar icerigi. .key.pub dosyasini kullandiginizdan emin olun."
    exit 1
}

$endpoint = "https://github.com/$Repo/releases/latest/download/latest.json"

$config = [ordered]@{
    bundle  = [ordered]@{
        createUpdaterArtifacts = "v1Compatible"
    }
    build   = [ordered]@{
        features = @("updater")
    }
    app     = [ordered]@{
        security = [ordered]@{
            capabilities = @("ads", "core", "plugins", "updater")
        }
    }
    plugins = [ordered]@{
        updater = [ordered]@{
            pubkey    = $PubKey
            endpoints = @($endpoint)
            windows   = [ordered]@{
                installMode = "quiet"
            }
        }
    }
}

$json = ($config | ConvertTo-Json -Depth 6) + "`n"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($configPath, $json, $utf8NoBom)

Write-Host "==> Guncellendi: $configPath" -ForegroundColor Green
Write-Host "==> Endpoint: $endpoint" -ForegroundColor Cyan
Write-Host "==> Guvenlik hatirlatmasi: Gizli .key dosyanizi ASLA git'e eklemeyin veya baskalariyla paylasmayin." -ForegroundColor Yellow
