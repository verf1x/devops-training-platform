param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateSet('start', 'reset', 'stop')]
    [string]$Action
)

# Windows PowerShell 5.1 treats redirected native stderr as PowerShell errors.
$ErrorActionPreference = 'Continue'

$dockerCommand = Get-Command docker -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $dockerCommand) {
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

$project = if ($env:COMPOSE_PROJECT_NAME) { $env:COMPOSE_PROJECT_NAME } else { 'saint-john' }
if ($project -cnotmatch '^[a-z0-9][a-z0-9_-]*$') {
    Write-Error 'COMPOSE_PROJECT_NAME must start with a lowercase letter or digit and use lowercase letters, digits, hyphens or underscores.'
    exit 2
}

function Get-InstanceResources([string]$Kind) {
    $projectFilter = "label=com.docker.compose.project=$project"
    if ($Kind -eq 'container') {
        docker container ls --all --quiet --no-trunc --filter $projectFilter `
            --filter 'label=com.docker.compose.service=lab' --filter 'label=com.docker.compose.container-number=1'
    } else {
        docker volume ls --quiet --filter $projectFilter --filter 'label=com.docker.compose.volume=journal'
    }
    if ($LASTEXITCODE -ne 0) { throw "Could not inspect ${Kind}s for instance $project." }
}

function Remove-AttemptResources([string]$Kind, [string[]]$Before) {
    try {
        $current = @(Get-InstanceResources $Kind)
        foreach ($resource in $current) {
            if ($resource -in $Before) { continue }
            if ($Kind -eq 'container') {
                docker container rm --force $resource | Out-Null
            } else {
                docker volume rm $resource | Out-Null
            }
        }
        $remaining = @(Get-InstanceResources $Kind)
        foreach ($resource in $remaining) {
            if ($resource -notin $Before) {
                [Console]::Error.WriteLine("Remaining $Kind for instance ${project}: $resource")
            }
        }
    } catch {
        Write-Error "$($_.Exception.Message) Check Docker before retrying."
    }
}

function Invoke-ComposeStart([int]$Timeout) {
    $arguments = @('compose', '--project-name', $project, '-f', 'compose.yaml',
        'up', '--build', '--no-recreate', '--detach', '--wait')
    $process = Start-Process -FilePath $dockerCommand.Source -ArgumentList $arguments `
        -WorkingDirectory $PSScriptRoot -NoNewWindow -PassThru -ErrorAction Stop
    try {
        # Windows PowerShell needs an open handle to retain the exit code.
        $null = $process.Handle
        if ($process.WaitForExit($Timeout * 1000)) { return $process.ExitCode }
        return 124
    } finally {
        if (-not $process.HasExited) {
            taskkill.exe /PID $process.Id /T /F | Out-Null
            if (-not $process.WaitForExit(5000)) { throw 'Timed out waiting for Docker Compose to terminate.' }
        }
        $process.Dispose()
    }
}

$timeout = if ($env:SAINT_JOHN_START_TIMEOUT_SECONDS) { $env:SAINT_JOHN_START_TIMEOUT_SECONDS } else { '120' }
if ($Action -ne 'stop' -and ($timeout -notmatch '^[1-9][0-9]{0,2}$' -or [int]$timeout -gt 900)) {
    Write-Error 'SAINT_JOHN_START_TIMEOUT_SECONDS must be an integer from 1 to 900.'
    exit 2
}

$lock = Join-Path $PSScriptRoot ".saint-john-$project.lock"
try {
    New-Item -ItemType Directory -Path $lock -ErrorAction Stop | Out-Null
} catch {
    Write-Error "Could not lock instance $project. Check whether another lifecycle command is using it. $($_.Exception.Message)"
    exit 1
}

try {
    if ($Action -in 'reset', 'stop') {
        $composeFile = Join-Path $PSScriptRoot 'compose.yaml'
        docker compose --project-name $project -f $composeFile down --volumes
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }

    if ($Action -ne 'stop') {
        $containers = @(Get-InstanceResources container)
        $volumes = @(Get-InstanceResources volume)
        try {
            $status = Invoke-ComposeStart $timeout
        } catch {
            Write-Error $_.Exception.Message
            $status = 1
        }

        if ($status -ne 0) {
            if ($status -eq 124) {
                [Console]::Error.WriteLine("Start timed out after $timeout seconds for instance $project.")
            } else {
                [Console]::Error.WriteLine("Start failed for instance $project (exit $status). See the Compose error above.")
            }
            Remove-AttemptResources container $containers
            Remove-AttemptResources volume $volumes
            exit $status
        }
        Write-Output 'From the package directory, connect with:'
        Write-Output "  docker compose --project-name $project -f compose.yaml exec --user learner lab sh"
    }
} catch {
    Write-Error $_.Exception.Message
    exit 1
} finally {
    Remove-Item -LiteralPath $lock
}
