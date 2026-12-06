# ==============================================================================
#  QUYNH APP HUB — Universal 1-Click Installer & Updater (PowerShell irm | iex)
#  Copyright: DINH VAN QUYNH - 0868.00.2468
# ==============================================================================
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$HubRepo = 'mrquynh91-cyber/lich-am-ota'
$HubBranch = 'main'

function Get-FreshJson {
  param(
    [string]$ApiUrl,
    [string]$FallbackUrl
  )
  $ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  if ($ApiUrl) {
    $sep = if ($ApiUrl.Contains('?')) { '&' } else { '?' }
    try {
      return Invoke-RestMethod -Uri "${ApiUrl}${sep}t=$ts" -Headers @{
        Accept       = 'application/vnd.github.raw+json'
        'User-Agent' = 'QuynhAppHub-PS'
      } -TimeoutSec 20
    } catch {}
  }
  if ($FallbackUrl) {
    $sep2 = if ($FallbackUrl.Contains('?')) { '&' } else { '?' }
    return Invoke-RestMethod -Uri "${FallbackUrl}${sep2}t=$ts" -Headers @{
      'User-Agent' = 'QuynhAppHub-PS'
    } -TimeoutSec 20
  }
  return $null
}

function Get-LatestReleaseAsset {
  param(
    [string]$Repo,
    [string]$Pattern
  )
  if (-not $Repo) { return $null }
  $ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  try {
    $rels = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases?per_page=10&t=$ts" -Headers @{
      Accept       = 'application/vnd.github+json'
      'User-Agent' = 'QuynhAppHub-PS'
    } -TimeoutSec 20
    foreach ($rel in $rels) {
      if (-not $rel.assets) { continue }
      foreach ($a in $rel.assets) {
        if ($a.name -like $Pattern -and $a.browser_download_url) {
          return [PSCustomObject]@{
            Version = [string]$rel.tag_name
            Name    = [string]$a.name
            Url     = [string]$a.browser_download_url
            SizeMB  = [math]::Round(([double]$a.size / 1MB), 2)
          }
        }
      }
    }
  } catch {}
  return $null
}

function Install-ChromeExtensionApp {
  param($App)
  Write-Host ""
  Write-Host ">>> Dang cai dat / cap nhat: $($App.name)" -ForegroundColor Cyan

  $detectFile = if ($App.detectFile) { [string]$App.detectFile } else { 'manifest.json' }
  $targets = New-Object System.Collections.Generic.List[string]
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
          $pref = Get-Content -LiteralPath $pf -Raw -Encoding UTF8 | ConvertFrom-Json
          $exts = $pref.extensions.settings
          if ($exts) {
            foreach ($prop in $exts.PSObject.Properties) {
              $p = [string]$prop.Value.path
              if (-not $p) { continue }
              $p = $p.TrimEnd('\')
              if ((Test-Path $p) -and (Test-Path (Join-Path $p $detectFile)) -and (Test-Path (Join-Path $p 'manifest.json'))) {
                $dup = $false
                foreach ($t in $targets) { if ($t -ieq $p) { $dup = $true; break } }
                if (-not $dup) { [void]$targets.Add($p) }
              }
            }
          }
        } catch {}
      }
    }
  }

  $isFirst = $false
  if ($targets.Count -eq 0) {
    $defFolder = if ($App.defaultFolder) { [string]$App.defaultFolder } else { $App.id }
    $defaultDir = Join-Path $env:LOCALAPPDATA $defFolder
    New-Item -ItemType Directory -Path $defaultDir -Force | Out-Null
    [void]$targets.Add($defaultDir)
    $isFirst = $true
    Write-Host "  Cai dat moi vao thu muc: $defaultDir" -ForegroundColor Yellow
  } else {
    Write-Host "  Da tim thay $($targets.Count) thu muc Extension:" -ForegroundColor Green
    foreach ($t in $targets) {
      $curV = '?'
      try { $curV = (Get-Content -LiteralPath (Join-Path $t 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json).version } catch {}
      Write-Host "    -> $t (hien tai: v$curV)" -ForegroundColor White
    }
  }

  Write-Host "  Dang kiem tra phien ban moi nhat..." -ForegroundColor Yellow
  $remote = Get-FreshJson -ApiUrl ([string]$App.manifestApiUrl) -FallbackUrl ([string]$App.manifestFallbackUrl)
  if (-not $remote -or -not $remote.version) {
    throw "Khong doc duoc manifest tu may chu."
  }

  $remoteVer = [string]$remote.version
  Write-Host "  Phien ban moi nhat : v$remoteVer" -ForegroundColor Green
  if ($remote.notes) {
    Write-Host "  Ghi chu            : $($remote.notes)" -ForegroundColor Gray
  }

  $bundleUrl = [string]$remote.bundleUrl
  if (-not $bundleUrl -or -not $bundleUrl.StartsWith('http')) {
    throw "Khong tim thay duong dan tai goi ZIP trong manifest."
  }

  $tmpZip = Join-Path $env:TEMP ("quynhhub_ext_" + [guid]::NewGuid().ToString('N') + '.zip')
  $tmpExtract = Join-Path $env:TEMP ("quynhhub_ext_" + [guid]::NewGuid().ToString('N'))

  try {
    Write-Host "  Dang tai goi cap nhat..." -ForegroundColor Yellow
    Invoke-WebRequest -Uri $bundleUrl -OutFile $tmpZip -UseBasicParsing -TimeoutSec 90
    Write-Host "  Dang giai nen va cap nhat tu dong..." -ForegroundColor Yellow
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
      try { $newV = (Get-Content -LiteralPath (Join-Path $destDir 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json).version } catch {}
      Write-Host "  [OK] Da cap nhat xong -> v$newV tai: $destDir" -ForegroundColor Green
    }

    Write-Host ""
    if ($isFirst) {
      $firstPath = $targets[0]
      try { Set-Clipboard -Value $firstPath } catch {}
      Write-Host "  HOAN TAT! Da copy san duong dan: $firstPath" -ForegroundColor Green
      Write-Host "  Mo Chrome -> chrome://extensions -> Bat 'Che do nha phat trien' -> 'Tai tien ich da giai nen' -> Dan Ctrl+V!" -ForegroundColor Yellow
    } else {
      Write-Host "  THANH CONG! Giu nguyen 100% du lieu. Bam F5 tren tab Lich Am (hoac Tai lai trong chrome://extensions) la xong!" -ForegroundColor Green
    }
  } finally {
    if (Test-Path $tmpZip) { Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue }
    if (Test-Path $tmpExtract) { Remove-Item -LiteralPath $tmpExtract -Recurse -Force -ErrorAction SilentlyContinue }
  }
}

