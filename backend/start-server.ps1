$ErrorActionPreference = 'Stop'
$backendDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host '1. Menyalakan Find!t Backend Express (port 3000)...' -ForegroundColor Green
$nodeProc = Start-Process -FilePath node `
  -ArgumentList 'src/server.js' `
  -WorkingDirectory $backendDir `
  -PassThru -NoNewWindow

Start-Sleep -Seconds 2
try {
  $health = Invoke-RestMethod -Uri 'http://127.0.0.1:3000/health' -TimeoutSec 5
  Write-Host ("   Server OK | DB: {0} | FCM: {1}" -f $health.database, $health.fcmEnabled) -ForegroundColor Cyan
} catch {
  Write-Host '   Gagal menghubungi http://127.0.0.1:3000/health. Pastikan Laragon MySQL menyala.' -ForegroundColor Red
  if ($nodeProc -and !$nodeProc.HasExited) { Stop-Process -Id $nodeProc.Id -Force }
  exit 1
}

Write-Host ''
Write-Host '2. Membuka Cloudflare Tunnel publik (HTTPS)...' -ForegroundColor Green
Write-Host '   Salin URL https://xxxx.trycloudflare.com yang muncul di bawah,' -ForegroundColor Yellow
Write-Host '   lalu tempel di aplikasi Find!t -> "Hubungkan ke Server Backend".' -ForegroundColor Yellow
Write-Host '   Tekan Ctrl+C untuk mematikan server dan tunnel.' -ForegroundColor Gray
Write-Host ''

$cloudflared = Get-Command cloudflared -ErrorAction SilentlyContinue
$cfPath = if ($cloudflared) {
  $cloudflared.Source
} elseif (Test-Path 'C:\Program Files (x86)\cloudflared\cloudflared.exe') {
  'C:\Program Files (x86)\cloudflared\cloudflared.exe'
} elseif (Test-Path 'C:\Program Files\cloudflared\cloudflared.exe') {
  'C:\Program Files\cloudflared\cloudflared.exe'
} else {
  throw 'cloudflared belum ditemukan di PATH. Buka ulang terminal lalu coba lagi.'
}

try {
  & $cfPath tunnel --protocol http2 --edge-ip-version 4 --url http://localhost:3000
} finally {
  if ($nodeProc -and !$nodeProc.HasExited) {
    Write-Host 'Mematikan backend Express...' -ForegroundColor Gray
    Stop-Process -Id $nodeProc.Id -Force
  }
}
