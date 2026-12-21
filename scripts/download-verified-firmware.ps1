param(
    [string]$Destination = (Join-Path (Get-Location) 'dhd-immortalwrt-25.12.2-x86_64.zip'),
    [string]$PartsDirectory = (Join-Path (Get-Location) 'dhd-immortalwrt-25.12.2-x86_64.parts'),
    [switch]$Force,
    [switch]$RemoveParts
)

$ErrorActionPreference = 'Stop'
$manifest = Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'firmware-release.json') | ConvertFrom-Json

function Get-Sha256([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

if (-not (Get-Command curl.exe -ErrorAction SilentlyContinue)) {
    throw 'curl.exe was not found. Windows 10/11 normally includes it in System32.'
}

New-Item -ItemType Directory -Force -Path $PartsDirectory | Out-Null
$destinationDirectory = Split-Path -Parent $Destination
if ($destinationDirectory) {
    New-Item -ItemType Directory -Force -Path $destinationDirectory | Out-Null
}

if (Test-Path -LiteralPath $Destination) {
    if ((Get-Sha256 $Destination) -eq $manifest.sha256) {
        Write-Host "Already verified: $Destination"
        Write-Host "SHA-256: $($manifest.sha256)"
        exit 0
    }
    if (-not $Force) {
        throw "Destination exists but its SHA-256 differs. Re-run with -Force to replace it, or choose another -Destination."
    }
    Remove-Item -LiteralPath $Destination -Force
}

$baseUrl = "https://github.com/$($manifest.repository)/releases/download/$($manifest.release_tag)"
$partNumber = 0
foreach ($part in $manifest.parts) {
    $partNumber++
    $partPath = Join-Path $PartsDirectory $part.name
    $valid = $false
    if (Test-Path -LiteralPath $partPath) {
        if (((Get-Item -LiteralPath $partPath).Length -eq [long]$part.size) -and ((Get-Sha256 $partPath) -eq $part.sha256)) {
            $valid = $true
        } else {
            Remove-Item -LiteralPath $partPath -Force
        }
    }
    if (-not $valid) {
        $url = "$baseUrl/$($part.name)"
        Write-Host "[$partNumber/$($manifest.parts.Count)] Downloading $($part.name) ..."
        & curl.exe -fL --retry 3 --retry-delay 2 --connect-timeout 20 -o $partPath $url
        if ($LASTEXITCODE -ne 0) {
            if (Test-Path -LiteralPath $partPath) { Remove-Item -LiteralPath $partPath -Force }
            throw "curl failed for $($part.name) with exit code $LASTEXITCODE"
        }
        if ((Get-Item -LiteralPath $partPath).Length -ne [long]$part.size) {
            Remove-Item -LiteralPath $partPath -Force
            throw "Size mismatch for $($part.name)"
        }
        if ((Get-Sha256 $partPath) -ne $part.sha256) {
            Remove-Item -LiteralPath $partPath -Force
            throw "SHA-256 mismatch for $($part.name)"
        }
    }
    Write-Host "[$partNumber/$($manifest.parts.Count)] OK $($part.name)"
}

$assembling = "$Destination.assembling"
if (Test-Path -LiteralPath $assembling) { Remove-Item -LiteralPath $assembling -Force }
$output = [System.IO.File]::Open($assembling, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write)
$buffer = New-Object byte[] (4MB)
try {
    foreach ($part in $manifest.parts) {
        $input = [System.IO.File]::OpenRead((Join-Path $PartsDirectory $part.name))
        try {
            while (($read = $input.Read($buffer, 0, $buffer.Length)) -gt 0) {
                $output.Write($buffer, 0, $read)
            }
        } finally {
            $input.Dispose()
        }
    }
} finally {
    $output.Dispose()
}

$actualSize = (Get-Item -LiteralPath $assembling).Length
$actualHash = Get-Sha256 $assembling
if ($actualSize -ne [long]$manifest.size -or $actualHash -ne $manifest.sha256) {
    Remove-Item -LiteralPath $assembling -Force
    throw "Assembled firmware verification failed (size=$actualSize sha256=$actualHash)."
}
Move-Item -LiteralPath $assembling -Destination $Destination -Force
Write-Host "Verified firmware: $Destination"
Write-Host "Size: $actualSize bytes"
Write-Host "SHA-256: $actualHash"

if ($RemoveParts) {
    foreach ($part in $manifest.parts) {
        Remove-Item -LiteralPath (Join-Path $PartsDirectory $part.name) -Force
    }
    if (-not (Get-ChildItem -LiteralPath $PartsDirectory | Select-Object -First 1)) {
        Remove-Item -LiteralPath $PartsDirectory
    }
}
