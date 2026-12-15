Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
Set-Location -Path $PSScriptRoot

. (Join-Path $PSScriptRoot "scripts\common.ps1")

# Load .env without overriding variables already injected by the MCP client.
Import-DotEnv -Path (Join-Path $PSScriptRoot ".env")

$configuredUvx = [Environment]::GetEnvironmentVariable("UVX_EXE", "Process")
$uvx = Resolve-UvxExecutable -ConfiguredPath $configuredUvx
if (-not $uvx) {
    Write-Stderr "Error: 'uvx' executable not found. Run .\setup.ps1 or set UVX_EXE in .env."
    exit 1
}

$packageSpec = [Environment]::GetEnvironmentVariable("FREECAD_MCP_PACKAGE_SPEC", "Process")
if ([string]::IsNullOrWhiteSpace($packageSpec)) {
    $packageSpec = "freecad-mcp==0.1.34"
}

$rpcHost = [Environment]::GetEnvironmentVariable("FREECAD_RPC_HOST", "Process")
if ([string]::IsNullOrWhiteSpace($rpcHost)) {
    $rpcHost = "localhost"
}

$token = [Environment]::GetEnvironmentVariable("FREECAD_MCP_TOKEN", "Process")
if (-not (Test-IsLoopbackHost -HostName $rpcHost) -and [string]::IsNullOrWhiteSpace($token)) {
    Write-Stderr "Security warning: FREECAD_RPC_HOST='$rpcHost' is non-loopback and FREECAD_MCP_TOKEN is unset."
}

$uvArgs = New-Object System.Collections.Generic.List[string]
$uvArgs.Add($packageSpec)
$uvArgs.Add("--host")
$uvArgs.Add($rpcHost)

if ([Environment]::GetEnvironmentVariable("FREECAD_MCP_ONLY_TEXT", "Process") -eq "true") {
    $uvArgs.Add("--only-text-feedback")
}

if ([Environment]::GetEnvironmentVariable("FREECAD_MCP_RESTRICTED", "Process") -eq "true") {
    $uvArgs.Add("--restricted")
}

$freeCadCmd = Expand-EnvPath ([Environment]::GetEnvironmentVariable("FREECAD_CMD", "Process"))
if (-not [string]::IsNullOrWhiteSpace($freeCadCmd)) {
    $uvArgs.Add("--freecadcmd")
    $uvArgs.Add($freeCadCmd)
}

# Note: FREECAD_MCP_TOKEN (if set) is inherited by the child process via env var,
# avoiding exposure of secrets in process command-line arguments.
& $uvx @($uvArgs.ToArray())
exit $LASTEXITCODE
