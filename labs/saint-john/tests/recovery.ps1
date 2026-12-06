$ErrorActionPreference = 'Continue'
$package = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$testPackage = Join-Path ([System.IO.Path]::GetTempPath()) ('saint-john-timeout-' + [Guid]::NewGuid().ToString('N'))
$neighbor = "saint-john-win-neighbor-$PID"
$target = "saint-john-win-timeout-$PID"
$originalProject = $env:COMPOSE_PROJECT_NAME
$originalTimeout = $env:SAINT_JOHN_START_TIMEOUT_SECONDS

function Invoke-Lab([string]$Path, [string]$Project, [string]$Action) {
    $env:COMPOSE_PROJECT_NAME = $Project
    $log = powershell.exe -NoProfile -NonInteractive -File (Join-Path $Path 'lab.ps1') $Action 2>&1
    [pscustomobject]@{ Status = $LASTEXITCODE; Log = $log }
}

function Confirm-Neighbor {
    docker compose --project-name $neighbor -f (Join-Path $package 'compose.yaml') exec -T --user learner lab test -f /lab-data/logs/neighbor
    if ($LASTEXITCODE -ne 0) { throw 'The neighboring instance lost its state.' }
}

try {
    $null = New-Item -ItemType Directory -Path $testPackage -ErrorAction Stop
    Copy-Item -LiteralPath (Join-Path $package 'lab.ps1') -Destination $testPackage -ErrorAction Stop
    $config = Get-Content -Raw -LiteralPath (Join-Path $package 'compose.yaml')
    $stalledConfig = $config -replace '(?m)^    build: \.\r?\n', ''
    $stalledConfig = $stalledConfig.Replace('/run/saint-john-ready', '/run/never-ready').Replace('retries: 10', 'retries: 100')
    [System.IO.File]::WriteAllText((Join-Path $testPackage 'compose.yaml'), $stalledConfig)

    $env:SAINT_JOHN_START_TIMEOUT_SECONDS = '120'
    $started = Invoke-Lab $package $neighbor start
    if ($started.Status -ne 0) { throw ($started.Log -join [Environment]::NewLine) }
    docker compose --project-name $neighbor -f (Join-Path $package 'compose.yaml') exec -T --user learner lab touch /lab-data/logs/neighbor
    if ($LASTEXITCODE -ne 0) { throw 'Could not write neighboring instance state.' }

    $env:SAINT_JOHN_START_TIMEOUT_SECONDS = '15'
    $stalled = Invoke-Lab $testPackage $target start
    if ($stalled.Status -ne 124 -or -not ($stalled.Log -match 'Start timed out after 15 seconds')) {
        throw "Expected a timeout, got $($stalled.Status). $($stalled.Log -join ' ')"
    }
    if (-not ($stalled.Log -match "Container .*\b$target-lab-1\b.*(Created|Started)")) {
        throw "Test did not reach container creation. $($stalled.Log -join ' ')"
    }
    $containers = docker container ls -aq --filter "label=com.docker.compose.project=$target"
    if ($LASTEXITCODE -ne 0 -or $containers) { throw 'Could not verify container cleanup.' }
    $volumes = docker volume ls -q --filter "label=com.docker.compose.project=$target"
    if ($LASTEXITCODE -ne 0 -or $volumes) { throw 'Could not verify volume cleanup.' }
    Confirm-Neighbor

    $env:SAINT_JOHN_START_TIMEOUT_SECONDS = '120'
    foreach ($action in @('start', 'reset', 'stop')) {
        $result = Invoke-Lab $package $target $action
        if ($result.Status -ne 0) { throw ($result.Log -join [Environment]::NewLine) }
        Confirm-Neighbor
    }
    Write-Output 'Windows PowerShell recovery and neighboring instance passed.'
} finally {
    $null = Invoke-Lab $package $target stop
    $null = Invoke-Lab $package $neighbor stop
    foreach ($file in @('lab.ps1', 'compose.yaml')) {
        $testFile = Join-Path $testPackage $file
        if ([System.IO.File]::Exists($testFile)) { [System.IO.File]::Delete($testFile) }
    }
    if ([System.IO.Directory]::Exists($testPackage)) { [System.IO.Directory]::Delete($testPackage) }
    $env:COMPOSE_PROJECT_NAME = $originalProject
    $env:SAINT_JOHN_START_TIMEOUT_SECONDS = $originalTimeout
}
