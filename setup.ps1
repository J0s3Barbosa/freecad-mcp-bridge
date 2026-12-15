[CmdletBinding()]
param(
    [switch]$SkipPrefetch,
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
Set-Location -Path $PSScriptRoot

. (Join-Path $PSScriptRoot "scripts\common.ps1")

function Write-Step {
    param([string]$Text)
    Write-Host $Text -ForegroundColor Yellow
}

function Set-DotEnvValue {
    param(
        [Parameter(Mandatory = $true)]
        [string]$EnvPath,
        [Parameter(Mandatory = $true)]
        [string]$Key,
        [Parameter(Mandatory = $true)]
        [string]$Value
    )

    $lines = @()
    if (Test-Path -Path $EnvPath -PathType Leaf) {
        $lines = @(Get-Content -Path $EnvPath -Encoding UTF8)
    }

    $pattern = "^$([regex]::Escape($Key))="
    $updated = $false
    $newLines = New-Object System.Collections.Generic.List[string]

    foreach ($line in $lines) {
        if ($line -match $pattern) {
            $newLines.Add("$Key=$Value")
            $updated = $true
        } else {
            $newLines.Add($line)
        }
    }

    if (-not $updated) {
        $newLines.Add("$Key=$Value")
    }

    Set-Content -Path $EnvPath -Value $newLines -Encoding UTF8
}

Write-Host ""
Write-Host "FreeCAD MCP Bridge - Setup" -ForegroundColor Cyan
Write-Host ""

$envFile = Join-Path $PSScriptRoot ".env"
$envExample = Join-Path $PSScriptRoot ".env.example"

if (-not (Test-Path -Path $envFile -PathType Leaf)) {
    if (-not (Test-Path -Path $envExample -PathType Leaf)) {
        Write-Host "Missing .env.example in $PSScriptRoot" -ForegroundColor Red
        exit 1
    }
    Copy-Item -Path $envExample -Destination $envFile
    Write-Host "Created .env from .env.example" -ForegroundColor Green
}

Import-DotEnv -Path $envFile

$freeCadExeRaw = [Environment]::GetEnvironmentVariable("FREECAD_EXE", "Process")
$freeCadExe = Expand-EnvPath $freeCadExeRaw
if ([string]::IsNullOrWhiteSpace($freeCadExe) -or -not (Test-Path -Path $freeCadExe -PathType Leaf)) {
    Write-Host "FreeCAD executable not found: '$freeCadExe'" -ForegroundColor Red
    Write-Host "Edit .env and set FREECAD_EXE to your FreeCAD.exe path." -ForegroundColor Yellow
    exit 1
}

$modDirRaw = [Environment]::GetEnvironmentVariable("FREECAD_MOD_DIR", "Process")
$modDir = Expand-EnvPath $modDirRaw
if ([string]::IsNullOrWhiteSpace($modDir)) {
    Write-Host "FREECAD_MOD_DIR is empty. Set it in .env (e.g., %APPDATA%/FreeCAD/v1-1/Mod)." -ForegroundColor Red
    exit 1
}

if (-not (Get-Command -Name "git" -ErrorAction SilentlyContinue)) {
    Write-Host "git is required to fetch the upstream FreeCAD addon." -ForegroundColor Red
    exit 1
}

$upstreamDirConfig = [Environment]::GetEnvironmentVariable("FREECAD_MCP_UPSTREAM_DIR", "Process")
if ([string]::IsNullOrWhiteSpace($upstreamDirConfig)) {
    $upstreamDirConfig = "upstream"
}
$upstreamDir = Resolve-RepoPath -RepoRoot $PSScriptRoot -PathValue $upstreamDirConfig

$upstreamRef = [Environment]::GetEnvironmentVariable("FREECAD_MCP_UPSTREAM_REF", "Process")
if ([string]::IsNullOrWhiteSpace($upstreamRef)) {
    $upstreamRef = "v0.1.34"
}

$upstreamRepoUrl = "https://github.com/neka-nat/freecad-mcp.git"

if (-not (Test-Path -Path (Join-Path $upstreamDir ".git"))) {
    Write-Step "Fetching neka-nat/freecad-mcp ($upstreamRef)..."
    New-Item -ItemType Directory -Force -Path $upstreamDir | Out-Null
    & git -C $upstreamDir init
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & git -C $upstreamDir remote add origin $upstreamRepoUrl
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} else {
    Write-Step "Updating neka-nat/freecad-mcp ($upstreamRef)..."
    & git -C $upstreamDir remote set-url origin $upstreamRepoUrl
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

& git -C $upstreamDir fetch --depth 1 origin $upstreamRef
if ($LASTEXITCODE -ne 0) {
    Write-Host "Failed to fetch upstream ref '$upstreamRef' from $upstreamRepoUrl" -ForegroundColor Red
    exit $LASTEXITCODE
}
& git -C $upstreamDir -c advice.detachedHead=false checkout --force FETCH_HEAD
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$addonSrc = Join-Path $upstreamDir "addon\FreeCADMCP"
if (-not (Test-Path -Path $addonSrc -PathType Container)) {
    Write-Host "Addon source directory missing: $addonSrc" -ForegroundColor Red
    exit 1
}

Write-Step "Installing FreeCAD addon..."
New-Item -ItemType Directory -Force -Path $modDir | Out-Null
$addonDst = Join-Path $modDir "FreeCADMCP"

if ([System.IO.Path]::GetFileName($addonDst) -ne "FreeCADMCP") {
    Write-Host "Refusing to modify unexpected addon destination path: $addonDst" -ForegroundColor Red
    exit 1
}

if (Test-Path -Path $addonDst) {
    Remove-Item -Recurse -Force -Path $addonDst
}
Copy-Item -Recurse -Path $addonSrc -Destination $addonDst
Write-Host "Installed addon -> $addonDst" -ForegroundColor Green

$configuredUvx = [Environment]::GetEnvironmentVariable("UVX_EXE", "Process")
$uvxPath = Resolve-UvxExecutable -ConfiguredPath $configuredUvx
if (-not $uvxPath) {
    Write-Host "uvx not found. Install uv from https://docs.astral.sh/uv/ and re-run setup.ps1." -ForegroundColor Red
    exit 1
}

$normalizedUvx = $uvxPath -replace '\\', '/'
if ($Force -or [string]::IsNullOrWhiteSpace($configuredUvx)) {
    Set-DotEnvValue -EnvPath $envFile -Key "UVX_EXE" -Value $normalizedUvx
    [Environment]::SetEnvironmentVariable("UVX_EXE", $normalizedUvx, "Process")
    Write-Host "Saved UVX_EXE=$normalizedUvx in .env" -ForegroundColor Green
}

$packageSpec = [Environment]::GetEnvironmentVariable("FREECAD_MCP_PACKAGE_SPEC", "Process")
if ([string]::IsNullOrWhiteSpace($packageSpec)) {
    $packageSpec = "freecad-mcp==0.1.34"
}

if (-not $SkipPrefetch) {
    Write-Step "Prefetching $packageSpec via uvx..."
    & $uvxPath $packageSpec --help | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "uvx prefetch failed for '$packageSpec'" -ForegroundColor Red
        exit $LASTEXITCODE
    }
}

$runnerPath = (Join-Path $PSScriptRoot "run-mcp-stdio.ps1") -replace '\\', '/'
$generatedConfigPath = Join-Path $PSScriptRoot "mcp-client-config.generated.json"
$clientConfig = [ordered]@{
    mcpServers = [ordered]@{
        freecad = [ordered]@{
            command = "powershell"
            args = @(
                "-NoProfile",
                "-ExecutionPolicy",
                "Bypass",
                "-File",
                $runnerPath
            )
        }
    }
}
$clientConfigJson = $clientConfig | ConvertTo-Json -Depth 5
Set-Content -Path $generatedConfigPath -Value $clientConfigJson -Encoding UTF8

Write-Host ""
Write-Host "Done." -ForegroundColor Green
Write-Host ""
Write-Host "Generated local MCP client config (gitignored): $generatedConfigPath" -ForegroundColor Cyan
Write-Host $clientConfigJson
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Cyan
Write-Host "  1. .\launch-freecad.ps1"
Write-Host "  2. In FreeCAD: Workbench -> MCP Addon -> Start RPC Server (or enable Auto-Start)"
Write-Host "  3. Copy the JSON above into Cursor / LM Studio / Claude Desktop / VS Code"
Write-Host "  4. uv run --with mcp python tests/test_connection.py"
Write-Host ""
