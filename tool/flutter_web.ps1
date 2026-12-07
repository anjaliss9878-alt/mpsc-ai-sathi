param(
  [ValidateSet('run', 'build')]
  [string]$Mode = 'run',
  [string]$Target = 'lib\main.dart',
  [string]$Hostname = 'localhost',
  [ValidateRange(1, 65535)]
  [int]$Port = 8080,
  [string]$FlutterPath = ''
)

$ErrorActionPreference = 'Stop'

$flutterArgs = @($Mode)
if ($Mode -eq 'build') {
  $flutterArgs += @('web', '--target', $Target)
} else {
  $flutterArgs += @(
    '--device-id=web-server', '--target', $Target,
    "--web-hostname=$Hostname",
    "--web-port=$Port",
    '--no-web-resources-cdn',
    '--dart-define=AI_MODEL=gemini-flash-lite-latest'
  )
}

if (-not [string]::IsNullOrWhiteSpace($FlutterPath)) {
  $env:MPSC_FLUTTER_PATH = $FlutterPath
}
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File `
  (Join-Path $PSScriptRoot 'flutter_safe.ps1') @flutterArgs
exit $LASTEXITCODE
