Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
Set-Location -Path $PSScriptRoot

. (Join-Path $PSScriptRoot "scripts\common.ps1")

Import-DotEnv -Path (Join-Path $PSScriptRoot ".env")

$exeRaw = [Environment]::GetEnvironmentVariable("FREECAD_EXE", "Process")
$exe = Expand-EnvPath $exeRaw

if ([string]::IsNullOrWhiteSpace($exe)) {
    Write-Host "FREECAD_EXE is not configured. Copy .env.example to .env, set FREECAD_EXE, and run .\setup.ps1." -ForegroundColor Red
    exit 1
}

if (-not (Test-Path -Path $exe -PathType Leaf)) {
    Write-Host "FreeCAD executable not found at: $exe" -ForegroundColor Red
    Write-Host "Verify FREECAD_EXE in .env." -ForegroundColor Yellow
    exit 1
}

Start-Process -FilePath $exe
