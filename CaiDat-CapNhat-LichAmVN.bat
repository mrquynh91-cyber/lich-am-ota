@echo off
chcp 65001 >nul
title Cai dat & Cap nhat tu dong — Lich Am Viet Nam Chrome Extension
echo ====================================================================
echo   CAI DAT / CAP NHAT TU DONG 1 CHAM — LICH AM VIET NAM EXTENSION
echo   Tu dong tim thu muc Extension • Tu tai & giai nen • Giu 100%% du lieu
echo ====================================================================
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop'; ^
   [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; ^
   $scriptDir = (Resolve-Path '%~dp0').Path; ^
   $targets = New-Object System.Collections.Generic.List[string]; ^
   if ((Test-Path (Join-Path $scriptDir 'manifest.json')) -and (Test-Path (Join-Path $scriptDir 'lunar.js'))) { ^
     [void]$targets.Add($scriptDir) ^
   }; ^
   $browserRoots = @( ^
     (Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data'), ^
     (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data'), ^
     (Join-Path $env:LOCALAPPDATA 'BraveSoftware\Brave-Browser\User Data'), ^
     (Join-Path $env:LOCALAPPDATA 'CocCoc\Browser\User Data') ^
   ); ^
   foreach ($root in $browserRoots) { ^
     if (-not (Test-Path $root)) { continue }; ^
     Get-ChildItem -Path $root -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' } | ForEach-Object { ^
       foreach ($fn in @('Secure Preferences', 'Preferences')) { ^
         $pf = Join-Path $_.FullName $fn; ^
         if (Test-Path $pf) { ^
           try { ^
             $pref = Get-Content $pf -Raw -Encoding UTF8 | ConvertFrom-Json; ^
             $exts = $pref.extensions.settings; ^
             if ($exts) { ^
               foreach ($prop in $exts.PSObject.Properties) { ^
                 $e = $prop.Value; $p = [string]$e.path; $n = [string]$e.manifest.name; ^
                 if ($p -and (Test-Path $p) -and ($n -match 'Lịch Âm|Lich Am|Vietnamese Lunar' -or (Test-Path (Join-Path $p 'lunar.js')))) { ^
                   if (-not $targets.Contains($p)) { [void]$targets.Add($p) } ^
                 } ^
               } ^
             } ^
           } catch {} ^
         } ^
       } ^
     } ^
   }; ^
   $isFirstInstall = $false; ^
   if ($targets.Count -eq 0) { ^
     $defaultDir = Join-Path $env:LOCALAPPDATA 'LichAmVN-Extension'; ^
     New-Item -ItemType Directory -Path $defaultDir -Force | Out-Null; ^
     [void]$targets.Add($defaultDir); ^
     $isFirstInstall = $true; ^
     Write-Host ('Cai dat moi vao thu muc: ' + $defaultDir) -ForegroundColor Cyan ^
   } else { ^
     Write-Host ('Da tu dong tim thay ' + $targets.Count + ' thu muc Extension:') -ForegroundColor Cyan; ^
     $targets | ForEach-Object { Write-Host ('  -> ' + $_) -ForegroundColor White } ^
   }; ^
   Write-Host ''; ^
   Write-Host 'Dang kiem tra phien ban moi nhat tu GitHub...' -ForegroundColor Yellow; ^
   $apiUrl = 'https://api.github.com/repos/mrquynh91-cyber/lich-am-ota/contents/ext-manifest.json?ref=main'; ^
   $remote = $null; ^
   try { $remote = Invoke-RestMethod -Uri $apiUrl -Headers @{ Accept = 'application/vnd.github.raw+json'; 'User-Agent' = 'LichAmVN-Updater' } -TimeoutSec 20 } catch {}; ^
   if (-not $remote -or -not $remote.version) { $remote = Invoke-RestMethod -Uri ('https://cdn.jsdelivr.net/gh/mrquynh91-cyber/lich-am-ota@main/ext-manifest.json?t=' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) -TimeoutSec 20 }; ^
   $remoteVer = [string]$remote.version; ^
   Write-Host ('Phien ban moi nhat : v' + $remoteVer) -ForegroundColor Green; ^
   if ($remote.notes) { Write-Host ('Noi dung cap nhat  : ' + $remote.notes) -ForegroundColor Gray }; ^
   $bundleUrl = if ($remote.bundleUrl -and $remote.bundleUrl.StartsWith('http')) { $remote.bundleUrl } else { 'https://cdn.jsdelivr.net/gh/mrquynh91-cyber/lich-am-ota@main/ext-bundle.zip?v=' + $remoteVer }; ^
   $tmpZip = Join-Path $env:TEMP ('licham_ext_auto_' + [guid]::NewGuid().ToString('N') + '.zip'); ^
   $tmpExtract = Join-Path $env:TEMP ('licham_ext_extract_' + [guid]::NewGuid().ToString('N')); ^
   try { ^
     Write-Host 'Dang tai va tu dong giai nen...' -ForegroundColor Yellow; ^
     Invoke-WebRequest -Uri $bundleUrl -OutFile $tmpZip -TimeoutSec 60; ^
     Expand-Archive -Path $tmpZip -DestinationPath $tmpExtract -Force; ^
     foreach ($destDir in $targets) { ^
       Get-ChildItem -Path $tmpExtract -Force | Where-Object { $_.Name -ne 'CapNhatNhanh.bat' -and $_.Name -ne 'CaiDat-CapNhat-LichAmVN.bat' } | ForEach-Object { ^
         $dst = Join-Path $destDir $_.Name; ^
         if ($_.PSIsContainer) { Copy-Item -Path $_.FullName -Destination $destDir -Recurse -Force } ^
         else { Copy-Item -Path $_.FullName -Destination $dst -Force } ^
       }; ^
       Write-Host ('  [OK] Da cap nhat xong: ' + $destDir) -ForegroundColor Green ^
     }; ^
     Write-Host ''; ^
     if ($isFirstInstall) { ^
       $firstPath = $targets[0]; ^
       try { Set-Clipboard -Value $firstPath } catch {}; ^
       Write-Host ('HOAN TAT TAI VE v' + $remoteVer + '!') -ForegroundColor Green; ^
       Write-Host ('Da copy san duong dan: ' + $firstPath) -ForegroundColor Yellow; ^
       Write-Host 'Buoc cuoi (cai lan dau): Mo Chrome -> chrome://extensions -> Bat Che do nha phat trien -> Tai tien ich da giai nen -> Dan Ctrl+V!' -ForegroundColor White ^
     } else { ^
       Write-Host ('THANH CONG! Da tu dong cap nhat len v' + $remoteVer + ' (giu nguyen 100%% du lieu).') -ForegroundColor Green; ^
       Write-Host 'Buoc cuoi: Vao chrome://extensions bam nut Tai lai (Refresh) tren Lich Am Viet Nam la dung ngay!' -ForegroundColor White ^
     } ^
   } finally { ^
     if (Test-Path $tmpZip) { Remove-Item $tmpZip -Force -ErrorAction SilentlyContinue }; ^
     if (Test-Path $tmpExtract) { Remove-Item $tmpExtract -Recurse -Force -ErrorAction SilentlyContinue } ^
   }"

if errorlevel 1 (
  echo.
  echo [LOI] Khong the tai hoac ghi file. Neu thu muc o o C:\ bi khoa quyen, hay click chuot phai chon "Run as administrator"!
)
echo.
pause
