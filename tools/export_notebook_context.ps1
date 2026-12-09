param([switch]$Quiet)
$ErrorActionPreference = "Stop"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$root = (Get-Location).Path
if (-not (Test-Path (Join-Path $root "pubspec.yaml")) -or -not (Test-Path (Join-Path $root "lib"))) {
  throw "Запусти скрипт из корня Flutter-проекта (рядом с pubspec.yaml и папкой lib/). Текущая папка: $root"
}
$outDir = Join-Path $root "notebook_exports"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
function Get-RelPath([string]$p) { return $p.Substring($root.Length).TrimStart("\","/") -replace "\\","/" }
$codeSb = New-Object System.Text.StringBuilder
$null = $codeSb.AppendLine("# FitStreak - Актуальный исходный код")
$null = $codeSb.AppendLine("Обновлено: " + (Get-Date -Format "yyyy-MM-dd HH:mm"))
$null = $codeSb.AppendLine("")
foreach ($rel in @("pubspec.yaml", "firestore.rules")) {
  $full = Join-Path $root $rel
  if (Test-Path $full) {
    $null = $codeSb.AppendLine("## " + $rel)
    $null = $codeSb.AppendLine("``````yaml")
    $null = $codeSb.AppendLine([System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8))
    $null = $codeSb.AppendLine("``````")
    $null = $codeSb.AppendLine("")
  }
}
$srcFiles = @(Get-ChildItem (Join-Path $root "lib") -Recurse -File -Filter "*.dart" | Sort-Object FullName)
if (Test-Path (Join-Path $root "functions")) { $srcFiles += Get-ChildItem (Join-Path $root "functions") -Recurse -File | Where-Object { $_.Extension -in @(".ts",".js",".dart",".json") -and $_.FullName -notmatch "\\node_modules\\" } | Sort-Object FullName }
foreach ($f in $srcFiles) {
  $rel = Get-RelPath $f.FullName
  $ext = $f.Extension.TrimStart(".")
  if ([string]::IsNullOrWhiteSpace($ext)) { $ext = "text" }
  $null = $codeSb.AppendLine("## " + $rel)
  $null = $codeSb.AppendLine("``````" + $ext)
  $null = $codeSb.AppendLine([System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8))
  $null = $codeSb.AppendLine("``````")
  $null = $codeSb.AppendLine("")
}
[System.IO.File]::WriteAllText((Join-Path $outDir "fitstreak_01_codebase.md"), $codeSb.ToString(), $utf8NoBom)
$atSb = New-Object System.Text.StringBuilder
$null = $atSb.AppendLine("# FitStreak - Ассеты и автотесты")
$null = $atSb.AppendLine("Обновлено: " + (Get-Date -Format "yyyy-MM-dd HH:mm"))
$null = $atSb.AppendLine("")
if (Test-Path (Join-Path $root "assets")) {
  $assetFiles = Get-ChildItem (Join-Path $root "assets") -Recurse -File | Sort-Object FullName
  $null = $atSb.AppendLine("## Каталог ассетов (всего: " + $assetFiles.Count + ")")
  $null = $atSb.AppendLine("")
  foreach ($af in $assetFiles) {
    $kb = [math]::Round($af.Length / 1KB, 1)
    $null = $atSb.AppendLine("- ``" + (Get-RelPath $af.FullName) + "`` (" + $kb + " KB)")
  }
  $null = $atSb.AppendLine("")
  foreach ($cfg in ($assetFiles | Where-Object { $_.Extension -in @(".json",".txt",".csv") })) {
    if ($cfg.Length -le 250KB) {
      $null = $atSb.AppendLine("### Ассет: " + (Get-RelPath $cfg.FullName))
      $null = $atSb.AppendLine("``````text")
      $null = $atSb.AppendLine([System.IO.File]::ReadAllText($cfg.FullName, [System.Text.Encoding]::UTF8))
      $null = $atSb.AppendLine("``````")
      $null = $atSb.AppendLine("")
    }
  }
}
if (Test-Path (Join-Path $root "test")) {
  $testFiles = Get-ChildItem (Join-Path $root "test") -Recurse -File -Filter "*.dart" | Sort-Object FullName
  $null = $atSb.AppendLine("## Автотесты (файлов: " + $testFiles.Count + ")")
  $null = $atSb.AppendLine("")
  foreach ($tf in $testFiles) {
    $null = $atSb.AppendLine("### " + (Get-RelPath $tf.FullName))
    $null = $atSb.AppendLine("``````dart")
    $null = $atSb.AppendLine([System.IO.File]::ReadAllText($tf.FullName, [System.Text.Encoding]::UTF8))
    $null = $atSb.AppendLine("``````")
    $null = $atSb.AppendLine("")
  }
}
[System.IO.File]::WriteAllText((Join-Path $outDir "fitstreak_02_assets_and_tests.md"), $atSb.ToString(), $utf8NoBom)
$bpOut = Join-Path $outDir "fitstreak_03_project_blueprint.md"
if (-not (Test-Path $bpOut)) {
  $bp = @(
    "# FitStreak - Карта проекта и дорожная карта",
    "## Текущий статус",
    "- Автотесты: 70/70 проходят стабильно.",
    "- Экран тренировки: круглый медальон внутри гладкого неонового кольца (60-120 FPS), парящая капсула времени и тёмный стеклянный док снизу.",
    "- Фоновая музыка: 5 режимов (tabata, strength, classic, yoga, morning), автоподбор, ducking под голос тренера и выбор режима в шторке звука.",
    "## Следующие этапы",
    "1. Проактивная система целей с наградами и умной адаптацией планки.",
    "2. Проверка веса APK (--split-per-abi), аналитика, монетизация и релиз."
  ) -join "`n"
  [System.IO.File]::WriteAllText($bpOut, $bp, $utf8NoBom)
}
if (-not $Quiet) {
  Write-Host "[OK] Выгрузка готова в $outDir (файлов кода: $($srcFiles.Count)):" -ForegroundColor Green
  Get-ChildItem $outDir -File | ForEach-Object {
    $kb = [math]::Round($_.Length / 1KB, 1)
    Write-Host ("  - {0,-35} {1,8} KB" -f $_.Name, $kb) -ForegroundColor Cyan
  }
}