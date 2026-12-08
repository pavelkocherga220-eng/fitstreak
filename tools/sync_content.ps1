param(
  [switch]$ForceImages,
  [switch]$SkipPubGet
)

$ErrorActionPreference = "Stop"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

Write-Host "=== FitStreak Content Pipeline ===" -ForegroundColor Cyan

New-Item -ItemType Directory -Force -Path "assets\data" | Out-Null
New-Item -ItemType Directory -Force -Path "assets\exercises" | Out-Null

# 1. Load base exercises
$baseExRaw = [System.IO.File]::ReadAllText("content\exercises.json", [System.Text.Encoding]::UTF8) | ConvertFrom-Json
$exercisesById = [ordered]@{}
foreach ($e in $baseExRaw) {
  if ($exercisesById.Contains($e.id)) {
    throw "Duplicate exercise id in content/exercises.json: $($e.id)"
  }
  $exercisesById[$e.id] = $e
}

# 2. Load courses in order (01_..., 02_..., ...)
$courseFiles = Get-ChildItem "content\courses\*.json" | Sort-Object Name
if ($courseFiles.Count -eq 0) {
  throw "No course files found in content\courses\"
}

$courses = @()
$seenCourseIds = @{}
$seenLessonIds = @{}

foreach ($cf in $courseFiles) {
  $c = [System.IO.File]::ReadAllText($cf.FullName, [System.Text.Encoding]::UTF8) | ConvertFrom-Json

  if ($seenCourseIds.ContainsKey($c.id)) {
    throw "Duplicate course id '$($c.id)' in $($cf.Name)"
  }
  $seenCourseIds[$c.id] = $true

  if ($c.PSObject.Properties["new_exercises"] -and $c.new_exercises) {
    foreach ($ne in $c.new_exercises) {
      if (-not $exercisesById.Contains($ne.id)) {
        $exercisesById[$ne.id] = $ne
        Write-Host "[+EX] Added exercise '$($ne.id)' from $($cf.Name)" -ForegroundColor Cyan
      }
    }
  }

  $courses += $c
}

# 3. Validate links, translations, and timers
$emergency = [System.IO.File]::ReadAllText("content\emergency.json", [System.Text.Encoding]::UTF8) | ConvertFrom-Json

foreach ($id in $exercisesById.Keys) {
  $ex = $exercisesById[$id]
  if (-not $ex.ru.name -or -not $ex.en.name) {
    throw "Exercise '$id' is missing RU or EN name."
  }
  if ($ex.PSObject.Properties["regression_id"] -and $ex.regression_id) {
    if (-not $exercisesById.Contains($ex.regression_id)) {
      throw "Exercise '$id' has unknown regression_id '$($ex.regression_id)'."
    }
  }
}

$totalLessons = 0
foreach ($c in $courses) {
  if (-not $c.ru.title -or -not $c.en.title) {
    throw "Course '$($c.id)' is missing RU or EN title."
  }
  foreach ($l in $c.lessons) {
    $totalLessons++
    if ($seenLessonIds.ContainsKey($l.id)) {
      throw "Duplicate lesson id '$($l.id)' in course '$($c.id)'."
    }
    $seenLessonIds[$l.id] = $true
    if ([int]$l.laps -lt 1) {
      throw "Invalid laps in lesson '$($l.id)'."
    }
    foreach ($st in $l.steps) {
      if (-not $exercisesById.Contains($st.exercise_id)) {
        throw "Unknown exercise_id '$($st.exercise_id)' in lesson '$($l.id)' (course '$($c.id)')."
      }
      if ([int]$st.work_seconds -le 0) {
        throw "Invalid work_seconds in lesson '$($l.id)' for '$($st.exercise_id)'."
      }
    }
  }
}

foreach ($st in $emergency.steps) {
  if (-not $exercisesById.Contains($st.exercise_id)) {
    throw "Unknown exercise_id '$($st.exercise_id)' in emergency.json."
  }
}

Write-Host "[OK] Validated: $($courses.Count) courses, $totalLessons lessons, $($exercisesById.Count) exercises." -ForegroundColor Green

# 4. Check and download missing RepDB illustrations
function Test-HasExerciseAsset($exId) {
  if ((Test-Path "assets\exercises\${exId}_start.webp") -and (Test-Path "assets\exercises\${exId}_peak.webp")) {
    return $true
  }
  foreach ($ext in @("webp", "gif", "png", "jpg", "jpeg")) {
    if (Test-Path "assets\exercises\${exId}.$ext") { return $true }
  }
  return $false
}

$needDownload = @()
foreach ($id in $exercisesById.Keys) {
  $ex = $exercisesById[$id]
  if ($ForceImages -or -not (Test-HasExerciseAsset $id)) {
    if ($ex.PSObject.Properties["repdb_id"] -and $ex.repdb_id) {
      $needDownload += $ex
    } else {
      Write-Host "[WARN] Missing image and repdb_id for '$id'" -ForegroundColor Yellow
    }
  }
}