function Install-WindowsZipApp {
  param($App)
  Write-Host ""
  Write-Host ">>> Dang cai dat / cap nhat: $($App.name)" -ForegroundColor Cyan

  $zipUrl = ''
  $verTag = ''
  if ($App.releaseRepo -and $App.assetPattern) {
    $asset = Get-LatestReleaseAsset -Repo ([string]$App.releaseRepo) -Pattern ([string]$App.assetPattern)
    if ($asset) {
      $zipUrl = $asset.Url
      $verTag = $asset.Version
      Write-Host "  Tim thay goi: $($asset.Name) ($($asset.SizeMB) MB, $verTag)" -ForegroundColor Green
    }
  }
  if (-not $zipUrl -and $App.fallbackZipUrl) {
    $zipUrl = [string]$App.fallbackZipUrl
  }
  if (-not $zipUrl) {
    throw "Khong tim thay goi cai dat ZIP cho $($App.name)."
  }

  $folderName = if ($App.installFolder) { [string]$App.installFolder } else { $App.id }
  $installDir = Join-Path $env:LOCALAPPDATA $folderName
  New-Item -ItemType Directory -Path $installDir -Force | Out-Null

  if ($App.processName) {
    $procs = Get-Process -Name ([string]$App.processName) -ErrorAction SilentlyContinue
    if ($procs) {
      Write-Host "  Dang tam dung phien ban cu dang chay..." -ForegroundColor Yellow
      $procs | Stop-Process -Force -ErrorAction SilentlyContinue
      Start-Sleep -Milliseconds 600
    }
  }

  $tmpZip = Join-Path $env:TEMP ("quynhhub_win_" + [guid]::NewGuid().ToString('N') + '.zip')
  try {
    Write-Host "  Dang tai goi cai dat..." -ForegroundColor Yellow
    Invoke-WebRequest -Uri $zipUrl -OutFile $tmpZip -UseBasicParsing -TimeoutSec 120
    Write-Host "  Dang giai nen vao: $installDir" -ForegroundColor Yellow
    Expand-Archive -Path $tmpZip -DestinationPath $installDir -Force

    $exePath = Join-Path $installDir ([string]$App.exeName)
    $iconPath = if ($App.iconName -and (Test-Path (Join-Path $installDir ([string]$App.iconName)))) {
      Join-Path $installDir ([string]$App.iconName)
    } else {
      $exePath
    }

    if (Test-Path $exePath) {
      $scName = if ($App.shortcutName) { [string]$App.shortcutName } else { $folderName }
      try {
        $ws = New-Object -ComObject WScript.Shell
        $desk = [Environment]::GetFolderPath('Desktop')
        $s1 = $ws.CreateShortcut((Join-Path $desk "$scName.lnk"))
        $s1.TargetPath = $exePath
        $s1.WorkingDirectory = $installDir
        $s1.IconLocation = $iconPath
        $s1.Save()

        $prog = [Environment]::GetFolderPath('Programs')
        $s2 = $ws.CreateShortcut((Join-Path $prog "$scName.lnk"))
        $s2.TargetPath = $exePath
        $s2.WorkingDirectory = $installDir
        $s2.IconLocation = $iconPath
        $s2.Save()
        Write-Host "  [OK] Da tao shortcut ngoai Desktop & Start Menu!" -ForegroundColor Green
      } catch {
        Write-Host "  [Canh bao] Khong tao duoc shortcut: $($_.Exception.Message)" -ForegroundColor Yellow
      }

      if ($App.startupRegName) {
        try {
          $sArgs = if ($App.startupArgs) { " $($App.startupArgs)" } else { '' }
          Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name ([string]$App.startupRegName) -Value "`"$exePath`"$sArgs"
          Write-Host "  [OK] Da bat tu dong khoi dong cung Windows!" -ForegroundColor Green
        } catch {}
      }

      Write-Host "  [OK] Dang mo ung dung..." -ForegroundColor Green
      if ($App.launchArgs) {
        Start-Process -FilePath $exePath -ArgumentList ([string]$App.launchArgs) -WorkingDirectory $installDir
      } else {
        Start-Process -FilePath $exePath -WorkingDirectory $installDir
      }
    } else {
      Write-Host "  [OK] Da giai nen xong tai: $installDir" -ForegroundColor Green
      Start-Process explorer.exe $installDir
    }
  } finally {
    if (Test-Path $tmpZip) { Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue }
  }
}

function Invoke-DownloadFileApp {
  param($App)
  Write-Host ""
  Write-Host ">>> Dang tai file: $($App.name)" -ForegroundColor Cyan

  $fileUrl = ''
  $fileName = if ($App.defaultFileName) { [string]$App.defaultFileName } else { "$($App.id).bin" }

  if ($App.manifestApiUrl -or $App.manifestFallbackUrl) {
    $m = Get-FreshJson -ApiUrl ([string]$App.manifestApiUrl) -FallbackUrl ([string]$App.manifestFallbackUrl)
    $field = if ($App.manifestUrlField) { [string]$App.manifestUrlField } else { 'apkUrl' }
    if ($m -and $m.$field -and ([string]$m.$field).StartsWith('http')) {
      $fileUrl = [string]$m.$field
      $leaf = Split-Path -Leaf ([Uri]$fileUrl).AbsolutePath
      if ($leaf) { $fileName = $leaf }
      if ($m.version) { Write-Host "  Phien ban moi nhat: v$($m.version)" -ForegroundColor Green }
    }
  }

  if (-not $fileUrl -and $App.releaseRepo -and $App.assetPattern) {
    $asset = Get-LatestReleaseAsset -Repo ([string]$App.releaseRepo) -Pattern ([string]$App.assetPattern)
    if ($asset) {
      $fileUrl = $asset.Url
      $fileName = $asset.Name
      Write-Host "  Tim thay: $($asset.Name) ($($asset.SizeMB) MB, $($asset.Version))" -ForegroundColor Green
    }
  }

  if (-not $fileUrl -and $App.url) {
    $fileUrl = [string]$App.url
  }

  if (-not $fileUrl) {
    throw "Khong tim thay duong dan tai file cho $($App.name)."
  }

  $dlDir = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads\QuynhApps'
  New-Item -ItemType Directory -Path $dlDir -Force | Out-Null
  $outFile = Join-Path $dlDir $fileName

  Write-Host "  Dang tai xuong: $outFile ..." -ForegroundColor Yellow
  Invoke-WebRequest -Uri $fileUrl -OutFile $outFile -UseBasicParsing -TimeoutSec 180
  $sz = [math]::Round(((Get-Item -LiteralPath $outFile).Length / 1MB), 2)
  Write-Host "  [OK] Da tai xong ($sz MB): $outFile" -ForegroundColor Green
  Write-Host "  Dang mo thu muc chua file..." -ForegroundColor Gray
  Start-Process explorer.exe "/select,`"$outFile`""
}

function Invoke-CustomPs1App {
  param($App)
  Write-Host ""
  Write-Host ">>> Dang chay script: $($App.name)" -ForegroundColor Cyan
  $u = [string]$App.scriptUrl
  if (-not $u) { throw "Thieu scriptUrl trong catalog." }
  $code = Invoke-RestMethod -Uri $u -Headers @{ 'User-Agent' = 'QuynhAppHub-PS' } -TimeoutSec 30
  Invoke-Expression $code
}

function Invoke-SelectedApp {
  param($App)
  try {
    switch ([string]$App.type) {
      'chrome-ext-manifest' { Install-ChromeExtensionApp -App $App }
      'windows-zip-app'     { Install-WindowsZipApp -App $App }
      'download-file'       { Invoke-DownloadFileApp -App $App }
      'ps1-script'          { Invoke-CustomPs1App -App $App }
      default               { Write-Host "  [LOI] Khong ho tro kieu cai dat: $($App.type)" -ForegroundColor Red }
    }
  } catch {
    Write-Host ""
    Write-Host "  [LOI] $($_.Exception.Message)" -ForegroundColor Red
  }
}

function Load-AppCatalog {
  $cat = Get-FreshJson `
    -ApiUrl "https://api.github.com/repos/$HubRepo/contents/apps-catalog.json?ref=$HubBranch" `
    -FallbackUrl "https://raw.githubusercontent.com/$HubRepo/$HubBranch/apps-catalog.json"
  if (-not $cat -or -not $cat.apps) {
    throw "Khong tai duoc danh sach ung dung (apps-catalog.json). Kiem tra ket noi mang!"
  }
  return $cat
}

# ==================== MAIN ENTRYPOINT ====================
try {
  $catalog = Load-AppCatalog
} catch {
  Write-Host "[LOI] $($_.Exception.Message)" -ForegroundColor Red
  return
}

# Support direct 1-shot invocation via URL path (e.g. irm https://go.mr-quynh91.workers.dev/licham | iex)
$autoTarget = [string]$Global:QuynhHubAutoRun
$Global:QuynhHubAutoRun = $null
if ($autoTarget) {
  $match = $catalog.apps | Where-Object { $_.id -ieq $autoTarget } | Select-Object -First 1
  if ($match) {
    Write-Host "====================================================================" -ForegroundColor Cyan
    Write-Host "  $($catalog.hubTitle)" -ForegroundColor Yellow
    Write-Host "  $($catalog.author)" -ForegroundColor DarkGray
    Write-Host "====================================================================" -ForegroundColor Cyan
    Invoke-SelectedApp -App $match
    return
  } else {
    Write-Host "[Canh bao] Khong tim thay ung dung co ma '$autoTarget'. Dang mo menu day du..." -ForegroundColor Yellow
  }
}

while ($true) {
  Write-Host ""
  Write-Host "====================================================================" -ForegroundColor Cyan
  Write-Host "  $($catalog.hubTitle)" -ForegroundColor Yellow
  Write-Host "  $($catalog.author)" -ForegroundColor DarkGray
  Write-Host "====================================================================" -ForegroundColor Cyan
  Write-Host ""

  $idx = 1
  foreach ($app in $catalog.apps) {
    $catTag = if ($app.category) { "[$($app.category)]" } else { "" }
    Write-Host ("  [{0}] {1} " -f $idx, $app.name) -ForegroundColor White -NoNewline
    Write-Host $catTag -ForegroundColor DarkCyan
    if ($app.desc) {
      Write-Host ("      -> {0}" -f $app.desc) -ForegroundColor DarkGray
    }
    $idx++
  }

  Write-Host ""
  Write-Host "  [R] Tai lai danh sach app moi nhat" -ForegroundColor DarkYellow
  Write-Host "  [0] Thoat" -ForegroundColor DarkGray
  Write-Host "--------------------------------------------------------------------" -ForegroundColor DarkCyan
  $choice = (Read-Host "  Chon so ung dung can cai / cap nhat (VD: 1)").Trim()

  if ($choice -eq '0' -or $choice -ieq 'q' -or $choice -ieq 'exit') {
    Write-Host "  Tam biet!" -ForegroundColor Cyan
    break
  }
  if ($choice -ieq 'r') {
    try {
      $catalog = Load-AppCatalog
      Write-Host "  [OK] Da tai lai danh sach moi nhat!" -ForegroundColor Green
    } catch {
      Write-Host "  [LOI] $($_.Exception.Message)" -ForegroundColor Red
    }
    continue
  }

  $num = 0
  if ([int]::TryParse($choice, [ref]$num) -and $num -ge 1 -and $num -le $catalog.apps.Count) {
    $selected = $catalog.apps[$num - 1]
    Invoke-SelectedApp -App $selected
    Write-Host ""
    $again = (Read-Host "  Nhan Enter de quay lai menu (hoac nhap 0 de thoat)").Trim()
    if ($again -eq '0') { break }
  } else {
    Write-Host "  Lua chon khong hop le, vui long nhap tu 1 den $($catalog.apps.Count)." -ForegroundColor Red
  }
}
