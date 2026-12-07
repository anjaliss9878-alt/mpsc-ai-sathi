param(
  [Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)]
  [string[]]$FlutterArgs
)

$ErrorActionPreference = 'Stop'

function Get-SpaceFreePath([string]$Path) {
  $resolved = (Get-Item -LiteralPath $Path -ErrorAction Stop).FullName
  if ($resolved -notmatch '\s') { return $resolved }

  $output = & $env:ComSpec /d /c ('for %I in ("' + $resolved + '") do @echo %~sI')
  $exitCode = $LASTEXITCODE
  $shortPath = [string]($output | Select-Object -Last 1)
  $shortPath = $shortPath.Trim()
  if ($exitCode -ne 0 -or [string]::IsNullOrWhiteSpace($shortPath)) {
    throw "Cannot resolve a short path for '$resolved'."
  }
  if (-not (Test-Path -LiteralPath $shortPath -PathType Leaf)) {
    Write-Warning "Short path '$shortPath' is unavailable; using the resolved Flutter path."
    return $resolved
  }
  if ($shortPath -match '\s') {
    throw "No space-free short path exists for '$resolved'. Move the Flutter SDK to a path without spaces, or enable 8.3 names and ensure the SDK directory has a short name."
  }
  return $shortPath
}

if ($FlutterArgs.Count -eq 0) {
  throw 'Pass Flutter CLI arguments, for example: run --device-id=web-server.'
}
if ($PSBoundParameters.ContainsKey('Debug')) {
  $FlutterArgs += '--debug'
}
if ($PSBoundParameters.ContainsKey('Verbose')) {
  $FlutterArgs += '--verbose'
}

$FlutterPath = $env:MPSC_FLUTTER_PATH
if (-not [string]::IsNullOrWhiteSpace($FlutterPath) -and
    -not (Test-Path -LiteralPath $FlutterPath -PathType Leaf)) {
  Write-Warning "MPSC_FLUTTER_PATH does not exist: '$FlutterPath'. Trying flutter.bat on PATH."
  $FlutterPath = ''
}
if ([string]::IsNullOrWhiteSpace($FlutterPath)) {
  $command = Get-Command flutter.bat -CommandType Application -ErrorAction SilentlyContinue
  if (-not $command) {
    $command = Get-Command flutter -CommandType Application -ErrorAction SilentlyContinue
  }
  if (-not $command) {
    throw "Flutter was not found. Add flutter\bin to PATH or set MPSC_FLUTTER_PATH to the full path of flutter.bat."
  }
  $FlutterPath = $command.Source
}
if (-not (Test-Path -LiteralPath $FlutterPath -PathType Leaf)) {
  throw "Flutter executable not found: $FlutterPath"
}
$FlutterPath = (Get-Item -LiteralPath $FlutterPath -ErrorAction Stop).FullName

$flutter = Get-SpaceFreePath $FlutterPath
$flutterBin = Split-Path -Parent $flutter
$env:PATH = "$flutterBin;$env:PATH"
$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $projectRoot
try {
  & $flutter @FlutterArgs
  $flutterExitCode = $LASTEXITCODE
} finally {
  Pop-Location
}
exit $flutterExitCode
