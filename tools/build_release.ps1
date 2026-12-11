param(
  [ValidateSet("google_play", "rustore", "all")]
  [string]$Store = "google_play",
  [string]$RevenueCatKey = "",
  [string]$AdmobRewardedId = "",
  [string]$AdmobAppId = ""
)

$ErrorActionPreference = "Stop"
$root = (Get-Location).Path
if (-not (Test-Path (Join-Path $root "pubspec.yaml"))) {
  throw "Запускай из корня проекта FitStreak (где лежит pubspec.yaml)."
}

$keyProps = Join-Path $root "android\key.properties"
$keystore = Join-Path $root "android\app\upload-keystore.jks"
if (-not (Test-Path $keyProps) -or -not (Test-Path $keystore)) {
  throw "Не найден android\key.properties или android\app\upload-keystore.jks - релизная подпись невозможна."
}

$commonDefines = @()
if ($RevenueCatKey) { $commonDefines += "--dart-define=REVENUECAT_ANDROID_KEY=$RevenueCatKey" }
if ($AdmobRewardedId) { $commonDefines += "--dart-define=ADMOB_REWARDED_ANDROID_ID=$AdmobRewardedId" }
if ($AdmobAppId) { $commonDefines += "--android-project-arg=ADMOB_APP_ID=$AdmobAppId" }

if ($Store -eq "google_play" -or $Store -eq "all") {
  Write-Host "`n=== Сборка релиза для Google Play (.aab + arm64 .apk) ===" -ForegroundColor Cyan
  $gpArgs = @(
    "build", "appbundle", "--release",
    "--flavor", "googlePlay",
    "--dart-define=STORE_CHANNEL=google_play",
    "--obfuscate",
    "--split-debug-info=build/debug-info/google_play"
  ) + $commonDefines
  & flutter @gpArgs
  if ($LASTEXITCODE -ne 0) { throw "Ошибка сборки AAB для Google Play" }

  $aab = Get-Item (Join-Path $root "build\app\outputs\bundle\googlePlayRelease\app-googlePlay-release.aab")
  Write-Host ("  [OK] AAB для Google Play: {0} ({1} MB)" -f $aab.FullName, [math]::Round($aab.Length / 1MB, 2)) -ForegroundColor Green

  $gpApkArgs = @(
    "build", "apk", "--release",
    "--flavor", "googlePlay",
    "--split-per-abi",
    "--dart-define=STORE_CHANNEL=google_play",
    "--obfuscate",
    "--split-debug-info=build/debug-info/google_play"
  ) + $commonDefines
  & flutter @gpApkArgs
  if ($LASTEXITCODE -ne 0) { throw "Ошибка сборки APK для Google Play" }

  $apkGp = Get-Item (Join-Path $root "build\app\outputs\flutter-apk\app-arm64-v8a-googleplay-release.apk")
  Write-Host ("  [OK] APK для теста на телефоне: {0} ({1} MB)" -f $apkGp.FullName, [math]::Round($apkGp.Length / 1MB, 2)) -ForegroundColor Green
}

if ($Store -eq "rustore" -or $Store -eq "all") {
  Write-Host "`n=== Сборка релиза для RuStore (подписанный .apk) ===" -ForegroundColor Cyan
  $rsArgs = @(
    "build", "apk", "--release",
    "--flavor", "rustore",
    "--dart-define=STORE_CHANNEL=rustore",
    "--obfuscate",
    "--split-debug-info=build/debug-info/rustore"
  )
  & flutter @rsArgs
  if ($LASTEXITCODE -ne 0) { throw "Ошибка сборки APK для RuStore" }

  $apkRs = Get-Item (Join-Path $root "build\app\outputs\flutter-apk\app-rustore-release.apk")
  Write-Host ("  [OK] APK для RuStore: {0} ({1} MB)" -f $apkRs.FullName, [math]::Round($apkRs.Length / 1MB, 2)) -ForegroundColor Green
}

Write-Host "`n[ГОТОВО] Релизные артефакты собраны и подписаны!" -ForegroundColor Green