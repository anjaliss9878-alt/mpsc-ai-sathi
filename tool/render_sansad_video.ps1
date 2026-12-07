# Renders the premium AI teaching MP4 via Canvas, Cloud TTS, and FFmpeg.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not (Test-Path '.tools\ffmpeg\ffmpeg.exe')) {
  Write-Error 'Missing .tools\ffmpeg\ffmpeg.exe'
}
if (-not (Test-Path 'dart_defines.json')) {
  Write-Error 'Missing dart_defines.json (Google Cloud TTS credentials required).'
}

Write-Host 'Rendering premium MP4 (Canvas + TTS + FFmpeg)...'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File `
  (Join-Path $PSScriptRoot 'flutter_safe.ps1') `
  test tool/render_sansad_video.dart --dart-define-from-file=dart_defines.json
$code = $LASTEXITCODE

$asset = Join-Path $root 'assets\rendered_videos\sansad_2min.mp4'
if (Test-Path $asset) {
  Write-Host "OK asset: $asset"
  Get-Item $asset | Format-List FullName, Length, LastWriteTime
} else {
  Write-Warning 'assets/rendered_videos/sansad_2min.mp4 not found yet - check the RENDERED_OK output above.'
}
exit $code
