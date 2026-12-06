param()

$ErrorActionPreference = 'Continue'
$package = Join-Path $PSScriptRoot '..'
$entryPoint = Join-Path $package 'lab.ps1'
$previousHost = $env:DOCKER_HOST
$previousContext = $env:DOCKER_CONTEXT
try {
    $env:DOCKER_CONTEXT = $null
    $env:DOCKER_HOST = 'npipe:////./pipe/saint-john-test-' + [Guid]::NewGuid().ToString('N')
    $output = powershell.exe -NoProfile -NonInteractive -File $entryPoint start 2>&1
    $status = $LASTEXITCODE
    if ($status -ne 1 -or -not ($output -match 'Docker Engine for Linux containers is unavailable')) {
        throw "Expected a learner-facing diagnostic and exit code 1. Got code ${status}: $output"
    }
    Write-Output 'Windows PowerShell Docker preflight passed.'
} finally {
    $env:DOCKER_HOST = $previousHost
    $env:DOCKER_CONTEXT = $previousContext
}
