Set-StrictMode -Version Latest

function Write-Stderr {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Message
    )
    [Console]::Error.WriteLine($Message)
}

function Expand-EnvPath {
    param(
        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$Value
    )
    if ([string]::IsNullOrWhiteSpace($Value)) {
        return ""
    }
    return [Environment]::ExpandEnvironmentVariables($Value.Trim())
}

function Import-DotEnv {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [switch]$Override
    )

    if (-not (Test-Path -Path $Path -PathType Leaf)) {
        return
    }

    $lineNumber = 0
    foreach ($rawLine in (Get-Content -Path $Path -Encoding UTF8)) {
        $lineNumber++
        if ($null -eq $rawLine) {
            continue
        }

        $line = $rawLine.Trim()
        if ($line.Length -eq 0 -or $line.StartsWith("#")) {
            continue
        }

        if ($line -match '^export\s+(.+)$') {
            $line = $Matches[1].Trim()
        }

        $eqIndex = $line.IndexOf("=")
        if ($eqIndex -le 0) {
            Write-Stderr "Warning: ignoring malformed .env entry at ${Path}:$lineNumber"
            continue
        }

        $name = $line.Substring(0, $eqIndex).Trim()
        $value = $line.Substring($eqIndex + 1).Trim()

        if ([string]::IsNullOrWhiteSpace($name)) {
            Write-Stderr "Warning: ignoring empty key at ${Path}:$lineNumber"
            continue
        }

        if ($value.Length -ge 2) {
            $firstChar = $value[0]
            $lastChar = $value[$value.Length - 1]
            if (($firstChar -eq '"' -and $lastChar -eq '"') -or ($firstChar -eq "'" -and $lastChar -eq "'")) {
                $value = $value.Substring(1, $value.Length - 2)
            }
        }

        $existing = [Environment]::GetEnvironmentVariable($name, "Process")
        if ($Override -or [string]::IsNullOrEmpty($existing)) {
            [Environment]::SetEnvironmentVariable($name, $value, "Process")
        }
    }
}

function Resolve-RepoPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$PathValue
    )

    $expanded = Expand-EnvPath $PathValue
    if ([string]::IsNullOrWhiteSpace($expanded)) {
        return ""
    }

    if ([System.IO.Path]::IsPathRooted($expanded)) {
        return [System.IO.Path]::GetFullPath($expanded)
    }

    return [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $expanded))
}

function Resolve-UvxExecutable {
    param(
        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$ConfiguredPath
    )

    $expanded = Expand-EnvPath $ConfiguredPath
    if (-not [string]::IsNullOrWhiteSpace($expanded)) {
        if (Test-Path -Path $expanded -PathType Leaf) {
            return (Resolve-Path -Path $expanded).Path
        }
        $cmdFromConfig = Get-Command -Name $expanded -ErrorAction SilentlyContinue
        if ($null -ne $cmdFromConfig) {
            return $cmdFromConfig.Source
        }
    }

    $cmd = Get-Command -Name "uvx" -ErrorAction SilentlyContinue
    if ($null -ne $cmd) {
        return $cmd.Source
    }

    $userProfileDir = [Environment]::GetFolderPath("UserProfile")
    if (-not [string]::IsNullOrWhiteSpace($userProfileDir)) {
        $candidates = @(
            (Join-Path $userProfileDir ".local\bin\uvx.exe"),
            (Join-Path $userProfileDir ".cargo\bin\uvx.exe")
        )
        foreach ($candidate in $candidates) {
            if (Test-Path -Path $candidate -PathType Leaf) {
                return (Resolve-Path -Path $candidate).Path
            }
        }
    }

    return $null
}

function Test-IsLoopbackHost {
    param(
        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$HostName
    )

    if ([string]::IsNullOrWhiteSpace($HostName)) {
        return $false
    }

    $normalized = $HostName.Trim().ToLowerInvariant()
    if ($normalized -eq "localhost" -or $normalized -eq "::1" -or $normalized -eq "[::1]") {
        return $true
    }

    if ($normalized -match '^127\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$') {
        $b1 = [int]$Matches[1]
        $b2 = [int]$Matches[2]
        $b3 = [int]$Matches[3]
        if ($b1 -le 255 -and $b2 -le 255 -and $b3 -le 255) {
            return $true
        }
    }

    return $false
}