$downloaded = 0
if ($needDownload.Count -gt 0) {
  $baseUrl = "https://raw.githubusercontent.com/RepDB/exercise-dataset/main"
  Write-Host "Downloading missing RepDB illustrations ($($needDownload.Count) items)..." -ForegroundColor Cyan
  $raw = Invoke-RestMethod -Uri "$baseUrl/exercises.json"
  $repList = if ($raw.exercises) { $raw.exercises } else { @($raw) }
  $repById = @{}
  foreach ($item in $repList) { $repById[$item.id] = $item }

  foreach ($ex in $needDownload) {
    $item = $repById[$ex.repdb_id]
    if (-not $item) {
      Write-Host "[MISS] RepDB slug '$($ex.repdb_id)' not found for '$($ex.id)'" -ForegroundColor Red
      continue
    }
    Remove-Item "assets\exercises\$($ex.id)*.webp" -ErrorAction SilentlyContinue
    $flat = $item.images.flat
    if ($flat.start -and $flat.peak) {
      Invoke-WebRequest -Uri "$baseUrl/$($flat.start.TrimStart('/'))" -OutFile "assets\exercises\$($ex.id)_start.webp"
      Invoke-WebRequest -Uri "$baseUrl/$($flat.peak.TrimStart('/'))" -OutFile "assets\exercises\$($ex.id)_peak.webp"
      Write-Host "[+IMG 2F] $($ex.id) <- $($ex.repdb_id)" -ForegroundColor Green
      $downloaded++
    } elseif ($flat.main) {
      Invoke-WebRequest -Uri "$baseUrl/$($flat.main.TrimStart('/'))" -OutFile "assets\exercises\$($ex.id).webp"
      Write-Host "[+IMG 1F] $($ex.id) <- $($ex.repdb_id)" -ForegroundColor Green
      $downloaded++
    } else {
      Write-Host "[NO IMG] No flat image in RepDB for '$($ex.repdb_id)'" -ForegroundColor Yellow
    }
  }
} else {
  Write-Host "[OK] All illustrations are already in place." -ForegroundColor Green
}

# 5. Build assets/data/courses_ru.json and assets/data/courses_en.json
function Build-Catalog($lang) {
  $exOut = @()
  foreach ($id in $exercisesById.Keys) {
    $e = $exercisesById[$id]
    $loc = $e.$lang
    $obj = [ordered]@{
      id           = $e.id
      name         = $loc.name
      muscle_group = $loc.muscle_group
      tips         = @($loc.tips)
      icon         = $e.icon
    }
    if ($e.PSObject.Properties["regression_id"] -and $e.regression_id) {
      $obj["regression_id"] = $e.regression_id
    }
    $exOut += $obj
  }

  $coursesOut = @()
  foreach ($c in $courses) {
    $cLoc = $c.$lang
    $lessonsOut = @()
    foreach ($l in $c.lessons) {
      $lLoc = $l.$lang
      $lessonsOut += [ordered]@{
        id           = $l.id
        title        = $lLoc.title
        subtitle     = $lLoc.subtitle
        workout_type = $l.workout_type
        xp_reward    = [int]$l.xp_reward
        laps         = [int]$l.laps
        steps        = @($l.steps)
      }
    }
    $coursesOut += [ordered]@{
      id          = $c.id
      title       = $cLoc.title
      description = $cLoc.description
      level       = $c.level
      goal_tag    = $c.goal_tag
      is_pro      = [bool]$c.is_pro
      lessons     = $lessonsOut
    }
  }

  $emLoc = $emergency.$lang
  return [ordered]@{
    exercises        = $exOut
    emergency_lesson = [ordered]@{
      id           = $emergency.id
      title        = $emLoc.title
      subtitle     = $emLoc.subtitle
      workout_type = $emergency.workout_type
      xp_reward    = [int]$emergency.xp_reward
      laps         = [int]$emergency.laps
      steps        = @($emergency.steps)
    }
    courses          = $coursesOut
  }
}

[System.IO.File]::WriteAllText("assets\data\courses_ru.json", ((Build-Catalog "ru") | ConvertTo-Json -Depth 20 -Compress), $utf8NoBom)
[System.IO.File]::WriteAllText("assets\data\courses_en.json", ((Build-Catalog "en") | ConvertTo-Json -Depth 20 -Compress), $utf8NoBom)
Write-Host "[OK] Built assets\data\courses_ru.json and assets\data\courses_en.json" -ForegroundColor Green

if ($downloaded -gt 0 -and -not $SkipPubGet) {
  Write-Host "Running flutter pub get..." -ForegroundColor Cyan
  flutter pub get
}

Write-Host "=== Done! Ready to run ===" -ForegroundColor Green