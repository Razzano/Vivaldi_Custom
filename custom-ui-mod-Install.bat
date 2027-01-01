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
  # Make sure the mod files are all here before touching Vivaldi
  foreach ($name in 'custom-ui-mod.js', 'custom-ui-mod.css') {
    if (-not (Test-Path -LiteralPath (Join-Path $srcDir $name))) {
      throw "Missing $name in $srcDir"
    }
  }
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
  Write-Host 'Copying mod files...'
  $iconDir = Join-Path $dstDir 'style\icons'
  New-Item -ItemType Directory -Path $iconDir -Force | Out-Null
  Get-ChildItem -LiteralPath $srcDir -Filter *.png -File |
    ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $iconDir -Force }
  Copy-Item -LiteralPath (Join-Path $srcDir 'custom-ui-mod.js') -Destination $dstDir -Force
  Copy-Item -LiteralPath (Join-Path $srcDir 'custom-ui-mod.css') -Destination (Join-Path $dstDir 'style') -Force
  Write-Host 'Updating window.html...'
  $htmlPath = Join-Path $dstDir 'window.html'
  $html = [IO.File]::ReadAllText($htmlPath)
  if ($html -notmatch '</head>' -or $html -notmatch '</body>') {
    throw 'window.html has no </head> or </body> tag, so it was not changed.'
  }
  if ($html -notmatch 'style/custom-ui-mod\.css') {
    $html = $html -replace '</head>', "  <link rel=`"stylesheet`" href=`"style/custom-ui-mod.css`" />`r`n</head>"
  }
  if ($html -notmatch 'src="custom-ui-mod\.js"') {
    $html = $html -replace '</body>', "  <script src=`"custom-ui-mod.js`"></script>`r`n</body>"
  }
  [IO.File]::WriteAllText($htmlPath, $html, (New-Object Text.UTF8Encoding $false))
  # Desktop shortcuts (works with or without OneDrive)
  $desktop = [Environment]::GetFolderPath('Desktop')
  $shell = New-Object -ComObject WScript.Shell
  $links = @{
    "$(Split-Path -Leaf $srcDir).lnk" = $srcDir
    'vivaldi folder.lnk'              = $dstDir
  }
  foreach ($link in $links.GetEnumerator()) {
    $shortcut = $shell.CreateShortcut((Join-Path $desktop $link.Key))
    $shortcut.TargetPath = $link.Value
    $shortcut.Save()
  }
  Write-Host 'Done. Restart Vivaldi to apply the mod.' -ForegroundColor Green
  Wait-Exit 0
} catch {
  Write-Host "Error: $_" -ForegroundColor Red
  Wait-Exit 1
}
