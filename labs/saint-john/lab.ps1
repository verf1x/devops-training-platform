param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateSet('start', 'reset', 'stop')]
    [string]$Action
)

# Windows PowerShell 5.1 treats redirected native stderr as PowerShell errors.
$ErrorActionPreference = 'Continue'

if (-not (Get-Command docker -CommandType Application -ErrorAction SilentlyContinue)) {
    Write-Error 'Docker Compose is unavailable. Install Compose v2 using the setup in README.md.'
    exit 1
}

docker compose version 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Error 'Docker Compose is unavailable. Install Compose v2 using the setup in README.md.'
    exit 1
}

$composeHelp = docker compose up --help 2>$null
if ($LASTEXITCODE -ne 0 -or -not ($composeHelp -match '^\s+--wait\s')) {
    Write-Error 'Compose does not support up --wait. Update Docker Compose v2.'
    exit 1
}

$engine = docker info --format '{{.OSType}}' 2>$null
if ($LASTEXITCODE -ne 0 -or $engine -ne 'linux') {
    Write-Error 'Docker Engine for Linux containers is unavailable. Start it and check access from this terminal.'
    exit 1
}

$composeFile = Join-Path $PSScriptRoot 'compose.yaml'
if ($Action -in 'reset', 'stop') {
    docker compose -f $composeFile down --volumes
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

if ($Action -ne 'stop') {
    docker compose -f $composeFile up --build --no-recreate --detach --wait
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Output 'From the package directory, connect with:'
    Write-Output '  docker compose -f compose.yaml exec --user learner lab sh'
}
