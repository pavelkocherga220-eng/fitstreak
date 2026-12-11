$ErrorActionPreference = "Stop"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$root = (Get-Location).Path
if (-not (Test-Path (Join-Path $root "pubspec.yaml"))) {
  throw "Запускай из корня проекта FitStreak (где лежит pubspec.yaml)."
}

$searchDirs = @(
  (Join-Path $root "assets\mascot"),
  (Join-Path $env:USERPROFILE "Downloads"),
  (Join-Path $env:USERPROFILE "Desktop"),
  (Join-Path $env:USERPROFILE "OneDrive\Desktop"),
  (Join-Path $env:USERPROFILE "OneDrive\Рабочий стол")
) | Where-Object { Test-Path $_ }

function Find-AssetFile($baseName) {
  foreach ($dir in $searchDirs) {
    foreach ($ext in @("png", "webp", "jpg", "jpeg")) {
      $p = Join-Path $dir "$baseName.$ext"
      if (Test-Path $p) { return (Get-Item $p) }
    }
  }
  return $null
}

Write-Host "=== Установка ассетов маскота FitStreak ===" -ForegroundColor Cyan

# 1. Позы маскота -> assets/mascot/
New-Item -ItemType Directory -Force -Path (Join-Path $root "assets\mascot") | Out-Null
$installed = 0
foreach ($pose in @("bear_idle", "bear_victory", "bear_league", "bear_freeze")) {
  $f = Find-AssetFile $pose
  if ($f) {
    $dst = Join-Path $root ("assets\mascot\" + $pose + $f.Extension.ToLower())
    if ($f.FullName -ne $dst) { Copy-Item $f.FullName $dst -Force }
    Write-Host ("  [OK] Маскот: {0} ({1} KB)" -f (Split-Path $dst -Leaf), [math]::Round($f.Length / 1KB, 1)) -ForegroundColor Green
    $installed++
  } else {
    Write-Host "  [--] Не найден $pose.(png/webp/jpg) - останется встроенный fallback" -ForegroundColor DarkGray
  }
}

# 2. Обложки курсов -> assets/covers/
New-Item -ItemType Directory -Force -Path (Join-Path $root "assets\covers") | Out-Null
$coursesJson = Get-Content (Join-Path $root "assets\data\courses_ru.json") -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($course in $coursesJson.courses) {
  $f = Find-AssetFile $course.id
  if ($f) {
    $dst = Join-Path $root ("assets\covers\" + $course.id + $f.Extension.ToLower())
    if ($f.FullName -ne $dst) { Copy-Item $f.FullName $dst -Force }
    Write-Host ("  [OK] Обложка курса: {0}" -f (Split-Path $dst -Leaf)) -ForegroundColor Green
    $installed++
  }
}

# 3. Фоны победы -> assets/victory/
New-Item -ItemType Directory -Force -Path (Join-Path $root "assets\victory") | Out-Null
foreach ($vName in @("victory_strength", "victory_cardio", "victory_mobility", "victory_general")) {
  $f = Find-AssetFile $vName
  if ($f) {
    $dst = Join-Path $root ("assets\victory\" + $vName + $f.Extension.ToLower())
    if ($f.FullName -ne $dst) { Copy-Item $f.FullName $dst -Force }
    Write-Host ("  [OK] Фон победы: {0}" -f (Split-Path $dst -Leaf)) -ForegroundColor Green
    $installed++
  }
}

# 4. Иконка приложения + нативный сплеш (убирает синий логотип Flutter)
$iconFile = Find-AssetFile "bear_icon"
if ($iconFile) {
  $webIcon = Join-Path $root "web\icons\Icon-512.png"
  $ext = $iconFile.Extension.ToLower()
  if ($ext -eq ".jpg" -or $ext -eq ".jpeg") {
    Add-Type -AssemblyName System.Drawing
    $img = [System.Drawing.Image]::FromFile($iconFile.FullName)
    try {
      $img.Save($webIcon, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally {
      $img.Dispose()
    }
    Write-Host "  [OK] Конвертирован $($iconFile.Name) -> web\icons\Icon-512.png" -ForegroundColor Green
  } else {
    Copy-Item $iconFile.FullName $webIcon -Force
    Write-Host "  [OK] Обновлён web\icons\Icon-512.png из $($iconFile.Name)" -ForegroundColor Green
  }

  $pubPath = Join-Path $root "pubspec.yaml"
  $pubTxt = [System.IO.File]::ReadAllText($pubPath, [System.Text.Encoding]::UTF8)
  $pubTxt = $pubTxt.Replace('"#121212"', '"#0F1115"')
  [System.IO.File]::WriteAllText($pubPath, $pubTxt, $utf8NoBom)

  Write-Host "Генерирую адаптивную иконку и нативный Splash Screen..." -ForegroundColor Cyan
  dart run flutter_launcher_icons
  if ($LASTEXITCODE -ne 0) { throw "Ошибка flutter_launcher_icons" }
  dart run flutter_native_splash:create
  if ($LASTEXITCODE -ne 0) { throw "Ошибка flutter_native_splash" }
  $installed++
} else {
  Write-Host "  [--] Не найден bear_icon.(png/jpg) - иконка и сплеш пока не перегенерированы" -ForegroundColor Yellow
}

flutter pub get
Write-Host "`n[ГОТОВО] Обработано ассетов: $installed. Теперь можно собирать релиз." -ForegroundColor Green