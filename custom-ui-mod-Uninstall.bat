<# :
@echo off
setlocal
set "SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "& ([ScriptBlock]::Create((Get-Content -LiteralPath $env:SELF -Raw)))"
exit /b %errorlevel%
#>

$ErrorActionPreference = 'Stop'

# If Vivaldi is installed somewhere unusual (e.g. a standalone install),
# put the path of its "Application" folder between the quotes.
$customPath = ''

function Wait-Exit([int]$code) {
  Read-Host 'Press Enter to close' | Out-Null
  exit $code
}

try {
  $srcDir = Split-Path -Parent $env:SELF
  # Find the newest Vivaldi version folder
  $roots = @(
    $customPath
    "$env:LOCALAPPDATA\Vivaldi\Application"
    "$env:ProgramFiles\Vivaldi\Application"
    "${env:ProgramFiles(x86)}\Vivaldi\Application"
  ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
  $dstDir = $null
  foreach ($root in $roots) {
    $latest = Get-ChildItem -LiteralPath $root -Directory |
    Where-Object { $_.Name -match '^\d+(\.\d+){3}$' -and
    (Test-Path -LiteralPath (Join-Path $_.FullName 'resources\vivaldi\window.html')) } |
    Sort-Object { [version]$_.Name } -Descending |
    Select-Object -First 1
    if ($latest) { $dstDir = Join-Path $latest.FullName 'resources\vivaldi'; break }
  }
  if (-not $dstDir) { throw 'Vivaldi not found. Set $customPath near the top of this file.' }
  Write-Host "Source:      $srcDir"
  Write-Host "Destination: $dstDir"
  # Ask for admin rights only if the folder is not writable
  try {
    $probe = Join-Path $dstDir ([guid]::NewGuid().ToString())
    [IO.File]::WriteAllText($probe, '')
    Remove-Item -LiteralPath $probe
  } catch [UnauthorizedAccessException] {
    Write-Host 'Administrator rights needed, relaunching...'
    Start-Process -FilePath $env:SELF -Verb RunAs
    exit 0
  }
  # Remove only our two lines, so nothing else in window.html is affected
  Write-Host 'Cleaning window.html...'
  $htmlPath = Join-Path $dstDir 'window.html'
  $html = [IO.File]::ReadAllText($htmlPath)
  $html = $html -replace '[ \t]*<link[^>]*href="style/custom-ui-mod\.css"[^>]*>\r?\n?', ''
  $html = $html -replace '[ \t]*<script[^>]*src="custom-ui-mod\.js"[^>]*>\s*</script>\r?\n?', ''
  [IO.File]::WriteAllText($htmlPath, $html, (New-Object Text.UTF8Encoding $false))
  Write-Host 'Deleting mod files...'
  $iconDir = Join-Path $dstDir 'style\icons'
  $files = @(
    Join-Path $dstDir 'custom-ui-mod.js'
    Join-Path $dstDir 'style\custom-ui-mod.css'
    Get-ChildItem -LiteralPath $srcDir -Filter *.png -File |
      ForEach-Object { Join-Path $iconDir $_.Name }
  )
  $files | Where-Object { Test-Path -LiteralPath $_ } |
    ForEach-Object { Remove-Item -LiteralPath $_ -Force }
  # Remove the icons folder only if nothing else is left in it
  if ((Test-Path -LiteralPath $iconDir) -and -not (Get-ChildItem -LiteralPath $iconDir -Force)) {
    Remove-Item -LiteralPath $iconDir
  }
  Write-Host 'Done. Restart Vivaldi to finish.' -ForegroundColor Green
  Wait-Exit 0
} catch {
  Write-Host "Error: $_" -ForegroundColor Red
  Wait-Exit 1
}
