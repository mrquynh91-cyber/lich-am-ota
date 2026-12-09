@echo off
title Cai dat - Cap nhat tu dong - Lich Am Viet Nam Extension
set "SCRIPT_DIR=%~dp0"
set "SELF_BAT=%~f0"
set "TMP_PS=%TEMP%\licham_updater_%RANDOM%%RANDOM%.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$lines = [System.IO.File]::ReadAllLines($env:SELF_BAT, [System.Text.Encoding]::UTF8); $idx = [Array]::IndexOf($lines, '#__PS_START__'); [System.IO.File]::WriteAllLines($env:TMP_PS, $lines[($idx+1)..($lines.Length-1)], [System.Text.UTF8Encoding]::new($false))"
if errorlevel 1 (
  echo [LOI] Khong khoi dong duoc PowerShell.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%TMP_PS%"
set "RC=%ERRORLEVEL%"
del /f /q "%TMP_PS%" >nul 2>&1
echo.
if not "%RC%"=="0" (
  echo [LOI] Cap nhat that bai. Neu thu muc o o C:\ bi khoa quyen, hay click chuot phai chon "Run as administrator"!
)
pause
exit /b %RC%
#__PS_START__
$ScriptDir = [string]$env:SCRIPT_DIR

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "  CAI DAT / CAP NHAT TU DONG 1 CHAM - LICH AM VIET NAM EXTENSION" -ForegroundColor Cyan
Write-Host "  Tu dong tim thu muc Extension | Tu tai & giai nen | Giu 100% du lieu" -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host ""

$targets = New-Object System.Collections.Generic.List[string]
$cleanScriptDir = $ScriptDir.Trim().TrimEnd('\')
if ($cleanScriptDir -and (Test-Path (Join-Path $cleanScriptDir 'manifest.json')) -and (Test-Path (Join-Path $cleanScriptDir 'lunar.js'))) {
  [void]$targets.Add($cleanScriptDir)
}

$browserRoots = @(
  (Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data'),
  (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data'),
  (Join-Path $env:LOCALAPPDATA 'BraveSoftware\Brave-Browser\User Data'),
  (Join-Path $env:LOCALAPPDATA 'CocCoc\Browser\User Data')
)

foreach ($root in $browserRoots) {
  if (-not (Test-Path $root)) { continue }
  Get-ChildItem -Path $root -Directory -ErrorAction SilentlyContinue | Where-Object {
    $_.Name -eq 'Default' -or $_.Name -like 'Profile *'
  } | ForEach-Object {
    foreach ($fn in @('Secure Preferences', 'Preferences')) {
      $pf = Join-Path $_.FullName $fn
      if (-not (Test-Path $pf)) { continue }
      try {
        $pref = Get-Content $pf -Raw -Encoding UTF8 | ConvertFrom-Json
        $exts = $pref.extensions.settings
        if ($exts) {
          foreach ($prop in $exts.PSObject.Properties) {
            $e = $prop.Value
            $p = [string]$e.path
            if (-not $p) { continue }
            $p = $p.TrimEnd('\')
            $n = [string]$e.manifest.name
            if ((Test-Path $p) -and (Test-Path (Join-Path $p 'lunar.js')) -and (Test-Path (Join-Path $p 'manifest.json'))) {
              $already = $false
              foreach ($t in $targets) { if ($t -ieq $p) { $already = $true; break } }
              if (-not $already) { [void]$targets.Add($p) }
            }
          }
        }
      } catch {}
    }
  }
}

$isFirstInstall = $false
if ($targets.Count -eq 0) {
  $defaultDir = Join-Path $env:LOCALAPPDATA 'LichAmVN-Extension'
  New-Item -ItemType Directory -Path $defaultDir -Force | Out-Null
  [void]$targets.Add($defaultDir)
  $isFirstInstall = $true
  Write-Host "Cai dat moi vao thu muc: $defaultDir" -ForegroundColor Cyan
} else {
  Write-Host "Da tu dong tim thay $($targets.Count) thu muc Extension:" -ForegroundColor Cyan
  foreach ($t in $targets) {
    $curV = '?'
    try { $curV = (Get-Content (Join-Path $t 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json).version } catch {}
    Write-Host "  -> $t (hien tai: v$curV)" -ForegroundColor White
  }
}

Write-Host ""
Write-Host "Dang kiem tra phien ban moi nhat tu GitHub (khong cache)..." -ForegroundColor Yellow

$apiUrl = 'https://api.github.com/repos/mrquynh91-cyber/lich-am-ota/contents/ext-manifest.json?ref=main&t=' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$remote = $null
try {
  $remote = Invoke-RestMethod -Uri $apiUrl -Headers @{
    Accept       = 'application/vnd.github.raw+json'
    'User-Agent' = 'LichAmVN-AutoUpdater'
  } -TimeoutSec 20
} catch {}

if (-not $remote -or -not $remote.version) {
  $fallbackUrl = 'https://cdn.jsdelivr.net/gh/mrquynh91-cyber/lich-am-ota@main/ext-manifest.json?t=' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $remote = Invoke-RestMethod -Uri $fallbackUrl -TimeoutSec 20
}

$remoteVer = [string]$remote.version
Write-Host "Phien ban moi nhat : v$remoteVer" -ForegroundColor Green
if ($remote.notes) {
  Write-Host "Noi dung cap nhat  : $($remote.notes)" -ForegroundColor Gray
}

$bundleUrl = if ($remote.bundleUrl -and $remote.bundleUrl.StartsWith('http')) {
  $remote.bundleUrl
} else {
  "https://cdn.jsdelivr.net/gh/mrquynh91-cyber/lich-am-ota@main/ext-bundle.zip?v=$remoteVer"
}

$tmpZip = Join-Path $env:TEMP ("licham_ext_auto_" + [guid]::NewGuid().ToString('N') + ".zip")
$tmpExtract = Join-Path $env:TEMP ("licham_ext_extract_" + [guid]::NewGuid().ToString('N'))

try {
  Write-Host "Dang tai goi cap nhat tu CDN..." -ForegroundColor Yellow
  Invoke-WebRequest -Uri $bundleUrl -OutFile $tmpZip -TimeoutSec 60
  Write-Host "Dang giai nen va ghi de tu dong..." -ForegroundColor Yellow
  Expand-Archive -Path $tmpZip -DestinationPath $tmpExtract -Force

  foreach ($destDir in $targets) {
    Get-ChildItem -Path $tmpExtract -Force | ForEach-Object {
      $dst = Join-Path $destDir $_.Name
      if ($_.PSIsContainer) {
        Copy-Item -Path $_.FullName -Destination $destDir -Recurse -Force
      } else {
        Copy-Item -Path $_.FullName -Destination $dst -Force
      }
    }
    $newV = '?'
    try { $newV = (Get-Content (Join-Path $destDir 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json).version } catch {}
    Write-Host "  [OK] Da cap nhat xong -> v$newV tai: $destDir" -ForegroundColor Green
  }

  # Also update installed Windows PC System Tray App (%LOCALAPPDATA%\LichAmVietNamPC\www) if present, preserving desktop-bridge.js!
  $pcAppWww = Join-Path $env:LOCALAPPDATA 'LichAmVietNamPC\www'
  if ((Test-Path $pcAppWww) -and (Test-Path (Join-Path $pcAppWww 'desktop-bridge.js'))) {
    Get-ChildItem -Path $tmpExtract -Force | Where-Object { $_.Name -notin @('desktop-bridge.js', 'desktop-daemon.js') } | ForEach-Object {
      $dst = Join-Path $pcAppWww $_.Name
      if ($_.PSIsContainer) {
        Copy-Item -Path $_.FullName -Destination $pcAppWww -Recurse -Force
      } else {
        Copy-Item -Path $_.FullName -Destination $dst -Force
      }
    }
    $pcPopup = Join-Path $pcAppWww 'popup.html'
    if (Test-Path $pcPopup) {
      $pTxt = Get-Content $pcPopup -Raw -Encoding UTF8
      if ($pTxt -notmatch 'desktop-bridge\.js') {
        $pTxt = $pTxt -replace '<script type="module" src="popup\.js"></script>', "<script src=`"desktop-bridge.js`"></script>`r`n  <script type=`"module`" src=`"desktop-daemon.js`"></script>`r`n  <script type=`"module`" src=`"popup.js`"></script>"
        [System.IO.File]::WriteAllText($pcPopup, $pTxt, [System.Text.UTF8Encoding]::new($false))
      }
    }
    Write-Host "  [OK] Da dong bo luon App PC Khay He Thong -> v$remoteVer tai: $pcAppWww" -ForegroundColor Green
  }

  Write-Host ""
  if ($isFirstInstall) {
    $firstPath = $targets[0]
    try { Set-Clipboard -Value $firstPath } catch {}
    Write-Host "HOAN TAT TAI VE BAN v$remoteVer!" -ForegroundColor Green
    Write-Host "Da tu dong copy duong dan thu muc: $firstPath" -ForegroundColor Yellow
    Write-Host "Buoc cuoi (cai lan dau): Mo Chrome -> chrome://extensions -> Bat Che do nha phat trien -> Tai tien ich da giai nen -> Dan Ctrl+V!" -ForegroundColor White
  } else {
    Write-Host "THANH CONG! Da tu dong cap nhat len v$remoteVer (giu nguyen 100% du lieu)." -ForegroundColor Green
    Write-Host "Buoc cuoi: Vao chrome://extensions bam nut Tai lai (Refresh) tren Lich Am Viet Nam la xong!" -ForegroundColor White
  }
} finally {
  if (Test-Path $tmpZip) { Remove-Item $tmpZip -Force -ErrorAction SilentlyContinue }
  if (Test-Path $tmpExtract) { Remove-Item $tmpExtract -Recurse -Force -ErrorAction SilentlyContinue }
}
